extends Node

# Fades one takeoff hoop (both metal/glow and ash variants) as ONE single solid piece when the camera
# comes close or the ball lies behind the rim. Every distant hoop stays on its opaque material with zero
# transparent-pass cost and zero extra nodes; a fading hoop creates a sibling DepthPre copy beside each
# view (inheriting transform and visibility natively) and frees it as soon as the hoop is whole again.
# A post, such as the mast at a cable's end, fades by the same rules, and what is fixed to it fades as one with it.
# So does a thing as broad as a big wheel, by what it fills: a few upright drums round its middle.
# What thins wears its own paint, lit as ever, and keeps its shadow: at the change nothing but what lies behind it shows.

const PaintCopy := preload("res://src/core/paint_copy.gd")
const EvenFade := preload("res://src/core/even_fade.gd")
const LensWatch := preload("res://src/world/lens_watch.gd")
const DEPTH_SHADER := preload("res://src/world/hoop_fade_depth.gdshader")
# A paint whose values change while it is seen brings its own twin along, under this name.
const TWIN := &"thins_as"
# A paint of ours that sets how much of it is seen has a twin that does.
const THIN_SHADERS := {
	"res://assets/materials/highdraft/ash_hoop.gdshader": preload("res://assets/materials/highdraft/ash_hoop_fade.gdshader"),
	"res://assets/materials/highdraft/iron_mast.gdshader": preload("res://assets/materials/highdraft/iron_mast_fade.gdshader"),
}
const DARK_SHADER := preload("res://assets/shaders/ring_dark.gdshader")

const DIST_GONE_M := 1.1
const DIST_WHOLE_M := 4.4
const OCC_MARGIN_M := 2.6
const OCC_MIN_ALPHA := 0.25
# Before a bright sky the first hundredth that shines through is already seen, so the change of paints comes before that.
const ENTER_FADE := 0.9995
const EXIT_FADE := 0.99995
# Of its radius: from the middle of the rim to its outside, also along the way through it.
const RIM := 0.16
# It thins and comes back over this time at least, in even steps for the eye. So that it is thin when it has to be, it looks as far ahead.
# It comes back only when nothing has asked it to thin for as long: the ball moves in ticks, so what lies ahead trembles.
const FADE_S := 0.18
# The look ahead is a straight line, and a ride turns at the big wheels. What stands before the lens or the ball without having
# been seen coming thins in this time.
const LATE_S := 0.05
# It is late when this much more should be gone than is. Less is the trembling of the look ahead in a straight pass.
const LATE_GAP := 0.2
# A lens faster than this has been set down somewhere else, and what stands there is seen at once as it should be.
const CUT_MPS := 140.0
# Farther from the lens than this, and not between it and the ball, nothing thins, however fast the lens comes.
const WAKES_M := DIST_WHOLE_M + OCC_MARGIN_M + CUT_MPS * FADE_S

# It is drawn after everything else that is see-through, first its depth and then its colour, or its depth would cut the
# glass out of the ball behind it. The dark of a dead hoop goes over its colour.
const DEPTH_TURN := 1
const COLOUR_TURN := 2
const DARK_TURN := 3
# What bears no mark of its own comes so much later, after the ball's line too: that is drawn in two turns, first its dark
# rim through everything and then its colour, and a depth that comes before them leaves only the dark.
const AFTER_LINE := 11
const GONE := 0.02

static var _depth_mats := {}
static var _dark_mats: Array[ShaderMaterial] = []
static var _fade_mats := {}
static var _ball_world := Vector4.ZERO

var _ring: Node3D
var _radius := 4.0
# From the post's foot to its top, in its own metres. Zero: this is a hoop.
var _post := Vector3.ZERO
var _lying := Callable()
# Of a broad thing: each as its outside, its foot and its top, in its own metres.
var _drums: Array[Vector3] = []
var _entries: Array[Dictionary] = []
var _is_fading := false
var _alpha := 1.0
var _dark := false
var _later := 0
var _held := false
var _eye_was := Vector3.INF
var _ball_was := Vector3.INF
# This picture's lens and ball, where both are when it has had time to thin, and how long the picture lasts.
var _eye := Vector3.INF
var _ball := Vector3.INF
var _eye_ahead := Vector3.INF
var _ball_ahead := Vector3.INF
var _step_s := 0.0
# The lens has moved here, and has not been set down here.
var _rolls := false
var _calm_s := 0.0
var _own_paints := {}
# What a view will wear later: its mesh, the thin paint and the whole one.
var _awaited: Array[Array] = []


