# smoke: timeout=600s
# PLANT --plant=loud -> [the warning of a shell 4 m to the right stays 1 dB under the hard blow]
# PLANT --plant=mute -> [the hard blow is heard, alone]
# PLANT --plant=far -> [the warning is as loud from far as from near]
# PLANT --plant=centre -> [the warning of a shell 4 m to the right is heard on its side]
# PLANT --plant=near_loud -> [warn_winch in front and near stays 1 dB under the hard blow]
# PLANT --plant=no_lift -> [warn_winch is lifted in every take]
# PLANT --plant=beside_loud -> [threat_tick beside the ball stays 1 dB under the hard blow]
# PLANT --plant=calm_loud -> [warn_winch before the fight's mix is in stays under the hard blow there]
# PLANT --plant=mix_lost -> [the mix is held through every take]
# PLANT --plant=rev_quiet -> [an engine on a slow ball begins no more than 12 dB under it]
# PLANT --plant=kettle_quiet -> [the shell near full heat begins no more than 12 dB under it]
# PLANT --plant=quiet -> [the warning of a shell 4 m to the right where it comes down is no more than 12 dB under the hard blow], [threat_whistle beside the ball is no more than 12 dB under the hard blow]
# PLANT --plant=near_quiet -> [warn_winch in front and near is no more than 12 dB under the hard blow]
# PLANT --plant=beside_quiet -> [threat_tick beside the ball is no more than 12 dB under the hard blow], [warn_bore beside the ball is no more than 12 dB under the hard blow]
# PLANT --plant=calm_quiet -> [warn_winch before the fight's mix is in is no more than 12 dB under the hard blow]
extends SceneTree

# Rule: "leave this spot" at the moment of its hit is at least 1 dB quieter than the ball's own hard blow, equally loud
# wherever the shell comes down, and heard on that side. Each is played alone, in the mix of a fight, and measured where
# the game's sound leaves it: ear-weighted, its loudest 0.1 s. The warning is that of a shell in the air, so it has the
# growth and the level the game gives it. The blow is its strike and its womp, without the clap that a blow on the beat
# adds, so the rule holds off the beat too.
# Every take is made in one mix, held for as long as it lasts: a fight whose machines stand still would end by itself, and a
# warning has more lows outside one. The lifted warnings are measured there too, against the softer blow of that mix.
# This compares two sounds. It does not promise how they stand to each other in a real fight.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

