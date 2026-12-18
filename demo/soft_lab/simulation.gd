# SPDX-License-Identifier: MIT
extends RefCounted
## Bench coordinates use metres. Both samples receive the same displacement
## so switching between them does not reset the solution or its history.
const Volume = preload("res://addons/aster_motion/patch_volume.gd")
const Support = preload("res://addons/aster_motion/patch_support.gd")
const Strip = preload("res://addons/aster_motion/drape_strip.gd")
const DT := 1. / 120.
const WIDTH := .060
const HEIGHT := .034
const TRAVEL := .012
const GAP := .003
const HISTORY := 240
const PERIOD := 4.
const REST_ML := PI * .25 * WIDTH * WIDTH * HEIGHT * 1.e6

class Sample:
	var volume := Volume.new()
	var pad := Support.new()
	var conserved := true
	var width := WIDTH
	var height := HEIGHT
	var depth := WIDTH
	var ratio := 1.
	var compression := PackedFloat32Array()
	var give := PackedFloat32Array()

	func configure(lock:bool) -> bool:
		conserved=lock
		compression.resize(HISTORY)
		give.resize(HISTORY)
		# The cross-section is elliptical. Its volume ratio is
		# (1+dx/W)(1+dy/H)(1+dz/W). Each mixed term uses a determinant.
		var rows:=[]
		for i in 12:rows.append([0.,0.,0.])
		var triples:=[]
		var values:=[]
		if lock:
			rows[0][0]=1./WIDTH
			rows[4][1]=1./HEIGHT
			rows[8][2]=1./WIDTH
			triples=[0,4,14,0,8,13,4,8,12,0,4,8]
			values=[1./(WIDTH*HEIGHT),-1./(WIDTH*WIDTH),1./(HEIGHT*WIDTH),1./(WIDTH*HEIGHT*WIDTH)]
		if not volume.configure(15,rows,triples,values):return false
		if not volume.mobility(0,.009*Vector3.RIGHT,Vector3.ZERO):return false
		if not volume.mobility(2,.009*Vector3.BACK,Vector3.ZERO):return false
		volume.basis[12]=Vector3.RIGHT
		volume.basis[13]=Vector3.UP
		volume.basis[14]=Vector3.BACK
		return pad.configure(volume,HEIGHT*Vector3.UP,Vector3.UP,[[0,[0.,HEIGHT,0.],[4],[1.]]])

	func solve(command:float,slot:int) -> bool:
		# Refill the unconstrained pose. Only the support carries inertia.
		for i in [0,4,8]:volume.basis[i]=Vector3.ZERO
		if not volume.mobility(1,Vector3.UP*.008,Vector3.ZERO):return false
		if not volume.project() or not pad.advance(DT,command,.00265):return false
		# Hold the solved surface height and refine only the radial terms.
		if conserved:
			if not volume.mobility(1,Vector3.ZERO,Vector3.ZERO):return false
			if not volume.project(1.,4,.012):return false
		width=WIDTH+volume.basis[0].x
		height=HEIGHT+volume.basis[4].y
		depth=WIDTH+volume.basis[8].z
		ratio=width*height*depth/(WIDTH*HEIGHT*WIDTH)
		if slot>=0:
			compression[slot]=pad.compression
			give[slot]=pad.deflection
		return is_finite(ratio) and height>0. and width>0. and depth>0.

var locked := Sample.new()
var free := Sample.new()
var ribbon := Strip.new()
var clock := 0.
var head := 0
var step_count := 0
var command := -GAP
var speed := 0.
var error := ""

func start() -> bool:
	if not locked.configure(true) or not free.configure(false):return false
	if not ribbon.configure(14,.059,.006):return false
	ribbon.thickness=.0004
	ribbon.drag=7.
	ribbon.gravity=Vector3.DOWN*2.8
	return true

func automatic() -> float:
	var u:=fposmod(clock,PERIOD)
	var first:=smoothstep(.14,.83,u)*(1.-smoothstep(1.32,1.61,u))
	var second:=smoothstep(2.1,2.43,u)*(1.-smoothstep(2.81,2.99,u))
	return first+.64*second

func step(target:float) -> bool:
	if not is_finite(target) or target<0. or target>1.:
		error="stroke"
		return false
	clock+=DT
	# Limit actuator velocity. Releasing it leaves the pad free to rebound.
	var old:=command
	var desired:=lerpf(-GAP,TRAVEL,target)
	command=move_toward(command,desired,DT*(.075 if command<desired else .145))
	var previous:=speed
	speed=(command-old)/DT
	var slot:=head if step_count%2==0 else -1
	if not locked.solve(command,slot) or not free.solve(command,slot):
		error="sample"
		return false
	if slot>=0:head=(head+1)%HISTORY
	# The marker is pinned to the moving head. The short lateral impulse
	# indicates acceleration. The floor and inertia are solved by DrapeStrip.
	var anchor:=Vector3(.054,.062-command,0.)
	var draft:=Vector3(.21*sin(clock*4.)+clampf((speed-previous)*31.,-3.,3.),0.,.12*cos(clock*3.))
	if not ribbon.advance(DT,anchor,Vector3(.38,-1.,0.),Vector3(1.,.38,0.),draft,0.,.18*sin(clock*2.)):
		error="ribbon"
		return false
	step_count+=1
	return true
