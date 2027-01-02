extends Node

# Dodging design 2, "Loose wheels" (the dial patterns.system at 2). Small machines set runaway wheels loose on the beat.
# The edge of a wheel hurts, its side is the player's to hit: the line the ball takes decides which it is. A wheel hit from
# the side is the player's. It rolls on along the ball's line, and a press throws it where the player looks. On the beat it
# goes through a whole row, off the beat it stops in the first thing. A shot at the hub lays it flat.
# Combat steps this. Nothing here touches the ball or the aim.

const WheelField := preload("res://src/combat/patterns/wheels/wheel_field.gd")
const WheelView := preload("res://src/combat/patterns/wheels/wheel_view.gd")
const WheelScore := preload("res://src/combat/patterns/wheels/wheel_score.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Context := preload("res://src/core/context.gd")
const Ground := preload("res://src/combat/ground.gd")
const GameEvents := preload("res://src/core/game_events.gd")

signal set_loose(figure: String, count: int)
signal struck_ground(at: Vector3, off_beat_s: float)
signal edge_met(at: Vector3)
signal side_met(at: Vector3, thrown: bool)
signal felled(at: Vector3, how: String)

const DIAL := "patterns.system"
const MINE := 2
# The beat while no music keeps time.
const OWN_BEAT_S := 0.47
# A wheel rises for so many beats before it rolls, and never for less than this.
const RISE_BEATS := 2
const WARN_S := 0.9
const SMALL := Vector2(1.5, 0.4)
const BIG := Vector2(2.6, 0.5)
# The big ones have four lugs and the small ones two, so a beat is a quarter or half a turn.
const BIG_TURN := 0.25
const SMALL_TURN := 0.5
const RUNS_M := 64.0
const LEAST_M := 12.0
# A wheel that comes head on is met no sooner than this after it has begun to roll.
const MET_AFTER_S := 1.0
const TRAIN_FROM_M := 16.0
const SPOKES_FROM_M := 9.0
# A step this high in one pitch ends the path, and so does a drop.
const STEP_M := 1.3
const CREW_M := 130.0
const CREW_LEFT_BEATS := 2
# The ball takes a wheel from the side only if it rolls. A slow one only topples it.
const TAKES_MPS := 6.0
const RING_S := 1.2
const FAR_M := 26.0
const PLAIN_MPS := 6.0
const BEAT_MPS := 13.0
const LEAST_MPS := 18.0
const AIM := deg_to_rad(14.0)
const REACH_M := 60.0
const QUIET_S := 0.3
const MOST := 48
const SOURCE := "loose_wheel"
const WALLS := 1

var field := WheelField.new()
var view := WheelView.new()
# What the robot and the yard count.
var tally := {"loose": 0, "edge": 0, "side": 0, "thrown": 0, "thrown_on_beat": 0, "felled_by_wheel": 0, "felled_by_shot": 0, "felled_by_machine": 0, "machines": 0, "brushed": 0}
# A yard may ask for one figure again and again, or for none.
var only := ""
var _ctx: Context
var _combat: Node
var _ground: Ground
var _was := Vector3.INF
var _beat_was := INF
var _beats := 0
var _wait := 2
var _turn := 0
var _figure := 0
var _joined := {}
var _quiet_from := -INF
var _ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WALLS)


## The system for this run, or null with the dial elsewhere.
static func make(ctx: Context, combat: Node, ground: Ground) -> Object:
	if int(ChallengeDials.f(DIAL)) != MINE:
		return null
	var wheels: Node = new()
	wheels.call(&"_setup", ctx, combat, ground)
	combat.add_child(wheels)
	return wheels


func _setup(ctx: Context, combat: Node, ground: Ground) -> void:
	name = "LooseWheels"
	_ctx = ctx
	_combat = combat
	_ground = ground
	view.setup(field)
	add_child(view)
	var _entered := ctx.events.stage_entered.connect(func(_stage: int, _retry: bool) -> void: clear())
	var _arena := ctx.events.boss_arena_entered.connect(clear)
	var _phase := ctx.events.boss_phase_changed.connect(func(_phase: int, _name: String) -> void: clear())