const SOUND := "leave_spot"
const UNDER_DB := 1.0
# Where the shells come down: metres from the ball, to the right of the camera (1) or to the left (-1).
const LANDINGS := [[4.0, 1.0], [14.0, -1.0], [24.0, 1.0]]
const FLIGHT := 1.9
const SAME_DB := 0.5
const SIDE_DB := 2.0
# A machine too slow for the game's clock lets the recording end before the hit. Such a take does not count.
const LATE_S := 0.05
const TIMES := 3
# A planted fault is far past any limit, so one take shows it.
const PLANT_TIMES := 1
const TRIES := 12
const CLAP := "onbeat_clap"
# Known exception: the whistle that a plain mark in the air gives is as loud as the blow (measured 0.24 dB over it). It
# may not grow louder than this, 0.1 dB for the takes included. A sound that keeps the rule leaves this table.
const KNOWN_OVER_DB := {"threat_whistle": 0.35}
# Known exception: outside the fight's mix the hum is less than 1 dB under the blow, which is softer there (measured 0.7 dB
# under it). It may not grow louder than this. The others that a fight lifts keep the rule there too.
const CALM_OVER_DB := {"threat_hum": -0.5}
const CALM_WAIT_S := 3.0
const QUIET_DB := 15.0
const QUIET_BELOW_DB := -60.0
const SETTLED_S := 5
const PLANT_DB := 14.0
# An engine is booked this long before its hit. What is heard of a warning from its first moments, and how far under the blow.
const REV_S := 1.0
const FIRST_S := 0.3
const BEGINS_DB := 12.0
# No warning may be farther under the blow than this. That a take is louder than the silence before it says little, because
# nothing else plays here (measured 0.7 to 7.0 dB under it).
const LOST_DB := 12.0
# The other warnings said beside the ball, as the game says them at their loudest: the call's time to the hit, level, pitch,
# whether it is cut to end with the attack, and how long it is listened to.
const BESIDE := {
	"threat_tick": [5.0, 0.0, 1.0, false, 1.0],
	"warn_tether": [5.0, 0.0, 1.0, false, 1.0],
	"warn_reel": [5.0, 0.0, 1.0, false, 1.2],
	"warn_leaf": [5.0, 0.0, 1.0, false, 1.2],
	"warn_lunge": [5.0, 0.0, 1.0, false, 1.0],
	"lob_draw": [1.3, 0.0, 1.0, true, 1.5],
	"strike_now": [5.0, 0.0, 1.0, false, 0.5],
	"sluice_valve_warning": [5.0, 0.0, 1.0, false, 1.0],
	"rock_grind_dust_hiss": [5.0, 0.0, 1.0, false, 1.0],
	"warn_burrow": [5.0, 0.0, 1.0, false, 1.0],
	"warn_bore": [5.0, 0.0, 1.0, false, 1.0],
	"warn_lure": [5.0, 0.0, 1.0, false, 1.0],
	"warn_cut": [5.0, 0.0, 1.0, false, 1.0],
	"warn_dive": [5.0, 0.0, 1.0, false, 1.0],
	"boil_rumble": [5.0, 0.0, 1.0, false, 1.2],
}
# With --plant=far the warning loses by its distance from the ball, and fades by the camera's, as other warnings do.
const PLANT_FADE := {"max_m": 140.0, "dull_db": -24.0}
const SILENCE_DB := -120.0
# What a warning's own priority gives it over that of its kind (audio.gd PRIORITY_DB).
const SAID_DB := 3.0

var _t := T.new("warning_under_blow_test")
var _game
var _audio
var _tap := AudioEffectCapture.new()
var _rate := 0
var _taken := 0
var _plant := ""
# The level at which the game started the sound in each of the last takes.
var _heard_db: Array = []
# The mix that every take is made in, and whether one was not.
var _fight := true
var _strayed := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null or _game.presentation == null:
		await physics_frame
	_audio = _game.presentation.audio
	_audio.live_output = true
	_game.ctx.calm = true
	# The levels are the rule for a mark the ball will be in. leave_spot_test.gd has the one it will miss.
	_game.ctx.mark_meets = Callable()
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_audio.bake_now()
	_rate = int(AudioServer.get_mix_rate())
	_tap.buffer_length = 4.0
	AudioServer.add_bus_effect(0, _tap)
	_game.player.body().freeze = true
	var ball: Vector3 = _game.player.shown_position()
	var struck: Node3D
	for i in 4:
		var enemy = _game.combat.spawn_enemy("plated_brute" if i == 0 else "chaser", _game.ctx.terrain.drop_point(ball.x + 4.0 + i * 6.0, ball.z + i * 3.0, 1.5))
		enemy.max_hp = 99999.0
		enemy.hp = 99999.0
		enemy.set_physics_process(false)
		if i == 0:
			struck = enemy
	# A mute of these buses is undone at the next change of the mix.
	for bus in ["Music", "Ambient"]:
		# Weather, water, wind and surroundings: the player has no slider for this bus, and set_volume leaves a bus without one as it is.
		_audio.volumes[bus] = 0.0
		_audio.set_volume(bus, 0.0)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("StingerMusic"), true)
	# What the enemies say on their arrival has to be over.
	await _take(3.0)
	# One quiet second is not enough: a machine may speak up later, and the mix takes a while to come in.
	var still := 0
	for i in 2 * TRIES:
		still = still + 1 if _level(await _take(1.0)) < QUIET_BELOW_DB and _audio.fight_room() == 1.0 else 0
		if still == SETTLED_S:
			break
	_t.check("the mix is that of a fight", _audio.mix_state() in MixRows.FIGHT_STATES and _audio.fight_room() == 1.0, _audio.mix_state())
	_strayed = 0
	var hard := func() -> void:
		if _plant != "mute":
			_game.events.enemy_struck.emit(struck, "ram", MixRows.HARD_BLOW_FORCE + 5.0)
	var blow := await _loudest("the hard blow", hard, 0.8, ["ball_blow", "womp"])
	await _measure(ball, blow, hard)
	_t.check("the mix is held through every take", _strayed == 0, "%d steps outside it" % _strayed)
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	quit(_t.verdict())


