# SPDX-License-Identifier: MIT
extends RefCounted
## Orthographic instrument illustration. The side grid tracks the material
## coordinates of the measured elliptical cylinder. All parts are generated.
const SCALE := 5100.
const CX := 377.
const DECK := 453.
const GOLD := Color("ffac64")
const MINT := Color("5df4ca")
const STEEL := Color("7493a6")
var g

func _init(canvas:Control) -> void:
	g=canvas

func line(a:Vector2,b:Vector2,c:Color,w:=1.) -> void:
	g.draw_line(a,b,c,w,true)

func ring(x:float,y:float,rx:float,ry:float,color:Color,w:=1.,begin:=0.,end:=TAU) -> void:
	var pts:=PackedVector2Array()
	for i in 65:
		var a:=lerpf(begin,end,i/64.)
		pts.append(Vector2(x+rx*cos(a),y+ry*sin(a)))
	g.draw_polyline(pts,color,w,true)

func disc(x:float,y:float,rx:float,ry:float,top:Color,bottom:Color) -> void:
	var pts:=PackedVector2Array()
	var colors:=PackedColorArray()
	for i in 80:
		var a:=TAU*i/80.
		pts.append(Vector2(x+rx*cos(a),y+ry*sin(a)))
		colors.append(top.lerp(bottom,.5+.5*sin(a)))
	g.draw_polygon(pts,colors)

func wall(x:float,y:float,h:float,r:float,ry:float,tint:Color,low:Color,metal:=false) -> void:
	# Share neighbouring edge colours for continuous cylindrical highlights.
	var prev:=Vector2.ZERO
	var upper:=Color.WHITE
	var lower:=Color.WHITE
	for i in 49:
		var a:=PI*i/48.
		var u:=-cos(a)
		var p:=Vector2(x+u*r,y+sin(a)*ry)
		var diffuse:=.19+.70*maxf(0.,sin(a+.36))
		var spec:=.30*exp(-pow((u+.61)*9.,2.))+.16*exp(-pow((u-.78)*11.,2.))
		if metal:spec+=.19*exp(-pow((u+.03)*5.,2.))
		var c:=Color(tint.r*diffuse,tint.g*diffuse,tint.b*diffuse).lightened(spec)
		var d:=low.lerp(c,.28).lightened(.46*spec)
		if i>0:
			var down:=Vector2(0.,h)
			g.draw_polygon(PackedVector2Array([prev,p,p+down,prev+down]),PackedColorArray([upper,c,d,lower]))
		prev=p
		upper=c
		lower=d

func piston(x:float,y:float,height:float,r:float) -> void:
	wall(x,y,height,r,r*.22,Color("839fae"),Color("213749"),true)
	disc(x,y,r,r*.22,Color("c7d6d7"),Color("556d80"))
	ring(x,y,r,r*.22,Color("a4b9c5"),1.2)
	ring(x,y+height,r,r*.22,Color("07171f"),2.,0.,PI)

func base() -> void:
	for i in range(5,0,-1):
		disc(CX,501.,245.+i*12.,39.+i*4.,Color("00050918"),Color("00060d19"))
	wall(CX,DECK,27.,236.,53.,Color("4b6879"),Color("081822"),true)
	ring(CX,DECK+23.,236.,53.,Color("587487"),1.,0.,PI)
	ring(CX,DECK+12.,236.,53.,Color("0c1e26"),5.,0.,PI)
	ring(CX,DECK+12.,236.,53.,Color("57dcc0"),1.3,.22,2.61)
	disc(CX,DECK,236.,53.,Color("243e51"),Color("7c97a4"))
	ring(CX,DECK,236.,53.,Color("a9bbbe"),1.4)
	disc(CX,DECK,227.,51.,Color("162835"),Color("203948"))
	for r in [222.,207.,197.]:ring(CX,DECK,r,r*.222,Color("547385"),1.)
	for i in 32:
		var t:=i*TAU/32.
		var dir:=Vector2(cos(t),.222*sin(t))
		line(Vector2(CX,DECK)+dir*float(208 if i%4==0 else 215),Vector2(CX,DECK)+dir*222.,Color("82999e"))
	for dx in [-218.,218.]:
		disc(CX+dx,DECK,5.,2.,Color("020c13"),STEEL)