static func reset_for_tests() -> void:
	_depth_mats.clear()
	_dark_mats.clear()
	_fade_mats.clear()
	_ball_world = Vector4.ZERO
	LensWatch.reset_for_tests()


static func set_ball(pos: Vector3, radius: float) -> void:
	_ball_world = Vector4(pos.x, pos.y, pos.z, radius)
	LensWatch.set_ball(pos if radius > 0.0 else Vector3.INF)


static func attach(ring: Node3D, radius: float) -> void:
	if ring == null:
		return
	var ctrl := new()
	ctrl.name = "HoopFade"
	ctrl._ring = ring
	ctrl._radius = radius
	ctrl._take(ring)
	ring.add_child(ctrl)


# `radius`: from the post's middle to its outside, in metres. `height`: in the post's own scale.
static func attach_post(post: Node3D, radius: float, height: float) -> void:
	attach_beam(post, radius, Vector3.UP * height)


# Anything long that lies from its own middle to `reach`, in its own metres.
static func attach_beam(beam: Node3D, radius: float, reach: Vector3) -> void:
	var ctrl := new()
	ctrl.name = "PostFade"
	ctrl._ring = beam
	ctrl._radius = radius
	ctrl._post = reach
	ctrl._take(beam)
	beam.add_child(ctrl)


# `drums`: what the thing fills, upright round its own middle, each as its outside, its foot and its top in metres.
# A ball that rolls in under it and a lens that follows are both inside it.
# `lying`: whether it lies on the ground as part of the floor now, and is whole.
static func attach_drums(thing: Node3D, drums: Array[Vector3], lying := Callable()) -> void:
	var outside := 0.0
	var top := 0.0
	for drum in drums:
		outside = maxf(outside, drum.x)
		top = maxf(top, drum.z)
	var ctrl := new()
	ctrl.name = "PostFade"
	ctrl._ring = thing
	ctrl._radius = outside
	ctrl._post = Vector3.UP * top
	ctrl._drums = drums
	ctrl._lying = lying
	ctrl._later = AFTER_LINE
	ctrl._take(thing)
	thing.add_child(ctrl)


# Whoever asks says by itself how much is seen (`show_only`), such as a basket the ball lies in. It looks for nothing and is drawn
# after the ball's line. The paints of `thing` have to be on it by now.
static func attach_held(thing: Node3D) -> Node:
	var ctrl := new()
	ctrl.name = "HeldFade"
	ctrl._ring = thing
	ctrl._held = true
	ctrl._later = AFTER_LINE
	ctrl._take(thing)
	thing.add_child(ctrl)
	return ctrl


# `part` hangs on the post and is seen as long as the post is.
static func fix_to_post(post: Node3D, part: Node3D) -> void:
	var ctrl := post.get_node_or_null(^"PostFade")
	if ctrl != null:
		var _entry := _join(ctrl, part)


# `part` stands on the hoop, and is seen and dark as long as the hoop is. Hands back what its surface number `at` wears while
# it thins, for a part that changes its paint in play.
static func fix_to_hoop(ring: Node3D, part: MeshInstance3D, at: int) -> Material:
	return _join(ring.get_node(^"HoopFade"), part)["faded"][at]


# Hands back the entry of the last view in it.
static func _join(ctrl: Node, part: Node3D) -> Dictionary:
	ctrl._take(part)
	var entries: Array[Dictionary] = ctrl.get("_entries")
	return entries.back()


# The hoop of a cable that takes nobody is dark, also while it thins.
static func darken(ring: Node3D, dark: bool) -> void:
	var ctrl := ring.get_node_or_null(^"HoopFade")
	if ctrl != null:
		ctrl._dark = dark
		ctrl._lay_dark()
		return
	for view: MeshInstance3D in ring.find_children("*", "MeshInstance3D", true, false):
		view.material_overlay = _dark_mat(false) if dark else null


static func _get_depth_mat(later := 0) -> ShaderMaterial:
	if not _depth_mats.has(later):
		var mat := ShaderMaterial.new()
		mat.shader = DEPTH_SHADER
		mat.render_priority = DEPTH_TURN + later
		_depth_mats[later] = mat
	return _depth_mats[later]


static func _dark_mat(thins: bool) -> ShaderMaterial:
	if _dark_mats.is_empty():
		for turn: int in [0, DARK_TURN]:
			var mat := ShaderMaterial.new()
			mat.shader = DARK_SHADER
			mat.render_priority = turn
			_dark_mats.append(mat)
	return _dark_mats[int(thins)]