func clear() -> void:
	field.clear()
	_joined.clear()
	_was = Vector3.INF
	_wait = 2
	_turn = 0
	_quiet_from = -INF
	view.show_field(_joined)


func dangers(within_s: float) -> Array:
	return field.dangers(within_s)


# Seconds since the last beat and in a beat. Without music the clock of its own goes on.
func beat() -> Vector2:
	var heard := MusicBeat.now()
	return heard if heard != Vector2.ZERO else Vector2(fmod(field.clock, OWN_BEAT_S), OWN_BEAT_S)


# Before the thrown machines and the gun look at this step's press.
func step(delta: float) -> void:
	var ball: Vector3 = _ctx.player.ball_position()
	if _was == Vector3.INF or _was.distance_to(ball) > 12.0:
		_was = ball
	for wheel in field.wheels:
		if wheel.owned and (not is_instance_valid(wheel.owner) or _is_done(wheel.owner)):
			wheel.owned = false
			if wheel.state == WheelField.RISES:
				_fell(wheel, "crew")
			elif wheel.state == WheelField.ROLLS:
				wheel.ends = minf(wheel.ends, field.clock + CREW_LEFT_BEATS * beat().y)
	for touch in field.step(delta, _was, ball):
		_touched(touch, ball)
	_was = ball
	_step_mine(delta, ball)
	_step_machines(delta)
	_press(ball)
	_step_beat(ball)
	view.show_field(_joined)


static func _is_done(machine: Node3D) -> bool:
	return machine.has_method(&"is_dead") and bool(machine.call(&"is_dead"))


# --- what the ball meets

func _touched(touch: WheelField.Touch, ball: Vector3) -> void:
	var wheel := touch.wheel
	if wheel.state != WheelField.ROLLS:
		return
	var way: Vector3 = _ctx.player.state.velocity.slide(Vector3.UP)
	if touch.edge:
		_fell(wheel, "ball")
		if bool(_combat.call(&"blows_live")) and _live(wheel):
			tally["edge"] += 1
			edge_met.emit(touch.at)
		return
	tally["side"] += 1
	side_met.emit(touch.at, false)
	if way.length() < TAKES_MPS:
		_fell(wheel, "ball")
		return
	wheel.ring = MusicBeat.past_a_beat(RING_S)
	wheel.met.clear()
	_roll_mine(wheel, way.normalized(), way.length() + PLAIN_MPS)
	_spark(ball.lerp(wheel.hub(field.clock), 0.5), Color(0.95, 0.9, 0.75), "ricochet_klang")


# What hurts is the edge that the field has just found at the ball.
func _live(wheel: WheelField.Wheel) -> bool:
	var hit: bool = _ctx.run.big_hit(SOURCE)
	if hit:
		_spark(wheel.hub(field.clock), Color(0.95, 0.9, 0.75), "ricochet_klang")
	return hit


func _fell(wheel: WheelField.Wheel, how: String) -> void:
	field.fall(wheel)
	felled.emit(wheel.hub(field.clock), how)


# --- the player's own wheel

func _roll_mine(wheel: WheelField.Wheel, way: Vector3, speed: float) -> void:
	var path := _lay(wheel.foot(field.clock), way, RUNS_M, false)
	var _joint: bool = _joined.erase(wheel.id)
	if path.size() < 3:
		_fell(wheel, "wall")
		return
	field.take(wheel, path, maxf(speed, LEAST_MPS))