# What is held against the blow. The takes last as long as their sounds, so machine_warning_under_blow_test.gd does the rest.
func _measure(ball: Vector3, blow: float, hard: Callable) -> void:
	var levels: Array[float] = []
	for landing: Array in LANDINGS:
		var name := "the warning of a shell %.0f m to the %s" % [landing[0], "right" if landing[1] > 0.0 else "left"]
		var heard := await _thrown(name, ball, landing[0], landing[1])
		if heard.is_empty():
			continue
		levels.append(heard["db"])
		_t.check("%s stays %.0f dB under the hard blow" % [name, UNDER_DB], heard["db"] <= blow - UNDER_DB, "warning %.2f dB, blow %.2f dB" % [heard["db"], blow])
		_not_lost("%s where it comes down" % name, heard["db"], blow)
		_t.check("%s is heard on its side" % name, heard["right_db"] * landing[1] >= SIDE_DB, "right over left %+.1f dB" % heard["right_db"])
	_t.check("the warning is as loud from far as from near", levels.size() == LANDINGS.size() and levels.max() - levels.min() <= SAME_DB, str(levels))
	await _nearest_ones(ball, blow)
	var beside := ball + Vector3(8.0, 0.0, 0.0)
	for sound in KNOWN_OVER_DB:
		var say := func() -> void:
			_audio.play_at("threat_projectile", beside, 0.0, 1.0, "SFX", sound, 2)
			if _plant == "quiet":
				_shift_all(-PLANT_DB)
		var level := await _loudest(sound, say, 1.2, [sound])
		print("known exception: %s is %+.1f dB against the hard blow, %.1f m from the camera" % [sound, level - blow, _eye().global_position.distance_to(beside)])
		_t.check("%s, a known exception, is no louder than it was" % sound, level - blow <= KNOWN_OVER_DB[sound], "%+.1f dB" % (level - blow))
		_not_lost("%s beside the ball" % sound, level, blow)
	await _before_the_fight(ball, hard)


# The middle one of three takes, each after a silence of its own; `quiet` ends a sound that goes on. A take with the clap in it does not count.
func _loudest(name: String, sound: Callable, seconds: float, wanted: Array, quiet := Callable()) -> float:
	var takes: Array[float] = []
	var times := TIMES if _plant == "" else PLANT_TIMES
	var before := SILENCE_DB
	var played := true
	_heard_db.clear()
	for i in TRIES:
		if takes.size() == times:
			break
		await _take(1.2)
		before = maxf(before, _level(await _take(0.3)))
		_audio.cue_log.clear()
		sound.call()
		var frames := await _take(seconds)
		_heard_db.append(_audio.cue_log.filter(func(cue): return cue[2] == "now" and cue[1] == wanted[0]).map(func(cue): return cue[5]))
		if quiet.is_valid():
			quiet.call()
		var cues: Array = _audio.cue_log.filter(func(cue): return cue[2] == "now").map(func(cue): return cue[1])
		if CLAP in cues:
			_heard_db.pop_back()
			continue
		takes.append(_level(frames))
		played = played and wanted.all(func(one): return one in cues)
	takes.sort()
	_t.check("%s is heard, alone" % name, takes.size() == times and played and takes[0] > before + QUIET_DB, "%s dB, %.1f dB before it" % [takes, before])
	return takes[takes.size() / 2] if not takes.is_empty() else SILENCE_DB


