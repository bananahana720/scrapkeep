extends RefCounted

# Tally's crew. A machine that Tally throws gets up where it ends and waits for a call. Two calls send it: a tag goes
# for the machine looked at, a whistle brings it home to the ball. Either way it runs in a line and strikes what stands on it as a
# thrown machine does: on the beat it goes through them all, off the beat it stops at the first. One that comes home rings
# before the ball again, and the next press throws it. By itself it does nothing, and after a while it lies down.
# Tally is never long without one: where machines are and nobody is up, a spare comes after a while.
# The dial crew (movement/tuning.gd) turns it on.
signal called(home: bool, on_beat: bool, heard: int)
signal joined(at: Vector3)

const AllyHusk := preload("res://src/combat/ally_husk.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const GETS_UP_S := 0.35
# It leans into a run before it goes, and is as hard as it is fast. So a call across the whole crowd beats three short ones.
const LEANS_S := 0.12
const GAINS_MPS2 := 70.0
const RUNS_S := 2.5
const HOME_M := 4.0
const HOME_UP_M := 6.0
const THERE_M := 1.5
const STEP_UP_M := 4.0
const TAG_S := 6.0
# One farther off does not hear a call.
const HEARS_M := 50.0
const LEAST_MPS := 28.0
# After a run it finds its feet again. One under way hears nothing, so a hasty call costs the good one after it.
const RESTS_S := 0.5
const TAG_UP_M := 12.0
const TAP_GAP_S := 0.25
# A call this soon after another one is no answer to the beat.
const ALONE_S := 0.2
const SHARE := 0.8
const SPARE_S := 5.0
const SPARE_M := 7.0
const SPARE_SEES_M := 45.0
# The little one that Tally keeps for that.
const SPARE := {"kind": "chaser", "elite": false, "radius": 1.0, "half_height": 1.2}
const LANDS_S := 1.8
const WALLS := 1


# One run of one helper.
class Run:
	var home := false
	var tagged := 0
	var to := Vector3.ZERO
	var on_beat := false
	var mps := 0.0
	var leans := LEANS_S
	var lasts := RUNS_S
	var met := {}


# A helper before the ball or in the air. Combat moves its hulk, and it follows.
class Hand:
	var hulk := {}
	var thrown_s := 0.0


var player: PlayerBall
var tuning: Tuning
var share := SHARE
var husks: AllyHusk
var throws: MachineThrow
# () -> whether the pilot who plays has a crew.
var leads := Callable()
var pin := Callable()
var heft := Callable()
var near := Callable()
# (hulk) -> whether combat moves it from now on.
var carry := Callable()
var calls := 0
var calls_on_beat := 0
var struck := 0
var homes := 0
var _runs := {}
var _hands := {}
var _rises := {}
var _rests := {}
var _tag := 0
var _tag_left := 0.0
var _clock := 0.0
var _tapped_at := -INF
var _called_at := -INF
var _alone := 0.0
var _wall := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WALLS)


func on() -> bool:
	return tuning.f("crew") > 0.0 and leads.is_valid() and leads.call()


## Whether right click is the whistle. Otherwise it stays the hook, and the key of the special whistles.
func whistles_by_hook() -> bool:
	return on() and tuning.f("crew_button") > 0.0


func clear() -> void:
	_runs.clear()
	_hands.clear()
	_rises.clear()
	_rests.clear()
	_alone = 0.0
	_tag = 0
	_tag_left = 0.0


func tagged() -> EnemyBase:
	var enemy := instance_from_id(_tag) as EnemyBase if _tag != 0 and is_instance_id_valid(_tag) else null
	return enemy if enemy != null and not enemy.is_dead() and _tag_left > 0.0 else null


func is_running(unit: Node3D) -> bool:
	return _runs.has(unit.get_instance_id())


## What Tally threw has ended at this place.
func raise(facts: Dictionary, at: Vector3) -> void:
	if facts.is_empty():
		return
	var unit := husks.raise_from(facts, at)
	if unit != null:
		_rises[unit.get_instance_id()] = GETS_UP_S
		joined.emit(at)


