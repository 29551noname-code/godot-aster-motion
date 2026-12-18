extends RefCounted
## Continuous check between two moving capsules in a common, local metre frame.
## The four endpoints interpolate linearly. Use a new segment for each curved
## arc subdivision. Reuse one instance across pairs and read it after each cast.
##
## For a multi-pair pose, take the smallest safe_fraction. To slide instead,
## add delta_a / delta_b to BOTH requested endpoints of the respective shape,
## redo IK and test all pairs again from the last accepted pose. Rotation
## interpolation and IK may produce a different path than a linear endpoint
## sweep. If it remains blocked, shorten the step or keep the accepted pose.

var max_iterations := 28
var valid := false
var exhausted := false
var iterations := 0
var safe_fraction := 1.0
var start_gap := INF
var end_gap := INF
var point_a := Vector3.ZERO
var point_b := Vector3.ZERO
var normal := Vector3.ZERO
var delta_a := Vector3.ZERO
var delta_b := Vector3.ZERO

func reset() -> void:
	valid = false
	exhausted = false
	iterations = 0
	safe_fraction = 1.0
	start_gap = INF
	end_gap = INF
	point_a = Vector3.ZERO
	point_b = Vector3.ZERO
	normal = Vector3.ZERO
	delta_a = Vector3.ZERO
	delta_b = Vector3.ZERO

## Fractional centreline coordinates for (a,b) against (0,c). Interior
## witnesses come from the two lines, boundary witnesses from endpoints.
## This also handles a point capsule or nearly parallel overlapping axes.
static func _closest(a: Vector3, b: Vector3, c: Vector3) -> Vector2:
	var u := b-a
	var uu := u.length_squared()
	var cc := c.length_squared()
	if uu <= 1.e-20:
		return Vector2(.0,clampf(a.dot(c)/cc,.0,1.)) if cc > 1.e-20 else Vector2.ZERO
	if cc <= 1.e-20:
		return Vector2(clampf(-a.dot(u)/uu,.0,1.),.0)
	var axis := u.cross(c)
	var det := axis.length_squared()
	if det > 2.e-14 * uu * cc:
		var s := c.cross(a).dot(axis) / det
		var t := u.cross(a).dot(axis) / det
		if s >= .0 and s <= 1. and t >= .0 and t <= 1.:
			return Vector2(s,t)
	var ta := clampf(a.dot(c)/cc,.0,1.)
	var tb := clampf(b.dot(c)/cc,.0,1.)
	var best := (a-ta*c).length_squared()
	var hit := Vector2(.0,ta)
	var d := (b-tb*c).length_squared()
	if d < best:
		best = d
		hit = Vector2(1.,tb)
	var sa := clampf(-a.dot(u)/uu,.0,1.)
	d = (a+sa*u).length_squared()
	if d < best:
		best = d
		hit = Vector2(sa,.0)
	var sb := clampf((c-a).dot(u)/uu,.0,1.)
	if (a+sb*u-c).length_squared() < best:
		hit = Vector2(sb,1.)
	return hit

## Nearly coincident witnesses can lose a tangent component to roundoff.
## Restore orthogonality before extrapolating a very short separation along
## a long axis, especially when a pair starts overlapped and is escaping.
static func _plane(x: Vector3, y: Vector3, z: Vector3, uv: Vector2, n: Vector3) -> Vector3:
	var on_a := uv.x > .0 and uv.x < 1.
	var on_b := uv.y > .0 and uv.y < 1.
	var u := y-x
	if on_a and on_b:
		var axis := u.cross(z)
		if axis.length_squared() > 1.e-10*u.length_squared()*z.length_squared():
			return axis.normalized() if axis.dot(n)>=.0 else -axis.normalized()
	if on_a:return n.slide(u.normalized()).normalized()
	if on_b:return n.slide(z.normalized()).normalized()
	return n

static func _axis_gap(a: Vector3, b: Vector3, c: Vector3) -> float:
	var uv := _closest(a,b,c)
	return (a.lerp(b,uv.x)-c*uv.y).length()