# The warnings that MixRows lifts while they are the nearest danger, and the two of the ball's own trouble: each said the way
# the game says it, under the blow at its loudest, and the last two there from their first moments.
func _nearest_ones(ball: Vector3, blow: float) -> void:
	var at := ball + Vector3(6.0, 0.0, 0.0)
	for sound: String in MixRows.WARNINGS["near_db"]:
		var said := {}
		var say := func() -> void:
			said["attack"] = _audio.attack_warning(sound, at if _plant != "no_lift" else at + Vector3(40.0, 0.0, 0.0), 5.0)
			if _plant in ["near_loud", "near_quiet"]:
				_shift_all(PLANT_DB if _plant == "near_loud" else -PLANT_DB)
		var level := await _loudest(sound, say, 1.0, [sound], func() -> void: _audio.end_attack_warning(said["attack"], true))
		print("%s in front and near: %.1f dB against the hard blow" % [sound, level - blow])
		# Without the lift the takes would be of a farther, quieter warning.
		var lifted: float = SfxBank.trim_db(sound) + SAID_DB + _audio.danger_distance_db(_audio.distance_db(at), true) + MixRows.WARNINGS["near_db"][sound] - _audio.ATTACK_CAMERA_DB
		_t.check("%s is lifted in every take" % sound, _heard_db.all(func(took): return took.size() == 1 and absf(took[0] - lifted) < 0.05), "%s, wanted %.2f dB" % [_heard_db, lifted])
		_t.check("%s in front and near stays %.0f dB under the hard blow" % [sound, UNDER_DB], level <= blow - UNDER_DB, "%+.1f dB" % (level - blow))
		_not_lost("%s in front and near" % sound, level, blow)
	await _beside_ones(at, blow, BESIDE)
	var quiet := func() -> void:
		_audio.rev_stop(1)
		_audio.stop("heat_kettle")
	var rev := func() -> void:
		_audio.rev_start(1, at, REV_S)
		if _plant == "rev_quiet":
			_shift_all(-PLANT_DB)
	var kettle := func() -> void: _audio.play("slammed", -PLANT_DB if _plant == "kettle_quiet" else 0.0, 1.0, "SFX", "heat_kettle")
	for one: Array in [["an engine on a slow ball", "stop_rev", rev, REV_S], ["the shell near full heat", "heat_kettle", kettle, 2.0]]:
		var level := await _loudest(one[1], one[2], one[3], [one[1]], quiet)
		var first := await _loudest(one[1], one[2], FIRST_S, [one[1]], quiet)
		print("%s: %.1f dB against the hard blow, in its first %.1f s %.1f dB" % [one[0], level - blow, FIRST_S, first - blow])
		_t.check("%s stays %.0f dB under the hard blow" % [one[0], UNDER_DB], level <= blow - UNDER_DB, "%+.1f dB" % (level - blow))
		_t.check("%s begins no more than %.0f dB under it" % [one[0], BEGINS_DB], first >= blow - BEGINS_DB, "%+.1f dB" % (first - blow))


func _beside_ones(at: Vector3, blow: float, rows: Dictionary) -> void:
	for sound: String in rows:
		var row: Array = rows[sound]
		var said := {}
		var say := func() -> void:
			said["attack"] = _audio.attack_warning(sound, at, row[0], null, row[2], row[1], row[3])
			if _plant in ["beside_loud", "beside_quiet"]:
				_shift_all(PLANT_DB if _plant == "beside_loud" else -PLANT_DB)
		var level := await _loudest(sound, say, row[4], [sound], func() -> void: _audio.end_attack_warning(said["attack"], true))
		print("%s beside the ball: %.1f dB against the hard blow" % [sound, level - blow])
		_t.check("%s beside the ball stays %.0f dB under the hard blow" % [sound, UNDER_DB], level <= blow - UNDER_DB, "%+.1f dB" % (level - blow))
		_not_lost("%s beside the ball" % sound, level, blow)


