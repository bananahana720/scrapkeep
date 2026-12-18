extends Node3D

const MODES := {
	"game": {"blurb": "the game's own chase camera"},
	"orbit": {"blurb": "free orbit around the ball: drag with the right mouse button, wheel to zoom",
		"yaw": 0.0, "pitch": -24.0, "distance": 14.0, "fov": 55.0},
	"iso": {"blurb": "isometric diorama: orthographic, 35 degrees down, 45 degrees off the chase heading",
		"yaw": 45.0, "pitch": -35.264, "distance": 60.0, "ortho": true, "size": 34.0},
	"side": {"blurb": "2.5D side-scroller: orthographic, level with the ball, square to its heading",
		"yaw": 90.0, "pitch": -10.0, "distance": 90.0, "ortho": true, "size": 26.0, "lift": 3.0},
	"top": {"blurb": "top-down arena read: straight down, orthographic",
		"yaw": 0.0, "pitch": -89.0, "distance": 70.0, "ortho": true, "size": 48.0},
	"hero": {"blurb": "low hero angle: knee height behind the ball, long lens",
		"yaw": 0.0, "pitch": 6.0, "distance": 7.0, "fov": 38.0, "lift": -0.4},
	"high": {"blurb": "high chase: a tactics view that keeps the ball and its threats in one frame",
		"yaw": 0.0, "pitch": -52.0, "distance": 26.0, "fov": 50.0},
	"cinema": {"blurb": "slow turntable around the ball for stills and reels",
		"yaw": 0.0, "pitch": -14.0, "distance": 18.0, "fov": 34.0, "spin": 9.0},
}
const MIN_DISTANCE := 2.0
const MAX_DISTANCE := 400.0
const DRAG_SCALE := 0.25
const WHEEL_STEP := 1.12
const FOLLOW_RATE := 10.0
const CUTAWAY := 14.0
const MIN_GROUND_CLEARANCE := 0.55
const CLEARANCE_MARGIN := 0.25
const WORLD_BIT := 1
const FLOOR_NORMAL_MIN := 0.35
const LENS_KNOBS := ["fov", "distance", "pitch", "yaw", "size", "lift", "spin", "tilt", "cut"]

var game
var mode := "game"
var yaw := 0.0
var pitch := -24.0
var distance := 14.0
var fov := 55.0
var ortho := false
var ortho_size := 30.0
var lift := 0.0
var spin := 0.0
var tilt_shift := 0.0
var cutaway := CUTAWAY
var follow := true
var _cam: Camera3D
var _held: Camera3D
var _focus := Vector3.ZERO
var _attributes: CameraAttributesPractical
var _dragging := false
var _floor_ray := PhysicsRayQueryParameters3D.new()


func setup(game_ref) -> void:
	game = game_ref
	name = "DevLens"
	process_mode = Node.PROCESS_MODE_ALWAYS
	top_level = true
	_cam = Camera3D.new()
	_cam.name = "DevCamera"
	_cam.far = 2000.0
	add_child(_cam)
	_attributes = CameraAttributesPractical.new()
	_floor_ray.collision_mask = WORLD_BIT


func use(id: String) -> String:
	if not MODES.has(id):
		var matches := MODES.keys().filter(func(k: String): return k.begins_with(id))
		if matches.size() != 1:
			return "!no camera '%s' (%s)" % [id, ", ".join(MODES.keys())]
		id = matches[0]
	var row: Dictionary = MODES[id]
	mode = id
	if id == "game":
		_release()
		return "camera: %s" % row.blurb
	yaw = float(row.get("yaw", 0.0))
	pitch = float(row.get("pitch", -24.0))
	distance = float(row.get("distance", 14.0))
	fov = float(row.get("fov", 55.0))
	ortho = bool(row.get("ortho", false))
	ortho_size = float(row.get("size", 30.0))
	lift = float(row.get("lift", 0.0))
	spin = float(row.get("spin", 0.0))
	_focus = _target()
	_take()
	return "camera %s: %s" % [id, row.blurb]