## The presses of this step, after a throw has taken its own.
func hears(delta: float) -> void:
	_clock += delta
	_tag_left = maxf(0.0, _tag_left - delta)
	if not on():
		return
	var intent := player.intent
	var whistles := player.called if whistles_by_hook() else intent.special_pressed
	if intent.fire_pressed:
		_tap()
	player.hold_fire()
	# The copper tools have left their keys.
	intent.special_pressed = false
	intent.special_held = false
	intent.line_pressed = false
	intent.line_held = false
	if whistles:
		_whistle()
	_spares(delta)


# Where nobody is up and machines are about, one of Tally's own comes.
func _spares(delta: float) -> void:
	_alone = 0.0 if not husks.husks.is_empty() or throws.ringing != null else _alone + delta
	var ball := player.ball_position()
	if _alone < SPARE_S:
		return
	var about: Array = near.call(ball, SPARE_SEES_M)
	if about.is_empty():
		return
	_alone = 0.0
	var sight: Vector3 = throws.looks.call()
	raise(SPARE, ball + sight.slide(Vector3.UP).normalized().cross(Vector3.UP) * SPARE_M)


func _tap() -> void:
	if _clock - _tapped_at < TAP_GAP_S:
		return
	var on_beat := MusicBeat.on_time() and _clock - _tapped_at > ALONE_S
	_tapped_at = _clock
	var target := throws.looked_at()
	if target == null:
		return
	_tag = target.get_instance_id()
	_tag_left = TAG_S
	_calls(false, _tag, target.global_position, on_beat)


func _whistle() -> void:
	var on_beat := MusicBeat.on_time() and _clock - _called_at > ALONE_S
	_called_at = _clock
	_calls(true, 0, player.ball_position(), on_beat)


func _calls(home: bool, tag: int, to: Vector3, on_beat: bool) -> void:
	var heard := 0
	for unit: AllyHusk.HuskUnit in husks.husks:
		if is_ready(unit) and unit.global_position.distance_to(to) <= HEARS_M:
			heard += 1
			_send(unit, home, tag, to, on_beat)
	calls += mini(heard, 1)
	calls_on_beat += mini(heard, 1) if on_beat else 0
	called.emit(home, on_beat, heard)


func is_ready(unit: AllyHusk.HuskUnit) -> bool:
	return is_instance_valid(unit) and not unit.in_hand and not unit.takeover_active and not _rises.has(unit.get_instance_id()) and not _runs.has(unit.get_instance_id()) \
			and float(_rests.get(unit.get_instance_id(), 0.0)) <= _clock


func _send(unit: AllyHusk.HuskUnit, home: bool, tag: int, to: Vector3, on_beat: bool) -> void:
	var run := Run.new()
	_runs[unit.get_instance_id()] = run
	run.home = home
	run.tagged = tag
	run.to = to
	run.on_beat = on_beat


## One helper, one step. True while the crew moves it, so that it does nothing by itself.
func moves(unit: AllyHusk.HuskUnit, delta: float) -> void:
	var id := unit.get_instance_id()
	var waits := not _hands.has(id) and not _runs.has(id)
	unit.flies.show_line(player.ball_position() if waits else Vector3.INF, unit.shift_left, husks.ground_at, delta)
	if _hands.has(id):
		_follows(unit, _hands[id], delta)
	elif _rises.has(id):
		_rises[id] -= delta
		if _rises[id] <= 0.0:
			var _up: bool = _rises.erase(id)
			var target := tagged()
			if target != null:
				_send(unit, false, _tag, target.global_position, false)
	elif _runs.has(id):
		if not _runs_on(unit, _runs[id], delta):
			var _over: bool = _runs.erase(id)
			if not unit.in_hand:
				_rests[id] = _clock + RESTS_S


