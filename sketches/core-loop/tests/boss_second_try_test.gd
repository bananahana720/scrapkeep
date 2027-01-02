extends SceneTree
# guards: src/boss/mind.gd enter_arena
# guards: src/boss/waking.gd exit_arena

# Rule: a boss starts its second fight as it started the first. After a lost fight the same module is entered again,
# so every plain variable of its script, and of the helpers it holds, has to be back where it was.
#
# Evidence limit: the values are changed by hand between two entries, no fight is played. Nodes, and what is in
# an array or a dictionary, are not compared, only how much is in it.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const WORLDS := {2: "waking", 3: "mind"}
const KEPT := {
	"stage_at": "set from outside: where the last scene plays",
	"_trace_enabled": "read once from the environment",
	"rim.above": "a measure of the hall",
	"rim.racing": "a measure of the hall",
}
# What a lost fight may leave in a list: each boss reads other keys of its entries.
const ENTRY := {"hazards": [], "body": null, "vp": null}

var _t := T.new("boss_second_try_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Game = Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	for world: int in WORLDS:
		await _second_try(game, world)
	game.free()
	await physics_frame
	quit(_t.verdict())


func _second_try(game: Game, world: int) -> void:
	var who: String = WORLDS[world]
	# No walk through the park of that world: the arena asks only for its stage.
	var stages: Object = game.ctx.stages
	var flow: Node = game.flow
	game.run.stage = stages.call("last_of", world)
	flow.call("enter_boss", Vector3.ZERO)
	var boss: Node = Harness.module(game, world)
	var script: Script = boss.get_script()
	if not _t.check("world %d is the %s" % [world, who], script.resource_path == "res://src/boss/%s.gd" % who):
		return
	var first := _snapshot(boss)
	_spoil(boss)
	var spoiled := _snapshot(boss)
	var same: Array = first.keys().filter(func(key: String) -> bool: return spoiled[key] == first[key])
	var _spoiled: bool = _t.check("the %s has every variable changed by the first fight" % who, first.size() > 20 and same.is_empty(),
			"%d variables, unchanged %s" % [first.size(), same])
	boss.call("exit_arena")
	await physics_frame
	boss.call("enter_arena", Vector3.ZERO)
	var second := _snapshot(boss)
	var left: Array[String] = []
	for key: String in first:
		if second.get(key) != first[key]:
			left.append("%s %s, was %s" % [key, second.get(key), first[key]])
	var _clean: bool = _t.check("the %s keeps nothing of the first fight in the second" % who, left.is_empty(), "%d left: %s" % [left.size(), "; ".join(left)])
	boss.call("exit_arena")
	await physics_frame


# The boss's own variables by name, and those of its helpers as "helper.name": each with the object that holds it.
func _places(boss: Node) -> Dictionary[String, Object]:
	var out: Dictionary[String, Object] = {}
	for key: String in _own(boss):
		var value: Variant = boss.get(key)
		out[key] = boss
		if value is RefCounted:
			var helper: RefCounted = value
			for inner: String in _own(helper):
				out["%s.%s" % [key, inner]] = helper
	for key: String in out.keys():
		if KEPT.has(key) or _plain(_read(out, key)) == null:
			var _gone := out.erase(key)
	return out


func _read(places: Dictionary[String, Object], key: String) -> Variant:
	return places[key].get(key.get_slice(".", key.count(".")))


func _own(of: Object) -> Array[String]:
	var script: Script = of.get_script()
	if script == null:
		return []
	var base := script.get_base_script()
	var inherited: Array[String] = []
	if base != null:
		for row: Dictionary in base.get_script_property_list():
			inherited.append(row["name"])
	var out: Array[String] = []
	for row: Dictionary in script.get_script_property_list():
		var usage: int = row["usage"]
		var title: String = row["name"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and title not in inherited:
			out.append(title)
	return out


func _snapshot(boss: Node) -> Dictionary[String, Variant]:
	var out: Dictionary[String, Variant] = {}
	var places := _places(boss)
	for key in places:
		out[key] = _plain(_read(places, key))
	return out


func _plain(value: Variant) -> Variant:
	match typeof(value):
		TYPE_ARRAY:
			var list: Array = value
			return list.size()
		TYPE_DICTIONARY:
			var table: Dictionary = value
			return table.size()
		TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR2, TYPE_VECTOR3:
			return value
	return null


func _spoil(boss: Node) -> void:
	var places := _places(boss)
	for key in places:
		var value: Variant = _read(places, key)
		if value is Array:
			var list: Array = value
			list.append(_entry(list))
		elif value is Dictionary:
			var table: Dictionary = value
			table[-1] = null
		else:
			places[key].set(key.get_slice(".", key.count(".")), _other(value))


func _entry(list: Array) -> Variant:
	if not list.is_typed():
		return ENTRY
	return null if list.get_typed_builtin() == TYPE_OBJECT else type_convert(0, list.get_typed_builtin())


func _other(value: Variant) -> Variant:
	match typeof(value):
		TYPE_BOOL:
			return not value
		TYPE_INT:
			return int(value) + 1
		TYPE_FLOAT:
			return float(value) + 1.5 if is_finite(float(value)) else 1.5
		TYPE_VECTOR2:
			var flat: Vector2 = value
			return flat + Vector2.ONE if flat.is_finite() else Vector2.ONE
	var deep: Vector3 = value
	return deep + Vector3.ONE if deep.is_finite() else Vector3.ONE