func _exit_tree() -> void:
	if live():
		_release()


func live() -> bool:
	return mode != "game"


func snapshot() -> Dictionary:
	return {"mode": mode, "yaw": yaw, "pitch": pitch, "distance": distance, "fov": fov, "ortho": ortho, "size": ortho_size,
		"lift": lift, "spin": spin, "tilt": tilt_shift, "cut": cutaway, "follow": follow}


func restore(data: Dictionary) -> void:
	var id := String(data.get("mode", "game"))
	if not MODES.has(id):
		id = "game"
	if id == "game":
		if live():
			mode = "game"
			_release()
	elif not live():
		use(id)
	mode = id
	yaw = float(data.get("yaw", yaw))
	pitch = float(data.get("pitch", pitch))
	distance = float(data.get("distance", distance))
	fov = float(data.get("fov", fov))
	ortho = bool(data.get("ortho", ortho))
	ortho_size = float(data.get("size", ortho_size))
	lift = float(data.get("lift", lift))
	spin = float(data.get("spin", spin))
	tilt_shift = float(data.get("tilt", tilt_shift))
	cutaway = float(data.get("cut", cutaway))
	follow = bool(data.get("follow", follow))
	_apply_attributes()


func set_knob(key: String, amount: float) -> String:
	if not key in LENS_KNOBS:
		return "!no camera knob '%s' (%s)" % [key, " ".join(LENS_KNOBS)]
	if not live() and key != "cut":
		use("orbit")
	match key:
		"fov":
			fov = clampf(amount, 10.0, 120.0)
		"distance":
			distance = clampf(amount, MIN_DISTANCE, MAX_DISTANCE)
		"pitch":
			pitch = clampf(amount, -89.5, 60.0)
		"yaw":
			yaw = wrapf(amount, -180.0, 180.0)
		"size":
			ortho_size = clampf(amount, 2.0, 300.0)
		"lift":
			lift = clampf(amount, -5.0, 30.0)
		"spin":
			spin = clampf(amount, -90.0, 90.0)
		"tilt":
			tilt_shift = clampf(amount, 0.0, 1.0)
			_apply_attributes()
		"cut":
			cutaway = clampf(amount, 0.0, 200.0)
	return "camera %s %.2f" % [key, knob(key)]


func knob(key: String) -> float:
	match key:
		"fov":
			return fov
		"distance":
			return distance
		"pitch":
			return pitch
		"yaw":
			return yaw
		"size":
			return ortho_size
		"lift":
			return lift
		"spin":
			return spin
		"tilt":
			return tilt_shift
		"cut":
			return cutaway
	return 0.0


func set_ortho(on: bool) -> String:
	ortho = on
	if not live():
		use("orbit")
		ortho = on
	return "camera %s" % ("orthographic: flat 2D read, no perspective" if on else "perspective")


func drag(relative: Vector2) -> void:
	if not live():
		return
	yaw = wrapf(yaw - relative.x * DRAG_SCALE, -180.0, 180.0)
	pitch = clampf(pitch - relative.y * DRAG_SCALE, -89.5, 60.0)


func zoom(steps: float) -> void:
	if not live():
		return
	if ortho:
		ortho_size = clampf(ortho_size * pow(WHEEL_STEP, steps), 2.0, 300.0)
	else:
		distance = clampf(distance * pow(WHEEL_STEP, steps), MIN_DISTANCE, MAX_DISTANCE)


func handle(event: InputEvent) -> bool:
	if not live():
		return false
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = event.pressed
			return true
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1.0)
			return true
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0)
			return true
	if event is InputEventMouseMotion and _dragging:
		drag(event.relative)
		return true
	return false


