extends Node3D
# A lit charge the ball takes along by rolling through the frame it hangs in, once in every park (fuse_rows.gd).
# Lighting it calls a pack. Every machine broken meanwhile adds a stick, burns the fuse faster and draws the ring closer.
# A slam sets it off: each machine caught in the ring pays its cogs once per stick. So a wide ring pays little, a rich one
# is hard to hit with, and a machine broken early is one fewer to catch: neither the first nor the last moment is the best.
# Held too long it goes off in the ball's own hands: a blow, and half of the scrap the ball carries lies on the ground.
# The ball's way, speed and aim are never touched. fuse_view.gd draws it.

const Context := preload("res://src/core/context.gd")
const RunState := preload("res://src/core/run_state.gd")
const Rows := preload("res://src/world/fuse_rows.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")

const GIVEN := "short_fuse"
const TAG := "short_fuse"
const GATE_HALF_M := 4.6
const REACH_UP_M := 5.0
# A step longer than this is not a roll: the ball was put somewhere else.
const JUMP_M := 20.0
const PACK := 5
const FUSE_S := 14.0
const BURN_PER_STICK := 0.11
const FIRST_STICKS := 3
const MOST_STICKS := 9
const LAST_S := 3.0
const WIDE_M := 26.0
const CLOSER_PER_STICK_M := 2.5
const HARM := 60.0
const HARM_PER_STICK := 30.0
const KNOCK := 20.0
const PIECES := 6
# A softer touch than this shows no slam either.
const SLAM_FROM := 0.05
const MOST_CAUGHT := 64
const BACKFIRE_HP := 12.0
const BARE_HP := 10.0
const BACKFIRE_SHARE := 0.5
# This much of what the backfire tears off lies ahead of the ball to be rolled up again.
const SPILL_SHARE := 0.5
const SPILL_CLUSTERS := 6
# What stands beside a road keeps this far from the frame.
const CLEAR_M := 16.0

signal laid
signal cleared
signal taken
signal grew(sticks: int)
signal ticked(left: int)
signal went_off(at: Vector3, reach: float, beaten: int, cogs: int)
signal backfired(at: Vector3, torn: int)

var ctx: Context
var state := ""
var sticks := 0
var fuse_left := 0.0
# Where the frame stands.
var frame := Transform3D.IDENTITY
# Calls machines (kind, count, heading, tag), and calls off those still on their way (tag).
var _send := Callable()
var _call_off := Callable()
var _last_ball := Vector3.INF
var _setting_off := false
var _beaten: Array[Dictionary] = []
var _second := 0


func setup(ctx_ref: Context, send: Callable, call_off: Callable) -> void:
	ctx = ctx_ref
	_send = send
	_call_off = call_off
	name = "ShortFuse"
	ctx.events.enemy_killed.connect(_on_killed)
	ctx.events.slammed.connect(_on_slammed)
	ctx.events.flow_changed.connect(_on_flow)
	ctx.events.warden_engaged.connect(clear.unbind(1))
	ctx.events.stage_content_cleared.connect(clear.unbind(1))
	ctx.events.player_died.connect(clear)
	set_physics_process(false)


func _on_flow(_state: String) -> void:
	if not _open():
		clear()


# One of the park's places, another one from run to run. {} where the park has none.
static func place(map_id: String, seed_value: int) -> Dictionary:
	var rows: Array = Rows.of(map_id)
	return rows[posmod(seed_value, rows.size())] if not rows.is_empty() else {}


# Returns the ground it needs, for whoever sets up things along the road afterwards.
func stand(stage: int) -> Array:
	clear()
	if ctx.calm or ctx.given.taken(GIVEN):
		return []
	var row := place(String(ctx.stages.of(stage).get("map", "")), hash([ctx.rng.seed, ctx.run.run_seed, stage, GIVEN]))
	if row.is_empty():
		return []
	lay(row.at, row.way)
	ctx.events.fuse_laid.emit(self)
	return [{"at": row.at, "r": CLEAR_M}]


func lay(at: Vector2, way: Vector2) -> void:
	clear()
	frame = Transform3D(Basis.looking_at(Vector3(way.x, 0.0, way.y).normalized(), Vector3.UP), Vector3(at.x, ctx.terrain.height(at.x, at.y), at.y))
	state = "offered"
	laid.emit()
	set_physics_process(true)


func clear() -> void:
	if state == "":
		return
	if state == "lit" and _call_off.is_valid():
		_call_off.call(TAG)
	state = ""
	sticks = 0
	fuse_left = 0.0
	_last_ball = Vector3.INF
	set_physics_process(false)
	cleared.emit()


func radius() -> float:
	return radius_with(sticks)


