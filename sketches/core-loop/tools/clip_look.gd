extends "res://tools/anim_clip_capture.gd"

# One clip of one model, for looking at it slowly from the front. Run it through scripts/clip-look.mjs.
# Always writes seam.json: how far the pose moves in each step of 1/60 s around the place where the clip starts again,
# against the steps on either side of that. With a screen it also saves slow/ (the whole clip and its new start at a
# quarter of the speed, while the view turns from one side of the front to the other), seam/ (the pictures around the new start)
# and keys/ (each moment of --at from the front, three-quarters and the side), or with --every only every/ (each of those moments
# from the front, from its left and from its right).

const DT := 1.0 / 60.0
const SLOW := 0.25
const FILM_FPS := 30.0
const SWING_DEG := 40.0
const KEY_VIEWS := [0.0, 45.0, 90.0]
const EVERY_VIEWS := [0.0, -90.0, 90.0]
const NEAR := 2
const FAR := 8
const HOLD := 0.2
const JUMP := 2.5
# A clip that moves less than this a step (degrees, or centimetres) near its ends rests there, so nothing can catch.
const STILL := 0.05

var _out := ""
# The game's models look along -Z.
var _front := 180.0
# Seconds into the clip. Empty: five moments spread over it.
var _at: PackedFloat64Array = []
var _every := false


