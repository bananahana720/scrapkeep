extends "res://tests/boss_big_blow_test.gd"
# smoke: timeout=600s fixed-fps=60
# slow: every mark of the first boss at two lengths of warning, and the told blows of two bosses in each phase
# guards: src/boss/boss_rules.gd aim_of
# guards: src/boss/boss.gd _commit_crane _commit_slag _commit_charge _commit_rush _step_vents _draw_rush coming_blow
# guards: src/boss/next_blow.gd on
# guards: src/boss/hazard.gd still_comes_to
# guards: src/boss/mind.gd coming_blow
# PLANT --plant-late-aim -> [brindle.tell_mult 0.7, crane: after its last move the big mark leaves no less time than an ordinary one]

# After a mark has moved for the last time the player gets away. A big mark leaves no less time for that than an ordinary
# one of the same kind, also with the shortest warnings. A ball that jumps over the scooter is not hit. The edge of
# the picture is told of the next blow that lands on a ball that lies still, and of none that does not. A blow that runs
# through its mark is told until it reaches the ball, and no longer once it has gone past a shielded one.
# Parts, by name after "--": aims, told, runs, rush. None named plays them all.
#
# Evidence limit: as in boss_big_blow_test, each boss is stepped by hand, 30 times a second. While the marks are timed no
# blow may land, or the boss would take the next ones back. Told is what coming_blow() says, not the picture.

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

# The rule's own number, not read from the game.
const AWAY_LEAST_S := 0.85
const KINDS := {1: ["crane"], 2: ["ring"], 3: ["bank", "charge"], 4: ["rush"]}
const ENOUGH := 2
const RUSH_HZ := 120
# What the hit of each blow that runs is called.
const RUNS := {"crane": "crane", "charge": "brindle_charge", "rush": "brindle_charge"}


# When a mark moved last and when it began to burn.
class Aim extends RefCounted:
	var kind := ""
	var big := false
	var shape := []
	var moved := 0.0
	var took := -1.0


var _timed := false
var _aims := {}
var _said := {}
var _shares := {}
var _lit := {}
var _named := 0
var _still := 0
var _wrong := PackedStringArray()
var _empty := 0
var _free_ticks := 0
var _stands_in := true


func _suite_name() -> String:
	return "boss_last_aim_test"


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	var hz := Engine.physics_ticks_per_second
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	_game.ctx.calm = true
	Brindle.start_run(_game)
	_game.events.player_hit.connect(_hit)
	Engine.physics_ticks_per_second = STEPS
	if _plays("aims"):
		for mult: float in [1.0, 0.7]:
			await _time_marks(mult)
	if _plays("told"):
		await _told_of(1)
	if _plays("runs"):
		for shielded: bool in [false, true]:
			await _told_runs(shielded)
	if _plays("rush"):
		Engine.physics_ticks_per_second = RUSH_HZ
		for jumps: bool in [false, true]:
			await _rush_over(jumps)
		Engine.physics_ticks_per_second = STEPS
	if _plays("told"):
		await _told_of(3)
	Engine.physics_ticks_per_second = hz
	_game.free()
	quit(_t.verdict())


# A plant alone names no part.
func _plays(part: String) -> bool:
	var named := T.plays(part)
	return named or not Array(T.own_words()).any(func(word: String) -> bool: return not word.begins_with("--"))


func _begin(world: int) -> void:
	_who = ["Brindle", "Waking", "Mind"][world - 1]
	_marks.clear()
	_seen.clear()
	_hits.clear()
	if world == 1:
		if _game.boss.active():
			_game.boss.exit_arena()
			_game.boss.enter_arena(Vector3.RIGHT * 18.0)
		else:
			Brindle.enter(_game, Vector3.RIGHT * 18.0)
		_boss = _game.boss
	else:
		Module.enter_world(_game, world)
		_boss = Module.module(_game, world)
	_game.run.set_max_hp(PLENTY)


