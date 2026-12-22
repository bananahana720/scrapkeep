extends SceneTree

# Pictures of the Flume's barge yard, from the real game.
#   -- --out=<absolute dir>   four stills
#   -- --drive                for --write-movie: three flights off the first trough into the yard, one hooking the
#                             crew's barge, one the bell, one hooking nothing
# The film only presses the grapple button, once the game's own aim has the wanted rope, and keeps it down.
# Needs a rendered display.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")

const SIZE := Vector2i(1600, 900)
const STAGE := 2
const RUN_UP_M := 110.0
const ENTRY_MPS := 20.0
const AHEAD_M := 14.0
const FLIGHT_S := 13.0
const LOOK_ASIDE := deg_to_rad(55.0)
# the barge to hook on each flight, "" for none
const FLIGHTS := ["crew", "bell", ""]


# Holds the stick toward a point, and lets go of it once the trough is behind.
class Steer extends Intent.Source:
	var player: Node3D
	var target := Vector3.ZERO
	var released := false
	var press := false
	var held := false

	func poll(out) -> void:
		out.clear()
		out.harpoon_pressed = press
		out.harpoon_held = held
		press = false
		if released:
			return
		var way: Vector3 = target - player.shown_position()
		way.y = 0.0
		way = way.normalized()
		var basis: Basis = player.drive_basis
		out.move = Vector2(way.dot(basis.x), -way.dot(basis.z))


var _out := ""
var _drive := false
var _game


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--drive":
			_drive = true
	if (_out.is_empty() and not _drive) or DisplayServer.get_name() == "headless":
		printerr("flume_yard_capture: needs a rendered display and -- --out=<absolute dir> or -- --drive")
		quit(2)
		return
	root.size = SIZE
	root.content_scale_size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_main.call_deferred()


func _main() -> void:
	seed(280928)
	GraphicsPreset.apply("high")
	await _enter()
	if _drive:
		await _film()
	else:
		DirAccess.make_dir_recursive_absolute(_out)
		await _stills()
	quit(0)


func _enter() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 900:
		await process_frame
		if _game.ctx.terrain.is_ready(STAGE) and _game.flow.in_play() and i > 120:
			break
	if _game.world.mooring_yards.is_empty():
		printerr("flume_yard_capture: this stage has no barge yard")
		quit(1)


func _line() -> Variant:
	return (_game.ctx.root.get_node("FlumeChute")).trough.line


func _film() -> void:
	for flight: String in FLIGHTS:
		# The yard is hung again for each flight, as a retry hangs it.
		if flight != FLIGHTS[0]:
			_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
			for i in 900:
				await process_frame
				if _game.ctx.terrain.is_ready(STAGE) and _game.flow.in_play() and i > 120:
					break
		await _flight(flight)


func _flight(hook: String) -> void:
	var line = _line()
	var yard = _game.world.mooring_yards[0]
	var from: float = line.total - RUN_UP_M
	var at: Vector3 = line.at(from) + Vector3.UP * 1.05
	var steer := Steer.new()
	steer.player = _game.player
	steer.target = line.at(from + AHEAD_M)
	_game.player.reset_to(at, line.tangent(from) * ENTRY_MPS)
	_game.player.source = steer
	_game.ctx.camera.snap(line.tangent(from))
	print("FLIGHT %s starts frame=%d" % [hook if hook != "" else "none", Engine.get_process_frames()])
	var barge: int = yard.swing.index_of(hook) if hook != "" else -1
	var thrown := false
	var time := 0.0
	var said := 0
	while time < FLIGHT_S:
		await process_frame
		var step := root.get_process_delta_time()
		time += step
		var ball: Vector3 = _game.player.shown_position()
		var velocity: Vector3 = _game.player.state.velocity
		if not steer.released:
			var d: float = line.locate(ball).x
			if d < line.total - AHEAD_M:
				steer.target = line.at(d + AHEAD_M)
			else:
				steer.released = true
		if barge >= 0 and not thrown and steer.released and _game.player.kit.aim.get("body") == yard.handle_of(barge):
			thrown = true
			steer.press = true
			steer.held = true
			print("PRESS %s frame=%d at=(%.0f,%.0f,%.0f) v=%.1f" % [hook, Engine.get_process_frames(), ball.x, ball.y, ball.z, velocity.length()])
		elif thrown and steer.held and not _game.player.kit.hooked and yard.loose(barge):
			steer.held = false
			print("OFF %s frame=%d at=(%.0f,%.0f,%.0f) v=%.1f" % [hook, Engine.get_process_frames(), ball.x, ball.y, ball.z, velocity.length()])
		var way := Vector3(velocity.x, 0.0, velocity.z)
		# While a barge is on the move the player turns to watch it, no further than a glance.
		if thrown and yard.loose(barge) and not yard.done(barge):
			way = _turned(way, yard.transform_of(barge).origin - ball)
		if way.length() > 1.0:
			_look(way, step)
		if int(time * 2.0) > said:
			said = int(time * 2.0)
			print("DRIVE t=%.1f at=(%.0f,%.0f,%.0f) v=%.1f" % [said * 0.5, ball.x, ball.y, ball.z, velocity.length()])