func _fade_material_for(src: Material) -> Material:
	# How much of an engine's paint is seen is in the paint itself, so every hoop has its own.
	if src is BaseMaterial3D:
		if not _own_paints.has(src):
			var own := src.duplicate() as BaseMaterial3D
			own.render_priority = COLOUR_TURN + _later
			own.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_own_paints[src] = own
		return _own_paints[src]
	if src.has_meta(TWIN):
		var twin: ShaderMaterial = src.get_meta(TWIN)
		twin.render_priority = COLOUR_TURN
		return twin
	var key := src.get_instance_id()
	if not _fade_mats.has(key) or not is_instance_valid(_fade_mats[key]):
		var thin := PaintCopy.of(src) as ShaderMaterial
		thin.render_priority = COLOUR_TURN
		thin.shader = THIN_SHADERS[thin.shader.resource_path]
		_fade_mats[key] = thin
	return _fade_mats[key]


func _take(part: Node3D) -> void:
	for node: Node in [part] + part.find_children("*", "MeshInstance3D", true, false):
		var view := node as MeshInstance3D
		if view == null or view.mesh == null:
			continue
		view.set_instance_shader_parameter("hoop_alpha", 1.0)
		var opaque: Array[Material] = []
		var faded: Array[Material] = []
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i)
			opaque.append(mat)
			faded.append(_fade_material_for(mat) if mat != null else null)
		_entries.append({
			"view": view,
			"copies": [],
			"opaque": opaque,
			"faded": faded,
		})
		if is_inside_tree():
			_make_ready(_entries.back())


func show_only(seen: float) -> void:
	_apply(seen)


# This view changes its one paint, thin or whole.
func repaint(view: MeshInstance3D, paint: Material) -> void:
	for e in _entries:
		if e["view"] == view:
			var opaque: Array[Material] = e["opaque"]
			var faded: Array[Material] = e["faded"]
			opaque.fill(paint)
			faded.fill(_fade_material_for(paint))
			_dress(view, faded if _is_fading else opaque, true)
			if _is_fading:
				_apply(_alpha)


# A paint this view changes to in play: its thin twin is compiled before that.
func will_wear(view: MeshInstance3D, paint: Material) -> void:
	_awaited.append([view.mesh, _fade_material_for(paint), paint])


# It looks no more for itself and stays seen as much as this.
func hold(seen: float) -> void:
	set_process(false)
	_apply(seen)


# Whether this part of the thing thins with it.
func takes(view: MeshInstance3D) -> bool:
	return _entries.any(func(e: Dictionary) -> bool: return e["view"] == view)


func _ready() -> void:
	process_priority = LensWatch.AFTER_LENS
	set_process(false)


func _enter_tree() -> void:
	if not _held:
		LensWatch.join(self, _ring.global_position, _ring.to_global(_post), _radius + WAKES_M, true)
	for e in _entries:
		_make_ready(e)
	for row in _awaited:
		LensWatch.ready_paint(self, row[0], row[1], row[2])


func _exit_tree() -> void:
	LensWatch.leave(self)


func near_lens(near: bool) -> void:
	set_process(near)
	_eye_was = Vector3.INF
	if near:
		_process(get_process_delta_time())
	else:
		_apply(1.0)


# Before play: its paints are compiled.
func _make_ready(e: Dictionary) -> void:
	var mesh: Mesh = e["view"].mesh
	LensWatch.ready_paint(self, mesh, _get_depth_mat(_later), DEPTH_SHADER)
	for i in e["faded"].size():
		var paint: Material = e["faded"][i]
		if paint != null:
			LensWatch.ready_paint(self, mesh, paint, paint.shader if paint is ShaderMaterial else e["opaque"][i])
	if _post == Vector3.ZERO and not _held:
		for thins: bool in [false, true]:
			LensWatch.ready_paint(self, mesh, _dark_mat(thins), _dark_mat(thins), true)


func _process(delta: float) -> void:
	if not _look(delta):
		return
	var now := _seen_from(_eye, _ball)
	var seen := now
	if _rolls:
		seen = minf(now, _seen_from(_eye_ahead, _ball_ahead))
		_calm_s = 0.0 if seen < _alpha else _calm_s + _step_s
		seen = _stepped(_alpha, seen, _calm_s, now)
	_apply(seen)


