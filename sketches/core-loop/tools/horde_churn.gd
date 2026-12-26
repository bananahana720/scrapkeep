# old map: only the default; the target file names the park it plays
extends "res://tools/horde_bench.gd"
# Counts who adds nodes to the tree during the measured steps.
var _who := {}


func _initialize() -> void:
	node_added.connect(_count)
	super()


func _count(node: Node) -> void:
	if steps_us == 0:
		return
	var up := node.get_parent()
	var owner_script := ""
	var at := up
	while at != null and owner_script == "":
		var s: Script = at.get_script()
		owner_script = s.resource_path.get_file() if s != null else ""
		at = at.get_parent()
	var mine: Script = node.get_script()
	var key := "%s %s < %s" % [node.get_class(), mine.resource_path.get_file() if mine != null else "", owner_script]
	_who[key] = int(_who.get(key, 0)) + 1


func _finalize() -> void:
	var keys := _who.keys()
	keys.sort_custom(func(a, b): return _who[a] > _who[b])
	for key in keys.slice(0, 25):
		print("CHURN ", _who[key], " ", key)
	super()
