extends RefCounted
## Reduced ribbon simulation. A transported width axis, XPBD distance links,
## rest curvature, a one-sided floor and a sparse set of moving capsules.
## One point row per segment. The centre curve is solved in host space.
## Units are metres, seconds and radians. The application owns the mesh.
var n:=0
var length:=0.
var width:=0.
var compliance:=1.0e-7
var iterations:=4
var thickness:=.003
var drag:=4.55
var turn_rate:=7.
var gravity:=Vector3(0.,-9.81,0.)
var points:=PackedVector3Array()
var across:=PackedVector3Array()
var velocity:=PackedVector3Array()
var contacts:=0
var strain:=0.
var error:=""
var _rest:=0.
var _old:=PackedVector3Array()
var _lambda:=PackedFloat32Array()
var _mask:=PackedInt32Array()
var _weight:=PackedFloat32Array()
var _last_anchor:=Vector3.ZERO
var _ready:=false
var _first:=true
var _normal:=PackedVector3Array()
var _center:=PackedVector3Array()
var _v:=PackedVector3Array()
var _rad:=PackedFloat32Array()
var _wide:=PackedFloat32Array()
var _boxes:Array[AABB]=[]
var _frames:=0
func _fail(why:String)->bool:
	error=why
	return false
func configure(sections:int,total:float,span:float)->bool:
	if sections<3 or sections>64 or not is_finite(total+span) or total<.012 or total>20. or span<=.0 or span>total:return _fail("size")
	n=sections
	length=total
	width=span
	_rest=length/n
	for a in [points,across,velocity,_old,_normal,_weight,_lambda,_wide]:a.resize(n+1)
	for i in n+1:
		_weight[i]=.0 if i==0 else 1.
		_wide[i]=width*.5*(.69+.31*smoothstep(.05,.51,float(i)/n))
	_ready=true
	reset()
	return true
func reset()->void:
	_first=true
	_frames=0
	strain=0.
	contacts=0
	points.fill(Vector3.ZERO)
	velocity.fill(Vector3.ZERO)
	across.fill(Vector3.RIGHT)
	error=""

## Take a sparse local subset once per frame. Radii are capsule radii,
## without the strip's thickness or transverse extent.
func set_colliders(anchor:Vector3,p:PackedVector3Array,q:PackedVector3Array,r:PackedFloat32Array)->bool:
	if not _ready or not anchor.is_finite() or p.size()!=q.size() or p.size()!=r.size() or p.size()>256:return _fail("colliders")
	for i in p.size():
		if not p[i].is_finite() or not q[i].is_finite() or not is_finite(r[i]) or r[i]<.0 or r[i]>20.:return _fail("collider")
	_center.clear()
	_v.clear()
	_rad.clear()
	_boxes.clear()
	for i in p.size():
		var closest:=Geometry3D.get_closest_point_to_segment(anchor,p[i],q[i])
		if anchor.distance_to(closest)>length*1.22+width+r[i]:continue
		_center.append(p[i])
		var seg:=q[i]-p[i]
		_v.append(seg)
		_rad.append(r[i])
		_boxes.append(AABB(p[i].min(q[i]),seg.abs()).grow(r[i]+.56*width+thickness+.005))
	return true
