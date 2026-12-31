extends SceneTree
# smoke: timeout=60s

# A line of fuel drums goes off one after another. Three rows that set each other off, with a fuse:
#   the first is broken, the next stands until its fuse has burned, then the third follows, and none comes twice;
#   a row without a fuse still takes its neighbour along at once;
#   a drum with a blast hurts the machine beside it once and not the one farther off;
#   a shot by the player's own hand breaks a piece that a roll would break, and one that a companion fires does not;
#   drums that go off close together flash once, and not at all for a player who asked for fewer flashes;
#   the park is torn down while a fuse burns, and nothing in the next one breaks.
#   a drum that goes off leaves its hull open and low on the ground, throws its lid higher than the ball rolls, and the lid lands flat.
# And in the rows of world 1's two parks every line reaches its last piece from either end.

const Destructibles := preload("res://src/world/destructibles.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const BLAST_M := 6.0
const TICK := 1.0 / 60.0
const FUSE_S := 0.09

var _t := preload("res://tests/support/t.gd").new("fuse_line_test")


class Machine extends Node3D:
	var hp := 100.0
	var half_height := 0.0
	var last_damage_source := ""
	var kind := "chaser"

	func is_dead() -> bool:
		return hp <= 0.0

	func knock(_way: Vector3, _force: float) -> void:
		pass

	func take_damage(amount: float) -> void:
		hp -= amount


func _check(label: String, passed: bool, detail := "") -> void:
	var _ok: Variant = _t.check(label, passed, detail)


func _initialize() -> void:
	_run.call_deferred()


func _row(id: String, x: float, sets_off: Array, fuse_s: float) -> Dictionary:
	return {"id": id, "tier": 1, "at": [x, 1.0, 0.0], "size": [1.7, 2.0, 1.7], "sets_off": sets_off, "fuse_s": fuse_s}


func _build(mod: Destructibles, rows: Array) -> void:
	mod.build(rows, {"root": root, "no_visuals": true})
	mod.finish_build()


func _break(mod: Destructibles, id: String) -> void:
	var _hit := mod.hit_piece(id, "damage", INF, Vector3.ZERO, Vector3.RIGHT, 0.0)


func _wait(mod: Destructibles, seconds: float) -> void:
	for i in ceili(seconds / TICK):
		mod.on_ball(Vector3(0.0, 500.0, 0.0), Vector3.ZERO, 1, TICK)


func _broken(mod: Destructibles, ids: Array) -> int:
	return ids.filter(func(id: String) -> bool: return mod.state_of(id) == "shattered").size()


func _run() -> void:
	var mod := Destructibles.new()
	root.add_child(mod)
	var line := ["a", "b", "c"]
	var rows := [_row("a", 0.0, ["b"], FUSE_S), _row("b", 40.0, ["a", "c"], FUSE_S), _row("c", 80.0, ["b"], FUSE_S)]
	_build(mod, rows)
	var breaks: Array[int] = [0]
	var _err := mod.piece_shattered.connect(func(_bounds: AABB) -> void: breaks[0] += 1)
	_break(mod, "a")
	_check("only the first goes at once", _broken(mod, line) == 1, "%d broken" % _broken(mod, line))
	_wait(mod, FUSE_S + TICK)
	_check("then the second, alone", _broken(mod, line) == 2, "%d broken" % _broken(mod, line))
	_wait(mod, FUSE_S + TICK)
	_check("then the third", _broken(mod, line) == 3, "%d broken" % _broken(mod, line))
	_wait(mod, 1.0)
	_check("and each only once", breaks[0] == 3, "%d breaks" % breaks[0])

	_build(mod, [_row("a", 0.0, ["b"], 0.0), _row("b", 40.0, [], 0.0)])
	_break(mod, "a")
	_check("without a fuse both go at once", _broken(mod, ["a", "b"]) == 2)

	_build(mod, rows)
	_break(mod, "a")
	_build(mod, rows)
	_wait(mod, 1.0)
	_check("a fuse does not burn on into the next park", _broken(mod, line) == 0, "%d broken" % _broken(mod, line))
	_blast(mod)
	_shot(mod)
	_lid(mod)
	mod.teardown()
	mod.free()
	_flash()
	_park_lines("park_flume", 14)
	_park_lines("park_dam", 6)
	quit(_t.verdict())


func _machine(x: float) -> Machine:
	var machine := Machine.new()
	machine.add_to_group("enemy")
	root.add_child(machine)
	machine.position = Vector3(x, 0.0, 0.0)
	return machine


func _blast(mod: Destructibles) -> void:
	var near := _machine(BLAST_M - 1.5)
	var far := _machine(BLAST_M + 1.5)
	var drum := _row("a", 0.0, [], 0.0)
	drum["blast_m"] = BLAST_M
	_build(mod, [drum])
	_break(mod, "a")
	_wait(mod, 1.0)
	_check("the drum hurts the machine beside it, once", is_equal_approx(near.hp, 100.0 - Destructibles.DRUM_DAMAGE), "%.0f" % near.hp)
	_check("and not the one farther off", far.hp == 100.0, "%.0f" % far.hp)
	near.free()
	far.free()


func _shot(mod: Destructibles) -> void:
	var heavy := _row("heavy", 80.0, [], 0.0)
	heavy["tier"] = 2
	var gate := _row("gate", 120.0, [], 0.0)
	gate["only_by"] = "slam"
	var grate := _row("grate", 160.0, [], 0.0)
	grate["drop_mps"] = 10.0
	var plate := _row("plate", 200.0, [], 0.0)
	plate["break_by"] = "slam"
	var rows := [_row("a", 0.0, [], 0.0), heavy, gate, grate, plate]
	for row: Dictionary in rows:
		row["shot_breaks"] = true
	_build(mod, rows + [_row("boss_part", 240.0, [], 0.0)])
	var _own := mod.on_damage(Vector3(-0.9, 1.0, 0.0), 1.0, 5.0, Destructibles.BY_ITSELF, Vector3.RIGHT)
	_check("a companion's shot leaves it whole", _broken(mod, ["a"]) == 0)
	for x: float in [0.0, 80.0, 120.0, 160.0, 200.0, 240.0]:
		var _hit := mod.on_damage(Vector3(x - 0.9, 1.0, 0.0), 1.0, 5.0, "damage", Vector3.RIGHT)
	_check("the player's own shot breaks it", _broken(mod, ["a"]) == 1)
	_check("but nothing heavier, and nothing that asks for a slam or a drop", _broken(mod, ["heavy", "gate", "grate", "plate"]) == 0)
	_check("nor a light piece that some fight or event built", _broken(mod, ["boss_part"]) == 0)


# The Flume's own drum row, drawn.
func _lid(mod: Destructibles) -> void:
	var row: Dictionary = {}
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	for each: Dictionary in park["destructible_rows"]:
		if row.is_empty() and float(each.get("blast_m", 0.0)) > 0.0:
			row = each.duplicate(true)
	row["at"] = [0.0, 1.16, 0.0]
	row["sets_off"] = []
	var slope := func(x: float, _z: float) -> float: return 0.4 * x
	mod.build([row], {"root": root, "height": slope})
	mod.finish_build()
	_break(mod, String(row["id"]))
	var lid: Node3D = mod.find_child("Lid", true, false)
	var hull: MeshInstance3D = null
	for each: MeshInstance3D in mod.find_children("Hull", "MeshInstance3D", true, false):
		if each.is_visible_in_tree():
			hull = each
	_check("the open hull stays, low enough to roll over", hull != null and (hull.global_transform * hull.get_aabb()).end.y < 0.5)
	_check("and the lid is loose", lid != null and lid.is_visible_in_tree())
	if lid == null:
		return
	var top := 0.0
	var still := INF
	for i in ceili(2.5 / TICK):
		mod._process(TICK)
		top = maxf(top, lid.global_position.y)
		still = lid.global_position.y
	_check("it flies up", top > 6.0 and top < 12.0, "%.1f m" % top)
	_check("and comes down flat on a slope", absf(still - 0.4 * lid.global_position.x) < 0.3 and absf(lid.global_basis.y.normalized().y) > 0.95, "%.2f m up, %.2f" % [still, lid.global_basis.y.normalized().y])


# Three drums inside a third of a second: one white flash, and none for a player who asked for fewer.
func _flash() -> void:
	for spare: bool in [false, true]:
		var fx := WorldFx.install(root, 1)
		FlashGuard.on = spare
		var flashes := 0
		for i in 3:
			fx.call(&"_on_world_fact", "fuel_drum_blew", Vector3.ZERO)
			var bursts: Dictionary = fx.get(&"_bursts")
			var pool: Array = bursts.get("drum_blink", [])
			for each: GPUParticles3D in pool:
				flashes += int(each.emitting)
				each.emitting = false
			fx.call(&"_process", 0.1)
		FlashGuard.on = false
		_check("no flash at all" if spare else "one flash for three drums", flashes == (0 if spare else 1), "%d" % flashes)
		fx.free()


func _park_lines(map: String, at_least: int) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map))
	var next := {}
	for row: Dictionary in park["destructible_rows"]:
		if row.has("fuse_s"):
			next[row["id"]] = row["sets_off"]
	var lines := {}
	for id: String in next:
		var line := id.rstrip("0123456789")
		lines[line] = int(lines.get(line, 0)) + 1
	_check("%s has lines of them" % map, lines.size() >= at_least, "%d" % lines.size())
	for id: String in next:
		var reached := [id]
		for at: String in reached:
			for other: String in next.get(at, []):
				if other not in reached:
					reached.append(other)
		var line := id.rstrip("0123456789")
		_check("%s sets off its whole line" % id, reached.size() == int(lines[line]), "%d of %d" % [reached.size(), lines[line]])
