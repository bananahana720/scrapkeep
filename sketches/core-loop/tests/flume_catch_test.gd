# smoke: solo timeout=300s fixed-fps=90 args=--table=park (throws the ball at the pump's open horn at every tenth of a second)
extends SceneTree

# Whoever lets go while the ring is full hits, in every round: the open horn leans and lifts to where the ball comes
# through. It goes there as a boom swings and never in a jump, it is solid where it is drawn, and it goes for no ball that
# was not thrown at it.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Combat := preload("res://src/combat/combat.gd")
const Warden := preload("res://src/combat/warden.gd")
const Driver := preload("res://src/combat/warden_flume.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const T := preload("res://tests/support/t.gd")
# The view follows the ball's way with this delay, in seconds.
const LAG := 0.4
# From, speed, side and distance.
const STARTS := [[0.0, 13.0, 1.0, 18.0], [2.0, 18.0, -1.0, 25.0], [4.0, 26.0, 1.0, 32.0]]
# The last round is ridden in from the bank: from, speed and side.
const BANK := [[0.5, 14.0, 1.0], [2.0, 20.0, -1.0], [3.5, 27.0, 1.0], [5.0, 14.0, -1.0], [0.5, 20.0, 1.0], [2.0, 27.0, -1.0]]
const BANK_OUT := 33.0
# Faster than this the mouth never moves by itself, in metres a second.
const FASTEST := 60.0

var t := T.new("flume_catch_test")
var hz := Engine.physics_ticks_per_second
var game: Game
var flow: Flow
var w: Warden
var driver: Driver
var terrain: Terrain
var camera: ChaseCamera
var spawner: Combat
var _view := Vector3.FORWARD


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	flow = game.flow
	game.ctx.calm = true
	flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	flow.press_start()
	flow.choose_class(1)
	await _frames(3)
	var turn := 0
	for phase: int in [1, 2]:
		# The ring looks full a moment before the cap flies open.
		await _throw(phase, STARTS[0], -1.0)
		for tenth in roundi((Swing.FUSE - 0.3 * (phase - 1)) * 10.0):
			await _throw(phase, STARTS[turn % STARTS.size()], tenth * 0.1)
			turn += 1
	# The fastest swing, up to the last moment before the line parts.
	for late: float in [0.75, 0.84, 0.88]:
		await _throw(2, STARTS[2], late)
	# The last horn keeps ahead of the ball for as long as the sign asks for the release.
	for way in BANK.size():
		var start: Array = BANK[way] + [BANK_OUT]
		await _throw(3, start, -1.0)
		for tenth in range(way % 3, roundi(Swing.FUSE * 10.0), 3):
			await _throw(3, start, tenth * 0.1)
	await _not_thrown()
	game.free()
	await physics_frame
	quit(t.verdict())


func _begin(phase: int, start: Array) -> void:
	var p: PlayerBall = game.player
	p.source.hold = {}
	flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = flow.warden
	driver = w.mount_driver
	terrain = game.ctx.terrain
	spawner = game.ctx.spawner
	camera = game.camera
	if phase == 2:
		spawner.strike(w, "ram", 400.0)
		await _frames(1)
		driver.swing.phase = 2
		driver.swing.turn = -start[2]
	elif phase == 3:
		spawner.strike(w, "ram", 400.0)
		w.posture_model().chunks = 1
		await _frames(3)
		driver.swing.phase = 3
		driver.booms.standing.assign([true, false, false])
		driver.booms.live = 0
	var out := Vector3.RIGHT.rotated(Vector3.UP, start[0])
	_view = Vector3.UP.cross(out) * start[2]
	var at: Vector3 = driver.pressure.origin + out * start[3] + Vector3.UP * 1.05
	if phase == 3:
		at.y = terrain.height(at.x, at.z) + 1.05
	p.reset_to(at)
	await _frames(roundi(hz * 1.1))
	if phase == 3:
		driver.swing.return_left = 0.0
		driver.swing.catch_crest()
		w.set_harpoon_anchor(true)
	p.reset_to(at, _view * start[1])
	camera.snap(_view)
	await _frames(1)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}