func _solve(h:float,anchor:Vector3,tangent:Vector3,force:Vector3,ground:float)->void:
	var decay:=exp(-h*drag)
	var previous:=points[0]
	points[0]=anchor
	_lambda.fill(0.)
	_normal.fill(Vector3.ZERO)
	var step:=tangent*_rest
	for i in range(1,n+1):
		var x:=points[i]
		_old[i]=x
		var follow:=(previous+step-x)
		var f:=float(i)/n
		var curvature:=Vector3.ZERO
		if i<n:curvature=previous+points[i+1]-2.*x
		previous=x
		var torque:=(100.+950.*pow(1.-f,6.))*follow
		var accel:=gravity+force*(.43+.85*f)+torque+curvature*221.
		points[i]+=(velocity[i]*decay+accel*h)*h
		# Keep the clasp tangential even through a sudden change of heading.
		if i<3:points[i]=points[i].lerp(anchor+step*i,(.53 if i==1 else .12)*(1.-exp(-125.*h)))
	var soften:=compliance/(h*h)
	for rep in iterations:
		if rep%2==0:
			for i in range(1,n+1):_distance(i,soften)
		else:
			for i in range(n,0,-1):_distance(i,soften)
		if rep==0 or rep==iterations-1:
			for i in range(1,n+1):
				var p:=points[i]
				var norm:=Vector3.ZERO
				for j in _rad.size():
					if not _boxes[j].has_point(p):continue
					var a:=_center[j]
					var b:=_v[j]
					var t:=clampf((p-a).dot(b)/maxf(b.length_squared(),1.e-9),0.,1.)
					var d:=p-(a+b*t)
					var r0:=_rad[j]+thickness
					var ll:=d.length_squared()
					if ll>pow(r0+_wide[i],2.):continue
					var dist:=sqrt(ll)
					# Margin along the support normal of the swept width.
					var axis:=d/dist if dist>.000001 else tangent
					if dist<r0 and absf(axis.dot(tangent))>.987:
						# Collinear load. Bias to a consistent side so
						# neighbouring nodes cannot collapse onto the cap.
						var escape:=tangent.cross(b).normalized()
						if escape.is_zero_approx():escape=tangent.cross(across[i]).normalized()
						if escape.is_zero_approx():escape=across[i]
						if d.dot(escape)<-.00001:escape=-escape
						axis=(d+escape*maxf(.002,.27*r0)).normalized()
					var rad:=r0+_wide[i]*maxf(.24,absf(axis.dot(across[i])))
					if dist<rad:
						p=a+b*t+axis*rad
						norm=axis
				var floor_h:=ground+thickness+_wide[i]*absf(across[i].y)
				if p.y<floor_h:
					p.y=floor_h
					# The normal alone cannot resolve a perfectly vertical
					# chain. Lay the folded, degenerate link along the floor.
					var prev:=points[i-1]
					if p.distance_squared_to(prev)<.29*_rest*_rest:
						var slide:=(p-prev).slide(Vector3.UP)
						if slide.length_squared()<.02*_rest*_rest:
							slide=Vector3.DOWN.cross(across[i]).normalized()
							if slide.is_zero_approx():slide=Vector3.BACK
						var r:=sqrt(maxf(0.,_rest*_rest-(p.y-prev.y)*(p.y-prev.y)))
						p=Vector3(prev.x,p.y,prev.z)+slide.normalized()*r
					norm=Vector3.UP
				points[i]=p
				if norm!=Vector3.ZERO:_normal[i]=norm
	# Limit relative stretch after simultaneous collision corrections.
	for i in range(1,n+1):
		var edge:=points[i]-points[i-1]
		var size:=edge.length()
		if size>_rest*1.039 and _normal[i]==Vector3.ZERO:
			points[i]=points[i-1]+edge*(_rest*1.039/size)
		var v:=(points[i]-_old[i])/h
		if _normal[i]!=Vector3.ZERO:
			var n0:=_normal[i]
			v-=n0*minf(.0,v.dot(n0))
			v-=v.slide(n0)*(1.-exp(-11.*h))
			contacts+=1
		velocity[i]=v.limit_length(6.)
func _distance(i:int,alpha:float)->void:
	var edge:=points[i]-points[i-1]
	var radius:=maxf(edge.length(),.000001)
	var dl:=-((radius-_rest)+alpha*_lambda[i])/(1.+_weight[i-1]+alpha)
	_lambda[i]+=dl
	var correction:=edge*(dl/radius)
	points[i]+=correction
	points[i-1]-=correction*_weight[i-1]
