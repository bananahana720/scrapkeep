extends SceneTree
# smoke: fixed-fps=30 timeout=120s

# Kest's blink carries the ball further in one step than the gates believe a ball can roll (RewardGates.LEAP_M). One that
# starts in front of an open gate and ends behind it still takes the card, with the stick pressed or let go, at 60, 90 and
# 120 Hz, and in a horde, where the gates look only every sixth tick, both just after a look and in the tick of one. One past the end of the
# row takes none, and neither does a ball that is carried over the line right after a blink. One that ends far before a gate
# does not light it: a blink says nothing about how soon the ball gets there, also when a wall cuts it short. Two blinks
# between two looks take the card like one.
# The real pilot presses the real key at the real gates of the first park. What a card leads to is left out, so that the
# same gates can stand again for the next blink. Brindle's two gates hear of a blink too.

const Continued := preload("res://tests/support/continued_run.gd")
const BossHarness := preload("res://tests/doubles/boss_harness.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Boss := preload("res://src/boss/boss.gd")
const Combat := preload("res://src/combat/combat.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const KEST := 2
const HORDE_TICKS := 6
# build.gd steps the gates in this one of them. A blink shows at the start of a tick, before that.
const LOOK := 1
# The wait for the bar to lift is no part of a blink, so it runs in fewer, longer ticks.
const WAIT_HZ := 30
const FORWARD := {"move": Vector2(0.0, 1.0)}
const ROLL_MS := 12.0
const BEFORE_M := 6.0
const LIFT_M := 1.3
const PAST_ROW_M := 3.0
# How much further back a blink starts that ends about 40 m before the gate.
const FAR_M := 42.0
# As far before the gate two blinks in a row start, and as near the ball stands the wall that cuts one short.
const TWICE_M := 12.0
const WALL_M := 5.0
const WALL_SIZE := Vector3(6.0, 6.0, 1.0)
enum { THROUGH, BESIDE, CARRIED, SHORT, CUT, TWICE }


# Counts as a horde without one.
class Crowded extends SpatialHash:
	var crowded := false

	func size() -> int:
		return 999 if crowded else super()


var _t := T.new("gate_blink_test")
var _c: Continued
var _game: Game
var _gates: RewardGates
var _source := Intent.Scripted.new()
var _crowd := Crowded.new()
var _ids: Array = []
var _taken := 0
var _blinks: Array[float] = []
var _blink_tick := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "gate_blink_test")
	await _c.start(1, KEST)
	_game = _c.game
	var player: PlayerBall = _game.player
	player.source = _source
	_game.ctx.calm = true
	var combat: Combat = _game.combat
	combat.spatial_hash = _crowd
	var events: GameEvents = _game.events
	if await _gates_stand():
		var _heard := events.blink_used.connect(_on_blink)
		for hz in RATES:
			await _blink("%d Hz, stick pressed" % hz, hz, THROUGH, FORWARD)
			await _blink("%d Hz, no stick" % hz, hz, THROUGH, {})
		await _blink("past the row", 90, BESIDE, FORWARD)
		await _blink("carried off after it", 90, CARRIED, FORWARD)
		await _blink("far before the gate", 90, SHORT, FORWARD)
		await _blink("far before the gate, at a wall", 90, CUT, FORWARD)
		_crowd.crowded = true
		await _blink("horde, just after a look", 90, THROUGH, {}, LOOK + 1)
		await _blink("horde, in the tick of a look", 90, THROUGH, {}, LOOK)
		await _blink("horde, two between two looks", 90, TWICE, {}, LOOK + 1)
		_crowd.crowded = false
	_gates = null
	await _brindle()
	_game = null
	_c.close()
	for i in 3:
		await process_frame
	quit(_t.verdict())


# The two gates of the first world's boss are made in its arena, and listen for themselves.
func _brindle() -> void:
	var boss: Boss = _game.boss
	BossHarness.enter(_game, Vector3.ZERO)
	await _c.ticks(2)
	BossHarness.defeat(_game)
	var gates: RewardGates = null
	for i in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		var arena: Node = boss.arena
		gates = arena.get_node_or_null("BrindleCobaltGates") as RewardGates
		if gates != null:
			break
	var events: GameEvents = _game.events
	var _hears := _t.check("Brindle's gates hear of a blink", gates != null and events.blink_used.get_connections().any(
		func(link: Dictionary) -> bool:
			var heard: Callable = link["callable"]
			return heard.get_object() == gates), "gates %s" % gates)


func _on_blink(from: Vector3, to: Vector3) -> void:
	_blinks.append(from.distance_to(to))
	_blink_tick = Engine.get_physics_frames()


# The park is won and its gates rise. From here on a card only counts.
func _gates_stand() -> bool:
	var flow: Flow = _game.flow
	flow.unseal()
	_gates = _game.build.gates
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if _gates.is_open() and _gates.visible:
			break
	for link: Dictionary in _gates.chosen.get_connections():
		_gates.chosen.disconnect(link["callable"])
	var _counts := _gates.chosen.connect(func(_id: String) -> void: _taken += 1)
	_ids = _gates.offers.map(func(offer: Dictionary) -> String: return offer["part_id"])
	return _t.check("the gates stand", _gates.is_open() and _gates.visible and _kest_blinks(), flow.state_name())


func _kest_blinks() -> bool:
	var player: PlayerBall = _game.player
	return player.kit.on("blink")


func _blink(label: String, hz: int, kind: int, hold: Dictionary, in_tick := -1) -> void:
	var player: PlayerBall = _game.player
	var abilities: AbilityState = player.abilities
	_source.hold = {}
	if not _gates.is_open():
		var _stood := _gates.open(_ids, player.ball_position(), Vector3.FORWARD)
	var row := _gates.offers.size()
	var facing: Vector3 = _gates.offers[0]["facing"]
	var across := facing.cross(Vector3.UP)
	# The gate at the end of the row.
	var gate := 0
	for i in row:
		var one: Vector3 = _gates.offers[i]["at"]
		var other: Vector3 = _gates.offers[gate]["at"]
		if (one - other).dot(across) > 0.0:
			gate = i
	var at: Vector3 = _gates.offers[gate]["at"]
	at += Vector3.UP * LIFT_M + across * (RewardGates.REACH + PAST_ROW_M if kind == BESIDE else 0.0)
	Engine.physics_ticks_per_second = WAIT_HZ
	for i in 3 * WAIT_HZ:
		await _c.roll_to(at - facing * 14.0, 1)
		if _gates.armed(gate):
			break
	Engine.physics_ticks_per_second = hz
	var armed := _gates.armed(gate)
	abilities.refill()
	_game.camera.yaw = atan2(-facing.x, -facing.z)
	_game.camera.pitch = 0.0
	_taken = 0
	_blinks.clear()
	_source.hold = hold
	var from := BEFORE_M
	match kind:
		CARRIED:
			from += 10.0
		SHORT, CUT:
			from += FAR_M
		TWICE:
			from = TWICE_M
	player.reset_to(at - facing * from, facing * ROLL_MS)
	await _c.ticks(HORDE_TICKS + 2)
	# The press is read in this tick and blinks in the next.
	while in_tick >= 0 and (Engine.get_physics_frames() + 1) % HORDE_TICKS != in_tick:
		await physics_frame
	var before := (player.ball_position() - at).dot(facing)
	var early := _taken
	var wall: StaticBody3D = null
	if kind == CUT:
		wall = _wall(player.ball_position() + facing * WALL_M, facing)
		await physics_frame
	_source.press = {"shift_pressed": true}
	var longest := 0.0
	var lit: Array[int] = [_gates.lit()]
	var was := player.ball_position()
	for i in HORDE_TICKS * 2:
		await physics_frame
		longest = maxf(longest, was.distance_to(player.ball_position()))
		was = player.ball_position()
		if not _gates.lit() in lit:
			lit.append(_gates.lit())
		if kind == TWICE and _blinks.size() == 1 and i < HORDE_TICKS and _source.press.is_empty():
			abilities.refill()
			_source.press = {"shift_pressed": true}
		if kind == CARRIED and _blinks.size() == 1:
			_blinks.append(0.0)
			player.reset_to(at + facing * 6.0, facing * ROLL_MS)
			longest = maxf(longest, _blinks[0])
	var behind := (player.ball_position() - at).dot(facing)
	if kind == SHORT or kind == CUT:
		var ends := "armed %s, %.1f m to %.1f m, longest step %.2f m, blinks %s" % [armed, before, behind, longest, _blinks]
		if kind == SHORT:
			var _far := _t.check("%s: the blink ends about 40 m short" % label, armed and _blinks.size() == 1 and longest > RewardGates.LEAP_M and absf(behind + 40.0) < 4.0, ends)
		else:
			wall.free()
			var _cut := _t.check("%s: the wall cuts the blink short" % label, armed and _blinks.size() == 1 and longest > 1.0 and longest < WALL_M and behind < -30.0, ends)
		var _dark := _t.eq("%s: gates that stood lit" % label, lit, [-1])
		return
	if kind == TWICE:
		var _two := _t.check("%s: both lie between the same two looks" % label, _blinks.size() == 2 and _blink_tick % HORDE_TICKS > LOOK + 1
			and before < -RewardGates.LEAP_M, "blinks %s, the last in tick %d" % [_blinks, _blink_tick % HORDE_TICKS])
	var _premise := _t.check("%s: one step carries the ball over the line, further than it can roll" % label, armed and early == 0 and (in_tick < 0 or kind == TWICE or _blink_tick % HORDE_TICKS == in_tick) and not _blinks.is_empty()
		and before < 0.0 and behind > 0.0 and longest > RewardGates.LEAP_M, "armed %s, %.1f m to %.1f m, longest step %.2f m, blinks %s in tick %d" % [armed, before, behind, longest, _blinks, _blink_tick % HORDE_TICKS])
	var _cards := _t.eq("%s: cards" % label, _taken, 1 if kind in [THROUGH, TWICE] else 0)


func _wall(at: Vector3, facing: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = WALL_SIZE
	holder.shape = box
	wall.add_child(holder)
	root.add_child(wall)
	wall.global_transform = Transform3D(Basis.looking_at(facing), at)
	return wall
