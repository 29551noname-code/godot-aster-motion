extends RefCounted
## Optional biped layout for kinetic_field.gd and kinetic_layers.gd.
## Five trunk spans (chest, waist, collar, pelvis, head) followed by
## two six-span sides (upper arm, forearm, palm, thigh, shin, foot).
## Skin lanes share response.gd's interleaved left/right muscle order.
const Field = preload("kinetic_field.gd")
const Layers = preload("kinetic_layers.gd")
const OWNERS := [-1,-1,-1,-1,-1,0,0,0,2,2,2,1,1,1,3,3,3]
const REGIONS := [1,1,0,5,1,2,4,4,5,7,7,2,4,4,5,7,7]
var field := Field.new()
var layers := Layers.new()
var drive := PackedFloat32Array()
var pressure := PackedFloat32Array()
var ready := false

func _init():
	drive.resize(16)
	pressure.resize(16)
	var links := PackedInt32Array()
	for side in 2:
		for edge in [[0,1],[0,2],[0,3],[2,4],[3,4],[5,6],[5,7],[6,7],[1,6]]:
			links.push_back(2 * edge[0] + side)
			links.push_back(2 * edge[1] + side)
	layers.configure(16, links)

## Adjacent joints and hip/thigh intersections have permanent anatomical
## overlap. Never treat them as free-body pairs. Exact grasp solvers can
## request exclusive ownership of the four pairings across the wrists.
static func contacts(exclusive_hands: bool = false) -> PackedInt32Array:
	var pairs := PackedInt32Array()
	for base in [5,11]:
		for limb in range(base, base+3):
			for other in [0,1,2,3,4,8,9,10,14,15,16]:
				if limb == base and other in [2,4]:
					continue
				pairs.append(limb)
				pairs.append(other)
		for leg in [base+4,base+5]:
			for other in [0,1,4]:
				pairs.append(leg)
				pairs.append(other)
	for left in [5,6,7,8,9,10]:
		var right := 11 if left < 8 else 14
		for other in range(right, right+3):
			if exclusive_hands and left in [6,7] and other in [12,13]:
				continue
			pairs.append(left)
			pairs.append(other)
	return pairs

func configure(radii: PackedFloat32Array, exclusive_hands: bool = false) -> bool:
	ready = field.configure(radii, OWNERS, contacts(exclusive_hands))
	reset()
	return ready

## Start a new sample, optionally evaluate the field, then load contacts.
## A skipped prediction must not consume the previous sample's risk.
func begin() -> void:
	field.valid = false
	drive.fill(0.0)
	pressure.fill(0.0)

func reset() -> void:
	field.reset()
	layers.reset()
	begin()

## Pressures and anticipation from different constraints on one area
## combine by maximum. A resting surface does not accumulate energy.
func load_span(i: int, activity: float, touch := 0., trunk_side: int = -1) -> void:
	if i < 0 or i >= 17 or not is_finite(activity + touch):
		return
	var k: int = 2 * REGIONS[i]
	var side := 0 if i < 11 else 1
	if i < 5:
		if trunk_side < 0:
			_mark(k, activity * 0.5, touch * 0.5)
			_mark(k + 1, activity * 0.5, touch * 0.5)
			return
		side = mini(1, trunk_side)
	_mark(k + side, activity, touch)
	if i in [5,11]:
		_mark(6 + side, 0.70 * activity, touch * 0.70)
		_mark(side, 0.60 * activity, touch * 0.47)
	elif i in [8,14]:
		_mark(12 + side, 0.67 * activity, touch * 0.67)

func _mark(lane: int, activity: float, touch: float) -> void:
	drive[lane] = maxf(drive[lane], minf(1., activity))
	pressure[lane] = maxf(pressure[lane], minf(1., touch))

func finish(dt: float) -> bool:
	if not ready:
		return false
	if field.valid:
		for i in 17:
			if field.risk[i] > 0.001:
				load_span(i, field.risk[i] * 0.16)
	return layers.advance(dt, drive, pressure)