# The first warning of a fight comes before its mix is in, and one from a few machines never gets it.
func _before_the_fight(ball: Vector3, hard: Callable) -> void:
	_fight = false
	var strayed := _strayed
	await _take(CALM_WAIT_S)
	_strayed = strayed
	_t.check("the mix is no longer that of a fight", _audio.fight_room() == 0.0, _audio.mix_state())
	_t.check("no music, weather or surroundings play into the takes", ["Music", "Ambient"].all(func(bus): return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus)) < SILENCE_DB))
	var blow := await _loudest("the hard blow before the fight's mix", hard, 0.8, ["womp"])
	for sound: String in MixRows.WARNINGS["near_db"]:
		var said := {}
		var say := func() -> void:
			said["attack"] = _audio.attack_warning(sound, ball + Vector3(6.0, 0.0, 0.0), 5.0)
			if _plant in ["calm_loud", "calm_quiet"]:
				_shift_all(3.0 if _plant == "calm_loud" else -PLANT_DB)
		var level := await _loudest(sound, say, 1.0, [sound], func() -> void: _audio.end_attack_warning(said["attack"], true))
		print("%s before the fight's mix is in: %+.1f dB against the hard blow there" % [sound, level - blow])
		_t.check("%s before the fight's mix is in stays under the hard blow there" % sound, level - blow <= CALM_OVER_DB.get(sound, -UNDER_DB), "%+.1f dB, limit %+.1f dB" % [level - blow, CALM_OVER_DB.get(sound, -UNDER_DB)])
		_not_lost("%s before the fight's mix is in" % sound, level, blow)


func _not_lost(name: String, level: float, blow: float) -> void:
	_t.check("%s is no more than %.0f dB under the hard blow" % [name, LOST_DB], level >= blow - LOST_DB, "%+.1f dB" % (level - blow))


func _hold_mix() -> void:
	@warning_ignore("integer_division")
	if _plant == "mix_lost" and _taken > _rate / 2:
		_audio.held_pressure = 0.0
	else:
		_audio.held_pressure = 1.0 if _fight else 0.0


func _shift_all(db: float) -> void:
	for slot in _audio.spatial_slots():
		slot["player"].volume_db += db


func _eye() -> Camera3D:
	return _game.get_viewport().get_camera_3d()


# The warning of a real shell, alone: its level, and how much louder the right side is. Empty when no take counts.
func _thrown(name: String, ball: Vector3, meters: float, side: float) -> Dictionary:
	var right := _eye().global_basis.x
	var off := Vector3(right.x, 0.0, right.z).normalized() * side * meters
	var landing: Vector3 = _game.ctx.terrain.drop_point(ball.x + off.x, ball.z + off.z, 0.0)
	for i in TRIES:
		await _take(1.2)
		var before := _level(await _take(0.3))
		_audio.cue_log.clear()
		_audio.clear_sound_gap()
		var shell := Projectile.new()
		_game.add_child(shell)
		shell.setup(_game.player, _game.ctx.terrain, _game, func() -> bool: return true, landing + off.normalized() * 20.0 + Vector3.UP * 6.0, landing, FLIGHT, null)
		var landed := [0]
		_taken = 0
		_tap.clear_buffer()
		shell.exploded.connect(func(_at, _radius, _hit) -> void: landed[0] = _taken + _tap.get_frames_available())
		await physics_frame
		_spoil(landing)
		var frames := await _take(FLIGHT + 0.25, false)
		var cues: Array = _audio.cue_log.filter(func(cue): return cue[2] == "now").map(func(cue): return cue[1])
		var hit_s := float(landed[0]) / _rate
		if hit_s <= 0.0 or hit_s - FLIGHT > LATE_S:
			print("not counted: %s, its hit came %.2f s into the sound" % [name, hit_s])
			continue
		var level := _level(frames)
		var sides := Vector2.ZERO
		for frame in frames:
			sides += frame * frame
		print("%s: %.2f dB, %.1f m from the ball, %.1f m from the camera; ball %s, camera %s, landing %s" % [name, level, landing.distance_to(ball),
			landing.distance_to(_eye().global_position), ball, _eye().global_position, landing])
		_t.check("%s is heard, alone" % name, cues == [SOUND] and level > before + QUIET_DB, "%s, %.1f dB before it" % [cues, before])
		return {"db": level, "right_db": 10.0 * log((sides.y + 1e-13) / (sides.x + 1e-13)) / log(10.0)}
	_t.check("%s is heard, alone" % name, false, "no take kept the game's time")
	return {}