func _process(delta: float) -> void:
	if not live():
		return
	var real := delta / maxf(Engine.time_scale, 0.05)
	yaw = wrapf(yaw + spin * real, -180.0, 180.0)
	if follow:
		_focus = _focus.lerp(_target(), 1.0 - exp(-FOLLOW_RATE * real))
	var heading := _heading()
	var turn := Basis.from_euler(Vector3(deg_to_rad(pitch), heading + deg_to_rad(yaw), 0.0))
	var anchor := _focus + Vector3.UP * lift
	var pos := anchor + turn.z * distance
	if not ortho:
		var cleared := _apply_surface_clearance(pos, _focus)
		if not cleared.is_equal_approx(pos):
			pos = cleared
			var look_dir := _focus - pos
			if look_dir.length_squared() > 0.01 and absf(look_dir.normalized().dot(Vector3.UP)) < 0.99:
				turn = Basis.looking_at(look_dir.normalized(), Vector3.UP)
	_cam.global_transform = Transform3D(turn, pos)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL if ortho else Camera3D.PROJECTION_PERSPECTIVE
	_cam.size = ortho_size
	_cam.near = maxf(0.05, distance - cutaway) if ortho and cutaway > 0.0 else 0.05
	_cam.fov = fov
	if not _cam.current:
		_cam.current = true
	if tilt_shift > 0.0:
		_attributes.dof_blur_far_distance = maxf(distance * 1.4, 4.0)
		_attributes.dof_blur_near_distance = maxf(distance * 0.55, 0.5)


func _target() -> Vector3:
	if game != null and game.player != null:
		return game.player.shown_position() + Vector3.UP * 0.8
	return global_position


func _heading() -> float:
	if game != null and game.camera != null:
		return float(game.camera.yaw)
	return 0.0


func _apply_surface_clearance(desired: Vector3, pivot: Vector3) -> Vector3:
	if not is_inside_tree():
		return desired
	var out := desired
	var space := get_world_3d().direct_space_state
	# Pull inward only for vertical walls/obstructions; let ground slopes lift vertically first.
	_floor_ray.from = pivot
	_floor_ray.to = out
	var wall_hit := space.intersect_ray(_floor_ray)
	if not wall_hit.is_empty() and (wall_hit.normal as Vector3).y < FLOOR_NORMAL_MIN:
		var hp: Vector3 = wall_hit.position
		var back := (pivot - out).normalized() if pivot.distance_squared_to(out) > 0.0001 else Vector3.UP
		out = hp + back * CLEARANCE_MARGIN
		var max_dist := pivot.distance_to(desired)
		var min_dist := minf(max_dist, 4.5)
		if pivot.distance_to(out) < min_dist:
			out = pivot - back * min_dist
	# Lift off continuous terrain and road slabs so low-angle presets never dip beneath the floor.
	var floor_y := _floor_height(space, out, pivot.y)
	if floor_y > -INF:
		out.y = maxf(out.y, floor_y + MIN_GROUND_CLEARANCE)
	# Keep a clear line of sight from the bottom of the pod over hill crests/rock ridges
	# using the exact slope tangent, pulling onto convex drop-off lips if needed so the
	# entire pod silhouette (including its ground contact) stays visible.
	var low_pivot := pivot - Vector3.UP * 0.72
	var max_lift_y := desired.y + 11.0
	var terrain = game.ctx.terrain if (game != null and "ctx" in game and game.ctx != null and game.ctx.terrain != null and game.ctx.terrain.has_method("height")) else null
	var horiz := Vector2(out.x - pivot.x, out.z - pivot.z)
	if horiz.length() > 4.2 and terrain != null:
		# If a convex ramp lip rises right behind the pod, step forward over the lip
		# rather than parking far back on the upper flat looking down across dirt.
		var lip_frac := 1.0
		for s: float in [0.12, 0.24, 0.36, 0.48, 0.60, 0.72]:
			var pt := low_pivot.lerp(out, s)
			var h: float = terrain.height(pt.x, pt.z)
			if is_finite(h) and h > pivot.y + 0.35:
				lip_frac = minf(lip_frac, maxf(s, 4.2 / horiz.length()))
				break
		if lip_frac < 1.0:
			out.x = lerpf(pivot.x, out.x, lip_frac)
			out.z = lerpf(pivot.z, out.z, lip_frac)
			var lip_floor := _floor_height(space, out, pivot.y)
			if lip_floor > -INF:
				out.y = maxf(out.y, lip_floor + MIN_GROUND_CLEARANCE)
	if terrain != null:
		for s: float in [0.10, 0.22, 0.35, 0.50, 0.65, 0.80]:
			var sample := low_pivot.lerp(out, s)
			var h: float = terrain.height(sample.x, sample.z)
			if is_finite(h):
				var need_y: float = low_pivot.y + (h + 0.75 - low_pivot.y) / s
				out.y = maxf(out.y, minf(need_y, max_lift_y))
	for _i in 3:
		_floor_ray.from = low_pivot
		_floor_ray.to = out
		var los_hit := space.intersect_ray(_floor_ray)
		if los_hit.is_empty():
			break
		var hit_pos: Vector3 = los_hit.position
		var back := (pivot - out).normalized() if pivot.distance_squared_to(out) > 0.0001 else Vector3.UP
		var seg_len := low_pivot.distance_to(out)
		var t := clampf(low_pivot.distance_to(hit_pos) / maxf(seg_len, 0.01), 0.12, 1.0)
		var hit_dist := pivot.distance_to(hit_pos)
		var min_dist := minf(pivot.distance_to(desired), 4.2)
		if (los_hit.normal as Vector3).y >= FLOOR_NORMAL_MIN or hit_dist < min_dist:
			var need_y := low_pivot.y + (hit_pos.y + 0.85 - low_pivot.y) / t
			out.y = maxf(out.y + 0.75, minf(need_y, max_lift_y))
		else:
			out = hit_pos + back * CLEARANCE_MARGIN
		var lifted_floor := _floor_height(space, out, pivot.y)
		if lifted_floor > -INF:
			out.y = maxf(out.y, lifted_floor + MIN_GROUND_CLEARANCE)
	return out


