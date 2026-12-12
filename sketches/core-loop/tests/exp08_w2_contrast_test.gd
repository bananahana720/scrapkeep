extends SceneTree

const ExperimentFiles := preload("res://tests/support/experiment_files.gd")

const T := preload("res://tests/support/t.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const Palette := preload("res://src/core/palette.gd")
const Bars := preload("res://src/core/defence_bars.gd")
const Game := preload("res://src/game.gd")

const HAZARD_MIN_DE := 25.0
const W2_DISTRICTS := {
	"pit": ["pit_moab_rim", "pit_copper_benches", "pit_headframe_collar"],
	"sinkhole": ["sinkhole_malpais_tube", "sinkhole_cenote_room", "sinkhole_caisson_gallery"],
}

var _t := T.new("exp08_w2_contrast_test")
var _capture := false
var _last_frame_ms := 0.0
var _frame_history: Array = []
var _recording_frames := false


func _process(delta: float) -> bool:
	_last_frame_ms = delta * 1000.0
	if _recording_frames:
		_frame_history.append(snappedf(_last_frame_ms, 0.01))
	return false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--capture":
			_capture = true
	_run.call_deferred()


func _run() -> void:
	_check_w2_specs()
	if _capture and DisplayServer.get_name() != "headless":
		await _run_vulkan_capture()
	else:
		_t.check("headless W2 BakeWarm kits and rigs populated",
			BakeWarm.WORLD_KITS.has(2) and BakeWarm.WORLD_KITS[2].size() >= 16 and BakeWarm.WORLD_RIGS[2].size() >= 20)
	WorldLook.reset_for_tests()
	quit(_t.verdict())


func _check_w2_specs() -> void:
	var base := WorldLook.stage_look(3, 2, "park_pit")
	var var_a := WorldLook.stage_look_proto(3, 2, "park_pit", {}, "dome_rim")
	var var_b := WorldLook.stage_look_proto(3, 2, "park_pit", {}, "hdri_graded")
	_t.check("WorldLook promoted W2 hdri_graded defaults cleanly on stage_look(3, 2)",
		not base.has("w2_proto") and base.get("sky") == "hdri" and not base.get("grade", {}).is_empty())
	_t.check("Variant A uses deep-pit dome + rim fog",
		var_a.get("sky") == "dome" and float(var_a.fog.get("density", 0.0)) > float(var_b.fog.get("density", 0.0)))
	_t.check("Variant B uses toned-down HDRI + grade",
		var_b.get("sky") == "hdri" and float(var_b.get("fill", 1.0)) <= float(base.get("fill", 1.0)) and float(var_b.get("fill", 1.0)) < 0.30 and not var_b.get("grade", {}).is_empty())

	WorldLook.w2_proto_variant = "hdri_graded"
	var count_ok := 0
	for park in W2_DISTRICTS:
		for id in W2_DISTRICTS[park]:
			var graded := WorldLook.district_look(var_b, id)
			if graded.get("district") == id:
				count_ok += 1
	_t.check("all six W2 district grades apply on W2 park stage look", count_ok == 6, "%d of 6" % count_ok)

	var near_hazard := false
	for id in W2_DISTRICTS.pit + W2_DISTRICTS.sinkhole:
		var spec: Dictionary = WorldLook.W2_DISTRICT_GRADES[id]
		var cols: Array = [spec.ambient, spec.fog_tint, spec.grade.top, spec.grade.horizon, spec.grade.glow]
		for c in cols:
			if Bars.cie76(Color(c, 1.0), Palette.HAZARD) < HAZARD_MIN_DE:
				near_hazard = true
	_t.check("no W2 district colour sits within %.0f CIE76 of HAZARD" % HAZARD_MIN_DE, not near_hazard)

	var max_de := 0.0
	for park in W2_DISTRICTS:
		var ids: Array = W2_DISTRICTS[park]
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				var g1 := WorldLook.district_look(var_b, ids[i])
				var g2 := WorldLook.district_look(var_b, ids[j])
				var de := Bars.cie76(g1.ambient, g2.ambient) + Bars.cie76(g1.fog_tint, g2.fog_tint)
				max_de = maxf(max_de, de)
	_t.check("W2 districts provide distinct mood separation", max_de >= 8.0, "max_de=%.1f" % max_de)
	WorldLook.w2_proto_variant = ""


func _run_vulkan_capture() -> void:
	var dir := ExperimentFiles.directory("EXP-08")
	if not _t.check("prepare district capture folder", DirAccess.make_dir_recursive_absolute(dir.path_join("renders")) == OK, dir):
		return
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	for _i in 4:
		await process_frame

	var render_metrics := {}
	var variants := [
		{"id": "baseline", "proto": ""},
		{"id": "variant_a_dome_rim", "proto": "dome_rim"},
		{"id": "variant_b_hdri_graded", "proto": "hdri_graded"},
	]
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 350.0
	root.add_child(cam)

	for v in variants:
		WorldLook.w2_proto_variant = String(v["proto"])
		game.flow.enter_stage(3, Vector3.ZERO, false)
		for _i in 6:
			await process_frame
		if game.presentation != null and game.presentation.has_method("hide_ui"):
			game.presentation.hide_ui()
		var bake_node: Node = game.ctx.root.get_node_or_null("BakeWarm")
		var warm_frames := 0
		var max_warm_ms := 0.0
		while bake_node != null and not bake_node.is_warmed() and warm_frames < 180:
			await process_frame
			max_warm_ms = maxf(max_warm_ms, _last_frame_ms)
			warm_frames += 1
		for _i in 6:
			await process_frame

		var origin: Vector3 = game.player.shown_position() if game.player != null else Vector3.ZERO
		var beacon_at: Vector3 = game.world.terrain.beacon_point(3) if game.world != null and game.world.terrain != null else origin + Vector3(0.0, 0.0, -50.0)
		var flat_to := Vector3(beacon_at.x - origin.x, 0.0, beacon_at.z - origin.z)
		var fwd := flat_to.normalized() if flat_to.length() > 1.0 else Vector3(0.0, 0.0, -1.0)
		var right := fwd.cross(Vector3.UP).normalized()
		var near_at := origin + fwd * 12.0
		var far_at := origin + fwd * 36.0
		var h_near: float = game.world.terrain.height(near_at.x, near_at.z) if game.world != null and game.world.terrain != null else near_at.y
		var h_far: float = game.world.terrain.height(far_at.x, far_at.z) if game.world != null and game.world.terrain != null else far_at.y
		near_at.y = h_near
		far_at.y = h_far
		var spawn_positions := [
			near_at - right * 3.8,
			near_at,
			near_at + right * 3.8,
			far_at - right * 4.5,
			far_at + right * 4.5,
		]
		var kinds := ["drill_crew", "pit_jaw", "prop_crew", "burrower", "lamp_swarm"]

		var cam_near := Transform3D(Basis.IDENTITY, near_at - fwd * 11.0 + Vector3(0.0, 4.2, 0.0)).looking_at(near_at + Vector3(0.0, 1.4, 0.0), Vector3.UP)
		var cam_far := Transform3D(Basis.IDENTITY, far_at - fwd * 26.0 + Vector3(0.0, 8.5, 0.0)).looking_at(far_at + Vector3(0.0, 1.5, 0.0), Vector3.UP)
		cam.make_current()

		cam.global_transform = cam_near
		for _i in 3:
			await process_frame
		var near_bg_img := root.get_texture().get_image()
		cam.global_transform = cam_far
		for _i in 3:
			await process_frame
		var far_bg_img := root.get_texture().get_image()
		# Flush synchronous get_image() GPU readback before measuring enemy spawn frame cost.
		for _i in 6:
			await process_frame

		_frame_history.clear()
		_recording_frames = true
		var spawned := []
		for i in kinds.size():
			var pos: Vector3 = spawn_positions[i]
			if game.world != null and game.world.terrain != null and game.world.terrain.has_method("height"):
				pos.y = game.world.terrain.height(pos.x, pos.z) + 0.5
			var e: Node3D = game.combat.spawn_enemy(kinds[i], pos)
			if e != null:
				e.set_physics_process(false)
				spawned.append(e)
		await process_frame
		var spawn_frame_ms := _last_frame_ms
		var post_spawn_max_ms := 0.0
		var max_gpu_ms := 0.0
		var max_cpu_ms := 0.0
		for _i in 10:
			await process_frame
			var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(vp)
			var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(vp)
			if _i >= 2:
				post_spawn_max_ms = maxf(post_spawn_max_ms, _last_frame_ms)
				max_gpu_ms = maxf(max_gpu_ms, gpu_ms)
				max_cpu_ms = maxf(max_cpu_ms, cpu_ms)
		_recording_frames = false
		print("EXP-08 %s spawn_ms=%.2f post_max=%.2f gpu_max=%.2f cpu_max=%.2f frames=%s" % [
			v["id"], spawn_frame_ms, post_spawn_max_ms, max_gpu_ms, max_cpu_ms, str(_frame_history)])

		cam.global_transform = cam_near
		for _i in 3:
			await process_frame
		var near_img := root.get_texture().get_image()
		var near_path := "%s/renders/%s_near.png" % [dir, v["id"]]
		_t.check("save near view", near_img.save_png(near_path) == OK, near_path)

		cam.global_transform = cam_far
		for _i in 3:
			await process_frame
		var far_img := root.get_texture().get_image()
		var far_path := "%s/renders/%s_far.png" % [dir, v["id"]]
		_t.check("save far view", far_img.save_png(far_path) == OK, far_path)

		for e in spawned:
			if is_instance_valid(e):
				e.queue_free()
		await process_frame

		render_metrics[v["id"]] = {
			"warm_frames": warm_frames,
			"max_warm_ms": snappedf(max_warm_ms, 0.01),
			"spawn_frame_ms": snappedf(spawn_frame_ms, 0.01),
			"post_spawn_max_ms": snappedf(post_spawn_max_ms, 0.01),
			"gpu_max_ms": snappedf(max_gpu_ms, 0.01),
			"cpu_max_ms": snappedf(max_cpu_ms, 0.01),
			"frame_history_ms": _frame_history.duplicate(),
			"near_png": near_path,
			"far_png": far_path,
			"near_silhouette": _silhouette_stats(near_bg_img, near_img),
			"far_silhouette": _silhouette_stats(far_bg_img, far_img),
		}
		_t.check("%s post-BakeWarm W2 enemy frame <= 33.0 ms" % v["id"],
			post_spawn_max_ms <= 33.0,
			"post_spawn_max_ms=%.2f spawn_ms=%.2f" % [post_spawn_max_ms, spawn_frame_ms])

	cam.free()
	game.free()
	await process_frame
	_t.check("write district metrics", ExperimentFiles.write(dir.path_join("render_metrics.json"),
		JSON.stringify(render_metrics, "\t")), dir)


static func _luma709(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


static func _silhouette_stats(bg: Image, fg: Image) -> Dictionary:
	var w := fg.get_width()
	var h := fg.get_height()
	var bg_sum := 0.0
	var fg_sum := 0.0
	var diff_pixels := 0
	var max_delta := 0.0
	var sum_delta := 0.0
	var total := 0
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var c_bg := bg.get_pixel(x, y)
			var c_fg := fg.get_pixel(x, y)
			var l_bg := _luma709(c_bg)
			var l_fg := _luma709(c_fg)
			var rgb_diff := absf(c_fg.r - c_bg.r) + absf(c_fg.g - c_bg.g) + absf(c_fg.b - c_bg.b)
			total += 1
			if rgb_diff > 0.08:
				diff_pixels += 1
				bg_sum += l_bg
				fg_sum += l_fg
				var d := absf(l_fg - l_bg)
				sum_delta += d
				max_delta = maxf(max_delta, d)
	if diff_pixels == 0:
		return {"silhouette_pixels": 0, "mean_luma_delta": 0.0, "michelson_contrast": 0.0}
	var mean_bg := bg_sum / float(diff_pixels)
	var mean_fg := fg_sum / float(diff_pixels)
	var michelson := absf(mean_fg - mean_bg) / maxf(mean_fg + mean_bg, 0.02)
	return {
		"silhouette_pixels": diff_pixels,
		"silhouette_share": snappedf(float(diff_pixels) / float(maxi(1, total)), 0.0001),
		"mean_bg_luma": snappedf(mean_bg, 0.0001),
		"mean_fg_luma": snappedf(mean_fg, 0.0001),
		"mean_luma_delta": snappedf(sum_delta / float(diff_pixels), 0.0001),
		"max_luma_delta": snappedf(max_delta, 0.0001),
		"michelson_contrast": snappedf(michelson, 0.0001),
	}