func _let_go() -> void:
	game.player.source.hold = {"move": Vector2(0, 1)}
	game.player.source.press = {"harpoon_released": true}


func _tick() -> void:
	await _frames(1)
	var player: PlayerBall = game.player
	var v: Vector3 = player.planar_velocity()
	if v.length() > 3.0:
		_view = _view.slerp(v.normalized(), 1.0 - exp(-1.0 / (hz * LAG)))
		camera.yaw = atan2(-_view.x, -_view.z)


# `late` is how long after the cap flew open the player lets go. Below zero: as soon as the ring looks full.
func _throw(phase: int, start: Array, late: float) -> void:
	var case := "round %d, %.0f m/s from %.0f m, let go %s" % [phase, start[1], start[3], "just before" if late < 0.0 else "after %.2f s" % late]
	await _begin(phase, start)
	var chunks: int = w.posture_model().chunks
	var full := 0
	for tick in hz * 8:
		await _tick()
		full += int(driver.swing.ready() or (late < 0.0 and driver.swing.lift >= Swing.NEARLY))
		if full > late * hz and full > 0:
			break
	_let_go()
	var took := -1.0
	var quickest := 0.0
	var apart := 0.0
	var mouth: Vector3 = driver.booms.mouth()
	for tick in roundi(hz * 1.5):
		await _tick()
		if not is_instance_valid(w) or w.hp <= 0.0 or w.posture_model().chunks < chunks:
			took = float(tick) / hz
			break
		quickest = maxf(quickest, driver.booms.mouth().distance_to(mouth) * hz)
		mouth = driver.booms.mouth()
		if tick > 0:
			apart = maxf(apart, _drawn_at().distance_to(_solid_at()))
	var _ok := t.check(case + ": the ball flies in", took >= 0.0, "%.2f s" % took)
	_ok = t.check(case + ": the horn swings and does not jump", quickest <= FASTEST, "%.1f m/s" % quickest)
	_ok = t.check(case + ": it is solid where it is drawn", apart <= 0.4, "%.2f m" % apart)


func _solid_at() -> Vector3:
	return driver.pressure.origin + driver.booms.mouth()


func _drawn_at() -> Vector3:
	return driver._view._horns[driver.booms.live].global_position


# Let go long before the ring is full, and rolling past a horn nobody opened: it stays on its ring.
func _not_thrown() -> void:
	for phase: int in [1, 2]:
		await _begin(phase, STARTS[1])
		for tick in hz * 8:
			await _tick()
			if driver.swing.lift >= 0.6:
				break
		_let_go()
		var most := 0.0
		for tick in roundi(hz * 1.5):
			await _tick()
			most = maxf(most, absf(driver.booms.lean) * Booms.REACH + absf(driver.booms.lift))
		var _stayed := t.check("round %d, let go too early: no horn comes" % phase, most < 0.01 and not w.staggered(), "%.2f m" % most)
	# The mouth stands open, and the ball turns away from it.
	await _begin(1, STARTS[1])
	for tick in hz * 8:
		await _tick()
		if driver.swing.ready():
			break
	_let_go()
	await _tick()
	var p: PlayerBall = game.player
	var away: Vector3 = (p.shown_position() - driver.pressure.origin - driver.booms.mouth()) * Vector3(1.0, 0.0, 1.0)
	p.reset_to(p.shown_position(), away.normalized() * 20.0)
	await _frames(1)
	var before: float = driver.booms.lean
	await _frames(roundi(hz * 0.5))
	var _ok := t.check("thrown the other way: the horn stays", absf(driver.booms.lean - before) * Booms.REACH < 0.5, "%.2f m" % ((driver.booms.lean - before) * Booms.REACH))