## Velocity of a candidate separating plane in the normalized time still
## available. An interior witness constrains its normal to be perpendicular
## to that segment. A free tangent follows the relative point velocity.
static func _tilt(x: Vector3, y: Vector3, z: Vector3,
		ex: Vector3, ey: Vector3, ez: Vector3, uv: Vector2,
		n: Vector3, distance: float) -> Vector3:
	var u := (y-x).slide(n)
	var v := z.slide(n)
	var uu := u.length_squared()
	var vv := v.length_squared()
	var a := uu > 1.e-18 and ((uv.x > .0 and uv.x < 1.) or absf(n.dot(y-x)) < 1.e-6)
	var b := vv > 1.e-18 and ((uv.y > .0 and uv.y < 1.) or absf(n.dot(z)) < 1.e-6)
	var velocity := (ex.lerp(ey,uv.x)-ez*uv.y).slide(n)/distance
	if a:
		velocity += u*((-n.dot(ey-ex-y+x)-velocity.dot(u))/uu)
	if b:
		var w := v-u*(u.dot(v)/uu) if a else v
		if w.length_squared() > vv*1.e-8:
			velocity += w*((-n.dot(ez-z)-velocity.dot(v))/w.length_squared())
	return velocity.slide(n)

## First loss of positivity for quadratic Bernstein controls x,y,z.
## With t/(1-t) as the unknown this reduces to x + 2yu + zu^2 = 0.
static func _root(x: float, y: float, z: float) -> float:
	if x < .0:return .0
	if y >= .0:
		if z >= .0:return 1.
		var k := y+sqrt(y*y-x*z)
		return k/(k-z)
	var det := y*y-x*z
	if det <= .0:return 1.
	return x/(x-y+sqrt(det))

## Smallest nonnegative rise required by the quadratic plane certificate.
## A translation u*rise adds u*rise to the separation at interval time u.
## Maximize -gap(u)/u at the end or at sqrt(start/curvature).
static func _rise(x: float, y: float, z: float) -> float:
	x = maxf(.0,x)
	var curve := x-2.*y+z
	return 2.*(x-y-sqrt(x*curve)) if curve > x else -z

## Near a tangent, an end of the segment may rotate into a fixed plane
## while its nearest point slides away. A turning plane m(t)=n+t*v gives
## a second conservative bound: |m| <= (1+|m|^2)/2. For each endpoint
## difference, dot(m,point) - radius*(1+|m|^2)/2 is quadratic in time.
## Return the certified interval fraction. With projection=true, return
## the required correction in metres along the current normal instead.
static func _turn_step(x: Vector3, y: Vector3, z: Vector3,
		ex: Vector3, ey: Vector3, ez: Vector3, n: Vector3, v: Vector3, radius: float, projection := false) -> float:
	var m := n+v
	var off := .5*radius*(1.+n.length_squared())
	var mid := .5*radius*(1.+n.dot(m))
	var finish := .5*radius*(1.+m.length_squared())
	var a := n.dot(x)-off
	var b := n.dot(y)-off
	var c := n.dot(z)
	var d := .5*(m.dot(x)+n.dot(ex))-mid
	var e := .5*(m.dot(y)+n.dot(ey))-mid
	var f := .5*(m.dot(z)+n.dot(ez))
	var i := m.dot(ex)-finish
	var j := m.dot(ey)-finish
	var k := m.dot(ez)
	if projection:
		var push := maxf(maxf(_rise(a,d,i),_rise(b,e,j)),maxf(_rise(a-c,d-f,i-k),_rise(b-c,e-f,j-k)))
		var gain := minf(n.length_squared(),n.dot(m))
		return maxf(.0,push)/gain if gain>.5 else INF
	return minf(minf(_root(a,d,i),_root(b,e,j)),minf(_root(a-c,d-f,i-k),_root(b-c,e-f,j-k)))

