extends SceneTree

const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ClassPreview := preload("res://src/ui/class_preview.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const TitleIntroPlayer := preload("res://src/presentation/title_intro_player.gd")
const TitleStage := preload("res://src/presentation/title_stage.gd")
const BuildRead := preload("res://src/ui/build_read.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const ALL_SEVEN_PILOTS := [
	"pylon_engineer",
	"runner_gunner",
	"demolitions_caster",
	"tarn",
	"tally",
	"line_splicer",
	"remembered_cannon",
]

var _t := T.new("tom4_title_pilot_select_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	ClassPreview.reset_for_tests()
	_check_patch_preview()
	_check_tarn_distinct_preview()
	_check_no_raw_primitive_bay_props()
	_check_title_intros_seven_pilots()
	_check_fallbacks_and_build_read()
	await _check_live_stage_and_capture()
	ClassPreview.reset_for_tests()
	quit(_t.verdict())


func _patch_def(id := "line_splicer") -> Resource:
	return ClassDef.make({
		"id": id,
		"display_name": "Patch",
		"role": "Salvage line-splicer",
		"species": "possum",
		"color": Palette.TURQUOISE,
	})


func _find_primitive_meshes(node: Node) -> Array[String]:
	var found: Array[String] = []
	if node == null:
		return found
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh is PrimitiveMesh:
				found.append("%s:%s" % [mi.name, mi.mesh.get_class()])
		for child in cur.get_children():
			stack.append(child)
	return found


func _check_patch_preview() -> void:
	_t.check("REST includes line_splicer and patch", ClassPreview.REST.has("line_splicer") and ClassPreview.REST.has("patch"))
	for id in ["line_splicer", "patch"]:
		var preview := ClassPreview.new(_patch_def(id))
		_t.check("%s builds shell node" % id, preview.ball != null)
		var pod: Node3D = preview._pod
		var pilot := pod.get_node_or_null("AnimatedPilot") if pod != null else null
		_t.eq("%s seats Patch animated pilot" % id, pilot.scene_file_path if pilot != null else "", HeroAssets.HIDDEN_PILOTS["line_splicer"])
		var required := ["splice_post0", "splice_post1", "cable0", "cable1", "junction", "cut_ring", "spark0", "spark1", "spark2"]
		var missing := required.filter(func(k): return not preview._props.has(k))
		_t.eq("%s has salvage cable-splicer props" % id, missing, [])
		preview._pose(0.15)
		var pos_early: Vector3 = preview.ball.position
		var cable0_early: bool = preview._props["cable0"].visible
		preview._pose(0.36)
		var spark_mid: bool = preview._props["spark0"].visible and preview._props["cut_ring"].visible
		preview._pose(0.62)
		var pos_late: Vector3 = preview.ball.position
		var cable1_late: bool = preview._props["cable1"].visible
		_t.check("%s animates splice trajectory and live cables" % id,
			cable0_early and spark_mid and cable1_late and pos_early.distance_to(pos_late) > 1.5,
			"early=%s late=%s cable0=%s spark=%s cable1=%s" % [pos_early, pos_late, cable0_early, spark_mid, cable1_late])
		_t.eq("%s preview has zero PrimitiveMesh props" % id, _find_primitive_meshes(preview._viewport), [])
		preview.free()

	# Planted missing-pilot trap: unknown pilot id must produce a blank bay that fails populated checks.
	var trap_preview := ClassPreview.new(ClassDef.make({"id": "__missing_pilot_trap__", "color": Palette.SAND}))
	_t.check("planted missing-pilot trap produces blank bay", trap_preview.ball == null and trap_preview._props.is_empty())
	trap_preview.free()


func _check_tarn_distinct_preview() -> void:
	var tarn := ClassPreview.new(ClassDef.by_id("tarn"))
	var rivet := ClassPreview.new(ClassDef.by_id("runner_gunner"))
	var tarn_keys := ["brawl_target", "scrap0", "scrap1", "claw_line", "claw_head", "clamp_ring", "slash0", "slash1", "rend_slam"]
	var missing := tarn_keys.filter(func(k): return not tarn._props.has(k))
	_t.eq("Tarn has claw-brawl props", missing, [])
	_t.check("Tarn does not inherit Rivet bolt/chevron props", not tarn._props.has("bolt0") and not tarn._props.has("chevron0"))
	tarn._pose(0.16)
	var claw_cast: bool = tarn._props["claw_line"].visible and tarn._props["claw_head"].visible
	tarn._pose(0.50)
	var slash_active: bool = tarn._props["slash0"].visible and tarn._props["clamp_ring"].visible
	var tarn_pos_mid: Vector3 = tarn.ball.position
	rivet._pose(0.50)
	var rivet_pos_mid: Vector3 = rivet.ball.position
	tarn._pose(0.82)
	var slam_active: bool = tarn._props["rend_slam"].visible
	_t.check("Tarn claw-brawl choreography fires claw, slash, and slam distinct from Rivet",
		claw_cast and slash_active and slam_active and tarn_pos_mid.distance_to(rivet_pos_mid) > 1.0,
		"claw=%s slash=%s slam=%s tarn=%s rivet=%s" % [claw_cast, slash_active, slam_active, tarn_pos_mid, rivet_pos_mid])
	tarn.free()
	rivet.free()


func _check_no_raw_primitive_bay_props() -> void:
	for def in ClassDef.all():
		var preview := ClassPreview.new(def)
		_t.eq("%s bay has zero PrimitiveMesh" % def.id, _find_primitive_meshes(preview._viewport), [])
		preview.free()

	# Planted greybox trap: raw BoxMesh and SphereMesh must be caught by our PrimitiveMesh detector.
	var trap_root := Node3D.new()
	var trap_box := MeshInstance3D.new()
	trap_box.name = "PlantedGreybox"
	trap_box.mesh = BoxMesh.new()
	trap_root.add_child(trap_box)
	var trap_sphere := MeshInstance3D.new()
	trap_sphere.name = "PlantedSphere"
	trap_sphere.mesh = SphereMesh.new()
	trap_root.add_child(trap_sphere)
	_t.eq("planted greybox trap catches raw primitives", _find_primitive_meshes(trap_root).size(), 2)
	trap_root.free()


func _missing_pilot_intros(rows: Array) -> Array[String]:
	var covered := {}
	for r in rows:
		if String(r.get("kind", "")) == "pilot":
			covered[String(r.get("pilot", ""))] = true
	var missing: Array[String] = []
	for pilot in ALL_SEVEN_PILOTS:
		if not covered.has(pilot):
			missing.append(pilot)
	return missing


func _check_title_intros_seven_pilots() -> void:
	_t.eq("TitleIntros covers all 7/7 pilots", _missing_pilot_intros(TitleIntros.ROWS), [])
	var patch_row := TitleIntros.row("patch")
	_t.check("Patch row exists with valid card, lines, sfx, and pointer",
		not patch_row.is_empty()
		and String(patch_row.get("pilot", "")) == "line_splicer"
		and patch_row.card.size() == 8
		and patch_row.lines.size() == 3
		and patch_row.sfx.size() == 3
		and TitleIntros.pointer_line("patch") == "this is Patch.")
	var length := TitleIntros.length_seconds("patch")
	_t.check("Patch intro length is 30 to 45 s (%.1f)" % length, length >= 30.0 and length <= 45.0)
	var rollcall_ids: Array[String] = []
	for entry in TitleIntroPlayer.ROLLCALL:
		rollcall_ids.append(String(entry[0]))
	_t.check("ROLLCALL expanded cleanly with Tally and Patch",
		rollcall_ids.size() >= 5 and rollcall_ids.has("tally") and rollcall_ids.has("line_splicer"),
		str(rollcall_ids))

	# Planted missing-pilot intro trap: dropping patch must be detected.
	var without_patch := TitleIntros.ROWS.filter(func(r): return String(r.get("id", "")) != "patch")
	_t.eq("planted missing-pilot intro trap catches missing line_splicer", _missing_pilot_intros(without_patch), ["line_splicer"])


func _check_fallbacks_and_build_read() -> void:
	var intro_silhouette := TitleIntroPlayer._craft_fallback_silhouette()
	_t.check("TitleIntroPlayer fallback is crafted ArrayMesh", intro_silhouette is ArrayMesh and intro_silhouette.get_surface_count() > 0)
	var stage_silhouette := TitleStage._craft_shell_fallback()
	_t.check("TitleStage fallback is crafted ArrayMesh", stage_silhouette is ArrayMesh and stage_silhouette.get_surface_count() > 0)

	var br := BuildRead.new()
	br._stand_in(true)
	_t.eq("BuildRead inspection core has zero PrimitiveMesh", _find_primitive_meshes(br._pivot), [])
	_t.check("BuildRead inspection core is crafted ArrayMesh", br._ball != null and br._ball.mesh is ArrayMesh and br._ball.mesh.get_surface_count() > 0)
	br.reduced_motion = true
	var yaw_before: float = br._pivot.rotation.y
	br._process(0.5)
	_t.check("BuildRead respects reduced_motion", is_equal_approx(br._pivot.rotation.y, yaw_before))
	br.free()


func _check_live_stage_and_capture() -> void:
	var capture := OS.get_environment("TOM4_CAPTURE_DIR")
	var size_env := OS.get_environment("TOM4_SIZE")
	if capture != "" and DisplayServer.get_name() != "headless":
		if size_env == "720p":
			root.size = Vector2i(1280, 720)
		else:
			root.size = Vector2i(1920, 1080)
		DirAccess.make_dir_recursive_absolute(capture)

	var game := Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	await process_frame
	await physics_frame

	var display = game.presentation.title_stage
	_t.check("TitleStage plays Patch intro", display.play_intro("patch"))
	var player = display.intro
	var set_root: Node3D = display.stage.get_node_or_null("IntroSet")
	var subject: Node3D = set_root.get_node_or_null("Subject") if set_root != null else null
	_t.check("Patch intro loads crafted shell with zero PrimitiveMesh",
		subject != null and _find_primitive_meshes(subject).is_empty())
	var shots: Array = TitleIntros.shots("patch")
	var at := 0.0
	var antics_ok := false
	for shot in shots:
		if String(shot.kind) == "antics":
			player.advance(at + 0.2 - player.clock)
			await process_frame
			var caption: Node = player.get_node_or_null("TitleIntro/IntroOverlay/Caption")
			var sfx: Node = player.get_node_or_null("TitleIntro/IntroOverlay/Sfx")
			antics_ok = caption != null and sfx != null
			break
		at += float(shot.bars) * TitleIntros.BAR
	_t.check("Patch intro antics shot renders non-empty caption and sfx", antics_ok)
	player.skip()
	await process_frame

	if capture != "" and DisplayServer.get_name() != "headless":
		var tag := size_env if size_env != "" else "1080p"
		for _f in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture.path_join("title_%s.png" % tag))

		# Capture Patch and Tarn Pilot Select preview bays directly on stage
		var bay_host := Control.new()
		bay_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var bg := ColorRect.new()
		bg.color = Color("161a22")
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bay_host.add_child(bg)
		var hbox := HBoxContainer.new()
		hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hbox.add_theme_constant_override("separation", 24)
		bay_host.add_child(hbox)
		var half := Vector2(float(root.size.x) * 0.48, float(root.size.y) * 0.92)
		var patch_bay := ClassPreview.new(_patch_def("line_splicer"), half)
		patch_bay.open = 1.0
		patch_bay._pose(0.36)
		patch_bay._frame(1.0)
		var tarn_bay := ClassPreview.new(ClassDef.by_id("tarn"), half)
		tarn_bay.open = 1.0
		tarn_bay._pose(0.50)
		tarn_bay._frame(1.0)
		hbox.add_child(patch_bay)
		hbox.add_child(tarn_bay)
		var layer := CanvasLayer.new()
		layer.layer = 20
		layer.add_child(bay_host)
		root.add_child(layer)
		for _f in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture.path_join("patch_tarn_preview_%s.png" % tag))
		layer.queue_free()
		await process_frame

		# Also capture standard Pilot Select screen
		game.flow.press_start()
		for _f in 16:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture.path_join("pilot_select_%s.png" % tag))

	game.free()
	await process_frame