static func radius_with(held: int) -> float:
	return WIDE_M - CLOSER_PER_STICK_M * (held - FIRST_STICKS)


# Seconds until it goes off by itself, at the rate it burns now.
func seconds_left() -> float:
	return fuse_left / burn_rate() if state == "lit" else INF


func burn_rate() -> float:
	return 1.0 + BURN_PER_STICK * (sticks - FIRST_STICKS)


func _open() -> bool:
	return ctx.flow.in_stage() and ctx.flow.state != ctx.flow.LAUNCH and ctx.run.alive() and not ctx.flow.big_fight_on()


func _physics_process(delta: float) -> void:
	var ball: Vector3 = ctx.player.shown_position()
	if state == "offered" and _through(ball):
		_take()
	elif state == "lit":
		_burn(delta, ball)
	_last_ball = ball


# Whether the ball crossed the frame's plane between the posts since the last step.
func _through(ball: Vector3) -> bool:
	if _last_ball == Vector3.INF or _last_ball.distance_to(ball) > JUMP_M:
		return false
	var a := frame.affine_inverse() * _last_ball
	var b := frame.affine_inverse() * ball
	if a.z * b.z > 0.0 or a.z == b.z:
		return false
	var at := a.lerp(b, a.z / (a.z - b.z))
	return absf(at.x) < GATE_HALF_M and at.y > -1.0 and at.y < REACH_UP_M


func _take() -> void:
	state = "lit"
	sticks = FIRST_STICKS
	fuse_left = FUSE_S
	_second = ceili(FUSE_S)
	var way: Vector3 = ctx.player.planar_velocity()
	if _send.is_valid():
		_send.call(PackMuster.runner(int(ctx.stages.world_of(ctx.run.stage))), PACK, Vector2(way.x, way.z), TAG)
	taken.emit()


func _burn(delta: float, ball: Vector3) -> void:
	# While a line, a tube or a flood carries the ball nobody can slam, so the fuse waits, as the shell's own does.
	if ctx.carry.carried():
		return
	fuse_left -= delta * burn_rate()
	var whole := ceili(seconds_left())
	if whole < _second:
		_second = whole
		ticked.emit(whole)
	if fuse_left <= 0.0:
		_backfire(ball)


func _on_killed(kind: String, at: Vector3, value: int) -> void:
	if kind == "warden":
		return
	if _setting_off:
		_beaten.append({"at": at, "value": value})
	elif state == "lit" and sticks < MOST_STICKS:
		sticks += 1
		grew.emit(sticks)


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if state == "lit" and strength >= SLAM_FROM:
		_set_off(at)


func _set_off(at: Vector3) -> void:
	var reach := radius()
	var held := sticks
	_spend()
	_beaten.clear()
	_setting_off = true
	for enemy: Node3D in ctx.spawner.nearest_enemies(at, reach, MOST_CAUGHT):
		if not enemy.is_dead():
			ctx.spawner.apply_kit_hit(enemy, "sticky", HARM + HARM_PER_STICK * held, enemy.global_position - at, {"knock": KNOCK, "source": "weapon"})
	_setting_off = false
	var paid := 0
	var each: float = held * float(ctx.flow.stage_def().get("kill_scrap", 1.0))
	if not ctx.build.scrapless():
		for one in _beaten:
			var worth := roundi(one.value * each)
			paid += worth
			ctx.build.scrap.drop_cog_pile(ctx.terrain.loot_point(one.at, ctx.player.ball_position()), worth, PIECES)
	went_off.emit(at, reach, _beaten.size(), paid)


# Marked only now: whoever closes the game with the fuse burning finds the frame standing again.
func _spend() -> void:
	state = "spent"
	ctx.given.take(GIVEN)


func _backfire(ball: Vector3) -> void:
	_spend()
	# The price on the board is the whole price: what the blow itself knocks off counts towards the half, and only what
	# is still missing then is torn off after it. A ball with next to no scrap takes the blow on its hull.
	var run: RunState = ctx.run
	var had: float = run.mass
	var half := had * BACKFIRE_SHARE
	var blow: float = half / run.scrap_per_hp
	run.damage(minf(BACKFIRE_HP, blow) if blow >= 1.0 else BARE_HP, "blast")
	if run.alive():
		var rest: int = run.lose_scrap(roundi(half - (had - run.mass)), ball, "fuse")
		if rest > 0 and not ctx.build.scrapless():
			ctx.build.scrap.drop_recovery(ctx.terrain, ball, ctx.player.planar_velocity(), int(rest * SPILL_SHARE), SPILL_CLUSTERS, ctx.build.scrap_rng)
	backfired.emit(ball, roundi(had - run.mass))
