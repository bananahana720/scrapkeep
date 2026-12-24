# smoke: timeout=600s fixed-fps=60
extends SceneTree

# A hoist's skip that comes up again never ends up over a ball. The net sets balls down wherever a lowered skip leaves
# room, and the plate rises at once or a moment later, at the hoist's own return speed and at a slow crawl. Then balls
# that are pushed into the corner between the plate and the end of the ramp while it rises.
# `-- --case=set_down` or `-- --case=corner` asks one, `--rise=1.4` one speed.
# Evidence limit: the park and the hoist alone, no fight, and balls that nobody steers except for the push.
# PLANT --plant-low -> [ends under it], the balls lie under the raised plate from the start

const GameEvents := preload("res://src/core/game_events.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const HoistRig := preload("res://src/combat/pit_hoist_rig.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Warden := preload("res://src/combat/warden.gd")

const PARK := "park_pit"
const CRAWL := 1.4
const WAITS := [0.0, 0.3]
# A ball in the corner is pushed before the plate moves, so that it lies there.
const PRESS_S := 0.7

var _t := T.new("park_net_skip_rise_test")
var _terrain
var _world: Node3D
var _hoist: Hoist
var _rig: HoistRig
var _at := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _arg(flag: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag)
	return ""


func _run() -> void:
	var table := GDScript.new()
	table.source_code = "extends RefCounted\nconst DEFS := [{\"map\": \"%s\", \"stage\": 1, \"world\": 1}]\n" % PARK
	table.reload()
	_terrain = Terrain.new(table)
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	_terrain.build(_world)
	_terrain.use(1)
	while not _terrain.is_ready(1) or not _terrain.rows_ready(1):
		await physics_frame
	_terrain.finish_scatter(1)
	var spec: Dictionary = _terrain.map().warden_spec()
	_at = Vector3(spec["anchor"][0], spec["anchor"][1] + Hoist.LEVEL - Warden.HALF_HEIGHT, spec["anchor"][2])
	_hoist = Hoist.new(spec["skips"].size())
	_rig = HoistRig.new()
	_world.add_child(_rig)
	_rig.build(_at, spec["skips"], _terrain, _hoist)
	var one := _arg("--rise=")
	for speed: float in [Hoist.SKIP_RETURN, CRAWL] if one.is_empty() else [float(one)]:
		if _arg("--case=") in ["", "set_down"]:
			for wait: float in WAITS:
				await _rise("set down by the net", await _set_down(), wait, speed)
		if _arg("--case=") in ["", "corner"]:
			await _rise("pushed into the corner at the ramp", await _in_the_corner(), PRESS_S, speed)
	quit(_t.verdict())


func _lower() -> void:
	_hoist.drops.fill(0.0 if T.plant_active("--plant-low") else Hoist.SKIP_DROP)
	_rig.pose()
	for i in 2:
		await physics_frame


# {"at", "push"} for every place on or beside a lowered skip that the net would give.
func _set_down() -> Array:
	await _lower()
	var out := []
	for i in _rig.bearings.size():
		var ahead: Vector3 = _rig.bearings[i]
		for r in range(int(HoistRig.LIP) + 1, int(HoistRig.CREST), 3):
			for off in range(-16, 17, 4):
				var spot := _at + ahead * r + ahead.cross(Vector3.UP) * off
				if T.plant_active("--plant-low") or _terrain.has_room(Vector2(spot.x, spot.z)):
					out.append({"at": _terrain.drop_point(spot.x, spot.z), "push": Vector3.ZERO})
	return out


# Balls on the plate and its banks just before the ramp's end, pushed at the ramp and a little to either side.
func _in_the_corner() -> Array:
	await _lower()
	var out := []
	for i in _rig.bearings.size():
		var ahead: Vector3 = _rig.bearings[i]
		var side := ahead.cross(Vector3.UP)
		for off in range(-18, 19, 2):
			var spot := _at + ahead * (HoistRig.CREST - Tuning.RADIUS - 0.4) + side * off
			var iron: float = _rig.surface(spot.x, spot.z)
			var ground: float = _terrain.height(spot.x, spot.z)
			for lean: float in [-0.5, 0.0, 0.5]:
				out.append({"at": Vector3(spot.x, maxf(iron, ground) + Tuning.RADIUS + 0.1, spot.z), "push": (ahead + side * lean).normalized()})
	return out


func _rise(name: String, rows: Array, wait: float, speed: float) -> void:
	var balls := []
	for row: Dictionary in rows:
		var player := PlayerBall.new()
		var events := GameEvents.new()
		_world.add_child(events)
		_world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(Tuning.new(), events, _terrain.spawn_point(1))
		player.set_process(false)
		player.active_body().collision_layer = 0
		player.reset_to(row["at"])
		balls.append(player)
	var tick := 1.0 / Engine.physics_ticks_per_second
	var clock := 0.0
	var end := wait + Hoist.SKIP_DROP / speed + 1.0
	while clock < end:
		clock += tick
		if clock > wait:
			for i in _hoist.drops.size():
				_hoist.drops[i] = maxf(0.0, _hoist.drops[i] - speed * tick)
			_rig.pose()
		for i in balls.size():
			var body: RigidBody3D = balls[i].active_body()
			body.apply_central_force(rows[i]["push"] * Tuning.STICK_ACCEL * body.mass)
		await physics_frame
	var under := []
	for i in balls.size():
		var now: Vector3 = balls[i].ball_position()
		if now.y < _rig.surface(now.x, now.z):
			under.append("%s now at %s" % [rows[i]["at"], now])
		balls[i].queue_free()
	_t.check("%s, plate rising after %.1f s at %.1f m/s: no ball ends under it" % [name, wait, speed], rows.size() > 2 and under.is_empty(),
		"%d of %d, %s" % [under.size(), rows.size(), str(under.slice(0, 6))])
