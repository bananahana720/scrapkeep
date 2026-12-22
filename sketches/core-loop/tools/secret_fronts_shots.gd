extends SceneTree

# Batched 1600x900 Metal stills (60 m road, close, and opened) + optional 75 s real-game film
# covering World 1 (park_dam, park_flume) and Sinkhole (park_sinkhole) secret fronts.
#   MODE=after  (default) -> captures after_road, after_close, after_open for each front
#   MODE=before           -> captures before_road, before_close (old cracked_cache box) at same cameras
#   MODE=film             -> continuous hand-driven park_dam run breaking 3 secrets at speed

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
const Secrets := preload("res://src/core/secrets.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const PARK_TARGETS := [
	[1, "park_dam", ["dam_turbine_hall", "dam_shift_radio", "spillway_dam_vault", "timed_door"]],
	[2, "park_flume", ["flume_trestle_seep", "flume_crew_radio"]],
	[4, "park_sinkhole", ["sinkhole_cenote_seep", "sinkhole_caisson_radio", "dig_cenote_alcove"]],
]

var _g
var _out := ""
var _mode := "after"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = OS.get_environment("OUT_DIR")
	_mode = OS.get_environment("MODE")
	if _mode == "":
		_mode = "after"
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
	StageLocks.active = false
	seed(7)
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	await process_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	for _i in 20:
		await physics_frame
	_g.run.set_max_hp(999.0)
	_g.run.hp = 999.0
	if _g.ctx != null and _g.ctx.profile != null:
		Secrets.note_rout(_g.ctx.profile, "brindle", 300.0)
		Secrets.roll_door(_g.ctx.profile)

	if _mode == "film":
		await _run_film()
		return

	var cam := Camera3D.new()
	cam.fov = 64.0
	cam.near = 0.5
	cam.far = 2000.0
	root.add_child(cam)
	cam.current = true

	for pt: Array in PARK_TARGETS:
		var stage_n := int(pt[0])
		var wanted: Array = pt[2]
		_g.flow.enter_stage(stage_n, Vector3.ZERO, false)
		for i in 300:
			await physics_frame
			if i > 60 and _g.world != null and _g.world.activities != null:
				break
		for _i in 35:
			await physics_frame
		var acts = _g.world.activities
		for row_id in wanted:
			var site = _find_site(acts, String(row_id))
			if site == null:
				print("SF_SHOT missing %s on stage %d" % [String(row_id), stage_n])
				continue
			var fwd: Vector3 = site.global_basis.z.normalized()
			var base: Vector3 = site.global_position
			var road_pos: Vector3 = base + fwd * 60.0
			road_pos.y = float(_g.ctx.terrain.height(road_pos.x, road_pos.z)) + 8.5
			var close_pos: Vector3 = base + fwd * 14.5 + site.global_basis.x.normalized() * 2.5
			close_pos.y = maxf(float(_g.ctx.terrain.height(close_pos.x, close_pos.z)), base.y) + 4.2
			var look_at_pt := base + Vector3(0.0, 3.0, 0.0)
			await _snap(cam, "%s_after_road_60m.png" % String(row_id), road_pos, look_at_pt)
			await _snap(cam, "%s_after_close.png" % String(row_id), close_pos, look_at_pt)
			# Capture the exact before box/diamond from the same camera before breaking open.
			var restored := _swap_to_before_box(site)
			await _snap(cam, "%s_before_road_60m.png" % String(row_id), road_pos, look_at_pt)
			await _snap(cam, "%s_before_close.png" % String(row_id), close_pos, look_at_pt)
			_restore_after_front(site, restored)
			if _mode == "after":
				# Approach at speed using Intent.Scripted (L38 clean) to break the front naturally.
				var approach: Vector3 = base + fwd * 20.0
				approach.y = maxf(float(_g.ctx.terrain.height(approach.x, approach.z)), base.y) + 1.5
				_g.player.reset_to(approach)
				for _t in 180:
					_g.run.hp = 999.0
					var to_front: Vector3 = base - _g.player.shown_position()
					_g.camera.yaw = atan2(-to_front.x, -to_front.z)
					_g.player.source.hold = {"move": Vector2(0.0, 1.0), "boost_held": true}
					await physics_frame
					if site.done:
						break
				_g.player.source.hold = {}
				for _t in 35:
					_g.run.hp = 999.0
					await physics_frame
				await _snap(cam, "%s_after_open.png" % String(row_id), close_pos, look_at_pt)

	cam.queue_free()
	quit(0)


