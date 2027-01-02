extends SceneTree

# Rule: in a fight the player's gun is a part of the rhythm, whoever holds it. The first shot after a pause is one clear
# sound, the shots after it are one soft click a beat between two beats, and a warning keeps its start free of them.
# Outside a fight every shot sounds as before.
const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SHOT_EVERY_S := 0.25
const GUN := ["shot_click", "cadence_sable_bolt", "cadence_sable_full", "cadence_cannon_rail", "cadence_cannon_barrage", "weapon_zap",
	"wf_rivet_shot", "wf_kest_lob", "wf_tarn_shear", "wf_tally_stamp", "wf_cannon_pulse", "wf_patch_fork"]
const SLOW_SHOT_EVERY_S := 0.3

var _t := T.new("gun_rhythm_test")
var _game
var _audio
var _done := false
var _weapon := ""


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	_hold(Weapons.FORKED_LEAD)
	_shoot()
	_t.eq("outside a fight a shot is the full sound", _gun_cues().map(func(c): return c[1]), ["wf_patch_fork"])
	_game.ctx.events.flow_changed.emit("stage")
	_game.ctx.events.pressure_changed.emit(0.5)
	_t.check("the pressure makes it a fight", _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	for hz in RATES:
		_stream(hz)
	_own_voices()
	_ready_is_heard()
	_warning_first()
	_game.free()
	quit(_t.verdict())
	return true


func _hold(weapon: String) -> void:
	_weapon = weapon
	_game.ctx.spawner.weapon_driver = WeaponDriver.new()
	_game.ctx.spawner.weapon_driver.sync_pattern(weapon, Weapons.base(weapon))


func _shoot() -> void:
	_game.ctx.events.shot_fired.emit(_weapon, Vector3.ZERO, Vector3.FORWARD)


func _gun_cues() -> Array:
	return _audio.cue_log.filter(func(c): return c[2] == "now" and c[1] in GUN)


# `seconds` of steady fire, one frame after another. -> [second, cue row, place between two beats 0..1]
func _fire(hz: int, seconds: float, shots := true, every_s := SHOT_EVERY_S) -> Array:
	var out := []
	var next := 0.0
	for i in roundi(seconds * hz):
		_audio.cue_log.clear()
		var at := float(i) / hz
		if shots and at >= next:
			next += every_s
			_shoot()
		_audio.tend_gun()
		var beat: int = _audio.grid_unit(1)
		for cue in _gun_cues():
			out.append([at, cue, float(posmod(_audio.engine.clock - _audio.engine.synth_next_bar(), beat)) / beat])
		_audio.clock += 1.0 / hz
		_audio.engine.render(roundi(Harmony.RATE / float(hz)))
	return out


func _pause() -> void:
	_audio.clock += 10.0
	_audio.clear_sound_gap()


func _stream(hz: int) -> void:
	_pause()
	var heard := _fire(hz, 4.0)
	var beat_s: float = float(_audio.grid_unit(1)) / Harmony.RATE
	_t.check("at %d Hz the first shot is heard at once" % hz, not heard.is_empty() and heard[0][0] == 0.0, str(heard.slice(0, 1)))
	var rest := heard.slice(1)
	_t.check("at %d Hz the rest is one click a beat" % hz, absf(rest.size() - (4.0 - MixRows.GUN["clear_s"]) / beat_s) <= 1.0, "%d clicks in %.1f beats" % [rest.size(), 4.0 / beat_s])
	_t.check("at %d Hz each falls between two beats" % hz, rest.all(func(row): return row[2] >= 0.5 and row[2] <= 0.5 + 1.5 / hz / beat_s), str(rest.map(func(row): return snappedf(row[2], 0.01))))
	_t.check("at %d Hz it steps back" % hz, rest.all(func(row): return row[1][5] - heard[0][1][5] <= MixRows.GUN["stream_db"] + 0.01), str(rest.map(func(row): return snappedf(row[1][5] - heard[0][1][5], 0.1))))
	_t.eq("at %d Hz it ends with the fire" % hz, _fire(hz, 1.5, false).filter(func(row): return row[0] > beat_s).size(), 0)


func _own_voices() -> void:
	for row in [[Weapons.ARC_CASTER, "cadence_sable_bolt"], [Weapons.PYLON_TURRET, "cadence_sable_bolt"], [Weapons.CANNON_LANE, "wf_cannon_pulse"], [Weapons.CLAW_SWEEP, "wf_tarn_shear"],
			[Weapons.RAPID_LASER, "wf_rivet_shot"], [Weapons.LEDGER_READER, "wf_tally_stamp"], [Weapons.STICKY_CHARGE, "wf_kest_lob"]]:
		_hold(row[0])
		_pause()
		var heard := _fire(60, 3.0).map(func(one): return one[1][1])
		_t.check("%s: one sound for the first shot, clicks after it" % row[0], heard[0] == row[1] and heard.size() > 3 and heard.slice(1).all(func(id): return id == "shot_click"), str(heard))
	for weapon: String in MixRows.GUN["slow"]:
		_hold(weapon)
		_pause()
		var told := PackedStringArray()
		for one: Array in _fire(60, 3.0, true, SLOW_SHOT_EVERY_S):
			var _full := told.append(one[1][1])
		var _whole := _t.check("%s: every shot of a slow gun is heard whole, and no click between two" % weapon, told.size() == 10 and told.count(told[0]) == 10 and told[0] != "shot_click", str(told))
	_hold(Weapons.CANNON_LANE)
	_pause()
	_audio.cue_log.clear()
	_audio.play_cadence("cadence_cannon_barrage")
	_t.eq("a shot's own sound waits for the shot", _gun_cues().size(), 0)
	_shoot()
	_t.eq("which plays the one that was called", _gun_cues().map(func(c): return c[1]), ["cadence_cannon_barrage"])
	_audio.cue_log.clear()
	_audio.play_cadence("cadence_tarn_rend")
	_t.eq("a blow struck on time keeps its sound", _audio.cue_log.map(func(c): return [c[1], c[2]]), [["cadence_tarn_rend", "now"]])


func _ready_is_heard() -> void:
	_hold(Weapons.FORKED_LEAD)
	_pause()
	_fire(60, 2.0)
	var quiet := []
	for ready in MixRows.GUN["ready"]:
		_audio.cue_log.clear()
		_audio.clear_sound_gap(ready)
		_audio.play_cadence(ready)
		if _audio.cue_log.filter(func(c): return c[1] == ready and c[2] == "now").size() != 1:
			quiet.append(ready)
	_t.eq("what says that the shot is ready is heard in the stream", quiet, [])
	var after := _fire(60, 0.15).filter(func(row): return row[1][1] == "shot_click")
	_t.eq("and no click lies on it", after.size(), 0)


func _warning_first() -> void:
	_hold(Weapons.FORKED_LEAD)
	_pause()
	_fire(60, 2.0)
	var clicks := 0
	for i in 60:
		_audio.clear_sound_gap("threat_tick")
		_audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_tick")
		clicks += _fire(60, 1.0 / 60.0).size()
	_t.eq("no click starts with a warning", clicks, 0)
