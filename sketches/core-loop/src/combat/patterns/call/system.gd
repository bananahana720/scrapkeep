extends "res://src/combat/patterns/pattern_system.gd"

# Trial 1, call and answer. One machine at a time plays: it lifts a hammer for a bar while the ways through stand up, then
# rows of torn plates come at the ball in time with the music, then it rests for a bar. Ram it while it plays and the rest
# never comes. Throw it on the beat and as many rows as it had played run out before it, in the player's own colour.
# Nothing here touches the ball's speed, its way or the aim.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Caller := preload("res://src/combat/patterns/call/caller_sign.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const PatternField := preload("res://src/combat/patterns/pattern_field.gd")
const Phrase := preload("res://src/combat/patterns/call/phrase.gd")
const Rows := preload("res://src/combat/patterns/call/rows.gd")
const View := preload("res://src/combat/patterns/call/plates_view.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SOURCE := "call_row"
# What a row costs is the damage rule's to say. This only tells it that it is a blow and no push.
const BLOW := 1.0
const FLIES_M := 4.0
const FAR_M := 130.0
# Who calls stands ahead, so that the way through leads to it.
const AHEAD_DOT := 0.8
const ROLLS_MPS := 8.0
const AGAIN_S := 0.6
const STOLEN_S := 3.5
const MOST_STOLEN := 5
# A thrown machine tears out the plates this near to its way.
const TEARS_M := 3.2
const CARRIERS := 3
# So many plates beside the way through go down with each helper that is rammed, so there is one way and it is wider.
const OPENS := 2
const OWN_BLOW_MPS := 24.0
# Steeper than this from the ball's ground to a plate's, and that plate is left out.
const STEEP_M := 4.0
const FIGURES := ["row", "row", "ring", "row", "gate"]
const WALLS := 1

var rows := Rows.new()
var view: View
var sign_of: Caller
var figures: Array = FIGURES
# What has been played, for the measures: seconds from the beat of every row that stood up, and the length of that beat.
var strikes: Array[Vector2] = []
var tally := {"calls": 0, "stolen": 0, "answers": 0, "torn": 0, "own_hits": 0, "hits": 0}

# How a phrase knows the ball and the ground. begin() takes them from the game; the bench sets its own, without machines.
var ball: Callable
var velocity: Callable
var ground: Callable
var count := 0
var dice := RandomNumberGenerator.new()

var _field: PatternField
var _combat: Node
var _caller: Node3D
var _carriers := {}
var _opened := 0
var _playing := false
var _wait := 0.0
var _ends := 0.0
var _deaf := 0.0
var _stolen := 0
var _stolen_until := 0.0
var _own_clock := 0.0
var _told := {}
var _wall := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WALLS)


func begin(field: Node3D) -> void:
	_field = field as PatternField
	_combat = _field.get_parent()
	ball = _field.player.ball_position
	velocity = _field.player.planar_velocity
	ground = _field.ground
	_show(_field)
	var _a := _field.events.enemy_struck.connect(_on_struck)
	var _b := _field.events.machine_thrown.connect(_on_thrown)


func _show(root: Node) -> void:
	view = View.new()
	root.add_child(view)
	view.setup()
	sign_of = Caller.new()
	root.add_child(sign_of)
	sign_of.setup()


# The machine that plays now, or null.
func caller() -> Node3D:
	return _caller if _playing else null


func clear() -> void:
	for bar in rows.bars:
		if view != null:
			view.take_back(bar)
	rows.bars.clear()
	_end_call()
	_wait = 1.0
	_stolen = 0
	rows.clock = 0.0
	_told.clear()


func dangers(within_s: float) -> Array[Danger]:
	return rows.dangers(within_s)


func step(delta: float) -> void:
	rows.clock += delta
	_own_clock += delta
	_deaf = maxf(0.0, _deaf - delta)
	# A machine that is gone must not be asked anything more.
	if not is_instance_valid(_caller):
		_caller = null
		if _playing and _field != null:
			_stop_phrase()
	_lead(delta)
	_note_strikes()
	if not rows.bars.is_empty():
		_tear_by_throws(delta)
		_meet_ball()
		_meet_machines()
		for bar in rows.drop_over():
			if view != null:
				view.take_back(bar)
			var _gone: bool = _told.erase(bar.id)
	elif not _playing:
		rows.clock = 0.0
	if view != null:
		view.tell_clock(rows.clock)
		sign_of.step(delta, _caller, _playing, rows.clock, _beat_s())


