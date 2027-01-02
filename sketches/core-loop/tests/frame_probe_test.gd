# guards: tools/frame_probe.gd watch
# guards: tools/frame_probe.gd _place_markers
extends SceneTree

# A watcher beside every node made each measured picture twice as long: only a node with a _process or
# _physics_process of its own, or inherited from its base script, gets one.

const FrameProbe := preload("res://tools/frame_probe.gd")
const T := preload("res://tests/support/t.gd")
const CHAINS := 10
const PLAIN := CHAINS * 5


class Draws extends Node:
	func _process(_delta: float) -> void:
		pass


class Steps extends Node:
	func _physics_process(_delta: float) -> void:
		pass


# Has no step of its own in its script, only the one it inherits.
class Heir extends Draws:
	pass


func _initialize() -> void:
	var t := T.new("frame_probe_test")
	var game := Node.new()
	root.add_child(game)

	# PLAIN nodes with nothing to run, three levels deep: ten chains of five.
	var deepest: Array[Node] = []
	for _i in CHAINS:
		var top := _plain(game)
		var mid := _plain(top)
		for _j in 3:
			deepest.append(_plain(mid))
	deepest[0].get_parent().add_child(Draws.new())
	game.get_child(1).add_child(Steps.new())
	game.add_child(Heir.new())
	await process_frame

	var probe := FrameProbe.new()
	probe.watch(game, "", false)
	var markers := _markers(game)
	var _seen := t.check("one watcher for each node with work of its own, none for the %d without" % PLAIN, markers == 3, "%d Marker children" % markers)
	_seen = t.check("the probe counts the same", probe.get("watchers") == 3, "watchers %s" % str(probe.get("watchers")))
	probe.write()
	quit(t.verdict())


func _plain(parent: Node) -> Node:
	var node := Node3D.new()
	parent.add_child(node)
	return node


func _markers(node: Node) -> int:
	var count := 0
	for child in node.get_children():
		count += int(child is FrameProbe.Marker) + _markers(child)
	return count