# Stepped by hand he moves far between two ticks of the physics. So the ball is out of his way for the one that runs.
func _to_phase(phase: int) -> void:
	if _who == "Brindle":
		_game.player.reset_to(_boss.arena.point_at(0.0, 20.0, 60.0), Vector3.ZERO)
	await super(phase)


func _time_marks(mult: float) -> void:
	ChallengeDials.set_overrides({"brindle.tell_mult": mult})
	_begin(1)
	_timed = true
	for phase: int in KINDS:
		_aims.clear()
		await _to_phase(phase)
		for i in roundi(LONGEST_S * 4.0 / STEP_S):
			if phase == 2:
				# With his crates between them every ring that aims is a big one. Without them some are not.
				_boss.works.toss.skip(_boss.clock)
			_tick(true)
			if KINDS[phase].all(func(kind: String) -> bool: return _rests(kind, true).size() >= ENOUGH and _rests(kind, false).size() >= ENOUGH):
				break
		for kind: String in KINDS[phase]:
			var big := _rests(kind, true)
			var other := _rests(kind, false)
			var seen := "big %s, ordinary %s" % [big, other]
			var all := big.size() >= ENOUGH and other.size() >= ENOUGH
			var name := "brindle.tell_mult %.1f, %s: " % [mult, kind]
			var _a := _t.check(name + "after its last move the big mark leaves no less time than an ordinary one",
				all and big.min() >= other.min() - STEP_S * 1.01, seen)
			var _b := _t.check(name + "after the last move of any mark there is time to get away", all and minf(big.min(), other.min()) >= AWAY_LEAST_S, seen)
	_timed = false
	ChallengeDials.reset()


func _rests(kind: String, big: bool) -> Array[float]:
	var out: Array[float] = []
	for aim: Aim in _aims.values():
		if aim.kind == kind and aim.big == big and aim.took >= 0.0:
			out.append(snappedf(aim.took - aim.moved, 0.001))
	return out


# Never still, so that every step of an aim moves the mark.
func _spot() -> Vector3:
	if _timed:
		var _slot: bool = _game.run.claim_big_hit()
		return _boss.arena.point_at(_boss.clock * 0.25, BRINDLE_SPOTS[_boss.phase - 1] if _boss.phase < 4 else 12.0, _game.tuning.RADIUS)
	if _who == "Mind":
		return super()
	return _boss.arena.point_at(0.0, BRINDLE_SPOTS[_boss.phase - 1] if _boss.phase < 4 else 12.0, _game.tuning.RADIUS)


func _kind_of(mark: Node3D) -> String:
	var id: String = mark.attack_id
	if id.begins_with("crane_"):
		return "crane"
	if id == "slag_ring_bank":
		return "bank"
	if id.begins_with("slag_"):
		return "ring"
	return ("rush" if _boss.phase == 4 else "charge") if id == "charge" else id


func _note_marks() -> void:
	if _timed:
		_note_aims()
	else:
		super()
		_note_told()


func _note_aims() -> void:
	for node in _lying():
		var mark: Node3D = node
		# One he cues, and the first ring of his second phase, was shown before and does not aim.
		if mark.aim_seconds <= 0.0:
			continue
		var shape := [mark.centre, mark.heading, mark.r_in, mark.r_out, mark.a_from, mark.a_to, mark.length, mark.half_width]
		var aim: Aim = _aims.get(mark.get_instance_id())
		if aim == null:
			aim = Aim.new()
			aim.kind = _kind_of(mark)
			aim.big = mark.big
			aim.moved = _boss.clock
			_aims[mark.get_instance_id()] = aim
		elif aim.took < 0.0 and aim.shape != shape:
			aim.moved = _boss.clock
		if aim.took < 0.0 and mark.is_live():
			aim.took = _boss.clock
			if aim.big and T.plant_active("--plant-late-aim"):
				aim.moved += 0.3
		aim.shape = shape