func _beat_s() -> float:
	var beat := MusicBeat.now()
	return beat.y if beat != Vector2.ZERO else Phrase.OWN_BEAT_S


func _lead(delta: float) -> void:
	if _field != null:
		AttackBudget.hold_new(_beat_s())
	if _playing:
		if _field != null and not _can_play(_caller):
			_stop_phrase()
		elif rows.clock >= _ends:
			_end_call()
			_wait = Phrase.REST_BEATS * _beat_s()
		else:
			_watch_carriers()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	# The call begins on a beat. Waiting for it only makes the rest longer.
	var beat := MusicBeat.now()
	if beat != Vector2.ZERO and beat.x > delta * 1.5:
		return
	if not _call():
		_wait = _beat_s() * 0.5


func _can_play(one: Node3D) -> bool:
	if not is_instance_valid(one) or not one.is_inside_tree() or one.is_queued_for_deletion():
		return false
	var enemy := one as EnemyBase
	if enemy == null:
		return one.has_method("is_dead") and not one.call("is_dead")
	return not enemy.is_dead() and not enemy.is_arriving() and not enemy.is_knocked_down()


func _call() -> bool:
	var where: Vector3 = ball.call()
	var moves: Vector3 = velocity.call()
	var at := _flat(where)
	# Who flies high lands later and somewhere else than the sums say, so nobody calls until the ball is nearly down.
	if where.y - float(ground.call(where.x, where.z)) > FLIES_M:
		return false
	var rolls := _flat(moves)
	var speed := rolls.length()
	var way := rolls.normalized()
	if _field != null:
		_caller = _pick(at, way, speed)
		if _caller == null:
			return false
		if speed < ROLLS_MPS:
			way = (_flat(_caller.global_position) - at).normalized()
			speed = maxf(0.0, rolls.dot(way))
		dice.seed = hash([count, roundi(at.x), roundi(at.y)])
	_carriers.clear()
	_opened = 0
	var beat_s := _beat_s()
	var figure := String(figures[count % figures.size()])
	var bars := _bars(figure, at, way, speed, beat_s)
	if bars.is_empty():
		_caller = null
		return false
	count += 1
	_playing = true
	tally.calls += 1
	_ends = 0.0
	for bar in bars:
		bar.raise_s += rows.clock
		bar.meet_s += rows.clock
		bar.owner_id = _caller.get_instance_id() if _caller != null else 0
		_ends = maxf(_ends, bar.meet_s)
		_place(bar)
	if _caller is EnemyBase:
		AttackBudget.clock_out(_caller, _ends - rows.clock)
	if _field != null:
		_hand_out_plates(at)
	return true


func _bars(figure: String, at: Vector2, way: Vector2, speed: float, beat_s: float) -> Array[Phrase.Bar]:
	var heavy := _caller is EnemyBase and not (_caller as EnemyBase).lets_through()
	if figure == "ring" or heavy:
		var ring := _ring(at, way, speed, beat_s)
		if ring != null:
			return [ring]
	if figure == "gate" and speed > ROLLS_MPS:
		var meet_s := Phrase.meets(0, speed, beat_s)
		var turn := Phrase.GATE_TURN * (1.0 if dice.randf() < 0.5 else -1.0)
		var gate := Phrase.gate(at + way * speed * meet_s, way, 8.0, turn, meet_s - Phrase.STANDS_BEATS * beat_s, meet_s)
		if _reaches(at, gate, speed):
			return [gate]
	var keep := dice.state
	for hand: float in [1.0, -1.0]:
		dice.state = keep
		var out: Array[Phrase.Bar] = []
		for bar: Phrase.Bar in Phrase.rows(at, way, speed, beat_s, dice, Phrase.MOST_ROWS, hand):
			if not _reaches(at, bar, speed):
				break
			out.append(bar)
		if not out.is_empty():
			return out
	return []


# One ring, when the caller stands far enough down the way for it to be seen in time.
func _ring(at: Vector2, way: Vector2, speed: float, beat_s: float) -> Phrase.Bar:
	var middle := _flat(_caller.global_position) if _caller != null else at + way * (speed * 2.4 + 15.0)
	var to := middle - at
	var closing := rolls_at(to, way, speed)
	var raise_s := Phrase.STANDS_BEATS * beat_s
	var meet_s := (to.length() - Phrase.RING_FROM_M + Phrase.ROW_MPS * raise_s) / (closing + Phrase.ROW_MPS)
	if meet_s < Phrase.WARN_S or meet_s > 6.0 or to.normalized().dot(way) < 0.9:
		return null
	# The way through lies beside the place where the ball would be, not beside the caller.
	var beside := (at + way * speed * meet_s - middle)
	# Its ways are a plate wider than those of a row, for a ring has no half plates, so they lie that much farther off.
	var gap := (Phrase.FIRST_OFF_M + Phrase.PLATE_HALF_M * 2.0) * (1.0 if dice.randf() < 0.5 else -1.0)
	return Phrase.ring(middle, beside, gap, raise_s, meet_s)