func _press(ball: Vector3) -> void:
	var intent: Object = _ctx.player.intent
	if _quiet_from > -INF:
		var again := bool(intent.get(&"fire_pressed")) and field.clock > _quiet_from
		if field.clock - _quiet_from < QUIET_S and not again:
			_ctx.player.hold_fire()
		else:
			_quiet_from = -INF
	var throws: MachineThrow = _combat.get(&"machine_throw")
	# One press, one answer, and a machine in hand goes first.
	if not _ctx.player.struck_out or (throws.ringing != null and throws.ringing.at().distance_to(ball) <= MachineThrow.FAR_M):
		return
	var held: WheelField.Wheel = null
	for wheel in field.wheels:
		if wheel.state == WheelField.MINE and wheel.ring > 0.0 and wheel.hub(field.clock).distance_to(ball) <= FAR_M:
			held = wheel
	if held == null:
		return
	var sight: Vector3 = _ctx.aim_forward().slide(Vector3.UP).normalized()
	var from := held.hub(field.clock)
	held.ring = 0.0
	held.thrown = true
	held.on_beat = MusicBeat.on_time() if MusicBeat.now() != Vector2.ZERO else _own_on_time()
	held.met.clear()
	tally["thrown"] += 1
	tally["thrown_on_beat"] += 1 if held.on_beat else 0
	_roll_mine(held, _aimed(from, sight), _ctx.player.state.velocity.slide(Vector3.UP).length() + (BEAT_MPS if held.on_beat else PLAIN_MPS))
	side_met.emit(from, true)
	if bool(intent.get(&"fire_pressed")):
		_quiet_from = field.clock
		_ctx.player.hold_fire()


func _own_on_time() -> bool:
	var now := beat()
	return minf(now.x, now.y - now.x) <= MusicBeat.ON_TIME_S


# To the machine nearest the line of sight, or straight on.
func _aimed(from: Vector3, sight: Vector3) -> Vector3:
	var best := sight
	var least := AIM
	for machine in _machines():
		var to := (machine.global_position - from).slide(Vector3.UP)
		if to.length() < 2.0 or to.length() > REACH_M:
			continue
		var off := sight.angle_to(to)
		if off < least:
			least = off
			best = to.normalized()
	return best


func _machines() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var machine := node as Node3D
		if machine != null and not _is_done(machine):
			out.append(machine)
	return out


func _step_mine(delta: float, _ball: Vector3) -> void:
	var others: Array[Node3D] = []
	for wheel in field.wheels:
		if wheel.state != WheelField.MINE:
			continue
		if others.is_empty():
			others = _machines()
		wheel.ring = maxf(0.0, wheel.ring - delta)
		_mine_meets(wheel, delta, others)


func _mine_meets(wheel: WheelField.Wheel, delta: float, machines: Array[Node3D]) -> void:
	var hub := wheel.hub(field.clock)
	var way := wheel.way(field.clock)
	var from := hub - way * wheel.speed * delta
	for other in field.wheels:
		if other.state > WheelField.ROLLS or wheel.met.has(other.id):
			continue
		var at := other.hub(field.clock)
		if Geometry3D.get_closest_point_to_segment(at, from, hub).distance_to(at) > wheel.r + other.r * 0.6:
			continue
		wheel.met[other.id] = true
		tally["felled_by_wheel"] += 1
		_fell(other, "wheel")
		_spark(at, Color(0.95, 0.9, 0.75), "ricochet_ping")
		if not wheel.on_beat:
			_fell(wheel, "spent")
			return
	var throws: MachineThrow = _combat.get(&"machine_throw")
	for machine in machines:
		if not is_instance_valid(machine) or _is_done(machine) or wheel.met.has(machine.get_instance_id()):
			continue
		var at := machine.global_position
		var wide: float = machine.get(&"radius") if machine.get(&"radius") != null else 1.0
		var near := Geometry3D.get_closest_point_to_segment(at, from, hub)
		if (at - near).slide(Vector3.UP).length() > wheel.r + wide or absf(at.y - near.y) > wheel.r + wide + 1.5:
			continue
		wheel.met[machine.get_instance_id()] = true
		tally["machines"] += 1
		_strikes(machine, way, wheel, throws)
		if not wheel.on_beat:
			_fell(wheel, "spent")
			return


# As hard as a thrown machine.
func _strikes(machine: Node3D, way: Vector3, wheel: WheelField.Wheel, throws: MachineThrow) -> void:
	var weighs := float(_combat.call(&"heft")) * (MachineThrow.BEAT_HITS if wheel.on_beat else 1.0)
	if machine is EnemyBase:
		throws.pin.call(machine, way, wheel.speed, weighs)
	else:
		_combat.call(&"strike", machine, "pin", MachineThrow.pin_damage(wheel.speed) * weighs)


