extends "res://tools/bot_run.gd"
# How much of the ball the player sees, picture by picture, while a test player plays. The picture is drawn without light
# and with a flat magenta ball in the ball's place. What it lacks of that ball is hidden. Drawn only.
#   godot --path . --fixed-fps 30 -s res://tools/ball_sight.gd -- --out=<dir> --policy=skipper --from-stage=6 --ticks=2700
# Writes sight-<seed>.ndjson: one line a picture. With --film=<n> nothing is measured, and every n-th picture is kept as
# the player sees it: the same seed plays the same run.
# --places=<ids of cables and throwers> sets the ball before one after the other, so the run needs no luck to get there.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Flow := preload("res://src/core/flow.gd")
const World := preload("res://src/world/world.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PLACE_S := 5.0
const KEY := Color(1.0, 0.0, 1.0)
const BALL_LAYER := 1 << 17
const KEY_LAYER := 1 << 18

var _key: MeshInstance3D
var _late: Late
var _rows: FileAccess
var _shot := 0
var _picture := 0
var _at := {}
var _places: PackedStringArray = []
var _next_place_s := 1.0
var _place := ""


class Late extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		look.call()


func _next() -> void:
	super()
	if _game == null or _rows != null:
		return
	_places = String(_settings.get("places", "")).split(",", false)
	_shot = int(_settings.get("film", "0"))
	_rows = FileAccess.open(_out.path_join("sight-%d.ndjson" % _seeds[_index]), FileAccess.WRITE)
	if _shot == 0:
		root.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	_key = MeshInstance3D.new()
	_key.mesh = SphereMesh.new()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = KEY
	_key.material_override = paint
	PictureLayers.put(_key, KEY_LAYER)
	_key.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_key.visible = _shot == 0
	root.add_child(_key)
	_late = Late.new()
	_late.look = _look
	root.add_child(_late)
	var _linked := RenderingServer.frame_post_draw.connect(_measure)


# The ball rolls at the hoop of a cable, or lies in a thrower.
func _go_on(stage: int, time_s: float) -> void:
	if _places.is_empty() or stage != int(String(_settings.get("from-stage", "1"))) or time_s < _next_place_s:
		return
	_place = _places[0]
	_places.remove_at(0)
	_next_place_s = time_s + PLACE_S
	var world: World = _game.world
	for part: Contraptions in world.contraptions.values():
		for cable: Dictionary in part.cables:
			var spec: Dictionary = cable["spec"]
			if spec["id"] == _place:
				var from: Vector3 = cable["from"]
				var to: Vector3 = cable["to"]
				_set_down(from, from.direction_to(to), 32.0)
		for thrower: Dictionary in part.launchers:
			var spec: Dictionary = thrower["spec"]
			if spec["id"] == _place:
				var mouth: Vector3 = thrower["mouth"]
				var aim: Vector3 = thrower["aim"]
				_set_down(mouth + Vector3.UP, aim, 12.0)


# Fourteen metres before the place, rolling at it.
func _set_down(at: Vector3, way: Vector3, speed: float) -> void:
	var camera: ChaseCamera = _game.camera
	var player: PlayerBall = _game.player
	camera.snap(way)
	player.reset_to(at - way * 14.0, way * speed)


func _look() -> void:
	_at = {}
	if _game == null or _game.player == null or _game.camera == null:
		return
	var camera: ChaseCamera = _game.camera
	var player: PlayerBall = _game.player
	var flow: Flow = _game.flow
	_game.run.hp = _game.run.max_hp
	if flow.in_play():
		var stage: int = _game.run.stage
		var time_s: float = _game.run.stage_time
		_go_on(stage, time_s)
	var lens: Camera3D = root.get_camera_3d()
	if lens == null:
		return
	var ball := player.shown_position()
	(_key.mesh as SphereMesh).radius = Tuning.RADIUS
	(_key.mesh as SphereMesh).height = Tuning.RADIUS * 2.0
	_key.global_position = ball
	if _shot == 0:
		lens.cull_mask = 0xFFFFF & ~BALL_LAYER
		_plain_light(lens)
		for view: VisualInstance3D in player.visual_root().find_children("*", "VisualInstance3D", true, false):
			if view.layers & 1:
				PictureLayers.put(view, (view.layers & ~1) | BALL_LAYER)
	if lens == camera.cam and flow.in_play():
		_at = {"ball": ball, "view": lens.global_transform, "fov": lens.fov}


func _measure() -> void:
	_picture += 1
	if _at.is_empty():
		return
	if _shot > 0:
		if _picture % _shot == 0:
			var _failed := root.get_texture().get_image().save_jpg(_out.path_join("p%05d.jpg" % _picture), 0.85)
		return
	var picture := root.get_texture().get_image()
	var size := picture.get_size()
	var whole := 0
	var seen := 0
	var ball: Vector3 = _at["ball"]
	var view: Transform3D = _at["view"]
	var fov: float = _at["fov"]
	var here := view.affine_inverse() * ball
	var tall := tan(deg_to_rad(fov) * 0.5)
	var wide := tall * size.x / size.y
	var r2 := Tuning.RADIUS * Tuning.RADIUS * 0.94
	if here.z < -0.2:
		var mid := Vector2(here.x / -here.z / wide, -here.y / -here.z / tall) * 0.5 + Vector2(0.5, 0.5)
		var reach := Tuning.RADIUS / -here.z / tall * size.y * 0.5 * 1.6 + 2.0
		var box := Rect2i(Vector2i(mid * Vector2(size) - Vector2(reach, reach)), Vector2i(int(reach * 2), int(reach * 2))).intersection(Rect2i(Vector2i.ZERO, size))
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var ray := Vector3(((x + 0.5) / size.x * 2.0 - 1.0) * wide, (1.0 - (y + 0.5) / size.y * 2.0) * tall, -1.0).normalized()
				if here.length_squared() - pow(here.dot(ray), 2.0) < r2:
					whole += 1
					var c := picture.get_pixel(x, y)
					if c.r > 0.55 and c.b > 0.55 and c.g < 0.45:
						seen += 1
	var share := float(seen) / whole if whole > 0 else 0.0
	var row := {"n": _picture, "place": _place, "t": snappedf(_game.run.stage_time, 0.001), "whole": whole, "seen": snappedf(share, 0.001),
		"far": snappedf(here.length(), 0.01), "ball": _vector(ball), "eye": _vector(view.origin)}
	if share < 0.7:
		row["by"] = _between(view.origin, ball)
	var _stored := _rows.store_line(JSON.stringify(row))


# What stands between the lens and the ball, by the box round it.
func _between(eye: Vector3, ball: Vector3) -> Array[String]:
	var found: Array[String] = []
	var player: PlayerBall = _game.player
	for id in RenderingServer.instances_cull_ray(eye, ball, root.world_3d.scenario):
		var it := instance_from_id(id) as GeometryInstance3D if is_instance_id_valid(id) else null
		if it != null and it != _key and it.is_visible_in_tree() and it.layers != 0 and not player.is_ancestor_of(it):
			found.append("%s %.0f" % [String(it.get_path()).right(110), it.get_aabb().size.length()])
	return found.slice(0, 12)


func _before_game_free() -> void:
	RenderingServer.frame_post_draw.disconnect(_measure)
	_rows = null
	_late.free()
	_key.free()


# The marker's own colour has to reach the picture. The environment is changed and not swapped: a swap crashes the engine.
func _plain_light(lens: Camera3D) -> void:
	var env := lens.environment if lens.environment != null else root.world_3d.environment
	if env == null:
		return
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = false
	env.glow_enabled = false
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
