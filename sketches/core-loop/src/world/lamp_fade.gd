extends "res://src/world/hoop_fade.gd"

# The lamps of one cable, which are drawn as one batch. Each thins by itself, by the rules of a post (hoop_fade.gd): one is
# left out of the batch while it is thinned, and the same batch in the thin paint draws it.

const LAMP_DEPTH_SHADER := preload("res://src/world/guide_lamp_depth.gdshader")
# From the lamp's middle, in its own metres.
const LAMP_R_M := 0.34
const LAMP_TOP_M := 0.26
const LAMP_FOOT_M := -0.61

var _batch: MultiMesh
var _places: Array[Transform3D] = []
var _shares: PackedFloat32Array = []
var _shown: PackedFloat32Array = []
var _calm: PackedFloat32Array = []
var _thin_views: Array[MultiMeshInstance3D] = []


# `shares`: how far along the cable each lamp hangs, from 0 to 1. The batch's paint brings its thin twin along (TWIN).
static func attach_lamps(view: MultiMeshInstance3D, places: Array[Transform3D], shares: PackedFloat32Array) -> void:
	var fade := new()
	fade.name = "LampFade"
	fade.take_lamps(view, places, shares)
	view.add_child(fade)


func take_lamps(view: MultiMeshInstance3D, places: Array[Transform3D], shares: PackedFloat32Array) -> void:
	_ring = view
	_batch = view.multimesh
	_places = places
	_shares = shares
	_shown.resize(places.size())
	_shown.fill(1.0)
	_calm.resize(places.size())
	var depth := ShaderMaterial.new()
	depth.shader = LAMP_DEPTH_SHADER
	depth.render_priority = DEPTH_TURN + AFTER_LINE
	var paint: ShaderMaterial = view.material_override.get_meta(TWIN)
	paint.render_priority = COLOUR_TURN + AFTER_LINE
	# They stand there from the start, undrawn, so their paints are compiled before play.
	for row: Array in [["LampDepth", depth], ["LampThin", paint]]:
		var thin := MultiMeshInstance3D.new()
		thin.name = row[0]
		thin.multimesh = _batch
		thin.material_override = row[1]
		thin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		thin.visible = false
		add_child(thin)
		_thin_views.append(thin)


# How much is seen of each lamp.
func shown() -> PackedFloat32Array:
	return _shown


func _enter_tree() -> void:
	LensWatch.join(self, _ring.to_global(_places[0].origin), _ring.to_global(_places[-1].origin), LAMP_R_M + WAKES_M, true)


func _process(delta: float) -> void:
	if not _look(delta):
		return
	var reach := WAKES_M + (_eye.distance_to(_ball) if _ball.is_finite() else 0.0)
	for i in _places.size():
		var at := _ring.global_transform * _places[i]
		if _shown[i] >= 1.0 and at.origin.distance_squared_to(_eye) > reach * reach:
			continue
		var foot := at * Vector3(0.0, LAMP_FOOT_M, 0.0)
		var top := at * Vector3(0.0, LAMP_TOP_M, 0.0)
		var now := _post_seen(_eye, _ball, foot, top, LAMP_R_M)
		var seen := now
		if _rolls:
			seen = minf(seen, _post_seen(_eye_ahead, _ball_ahead, foot, top, LAMP_R_M))
			_calm[i] = 0.0 if seen < _shown[i] or (_shown[i] < 1.0 and _is_ahead(at.origin)) else _calm[i] + _step_s
			seen = _stepped(_shown[i], seen, _calm[i], now)
		_show_lamp(i, seen)
	_show_thin()


# On its way from the ball to the lens a lamp hides the ball first and is at the lens next. It stays thin in between.
func _is_ahead(at: Vector3) -> bool:
	if not _ball.is_finite():
		return false
	var sight := _ball - _eye
	var share := (at - _eye).dot(sight) / maxf(sight.length_squared(), 0.01)
	return share > 0.0 and share < 1.0 and at.distance_to(_eye + sight * share) < DIST_WHOLE_M


# All of them alike.
func _apply(target: float) -> void:
	for i in _shown.size():
		_show_lamp(i, target)
	_show_thin()


func _show_lamp(i: int, seen: float) -> void:
	if seen == _shown[i]:
		return
	_shown[i] = seen
	_batch.set_instance_custom_data(i, Color(_shares[i], 1.0 - seen if seen < ENTER_FADE else 0.0, 0.0, 1.0))


func _show_thin() -> void:
	var any := false
	for seen in _shown:
		any = any or (seen < ENTER_FADE and seen > GONE)
	for view in _thin_views:
		# A park that is left is taken apart from its last leaf up, so these can go before the lamps do.
		if is_instance_valid(view):
			view.visible = any