func _run_film() -> void:
	_g.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 300:
		await physics_frame
		if i > 60 and _g.world != null and _g.world.activities != null:
			break
	for _i in 35:
		await physics_frame
	var acts = _g.world.activities
	var targets := ["dam_turbine_hall", "dam_shift_radio", "spillway_dam_vault"]
	var dt := 1.0 / maxf(float(Engine.physics_ticks_per_second), 30.0)
	var idx := 0
	var opened := 0
	for step in 5200:
		_g.run.hp = 999.0
		if idx >= targets.size():
			break
		var site = _find_site(acts, targets[idx])
		if site == null:
			idx += 1
			continue
		var pos: Vector3 = _g.player.shown_position()
		var sp: float = _g.player.state.velocity.length()
		var fwd: Vector3 = site.global_basis.z.normalized()
		var dest: Vector3 = site.global_position if site.done else site.global_position + fwd * 8.0
		var to := dest - pos
		var want_yaw := atan2(-to.x, -to.z)
		_g.camera.yaw = rotate_toward(_g.camera.yaw, want_yaw, deg_to_rad(200.0) * dt)
		var hold := {"move": Vector2(0.0, 1.0)}
		if sp < 26.0:
			hold["boost_held"] = true
		_g.player.source.hold = hold
		if site.done:
			opened += 1
			print("SF_FILM opened %s step=%d t=%.2fs v=%.1f" % [targets[idx], step, step * dt, sp])
			for _k in 45:
				await physics_frame
			idx += 1
			continue
		if Vector2(pos.x - site.global_position.x, pos.z - site.global_position.z).length() < 16.0:
			dest = site.global_position - fwd * 4.0
			var to_in := dest - pos
			_g.camera.yaw = rotate_toward(_g.camera.yaw, atan2(-to_in.x, -to_in.z), deg_to_rad(260.0) * dt)
		await physics_frame
	_g.player.source.hold = {}
	for _i in 60:
		await physics_frame
	print("SF_FILM_DONE opened=%d/%d" % [opened, targets.size()])
	quit(0 if opened >= 1 else 1)


func _snap(cam: Camera3D, file_name: String, pos: Vector3, look_pt: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look_pt, Vector3.UP)
	for _f in 5:
		if _g != null and _g.run != null:
			_g.run.hp = 999.0
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	if img != null:
		var path := "%s/%s" % [_out, file_name]
		img.save_png(path)
		print("saved %s" % path)


func _swap_to_before_box(site: Node3D) -> Array[Node]:
	var hidden: Array[Node] = []
	for cname in ["FrontWall", "FrontBackWall", "FrontRing", "FrontBoardMount"]:
		var n := site.get_node_or_null(cname)
		if n != null and n is Node3D and (n as Node3D).visible:
			(n as Node3D).visible = false
			hidden.append(n)
	var holder := Node3D.new()
	holder.name = "BeforeBoxPreview"
	site.add_child(holder)
	var shell := CrackedCache.model_part("CacheShell", holder)
	var panel := CrackedCache.model_part("CacheWall", holder)
	if shell != null:
		var tall := 9.0
		var rise := tall / (CrackedCache.HEIGHT + CrackedCache.SINK)
		var deep := 8.0 / (CrackedCache.HALF_D * 2.0 + 0.5)
		var front := CrackedCache.HALF_D + 0.5
		shell.transform = Transform3D(Basis.from_scale(Vector3(1.0, rise, deep)),
			Vector3(0.0, 6.0 - CrackedCache.HEIGHT * rise, -front * deep)) * shell.transform
	if panel != null:
		var rise_p := 9.0 / (CrackedCache.HEIGHT + CrackedCache.SINK)
		panel.transform = Transform3D(Basis.from_scale(Vector3(1.0, rise_p, 1.0)) * panel.basis, Vector3(0.0, 1.5, 0.0))
	if site.view != null:
		site.view.visible = true
		if site.view.ring != null:
			site.view.ring.visible = true
		site.view.mount_signal(Vector3(0.0, 3.0, 1.75), 1.36)
	return hidden


func _restore_after_front(site: Node3D, hidden: Array[Node]) -> void:
	var holder := site.get_node_or_null("BeforeBoxPreview")
	if holder != null:
		holder.queue_free()
	if site.view != null:
		site.view.visible = false
		if site.view.ring != null:
			site.view.ring.visible = false
	for n in hidden:
		if is_instance_valid(n) and n is Node3D:
			(n as Node3D).visible = true


func _find_site(acts, row_id: String):
	for s in acts.sites:
		if is_instance_valid(s) and String(s.row_id) == row_id:
			return s
	return null
