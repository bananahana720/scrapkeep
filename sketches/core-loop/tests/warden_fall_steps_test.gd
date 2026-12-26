# smoke: solo timeout=300s fixed-fps=120
extends SceneTree

# The Lamp Warden falls in one go: from the last blow until he lies still no drawn part of him jumps, neither where his clip
# stops nor where a cell tears off. Measured at the corners of each part, from picture to picture, at 120 and at 60 a second.
# PLANT --plant-jumps -> [60 a second: no part of him jumps on his way down]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

# His crown comes down at up to 65 metres a second. A part quicker than this has jumped.
const FASTEST := 80.0
# At the first touch the hull gives way at once, by no more than this.
const GIVES_M := 1.6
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
		await _fall("%d a second" % hz, 1.0 / hz)
	Engine.time_scale = 1.0
	quit(t.verdict())


func _fall(label: String, dt: float) -> void:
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
	for i in 60:
		await physics_frame
	var rec: Dictionary = game.presentation.hero_assets.warden_of(w)
	w.hp = 0.0
	w.take_damage(0.0)
	var last := {}
	var most := 0.0
	var gave := 0.0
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
		var touches: bool = rec.wreck.landed and not landed
		landed = rec.wreck.landed
		for part: String in now:
			if not last.has(part):
				continue
			for i in now[part].size():
				var step: float = now[part][i].distance_to(last[part][i])
				if touches:
					gave = maxf(gave, step)
				elif step > most:
					most = step
					who = "%s at %.3f s" % [part, rec.lain]
		last = now
	print("FALL %s: %d pictures, %d parts, largest step %.2f m (%s), at the first touch %.2f m" % [label, pictures, last.size(), most, who, gave])
	t.check(label + ": he fell and lies", landed and last.size() > 60 and pictures > 100, "%d parts" % last.size())
	t.check(label + ": no part of him jumps on his way down", most < FASTEST * dt, "%.2f m in one picture, %s" % [most, who])
	t.check(label + ": the first touch only dents him", gave < GIVES_M, "%.2f m" % gave)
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
			out["%s %s %s" % [skel.get_path(), view.name, skel.get_bone_name(bone)]] = each[bind].map(func(at: Vector3) -> Vector3: return carried * at)
	return out


# Per bind the points that lie farthest out in six directions. They are chosen once per part, so that the dented hull is asked
# for the same points as the whole one.
func _corners_of(view: MeshInstance3D) -> Dictionary:
	if not _corners.has(view.mesh):
		var chosen: Dictionary = _corners.get(view.name, {})
		var out := {}
		var lists := {}
		for i in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			@warning_ignore("integer_division")
			var each: int = bones.size() / points.size()
			for v in points.size():
				var most := v * each
				for k in range(1, each):
					if weights[v * each + k] > weights[most]:
						most = v * each + k
				lists.get_or_add(bones[most], []).append(points[v])
		for bind: int in lists:
			var points: Array = lists[bind]
			if not chosen.has(bind):
				chosen[bind] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD].map(func(way: Vector3) -> int:
					var best := 0
					for v in points.size():
						if points[v].dot(way) > points[best].dot(way):
							best = v
					return best)
			out[bind] = chosen[bind].map(func(v: int) -> Vector3: return points[v])
		_corners[view.name] = chosen
		_corners[view.mesh] = out
	return _corners[view.mesh]
