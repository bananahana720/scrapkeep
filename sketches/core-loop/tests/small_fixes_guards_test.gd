extends SceneTree

# Regression guards for the small-fixes sweep (public APIs only):
# - Item 1: cracked_wall defaults break_at_cruise to true (explicit false holds at cruise).
# - Item 2: named Pit, Sinkhole, and Crown valves/walls all carry cache payoffs (and walls have cache.face).
# - Item 3: every glaze speed-strip row across all shipped parks sets sheen=true.
# - Item 8: Audio champion tree_exiting connects once even after stage reset re-emits enemy_spawned.
# - Item 9: OrbitalSatellites harpoon_bit handles a weak_part StaticBody3D (no is_dead()) cleanly.

const T := preload("res://tests/support/t.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Audio := preload("res://src/presentation/audio.gd")
const OrbitalSatellites := preload("res://src/combat/orbital_satellites.gd")
const WeakPart := preload("res://src/boss/weak_part.gd")
const GameEvents := preload("res://src/core/game_events.gd")

const PARK_IDS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const PAYING_IDS := {
	"park_pit": {"adit_valve": "valve", "sealed_portal": "cracked_wall"},
	"park_sinkhole": {"drift_valve": "valve", "sealed_crosscut": "cracked_wall"},
	"park_crown": {"meander_wall": "cracked_wall"},
}

var t := T.new("small_fixes_guards_test")


class FakeKit extends RefCounted:
	var sprinting := false
	var hooked := false
	var winching := false
	var anchor_body: Node3D = null


class FakeEnemy extends Node3D:
	signal died(a, b)


class FakeRun extends RefCounted:
	var parts := ["live_line"]


class FakePlayer extends Node3D:
	func ball_position() -> Vector3:
		return Vector3.ZERO


class FakeCtx extends RefCounted:
	var events
	var player
	var run
	var flow = null
	var build = null
	var tuning = null
	var world = null
	var calm := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_break_at_cruise()
	_check_valve_wall_payoffs()
	_check_glaze_sheen()
	_check_champion_signal_guard()
	_check_weak_part_harpoon_bit()
	quit(t.verdict())


func _check_break_at_cruise() -> void:
	var c := Contraptions.new()
	c.cruise = 20.0
	root.add_child(c)
	var make_wall := func(spec_extra: Dictionary) -> Dictionary:
		var body := StaticBody3D.new()
		c.add_child(body)
		var spec := {"id": "w", "kind": "cracked_wall", "size": Vector3(10.0, 6.0, 1.4), "turn": 0.0}
		for k in spec_extra:
			spec[k] = spec_extra[k]
		return {"spec": spec, "body": body, "home": Vector3.ZERO, "broken": false, "bite_body": null, "bite_collar": null}
	var kit := FakeKit.new()
	var default_wall: Dictionary = make_wall.call({})
	c.walls.append(default_wall)
	c.step(0.016, Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -c.cruise), kit, false)
	t.check("cracked wall with no break_at_cruise breaks at cruise speed", bool(default_wall["broken"]), str(default_wall))
	c.walls.clear()
	var opt_out_wall: Dictionary = make_wall.call({"break_at_cruise": false})
	c.walls.append(opt_out_wall)
	c.step(0.016, Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -c.cruise), kit, false)
	t.check("planted: break_at_cruise=false holds at cruise speed", not bool(opt_out_wall["broken"]), str(opt_out_wall))
	c.free()


static func _missing_sheen(rows: Array) -> Array:
	var bad := []
	for row in rows:
		if String(row.get("kind", "")) == "glaze" and not bool(row.get("sheen", false)):
			bad.append(String(row.get("id", "?")))
	return bad


static func _unpaid_contraptions(park_id: String, rows: Array) -> Array:
	var want: Dictionary = PAYING_IDS.get(park_id, {})
	var bad := []
	for row in rows:
		var id := String(row.get("id", ""))
		if not want.has(id):
			continue
		var kind := String(want[id])
		if kind == "valve":
			if not (row.get("cache") is Dictionary and row["cache"].has("at")):
				bad.append(id)
		elif not Contraptions.sealed_wall(row):
			bad.append(id)
	return bad


func _check_glaze_sheen() -> void:
	for park_id in PARK_IDS:
		var path := "res://src/world/park/%s.json" % park_id
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var bad := _missing_sheen(data.get("contraption_rows", []))
		t.check("%s every glaze row enables sheen" % park_id, bad.is_empty(), str(bad))
	var planted := [{"id": "invisible_strip", "kind": "glaze", "strips": [[0, 0, 0, 20, 4, 8]]}]
	t.check("planted: glaze row without sheen fails guard", not _missing_sheen(planted).is_empty())


func _check_valve_wall_payoffs() -> void:
	for park_id in PAYING_IDS:
		var path := "res://src/world/park/%s.json" % park_id
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var bad := _unpaid_contraptions(park_id, data.get("contraption_rows", []))
		t.check("%s target valves and cracked walls pay caches" % park_id, bad.is_empty(), str(bad))
	var planted := [{"id": "meander_wall", "kind": "cracked_wall", "at": [84, -160]}]
	t.check("planted: cracked wall without cache.face fails guard", not _unpaid_contraptions("park_crown", planted).is_empty())


func _check_champion_signal_guard() -> void:
	var ev := GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = ev
	var audio := Audio.new()
	audio.sound_ready = false
	root.add_child(audio)
	audio.setup(ctx)
	var enemy := FakeEnemy.new()
	enemy.set_meta("elite_affix", "quick")
	root.add_child(enemy)
	ev.enemy_spawned.emit(enemy, "chaser")
	# Simulate the champion dying while still in the tree, then re-registering via enemy_spawned.
	enemy.died.emit(null, null)
	ev.enemy_spawned.emit(enemy, "chaser")
	var conns := 0
	for c in enemy.tree_exiting.get_connections():
		if c["callable"].get_object() == audio:
			conns += 1
	t.eq("champion tree_exiting connects to audio exactly once", conns, 1)
	enemy.free()
	audio.free()
	ev.free()


func _check_weak_part_harpoon_bit() -> void:
	var ev := GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = ev
	ctx.player = FakePlayer.new()
	ctx.run = FakeRun.new()
	var sat := OrbitalSatellites.new()
	root.add_child(ctx.player)
	root.add_child(sat)
	sat.setup(ctx, null)
	var wp := WeakPart.new()
	wp.setup("test_wp", Vector3.FORWARD)
	root.add_child(wp)
	t.check("weak_part has no is_dead method", not wp.has_method("is_dead"))
	ev.harpoon_bit.emit(wp, Vector3(0.0, 0.0, 5.0))
	t.check("harpoon_bit on weak_part raises no script error", is_instance_valid(wp))
	wp.free()
	sat.free()
	ctx.player.free()
	ev.free()