func _spoil(landing: Vector3) -> void:
	for slot in _audio.spatial_slots():
		var player: AudioStreamPlayer3D = slot["player"]
		if not slot["playing"] or slot["sound"] != SOUND:
			continue
		match _plant:
			"loud":
				player.volume_db += PLANT_DB
			"quiet":
				player.volume_db -= PLANT_DB
			"centre":
				player.panning_strength = 0.0
			"far":
				player.max_distance = PLANT_FADE["max_m"]
				player.attenuation_filter_db = PLANT_FADE["dull_db"]
				player.volume_db += _audio.danger_distance_db(_audio.distance_db(landing), true)


# What the game puts out in the next `seconds` of sound. The sound's own clock counts, not the game's.
func _take(seconds: float, fresh := true) -> PackedVector2Array:
	if fresh:
		_tap.clear_buffer()
	var out := PackedVector2Array()
	var wanted := int(seconds * _rate)
	for i in 6000:
		_hold_mix()
		await physics_frame
		if _audio.fight_room() != (1.0 if _fight else 0.0):
			_strayed += 1
		out.append_array(_tap.get_buffer(_tap.get_frames_available()))
		_taken = out.size()
		if out.size() >= wanted:
			return out.slice(0, wanted)
	_t.check("the sound runs", false, "%d of %d frames came" % [out.size(), wanted])
	return out


# Loudest 0.1 s in LUFS (ITU-R BS.1770), in steps of 10 ms.
func _level(frames: PackedVector2Array) -> float:
	var shelf := _biquad(1681.974450955533, 0.7071752369554196, 3.999843853973347)
	var high := _biquad(38.13547087602444, 0.5003270373238773)
	var step := _rate / 100
	var sums: Array[float] = []
	var sum := 0.0
	var a1 := Vector2.ZERO
	var a2 := Vector2.ZERO
	var b1 := Vector2.ZERO
	var b2 := Vector2.ZERO
	for i in frames.size():
		var x := frames[i]
		var y := x * shelf[0] + a1
		a1 = x * shelf[1] - y * shelf[3] + a2
		a2 = x * shelf[2] - y * shelf[4]
		var z := y * high[0] + b1
		b1 = y * high[1] - z * high[3] + b2
		b2 = y * high[2] - z * high[4]
		sum += z.length_squared()
		if i % step == step - 1:
			sums.append(sum / step)
			sum = 0.0
	var best := 0.0
	for i in maxi(0, sums.size() - 9):
		best = maxf(best, sums.slice(i, i + 10).reduce(func(a, b): return a + b) / 10.0)
	return maxf(SILENCE_DB, -0.691 + 10.0 * log(best + 1e-13) / log(10.0))


# The two filters of BS.1770 at any rate: a high shelf of `db`, or without it a high pass. As b0, b1, b2, a1, a2.
func _biquad(hz: float, q: float, db := 0.0) -> Array[float]:
	var k := tan(PI * hz / _rate)
	var a0 := 1.0 + k / q + k * k
	var back: Array[float] = [2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0]
	if db == 0.0:
		return [1.0, -2.0, 1.0, back[0], back[1]]
	var top := pow(10.0, db / 20.0)
	var mid := pow(top, 0.4996667741545416)
	return [(top + mid * k / q + k * k) / a0, 2.0 * (k * k - top) / a0, (top - mid * k / q + k * k) / a0, back[0], back[1]]