# Where the lens and the ball are. False when there is nothing to do.
func _look(delta: float) -> bool:
	if _ring == null or not is_instance_valid(_ring):
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_apply(1.0)
		return false
	# A blow that slows the game does not slow the lens.
	_step_s = delta / maxf(Engine.time_scale, 0.001)
	if _step_s <= 0.0:
		return false
	_eye = cam.global_position
	_ball = Vector3(_ball_world.x, _ball_world.y, _ball_world.z) if _ball_world.w > 0.0 else Vector3.INF
	_rolls = _eye_was.is_finite() and _eye.distance_to(_eye_was) < CUT_MPS * _step_s
	if _rolls:
		var ahead := FADE_S / _step_s
		_eye_ahead = _eye + (_eye - _eye_was) * ahead
		_ball_ahead = _ball + (_ball - _ball_was) * ahead if _ball.is_finite() and _ball_was.is_finite() else _ball
	_eye_was = _eye
	_ball_was = _ball
	return true


# One picture's step from what was seen to what should be. `now`: what should be seen without the look ahead.
func _stepped(was: float, wanted: float, calm_s: float, now: float) -> float:
	if wanted >= was and calm_s < FADE_S:
		return was
	var gone := EvenFade.gone(was)
	var step := move_toward(gone, EvenFade.gone(wanted), _step_s / FADE_S)
	if EvenFade.gone(now) - gone > LATE_GAP:
		step = maxf(step, move_toward(gone, EvenFade.gone(now), _step_s / LATE_S))
	return EvenFade.seen(step)


# `ball`: INF where there is none.
func _seen_from(eye: Vector3, ball: Vector3) -> float:
	if _lying.is_valid() and _lying.call():
		return 1.0
	if not _drums.is_empty():
		return _drums_seen(eye, ball)
	if _post != Vector3.ZERO:
		return _post_seen(eye, ball, _ring.global_position, _ring.to_global(_post), _radius)
	return _compute_alpha(eye, ball)


func _compute_alpha(cam_pos: Vector3, ball_pos: Vector3) -> float:
	var center := _ring.global_position
	var normal := _ring.global_basis.z.normalized()
	var cam_center_d := cam_pos.distance_to(center)
	var has_ball := ball_pos.is_finite()
	if cam_center_d > _radius + DIST_WHOLE_M + 2.0 and not has_ball:
		return 1.0

	var to_cam := cam_pos - center
	var plane_z := to_cam.dot(normal)
	var in_plane := to_cam - normal * plane_z
	var radial_cam := in_plane.length()
	var rim_gap := absf(radial_cam - _radius)
	var rim_dist := sqrt(rim_gap * rim_gap + plane_z * plane_z)
	var by_dist := smoothstep(DIST_GONE_M, DIST_WHOLE_M, rim_dist)

	var by_occ := 1.0
	if has_ball:
		var seg := ball_pos - cam_pos
		var seg_len := seg.length()
		if seg_len > 0.05:
			var dir := seg / seg_len
			var denom := dir.dot(normal)
			if absf(denom) > 0.01:
				var t := (center - cam_pos).dot(normal) / denom
				# A ball that touches the rim from the front is still half behind it.
				var before := 1.0 - smoothstep(0.0, _ball_world.w + _radius * RIM, t - seg_len)
				if t > 0.0 and before > 0.0:
					var hit := cam_pos + dir * t
					var hit_r := (hit - center).length()
					var band_d := maxf(0.0, absf(hit_r - _radius) - _radius * RIM)
					by_occ = lerpf(1.0, lerpf(OCC_MIN_ALPHA, 1.0, smoothstep(0.0, OCC_MARGIN_M, band_d)), before)
			else:
				var t_near := clampf((center - cam_pos).dot(dir), 0.0, seg_len)
				var near_pt := cam_pos + dir * t_near
				var nr := near_pt - center
				var nz := nr.dot(normal)
				var np := (nr - normal * nz).length()
				var edge_d := sqrt(pow(maxf(0.0, absf(np - _radius) - _radius * RIM), 2.0) + nz * nz)
				by_occ = lerpf(OCC_MIN_ALPHA, 1.0, smoothstep(0.0, OCC_MARGIN_M, edge_d))

	return minf(by_dist, by_occ)


static func _post_seen(eye: Vector3, ball: Vector3, foot: Vector3, top: Vector3, radius: float) -> float:
	var off := eye.distance_to(Geometry3D.get_closest_point_to_segment(eye, foot, top)) - radius
	var by_dist := smoothstep(DIST_GONE_M, DIST_WHOLE_M, off)
	if not ball.is_finite() or off > eye.distance_to(ball) + OCC_MARGIN_M:
		return by_dist
	var pair := Geometry3D.get_closest_points_between_segments(eye, ball, foot, top)
	var beside := pair[0].distance_to(pair[1]) - radius
	# Beside the ball or behind it the post hides nothing. A ball that touches it from behind has it wholly before it.
	var before := smoothstep(0.0, _ball_world.w + radius, pair[0].distance_to(ball))
	return minf(by_dist, lerpf(1.0, lerpf(OCC_MIN_ALPHA, 1.0, smoothstep(0.0, OCC_MARGIN_M, beside)), before))