static func rolls_at(to: Vector2, way: Vector2, speed: float) -> float:
	return speed * way.dot(to.normalized())


# Whether the ball can get from its line into the gap of this row: no wall and no cliff lies between.
func _reaches(at: Vector2, bar: Phrase.Bar, speed: float) -> bool:
	if _field == null:
		return true
	var met := at + bar.way * speed * bar.meet_s + bar.way.orthogonal() * bar.gap
	var from: Vector3 = ball.call()
	var low: float = ground.call(met.x, met.y)
	if absf(low - from.y) > maxf(STEEP_M, met.distance_to(at) * 0.3):
		return false
	_wall.from = from + Vector3.UP
	_wall.to = Vector3(met.x, low + 2.0, met.y)
	return _field.get_world_3d().direct_space_state.intersect_ray(_wall).is_empty()


func _place(bar: Phrase.Bar) -> void:
	var middle: float = ground.call(bar.at.x, bar.at.y)
	var lasts := maxf(0.5, bar.meet_s - bar.raise_s)
	for i in bar.off.size():
		var from := bar.at + bar.off[i]
		var low: float = ground.call(from.x, from.y)
		var to := from + bar.moves[i] * lasts
		var later: float = ground.call(to.x, to.y)
		var _a := bar.ground.append(low)
		var _b := bar.climbs.append((later - low) / lasts)
		if absf(low - middle) > STEEP_M or absf(later - low) > STEEP_M:
			bar.gone[i] = 1
	rows.add(bar)
	if view != null:
		view.put(bar)


func _pick(at: Vector2, way: Vector2, speed: float) -> Node3D:
	var best: Node3D = null
	var best_worth := -INF
	for one: Node3D in _field.get_tree().get_nodes_in_group("enemy"):
		if not _can_play(one):
			continue
		var to := _flat(one.global_position) - at
		var far := to.length()
		var ahead := to.normalized().dot(way)
		if far > FAR_M or far < 6.0 or (speed >= ROLLS_MPS and ahead < AHEAD_DOT and one is EnemyBase):
			continue
		# A boss is heard and seen from any side. Of the others, the one the ball is about to reach, and not the same one twice while there is another.
		var worth := ahead * 40.0 - absf(far - speed * 2.0) - (50.0 if one == _caller else 0.0)
		if worth > best_worth:
			best_worth = worth
			best = one
	return best


# Small machines near by help to hold the rows up. Ram one, and the way through gets wider in all of them.
func _hand_out_plates(at: Vector2) -> void:
	var near: Array[EnemyBase] = []
	for one: Node3D in _field.get_tree().get_nodes_in_group("enemy"):
		var enemy := one as EnemyBase
		if enemy != null and enemy != _caller and enemy.lets_through() and _can_play(enemy) and _flat(enemy.global_position).distance_to(at) < FAR_M * 0.5:
			near.append(enemy)
	near.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool: return _flat(a.global_position).distance_squared_to(at) < _flat(b.global_position).distance_squared_to(at))
	for i in mini(CARRIERS, near.size()):
		_carriers[near[i].get_instance_id()] = i
	sign_of.hand_out(_carriers)


func _watch_carriers() -> void:
	for id: int in _carriers.keys():
		var enemy := instance_from_id(id) as EnemyBase if is_instance_id_valid(id) else null
		if enemy == null or enemy.is_dead() or enemy.is_knocked():
			_lose_place(id)


func _lose_place(id: int) -> void:
	var _gone: bool = _carriers.erase(id)
	_opened += 1
	for bar in rows.bars:
		if bar.mine or bar.kind != "row":
			continue
		for i in bar.off.size():
			if bar.column[i] >= 0 and bar.column[i] < _opened * OPENS:
				_tear(bar, i)
	if sign_of != null:
		sign_of.hand_out(_carriers)


func _tear(bar: Phrase.Bar, i: int) -> void:
	if bar.gone[i] != 0:
		return
	if view != null:
		view.tear(bar, i, rows.clock)
	bar.gone[i] = 1
	tally.torn += 1