func advance(dt:float,anchor:Vector3,direction:Vector3,width_axis:Vector3,wind:Vector3,
		ground:float=-100.,angular_tip:float=.0)->bool:
	if not _ready or dt<=.0 or dt>.10 or not is_finite(dt+ground+angular_tip+compliance+drag+turn_rate+thickness) or not gravity.is_finite() or iterations<1 or iterations>12 or compliance<.0 or drag<.0 or turn_rate<.0 or thickness<.0:
		return _fail("time")
	if not anchor.is_finite() or not direction.is_finite() or not width_axis.is_finite() or not wind.is_finite() or direction.length_squared()<.00001:return _fail("vector")
	var tangent:=direction.normalized()
	var edge:=width_axis.slide(tangent).normalized()
	if edge.length_squared()<.9:return _fail("frame")
	if _first or anchor.distance_squared_to(_last_anchor)>length*length*.36:
		var floor_delta:=tangent.slide(Vector3.UP).normalized()
		if floor_delta.is_zero_approx():
			floor_delta=Vector3.DOWN.cross(edge).normalized()
			if floor_delta.is_zero_approx():floor_delta=Vector3.BACK
		var resting:=false
		for i in n+1:
			var f:=float(i)/n
			var rest:=tangent.lerp(Vector3.DOWN,.45*f).normalized()
			var floor_h:=ground+thickness+_wide[i]*absf(edge.y)
			var p:=anchor if i==0 else points[i-1]+rest*_rest
			if i>0 and (p.y<floor_h or resting):
				var prev:=points[i-1]
				var d:=clampf(floor_h-prev.y,-_rest,_rest)
				p=prev+Vector3.UP*d+floor_delta*sqrt(maxf(0.,_rest*_rest-d*d))
				resting=true
			points[i]=p
			velocity[i]=Vector3.ZERO
			across[i]=edge
		_first=false
		_last_anchor=anchor
	contacts=0
	strain=0.
	var steps:=clampi(ceili(dt*120.-.00001),1,12)
	for j in steps:_solve(dt/steps,_last_anchor.lerp(anchor,float(j+1)/steps),tangent,wind.limit_length(50.),ground)
	_last_anchor=anchor
	var bend:=edge
	var relax:=1.-exp(-turn_rate*dt)
	for i in n+1:
		var d:=(points[mini(i+1,n)]-points[maxi(0,i-1)]).normalized()
		if not points[i].is_finite() or d.length_squared()<.000001:
			reset()
			return _fail("singular")
		var u:=bend.slide(d).normalized()
		if u.is_zero_approx():u=across[i].slide(d).normalized()
		if u.is_zero_approx():u=d.cross(Vector3.UP if absf(d.y)<.90 else Vector3.RIGHT).normalized()
		bend=u
		var target:=u.rotated(d,angular_tip*float(i)/n)
		var v:=across[i].slide(d).normalized()
		if v.dot(target)<.18:v=target
		across[i]=v.lerp(target,relax if i>1 else 1.).normalized()
		# Width transport occurs after the collision iterations. A newly
		# twisted edge can dip below the floor despite a valid centreline.
		var clearance:=maxf(0.,points[i].y-ground-thickness)
		var max_y:=clearance/_wide[i]
		if absf(across[i].y)>max_y:
			var flat:=d.cross(Vector3.UP).normalized()
			if not flat.is_zero_approx():
				if flat.dot(across[i])<.0:flat=-flat
				var slope:=d.cross(flat)
				var aim:=signf(across[i].dot(slope))*clampf(max_y/maxf(absf(slope.y),.000001),.0,1.)
				across[i]=flat*sqrt(maxf(.0,1.-aim*aim))+slope*aim
		if i>0:strain=maxf(strain,absf(points[i].distance_to(points[i-1])/_rest-1.))
	_frames+=1
	return true
func half_width(i:int)->float:
	return _wide[clampi(i,0,n)] if _ready else .0
