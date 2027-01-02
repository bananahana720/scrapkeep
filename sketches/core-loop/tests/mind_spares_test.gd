# smoke: fixed-fps=15
extends SceneTree
# guards: src/boss/mind.gd _is_landing _commit_hand enter_arena _may_strike _take_back_early _lands_in _step_attacks
# PLANT --plant-forgets-clap -> [no blow hits within 3 s after a clap at the turn of a round]
# PLANT --plant-forgets-tempo -> [the music turns faster and no blow comes within 3 s]

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# After a strike of the Mind has hit, no other lands for a while and none touches the ball without counting: the glove that
# follows the hand holds back, and one that is already on its way goes back to its guard and takes its mark along. After
# that while the ball can be hit again.
#
# Evidence limit: the ball is put on its place every tick, on a circle round the clock or before the last glove. There it
# stays where it is while a mark is down: the machine walks, and a ball kept before it would be carried along. Headless.

const Mind := preload("res://src/boss/mind.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const STRIKES := 8
const ROUND_R := 25.0
const ROUND_SPEED := 14.0
const BEFORE_R := 12.0
# A blow after this count is answered by a clap on the first count of the next round.
const LATE_COUNT := 6.55
const FOOT_R := 5.0
# The music turns this much faster while a strike is on its way, which would then land too soon.
const FASTER := 0.7
# This much faster, it would land less than Mind.WAITS too soon, and waits.
const A_LITTLE_FASTER := 0.9
# A strike that lands as soon as it may is there by then.
const SHARP := 0.05
# Blows after these counts are answered by a clap on count 0, four counts before the next hand.
const CLAP_ON_TIME: Array[float] = [5.6, 6.3]
# The hit lies this much further back than it has to for the strike to be marked: a little more than one step at 90 Hz.
const JUST_AFTER := 0.012


# A clock that does not hear the band: its tempo is the one the check sets.
class Deaf:
	extends Mind.MindBeat

	func hear(_bar: Dictionary, _delta: float) -> void:
		pass


var _t
var _game
var _mod


func _initialize() -> void:
	_t = T.new("mind_spares_test")
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	for phase: int in [2, 4]:
		_mod.jump_to_phase(phase)
		var told := await _strikes(phase)
		var apart := []
		for k in range(1, told["hits"].size()):
			apart.append(snappedf(told["hits"][k] - told["hits"][k - 1], 0.01))
		_t.check("phase %d: a ball that does nothing about it is hit again and again" % phase, apart.size() >= 2, str(apart))
		_t.check("phase %d: and never twice within %.0f s" % [phase, Mind.SPARES_FOR], apart.all(func(gap): return gap >= Mind.SPARES_FOR), str(apart))
		_t.eq("phase %d: no strike touches the ball without counting" % phase, told["touched"], 0)
		if phase == 2:
			await _taken_back()
			await _after_clap()
			var heard: Mind.MindBeat = _mod.beat
			_mod.beat = Deaf.new()
			for family: String in ["lane", "plate"]:
				await _faster_music(family)
			for late: float in CLAP_ON_TIME:
				await _clap_on_time(late)
			_mod.beat = heard
	_game.free()
	quit(_t.verdict())


# When the next strikes hit, and how many came down on a part of the ball that was spared and did not count.
func _strikes(phase: int) -> Dictionary:
	var landed := {}
	var hits := []
	var touched := {}
	var stands := Vector3.ZERO
	var ticks := 0
	while ticks < 60 * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
		var hub: Vector3 = _mod.warden.global_position
		if _mod.attacks.is_empty():
			stands = hub + _mod.gloves.facing * BEFORE_R
		var out: Vector3 = stands - hub
		var going := Vector3.ZERO
		if phase != 4:
			var turned := ROUND_SPEED / ROUND_R * ticks / Engine.physics_ticks_per_second
			out = Vector3.RIGHT.rotated(Vector3.UP, turned) * ROUND_R
			going = Vector3.UP.cross(out).normalized() * ROUND_SPEED
		_game.player.reset_to(_mod.drop_point(hub.x + out.x, hub.z + out.z, _game.tuning.RADIUS), going)
		if _mod.phase != phase:
			continue
		for attack in _mod.attacks:
			var h = attack["hazards"][0]
			var id: int = h.get_instance_id()
			if attack["landed"] and not landed.get(id, false):
				hits.append(_mod.clock)
				touched.erase(id)
			landed[id] = attack["landed"]
			var ball: Vector3 = _game.player.ball_position()
			if not hits.is_empty() and _mod.clock < hits.back() + Mind.SPARES_FOR and h.is_live() and attack["family"] != "rush" and not attack["landed"] and h.lane_along(ball) > -_game.tuning.RADIUS and absf(h.lane_lateral(ball)) < h.half_width + _game.tuning.RADIUS:
				touched[id] = true
		if landed.size() > STRIKES and _mod.attacks.is_empty():
			break
	return {"hits": hits, "touched": touched.size()}


# The ball stands beside the hand when it lands, so the glove sets off for it, and then rolls under the hand.
func _taken_back() -> void:
	var glove: RefCounted = null
	var hit := false
	for tick in 40 * Engine.physics_ticks_per_second:
		await physics_frame
		var hub: Vector3 = _mod.warden.global_position
		var hand := []
		if _mod.attacks.is_empty():
			glove = null
		for attack in _mod.attacks:
			if attack["family"] == "lane":
				hand.append(attack["hazards"][0])
			elif attack["family"] == "plate":
				glove = weakref(attack["hazards"][0])
		var out := Vector3.RIGHT
		if not hand.is_empty():
			out = hand[0].heading if glove != null else hand[0].side()
		_game.player.reset_to(_mod.drop_point(hub.x + out.x * BEFORE_R, hub.z + out.z * BEFORE_R, _game.tuning.RADIUS), Vector3.ZERO)
		hit = glove != null and _mod.attacks.any(func(attack): return attack["landed"])
		if hit:
			break
	if not _t.check("the hand hits a ball the glove has already set off for", hit):
		return
	await physics_frame
	await physics_frame
	_t.check("the glove's mark goes out at once", glove.get_ref() == null)
	_t.check("and only the hand is left on the floor", _mod.attacks.all(func(attack): return attack["landed"]), str(_mod.attacks.size()))
	_t.check("the glove no longer strikes", not _mod.gloves.slapping())
	for tick in Engine.physics_ticks_per_second / 2:
		await physics_frame
	var farthest := 0.0
	for model: Node3D in _mod.gloves.find_children("GloveModel", "", true, false):
		if model.is_visible_in_tree():
			farthest = maxf(farthest, model.global_position.distance_to(_mod.gloves.global_position))
	_t.check("and half a second later every glove is at its guard", farthest > 0.0 and farthest < 9.0, "%.1f m from the machine" % farthest)


# A late blow on the open machine, and a ball that stays at its foot: the clap hits as the next round begins, and that
# round's hand would strike under three seconds later. It comes down without a blow, and the hand after it hits again.
func _after_clap() -> void:
	var seen := await _clapped(LATE_COUNT)
	var blows: Array = seen["blows"]
	var came_down: float = seen["came_down"]
	var told := "%s, the hand came down %.2f s after the clap" % [blows, came_down]
	_t.check("a clap hits at the turn of a round, and the hand comes down under 3 s later",
		blows.size() > 1 and blows[0][0] == "mind_rush" and came_down < Mind.SPARES_FOR, told)
	_t.check("no blow hits within 3 s after a clap at the turn of a round",
		blows.size() > 1 and blows[1][1] - blows[0][1] >= Mind.SPARES_FOR, told)


# At its own tempo four counts of this phase are the 3 s, so the hand after a clap on count 0 may strike and does.
func _clap_on_time(late: float) -> void:
	var seen := await _clapped(late)
	var blows: Array = seen["blows"]
	var apart: float = snappedf(blows[1][1] - blows[0][1], 0.001) if blows.size() > 1 else INF
	_t.check("a clap on count 0 after a blow at %.2f: the next hand strikes, 3 s later" % late,
		apart >= Mind.SPARES_FOR and apart <= Mind.SPARES_FOR + SHARP and blows[0][0] == "mind_rush" and blows[1][0] == "mind_lane", "%.3f s, %s" % [apart, blows])


# A blow on the open machine after this count, and a ball that stays at its foot until it is hit twice. Each blow is
# [what, when], `came_down` is how long after the clap the hand did.
func _clapped(late: float) -> Dictionary:
	_mod.jump_to_phase(2)
	_mod.beat.arm()
	var blows := []
	var note := func(_amount: float, source: String) -> void: blows.append([source, _mod.clock])
	_game.events.player_hit.connect(note)
	var struck := false
	var clap_at := -INF
	var came_down := INF
	for tick in 40 * Engine.physics_ticks_per_second:
		var hub: Vector3 = _mod.warden.global_position
		# Off the lane until the late blow, then still at the foot.
		var way: Vector3 = Vector3.RIGHT if struck else -_mod.hand.heading
		_game.player.reset_to(_mod.drop_point(hub.x + way.x * FOOT_R, hub.z + way.z * FOOT_R, _game.tuning.RADIUS), Vector3.ZERO)
		await physics_frame
		if not struck:
			blows.clear()
			if _mod.guard_open() and _mod.beat.position > late:
				_mod.guard.uncover()
				var _told: Dictionary = _mod.machine_blow({"crack": true, "dealt": 1.0}, "ram")
				struck = _mod.just_struck()
				# An ordinary hand is asked for. A big one is marked before the clap and goes out with its hit.
				_mod.big_blow = BigBlow.new()
			continue
		if clap_at < 0.0 and not blows.is_empty():
			clap_at = blows[0][1]
			if T.plant_active("--plant-forgets-clap"):
				_mod.hit_at = -INF
		if clap_at > 0.0 and came_down == INF and _mod.hand.lying():
			came_down = _mod.clock - clap_at
		if blows.size() > 1:
			break
	_game.events.player_hit.disconnect(note)
	return {"blows": blows, "came_down": came_down}


# A strike is marked that lands just after the 3 s. It does. If the music turns
# a little faster on its way it waits for them, if much faster it is taken back.
func _faster_music(family: String) -> void:
	var what := "the hand" if family == "lane" else "the glove"
	var same := await _on_its_way(family, 1.0)
	var told := "marked %.2f s after the hit, blows %s s after it" % [same["marked"], same["blows"]]
	_t.check("%s lands just after 3 s while the music keeps its time" % what,
		not same["blows"].is_empty() and same["blows"][0] >= Mind.SPARES_FOR and same["blows"][0] <= Mind.SPARES_FOR + SHARP, told)
	var bit := await _on_its_way(family, A_LITTLE_FASTER)
	told = "marked %.2f s after the hit, blows %s s after it" % [bit["marked"], bit["blows"]]
	_t.check("%s: the music turns a little faster and it waits for the 3 s" % what,
		not bit["blows"].is_empty() and bit["blows"][0] >= Mind.SPARES_FOR and bit["blows"][0] <= Mind.SPARES_FOR + SHARP, told)
	var fast := await _on_its_way(family, FASTER)
	told = "marked %.2f s after the hit, blows %s s after it, mark gone after %d ticks" % [fast["marked"], fast["blows"], fast["gone"]]
	_t.check("%s: the music turns faster and no blow comes within 3 s" % what,
		fast["marked"] < Mind.SPARES_FOR and fast["blows"].all(func(after: float) -> bool: return after >= Mind.SPARES_FOR), told)
	_t.check("%s: its mark goes out at once" % what, fast["gone"] >= 0 and fast["gone"] <= 2, told)


# From the count before the mark of this strike until it is over. The ball lies in its lane. `blows` are in seconds after
# the hit, `gone` is how many ticks the mark stayed after the music turned, -1 if it stayed to the end.
func _on_its_way(family: String, tempo: float) -> Dictionary:
	_mod.jump_to_phase(2)
	_mod.beat.arm()
	var starts: int = Mind.MARK if family == "lane" else Mind.BANG
	var lands: int = Mind.BANG if family == "lane" else Mind.SLAP_LANDS
	var told := {"marked": INF, "blows": [], "gone": -1}
	var since := [-INF]
	var note := func(_amount: float, _source: String) -> void: told["blows"].append(snappedf(_mod.clock - since[0], 0.001))
	var mark: RefCounted = null
	var ticks := 0
	var lies := Vector3.INF
	_game.events.player_hit.connect(note)
	for tick in 40 * Engine.physics_ticks_per_second:
		var hub: Vector3 = _mod.warden.global_position
		# Beside the hand, until the strike in question lies there alone.
		var out: Vector3 = _mod.hand.heading.cross(Vector3.UP)
		if mark != null and mark.get_ref() != null and (family == "lane" or _mod.attacks.size() == 1):
			out = mark.get_ref().heading
			# Once there it stays: nothing is set down under a hand that has come down.
			if lies == Vector3.INF:
				lies = _mod.drop_point(hub.x + out.x * BEFORE_R, hub.z + out.z * BEFORE_R, _game.tuning.RADIUS)
		var at: Vector3 = lies if lies != Vector3.INF else _mod.drop_point(hub.x + out.x * BEFORE_R, hub.z + out.z * BEFORE_R, _game.tuning.RADIUS)
		_game.player.reset_to(at, Vector3.ZERO)
		if mark == null:
			_mod.big_blow = BigBlow.new()
			# So soon after a hit the hand before the glove is taken back. The first opening of this phase has no glove.
			if _mod.beat.running and _mod.beat.position < starts:
				var earliest: float = (lands - starts) * _mod.beat.seconds
				since[0] = _mod.clock + earliest - Mind.SPARES_FOR - JUST_AFTER
				_mod.hit_at = since[0]
				told["blows"].clear()
		await physics_frame
		if mark == null:
			for attack: Dictionary in _mod.attacks:
				if attack["family"] == family:
					mark = weakref(attack["hazards"][0])
					told["marked"] = _mod.clock - since[0]
					_mod.beat.seconds *= tempo
					if T.plant_active("--plant-forgets-tempo"):
						_mod.hit_at = -INF
			continue
		ticks += 1
		if told["gone"] < 0 and told["blows"].is_empty() and mark.get_ref() == null:
			told["gone"] = ticks
		if _mod.clock > since[0] + Mind.SPARES_FOR + 0.5:
			break
	_game.events.player_hit.disconnect(note)
	return told