func _look(way: Vector3, step: float) -> void:
	_game.ctx.camera.yaw = lerp_angle(_game.ctx.camera.yaw, atan2(-way.x, -way.z), 1.0 - exp(-2.5 * step))


# `way` swung toward `seen`, no further than a player glances aside while rolling.
func _turned(way: Vector3, seen: Vector3) -> Vector3:
	var flat := Vector2(way.x, way.z)
	flat = flat.rotated(clampf(flat.angle_to(Vector2(seen.x, seen.z)), -LOOK_ASIDE, LOOK_ASIDE))
	return Vector3(flat.x, 0.0, flat.y)


func _stills() -> void:
	var line = _line()
	var yard = _game.world.mooring_yards[0]
	_game.player.set_frozen(true)
	_game.player.body().global_position = Vector3(-700, 400, 700)
	_game.presentation.hide_ui()
	var cam := Camera3D.new()
	cam.near = 0.5
	cam.far = 2000.0
	_game.add_child(cam)
	cam.make_current()
	for terrain in root.find_children("*", "Terrain3D", true, false):
		terrain.set_camera(cam)
	var end: Vector3 = line.at(line.total)
	await _shot(cam, "1_from_the_troughs_end", end + Vector3(0.0, 4.0, -6.0), Vector3(-222.0, 56.0, -250.0), 75.0)
	var crew: int = yard.swing.index_of("crew")
	yard.release(crew)
	await _shot(cam, "2_crew_barge_swinging", Vector3(-218.0, 66.0, -238.0), Vector3(-258.0, 52.0, -244.0), 65.0, 1)
	while yard.turn_of(crew) > yard.swing.barges[crew].swing * 0.55:
		await process_frame
	await _shot(cam, "2_crew_barge_swinging", Vector3(-218.0, 66.0, -238.0), Vector3(-258.0, 52.0, -244.0), 65.0, 2)
	var lit: int = yard.swing.index_of("lit")
	yard.release(lit)
	while not yard.done(lit):
		await process_frame
	var room: Transform3D = yard.transform_of(lit)
	await _shot(cam, "3_the_room", room * Vector3(0.0, 3.0, -22.0), room * Vector3(0.0, -1.0, 0.0), 55.0)
	var ramp: int = yard.swing.index_of("ramp")
	yard.release(ramp)
	while not yard.done(ramp):
		await process_frame
	await _shot(cam, "4_ramp_bank_and_mouth", Vector3(-290.0, 74.0, -258.0), Vector3(-232.0, 48.0, -208.0), 70.0)


func _shot(cam: Camera3D, id: String, eye: Vector3, at: Vector3, fov: float, frames := 30) -> void:
	cam.fov = fov
	cam.global_position = eye
	cam.look_at(at)
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(id + ".png"))
	print("SHOT %s eye=%s at=%s" % [id, eye, at])