# A machine that the player has thrown lays flat what it crosses.
func _step_machines(delta: float) -> void:
	var throws: MachineThrow = _combat.get(&"machine_throw")
	var flown := throws.flown(delta)
	for hulk: Dictionary in throws.sent:
		var at: Vector3 = hulk["at"]
		var speed: Vector3 = hulk["vel"]
		flown.append(PackedVector3Array([at - speed * delta, at]))
	for way in flown:
		for wheel in field.wheels:
			if wheel.state > WheelField.ROLLS:
				continue
			var hub := wheel.hub(field.clock)
			if Geometry3D.get_closest_point_to_segment(hub, way[0], way[1]).distance_to(hub) <= wheel.r + 1.0:
				tally["felled_by_machine"] += 1
				_fell(wheel, "machine")


## A shot of the player's went from here to there. True when it has laid a wheel flat.
func shot(from: Vector3, to: Vector3, wide: float) -> bool:
	var wheel := field.shot(from, to, wide)
	if wheel == null:
		return false
	tally["felled_by_shot"] += 1
	_fell(wheel, "shot")
	return true


func _spark(at: Vector3, tone: Color, sound: String) -> void:
	var effects: Object = _combat.get(&"effects")
	effects.call(&"spark", at, tone)
	var audio: Object = _combat.call(&"cannon_audio")
	if audio != null:
		var _played: Variant = audio.call(&"play_at", sound, at)


# --- the score

func _step_beat(ball: Vector3) -> void:
	var now := beat()
	var struck := now.x < _beat_was
	_beat_was = now.x
	for wheel in field.wheels:
		if field.brushed(wheel, ball):
			tally["brushed"] += 1
			_ctx.events.near_miss.emit(SOURCE, wheel.hub(field.clock))
	if not struck:
		return
	_beats += 1
	_tell_strikes(ball)
	_wait -= 1
	if _wait > 0:
		return
	_wait = 1
	if field.wheels.size() > MOST or not bool(_combat.call(&"blows_live")):
		return
	var boss := _boss()
	var crew := _crew(ball) if boss == null else []
	var row := WheelScore.BOSS if boss != null else WheelScore.of_crew(crew.size())
	if row.is_empty():
		return
	var figure := only if only != "" else WheelScore.figure(row, _turn)
	if play(figure, boss if boss != null else _leader(crew, ball), boss != null):
		_turn += 1
		_wait = int(row["every"])


func _boss() -> Node3D:
	var boss: Object = _ctx.boss
	if boss == null or not boss.has_method(&"active") or not bool(boss.call(&"active")) or int(boss.get(&"phase")) != 1:
		return null
	return boss.get(&"ship")


