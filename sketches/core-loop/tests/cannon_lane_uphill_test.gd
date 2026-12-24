extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const T := preload("res://tests/support/t.gd")

# A cannon lane fired up a hill lies on the hill, and strikes what stands there exactly once. One machine stands on the
# middle of the lane, where the mark has a corner of its own, and one 0.7 m beside it.

const FAR := 16.0
const RATES := [60, 90, 120]
# A strip laid over a bend in the ground may cut it by this much.
const CUT_M := 0.5

var _t := T.new("cannon_lane_uphill_test")
var _game
var _struck: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id("remembered_cannon")
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float): _struck.append([enemy, kind]))
	await physics_frame
	var hill := _hill()
	if _t.check("the first park has a hill to fire up", not hill.is_empty()):
		var normal := Engine.physics_ticks_per_second
		for rate in RATES:
			Engine.physics_ticks_per_second = rate
			await _fire_up(hill, rate)
		Engine.physics_ticks_per_second = normal
	quit(_t.verdict())


func _height(at: Vector3) -> float:
	return _game.ctx.terrain.height(at.x, at.z)


# A foot and a way up: 4 to 8 m higher after FAR metres, never a cliff, and level across the lane.
func _hill() -> Dictionary:
	var from: Vector3 = _game.ctx.terrain.spawn_point(1)
	for ring in range(1, 40):
		for turn in 8:
			var foot := from + Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 8.0) * ring * 6.0
			for way in 16:
				var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * way / 16.0)
				if _climbs(foot, dir):
					return {"foot": foot, "dir": dir}
	return {}


func _climbs(foot: Vector3, dir: Vector3) -> bool:
	var low := _height(foot)
	var rise := _height(foot + dir * FAR) - low
	if rise < 4.0 or rise > 8.0:
		return false
	var last := low
	for step in range(1, 25):
		var next := _height(foot + dir * step)
		var side := dir.cross(Vector3.UP) * 1.6
		if absf(next - last) > 0.6 or absf(_height(foot + dir * step + side) - _height(foot + dir * step - side)) > 0.8:
			return false
		last = next
	return true


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", Vector3(at.x, _height(at) + 1.5, at.z))
	enemy.max_hp = 100000.0
	enemy.hp = 100000.0
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	return enemy


# The lane that Lane Charge lays, along `dir`.
func _lane(from: Vector3, dir: Vector3):
	var ahead := Weapons.CANNON_LANE_REACH - MindAttacks.LANE_HALF
	var entry: Dictionary = _game.combat.commit_cannon_zone({"family": "lane", "target": from + dir * ahead, "centre": from,
		"radius": ahead + MindAttacks.LANE_HALF, "damage": Weapons.LANE_CHARGE_DAMAGE, "source": "line",
		"overrides": {"warn": Weapons.LANE_CHARGE_WARN, "live": Weapons.LANE_CHARGE_LIVE, "from": from, "dir": dir,
		"ahead": ahead, "forced": null}})
	return entry["hazards"][0]


func _fire_up(hill: Dictionary, rate: int) -> void:
	var dir: Vector3 = hill["dir"]
	var foot: Vector3 = hill["foot"]
	var ball := Vector3(foot.x, _height(foot) + 1.0, foot.z)
	_game.player.reset_to(ball)
	await physics_frame
	ball = _game.player.ball_position()
	var middle := _machine(ball + dir * FAR)
	var beside := _machine(ball + dir * FAR + dir.cross(Vector3.UP) * 0.7)
	var from := _struck.size()
	await physics_frame
	var lane = _lane(Vector3(ball.x, _height(ball), ball.z), dir)
	var buried := 0.0
	var layers: Dictionary = lane.painter().drawn_layers()
	for layer in layers:
		for v: Vector3 in layers[layer]["vertices"]:
			buried = maxf(buried, _height(v) - v.y)
	_t.check("%d Hz: the lane is drawn" % rate, not layers.is_empty())
	_t.check("%d Hz: no part of the lane lies under the hill" % rate, buried <= CUT_M, "%.2f m deep" % buried)
	for i in ceili(rate * 0.8):
		await physics_frame
	for row in [["on the middle", middle], ["beside the middle", beside]]:
		var hits := _struck.slice(from).filter(func(s): return s[0] == row[1] and s[1] == "cannon").size()
		_t.eq("%d Hz: the machine %s of the lane is struck once" % [rate, row[0]], hits, 1)
	for enemy in [middle, beside]:
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	await physics_frame
