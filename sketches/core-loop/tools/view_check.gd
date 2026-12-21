extends SceneTree

# Run the normal game with --script res://tools/view_check.gd -- --self-play ...
# Redraw the same tick with friendly effects hidden, then clip the space in
# front of the shell. The differences count visible pixels, including parts
# of a single merged landmark or particle batch. No collision proxies needed.
const Tuning := preload("res://src/movement/tuning.gd")
# Deep Works bank turns put textured floor across 39% of a clear view.
# Check the pilot separately so a narrow post cannot hide in that allowance.
const LIMIT := {"effects": 0.10, "foreground": 0.42, "pilot": 0.36, "flat": 0.45}
const SIZE := Vector2i(128, 72)
const MIN_CHANGE := 0.10
var _every := 0.5
var _next := 0.5
var _clock := 0.0
var _samples := 20
var _count := 0
var _failures := 0
var _plant := ""
var _out := ""


# SceneTree._process can run before the camera and spring arms have finished.
class Observer extends Node:
	var on_tick: Callable

	func _process(delta: float) -> void:
		on_tick.call(delta)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--view-every="):
			_every = float(arg.get_slice("=", 1))
		elif arg.begins_with("--view-samples="):
			_samples = int(arg.get_slice("=", 1))
		elif arg.begins_with("--view-plant="):
			_plant = arg.get_slice("=", 1)
		elif arg.begins_with("--view-out="):
			_out = arg.trim_prefix("--view-out=")
	if DisplayServer.get_name() == "headless" or not args.has("--self-play") or _samples <= 0 or _every <= 0.0 \
			or (_plant != "" and _plant not in ["effects", "foreground", "flat", "all"]) or (_out != "" and DirAccess.make_dir_recursive_absolute(_out) != OK):
		push_error("view_check needs drawn self-play, positive sample count and interval, and a writable output directory")
		quit(2)
		return
	var observer := Observer.new()
	observer.process_priority = 1000
	observer.process_mode = Node.PROCESS_MODE_ALWAYS
	observer.on_tick = _observe
	root.add_child.call_deferred(observer)
	change_scene_to_file.call_deferred(ProjectSettings.get_setting("application/run/main_scene"))


func _observe(delta: float) -> void:
	var game = current_scene
	if game != null and game.get("flow") != null and game.flow.in_play() and not paused and not game.presentation.ceremony.holding():
		_clock += delta
		if _clock >= _next:
			_next += _every
			_sample.call_deferred(game)