# A ball in the marks and one beside them, until two blows have hit the first.
func _told_of(world: int) -> void:
	_begin(world)
	for phase: int in [1, 2, 3, 4]:
		await _to_phase(phase)
		for stands: bool in [true, false]:
			_stands_in = stands
			# Out of a mark as soon as that has stopped following the ball.
			_leaves_s = INF
			_said = {}
			_shares.clear()
			_lit.clear()
			_wrong.clear()
			_named = 0
			_still = 0
			_empty = 0
			_free_ticks = 0
			var hits := _hits.size()
			for i in roundi(45.0 / STEP_S):
				_tick(stands)
				if stands and _hits.size() >= hits + 2 and _named >= 2:
					break
			if stands:
				var _a := _t.check("%s %d: a still ball is told of every blow that lands on it, nearer and nearer" % [_who, phase],
					_hits.size() > hits and _named >= 2 and _wrong.is_empty(), "%d told, %d hits, wrong %s" % [_named, _hits.size() - hits, _wrong.slice(0, 4)])
			else:
				var _b := _t.check("%s %d: a ball out of every mark is told of none" % [_who, phase], _free_ticks > 60 and _empty == _free_ticks,
					"%d of %d ticks beside a mark" % [_empty, _free_ticks])


func _note_told() -> void:
	var ball: Vector3 = _game.player.shown_position()
	var now: Dictionary = _boss.coming_blow() if _boss.has_method("coming_blow") else {}
	var on_it := 0
	var warns := 0
	for node in _lying():
		var mark: Node3D = node
		var id := mark.get_instance_id()
		var fresh: bool = mark.is_live() and not _lit.has(id)
		if mark.is_live():
			_lit[id] = true
		else:
			warns += 1
			on_it += int(mark.contains(ball))
		if not _stands_in or not fresh or not mark.contains(ball) or _still < 2:
			continue
		if _said.is_empty() or not _said.at.is_equal_approx(mark.threat_at()) or _said.share < 0.9:
			var _a := _wrong.append("%s lands, told %s" % [mark.attack_id, _said])
		else:
			_named += 1
	if not now.is_empty():
		if not _said.is_empty() and now.at.is_equal_approx(_said.at) and now.share < _said.share and _said.share < 0.9:
			var _b := _wrong.append("share falls from %.2f to %.2f" % [_said.share, now.share])
	elif on_it > 0:
		var _c := _wrong.append("%d marks on the ball, told nothing" % on_it)
	if not _stands_in and warns > 0 and on_it == 0:
		_free_ticks += 1
		_empty += int(now.is_empty())
	_still += 1
	_said = now


