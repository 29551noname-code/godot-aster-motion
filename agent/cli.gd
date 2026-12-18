# SPDX-License-Identifier: MIT
extends SceneTree
## One JSON reply. Use --no-header for automation. The process never evaluates
## input, selects a script by name or opens a path supplied by a model.
const Agent := preload("res://addons/aster_motion/agent/motion_agent.gd")
const EXAMPLES := {
	"agent/examples/describe.json":"res://agent/examples/describe.json",
	"agent/examples/validate.json":"res://agent/examples/validate.json",
	"agent/examples/walk.json":"res://agent/examples/walk.json"
}

func _run(args: PackedStringArray) -> Dictionary:
	if args.size() == 1 and args[0] == "--stdin":
		if not OS.has_method("read_buffer_from_stdin"):
			return Agent.failure("stdin_unavailable")
		# Single JSON document. The writer closes the pipe to terminate it.
		var bytes := PackedByteArray()
		while bytes.size() <= Agent.Wire.LIMIT:
			# Some Windows builds keep the requested length on a partial
			# read. One-byte reads have no unused tail and the cap is small.
			var block: PackedByteArray = OS.call("read_buffer_from_stdin",1)
			if block.is_empty():
				break
			bytes.append_array(block)
		return Agent.request_bytes(bytes)
	if args.size() != 2:
		return Agent.failure("usage")
	if args[0] == "--json":
		return Agent.request_json(args[1])
	if args[0] == "--request" and EXAMPLES.has(args[1]):
		var file := FileAccess.open(EXAMPLES[args[1]],FileAccess.READ)
		if file == null:
			return Agent.failure("example")
		return Agent.request_bytes(file.get_buffer(Agent.Wire.LIMIT + 1))
	return Agent.failure("usage")

func _initialize() -> void:
	var reply := _run(OS.get_cmdline_user_args())
	print(JSON.stringify(reply))
	if reply.ok:
		quit(0)
	elif reply.error.code in ["usage","example","internal","stdin_unavailable"]:
		quit(2)
	else:
		quit(1)
