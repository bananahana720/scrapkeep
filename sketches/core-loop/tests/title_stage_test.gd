extends SceneTree

const Game := preload("res://src/game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const PilotGearKit := preload("res://src/presentation/pilot_gear_kit.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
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
	_t.check("the full-screen title alone renders while the park builds", root.disable_3d and not display.viewport.disable_3d)
	var bodies_before := _bodies(root)
	display.set_camp_walk(true)
	_t.check("walking in camp restores the main view", not root.disable_3d)
	root.disable_3d = true
	display.set_camp_walk(false)
	display.set_camp_walk(true)
	_t.check("the title leaves an already disabled viewport alone", root.disable_3d)
	root.disable_3d = false
	display.set_camp_walk(false)
	_t.check("returning to the menu covers the park again", root.disable_3d)
	_t.eq("switching title views preserves the loaded physics bodies", _bodies(root), bodies_before)
	_t.eq("stage has no collision objects", _colliders(display), 0)
	var built: Array = display.stage.find_children("*", "MeshInstance3D", true, false).filter(
		func(view): return view.is_visible_in_tree() and view.layers != 0 and view.mesh is PrimitiveMesh and not display.camp.is_ancestor_of(view))
	_t.eq("no guest is a stand-in shape", built.map(func(view): return String(view.name)), [])
	_check_view(display)
	_only_who_is_home(game, display)
	for pilot in ["SableShell", "RivetShell", "KestShell"]:
		var shell: Node = display.stage.get_node_or_null(pilot)
		_t.check(pilot + " has real core, pod and seated pilot", shell != null and shell.find_child("Core", true, false) != null
			and shell.find_child("Pod", true, false) != null and shell.find_child("AnimatedPilot", true, false) != null)
		_t.check(pilot + " shows the working cockpit", shell.find_child("CraftCockpitRig", true, false) != null)
		_on_ground(display, shell)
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
	display.set_process(false)
	await _check_grip(display)
	_ball_comes_home(game, display)
	display.set_process(true)
	GraphicsPreset.apply("low")
	_t.near("low holds the whole view", display.camera.fov, display.camp.fov, 0.01)
	before = display.camera.transform
	await process_frame
	await process_frame
	_t.check("low preset holds a static frame", not display.is_processing() and display.camera.transform.is_equal_approx(before))
	_t.check("low disables costly lighting", not display.camp.environment.ssao_enabled and not display.camp.environment.glow_enabled)
	_t.check("low throws no shadow of the sun", not (display.camp.get_node("Sun") as DirectionalLight3D).shadow_enabled)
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
	_t.near("Play returns to the full view", display.camera.fov, display.camp.fov, 0.01)
	_t.eq("opens class select", game.flow.state_name(), "class_select")
	_t.check("class select retains title stage", display.active and display.stage.visible and display._layer.visible)
	_t.check("pilot select still draws only the title", root.disable_3d)
	await _capture(game, "class-select")
	game.flow.choose_class(0)
	_t.check("class choice starts a run", game.flow.in_play())
	_t.check("play hides stage and backdrop", not display.active and not display.stage.visible and not display._layer.visible)
	_t.check("play disables stage render and motion", not display.is_processing() and display.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	_t.check("play draws the chase camera", not root.disable_3d)
	_t.eq("play keeps chase camera", game.camera.cam.get_instance_id(), main_camera)
	game.flow.show_title()
	_t.check("return to title restores stage", display.active and display.stage.visible and display._layer.visible)
	await _picture_gives_way(game.screens)
	for def in game.flow.classes:
		display.cast_hero(def.id)
		display.frame()
		var actor: Node3D = display.stage.get_node_or_null("HeroShell")
		for seat in display.PILOTS:
			if seat.id == def.id:
				actor = display.stage.get_node(seat.name)
		if not _t.check(def.id + " has a hero seat", actor != null):
			continue
		_on_ground(display, actor)
		var toward_camera := actor.global_position.direction_to(display.camera.global_position)
		_t.check(def.id + " faces the camera even between glances", -actor.basis.z.normalized().dot(toward_camera) >= 0.8)
		_t.check(def.id + " leaves the menu side free", display.camera.unproject_position(actor.global_position).x > display.viewport.size.x * 0.55)
	game.free()
	_t.check("closing from the menu restores the main view", not root.disable_3d)
	root.disable_3d = was_disabled
	await process_frame
	quit(_t.verdict())


# The still picture of the yard fades off the live view. A cut would let whoever stands there pop up.
func _picture_gives_way(screens: Node) -> void:
	var still := screens.find_child("DawnBackdrop", true, false) as Control
	still.show()
	screens.on_title_stage_ready()
	await process_frame
	await process_frame
	_t.check("the still picture is there while it fades", still.visible and still.modulate.a > 0.0 and still.modulate.a < 1.0, str(still.modulate.a))
	for i in 2000:
		if not still.visible:
			break
		await process_frame
	_t.check("then it is gone, ready for its next use", not still.visible and still.modulate.a == 1.0)


# On a fresh save the player's ball is the only one. Everybody freed has theirs in the yard from then on.
func _only_who_is_home(game: Node, display: Node) -> void:
	var standing := func() -> Array: return display.PILOTS.map(func(row): return String(row.name)).filter(func(label): return display.stage.get_node(label).visible)
	_t.eq("a fresh save shows one ball", standing.call(), ["SableShell"])
	game.ctx.profile.unlock_pilot("runner_gunner")
	game.flow.press_start()
	game.flow.show_title()
	_t.eq("a freed pilot stands in the yard", standing.call(), ["SableShell", "RivetShell"])
	game.ctx.profile.unlock_pilot("demolitions_caster")
	display.cast_hero()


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
		display.advance(0.2)
		await process_frame
	rig.skeleton_updated.disconnect(measure)
	_t.check("the pilot keeps a fist on the yoke through a breath", gaps.size() >= 2 and gaps.max() < 0.003, str(gaps))


# The picture, its light and its distances belong together and stand where the lens stood.
func _check_view(display: Node) -> void:
	var paint: ShaderMaterial = display.camp.get_node("Picture").material_override
	var size := (paint.get_shader_parameter("reach") as Texture2D).get_size()
	for sheet in display.camp.SHEETS:
		_t.eq(sheet + " covers the same view as the distances", (paint.get_shader_parameter(sheet) as Texture2D).get_size(), size)
	_t.eq("the card shows the same view", (load("res://assets/ui/title/card.webp") as Texture2D).get_size(), size)


func _ball_comes_home(game: Node, display: Node) -> void:
	var reduced: bool = game.camera.reduced_motion
	var hero: Node3D = display._hero
	var rest: Vector3 = display.camp.cradle().origin + Vector3.UP * display.SEAT_UP
	game.set_reduced_motion(true)
	display.intro_hold = true
	_t.check("reduced motion skips the arrival", not display.deck_opening())
	display.frame()
	var still: Transform3D = display.camera.transform
	display.advance(1.0)
	_t.check("reduced motion holds a still view", display.camera.transform.is_equal_approx(still) and hero.position.is_equal_approx(rest))
	for _tick in 6:
		display.advance(0.05)
	var rm_drivers := 0
	for pilot_name in ["SableShell", "RivetShell", "KestShell"]:
		var p_node: Node = display.stage.get_node(pilot_name).find_child("AnimatedPilot", true, false)
		if p_node != null and PilotReactions.driver_of(p_node) != null:
			rm_drivers += 1
	_t.eq("reduced motion does not recreate PilotReactions drivers", rm_drivers, 0)
	game.set_reduced_motion(false)
	display.advance(0.05)
	var live_drivers := 0
	for pilot_name in ["SableShell", "RivetShell", "KestShell"]:
		var p_node: Node = display.stage.get_node(pilot_name).find_child("AnimatedPilot", true, false)
		if p_node != null and PilotReactions.driver_of(p_node) != null:
			live_drivers += 1
	_t.eq("resuming motion restores PilotReactions drivers", live_drivers, 3)
	for hz in [60, 90, 120]:
		display.intro_hold = true
		_t.check("the cradle is empty while the card opens at %d Hz" % hz, display.deck_opening())
		display.unseal_deck(1.0)
		display.advance(1.0 / hz)
		_t.check("the ball waits out of the way at %d Hz" % hz, hero.position.distance_to(rest) > display.ARRIVE_M * 0.9)
		display.release_intro()
		var last := hero.position
		var longest := 0.0
		for tick in ceili(hz * display.ARRIVE_S) + 2:
			display.advance(1.0 / hz)
			longest = maxf(longest, hero.position.distance_to(last) * hz)
			last = hero.position
		_t.check("the ball rolls home without a jump at %d Hz" % hz, longest > 4.0 and longest < 18.0, "%.1f m/s" % longest)
		_t.check("and rests in its cradle at %d Hz" % hz, hero.position.distance_to(rest) < 0.02, str(hero.position - rest))
	var core := hero.find_child("Core", true, false) as MeshInstance3D
	var radius := core.mesh.get_aabb().size.y * core.global_basis.get_scale().y * 0.5
	var top: Vector2 = display.camera.unproject_position(core.global_position + Vector3.UP * radius)
	var bottom: Vector2 = display.camera.unproject_position(core.global_position + Vector3.DOWN * radius)
	var right: Vector2 = display.camera.unproject_position(core.global_position + display.camera.global_basis.x * radius)
	var left: Vector2 = display.camera.unproject_position(core.global_position - display.camera.global_basis.x * radius)
	var pixels := Vector2(display.viewport.size)
	_t.check("the whole ball stands large beside the menu", top.y > 0 and bottom.y < pixels.y and bottom.y - top.y > pixels.y * 0.3
		and left.x > pixels.x * 0.5 and right.x < pixels.x, "%s to %s in %s" % [top, bottom, pixels])
	game.set_reduced_motion(reduced)


# The ground in the picture lies under every ball: it was rendered from the Camp these places come from.
func _on_ground(display: Node, shell: Node3D) -> void:
	var camp = display.camp
	var reach: Image = (camp.get_node("Picture").material_override.get_shader_parameter("reach") as Texture2D).get_image()
	var foot: Vector3 = shell.position + Vector3.DOWN * display.SEAT_UP
	var seen: Vector3 = camp.lens.affine_inverse() * foot
	var at: Vector2 = Vector2(seen.x, -seen.y) / -seen.z / camp.half_view * 0.5 + Vector2(0.5, 0.5)
	if not _t.check(String(shell.name) + " stands in the picture", Rect2(0, 0, 1, 1).has_point(at), str(at)):
		return
	# Something nearer, like the table, may hide the foot itself: then the ground shows beside it at the same height.
	var wide: float = 1.5 * camp.BALL_R / -seen.z / camp.half_view.x * 0.5
	var far := INF
	for k in range(-10, 11):
		var pack := reach.get_pixelv(Vector2i(Vector2(clampf(at.x + wide * k / 10.0, 0.0, 0.999), at.y) * Vector2(reach.get_size())))
		var there := pow(2.0, (pack.r * 255.0 + pack.g) / 255.0 * 13.0) - 1.0
		if k == 0:
			_t.check(String(shell.name) + " has nothing but ground behind its foot", there < seen.length() * 1.06 + 0.6, "%.1f" % there)
		if absf(there - seen.length()) < absf(far - seen.length()):
			far = there
	_t.near(String(shell.name) + " rests on the ground in the picture", far, seen.length(), 0.6 + seen.length() * 0.06)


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