func gel(sim,top:float,r:float,ry:float) -> void:
	for t in [9.,4.,1.]:
		disc(CX,DECK,r+t,ry+t*.6,Color("00060948"),Color("08131775"))
	wall(CX,top,DECK-top,r,ry,Color("3bd6bd"),Color("045765"))
	disc(CX,top,r,ry,Color("238c92"),Color("9effe4"))
	for j in range(1,7):
		var y:=lerpf(top,DECK,j/7.)
		ring(CX,y,r,ry,Color("a4ffe375"),1.15,0.,PI)
	for i in range(1,14):
		var a:=i*PI/14.
		var x:=CX+r*cos(a)
		var y:=ry*sin(a)
		line(Vector2(x,top+y),Vector2(x,DECK+y),Color("c2fff56d"))
		if i%2==1:
			for j in [2,4,6]:
				g.draw_circle(Vector2(x,lerpf(top,DECK,j/7.)+y),1.5,Color("bdffefd4"))
	for dx in [-1.,1.]:
		line(Vector2(CX+dx*r,top),Vector2(CX+dx*r,DECK),Color("7cfde0"),1.6)
	ring(CX,DECK,r,ry,Color("29abaf"),3.,0.,PI)
	ring(CX,DECK-3.,r,ry,Color("73fddd"),1.3,0.,PI)
	ring(CX,top,r,ry,Color("b7fff1"),2.)
	for px in [3.,9.]:
		ring(CX,top+px,r,ry,Color("0432455e"),px*.83,0.,PI)
	var glare:=CX-r*.66
	line(Vector2(glare,top+ry*.75+14.),Vector2(glare,DECK+ry*.75-12.),Color("aaffec54"),5.)
	line(Vector2(glare-7.,top+ry*.70+13.),Vector2(glare-7.,DECK+ry*.70-48.),Color("bdfbec79"),2.)
	# A faint outline makes the lateral expansion visible at full load.
	if sim.width>.061:
		var rest:=.030*SCALE
		for side in [-1.,1.]:
			var x:float=CX+side*rest
			var y:=top+ry+8.
			while y<DECK-8.:
				line(Vector2(x,y),Vector2(x,y+3.),Color("dcfff360"))
				y+=8.

func cap(head:float,face:float) -> void:
	# Movable yoke, compressible pad, polished pressure plate.
	var x:=CX+.054*SCALE
	var y:=head+14.
	g.draw_rect(Rect2(CX+168.,y-6.,x-CX-168.,14.),Color("263e50"))
	line(Vector2(CX+168.,y-5.),Vector2(x,y-5.),Color("7893a2"),2.)
	wall(CX,head+24.,face-head-24.,195.,42.5,Color("ffa857"),Color("c85132"))
	ring(CX,head+27.,195.,42.5,Color("ac5138"),3.,0.,PI)
	ring(CX,face-5.,195.,42.5,Color("ffcc88"),1.6,0.,PI)
	ring(CX,face,195.,42.5,Color("ffe0a6"),2.,0.,PI)
	piston(CX,head,24.,203.)
	ring(CX,head+9.,203.,44.66,Color("21303f"),3.,0.,PI)
	ring(CX,head+12.,203.,44.66,Color("a3bac1"),1.,0.,PI)
	disc(CX,head,191.,41.,Color("203441"),Color("597589"))
	ring(CX,head,187.,40.,STEEL)
	ring(CX,head,115.,25.,Color("1a3542"),4.)
	disc(CX,head-2.,99.,22.,Color("0e222b"),Color("a4b9c6"))
	for d in [-1.,1.]:
		disc(CX+154.*d,head,12.,5.,Color("112430"),STEEL)
		disc(CX+154.*d,head,8.,3.,Color("1e3948"),Color("293c49"))
	wall(CX,110.,head-115.,72.,14.,Color("829aa8"),Color("203646"),true)
	ring(CX,head-5.,72.,14.,Color("a3b8bf"),1.2,0.,PI)
	for j in [0.,5.]:ring(CX,head-14.-j,72.,14.,Color("263b4c"),1.5,0.,PI)
	wall(CX,114.,10.,82.,14.,Color("3b5462"),Color("192b38"),true)
	ring(CX,124.,82.,14.,Color("708b98"),1.5,0.,PI)
	# The crosshead closes the guide rails above the moving shaft.
	g.box(Rect2(CX-195.,108.,390.,19.),Color("253e4b"),Color("476170"),5)
	line(Vector2(CX-182.,111.),Vector2(CX+182.,111.),Color("7891a3"))
	for side in [-1.,1.]:
		var hub:=Vector2(CX+side*179.,118.)
		g.draw_circle(hub,5.,Color("0a1b23"))
		g.draw_circle(hub,3.,STEEL)
	disc(CX,113.,79.,9.,Color("556e7a"),Color("1d3442"))
	ring(CX,113.,79.,9.,Color("66828f"))
	for j in 5:
		var q:=Vector2(CX-22.+j*10.,116.)
		line(q,q+Vector2(4.,-5.),GOLD,2.)

