extends SceneTree
# Every hit that counts is answered. The bar loses one piece for each load, each valve and each crash,
# and is whole again when the next phase begins. A load lands behind a ball that has rolled on, so the
# furnace rings from where it stands, as loud from across the bowl as from near by, and one short knock
# goes through his hull.
# PLANT --plant-old-bar -> [phase 1: one hit takes one piece off the bar]
# PLANT --plant-old-bar -> [phase 2: one hit takes one piece off the bar]
# PLANT --plant-faint-clang -> [the clang is as loud from across the bowl]
# PLANT --plant-centred-clang -> [the clang comes from the furnace]
# PLANT --plant-stiff-hull -> [60 Hz a load knocks the hull once, briefly]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")
const CLANG := "bat_return_clang"
const BOW := Vector3(0.0, 2.0, -6.0)

var _t := T.new("brindle_hit_answer_test")
var _game
var _boss
var _cam: Camera3D


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	await physics_frame
	await physics_frame
	_bar()
	_clang()
	for hz in [60, 90, 120]:
		_knock(hz)
	_game.free()
	quit(_t.verdict())


func _pieces() -> Array:
	var all: Array = _game.hud.boss_plate.pips()
	if T.plant_active("--plant-old-bar") and _boss.phase < 3:
		return [_boss.chunks_left(), all.size()]
	return [all.filter(func(pip): return pip["filled"]).size(), all.size()]


func _bar() -> void:
	for phase in [1, 2, 3]:
		_boss.jump_to_phase(phase)
		# The phase change runs out first. A valve does not count during it.
		for i in roundi(2.5 * Engine.physics_ticks_per_second):
			Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
			_boss.advance(1.0 / Engine.physics_ticks_per_second)
		var whole := _pieces()
		var seen := []
		for i in Works.QUOTAS[phase] - 1:
			_land(phase, i)
			seen.append(_pieces()[0])
		var of: int = Works.QUOTAS[phase]
		_t.eq("phase %d: the bar begins whole" % phase, whole, [of, of])
		_t.eq("phase %d: one hit takes one piece off the bar" % phase, seen, range(of - 1, 0, -1))


# Loads and crashes report through score(). A valve is rolled over, as in play.
func _land(phase: int, i: int) -> void:
	if phase != 2:
		_boss.works.score(phase, _boss.works.mouth())
		return
	var vent: Node3D = _boss.works.vents[i]
	Harness.put_ball(_game, vent.global_position + Vector3.UP * 0.5)
	_game.player.state.velocity = Vector3.RIGHT * 14.0
	_boss.advance(1.0 / Engine.physics_ticks_per_second)


func _clang() -> void:
	var audio = _game.presentation.audio
	audio.sound_ready = true
	audio.allow_spatial_without_live_output = true
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.make_current()
	var near := _ring(audio, 16.0)
	var far := _ring(audio, 60.0)
	audio.allow_spatial_without_live_output = false
	_cam.queue_free()
	if near.is_empty() or far.is_empty():
		_t.check("the clang comes from the furnace", false, "near %s, far %s" % [near, far])
		return
	var off: float = far.at.distance_to(_cam.global_position if T.plant_active("--plant-centred-clang") else _boss.works.mouth())
	_t.check("the clang comes from the furnace", off < 0.5, "%.1f m from its mouth" % off)
	_t.check("the clang is deep", far.pitch < 0.6 and near.pitch < 0.6, "pitch %.2f" % far.pitch)
	var lost: float = near.db - far.db
	_t.check("the clang is as loud from across the bowl", absf(lost) < 1.0, "%.1f dB quieter at 60 m than at 16 m" % lost)


# What reaches the ear: the player's own level less the distance.
func _ring(audio, away: float) -> Dictionary:
	_boss.jump_to_phase(1)
	audio.clock += 5.0
	_cam.global_position = _boss.works.mouth() + Vector3.RIGHT * away
	_boss.works.score(1, _boss.works.mouth())
	for slot in audio.spatial_slots():
		if slot["playing"] and slot["sound"] == CLANG:
			var player: AudioStreamPlayer3D = slot["player"]
			player.stop()
			var level: float = -2.0 if T.plant_active("--plant-faint-clang") else player.volume_db
			var heard := level - maxf(0.0, linear_to_db(away / player.unit_size))
			slot["playing"] = false
			return {"at": player.global_position, "pitch": player.pitch_scale, "db": heard}
	return {}


func _knock(hz: int) -> void:
	var was: bool = MotionPrefs.reduced_motion
	var told := []
	for calm in [false, true]:
		MotionPrefs.reduced_motion = calm
		_boss.jump_to_phase(1)
		var deck: Node3D = _boss.ship.get_node("Suspension")
		for i in hz:
			_boss.ship.brace_cranes(null, null, 1.0 / hz)
		var rest := deck.transform * BOW
		_boss.ship.jolt()
		var most := 0.0
		var last := 0.0
		for i in hz:
			if not T.plant_active("--plant-stiff-hull") or hz != 60:
				_boss.ship.brace_cranes(null, null, 1.0 / hz)
			var moved := (deck.transform * BOW).distance_to(rest)
			most = maxf(most, moved)
			if moved > 0.03:
				last = (i + 1.0) / hz
		told.append([most, last])
	MotionPrefs.reduced_motion = was
	_boss.works.score(1, _boss.works.mouth())
	_t.check("%d Hz every load that lands gives him that knock" % hz, _boss.ship.knocked())
	_t.check("%d Hz a load knocks the hull once, briefly" % hz, told[0][0] > 0.4 and told[0][1] < 0.6,
		"bow moves %.2f m, still after %.2f s" % told[0])
	_t.check("%d Hz the hull keeps still with reduced motion" % hz, told[1][0] < 0.001, "%.3f m" % told[1][0])
