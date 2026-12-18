extends RefCounted
## Per-player aliases for authored motion scores. Never loads a resource path
## or evaluates code. Entries are flattened on save, so no recursion or
## dangling dependencies on renamed phrases are possible.
const Text=preload("motion_text.gd")
const Score=preload("motion_score.gd")
const LIMIT:=32
const NAME_LIMIT:=12
const FORMAT:=1
var _entries:Dictionary={}
var message:=""

func names()->Array:
	return _entries.keys()
func sentence(key:String)->String:
	return _entries.get(key,"")
func forget(key:String)->bool:
	return _entries.erase(key)

# Legacy cancellation aliases stay readable and removable, never executable.
func _reserved(key:String)->bool:
	for stop in ["取消","拒绝","无须","无需","避免"]:
		if stop in key:return true
	return false

func _name(key:String,importing:=false)->bool:
	if not importing and _reserved(key):return false
	if key.length()<2 or key.length()>NAME_LIMIT or key!=Text._normalize(key):return false
	for c in key:
		var u:=c.unicode_at(0)
		if not ((u>=0x3400 and u<=0x9fff) or (u>=65 and u<=90) or (u>=97 and u<=122) or (u>=48 and u<=57)):return false
		if c in "不没勿别莫禁停":return false
	var parts:=Text._split(key)
	return parts.size()==1 and parts[0]==key and not (Text._parse_exact(key) if importing else Text.parse(key)).ok

func expand(raw:String)->String:
	if _entries.is_empty() or raw.length()>Text.MAX_CHARS:return raw
	var parts:=Text._split(Text._normalize(raw))
	var found:=false
	for i in parts.size():
		var key:=parts[i]
		if _entries.has(key) and not _reserved(key):
			parts[i]=_entries[key]
			found=true
	return "，".join(parts) if found else raw

func compile(raw:String)->Dictionary:
	var expanded:=expand(raw)
	var result:=Text.parse(expanded)
	if result.ok:
		var score:=Score.new()
		if not score.build(result.steps):
			return {"ok":false,"steps":[],"error":"整句最多 90 秒，请分开演绎。" if score.error=="too_long" else "请检查动作顺序、方向和停留时间。"}
		result["duration"]=score.duration
		result["expanded"]=expanded
	return result

func remember(key:String,raw:String)->bool:
	message=""
	if not _name(key):
		message="请用 2 到 12 个汉字、字母或数字，避开动作名和连接词。"
		return false
	if _entries.has(key):
		message="这个口令已经用过，请换一个名字。"
		return false
	if _entries.size()>=LIMIT:
		message="已经存了 32 条，请先移除一条。"
		return false
	var data:=compile(raw.strip_edges())
	if not data.ok:
		message=data.error
		return false
	_entries[key]=data.expanded
	return true

func encode()->String:
	# Persist as rows to preserve order and catch duplicate names on import.
	var items:=[]
	for key in _entries:items.append([key,_entries[key]])
	return JSON.stringify({"format":FORMAT,"items":items})

## All-or-nothing import. Keep the existing dictionary on any invalid entry.
func decode(raw:String)->bool:
	if raw.length()>65536:return false
	var parser:=JSON.new()
	if parser.parse(raw)!=OK:return false
	var data:Variant=parser.data
	if not data is Dictionary or data.get("format")!=FORMAT:return false
	var rows:Variant=data.get("items")
	if not rows is Array or rows.size()>LIMIT:return false
	var pending:Dictionary={}
	for row in rows:
		if not row is Array or row.size()!=2 or not row[0] is String or not row[1] is String:return false
		if pending.has(row[0]) or not _name(row[0],true):return false
		var parsed:=Text.parse(row[1])
		if not parsed.ok or not Score.new().build(parsed.steps):return false
		pending[row[0]]=row[1]
	_entries=pending
	message=""
	return true
