# SPDX-License-Identifier: MIT
extends RefCounted
## The wire format only needs ASCII identifiers, decimal numbers and booleans.
## Bound depth BEFORE parsing. Reject duplicate keys, trailing commas and
## non-JSON numbers instead of silently accepting engine-specific extensions.
const LIMIT := 8192
const TOKEN := r'\G(?:[ \t\r\n]+|[{}\[\],:]|"[a-z_]{1,32}"|true|false|null|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)'

static func parse(text: String) -> Dictionary:
	if text.length() > LIMIT or text.to_utf8_buffer().size() > LIMIT:
		return {"error":"too_large"}
	var scanner := RegEx.new()
	if scanner.compile(TOKEN) != OK:
		return {"error":"internal"}
	var at := 0
	var parents: Array[Dictionary] = []
	var last := ""
	while at < text.length():
		var part := scanner.search(text,at)
		if not part or part.get_start() != at:
			return {"error":"syntax"}
		at = part.get_end()
		var token := part.get_string()
		if token[0] in [" ","\t","\n","\r"]:
			continue
		match token:
			"[","{":
				if parents.size() == 3:
					return {"error":"depth"}
				parents.append({})
			"]","}":
				if parents.is_empty() or last == ",":
					return {"error":"syntax"}
				parents.pop_back()
			":":
				if parents.is_empty() or not last.begins_with('"'):
					return {"error":"syntax"}
				if parents.back().has(last):
					return {"error":"duplicate"}
				parents.back()[last] = true
			_:
				if token[0] in "0123456789-":
					if token.length() > 24 or (at < text.length() and text[at] not in " \t\r\n,]}"):
						return {"error":"syntax"}
					if not is_finite(token.to_float()):
						return {"error":"number"}
		last = token
	var parser := JSON.new()
	if not parents.is_empty() or parser.parse(text) != OK:
		return {"error":"syntax"}
	return {"value":parser.data}