func _drums_seen(eye: Vector3, ball: Vector3) -> float:
	var from := _ring.to_local(eye)
	var to := _ring.to_local(ball) if ball.is_finite() else ball
	var seen := 1.0
	for drum in _drums:
		seen = minf(seen, smoothstep(DIST_GONE_M, DIST_WHOLE_M, _drum_gap(from, drum)))
		if not to.is_finite():
			continue
		var pair := Geometry3D.get_closest_points_between_segments(from, to, Vector3.UP * drum.y, Vector3.UP * drum.z)
		if pair[0].distance_to(pair[1]) > drum.x + OCC_MARGIN_M:
			continue
		var at := _drum_met(from, to, drum)
		# The ball in front of it is hidden by nothing. Once it is wholly in under it or behind it, it is.
		var before := smoothstep(0.0, _ball_world.w * 2.0, at.distance_to(to))
		seen = minf(seen, lerpf(1.0, lerpf(OCC_MIN_ALPHA, 1.0, smoothstep(0.0, OCC_MARGIN_M, _drum_gap(at, drum))), before))
	return seen


# How far a place is from a drum. In it: 0.
static func _drum_gap(at: Vector3, drum: Vector3) -> float:
	return Vector2(maxf(0.0, Vector2(at.x, at.z).length() - drum.x), maxf(0.0, maxf(drum.y - at.y, at.y - drum.z))).length()


# Where the line of sight comes nearest to a drum, or goes into it. Along a line the gap falls and then rises, so each
# round leaves out the third where it cannot be.
static func _drum_met(from: Vector3, to: Vector3, drum: Vector3) -> Vector3:
	var a := from
	var b := to
	for k in 12:
		var third := (b - a) / 3.0
		if _drum_gap(a + third, drum) <= _drum_gap(b - third, drum):
			b -= third
		else:
			a += third
	return a


func _apply(target: float) -> void:
	if target < (EXIT_FADE if _is_fading else ENTER_FADE):
		if not _is_fading:
			_begin()
		_alpha = target
	elif _is_fading:
		_end()
	else:
		# So little is gone that it still wears its own paint. The next step goes on from here.
		_alpha = target
		return
	for e in _entries:
		var view = e["view"]
		if is_instance_valid(view):
			view.set_instance_shader_parameter("hoop_alpha", _alpha)
			for paint: Material in e["faded"]:
				if paint is BaseMaterial3D:
					paint.albedo_color.a = _alpha
			if _is_fading:
				e["copies"][0].visible = _alpha > GONE
				# What sways takes them along.
				for copy: MeshInstance3D in e["copies"]:
					copy.transform = view.transform


func _begin() -> void:
	_is_fading = true
	for e in _entries:
		var view = e["view"]
		if not is_instance_valid(view):
			continue
		var depth := _copy_of(view, "_DepthPre")
		depth.material_override = _get_depth_mat(_later)
		depth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e["copies"] = [depth]
		if view.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			var shade := _copy_of(view, "_Shade")
			_dress(shade, e["opaque"], view.material_override != null)
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			e["copies"].append(shade)
		_dress(view, e["faded"], view.material_override != null)
	if _dark:
		_lay_dark()


func _end() -> void:
	_is_fading = false
	_alpha = 1.0
	for e in _entries:
		# A copy leaves the world with the view it hangs on, so it may be gone already.
		for copy: Variant in e["copies"]:
			if is_instance_valid(copy):
				var still: Node = copy
				still.queue_free()
		e["copies"] = []
		var view = e["view"]
		if is_instance_valid(view):
			_dress(view, e["opaque"], view.material_override != null)
	if _dark:
		_lay_dark()


# `one`: a single paint lies over the whole mesh.
static func _dress(view: MeshInstance3D, paints: Array, one: bool) -> void:
	if one:
		view.material_override = paints[0]
		return
	for i in paints.size():
		if paints[i] != null:
			view.set_surface_override_material(i, paints[i])


static func _copy_of(view: MeshInstance3D, suffix: String) -> MeshInstance3D:
	var copy := MeshInstance3D.new()
	copy.name = String(view.name) + suffix
	copy.mesh = view.mesh
	copy.transform = view.transform
	view.get_parent().add_child(copy)
	return copy


func _lay_dark() -> void:
	for e in _entries:
		if is_instance_valid(e["view"]):
			e["view"].material_overlay = _dark_mat(_is_fading) if _dark else null
