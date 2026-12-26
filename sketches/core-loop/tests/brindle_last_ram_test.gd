extends SceneTree
# The ram that ends his third phase leaves his hull standing as a solid wreck. A real ball that brings it, from behind
# and from both sides, is never let through the hull, is never inside it, and stays in the bowl.
# PLANT --plant-ghost -> [90 Hz the ball is never let through the wreck]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const T := preload("res://tests/support/t.gd")
# Where the ball comes from: the side of him, how far off, how fast.
const RAMS := [["back", 12.0, 17.0], ["back", 12.0, 38.0], ["left", 9.5, 26.0], ["right", 9.5, 26.0]]
const AFTER_S := 3.0
const BAIT_R := 52.0
const BAIT_MPS := 15.0
# Well inside his iron, whatever the plates on it are.
const INSIDE := Vector3(4.5, 2.5, 7.0)

var _t := T.new("brindle_last_ram_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _rams(hz)
	Engine.physics_ticks_per_second = usual
	_game.free()
	quit(_t.verdict())


# The ball leads him into the wall, and he stands stunned.
func _stun(hz: int) -> bool:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	_boss.set_physics_process(false)
	_boss.jump_to_phase(3)
	var angle := 0.6
	var way := 1.0
	var dodged: Object = null
	for i in 60 * hz:
		for h in _boss.active_hazards():
			if h.attack_id == "charge" and not h.aiming() and h != dodged:
				dodged = h
				way = -way
		angle += way * BAIT_MPS / BAIT_R / hz
		Harness.put_ball(_game, _boss.arena.point_at(angle, BAIT_R, 1.05), _boss.arena.tangent(angle) * BAIT_MPS * way)
		_game.run.heal(1000.0)
		_boss.advance(1.0 / hz)
		if _boss.stunned():
			return true
	return false


func _rams(hz: int) -> void:
	var ended := 0
	var inside := []
	var out := []
	for row in RAMS:
		if not _stun(hz):
			continue
		_boss.works.hits = Works.QUOTAS[3] - 1
		_boss.set_physics_process(true)
		var hull: Node3D = _boss.ship.hull
		var side: Vector3 = _boss.ship.heading.cross(Vector3.UP)
		var from: Vector3 = {"back": -_boss.ship.heading, "left": -side, "right": side}[row[0]]
		var at: Vector3 = hull.global_position + from * row[1]
		at.y = _boss.arena.ground(at) + 1.05
		Harness.put_ball(_game, at, -from * row[2])
		var within := 0
		var let := 0
		var far := 0.0
		for i in roundi(AFTER_S * hz):
			await physics_frame
			var ball: Vector3 = _game.player.ball_position()
			if i == 0 and hz == 90 and T.plant_active("--plant-ghost"):
				_game.player.exceptions.hold(hull)
			let += int(_game.player.exceptions.holding(hull))
			var on: Vector3 = (hull.global_transform.affine_inverse() * ball).abs()
			within += int(on.x < INSIDE.x and on.y < INSIDE.y and on.z < INSIDE.z)
			far = maxf(far, _boss.arena.radius_of(ball))
		ended += int(_boss.state != _boss.FIGHT)
		if within > 0 or let > 0:
			inside.append([row, within, let])
		if far > _boss.arena.BANK_R - 0.5:
			out.append([row, snappedf(far, 0.1)])
	var ghost := hz == 90 and T.plant_active("--plant-ghost")
	_t.check("%d Hz each of these rams ends the phase" % hz, ended == RAMS.size() or ghost, "%d of %d" % [ended, RAMS.size()])
	_t.check("%d Hz the ball is never let through the wreck" % hz, inside.is_empty(), "%s" % [inside])
	_t.check("%d Hz and it stays in the bowl" % hz, out.is_empty() or ghost, "%s" % [out])