func _runs_on(unit: AllyHusk.HuskUnit, run: Run, delta: float) -> bool:
	if run.home:
		run.to = player.ball_position()
	elif run.tagged != 0 and is_instance_id_valid(run.tagged) and not DamageDoor.dead(instance_from_id(run.tagged)) and not run.met.has(run.tagged):
		run.to = (instance_from_id(run.tagged) as Node3D).global_position
	var at := unit.global_position
	var flat := (run.to - at).slide(Vector3.UP)
	var far := flat.length()
	if run.home and far <= HOME_M and absf(run.to.y - at.y) <= HOME_UP_M:
		_comes_home(unit)
		return false
	if not run.home and far <= THERE_M:
		return false
	var way := flat / maxf(far, 0.01)
	unit.faces(way, delta)
	run.leans -= delta
	if run.leans > 0.0:
		return true
	run.lasts -= delta
	if run.lasts <= 0.0:
		return false
	run.mps = minf(run.mps + GAINS_MPS2 * delta, maxf(LEAST_MPS, throws.sends_mps(run.on_beat)))
	var next := at + way * minf(run.mps * delta, far)
	if _is_shut(at, next + way * unit.body_radius):
		return false
	unit.global_position = husks.ground_at(next)
	return _strikes(unit, run, way)


func _is_shut(from: Vector3, to: Vector3) -> bool:
	_wall.from = from + Vector3.UP * 1.6
	_wall.to = to + Vector3.UP * 1.6
	return not player.get_world_3d().direct_space_state.intersect_ray(_wall).is_empty()


# Whether it runs on.
func _strikes(unit: AllyHusk.HuskUnit, run: Run, way: Vector3) -> bool:
	if run.mps <= Weapons.PIN_MIN_SPEED:
		return true
	var at := unit.global_position
	for victim: Node3D in near.call(at, unit.body_radius + Weapons.PIN_RADIUS):
		var id := victim.get_instance_id()
		var to := (victim.global_position - at).slide(Vector3.UP)
		if run.met.has(id) or DamageDoor.dead(victim) or not victim.has_method("knock") or throws.has(id) \
				or absf(victim.global_position.y - at.y) > (TAG_UP_M if id == run.tagged else STEP_UP_M) or to.length() > unit.body_radius + Weapons.PIN_RADIUS + float(victim.get("radius")) or to.normalized().dot(way) < 0.3:
			continue
		run.met[id] = true
		struck += 1
		var weighs: float = heft.call()
		pin.call(victim, to, run.mps, weighs * share * (MachineThrow.BEAT_HITS if run.on_beat else 1.0), MachineThrow.BREAKS[1 if run.on_beat else 0])
		if not run.on_beat:
			return false
	return true


# It rings before the ball, if there is room. Otherwise it waits where it is.
func _comes_home(unit: AllyHusk.HuskUnit) -> void:
	var id := unit.get_instance_id()
	var hulk := {"at": unit.global_position + Vector3.UP * unit.half_height, "vel": player.planar_velocity(), "radius": unit.body_radius,
		"of": id, "left": 1.0, "hit": {}, "mult": heft.call()}
	if not throws.has_room() or not carry.call(hulk):
		return
	throws.takes_up(hulk)
	homes += 1
	unit.in_hand = true
	var hand := Hand.new()
	hand.hulk = hulk
	_hands[id] = hand


func _follows(unit: AllyHusk.HuskUnit, hand: Hand, delta: float) -> void:
	var at: Vector3 = hand.hulk["at"]
	unit.global_position = at - Vector3.UP * unit.half_height
	# It does not lie down in the player's hands.
	unit.shift_left = maxf(unit.shift_left, GETS_UP_S + LANDS_S)
	if throws.carries(unit.get_instance_id()):
		return
	hand.thrown_s += delta
	if hand.hulk.has("whole") and float(hand.hulk["left"]) > 0.0 and hand.thrown_s < LANDS_S:
		return
	var _let_go: bool = _hands.erase(unit.get_instance_id())
	unit.in_hand = false
	unit.global_position = husks.ground_at(at)
	_rises[unit.get_instance_id()] = GETS_UP_S
