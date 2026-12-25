# smoke: solo timeout=480s fixed-fps=120
extends SceneTree

# The Lamp Warden falls in one go: from the last blow until he lies still no drawn part of him jumps, neither where his clip
# stops nor where a cell tears off nor where he touches the floor and gives way. Measured at the corners of each part, from
# picture to picture, at 120 and at 60 a second, with the ball on each of four sides of him at the last blow.
# PLANT --plant-jumps -> [60 a second, from 0: no part of him jumps on his way down]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

# His crown comes down at up to 65 metres a second. A part quicker than this has jumped.
const FASTEST := 80.0
const SIDES := 4
const BALL_OFF_M := 14.0
const WATCHED_S := 3.0

var t := T.new("warden_fall_steps_test")
var _corners := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StageLocks.active = false
	for hz: int in [120, 60]:
		# The engine's step is fixed at 1/120 s: twice the pace gives the steps of 60 pictures a second.
		Engine.time_scale = 120.0 / hz
		for side in SIDES:
			await _fall("%d a second, from %d" % [hz, 360 * side / SIDES], 1.0 / hz, TAU * side / SIDES)
	Engine.time_scale = 1.0
	quit(t.verdict())


func _fall(label: String, dt: float, from: float) -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 9:
		await physics_frame
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 9:
		await physics_frame
	game.run.set_max_hp(99999.0)
	game.flow.wake_warden()
	var w = game.flow.warden
	for i in 900:
		if w.mount_driver.caisson != null:
			break
		await physics_frame
	var off := Vector3.BACK.rotated(Vector3.UP, from) * BALL_OFF_M
	var centre: Vector3 = w.mount_driver.caisson.centre
	game.player.reset_to(game.ctx.terrain.drop_point(centre.x + off.x, centre.z + off.z, 1.4), Vector3.ZERO)
	for i in 60:
		await physics_frame
	var rec: Dictionary = game.presentation.hero_assets.warden_of(w)
	w.hp = 0.0
	w.take_damage(0.0)
	var last := {}
	var most := 0.0
	var who := ""
	var landed := false
	var pictures := 0
	while is_instance_valid(rec.body) and float(rec.get("lain", 0.0)) < WATCHED_S and pictures < 2000:
		await process_frame
		if not rec.has("lain"):
			continue
		pictures += 1
		if T.plant_active("--plant-jumps") and rec.lain > 0.7 and rec.lain < 0.7 + dt * 1.5:
			var bone: int = rec.skeleton.find_bone("Cell9")
			rec.skeleton.set_bone_pose_position(bone, rec.skeleton.get_bone_pose_position(bone) + Vector3.UP * 4.0)
		var now := _where(rec.body)
		landed = rec.wreck.landed
		for part: String in now:
			if not last.has(part):
				continue
			for i in now[part].size():
				var step: float = now[part][i].distance_to(last[part][i])
				if step > most:
					most = step
					who = "%s at %.3f s" % [part, rec.lain]
		last = now
	print("FALL %s: %d pictures, %d parts, largest step %.2f m (%s)" % [label, pictures, last.size(), most, who])
	t.check(label + ": he fell and lies", landed and last.size() > 60 and pictures > 100, "%d parts" % last.size())
	t.check(label + ": no part of him jumps on his way down", most < FASTEST * dt, "%.2f m in one picture, %s" % [most, who])
	game.free()
	_corners.clear()
	await physics_frame


# Where the outermost points of each visible part are.
func _where(body: Node3D) -> Dictionary:
	var out := {}
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if not view.is_visible_in_tree() or view.mesh == null:
			continue
		var skel := view.get_node_or_null(view.skeleton) as Skeleton3D if view.skin != null else null
		if skel == null:
			var box := view.get_aabb()
			out[String(view.get_path())] = range(8).map(func(i: int) -> Vector3: return view.global_transform * box.get_endpoint(i))
			continue
		var each := _corners_of(view)
		for bind: int in each:
			var bone := view.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skel.find_bone(view.skin.get_bind_name(bind))
			var pose := skel.get_bone_global_pose(bone)
			# A piece shrunk to nothing cannot be seen.
			if pose.basis.get_scale().x < 0.05:
				continue
			var carried := skel.global_transform * pose * view.skin.get_bind_pose(bind)
			var given := view.get_blend_shape_value(0) if view.get_blend_shape_count() > 0 else 0.0
			out["%s %s %s" % [skel.get_path(), view.name, skel.get_bone_name(bone)]] = each[bind].map(func(at: Array) -> Vector3: return carried * at[0].lerp(at[1], given))
	return out


# Per bind the points that lie farthest out in six directions. They are chosen once per part, so that the dented hull is asked
# for the same points as the whole one. Each comes with where it goes once the hull has given way.
func _corners_of(view: MeshInstance3D) -> Dictionary:
	if not _corners.has(view.mesh):
		var chosen: Dictionary = _corners.get(view.name, {})
		var out := {}
		var lists := {}
		for i in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var given: PackedVector3Array = view.mesh.surface_get_blend_shape_arrays(i)[0][Mesh.ARRAY_VERTEX] if view.mesh.get_blend_shape_count() > 0 else points
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var each: int = bones.size() / points.size()
			for v in points.size():
				var most := v * each
				for k in range(1, each):
					if weights[v * each + k] > weights[most]:
						most = v * each + k
				lists.get_or_add(bones[most], []).append([points[v], given[v]])
		for bind: int in lists:
			var points: Array = lists[bind]
			if not chosen.has(bind):
				chosen[bind] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD].map(func(way: Vector3) -> int:
					var best := 0
					for v in points.size():
						if points[v][0].dot(way) > points[best][0].dot(way):
							best = v
					return best)
			out[bind] = chosen[bind].map(func(v: int) -> Array: return points[v])
		_corners[view.name] = chosen
		_corners[view.mesh] = out
	return _corners[view.mesh]