func _end_call() -> void:
	_playing = false
	_carriers.clear()
	if sign_of != null:
		sign_of.hand_out(_carriers)


# The caller is out: what it has not played never comes, and what stands goes down.
func _stop_phrase() -> void:
	for bar in rows.bars:
		if not bar.mine and bar.ends_s > rows.clock:
			bar.ends_s = rows.clock
			if view != null:
				view.tell(bar)
	_end_call()
	_caller = null
	_wait = Phrase.REST_BEATS * _beat_s()


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if _carriers.has(enemy.get_instance_id()) and kind == "ram":
		_lose_place(enemy.get_instance_id())
	if not _playing or enemy != _caller or kind != "ram":
		return
	var played := 1
	for bar in rows.bars:
		played += int(not bar.mine and bar.raise_s <= rows.clock)
	_stolen = mini(played, MOST_STOLEN)
	_stolen_until = _own_clock + STOLEN_S
	tally.stolen += 1
	_stop_phrase()
	sign_of.stolen(enemy, _stolen)


func _on_thrown(_enemy: Node3D, from: Vector3, way: Vector3, on_beat: bool) -> void:
	if _stolen <= 0 or _own_clock > _stolen_until:
		return
	if on_beat:
		tally.answers += 1
		var flat := _flat(way).normalized()
		for i in _stolen:
			var at := _flat(from) + flat * Phrase.OWN_STEP_M * (i + 0.5)
			var bar := Phrase.own_row(at, flat, rows.clock + i * _beat_s() * 0.5)
			_place(bar)
	_stolen = 0
	sign_of.stolen(null, 0)


func _note_strikes() -> void:
	for bar in rows.bars:
		if not _told.has(bar.id) and rows.clock >= bar.raise_s:
			_told[bar.id] = true
			if not bar.mine and bar.ends_s > rows.clock:
				strikes.append(Vector2(MusicBeat.since(0.0), MusicBeat.now().y))


func _meet_ball() -> void:
	var at: Vector3 = ball.call()
	var flat := _flat(at)
	for bar in rows.bars:
		if bar.mine or not rows.live(bar):
			continue
		if rows.is_past(bar, flat):
			bar.ends_s = rows.clock
			if view != null:
				view.tell(bar)
			continue
		if _deaf > 0.0 or bar.met.has(0) or rows.touches(bar, flat, at.y - Tuning.RADIUS, Rows.BALL_R) < 0:
			continue
		# One row hurts once.
		bar.met[0] = true
		_deaf = AGAIN_S
		tally.hits += 1
		if _field != null:
			_field.hurt.call(BLOW, Vector3.ZERO, SOURCE)


# The player's own rows hit every machine once, and break the plates they run into.
func _meet_machines() -> void:
	for bar in rows.bars:
		if not bar.mine or not rows.live(bar):
			continue
		for one: Node3D in _field.get_tree().get_nodes_in_group("enemy"):
			var id := one.get_instance_id()
			if bar.met.has(id) or not _can_play(one):
				continue
			var wide := (one as EnemyBase).radius if one is EnemyBase else 2.0
			if rows.touches(bar, _flat(one.global_position), one.global_position.y - wide, wide) >= 0:
				bar.met[id] = true
				tally.own_hits += 1
				_combat.call("strike", one, "pin", MachineThrow.pin_damage(OWN_BLOW_MPS))
		for red in rows.bars:
			if red.mine or red.ends_s <= rows.clock:
				continue
			for i in red.off.size():
				if red.gone[i] == 0 and rows.touches(bar, red.centre(i, rows.clock), red.ground[i], 1.0) >= 0:
					_tear(red, i)


func _tear_by_throws(delta: float) -> void:
	if _combat == null:
		return
	var thrown: MachineThrow = _combat.get("machine_throw")
	var ways := thrown.flown(delta)
	for hulk: Dictionary in thrown.sent:
		var at: Vector3 = hulk["at"]
		var speed: Vector3 = hulk["vel"]
		ways.append(PackedVector3Array([at - speed * delta, at]))
	for line in ways:
		for bar in rows.bars:
			if bar.mine or bar.ends_s <= rows.clock:
				continue
			for i in bar.off.size():
				if bar.gone[i] == 0:
					var place := bar.centre(i, rows.clock)
					if place.distance_to(Geometry2D.get_closest_point_to_segment(place, _flat(line[0]), _flat(line[1]))) < TEARS_M:
						_tear(bar, i)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