# A still ball in the way of each blow that runs: the crane, his charge and the scooter's rush. Followed from the
# step a mark goes live to the step its blow hits, or past a shielded ball that no blow can hit. The scooter hits one
# step after its front has come to the ball, so the very last step may be silent. That is counted and printed.
func _told_runs(shielded: bool) -> void:
	_begin(1)
	_stands_in = true
	for phase: int in [1, 3, 4]:
		var kind: String = KINDS[phase][-1]
		await _to_phase(phase)
		var runs := 0
		var mute := 0
		var steps := 0
		var late := 0
		var last := 0
		var quiet := false
		var after := 0
		var run: Node3D = null
		for i in roundi(LONGEST_S * 2.0 / STEP_S):
			if shielded:
				_game.run.grant_consumable_grace(1.0)
			var hits := _hits.size()
			_tick(true)
			var ball: Vector3 = _game.player.shown_position()
			var said: Dictionary = _boss.coming_blow() if _boss.has_method("coming_blow") else {}
			var live := _lying().filter(func(m: Node3D) -> bool: return m.is_live() and _kind_of(m) == kind and m.contains(ball) and not m.has_meta("counted"))
			# A charge that hits takes its mark away in the same step.
			if run != null and _hits.size() > hits and _hits[-1].source == RUNS[kind]:
				runs += 1
				last += int(quiet)
				mute -= int(quiet)
				if is_instance_valid(run):
					run.set_meta("counted", true)
				run = null
				continue
			if run == null or not is_instance_valid(run) or run.is_done():
				run = null
				quiet = false
				if not live.is_empty() and _hits.size() == hits:
					run = live[0]
					if _gone_past(run, ball):
						run = null
			if run == null:
				continue
			# One more mark that is still to land on the ball may be told as well.
			var other := _lying().any(func(m: Node3D) -> bool: return m != run and not m.is_live() and m.contains(ball))
			if _gone_past(run, ball):
				if not run.has_meta("past"):
					run.set_meta("past", true)
					runs += int(shielded)
				if not other:
					after += 1
					late += int(not said.is_empty())
			elif not run.has_meta("past"):
				steps += 1
				quiet = said.is_empty() or not said.at.is_equal_approx(run.threat_at()) or said.share < 0.99
				mute += int(quiet)
			if runs >= ENOUGH and (not shielded or after > 5):
				break
		var seen := "%d runs, silent in %d of %d steps before and in the very last before %d hits, told in %d of %d after" % [runs, mute, steps, last, late, after]
		if shielded:
			var _a := _t.check("%s: once it has gone past a ball it is told no more" % kind, runs >= ENOUGH and after > 5 and late == 0, seen)
		else:
			var _b := _t.check("%s: running through its mark it is told on every step until it hits" % kind, runs >= ENOUGH and steps > 5 and mute == 0 and (last == 0 or kind == "rush"), seen)


# Measured on the thing that runs, where it really is: the middle of the ship or the scooter, or the line of the boom.
func _gone_past(mark: Node3D, ball: Vector3) -> bool:
	if _kind_of(mark) == "crane":
		return mark.sweep_offset(ball) < absf(mark.a_to - mark.a_from) * mark.live_fraction()
	var body: Node3D = _boss.scooter if _boss.phase == 4 else _boss.ship
	return (ball - body.global_position).dot(mark.heading) < 0.0


# In the running game: the ball lies where he comes for it, and jumps as he comes or stays down.
func _rush_over(jumps: bool) -> void:
	_begin(1)
	_boss.jump_to_phase(4)
	_boss.set_physics_process(true)
	var arena: Node3D = _boss.arena
	var keys: Intent.Scripted = _game.player.source
	Brindle.put_ball(_game, arena.point_at(0.5, 8.0, 1.02))
	var hits := _hits.size()
	var over := INF
	var high := 0.0
	var met := false
	var pressed := false
	for i in 40 * RUSH_HZ:
		_game.run.heal(PLENTY)
		if not pressed and not _boss.rushing():
			# He waits until it has been slow for a while. The bowl may not roll it away.
			var at: Vector3 = arena.point_at(0.5, 8.0, 1.02)
			if _game.player.shown_position().distance_to(at) > 1.0:
				Brindle.put_ball(_game, at)
		await physics_frame
		if not _boss.rushing():
			if met:
				break
			hits = _hits.size()
			continue
		var ball: Vector3 = _game.player.shown_position()
		var away: float = (ball - _boss.scooter.global_position).slide(Vector3.UP).length()
		var runs: bool = _boss.active_hazards().any(func(m: Node3D) -> bool: return m.attack_id == "charge" and m.is_live())
		if runs and jumps and not pressed and away < 30.0 * 0.5:
			pressed = true
			keys.press = {"jump_pressed": true, "jump_held": true}
			keys.hold = {"jump_held": true}
		if runs and away < 3.4:
			met = true
			over = minf(over, ball.y - _boss.scooter.global_position.y)
			high = maxf(high, ball.y - arena.ground(ball))
	keys.hold = {}
	var hit := _hits.size() - hits
	var seen := "met %s, %d hits, %.2f to %.2f m over the ground" % [met, hit, over + 0.7, high]
	var _a := _t.check("a ball that jumps over the scooter is not hit" if jumps else "a ball that stays on the ground is hit", met and hit == (0 if jumps else 1), seen)