func _crew(ball: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for machine in _machines():
		if machine is EnemyBase and machine.global_position.distance_to(ball) <= CREW_M and not (machine as EnemyBase).is_big_body():
			out.append(machine)
	return out


# The one that stands most nearly ahead of the ball leads.
func _leader(crew: Array, ball: Vector3) -> Node3D:
	var way := _ball_way()
	var best: Node3D = crew[0]
	var most := -INF
	for machine: Node3D in crew:
		var to := (machine.global_position - ball).slide(Vector3.UP)
		var ahead := to.normalized().dot(way) - to.length() * 0.002
		if ahead > most:
			most = ahead
			best = machine
	return best


func _ball_way() -> Vector3:
	var way: Vector3 = _ctx.player.state.velocity.slide(Vector3.UP)
	return way.normalized() if way.length() > 3.0 else _ctx.aim_forward().slide(Vector3.UP).normalized()


## Sets one figure of the score loose. False when the ground has no room for it.
func play(id: String, owner: Node3D, is_boss := false) -> bool:
	var figure: Dictionary = WheelScore.FIGURES[id]
	var now := beat()
	var wait := RISE_BEATS * now.y - now.x
	while wait < WARN_S:
		wait += now.y
	var size := BIG if figure.get("big", false) else SMALL
	var speed := TAU * size.x * (BIG_TURN if figure.get("big", false) else SMALL_TURN) / now.y
	_figure += 1
	var made := 0
	for lot in int(figure.get("then", 0)) + 1:
		var starts := wait + lot * int(figure.get("every", 0)) * now.y
		made += _lot(figure, lot, owner, is_boss, size, speed, starts)
	if made > 0:
		tally["loose"] += made
		set_loose.emit(id, made)
	return made > 0


func _lot(figure: Dictionary, lot: int, owner: Node3D, is_boss: bool, size: Vector2, speed: float, starts: float) -> int:
	var ball: Vector3 = _ctx.player.ball_position()
	var rolls: Vector3 = _ctx.player.state.velocity.slide(Vector3.UP)
	var ahead := _ball_way()
	var side := Vector3.UP.cross(ahead)
	var abreast := int(figure["abreast"])
	var made := 0
	var last: WheelField.Wheel = null
	for i in abreast:
		var from := ball
		var way := ahead
		match String(figure["way"]):
			"on":
				# Each lot is met after the one before it, for it starts later and no nearer.
				var far := rolls.length() * (starts + MET_AFTER_S) + speed * MET_AFTER_S
				var stands := (owner.global_position - ball).slide(Vector3.UP).dot(ahead)
				var aside := (i - (abreast - 1) * 0.5) * float(figure.get("apart", 0.0))
				if lot % 2 == 1:
					aside += float(figure["apart"]) * 0.5
				from = ball + ahead * clampf(stands, far, far + 20.0) + side * aside
				way = -ahead
			"across":
				var hand := 1.0 if (owner.global_position - ball).dot(side) >= 0.0 else -1.0
				var starts_0 := starts - lot * int(figure.get("every", 0)) * beat().y
				var reach := rolls.length() * (starts_0 + TRAIN_FROM_M / speed) + float(figure.get("aside_m", 0.0))
				from = ball + ahead * maxf(reach, 18.0) + side * hand * TRAIN_FROM_M
				way = -side * hand
			"out":
				way = Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 0.5 * (_figure % 2)) / abreast)
				from = owner.global_position + way * SPOKES_FROM_M
		var path := _lay(from, way, RUNS_M, bool(figure.get("turns", false)))
		if path.size() * WheelField.PITCH < LEAST_M:
			last = null
			continue
		var wheel := field.add(path, size.x, size.y, speed, starts)
		if wheel == null:
			return made
		wheel.owner = owner
		wheel.owned = not is_boss
		wheel.figure = _figure
		if figure.get("big", false) and last != null:
			_joined[wheel.id] = true
		last = wheel
		made += 1
	return made


# The path a wheel rolls along on the ground, to where a wall, a step or its strength ends it. One that `turns` comes back
# once off an upright wall.
func _lay(from: Vector3, way: Vector3, long: float, turns: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var spot := Vector3(from.x, _ground.height_at(from), from.z)
	out.append(spot)
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	var turned := not turns
	while out.size() * WheelField.PITCH < long:
		var next := spot + way * WheelField.PITCH
		next.y = _ground.height_at(next)
		if absf(next.y - spot.y) > STEP_M:
			break
		_ray.from = spot + Vector3.UP * 1.6
		_ray.to = next + way * 1.5 + Vector3.UP * 1.6
		var wall := space.intersect_ray(_ray)
		if not wall.is_empty():
			var face: Vector3 = wall["normal"]
			if turned or absf(face.y) > 0.3 or absf(face.slide(Vector3.UP).normalized().dot(way)) < 0.9:
				break
			turned = true
			way = -way
			continue
		out.append(next)
		spot = next
	return out


# Each wheel that rolls strikes the ground with a lug on the beat. How far off the beat it was goes to who measures it.
func _tell_strikes(ball: Vector3) -> void:
	var now := beat()
	var heard := false
	for wheel in field.wheels:
		if wheel.state != WheelField.ROLLS and wheel.state != WheelField.MINE:
			continue
		if wheel.state == WheelField.MINE:
			continue
		var share := BIG_TURN if wheel.r > 2.0 else SMALL_TURN
		var strikes := (field.clock - wheel.go) * wheel.speed / (TAU * wheel.r * share)
		var off := absf(strikes - roundf(strikes) - now.x / now.y) * now.y
		var at := wheel.foot(field.clock)
		struck_ground.emit(at, off)
		if not heard and at.distance_to(ball) < 40.0:
			heard = true
			_spark(at, Color(0.8, 0.7, 0.55), "dam_leaf_clunk")
