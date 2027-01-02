extends SceneTree

# Rule: an attack is heard as one warning. Of several at once the one that reaches the ball first is heard in full and the
# others 14 dB lower, never silent, until their turn comes. The next one is in full too when it lands near and soon after
# the first, so a second blow is never announced by half a warning. Some sounds are lifted while they are that one and their attack
# lands near the ball's way. Warnings of one kind that start together on one side are one voice, from the nearest attacker,
# and it lasts until the last of its attacks has struck. An attack that is called off falls quiet with its mark.
# A Warden's or a boss's attack near the ball is in full from its start however many small ones land before it, the small
# one that lands first is in full beside it, and one far off waits no lower than 9 dB.
const Audio := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const Queue := preload("res://src/presentation/warning_queue.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const BACK := -14.0
# What belongs to another warning: the held sound under a name, one of a kind from the other side.
const BENEATH := -9.0
# A Warden's ring as the game gives it, and small attacks of a second each that land one after the other all through it.
const CHIEF_S := 2.0
const SMALL_S := 1.0
const CHIEF_LEAST_DB := -9.0
const SMALL_LANDS_DB := -3.0
# A warning alone and near, over its level in the bank.
const FULL := 3.0


class Mark extends Node3D:
	signal went_live
	var kind := "threat_instant"
	var at := Vector3.ZERO
	var left := 1.0
	var warn_seconds := 1.0
	var wide := 0.0
	var struck := false
	var lands_dry := false
	var struck_by := ""

	func _init(what: String, where: Vector3, seconds: float) -> void:
		kind = what
		at = where
		left = seconds
		add_to_group("threat")

	func threat_reach() -> float:
		return wide

	func threat_kind() -> String:
		return kind

	func threat_at() -> Vector3:
		return at

	func seconds_until_hit(heard_s: float) -> float:
		return maxf(0.0, left - heard_s)

	func warn_fraction() -> float:
		return 1.0 if struck else 0.0


var _t := T.new("warning_queue_test")
var _game
var _audio
var _ball := Vector3.ZERO
var _done := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_numbers()
	_marks()
	_audio = _game.presentation.audio
	_audio.bake_now()
	_audio.allow_spatial_without_live_output = true
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	_ball = _game.player.shown_position()
	# The levels are those of a fight.
	_audio.tend_fight_room("combat", 10.0)
	_named_once()
	_named_lane()
	_nearest()
	_second_blow()
	_chief_among_small()
	_two_chiefs()
	_chief_far_off()
	_together()
	_far_steps_back()
	_last_call()
	_hum_for_many()
	_turns()
	_called_off()
	_never_silent()
	_game.free()
	quit(_t.verdict())
	return true


func _all_sound(_voice: Dictionary) -> bool:
	return true


func _numbers() -> void:
	var queue := Queue.new()
	var late := queue.open("a", Vector3.ZERO, Queue.attack(null, Vector3.ZERO, 0.0, 1.5), 0.0)
	var soon := queue.open("b", Vector3.ZERO, Queue.attack(null, Vector3.ZERO, 0.0, 0.5), 0.0)
	var far := queue.open("c", Vector3.ZERO, Queue.attack(null, Vector3(60.0, 0.0, 0.0), 0.0, 0.5), 0.0)
	queue.order(0.0, Vector3.ZERO, Vector3.ZERO, _all_sound)
	_t.eq("the first and the one that lands near right after it are in front, one far off is not", [late["back"], soon["back"], far["back"]], [false, false, true])
	queue.order(0.0, Vector3.ZERO, Vector3(30.0, 0.0, 0.0), _all_sound)
	_t.eq("a landing on the ball's way counts as near", [late["back"], soon["back"], far["back"]], [true, false, false])
	queue.order(0.0, Vector3(60.0, 0.0, 0.0), Vector3.ZERO, _all_sound)
	_t.eq("of two that strike together the one at the ball is in front", [late["back"], soon["back"], far["back"]], [true, true, false])
	queue.order(0.6, Vector3.ZERO, Vector3.ZERO, _all_sound)
	_t.eq("what has struck gives its place away", [queue.voices().size(), late["back"]], [1, false])

	queue.clear()
	var first := queue.open("a", Vector3.ZERO, Queue.attack(null, Vector3.ZERO, 0.0, 1.0), 0.0)
	var second := queue.open("b", Vector3.ZERO, Queue.attack(null, Vector3.ZERO, 0.0, 1.0), 0.0)
	queue.order(0.0, Vector3.ZERO, Vector3.ZERO, _all_sound)
	var hardly := queue.open("c", Vector3.ZERO, Queue.attack(null, Vector3.ZERO, 0.0, 0.9), 0.0)
	queue.open("under", Vector3.ZERO, Queue.attack(null, Vector3.ZERO, 0.0, 0.1), 0.0, true)
	hardly["back"] = true
	queue.order(0.0, Vector3.ZERO, Vector3.ZERO, _all_sound)
	_t.eq("one that is hardly sooner does not push another back, nor does a held sound under a name",
		[first["back"], second["back"], hardly["back"]], [false, false, true])


# The game's own marks answer how long and how far.
func _marks() -> void:
	var ground = _game.ctx.terrain
	var ring: Node3D = Telegraph.ring(_game, ground, Threat.Type.INSTANT, Vector3.ZERO, 5.0)
	_t.near("a mark without a time counts as one second", ring.seconds_until_hit(0.0), 1.0, 0.01)
	ring.set_progress(0.5)
	_t.near("then its pace says how long it still has", ring.seconds_until_hit(0.4), 0.4, 0.01)
	ring.warn_seconds = 1.6
	_t.near("one with a time tells it", ring.seconds_until_hit(0.0), 0.8, 0.01)
	_t.near("a ring reaches as far as its edge", ring.threat_reach(), 5.0)
	var lane: Node3D = Telegraph.lane(_game, ground, Threat.Type.LANE, Vector3.ZERO, Vector3.FORWARD, 11.0, 3.0)
	_t.near("a lane reaches as far as it is long", lane.threat_reach(), 11.0)
	var sweep: Node3D = Hazard.new()
	sweep.ground = func(_p: Vector3) -> float: return 0.0
	sweep.commit_sector("crane_test", Threat.Type.WAVE, Vector3.ZERO, Vector2(3.0, 20.0), 0.0, 1.2, 5.0, 1.4, 1.2)
	_t.near("the boss's marks answer the same", sweep.threat_reach(), 20.0)
	_t.near("the boss's marks tell their time", sweep.seconds_until_hit(0.0), sweep.warn_seconds)
	ring.free()
	lane.free()
	sweep.free()


func _fresh() -> void:
	_audio.clock += 20.0
	_audio.clear_sound_gap()
	for slot in _audio.spatial_slots():
		slot["player"].stop()
		slot["playing"] = false
	_audio.lane_hums.clear()
	_audio.cue_log.clear()
	_audio.advance_warnings(0.0)


func _mark(kind: String, off: Vector3, seconds: float) -> Mark:
	var mark := Mark.new(kind, _ball + off, seconds)
	root.add_child(mark)
	return mark


func _starts() -> Array:
	return _audio.cue_log.filter(func(c): return c[2] == "now").map(func(c): return c[1])


func _slot(sound: String) -> Dictionary:
	var found: Array = _audio.spatial_slots().filter(func(s): return s["playing"] and s["player"].playing and s["sound"] == sound)
	return found[0] if not found.is_empty() else {}


func _named_once() -> void:
	_fresh()
	var plain := _mark("threat_instant", Vector3(6.0, 0.0, 0.0), 1.0)
	_audio.warn_threat_now(plain)
	_t.eq("an attack without a name has the general warning", _starts(), ["threat_tick"])
	var general_db: float = _slot("threat_tick")["base_db"] - _audio.SfxBank.trim_db("threat_tick")
	plain.free()

	_fresh()
	var mark := _mark("threat_instant", Vector3(6.0, 0.0, 0.0), 1.0)
	_audio.attack_warning("warn_flap", _ball + Vector3(9.0, 0.0, 0.0), 1.0, mark)
	_audio.warn_threat_now(mark)
	_t.eq("a named attack is heard as its name alone", _starts(), ["warn_flap"])
	_t.near("and as loud as the general warning would be, with what its sound is lifted near the ball", _slot("warn_flap")["base_db"] - _audio.SfxBank.trim_db("warn_flap"),
		general_db + float(MixRows.WARNINGS["near_db"]["warn_flap"]), 0.01)
	_t.near("from its attacker", _slot("warn_flap")["player"].global_position.x, _ball.x + 9.0, 0.01)
	var other := _mark("threat_instant", Vector3(-9.0, 0.0, 0.0), 1.0)
	_audio.warn_threat_now(other)
	_t.eq("another attack at that moment still has its own", _starts(), ["warn_flap", "threat_tick"])
	mark.free()
	other.free()

	_fresh()
	mark = _mark("threat_instant", Vector3(6.0, 0.0, 0.0), 1.0)
	other = _mark("threat_wave", Vector3(6.0, 0.0, 0.0), 1.0)
	_audio.warn_threat_now(mark)
	_audio.warn_threat_now(other)
	_t.eq("two attacks on one place are both heard", _starts(), ["threat_tick", "threat_whoosh"])
	mark.free()
	other.free()

	_fresh()
	mark = _mark("threat_instant", Vector3(6.0, 0.0, 0.0), 1.0)
	_audio.attack_warning("sluice_valve_warning", mark.at + Vector3(1.0, 0.0, 0.0), 1.0)
	_audio.warn_threat_now(mark)
	_t.eq("a name that knows no mark speaks for the one at its place", _starts(), ["sluice_valve_warning"])
	mark.free()

	_fresh()
	mark = _mark("threat_instant", Vector3(6.0, 0.0, 0.0), 1.0)
	_audio.sound_ready = false
	_audio.attack_warning("warn_flap", mark.at, 1.0, mark)
	_audio.sound_ready = true
	_audio.warn_threat_now(mark)
	_t.eq("a name that could not sound leaves the general warning in place", _starts(), ["threat_tick"])
	mark.free()


func _named_lane() -> void:
	_fresh()
	var lane := _mark("threat_lane", Vector3(6.0, 0.0, 0.0), 1.0)
	_audio.attack_warning("warn_reel", lane.at, 1.0, lane)
	_audio.warn_threat_now(lane)
	_t.eq("a named lane keeps its hum, which ends with the blow", _starts(), ["warn_reel", "threat_hum"])
	var hum := _slot("threat_hum")
	_audio.advance_warnings(1.0)
	_t.near("but only under the name", hum["base_db"] - _slot("warn_reel")["base_db"] - _audio.SfxBank.trim_db("threat_hum") + _audio.SfxBank.trim_db("warn_reel"), BENEATH, 0.01)
	lane.went_live.emit()
	_t.check("the hum is let go when it strikes", _slot("threat_hum").is_empty())
	var before: float = hum["player"].volume_db
	_audio.advance_warnings(0.02)
	_t.check("it falls away from that moment", hum["player"].playing and hum["player"].volume_db < before - 10.0)
	_audio.advance_warnings(0.05)
	_t.check("and is gone within a tenth of a second", not hum["player"].playing)
	lane.free()


# Three attacks at once, each of another kind: a flap at the ball that strikes first, a ring at the ball long after it, a
# sweep far off.
func _nearest() -> void:
	_fresh()
	var sweep := _mark("threat_wave", Vector3(70.0, 0.0, 0.0), 0.8)
	var ring := _mark("threat_instant", Vector3(8.0, 0.0, 0.0), 3.0)
	var flap := _mark("threat_instant", Vector3(-6.0, 0.0, 0.0), 0.9)
	_audio.warn_threat_now(sweep)
	_audio.warn_threat_now(ring)
	_audio.attack_warning("warn_flap", flap.at, 0.9, flap)
	_audio.advance_warnings(1.0)
	var stands := func(sound: String) -> float:
		return snappedf(_audio.warning_voices().filter(func(playing): return playing["sound"] == sound)[0]["db"], 0.1)
	var heard := func(sound: String) -> float: return _slot(sound)["player"].volume_db
	var lifted: float = MixRows.WARNINGS["near_db"]["warn_flap"]
	_t.eq("the attack that strikes the ball first is lifted, the others stand back", ["threat_whoosh", "threat_tick", "warn_flap"].map(stands), [BACK, BACK, lifted])
	var before: float = heard.call("threat_tick")
	flap.struck = true
	_audio.clock += 0.2
	_audio.advance_warnings(0.05)
	_t.check("the next one is on its way up at once", stands.call("threat_tick") > BACK + 3.0, "%.1f dB" % stands.call("threat_tick"))
	_audio.advance_warnings(0.12)
	_t.eq("and in full 0.17 s later, before the far one", ["threat_whoosh", "threat_tick"].map(stands), [BACK, 0.0])
	_t.near("its player follows", heard.call("threat_tick") - before, -BACK, 0.1)
	for mark in [sweep, ring, flap]:
		mark.free()

	_fresh()
	_audio.tend_fight_room("roam", 10.0)
	flap = _mark("threat_instant", Vector3(-6.0, 0.0, 0.0), 0.9)
	_audio.attack_warning("warn_flap", flap.at, 0.9, flap)
	_t.near("outside a fight, where it keeps its lows, it is not lifted", _audio.warning_voices().back()["db"], 0.0, 0.01)
	_audio.tend_fight_room("combat", 10.0)
	flap.free()

	# The lift belongs to what lands near, and does not come and go at the edge.
	_fresh()
	var edge: float = MixRows.WARNINGS["near_m"]
	flap = _mark("threat_instant", Vector3(edge + 5.0, 0.0, 0.0), 1.0)
	_audio.attack_warning("warn_flap", flap.at, 1.0, flap)
	var voice: Dictionary = _audio.warning_voices().back()
	_t.near("a warning in front that lands far from the ball is not lifted", voice["db"], 0.0, 0.01)
	var one: Dictionary = voice["attacks"][0]
	one["at"] = _ball + Vector3(edge - 1.0, 0.0, 0.0)
	_audio.advance_warnings(1.0)
	_t.near("it is as soon as the ball's way comes near", voice["db"], lifted, 0.01)
	one["at"] = _ball + Vector3(edge + 1.0, 0.0, 0.0)
	_audio.advance_warnings(1.0)
	_t.near("and stays so when the ball turns away again", voice["db"], lifted, 0.01)
	flap.free()


# The first danger is dodged, or hits, and a second one lands on the ball later. Soon after, its warning is in full from
# its beginning. Long after, it waits its turn, and is in full for a good while before the blow.
func _second_blow() -> void:
	for later: float in [0.3, 0.5, 1.0, 2.2]:
		var soon: bool = later <= 1.0
		for hz: int in [60, 90, 120]:
			_fresh()
			var first := _mark("threat_instant", Vector3(6.0, 0.0, 0.0), 1.0)
			var second := _mark("threat_lane", Vector3(-6.0, 0.0, 0.0), 1.0 + later)
			_audio.warn_threat_now(first)
			_audio.warn_threat_now(second)
			var steps := roundi((1.0 + later) * hz) - 1
			var full := 0
			var lowest := 0.0
			for i in steps:
				_audio.clock += 1.0 / hz
				first.struck = i >= hz
				_audio.advance_warnings(1.0 / hz)
				var voices: Array = _audio.warning_voices().filter(func(voice): return voice["sound"] == "threat_hum")
				var db: float = voices[0]["db"] if not voices.is_empty() else -99.0
				lowest = minf(lowest, db)
				full = full + 1 if db >= 0.0 else 0
			var text := "in full for its last %.2f s, lowest %.1f dB" % [full / float(hz), lowest]
			if soon:
				_t.check("a second danger %.1f s after the first is in full from its beginning, at %d Hz" % [later, hz], full == steps, text)
			else:
				_t.check("a danger long after the first waits, and is in full well before its blow, at %d Hz" % hz, is_equal_approx(lowest, BACK) and full / float(hz) >= later - 0.25, text)
			first.free()
			second.free()


# What is heard of the voice for `mark`, in dB under its full level, or -99 when no voice speaks for it.
func _stands(mark: Mark) -> float:
	for voice in _audio.warning_voices():
		if voice["attacks"].any(func(one): return one["id"] == mark.get_instance_id()):
			return voice["db"]
	return -99.0


# Plays `marks`, each {mark, from, lands}, on one clock and returns for each its level in every frame up to its blow.
func _heard(marks: Array, hz: int) -> Array:
	var levels := marks.map(func(_one): return [])
	var said := {}
	var last := roundi(marks.map(func(one): return one["lands"]).max() * hz)
	for frame in range(roundi(marks.map(func(one): return one["from"]).min() * hz), last):
		for i in marks.size():
			var one: Dictionary = marks[i]
			var mark: Mark = one["mark"]
			mark.left = maxf(0.0, one["lands"] - frame / float(hz))
			mark.struck = frame >= roundi(one["lands"] * hz)
			if not said.has(i) and frame >= roundi(one["from"] * hz):
				said[i] = true
				_audio.warn_threat_now(mark)
		_audio.advance_warnings(1.0 / hz)
		for i in marks.size():
			if said.has(i) and not marks[i]["mark"].struck:
				levels[i].append(_stands(marks[i]["mark"]))
		_audio.clock += 1.0 / hz
	for one in marks:
		one["mark"].free()
	return levels


func _in_full_at_end(levels: Array, hz: int) -> float:
	var frames := 0
	while frames < levels.size() and levels[levels.size() - 1 - frames] >= -0.01:
		frames += 1
	return frames / float(hz)


# The small attacks are of two kinds in turn, all near the ball, the first ones already on their way when the ring begins.
func _small_ones(every: float) -> Array:
	var small := []
	var lands := every
	while lands < CHIEF_S:
		var i := small.size()
		small.append({"mark": _mark("threat_lane" if i % 2 == 0 else "threat_wave", Vector3(6.0 if i % 4 < 2 else -6.0, 0.0, 3.0), SMALL_S),
			"from": lands - SMALL_S, "lands": lands})
		lands += every
	return small


func _chief_among_small() -> void:
	for every: float in [0.15, 0.3, 0.6]:
		for hz: int in [60, 90, 120]:
			_fresh()
			var ring := _mark("threat_instant", Vector3(8.0, 0.0, 0.0), CHIEF_S)
			ring.struck_by = "warden"
			var heard := _heard(_small_ones(every) + [{"mark": ring, "from": 0.0, "lands": CHIEF_S}], hz)
			var own: Array = heard.pop_back()
			var full := _in_full_at_end(own, hz)
			var name := "among small attacks every %.2f s at %d Hz" % [every, hz]
			_t.check("a Warden's ring %s is in full without a break from its start" % name, full >= CHIEF_S - 0.05, "%.2f s of %.1f, lowest %.1f dB" % [full, CHIEF_S, own.min()])
			_t.check("a Warden's ring %s never waits lower than 9 dB" % name, own.min() >= CHIEF_LEAST_DB - 0.01, "%.1f dB" % own.min())
			_t.check("the small attack that lands first %s is still in full" % name, heard[0].min() >= -0.01, "%.1f dB" % heard[0].min())
			var ends := heard.map(func(levels): return levels.back())
			_t.check("every small attack %s is heard as it lands" % name, ends.min() >= SMALL_LANDS_DB, str(ends))


# Two blows of Wardens or bosses at once, with a small one before them.
func _two_chiefs() -> void:
	for later: float in [0.0, 1.0, 2.5]:
		_fresh()
		var first := _mark("threat_instant", Vector3(8.0, 0.0, 0.0), CHIEF_S)
		var second := _mark("threat_wave", Vector3(-8.0, 0.0, 0.0), CHIEF_S + later)
		first.struck_by = "warden"
		second.struck_by = "waking"
		var small := _mark("threat_lane", Vector3(6.0, 0.0, 3.0), SMALL_S)
		var heard := _heard([{"mark": small, "from": 0.0, "lands": SMALL_S}, {"mark": first, "from": 0.0, "lands": CHIEF_S},
			{"mark": second, "from": 0.0, "lands": CHIEF_S + later}], 60)
		var full := _in_full_at_end(heard[2], 60)
		_t.check("of two bosses' blows %.1f s apart the first is in full from its start" % later, heard[1].min() >= -0.01, "%.1f dB" % heard[1].min())
		_t.check("and the second never waits lower than 9 dB, %.1f s apart" % later, heard[2].min() >= CHIEF_LEAST_DB - 0.01, "%.1f dB" % heard[2].min())
		_t.check("and is in full well before its own blow, %.1f s apart" % later, full >= (later - 0.25 if later > 1.5 else CHIEF_S + later - 0.05), "%.2f s" % full)
		_t.check("and the small one before both is in full, %.1f s apart" % later, heard[0].min() >= -0.01, "%.1f dB" % heard[0].min())


func _chief_far_off() -> void:
	_fresh()
	var far := _mark("threat_instant", Vector3(70.0, 0.0, 0.0), CHIEF_S)
	far.struck_by = "warden"
	var small := _mark("threat_lane", Vector3(6.0, 0.0, 0.0), CHIEF_S)
	var heard := _heard([{"mark": small, "from": 0.0, "lands": CHIEF_S}, {"mark": far, "from": 0.0, "lands": CHIEF_S}], 60)
	_t.check("a small attack at the ball is in full beside a Warden's far off", heard[0].min() >= -0.01, "%.1f dB" % heard[0].min())
	_t.check("the Warden's far off stands behind it", heard[1].max() < -3.0, "%.1f dB" % heard[1].max())
	_t.check("the Warden's far off never waits lower than 9 dB", heard[1].min() >= CHIEF_LEAST_DB - 0.01, "%.1f dB" % heard[1].min())


func _together() -> void:
	_fresh()
	var far := _mark("threat_instant", Vector3(30.0, 0.0, 0.0), 1.0)
	var near := _mark("threat_instant", Vector3(8.0, 0.0, 8.0), 1.0)
	var later := _mark("threat_instant", Vector3(12.0, 0.0, 0.0), 1.0)
	_audio.warn_threat_now(far)
	_audio.clock += 0.1
	_audio.warn_threat_now(near)
	_t.eq("two of a kind within 0.15 s are one", _starts(), ["threat_tick"])
	_t.near("heard from the nearer", _slot("threat_tick")["player"].global_position.x, near.at.x, 0.01)
	_audio.clock += 0.1
	_audio.warn_threat_now(later)
	_t.eq("one that comes later speaks for itself", _starts(), ["threat_tick", "threat_tick"])
	for mark in [far, near, later]:
		mark.free()

	_fresh()
	var right := _mark("threat_instant", Vector3(8.0, 0.0, 0.0), 1.0)
	var left := _mark("threat_instant", Vector3(-8.0, 0.0, 3.0), 1.0)
	_audio.warn_threat_now(right)
	_audio.warn_threat_now(left)
	var heard: Array = _audio.spatial_slots().filter(func(s): return s["playing"] and s["sound"] == "threat_tick")
	_t.eq("two of a kind from two sides both speak, each from its place", heard.map(func(s): return roundi(s["player"].global_position.x - _ball.x)), [8, -8])
	_t.near("the second 9 dB lower", heard[1]["base_db"] - heard[0]["base_db"], BENEATH, 0.01)
	_audio.advance_warnings(1.0)
	_t.near("and it stays there while the first is heard", heard[1]["base_db"] - heard[0]["base_db"], BENEATH, 0.01)
	right.struck = true
	_audio.clock += 0.2
	_audio.advance_warnings(1.0)
	_t.near("then it comes forward", heard[1]["base_db"] - heard[0]["base_db"], 0.0, 0.01)
	right.free()
	left.free()


# What lands far from the ball's way stands back though nothing else warns, and the music makes no room for it.
func _far_steps_back() -> void:
	var audio: Audio = _audio
	var dsp: MusicDsp = audio.music_dsp
	var levels := {}
	var gaps := {}
	for off: float in [8.0, 70.0]:
		_fresh()
		dsp.reset()
		var mark := _mark("threat_instant", Vector3(off, 0.0, 0.0), 1.0)
		audio.warn_threat_now(mark)
		var voices: Array = audio.warning_voices()
		levels[off] = float(voices.back()["db"])
		dsp.set_gap(MixRows.FIGHT_MIXES["room"]["music_gap"], 1.0)
		var at_rest: Array = dsp.snapshot()["gap_db"]
		dsp.step_moments(0.1)
		gaps[off] = float(dsp.snapshot()["gap_db"][0]) < float(at_rest[0]) - 1.0
		mark.free()
	var _ok1 := _t.near("an attack that lands close by warns in full", levels[8.0], 0.0, 0.01)
	var _ok2 := _t.near("one that lands 70 m away is 12 dB further back", levels[70.0], MixRows.WARNING_FAR["db"], 0.01)
	var _ok3 := _t.eq("the music makes room for the close one alone", [gaps[8.0], gaps[70.0]], [true, false])


# The last word before a blow: once for each blow on the ball or beside it, just before it lands, for no other.
func _last_call() -> void:
	var audio: Audio = _audio
	var call_id: String = MixRows.LAST_CALL["sound"]
	var lead := float(MixRows.LAST_CALL["lead_s"])
	var told := func(where: Vector3, off: bool, dry := false) -> Array:
		_fresh()
		var mark := _mark("threat_instant", where, 1.0)
		mark.lands_dry = dry
		var began: float = audio.clock
		audio.warn_threat_now(mark)
		var at := []
		for i in 66:
			audio.clock += 1.0 / 60.0
			if off and i == 20:
				mark.free()
			elif is_instance_valid(mark):
				mark.struck = mark.seconds_until_hit(audio.clock - began) <= 0.0
			var before := _starts().count(call_id)
			audio.advance_warnings(1.0 / 60.0)
			if _starts().count(call_id) > before:
				at.append(1.0 - (audio.clock - began))
		if is_instance_valid(mark):
			mark.free()
		return at
	var near: Array = told.call(Vector3(1.0, 0.0, 0.0), false)
	var _ok1 := _t.eq("a blow on the ball has one last call", near.size(), 1)
	var _ok2 := _t.near("just before it lands", near[0] if near.size() == 1 else 0.0, lead, 0.02)
	var _ok3 := _t.eq("one that lands 12 m off has none", told.call(Vector3(12.0, 0.0, 0.0), false), [])
	var _ok4 := _t.eq("one that is called off has none", told.call(Vector3(1.0, 0.0, 0.0), true), [])
	var _ok8 := _t.eq("one that hurts nobody by landing has none", told.call(Vector3(1.0, 0.0, 0.0), false, true), [])
	_fresh()
	var marks := [_mark("threat_instant", Vector3(1.0, 0.0, 0.0), lead), _mark("threat_lane", Vector3(-1.0, 0.0, 0.0), lead + 0.05)]
	for mark: Mark in marks:
		audio.warn_threat_now(mark)
	for i in 12:
		audio.clock += 1.0 / 60.0
		audio.advance_warnings(1.0 / 60.0)
	var _ok5 := _t.eq("two that land together share one", _starts().count(call_id), 1)
	for mark: Mark in marks:
		mark.free()

	# An engine sounds for a hit whose mark is out too, and stops before it. Its hit has one last call, and none once it
	# is called off.
	for off: bool in [false, true]:
		_fresh()
		var booked := _mark("threat_instant", Vector3(1.0, 0.0, 0.0), 1.5)
		audio.warn_threat_now(booked)
		audio.rev_start(7, _ball + Vector3(9.0, 0.0, 0.0), 1.3)
		for i in 90:
			audio.clock += 1.0 / 60.0
			if off and i == 30:
				audio.rev_stop(7)
				booked.free()
			audio.advance_warnings(1.0 / 60.0)
		audio.rev_stop(7)
		if is_instance_valid(booked):
			booked.free()
		var _ok6 := _t.check("a booked hit that %s" % ["is called off has no last call" if off else "has an engine has one last call"],
			_starts().count(call_id) == (0 if off else 1), str(_starts()))
	# A whistle that knows only the middle of a wide blow has spoken for its ring. The ring's edge calls all the same.
	_fresh()
	var _whistle := audio.attack_warning("sluice_valve_warning", _ball + Vector3(4.5, 0.0, 0.0), 1.0)
	var ring := _mark("threat_instant", Vector3(4.5, 0.0, 0.0), 1.0)
	ring.wide = 5.0
	audio.warn_threat_now(ring)
	for i in 66:
		audio.clock += 1.0 / 60.0
		audio.advance_warnings(1.0 / 60.0)
	var _ok7 := _t.check("a wide blow with a whistle has one last call at its edge", _starts().count(call_id) == 1, str(_starts()))
	ring.free()


func _hum_for_many() -> void:
	_fresh()
	var lanes := [_mark("threat_lane", Vector3(8.0, 0.0, 0.0), 1.0), _mark("threat_lane", Vector3(9.0, 0.0, 6.0), 1.0)]
	for lane in lanes:
		_audio.warn_threat_now(lane)
	_t.eq("two lanes at once are one hum", _starts(), ["threat_hum"])
	lanes[0].went_live.emit()
	_t.check("it goes on for the lane that has not struck", not _slot("threat_hum").is_empty())
	lanes[1].went_live.emit()
	_t.check("and ends with the last", _slot("threat_hum").is_empty())
	for lane in lanes:
		lane.free()


func _turns() -> void:
	_fresh()
	var marks := []
	for i in 4:
		marks.append(_mark("threat_lane", Vector3(8.0, 0.0, 0.0), 1.0 + 0.5 * i))
		_audio.warn_threat_now(marks[i])
		_audio.clock += 0.2
	var level := func(i: int) -> float:
		return float(_audio.spatial_slots()[int(_audio.lane_hums[marks[i].get_instance_id()]["slot"])]["base_db"])
	_audio.advance_warnings(1.0)
	var lifted := snappedf(MixRows.WARNINGS["near_db"]["threat_hum"], 0.1)
	var full: float = level.call(0) - lifted
	var stand := func(i: int) -> float: return snappedf(level.call(i) - full, 0.1)
	_t.eq("of four that land together two are in front, the others 14 dB below full", range(4).map(stand), [lifted, lifted, BACK, BACK])
	marks[0].struck = true
	_audio.advance_warnings(0.02)
	var rising: float = level.call(2) - full
	_t.check("the next one comes forward without a jump", rising > BACK and rising < 0.0, "%.1f dB" % rising)
	_audio.advance_warnings(1.0)
	_t.eq("when one has struck the next is in front", range(1, 4).map(stand), [lifted, lifted, BACK])
	for mark in marks:
		mark.free()


func _called_off() -> void:
	_fresh()
	var mark := _mark("threat_instant", Vector3(8.0, 0.0, 0.0), 1.0)
	var other := _mark("threat_instant", Vector3(9.0, 0.0, 0.0), 1.0)
	_audio.warn_threat_now(mark)
	_audio.warn_threat_now(other)
	var voice: AudioStreamPlayer3D = _slot("threat_tick")["player"]
	_audio.clock += 0.3
	_audio.advance_warnings(0.02)
	mark.free()
	_audio.advance_warnings(0.02)
	_t.check("one of two called off, their voice goes on", not _slot("threat_tick").is_empty())
	other.free()
	_audio.advance_warnings(0.02)
	_t.check("both called off, it is let go in the same moment", _slot("threat_tick").is_empty())
	_t.check("in a fade", voice.playing)
	_audio.advance_warnings(0.1)
	_t.check("that is over in a tenth of a second", not voice.playing)

	_fresh()
	mark = _mark("threat_instant", Vector3(8.0, 0.0, 0.0), 1.0)
	_audio.warn_threat_now(mark)
	mark.left = 0.35
	_audio.clock += 0.3
	_audio.advance_warnings(0.02)
	mark.free()
	_audio.advance_warnings(0.02)
	_t.check("a mark that goes with its blow leaves the sound to end by itself", not _slot("threat_tick").is_empty())

	_fresh()
	var said: Dictionary = _audio.attack_warning("threat_whistle", _ball + Vector3(8.0, 0.0, 0.0), 1.3)
	_audio.clock += 0.05
	_audio.end_attack_warning(said, true)
	_t.check("an attack without a mark is called off by name", _slot("threat_whistle").is_empty())


# No attack goes without a sounding voice, however many there are.
func _never_silent() -> void:
	for kind in ["threat_instant", "threat_wave", "threat_projectile", "threat_lane"]:
		_fresh()
		var marks := []
		for i in 6:
			marks.append(_mark(kind, Vector3(8.0 * (i + 1), 0.0, 0.0), 1.0))
			var before: int = _starts().size()
			var joined: int = _audio.cue_log.filter(func(c): return c[2] == "joined").size()
			_audio.warn_threat_now(marks[i])
			_audio.clock += 0.05
			var said: int = _starts().size() - before + _audio.cue_log.filter(func(c): return c[2] == "joined").size() - joined
			_t.eq("%s %d of 6 starts a voice or joins one that sounds" % [kind, i + 1], said, 1)
		var row: Dictionary = _audio.EventKinds.THREAT_ROWS[kind]
		_audio.advance_warnings(1.0)
		for slot in _audio.spatial_slots():
			# What counts down to its hit has levels of its own, held by leave_spot_test.
			if slot["playing"] and slot["sound"] == row["sound"] and not MixRows.COUNTDOWNS.has(row["sound"]):
				var level: float = slot["base_db"] - _audio.SfxBank.trim_db(row["sound"])
				_t.check("%s is never more than its distance and one step down" % kind, level >= FULL + BACK - 4.0 - _audio.ATTACK_CAMERA_DB - 0.01, "%.1f dB" % level)
		for mark in marks:
			mark.free()
