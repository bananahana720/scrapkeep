extends SceneTree

const Game := preload("res://src/game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const PilotGearKit := preload("res://src/presentation/pilot_gear_kit.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const TitlePortrait := preload("res://src/presentation/title_portrait.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("title_stage_test")
var _capture_dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_capture_dir = OS.get_environment("TTL_CAPTURE_DIR")
	if _capture_dir != "":
		if DisplayServer.get_name() == "headless":
			_t.check("capture requires coordinator's rendered display", false)
			quit(_t.verdict())
			return
		root.size = Vector2i(1600, 900)
		DirAccess.make_dir_recursive_absolute(_capture_dir)
	var was_disabled := root.disable_3d
	root.disable_3d = false
	var game := Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	await process_frame
	await physics_frame
	_t.eq("boots to title", game.flow.state_name(), "title")
	var display = game.presentation.get_node_or_null("TitleStage")
	if not _t.check("title stage exists", display != null):
		game.free()
		root.disable_3d = was_disabled
		quit(_t.verdict())
		return
	_t.check("title stage is shown", display.active and display.stage.visible and display._layer.visible)
	_t.check("the full-screen deck alone renders while the park builds", root.disable_3d and not display.viewport.disable_3d)
	display.set_camp_walk(true)
	_t.check("walking in camp restores the main view", not root.disable_3d)
	root.disable_3d = true
	display.set_camp_walk(false)
	display.set_camp_walk(true)
	_t.check("the title leaves an already disabled viewport alone", root.disable_3d)
	root.disable_3d = false
	display.set_camp_walk(false)
	_t.check("returning to the menu covers the park again", root.disable_3d)
	_t.eq("baseline alpha title body count preserved", _bodies(root), 61)
	_t.eq("stage has no collision objects", _colliders(display), 0)
	# W1-47: the deck is the game's finished models, never shapes built in code (the audit counted 20).
	var built: Array = display.stage.find_children("*", "MeshInstance3D", true, false).filter(
		func(view): return view.is_visible_in_tree() and view.layers != 0 and view.mesh is PrimitiveMesh)
	_t.eq("the deck draws no code-built shapes", built.map(func(view): return String(view.name)), [])
	for row in display.DECK:
		_t.check(String(row[0]) + " is on the deck from its model", display.stage.get_node_or_null(String(row[0])) != null)
	for pilot in ["SableShell", "RivetShell", "KestShell"]:
		var shell: Node = display.stage.get_node_or_null(pilot)
		_t.check(pilot + " has real core, pod and seated pilot", shell != null and shell.find_child("Core", true, false) != null
			and shell.find_child("Pod", true, false) != null and shell.find_child("AnimatedPilot", true, false) != null)
		_t.check(pilot + " shows the working cockpit", shell.find_child("CraftCockpitRig", true, false) != null)
		_on_deck(display, shell)
	var companion: Node = display.stage.get_node_or_null("SPIL9")
	var rigs: Array[Node] = companion.find_children("*", "Skeleton3D", true, false) if companion != null else []
	var rig: Skeleton3D = rigs[0] as Skeleton3D if not rigs.is_empty() else null
	_t.check("SPIL-9 has its assembled model and both module mounts", companion != null and companion.find_child("CompanionMesh", true, false) != null
		and rig != null and rig.find_bone("M1.ModuleRoot") >= 0 and rig.find_bone("M2.ModuleRoot") >= 0
		and companion.find_child("CompanionHullFallback", true, false) == null)
	_t.check("isolated world leaves chase camera current", display.viewport.own_world_3d and game.camera.cam.current)
	var main_camera: int = game.camera.cam.get_instance_id()
	var before: Transform3D = display.camera.transform
	await process_frame
	await process_frame
	_t.check("high preset drifts", display.is_processing() and not display.camera.transform.is_equal_approx(before))
	await _capture(game, "title")
	await _check_grip(display)
	_opening_portrait(game, display)
	GraphicsPreset.apply("low")
	_t.near("low holds the whole cockpit", display.camera.fov, display.COCKPIT_FOV, 0.01)
	before = display.camera.transform
	await process_frame
	await process_frame
	_t.check("low preset holds a static frame", not display.is_processing() and display.camera.transform.is_equal_approx(before))
	_t.check("low disables costly lighting", not display._environment.ssao_enabled and not display._environment.glow_enabled and not display._sun.shadow_enabled)
	_t.eq("low respects viewport MSAA", display.viewport.msaa_3d, GraphicsPreset.PRESETS.low.msaa)
	GraphicsPreset.apply("high")
	_t.check("preset change resumes drift", display.is_processing())
	if _capture_dir != "":
		game.screens.toggle_help()
		await _capture(game, "help-controls")
		game.screens._help.page_button.pressed.emit()
		await _capture(game, "help-pictures")
		game.screens.toggle_help()
	game.flow.press_start()
	display.frame()
	_t.near("Play returns to the full deck", display.camera.fov, 39.0, 0.01)
	_t.near("pilot select clears the title grin", _shape(display, PilotReactions.MORPH_CHEER), 0.0, 0.01)
	_t.eq("opens class select", game.flow.state_name(), "class_select")
	_t.check("class select retains title stage", display.active and display.stage.visible and display._layer.visible)
	_t.check("pilot select still draws only the deck", root.disable_3d)
	await _capture(game, "class-select")
	game.flow.choose_class(0)
	_t.check("class choice starts a run", game.flow.in_play())
	_t.check("play hides stage and backdrop", not display.active and not display.stage.visible and not display._layer.visible)
	_t.check("play disables stage render and motion", not display.is_processing() and display.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	_t.check("play draws the chase camera", not root.disable_3d)
	_t.eq("play keeps chase camera", game.camera.cam.get_instance_id(), main_camera)
	game.flow.show_title()
	_t.check("return to title restores stage", display.active and display.stage.visible and display._layer.visible)
	for def in game.flow.classes:
		display.cast_hero(def.id)
		display.frame()
		var actor: Node3D = display.stage.get_node_or_null("HeroShell")
		for seat in display.PILOTS:
			if seat.id == def.id:
				actor = display.stage.get_node(seat.name)
		if not _t.check(def.id + " has a hero seat", actor != null):
			continue
		_on_deck(display, actor)
		var toward_camera := actor.global_position.direction_to(display.camera.global_position)
		_t.check(def.id + " faces the camera even between glances", -actor.basis.z.normalized().dot(toward_camera) >= 0.8)
		_t.check(def.id + " leaves the menu side free", display.camera.unproject_position(actor.global_position).x > display.viewport.size.x * 0.55)
	game.free()
	_t.check("closing from the menu restores the main view", not root.disable_3d)
	root.disable_3d = was_disabled
	await process_frame
	quit(_t.verdict())


func _shape(display: Node, key: StringName) -> float:
	var fox := display.stage.get_node("SableShell").find_child("AnimatedPilot", true, false) as Node3D
	for mesh in PilotReactions.collect_morph_meshes(fox):
		var index := mesh.find_blend_shape_by_name(key)
		if index >= 0:
			return mesh.get_blend_shape_value(index)
	return -1.0


func _check_grip(display: Node) -> void:
	var shell := display.stage.get_node("SableShell") as Node3D
	var yoke := shell.find_child("YokeRig", true, false) as Node3D
	var rig := shell.find_child("PilotGlance", true, false).get_skeleton() as Skeleton3D
	var hand := rig.find_bone("hand.L")
	var gaps: Array[float] = []
	var measure := func():
		var wrist := yoke.to_local(rig.to_global(rig.get_bone_global_pose(hand).origin))
		gaps.append(wrist.distance_to(PilotGearKit.YOKE_GRIP_LOCAL_L))
	rig.skeleton_updated.connect(measure)
	for tick in 18:
		display._process(0.2)
		await process_frame
	rig.skeleton_updated.disconnect(measure)
	_t.check("the pilot keeps a fist on the yoke through a breath", gaps.size() >= 2 and gaps.max() < 0.003, str(gaps))


func _opening_portrait(game: Node, display: Node) -> void:
	var fox := display.stage.get_node("SableShell").find_child("AnimatedPilot", true, false) as Node3D
	var body := PilotReactions.collect_morph_meshes(fox)[0] as MeshInstance3D
	var ink := body.material_override as ShaderMaterial
	var portrait := fox.find_child("TitlePortrait", true, false) as TitlePortrait
	if not _t.check("the opening print is on the skinned head", portrait != null and portrait.active and ink != null
			and ink.get_shader_parameter("portrait") == load("res://assets/ui/rivet_dawn.svg")):
		return
	var tail := fox.find_child("TailTip", true, false) as MeshInstance3D
	var yoke := fox.get_parent().find_child("YokeRig", true, false) as MeshInstance3D
	var panel := fox.get_parent().find_child("GaugeCluster", true, false) as MeshInstance3D
	var metal := yoke.material_override as ShaderMaterial
	var cloth := tail.material_override as ShaderMaterial
	if not _t.check("ink reaches the tail and both controls", cloth != null and cloth != ink and cloth.shader == ink.shader
			and metal != null and panel.material_override == metal and metal.get_shader_parameter("control")):
		return
	var contour := ink.next_pass as ShaderMaterial
	var hem := cloth.next_pass as ShaderMaterial
	var gameplay := InkOutline.ink("pilot")
	_t.check("the title binds a heavier private contour from scarf to boots", contour != null and hem != null
		and contour.get_shader_parameter("width_px") >= 3.0 and contour.get_shader_parameter("width_px") == hem.get_shader_parameter("width_px")
		and gameplay.get_shader_parameter("width_px") == InkOutline.WIDTH_PX.pilot)
	_t.check("the outline masks the painted face instead of retracing the eyes", contour != null and hem != null and contour.shader != hem.shader
		and contour.get_shader_parameter("to_head") == ink.get_shader_parameter("to_head"))
	_t.check("fox squints and grins in the match shot", _shape(display, PilotReactions.MORPH_CHEER) > 0.9
		and _shape(display, PilotReactions.MORPH_WINCE) > 0.5)
	var reduced: bool = game.camera.reduced_motion
	game.set_reduced_motion(true)
	display.frame()
	var still: Transform3D = display.camera.transform
	display._process(1.0)
	_t.near("reduced motion holds the gaze", ink.get_shader_parameter("glance"), 0.0, 0.001)
	_t.near("reduced motion holds the reflection", metal.get_shader_parameter("lean"), 0.0, 0.001)
	_t.near("reduced motion parks the lamps", metal.get_shader_parameter("signal_light"), 0.0, 0.001)
	_t.near("reduced motion parks the light on the goggles", ink.get_shader_parameter("warmth"), 0.0, 0.001)
	_t.check("reduced motion holds a static cockpit", display.camera.transform.is_equal_approx(still) and is_equal_approx(display.camera.fov, display.COCKPIT_FOV))
	game.set_reduced_motion(false)
	display.intro_hold = true
	display._process(1.0)
	_t.near("the gaze waits for Play", ink.get_shader_parameter("glance"), 0.0, 0.001)
	_t.check("the painted fox has a matching portrait", display.deck_opening())
	display.unseal_deck(0.4)
	display.frame()
	_t.near("the eyes and goggles stay in poster coordinates through the iris", ink.get_shader_parameter("poster_match"), 1.0, 0.001)
	_t.near("the iris opens at the painted eye scale", display.camera.fov, 11.4, 0.01)
	display.unseal_deck(0.6)
	display.frame()
	_t.check("the lens widens as the iris crosses the cockpit", display.camera.fov > 14.0 and display.camera.fov < 16.0)
	display.unseal_deck(1.0)
	display.frame()
	_t.near("the lens settles before the card clears", display.camera.fov, display.COCKPIT_FOV, 0.01)
	_t.near("the settled face follows the skull", ink.get_shader_parameter("poster_match"), 0.0, 0.001)
	display.release_intro()
	for hz in [60, 90, 120]:
		portrait.advance(0.0, false, 0.0)
		for tick in hz:
			portrait.advance(1.0 / hz, true, 0.0)
		_t.near("the eyes lead toward Play at %d Hz" % hz, ink.get_shader_parameter("glance"), 1.0, 0.001)
		_t.near("the glint follows the lean at %d Hz" % hz, metal.get_shader_parameter("lean"), 1.0, 0.001)
		for tick in roundi(hz * 1.4):
			portrait.advance(1.0 / hz, true, 0.0)
		_t.near("the eyes come back at %d Hz" % hz, ink.get_shader_parameter("glance"), 0.0, 0.001)
		_t.near("the glint recedes at %d Hz" % hz, metal.get_shader_parameter("lean"), 0.0, 0.001)
		for tick in roundi(hz * 0.5):
			portrait.advance(1.0 / hz, true, 0.0)
		_t.check("the instruments and warm rim stay alive after the glance at %d Hz" % hz,
			metal.get_shader_parameter("signal_light") > 0.95 and ink.get_shader_parameter("warmth") > 0.45
			and ink.get_shader_parameter("warmth") == cloth.get_shader_parameter("warmth"))
	portrait.advance(0.0, true, 0.225)
	for finish in [ink, cloth, metal]:
		_t.near("the whole portrait fades together", finish.get_shader_parameter("coverage"), 0.5, 0.001)
	portrait.advance(0.1, true, 0.5)
	_t.check("orbit releases the print and fittings", body.material_override != ink and tail.material_override != cloth
		and panel.material_override != metal and yoke.material_override != metal)
	display._process(6.0)
	var core := display.stage.get_node("SableShell").find_child("Core", true, false) as MeshInstance3D
	var radius := core.mesh.get_aabb().size.y * core.global_basis.get_scale().y * 0.5
	var top: Vector2 = display.camera.unproject_position(core.global_position + Vector3.UP * radius)
	var bottom: Vector2 = display.camera.unproject_position(core.global_position + Vector3.DOWN * radius)
	var right: Vector2 = display.camera.unproject_position(core.global_position + display.camera.global_basis.x * radius)
	var height := float(display.viewport.size.y)
	var left: Vector2 = display.camera.unproject_position(core.global_position - display.camera.global_basis.x * radius)
	var width := float(display.viewport.size.x)
	_t.check("the rim clears the logo and leaves floor below the ball", top.y > height * 0.08 and bottom.y < height * 0.94
		and left.x > width * 0.48 and right.x < width * 0.96 and display.camera.fov < 27.0,
		"%s to %s, sides %s to %s in %s" % [top, bottom, left, right, display.viewport.size])
	display.cast_hero("runner_gunner")
	display.frame()
	_t.near("another pilot gets the same cockpit framing", display.camera.fov, display.COCKPIT_FOV, 0.01)
	_t.check("a new pilot leaves no paint on the fox", not portrait.active and body.material_override != ink
		and tail.material_override != cloth and panel.material_override != metal and yoke.material_override != metal)
	_t.near("switching seats releases the squint", _shape(display, PilotReactions.MORPH_WINCE), 0.0, 0.01)
	display.cast_hero()
	display.frame()
	game.set_reduced_motion(reduced)


func _on_deck(display: Node, shell: Node3D) -> void:
	var floor_mesh := display.stage.get_node("Barge").find_child("Hull", true, false) as MeshInstance3D
	var core := shell.find_child("Core", true, false) as MeshInstance3D
	var local_at := floor_mesh.to_local(core.global_position)
	var hit := floor_mesh.mesh.generate_triangle_mesh().intersect_ray(local_at, Vector3.DOWN)
	if not _t.check(String(shell.name) + " is over the deck", not hit.is_empty()):
		return
	var bottom: AABB = core.global_transform * core.mesh.get_aabb()
	_t.near(String(shell.name) + " rests on the deck floor", bottom.position.y, floor_mesh.to_global(hit.position).y, 0.025)


func _capture(game: Node, label: String) -> void:
	if _capture_dir == "":
		return
	for frame in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var display = game.presentation.title_stage
	_t.eq(label + " screenshot saved", root.get_texture().get_image().save_png(_capture_dir.path_join(label + ".png")), OK)
	_t.eq(label + " stage image saved", display.viewport.get_texture().get_image().save_png(_capture_dir.path_join(label + "-stage.png")), OK)
	var note := FileAccess.open(_capture_dir.path_join(label + ".json"), FileAccess.WRITE)
	if note != null:
		note.store_string(JSON.stringify({"flow": game.flow.state_name(), "preset": GraphicsPreset.current,
			"godot": Engine.get_version_info().string, "stage_camera": var_to_str(display.camera.transform),
			"fov": display.camera.fov, "pixels": var_to_str(display.viewport.size), "body_count": _bodies(root)}, "\t"))
	_t.check(label + " capture metadata saved", note != null)


func _bodies(node: Node) -> int:
	var count := 1 if node is PhysicsBody3D else 0
	for child in node.get_children():
		count += _bodies(child)
	return count


func _colliders(node: Node) -> int:
	var count := 1 if node is CollisionObject3D else 0
	for child in node.get_children():
		count += _colliders(child)
	return count