## Signed gap excluding any extra collision skin. Negative = overlap.
## Returns -INF on invalid geometry so that proximity checks fail closed.
static func gap(a0: Vector3, a1: Vector3, ra: float,
		b0: Vector3, b1: Vector3, rb: float) -> float:
	if not a0.is_finite() or not a1.is_finite() or not b0.is_finite() or not b1.is_finite() \
			or not is_finite(ra+rb) or minf(ra,rb) < .0:
		return -INF
	var distance := _axis_gap(a0-b0,a1-b0,b1-b0)
	return distance-ra-rb if is_finite(distance) else -INF

## True = cannot certify the entire step. Reject invalid inputs (valid=false)
## and respect conservative budget stops (exhausted=true). A start inside
## the skin may separate or slide freely, but cannot move any deeper
## beyond the numerical allowance (0.8 to 20 micrometres). Coincident
## centrelines have no preferred exit side. They are allowed to separate.
## start_gap and end_gap are signed and exclude margin. On a hit point_a
## and point_b are centreline witnesses, and normal points from B toward A.
## Mobility only distributes the suggested normal correction. A zero mobility
## keeps the requested motion of that shape, even when both are immobile.
func cast(a0: Vector3, a1: Vector3, a0_next: Vector3, a1_next: Vector3, ra: float,
		b0: Vector3, b1: Vector3, b0_next: Vector3, b1_next: Vector3, rb: float,
		margin := .0, mobility_a := 1., mobility_b := .0) -> bool:
	reset()
	safe_fraction = .0
	if not a0.is_finite() or not a1.is_finite() or not a0_next.is_finite() or not a1_next.is_finite() \
			or not b0.is_finite() or not b1.is_finite() or not b0_next.is_finite() or not b1_next.is_finite() \
			or not is_finite(ra+rb+margin) or minf(minf(ra,rb),margin)<.0 \
			or not is_finite(mobility_a+mobility_b) or minf(mobility_a,mobility_b)<.0:
		return true
	# Follow B's first endpoint. Arbitrary common translation cancels.
	var x := a0-b0
	var y := a1-b0
	var z := b1-b0
	var end_x := a0_next-b0_next
	var end_y := a1_next-b0_next
	var end_z := b1_next-b0_next
	var base_x := x
	var base_y := y
	var base_z := z
	var uv := _closest(x,y,z)
	var sep := x.lerp(y,uv.x)-z*uv.y
	var d0 := sep.length()
	var d1 := _axis_gap(end_x,end_y,end_z)
	if not is_finite(d0) or not is_finite(d1):
		return true
	valid = true
	var span := ra+rb
	start_gap = d0-span
	end_gap = d1-span
	var radius := minf(d0,span+margin)
	# Resolve tangent roundoff at micrometre scale without inflating resting
	# contact or turning tangential motion into a spring.
	var eps := clampf(radius * 1.5e-5,4.e-7,1.e-5)
	if radius <= 2.*eps:
		safe_fraction = 1.
		return false
	var limit := radius-2.*eps
	var duration := 0.
	var n := sep / d0
	var distance := d0
	var budget := clampi(max_iterations,1,64)
	for iteration in budget:
		iterations = iteration + 1
		# All four endpoint pair projections onto the current separating
		# normal are affine. Until the first plane crossing their minimum
		# bounds the distance of *every* pair of interpolated material points.
		var ex := n.dot(end_x)
		var ey := n.dot(end_y)
		var ez := n.dot(end_z)
		var cx := n.dot(x)
		var cy := n.dot(y)
		var cz := n.dot(z)
		if minf(cx,cy)-maxf(.0,cz) < limit:
			n = _plane(x,y,z,uv,n)
			ex = n.dot(end_x)
			ey = n.dot(end_y)
			ez = n.dot(end_z)
			cx = n.dot(x)
			cy = n.dot(y)
			cz = n.dot(z)
			if minf(cx,cy)-maxf(.0,cz) < limit:
				exhausted = true
				break
		if minf(ex,ey)-maxf(.0,ez) >= limit:
			safe_fraction = 1.
			return false
		var step := 1.
		if ex < limit:
			step = minf(step, (cx-limit)/maxf(1.e-24,cx-ex))
		if ey < limit:
			step = minf(step, (cy-limit)/maxf(1.e-24,cy-ey))
		if ex-ez < limit:
			step = minf(step, (cx-cz-limit)/maxf(1.e-24,cx-cz-ex+ez))
		if ey-ez < limit:
			step = minf(step, (cy-cz-limit)/maxf(1.e-24,cy-cz-ey+ez))
		var turn := Vector3.ZERO
		if step < .35 and (iteration > 0 or distance < radius*1.04):
			turn = _tilt(x,y,z,end_x,end_y,end_z,uv,n,distance)
			if turn.is_finite() and turn.length_squared()>1.e-12:
				var bound := _turn_step(x,y,z,end_x,end_y,end_z,n,turn,limit)
				if bound >= 1.:
					safe_fraction = 1.
					return false
				if bound > step:
					step = bound
				else:
					turn = Vector3.ZERO
			else:
				turn = Vector3.ZERO
		if step <= 0.:
			exhausted = true
			break
		var saved_x := x
		var saved_y := y
		var saved_z := z
		var next := duration + (1.-duration)*step
		x = base_x.lerp(end_x,next)
		y = base_y.lerp(end_y,next)
		z = base_z.lerp(end_z,next)
		uv = _closest(x,y,z)
		sep = x.lerp(y,uv.x)-z*uv.y
		distance = sep.length()
		if distance < radius-eps:
			# Back up to the unshrunk plane. If the step began touching,
			# inward motion stops at zero and outward motion stays free.
			var front := 1.
			if ex < radius:front = minf(front,(cx-radius)/maxf(1.e-24,cx-ex))
			if ey < radius:front = minf(front,(cy-radius)/maxf(1.e-24,cy-ey))
			if ex-ez < radius:front = minf(front,(cx-cz-radius)/maxf(1.e-24,cx-cz-ex+ez))
			if ey-ez < radius:front = minf(front,(cy-cz-radius)/maxf(1.e-24,cy-cz-ey+ez))
			if turn != Vector3.ZERO:
				front = maxf(front,_turn_step(saved_x,saved_y,saved_z,end_x,end_y,end_z,n,turn,radius))
			duration += (1.-duration)*clampf(front,.0,step)
			break
		duration = next
		if duration >= 1.:
			safe_fraction = 1.
			return false
		n = sep / distance
		if iterations == budget:exhausted = true
	safe_fraction = duration
	x = base_x.lerp(end_x,duration)
	y = base_y.lerp(end_y,duration)
	z = base_z.lerp(end_z,duration)
	uv = _closest(x,y,z)
	var origin := b0.lerp(b0_next,duration)
	var wa := x.lerp(y,uv.x)
	var wb := z*uv.y
	point_a = origin + wa
	point_b = origin + wb
	normal = _plane(x,y,z,uv,(wa-wb).normalized())
	# Block the inward component of the *whole* proposed segment at the
	# contact plane. A signed endpoint gap alone would miss a pass-through.
	var end_min := minf(end_x.dot(normal),end_y.dot(normal))-maxf(.0,end_z.dot(normal))
	var mobility := mobility_a + mobility_b
	if mobility > .0:
		var depth := maxf(.0,radius-end_min)
		# A rotating link can dip a far end through a fixed plane while
		# grazing only lightly. Use the turning bound to avoid overreaction.
		if depth > eps:
			var slope := _tilt(x,y,z,end_x,end_y,end_z,uv,normal,maxf(eps,wa.distance_to(wb)))
			if slope.is_finite() and slope.length_squared()>1.e-12:
				depth = minf(depth,_turn_step(x,y,z,end_x,end_y,end_z,normal,slope,radius,true))
		var correction := normal * depth
		delta_a = correction * (mobility_a/mobility)
		delta_b = -correction * (mobility_b/mobility)
	return true