func ribbon(strip) -> void:
	var a:=PackedVector2Array()
	var b:=PackedVector2Array()
	var c:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var triangles:=PackedVector2Array()
	var colors:=PackedColorArray()
	for i in strip.n+1:
		var p:Vector3=strip.points[i]
		var w:Vector3=strip.across[i]*strip.half_width(i)
		var xy:=Vector2(CX+(p.x+.12*p.z)*SCALE,521.-p.y*SCALE)
		var d:=Vector2(w.x+.12*w.z,-w.y)*SCALE
		a.append(xy-d)
		b.append(xy+d)
		c.append(xy)
	for i in strip.n:
		var u:=.045+.20*(.5+.5*cos(i*1.27+strip.across[i].x))
		var shade:=Color("ffc679").darkened(u)
		for tri in [PackedVector2Array([a[i],b[i],b[i+1]]),PackedVector2Array([a[i],b[i+1],a[i+1]])]:
			if absf((tri[1]-tri[0]).cross(tri[2]-tri[0]))>.001:
				# The projected strip already has triangles. Feeding an almost
				# edge-on triangle through a second polygon triangulator loses
				# precision at screen coordinates on some renderers.
				for p in tri:
					indices.append(triangles.size())
					triangles.append(p)
					colors.append(shade)
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(g.get_canvas_item(),indices,triangles,colors)
	for i in strip.n:
		if i%3==1:
			line(a[i].lerp(b[i],.26),b[i].lerp(a[i],.26),Color("8d412d"),2.4)
	g.draw_polyline(a,Color("ffe8ae"),1.35,true)
	g.draw_polyline(b,Color("f88650"),1.35,true)
	line(a[-1],b[-1],Color("ffe4b7"),2.2)
	g.draw_circle(c[0],11.,Color("192837"))
	g.draw_circle(c[0],8.,STEEL)
	g.draw_circle(c[0],4.,Color("1b2b39"))
	line(Vector2(621.,522.),Vector2(765.,522.),Color("6f7b7c"),1.4)
	for i in 14:
		var x:=628.+i*10.
		line(Vector2(x,526.),Vector2(x-5.,531.),Color("44525c"))

func paint(sim,sample) -> void:
	for i in 18:
		var y:=122.+i*24.
		for j in 31:
			g.draw_circle(Vector2(69.+24.*j,y),.85,Color("243b44"))
	for y in [343.,370.,402.,440.,491.,548.]:
		line(Vector2(66.,y),Vector2(790.,y),Color("263d4437"))
	for direction in [-1.,1.]:
		var x:float=CX+direction*179.
		wall(x,119.,322.,9.,3.,Color("395261"),Color("0d212c"),true)
		wall(x,411.,18.,16.,6.,Color("384f60"),Color("1d3440"),true)
	base()
	var top:float=DECK-sample.height*SCALE
	gel(sample,top,.5*sample.width*SCALE,.112*sample.depth*SCALE)
	var face:float=DECK-sample.pad.plane*SCALE
	var head:float=DECK-(sim.HEIGHT-sim.command)*SCALE-88.
	cap(head,face)
	ribbon(sim.ribbon)
	# Height ruler follows the solved sample surface.
	var x:=104.
	line(Vector2(x,top),Vector2(x,DECK),Color("5f9896"))
	for yy in [top,DECK]:
		line(Vector2(x-8.,yy),Vector2(x+22.,yy),MINT,1.4)
	for j in 7:
		var y:=DECK-j*SCALE*.005
		if y>top+4.:line(Vector2(x-5.,y),Vector2(x+5.,y),Color("629491"))
	g.draw_rect(Rect2(56.,(top+DECK)*.5-15.,106.,30.),Color("102631"))
	g.text_at(61.,(top+DECK)*.5+6.,"%.1f mm"%(sample.height*1000.),17,MINT)
	g.text_at(630.,560.,"Travel marker",14,Color("c9ad8e"))
