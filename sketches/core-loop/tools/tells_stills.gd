extends SceneTree

# Before and after of every place in the Dam a player can finish, from the same two eyes: 24 m and 150 m off.
# The ball rams the thing for real; a place that takes more than a ram is finished by its owner, and the log says so.
# Draws in a window: --out=/absolute/dir, one part alone with --only=cage,rake.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")

const SIZE := Vector2i(1600, 900)
const NEAR_M := 24.0
const FAR_M := 150.0
const EYE_M := 4.0
const RAM_FROM_M := 26.0
const RAM_MPS := 30.0
const SETTLE_TICKS := 60
# Place, how high its middle is, the side the ball rams from, the owner's own way to finish it, and for some an eye of their own.
const PLACES := {
	"pigs": {"at": Vector2(139, -140), "up": 3.0, "from": Vector2(0, -1), "finish": "piece:camp_culvert_chasers"},
	"cage": {"at": Vector2(142, -316), "up": 2.0, "from": Vector2(0, 0), "finish": "cage:rivet"},
	"camp": {"at": Vector2(114, -262), "up": 3.0, "from": Vector2(0, -1), "finish": "piece:activity_camp_domes_camp"},
	"rim_cache": {"at": Vector2(-210, 400), "up": 3.0, "from": Vector2(0, -1), "finish": "site:rim_cache"},
	"incline_cache": {"at": Vector2(6, 436), "up": 3.0, "from": Vector2(-0.1, -0.995), "finish": "site:incline_cache"},
	"altar": {"at": Vector2(0, -176), "up": 3.0, "from": Vector2(0, 0), "finish": "site:bench_altar"},
	"lobbers": {"at": Vector2(-188, 456), "up": 3.0, "from": Vector2(0, -1), "finish": "piece:camp_ledge_lobbers"},
}
# What a rider sees of the whole park: eye, then the point looked at.
const VISTAS := {
	"vista_drop_in": [Vector2(128, -450), 5.0, Vector3(114, 122, -262)],
	"vista_rake": [Vector2(124, -292), 5.0, Vector3(124, 116, -222)],
	"vista_lip": [Vector2(128, 214), 5.0, Vector3(0, 60, 620)],
	"vista_yard": [Vector2(-60, 470), 5.0, Vector3(0, 50, 640)],
}

var _game
var _out := ""
var _only: Array = []
var _eye: Camera3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = Array(arg.trim_prefix("--only=").split(","))
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		printerr("tells_stills: needs a rendered display and -- --out=<absolute dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = SIZE
	_run.call_deferred()


func _run() -> void:
	seed(16427)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	var waited := 0
	while not (_game.ctx.terrain.is_ready(1) and _game.ctx.terrain.rows_ready(1) and _game.flow.in_play()) and waited < 1800:
		await process_frame
		waited += 1
	# A calm park is built without its camps and its altar, so the calm starts once they stand.
	while not _game.world.activities.is_built():
		await process_frame
	_game.ctx.calm = true
	await _wait(180)
	_eye = Camera3D.new()
	_eye.fov = ChaseCamera.FOV_REST
	_eye.far = _game.camera.cam.far
	_eye.attributes = _game.camera.cam.attributes
	root.add_child(_eye)
	print("TELLS fov %.1f far %.0f waited %d" % [_eye.fov, _eye.far, waited])
	for name: String in VISTAS:
		if _wanted(name):
			await _vista(name, "a")
	for name: String in PLACES:
		if _wanted(name):
			await _place(name, PLACES[name])
	for name: String in VISTAS:
		if _wanted(name):
			await _vista(name, "b")
	quit()


func _wanted(name: String) -> bool:
	return _only.is_empty() or _only.has(name)


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _on_ground(at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, _game.ctx.terrain.height(at.x, at.y) + up, at.y)


func _vista(name: String, turn: String) -> void:
	var row: Array = VISTAS[name]
	await _shot(_on_ground(row[0], row[1]), row[2], "%s_%s" % [name, turn])


func _place(name: String, row: Dictionary) -> void:
	var look := _on_ground(row.at, row.up)
	var eyes := {"near": _eye_for(row.at, NEAR_M, look), "far": _eye_for(row.at, FAR_M, look)}
	for range_name: String in eyes:
		await _shot(eyes[range_name], look, "%s_%s_a" % [name, range_name])
	var how := "owner"
	if row.from != Vector2.ZERO:
		await _ram(row)
		how = "ram"
	if not _finished(row.finish):
		_finish(row.finish)
		how = "owner" if how == "owner" else "ram, then owner"
	await _wait(180)
	print("PLACE %s finished by %s: %s" % [name, how, _finished(row.finish)])
	for range_name: String in eyes:
		await _shot(eyes[range_name], look, "%s_%s_b" % [name, range_name])


func _ram(row: Dictionary) -> void:
	var from: Vector2 = row.at + row.from * RAM_FROM_M
	_game.player.body().freeze = false
	_game.player.reset_to(_on_ground(from, 1.2), Vector3(-row.from.x, 0.0, -row.from.y) * RAM_MPS)
	await _wait(120)


func _finished(what: String) -> bool:
	var id := what.get_slice(":", 1)
	match what.get_slice(":", 0):
		"piece":
			var pieces = _game.ctx.destructibles
			return pieces.has_piece(id) and String(pieces.state_of(id)) != "intact"
		"cage":
			return _game.world.rescue.is_done(id)
		"site":
			return _site(id) != null and _site(id).done
	return false


func _finish(what: String) -> void:
	var id := what.get_slice(":", 1)
	match what.get_slice(":", 0):
		"piece":
			if _game.ctx.destructibles.has_piece(id):
				_game.ctx.destructibles.hit_piece(id, "damage", INF, _game.ctx.destructibles.bounds_of(id).get_center(), Vector3.DOWN, 0.0)
		"cage":
			_game.world.rescue.cage(id).fire()
		"site":
			var site = _site(id)
			if site == null:
				print("TELLS no site %s this run" % id)
				return
			_game.world.activities.call("_finish", site, site.global_position)


func _site(row_id: String):
	for site in _game.world.activities.sites:
		if is_instance_valid(site) and site.row_id == row_id:
			return site
	return null


# The first of twelve ways round that sees the place over open ground, beginning on the side the park is ridden from.
func _eye_for(at: Vector2, metres: float, look: Vector3) -> Vector3:
	var space := root.get_world_3d().direct_space_state
	for step in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6]:
		var spot: Vector2 = at + Vector2(0, -1).rotated(TAU * step / 12.0) * metres
		var eye := _on_ground(spot, EYE_M)
		var stop := look + (eye - look).normalized() * 9.0
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, stop)).is_empty():
			return eye
	print("TELLS no open eye %.0f m from %s" % [metres, at])
	return _on_ground(at + Vector2(0, -metres), 30.0)


# The ball waits behind the eye, so that whatever wakes by the ball's distance is as awake as for a player.
func _shot(eye: Vector3, look: Vector3, label: String) -> void:
	var back := (eye - look).normalized() * 6.0
	_game.player.body().freeze = true
	_game.player.reset_to(eye + Vector3(back.x, 0.0, back.z), Vector3.ZERO)
	_eye.global_position = eye
	_eye.look_at(look)
	_eye.make_current()
	for node in root.find_children("*", "CanvasLayer", true, false):
		node.visible = false
	await _wait(SETTLE_TICKS)
	_eye.make_current()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_out.path_join(label + ".jpg"), 0.92)
	print("STILL %s eye %s" % [label, eye.snapped(Vector3.ONE * 0.1)])
