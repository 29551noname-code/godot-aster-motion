extends Node
## Attach under a Skeleton3D or set skeleton_path to a sibling.
## In manual mode, step after animation and IK. No bones are written.
signal sampled(frame: Dictionary)
const Driver = preload("skeleton_driver.gd")
@export var skeleton_path := NodePath("..")
@export var mapping: Dictionary = {}
@export var automatic := true:
	set(value):
		automatic = value
		set_process(value)
@export var contact := Vector2.ZERO
@export var grip := Vector2.ZERO

var driver := Driver.new()

func _ready() -> void:
	set_process(automatic)
	if automatic and not driver.valid():
		var target := get_node_or_null(skeleton_path) as Skeleton3D
		if not bind(target, mapping):
			push_warning("Aster Motion: " + driver.error)
			set_process(false)

func bind(rig: Skeleton3D, roles: Dictionary = {}) -> bool:
	var ok := driver.bind(rig, roles)
	set_process(ok and automatic)
	return ok

func reset() -> void:
	driver.reset()

func step(delta: float, support := Vector2.ZERO, grasp := Vector2.ZERO) -> Dictionary:
	if not driver.advance(delta, support, grasp):
		return {}
	var output := driver.response.snapshot()
	sampled.emit(output)
	return output

func _process(delta: float) -> void:
	step(delta, contact, grip)
