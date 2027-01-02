extends SceneTree
# guards: src/presentation/mix_rows.gd fight_part room_db
# guards: src/presentation/audio.gd _fight_part

# Rule: while a fight is on, its effects follow the rows of mix_rows.gd FIGHT_PARTS. Small sounds share one place in
# every half beat, none starts with a warning, a stand-in replaces the full sound, and a blow or a warning always
# sounds at once. Outside a fight no row applies.
const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

# Of a stand-in's energy at most this much may lie under 300 Hz, where the band and the ball's own blow live.
const LOW_SHARE := 0.05
const LONGEST_S := 0.21

var _t := T.new("fight_parts_test")
var _game
var _audio
var _target: Node3D
var _done := false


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
	_rows()
	_outside()
	_game.ctx.events.flow_changed.emit("stage")
	_game.ctx.events.pressure_changed.emit(0.5)
	_t.check("the pressure makes it a fight", _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	_share()
	_warning_first()
	_turned_away()
	_stand_ins()
	_one_slam()
	_hard_blows()
	_game.free()
	quit(_t.verdict())
	return true


func _heard(kind: String, sound: String, after_s := 10.0) -> Array:
	_audio.clock += after_s
	_audio.cue_log.clear()
	_audio.play(kind, 0.0, 1.0, "SFX", sound)
	return _audio.cue_log.filter(func(c): return c[2] == "now").map(func(c): return c[1])


func _low_share(buf: PackedFloat32Array) -> float:
	var step := TAU * 300.0 / Harmony.RATE
	var keep := step / (step + 1.0)
	var low := PackedFloat32Array([0.0, 0.0, 0.0])
	var under := 0.0
	var all := 0.0
	for x in buf:
		var v := x
		for i in 3:
			low[i] += keep * (v - low[i])
			v = low[i]
		under += v * v
		all += x * x
	return under / maxf(all, 1e-9)


func _rows() -> void:
	var wrong := []
	for key in MixRows.FIGHT_PARTS:
		var row: Dictionary = MixRows.FIGHT_PARTS[key]
		var sound := String(key).get_slice("/", 1) if "/" in key else String(key)
		if sound in SfxBank.DANGER_SOUNDS:
			wrong.append("%s is a warning" % sound)
		if not SfxBank.has_recipe(sound) or not SfxBank.has_recipe(row.get("as", sound)):
			wrong.append("%s has no sound" % key)
	_t.eq("every row names real sounds and no warning", wrong, [])
	_t.eq("a crash of the world is a small sound, what the ball breaks is a hit",
		["boiler_burst", "destructible_timber"].map(func(id): return MixRows.lane_of(id, id in SfxBank.DANGER_SOUNDS)), ["", "hits"])
	_t.check("the low check hears a low sound", _low_share(SfxBank.samples("land_thud")) > 0.5)
	for key in MixRows.FIGHT_PARTS:
		var id: String = MixRows.FIGHT_PARTS[key].get("as", "")
		if id in ["", "ball_blow"]:
			continue
		var buf := SfxBank.samples(id)
		_t.check("%s leaves the lows alone and is short" % id, _low_share(buf) <= LOW_SHARE and buf.size() <= LONGEST_S * Harmony.RATE,
			"%.3f low, %.3f s" % [_low_share(buf), float(buf.size()) / Harmony.RATE])


func _outside() -> void:
	_t.check("no fight yet", not _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	_t.eq("outside a fight the full sound plays", _heard("armor_reclaim", "armor_reclaim"), ["armor_reclaim"])
	_t.eq("and what a fight silences is heard", _heard("line_state_changed", "lock_tick"), ["lock_tick"])


func _share() -> void:
	var half: float = float(_audio.grid_unit(2)) / Harmony.RATE
	_t.eq("a small sound has its place", _heard("scrap_collected", "scrap_tick"), ["scrap_tick"])
	_t.eq("another small one in the same half beat has none", _heard("cogs_collected", "cog_tick", half * 0.5), [])
	_t.eq("a blow of the ball sounds all the same", _heard("enemy_struck", "hit_thwack", 0.0), ["ball_blow"])
	_t.eq("the next half beat is free again", _heard("cogs_collected", "cog_tick", half * 0.6), ["cog_tick"])


func _warning_first() -> void:
	_t.eq("a warning sounds", _heard("threat_instant", "threat_tick"), ["threat_tick"])
	_t.eq("nothing small starts with it", _heard("scrap_collected", "scrap_tick", MixRows.WARNING_FREE_S * 0.5), [])
	_t.eq("a blow does", _heard("enemy_struck", "hit_thwack", 0.0), ["ball_blow"])
	_t.eq("after its start the small ones are back", _heard("scrap_collected", "scrap_tick", MixRows.WARNING_FREE_S), ["scrap_tick"])


# A blow of the ball that a guard turns away is told even when a small sound or a warning has just begun; a shot's is not.
func _turned_away() -> void:
	var guard := Node3D.new()
	_game.add_child(guard)
	for before: Array in [["scrap_collected", "scrap_tick"], ["threat_instant", "threat_tick"]]:
		for by: Array in [["ram", ["clank"]], ["rocket", []]]:
			_heard(before[0], before[1])
			_audio.clock += MixRows.WARNING_FREE_S * 0.5
			_audio.cue_log.clear()
			_game.ctx.events.strike_deflected.emit(guard, by[0], 45.0, 105.0)
			var heard: Array = _audio.cue_log.filter(func(c): return c[2] == "now").map(func(c): return c[1])
			_t.eq("a %s turned away right after %s" % [by[0], before[1]], heard, by[1])


func _stand_ins() -> void:
	for key in MixRows.FIGHT_PARTS:
		var row: Dictionary = MixRows.FIGHT_PARTS[key]
		var kind := String(key).get_slice("/", 0) if "/" in key else "world_fact"
		var sound := String(key).get_slice("/", 1) if "/" in key else String(key)
		var want: Array = [] if row.get("silent", false) or row.get("hard", false) else [row.get("as", sound)]
		_t.eq("%s in a fight" % key, _heard(kind, sound), want)


func _body_of(kind: String, force: float) -> Array:
	_audio.clock += 10.0
	_audio.cue_log.clear()
	_game.ctx.events.enemy_struck.emit(_target, kind, force)
	return _heard("enemy_struck", "blow_weight", 0.02)


func _after_a_bolt() -> Array:
	_audio.clock += 10.0
	_game.ctx.events.enemy_struck.emit(_target, "turret", 5.0)
	_audio.clock += 0.02
	_audio.cue_log.clear()
	_game.ctx.events.enemy_struck.emit(_target, "ram", 20.0)
	return _audio.cue_log.filter(func(c): return c[0] == "enemy_struck" and c[2] == "now" and c[1] == "ball_blow").map(func(c): return c[1])


func _hard_blows() -> void:
	_target = Node3D.new()
	root.add_child(_target)
	_t.eq("a hard ram has its deep body", _body_of("ram", MixRows.HARD_BLOW_FORCE), ["blow_weight"])
	_t.eq("an ordinary one has not", _body_of("ram", MixRows.HARD_BLOW_FORCE - 1.0), [])
	_t.eq("nor has a hard shot", _body_of("turret", MixRows.HARD_BLOW_FORCE + 10.0), [])
	var hard: float = MixRows.HARD_BLOW_FORCE
	_t.check("a harder blow is louder, and the step to a hard one is the largest",
		MixRows.blow_db(0.0) < MixRows.blow_db(hard * 0.5) and MixRows.blow_db(hard) - MixRows.blow_db(hard - 0.01) > MixRows.blow_db(hard - 0.01) - MixRows.blow_db(0.0))
	_t.eq("a bolt just before does not take the ball's place", _after_a_bolt(), ["ball_blow"])
	_t.eq("the deep sound of anything else is left alone", _heard("slammed", "womp"), ["womp"])
	_target.free()


func _one_slam() -> void:
	_audio.clock += 10.0
	_audio.cue_log.clear()
	_game.ctx.events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	var heard: Array = _audio.cue_log.filter(func(c): return c[2] == "now" and c[0] == "slammed").map(func(c): return c[1])
	_t.eq("a slam is a body and an edge", heard, ["core_slam", "smash_crack"])
