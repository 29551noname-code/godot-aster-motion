extends Resource
## Read-only by convention once configured. Rows are continuous controls,
## without a repeated end frame for loops. No per-actor playhead is stored.

var _stride := 0
var _frames := 0
var _data := PackedFloat32Array()

func configure(data: PackedFloat32Array, columns: int) -> bool:
	if columns < 1 or data.size() % columns != 0 or data.size() / columns < 2:
		return false
	for value in data:
		if not is_finite(value):
			return false
	_data = data.duplicate()
	_stride = columns
	_frames = data.size() / columns
	return true

func sample_into(out: PackedFloat32Array, phase: float, loop := true, weight := 1.0) -> bool:
	if _frames < 2 or out.size() != _stride or not is_finite(phase) or not is_finite(weight):
		return false
	var x := fposmod(phase, 1.0) * _frames if loop else clampf(phase, 0.0, 1.0) * (_frames - 1)
	var k := mini(floori(x), _frames - 1)
	var alpha := x - k
	var low := k * _stride
	var high := ((k + 1) % _frames) * _stride
	var blend := clampf(weight, 0.0, 1.0)
	if blend <= 0.0:
		return true
	for i in _stride:
		var value := lerpf(_data[low + i], _data[high + i], alpha)
		out[i] = value if blend >= 1.0 else lerpf(out[i], value, blend)
	return true

func sample(phase: float, loop := true) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_stride)
	if not sample_into(out, phase, loop):
		out.clear()
	return out
