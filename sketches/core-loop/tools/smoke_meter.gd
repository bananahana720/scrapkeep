extends SceneTree

# Launch a park save with --script res://tools/smoke_meter.gd and the usual self-play arguments.
# A black pass locates the visible core independently of its colour. The hidden pass distinguishes
# the neighbouring sky from towers, cave walls and HUD. All three frames share one frozen camera.
# The median keeps the sunlit rim from outweighing the dark body on storm skies.
const MAX_RATIO := 0.90
const Smoke := preload("res://src/presentation/smoke_column.gd")
var game
var plume: Smoke
var stage: int
var camera: Camera3D
var shot: Image
var clear: Image
var ink: Image
var samples: Array[Dictionary] = []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	change_scene_to_file("res://src/boot/boot.tscn")
	for i in 7200:
		await process_frame
		game = root.get_node_or_null("Game")
		if game != null and game.flow != null and game.flow.in_play() and not paused and game.run.stage_time > 0.60:
			stage = game.run.stage
			break
	if stage == 0 or DisplayServer.get_name() == "headless":
		push_error("Smoke meter requires a drawn park in play")
		quit(2)
		return
	await RenderingServer.frame_post_draw
	paused = true
	plume = game.ctx.terrain.geometry_root(stage).get_node_or_null("WardenSmoke")
	if plume == null:
		print("SMOKE contrast park %d lies under a roof and has no smoke" % stage)
		quit()
		return
	camera = root.get_camera_3d()
	await locate()
	if samples.size() < 2 and game.ctx.stages.world_of(stage) == 2:
		await road()
	if samples.size() < 2:
		print("SMOKE contrast FAIL park %d: no clear view of both thirds" % stage)
		shot = await picture()
		await finish(false)
		return
	var ok := report(shot, "live")
	if game.ctx.stages.world_of(stage) == 1:
		var mat: ShaderMaterial = plume.view.material_override
		var pale := mat.duplicate() as ShaderMaterial
		for key in ["shade", "light_side", "foot"]:
			pale.set_shader_parameter(key, Smoke.APPROACH[key])
		plume.view.material_override = pale
		var fault := await picture()
		plume.view.material_override = mat
		var caught := not report(fault, "planted pale")
		ok = ok and caught
	await finish(ok)


func finish(ok: bool) -> void:
	print("SMOKE end ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func picture() -> Image:
	for frame in 3:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func road() -> void:
	var terrain = game.ctx.terrain
	var park: Dictionary = terrain.map_for(stage).park
	var points := {}
	for row in park.park_rows:
		points[row.id] = Vector2(row.at[0], row.at[1])
	var previous := Vector2(park.spawn.at[0], park.spawn.at[1])
	var probe := Camera3D.new()
	probe.fov = camera.fov
	probe.far = camera.far
	root.add_child(probe)
	camera = probe
	camera.make_current()
	for route in park.routes:
		if route.id != "main":
			continue
		for id in route.via:
			var dest: Vector2 = points[id]
			var steps := ceili(previous.distance_to(dest) / 20.0)
			for step in steps:
				var at := previous.lerp(dest, float(step + 1) / steps)
				camera.global_position = Vector3(at.x, terrain.height(at.x, at.y) + 3.0, at.y)
				camera.look_at(plume.sight_point(0.5))
				plume.show_for(camera.global_position, camera.far)
				await locate()
				if samples.size() == 2:
					print("SMOKE shaft toward ", id, " eye ", camera.global_position)
					return
			previous = dest


func locate() -> void:
	samples.clear()
	plume.view.hide()
	clear = await picture()
	var mat: ShaderMaterial = plume.view.material_override
	var black := mat.duplicate() as ShaderMaterial
	for key in ["shade", "light_side", "foot"]:
		black.set_shader_parameter(key, Color.BLACK)
	black.set_shader_parameter("lightning", 0.0)
	plume.view.material_override = black
	plume.view.show()
	ink = await picture()
	plume.view.material_override = mat
	for third in [1, 2]:
		var at := plume.sight_point(third / 3.0)
		var centre := camera.unproject_position(at)
		var edge := camera.unproject_position(at + camera.global_basis.x * 100.0 * float(mat.get_shader_parameter("width")))
		var band := sample_band(Vector2i(centre.round()), ceili(centre.distance_to(edge)))
		if band.is_empty():
			return
		samples.append(band)
	shot = await picture()


func sample_band(centre: Vector2i, radius: int) -> Dictionary:
	var core := PackedVector2Array()
	var sky := PackedVector2Array()
	for y in range(centre.y - 3, centre.y + 4):
		if y < 0 or y >= clear.get_height():
			continue
		var pixels := PackedInt32Array()
		var left := clear.get_width()
		var right := -1
		for x in range(maxi(0, centre.x - radius), mini(clear.get_width(), centre.x + radius)):
			var bg := clear.get_pixel(x, y).get_luminance()
			var loss := 1.0 - ink.get_pixel(x, y).get_luminance() / maxf(bg, 0.01)
			if loss > 0.08:
				left = mini(left, x)
				right = maxi(right, x)
			if loss > 0.35:
				pixels.append(x)
		if pixels.size() < 4:
			continue
		var middle := pixels[pixels.size() >> 1]
		var behind := clear.get_pixel(middle, y).get_luminance()
		var best := 0.12
		var beside := -1
		for x in [left - 5, right + 5]:
			if x < 0 or x >= clear.get_width():
				continue
			var diff := absf(clear.get_pixel(x, y).get_luminance() - behind)
			if diff < best:
				best = diff
				beside = x
		if beside >= 0:
			sky.append(Vector2(beside, y))
			for x in pixels:
				core.append(Vector2(x, y))
	if sky.size() < 4:
		return {}
	return {"core": core, "sky": sky}


func mean_luma(image: Image, points: PackedVector2Array) -> float:
	var total := 0.0
	for point in points:
		total += image.get_pixelv(Vector2i(point)).get_luminance()
	return total / points.size()


func report(image: Image, label: String) -> bool:
	var ok := true
	for i in samples.size():
		var band := samples[i]
		var values := PackedFloat32Array()
		for point in band.core:
			values.append(image.get_pixelv(Vector2i(point)).get_luminance())
		values.sort()
		var body := 0.5 * (values[(values.size() - 1) >> 1] + values[values.size() >> 1])
		var sky := mean_luma(image, band.sky)
		var ratio := body / maxf(sky, 0.01)
		var passes := ratio <= MAX_RATIO
		ok = ok and passes
		print("SMOKE contrast %s park %d %s %d/3 median %.3f sky %.3f ratio %.3f limit %.2f" % [
			"PASS" if passes else "FAIL", stage, label, i + 1, body, sky, ratio, MAX_RATIO])
	return ok