func _floor_height(space: PhysicsDirectSpaceState3D, at: Vector3, pivot_y: float) -> float:
	var floor_y := -INF
	if game != null and "ctx" in game and game.ctx != null and game.ctx.terrain != null and game.ctx.terrain.has_method("height"):
		var terrain_h: float = game.ctx.terrain.height(at.x, at.z)
		if is_finite(terrain_h):
			floor_y = maxf(floor_y, terrain_h)
	_floor_ray.from = Vector3(at.x, maxf(pivot_y + 4.0, at.y + 2.0), at.z)
	_floor_ray.to = Vector3(at.x, at.y - 4.0, at.z)
	var floor_hit := space.intersect_ray(_floor_ray)
	if not floor_hit.is_empty():
		var normal: Vector3 = floor_hit.normal
		var hit_y: float = floor_hit.position.y
		if normal.y >= FLOOR_NORMAL_MIN and hit_y <= maxf(pivot_y + 4.0, floor_y + 1.0):
			floor_y = maxf(floor_y, hit_y)
	return floor_y


func _take() -> void:
	var current := get_viewport().get_camera_3d()
	if current != _cam:
		_held = current
	_cam.current = true
	_apply_attributes()


func _release() -> void:
	_dragging = false
	var alive: bool = game != null and is_instance_valid(game)
	var chase = game.camera.cam if alive and game.camera != null and is_instance_valid(game.camera) else null
	var playing: bool = alive and game.flow != null and game.flow.in_play()
	if playing and chase != null:
		chase.current = true
	elif is_instance_valid(_held):
		_held.current = true
	elif chase != null and is_instance_valid(chase):
		chase.current = true
	_held = null
	_apply_attributes()


func _apply_attributes() -> void:
	var on := tilt_shift > 0.0
	_attributes.dof_blur_far_enabled = on
	_attributes.dof_blur_near_enabled = on
	_attributes.dof_blur_amount = 0.04 + 0.16 * tilt_shift
	_attributes.dof_blur_far_transition = 6.0
	_attributes.dof_blur_near_transition = 2.0
	_cam.attributes = _attributes if on else null