func _initialize() -> void:
	var glb := ""
	var clip := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--glb="): glb = a.trim_prefix("--glb=")
		elif a.begins_with("--clip="): clip = a.trim_prefix("--clip=")
		elif a.begins_with("--out="): _out = a.trim_prefix("--out=")
		elif a.begins_with("--front="): _front = float(a.trim_prefix("--front="))
		elif a == "--every": _every = true
		elif a.begins_with("--at="): _at = a.trim_prefix("--at=").split_floats(",", false)
	if _out.is_empty() or not ResourceLoader.exists(glb):
		_stop("clip_look: needs --out=<folder> and --glb=<existing res path>")
		return
	var model := (load(glb) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	for found in model.find_children("*", "AnimationPlayer", true, false):
		if (found as AnimationPlayer).has_animation(clip):
			_player = found
	if _player == null:
		var names := []
		for found in model.find_children("*", "AnimationPlayer", true, false):
			names.append_array((found as AnimationPlayer).get_animation_list())
		_stop("clip_look: no clip '%s'. It has: %s" % [clip, ", ".join(names)])
		return
	var animation := _player.get_animation(clip).duplicate() as Animation
	animation.loop_mode = Animation.LOOP_LINEAR
	var _made := DirAccess.make_dir_recursive_absolute(_out)
	var file := FileAccess.open(_out.path_join("seam.json"), FileAccess.WRITE)
	var _written := file.store_string(JSON.stringify(seam(animation), "\t"))
	file.close()
	if DisplayServer.get_name() == "headless":
		quit(0)
		return
	_film.call_deferred(model, clip, animation)


func _process(_delta: float) -> bool:
	return false


func _stop(why: String) -> void:
	printerr(why)
	quit(2)


static func seam(animation: Animation) -> Dictionary:
	var steps := []
	for k in range(-FAR, FAR):
		steps.append(_gap(_pose(animation, k * DT), _pose(animation, (k + 1) * DT)))
	var beside: Array = steps.slice(0, FAR - NEAR) + steps.slice(FAR + NEAR)
	beside.sort()
	var usual: float = beside[beside.size() >> 1]
	var inside: Array = steps.slice(FAR - NEAR, FAR + NEAR)
	var verdict := "smooth"
	if inside.max() > maxf(usual * JUMP, STILL * 10.0):
		verdict = "jumps"
	elif usual < STILL:
		verdict = "rests"
	elif inside.min() < usual * HOLD:
		verdict = "holds"
	return {"verdict": verdict, "length": animation.length, "usual_step": snappedf(usual, 0.001),
		"steps_around_the_new_start": inside.map(func(s: float) -> float: return snappedf(s, 0.001))}


static func _pose(animation: Animation, at: float) -> Array:
	var t := fposmod(at, animation.length)
	var out := []
	for i in animation.get_track_count():
		match animation.track_get_type(i):
			Animation.TYPE_POSITION_3D: out.append(animation.position_track_interpolate(i, t))
			Animation.TYPE_ROTATION_3D: out.append(animation.rotation_track_interpolate(i, t))
			Animation.TYPE_SCALE_3D: out.append(animation.scale_track_interpolate(i, t))
			Animation.TYPE_BLEND_SHAPE: out.append(animation.blend_shape_track_interpolate(i, t))
	return out


static func _gap(a: Array, b: Array) -> float:
	var most := 0.0
	for i in a.size():
		if a[i] is Quaternion:
			var turn: Quaternion = a[i]
			var next: Quaternion = b[i]
			most = maxf(most, rad_to_deg(turn.angle_to(next)))
		elif a[i] is Vector3:
			var place: Vector3 = a[i]
			var next: Vector3 = b[i]
			most = maxf(most, 100.0 * place.distance_to(next))
		else:
			most = maxf(most, 100.0 * absf(a[i] - b[i]))
	return most


func _film(model: Node3D, clip: String, animation: Animation) -> void:
	_player.get_animation_library(_player.find_animation_library(_player.get_animation(clip))).remove_animation(clip.get_file())
	var library := AnimationLibrary.new()
	var _added := library.add_animation("clip", animation)
	var _put := _player.add_animation_library("look", library)
	_player.play("look/clip")
	var bounds := _reach(model, animation.length)
	var centre := bounds.get_center()
	var camera := _stage(bounds)
	if _every:
		await _shoot_views(camera, centre, bounds, EVERY_VIEWS, "every")
		print("clip_look: %d keys" % _at.size())
		quit(0)
		return
	for folder: String in ["slow", "seam"]:
		var _made := DirAccess.make_dir_recursive_absolute(_out.path_join(folder))
	var step := SLOW / FILM_FPS
	var count := ceili((animation.length + 0.25) / step)
	for i in count:
		_aim(camera, centre, bounds, _front + lerpf(-SWING_DEG, SWING_DEG, float(i) / maxi(1, count - 1)))
		await _shoot(i * step, "slow/%05d.jpg" % i)
	_aim(camera, centre, bounds, _front)
	for k in range(-4, 5):
		await _shoot(animation.length + k * DT, "seam/%d.jpg" % (k + 4))
	if _at.is_empty():
		for i in 5:
			var _more := _at.append(animation.length * i / 5.0)
	await _shoot_views(camera, centre, bounds, KEY_VIEWS, "keys")
	print("clip_look: %d pictures, keys at %s s" % [count, ", ".join(Array(_at).map(func(at: float) -> String: return "%.2f" % at))])
	quit(0)


# Each moment of --at, from every one of `views`.
func _shoot_views(camera: Camera3D, centre: Vector3, bounds: AABB, views: Array, folder: String) -> void:
	var _made := DirAccess.make_dir_recursive_absolute(_out.path_join(folder))
	for i in _at.size():
		for view in views.size():
			_aim(camera, centre, bounds, _front + float(views[view]))
			await _shoot(_at[i], "%s/%d.jpg" % [folder, i * views.size() + view])


# The box around the whole clip. A skinned mesh reports the box of its rest pose, so its bones are asked instead.
func _reach(model: Node3D, length: float) -> AABB:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return _bounds(model)
	var points := PackedVector3Array()
	for i in 9:
		_player.seek(length * i / 9.0, true)
		for skeleton: Skeleton3D in skeletons:
			for bone in skeleton.get_bone_count():
				var _more := points.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin)
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box.grow(box.size.length() * 0.12)


func _shoot(at: float, name: String) -> void:
	_player.seek(fposmod(at, _player.current_animation_length), true)
	await process_frame
	await RenderingServer.frame_post_draw
	var _saved := root.get_texture().get_image().save_jpg(_out.path_join(name), 0.95)


func _aim(camera: Camera3D, centre: Vector3, bounds: AABB, yaw: float) -> void:
	var away := Vector3(sin(deg_to_rad(yaw)), 0.2, cos(deg_to_rad(yaw))).normalized()
	camera.look_at_from_position(centre + away * bounds.size.length() * 0.75, centre)


func _stage(bounds: AABB) -> Camera3D:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.environment.ambient_light_energy = 0.55
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, _front + 40.0, 0.0)
	sun.light_energy = 0.75
	root.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 50.0
	camera.near = bounds.size.length() * 0.01
	root.add_child(camera)
	camera.current = true
	return camera
