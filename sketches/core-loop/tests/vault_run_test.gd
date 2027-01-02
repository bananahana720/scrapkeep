extends SceneTree
# smoke: fixed-fps=30 timeout=200s
# slow: about 70 s, 40 of them the start of the game
# guards: src/world/vault_run.gd step strike _meet _on_blast _see_thrown _pay

const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Combat := preload("res://src/combat/combat.gd")
const CoreContext := preload("res://src/core/context.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Worlds := preload("res://src/core/worlds.gd")
const VaultRun := preload("res://src/world/vault_run.gd")

# The strongroom of the pit. Its shut door gives way before the ball touches it, from either side and at every speed,
# and takes none; shots, blasts and thrown machines knock its bolts out; it pays once, more for every bolt that was out.
# Rolled with a real ball at 60, 90 and 120 Hz.

const STAGE := 3
const RATES: Array[int] = [60, 90, 120]
const SPEEDS: Array[float] = [8.0, 26.0, 40.0]
const FROM_M := 18.0
const UNTIL_M := 9.0
const ROLL_LOSS := 0.6
const SHOT_FROM_M := 31.0
const SHOT_PITCH := 0.04
const SHOT_S := 6.0
const THROW_MPS := 30.0
const THROWN_TAKES := 2
const CRAWL_MPS := 2.5
# The middle of a ball that touches the door from the road.
const LEANS_AT := VaultRun.DOOR_Z - 0.5 - Tuning.RADIUS

var _t := T.new("vault_run_test")
var _source := Intent.Scripted.new()
var _game: Game
var _ctx: CoreContext
var _player: PlayerBall
var _camera: ChaseCamera
var _terrain: Terrain
var _vault: VaultRun
var _row: Dictionary = Worlds.SET_PIECES["park_pit"]["vault"]
var _bare: int = _row["cogs"]
var _each: int = _row["bolt_cogs"]
var _bolts: int = _row["bolts"]
# How far the ball's skin was from the door when it gave way.
var _room_left := INF


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	seed(5)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_ctx = _game.ctx
	_player = _game.player
	_camera = _game.camera
	_terrain = _ctx.terrain
	_player.source = _source
	_ctx.calm = true
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(30)
	_vault = _ctx.root.get_node_or_null("VaultRun")
	if _t.check("the pit has its strongroom", _vault != null):
		await _shot_open()
		await _blasted()
		await _thrown_at()
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			for mps: float in SPEEDS:
				await _burst(hz, mps, 1.0)
				await _burst(hz, mps, -1.0)
		Engine.physics_ticks_per_second = RATES[1]
		await _crept_up_to()
		for aside: float in [-7.5, 7.5]:
			await _beside(aside, 1.0)
			await _beside(aside, -1.0)
	quit(_t.verdict())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


# A new one in the place of the last, as a retry builds it.
func _anew() -> void:
	var at := _vault.global_position
	_vault.free()
	_ctx.given.begin()
	_vault = VaultRun.new()
	_ctx.root.add_child(_vault)
	_vault.setup(_ctx, _row, func(_x: float, _z: float) -> float: return at.y, Callable())
	_room_left = INF
	var _heard := _vault.opened.connect(func(_by_burst: bool) -> void:
		_room_left = absf(_ball().z - VaultRun.DOOR_Z) - 0.5 - Tuning.RADIUS)


func _ball() -> Vector3:
	return _vault.to_local(_player.shown_position())


func _put(z: float, mps: float, aside := 0.0) -> void:
	var at := _vault.to_global(Vector3(aside, 0.0, z))
	var way := _vault.global_basis.z
	_player.reset_to(_terrain.drop_point(at.x, at.z, 1.1), way * mps)
	_camera.snap(way * (-1.0 if mps < 0.0 else 1.0), SHOT_PITCH)


func _cogs() -> int:
	var scrap: ScrapField = _game.build.scrap
	return scrap.cog_value() + int(_game.run.cogs)


# Rolls through at `mps`, backwards below zero. What the pass brought, and the largest loss in one step.
func _pass(mps: float, aside := 0.0) -> Array:
	var way := signf(mps)
	var from := minf(FROM_M, absf(mps) * 1.2)
	var before := _cogs()
	_source.hold = {}
	_put(-from * way, mps, aside)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _ticks(3)
	var worst := 0.0
	var last := _player.state.velocity.length()
	for k in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		var now := _player.state.velocity.length()
		worst = minf(worst, now - last)
		last = now
		if _ball().z * way > UNTIL_M:
			break
	_source.hold = {}
	return [_cogs() - before, worst, _ball().z * way > UNTIL_M]


func _burst(hz: int, mps: float, way: float) -> void:
	_anew()
	var ride := "%d Hz, %.0f m/s from %s" % [hz, mps, "the road" if way > 0.0 else "behind"]
	var first := await _pass(mps * way)
	var worst: float = first[1]
	var _kept := _t.check("%s: a shut door stops nothing" % ride, first[2] and worst > -ROLL_LOSS, "worst step %.2f m/s" % worst)
	var _clear := _t.check("%s: it gives way before the touch" % ride, _room_left > 0.0 and _room_left < INF, "%.2f m before" % _room_left)
	var _pays := _t.eq("%s: a bare burst pays only the base sum" % ride, first[0], _bare)
	if mps == SPEEDS[1] and hz == RATES[1] and way > 0.0:
		var second := await _pass(mps * way)
		var _none := _t.eq("%s: a second pass pays nothing" % ride, second[0], 0)


func _shot_open() -> void:
	var shots: Array[int] = []
	var seen := _vault.bolts
	_source.hold = {"fire_held": true, "fire_pressed": true}
	for k in roundi(SHOT_S * Engine.physics_ticks_per_second):
		_put(-SHOT_FROM_M, 0.0)
		await physics_frame
		if _vault.bolts != seen:
			seen = _vault.bolts
			shots.append(seen)
		if _vault.open:
			break
	_source.hold = {}
	var _one := _t.eq("every shot knocks one bolt out, and the fifth opens the door", shots, range(_bolts - 1, -1, -1))
	var _open := _t.check("the door is open and not yet robbed", _vault.open and not _vault.paid)
	await _ticks(20)
	var full := await _pass(SPEEDS[1])
	var _full := _t.eq("the pass then pays the full sum", full[0], _bare + _bolts * _each)


func _blasted() -> void:
	_anew()
	await _ticks(2)
	_ctx.break_props(_vault.to_global(Vector3(0.0, 4.0, -40.0)), 6.0, "slam")
	var _far := _t.eq("a blast far from the door knocks nothing out", _vault.bolts, _bolts)
	_ctx.break_props(_vault.to_global(Vector3(0.0, 4.0, -2.0)), 6.0, "slam")
	_ctx.break_props(_vault.to_global(Vector3(0.0, 4.0, -2.0)), 6.0, "slam")
	var _one := _t.eq("a blast at the door knocks one bolt out, two at once no more", _vault.bolts, _bolts - 1)
	var part := await _pass(SPEEDS[1])
	var _sum := _t.eq("a burst after one bolt pays for that bolt", part[0], _bare + _each)


func _thrown_at() -> void:
	_anew()
	_put(-60.0, 0.0)
	var host: Combat = _ctx.spawner
	var at := _vault.to_global(Vector3(0.0, 0.0, -14.0))
	var enemy: Enemy = host.spawn_enemy("chaser", _terrain.drop_point(at.x, at.z, 1.0))
	await _ticks(20)
	var _still := _t.eq("a machine that stands before the door knocks nothing out", _vault.bolts, _bolts)
	enemy.redirect_knock(_vault.global_basis.z, THROW_MPS, 4.0)
	var fewest := _bolts
	for k in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		fewest = mini(fewest, _vault.bolts)
	var _two := _t.eq("a machine thrown at it takes two bolts", fewest, _bolts - THROWN_TAKES)
	if is_instance_valid(enemy):
		enemy.queue_free()


# A ball that creeps up to the shut door, and one that leans on it and then boosts through.
# A ball that comes in beside the bore is led through it, from both sides, and keeps most of its speed.
func _beside(aside: float, way: float) -> void:
	_anew()
	var row := await _pass(SPEEDS[1] * way, aside)
	var left := _player.state.velocity.length()
	var from := "the road" if way > 0.0 else "behind"
	var _led := _t.check("%.1f m beside the middle from %s: the guides lead it through" % [aside, from], row[2] and left > SPEEDS[1] * 0.6, "ends at %.1f m/s, worst step %.2f" % [left, row[1]])


func _crept_up_to() -> void:
	_anew()
	_source.hold = {}
	_put(-2.5, CRAWL_MPS)
	await _ticks(3 * RATES[1])
	var _through := _t.check("a ball at a crawl opens the shut door too", _vault.open, "at %.1f m/s it ends %.1f m before the door's middle at %.1f m/s" % [CRAWL_MPS, VaultRun.DOOR_Z - _ball().z, _player.state.velocity.length()])
	_anew()
	var before := _cogs()
	_put(LEANS_AT - 0.1, 0.0)
	_player.abilities.refill()
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _ticks(10)
	_source.press = {"boost_pressed": true}
	await _ticks(RATES[1])
	var _went := _t.check("a ball that leans on the door boosts through it", _vault.open and _ball().z > UNTIL_M, "ends at %.1f m" % _ball().z)
	var _paid := _t.check("and it is paid as any other", _cogs() - before == _bare, "%d cogs of %d" % [_cogs() - before, _bare])
