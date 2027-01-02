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
	_run()


func _run() -> void:
	var game = Game.new()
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


func _second_try(game, world: int) -> void:
	var who: String = WORLDS[world]
	# No walk through the park of that world: the arena asks only for its stage.
	game.run.stage = game.ctx.stages.last_of(world)
	game.flow.enter_boss(Vector3.ZERO)
	var boss = Harness.module(game, world)
	if not _t.check("world %d is the %s" % [world, who], boss.get_script().resource_path == "res://src/boss/%s.gd" % who):
		return
	var first := _snapshot(boss)
	_spoil(boss)
	var spoiled := _snapshot(boss)
	var same := first.keys().filter(func(key: String) -> bool: return spoiled[key] == first[key])
	_t.check("the %s has every variable changed by the first fight" % who, first.size() > 20 and same.is_empty(),
			"%d variables, unchanged %s" % [first.size(), same])
	boss.exit_arena()
	await physics_frame
	boss.enter_arena(Vector3.ZERO)
	var second := _snapshot(boss)
	var left := []
	for key: String in first:
		if second.get(key) != first[key]:
			left.append("%s %s, was %s" % [key, second.get(key), first[key]])
	_t.check("the %s keeps nothing of the first fight in the second" % who, left.is_empty(), "%d left: %s" % [left.size(), "; ".join(left)])
	boss.exit_arena()
	await physics_frame


# The boss's own variables by name, and those of its helpers as "helper.name".
func _places(boss) -> Dictionary:
	var out := {}
	for key in _own(boss):
		var value = boss.get(key)
		if value is RefCounted and value.get_script() != null:
			for inner in _own(value):
				out["%s.%s" % [key, inner]] = [value, inner]
		else:
			out[key] = [boss, key]
	for key: String in out.keys():
		if KEPT.has(key) or _plain(out[key][0].get(out[key][1])) == null:
			out.erase(key)
	return out


func _own(of: Object) -> Array:
	var script: Script = of.get_script()
	var base := script.get_base_script()
	var inherited := base.get_script_property_list().map(func(row): return row["name"]) if base != null else []
	return script.get_script_property_list().filter(func(row) -> bool:
		return row["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not row["name"] in inherited).map(func(row): return row["name"])


func _snapshot(boss) -> Dictionary:
	var out := {}
	var places := _places(boss)
	for key: String in places:
		out[key] = _plain(places[key][0].get(places[key][1]))
	return out


func _plain(value) -> Variant:
	if value is Array or value is Dictionary:
		return value.size()
	return value if value is bool or value is int or value is float or value is Vector2 or value is Vector3 else null


func _spoil(boss) -> void:
	var places := _places(boss)
	for key: String in places:
		var holder: Object = places[key][0]
		var value = holder.get(places[key][1])
		if value is Array:
			value.append(_entry(value))
		elif value is Dictionary:
			value[-1] = null
		else:
			holder.set(places[key][1], _other(value))


func _entry(list: Array) -> Variant:
	if not list.is_typed():
		return ENTRY
	return null if list.get_typed_builtin() == TYPE_OBJECT else type_convert(0, list.get_typed_builtin())


func _other(value) -> Variant:
	if value is bool:
		return not value
	if value is int:
		return value + 1
	if value is float:
		return value + 1.5 if is_finite(value) else 1.5
	var one = Vector3.ONE if value is Vector3 else Vector2.ONE
	return value + one if value.is_finite() else one
