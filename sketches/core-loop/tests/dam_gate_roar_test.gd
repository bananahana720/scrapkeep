# smoke: timeout=200s
extends SceneTree

# A ball in the yard often looks away from the gates, so the roar of one that opens reaches it from anywhere there:
# hardly quieter at the far end than before the ramp, still a little quieter with every metre, and beyond the yard
# as faint as any other sound.
# PLANT --plant-faint-roar -> [it is hardly quieter at the far end of the yard]: the roar fades like any other sound

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const T := preload("res://tests/support/t.gd")
const ROAR := "sluice_gush_roar"
# From the lens to the foot of the water, m.
const YARD := [12.0, 25.0, 45.0, 70.0]

var _t := T.new("dam_gate_roar_test")
var _game
var _w
var _view
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	_w = _game.flow.warden
	_w.mount_driver.count.time = Count.COUNT + 0.1
	_view = _w.get_node_or_null("GateWinch")
	if _view == null:
		_view = Winch.new()
		_w.add_child(_view)
		_w.mount_driver.bind_winch(_view)
		_view.build(_w)
	var audio = _game.presentation.audio
	audio.sound_ready = true
	audio.allow_spatial_without_live_output = true
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.make_current()
	var heard := YARD.map(func(far): return _roar(audio, far))
	var close := _roar(audio, 8.0)
	var gone := _roar(audio, 110.0)
	audio.allow_spatial_without_live_output = false
	if _t.check("the roar is played at every distance", not (heard + [close, gone]).has({})):
		var levels := heard.map(func(one): return one.db)
		_t.check("it is hardly quieter at the far end of the yard", levels[0] - levels[3] < 3.0, str(levels))
		_t.check("and a little quieter with every step away", levels[0] > levels[1] and levels[1] > levels[2] and levels[2] > levels[3], str(levels))
		_t.check("the player never cuts it off at its loudest", heard.all(func(one): return one.over <= 0.0), str(heard))
		_t.near("close by it is as loud as ever", close.sent, gone.sent, 0.01)
	_cam.queue_free()
	_game.free()
	quit(_t.verdict())


# What the lens hears of the gate: the level it is sent out with, less what the way takes.
func _roar(audio, far: float) -> Dictionary:
	audio.clock += 5.0
	audio.clear_sound_gap()
	_cam.global_position = _w.mount_driver.foot(_w) + Vector3.FORWARD * far
	_view.clunk(_w.mount_driver, _w)
	for slot in audio.spatial_slots():
		if slot["playing"] and slot["sound"] == ROAR:
			var player: AudioStreamPlayer3D = slot["player"]
			player.stop()
			slot["playing"] = false
			var sent: float = player.volume_db - (Winch.roar_carry_db(far) if T.plant_active("--plant-faint-roar") else 0.0)
			var there := sent + linear_to_db(player.unit_size / far)
			return {"sent": sent, "over": there - player.max_db if far >= YARD[0] else 0.0, "db": there + linear_to_db(1.0 - far / player.max_distance)}
	return {}