func _sample(game) -> void:
	if not is_instance_valid(game) or not game.flow.in_play() or paused:
		return
	var cam := root.get_camera_3d()
	if cam == null or cam != game.camera.cam:
		return
	cam.force_update_transform()
	# Forced draws precede the viewport's end-of-frame transform flush.
	# Move both the camera and the shell to the current frame, or a fast
	# roll will leave the previous frame's shell inside the clipping plane.
	for piece in game.player.visual_root().find_children("*", "VisualInstance3D", true, false):
		(piece as VisualInstance3D).force_update_transform()
	var ball: Vector3 = game.player.shown_position()
	var depth := -cam.to_local(ball).z
	var shown := cam.is_position_in_frustum(ball)
	var screen := cam.unproject_position(ball) / root.get_visible_rect().size
	var centre := Vector2i(screen * Vector2(SIZE))
	var half := maxf(0.01, depth * tan(deg_to_rad(cam.fov) * 0.5))
	var span := Vector2i.ONE * clampi(roundi(0.42 * SIZE.y * Tuning.RADIUS / half), 2, 10)
	var pilot := Rect2i(centre - span, span * 2).intersection(Rect2i(Vector2i.ZERO, SIZE))
	var fx = game.presentation.vfx
	var sources := [game.combat.bolts, game.combat.effects, game.presentation.player_fx.root, fx.root,
		game.presentation.panel_fx.get_node_or_null("InductionVanes"),
		game.presentation.get_node_or_null("CompanionBody"), game.player.juice_node().get_node_or_null("Trail")]
	for part in game.player.juice_node().get_children():
		if part.name.begins_with("SynergyRing"):
			sources.append(part)
	if game.world.launch != null:
		sources.append_array(game.world.launch.ring_nodes())
	var muzzle: Node = game.player.find_child("ChargeHalo", true, false)
	if muzzle != null:
		sources.append(muzzle)
	var fault: String = ["effects", "foreground", "flat"][_count % 3] if _plant == "all" else _plant
	var planted := _fault(cam, sources, fault) if fault != "" else null
	var frame := _draw()
	var restore: Array[Node3D] = []
	for source in sources:
		if source is Node3D and source.visible:
			restore.append(source)
			source.visible = false
	var clean := _draw()
	# The drawn cage, pilot and fitted gear extend beyond the physics
	# radius. Exclude them from both sides of the foreground comparison.
	var shell: Node3D = game.player.visual_root()
	var shell_shown := shell.visible
	shell.visible = false
	var scene := _draw()
	var near := cam.near
	cam.near = maxf(near, depth - Tuning.RADIUS * 1.35)
	var background := _draw()
	cam.near = near
	shell.visible = shell_shown
	for source in restore:
		source.visible = true
	if planted != null:
		planted.free()
	_count += 1
	if _out != "":
		frame.save_jpg(_out.path_join("%05d.jpg" % _count), 0.92)
	for img in [frame, clean, scene, background]:
		img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	var values := {"effects": _changed(frame, clean), "foreground": _changed(scene, background),
		"pilot": _changed(scene, background, pilot) if pilot.has_area() else 1.0, "flat": _flat(frame)}
	var failed := []
	for key in LIMIT:
		if values[key] > LIMIT[key]:
			failed.append(key)
	if not shown or half < 3.25:
		failed.append("shell")
	if not failed.is_empty():
		_failures += 1
	print("VIEW ", JSON.stringify({"sample": _count, "seconds": _clock, "state": game.flow.state_name(), "depth": depth,
		"coverage": values, "failed": failed, "plant": fault}))
	if _count == _samples:
		print("view_check: %d/%d failed" % [_failures, _count])
		quit(1 if _failures > 0 else 0)


func _draw() -> Image:
	RenderingServer.force_draw(false, 0.0)
	return root.get_texture().get_image()


static func _changed(a: Image, b: Image, area := Rect2i(Vector2i.ZERO, SIZE)) -> float:
	var changed := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var diff := a.get_pixel(x, y) - b.get_pixel(x, y)
			if maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) > MIN_CHANGE:
				changed += 1
	return float(changed) / area.get_area()


static func _flat(frame: Image) -> float:
	var bins := {}
	var peak := 0
	for y in SIZE.y:
		for x in SIZE.x:
			var key := frame.get_pixel(x, y).to_rgba32() & 0xf8f8f800
			bins[key] = bins.get(key, 0) + 1
			peak = maxi(peak, bins[key])
	return float(peak) / (SIZE.x * SIZE.y)


func _fault(cam: Camera3D, sources: Array, fault: String) -> Node:
	var panel := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(5.0, 3.0) if fault == "flat" else Vector2(2.5, 1.2)
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = """shader_type spatial;
render_mode unshaded, fog_disabled;
uniform bool flat_fill;
void fragment() {
	ALBEDO = flat_fill ? vec3(0.4, 0.8, 0.8) : vec3(UV, 0.7);
}
"""
	paint.set_shader_parameter("flat_fill", fault == "flat")
	panel.mesh = quad
	panel.material_override = paint
	cam.add_child(panel)
	panel.global_transform = cam.get_camera_transform().translated_local(Vector3.FORWARD)
	panel.force_update_transform()
	RenderingServer.instance_set_transform(panel.get_instance(), panel.global_transform)
	if fault == "effects":
		sources.append(panel)
	return panel


func _finalize() -> void:
	if _count < _samples:
		push_error("view_check incomplete: %d/%d samples" % [_count, _samples])
		quit(2)
