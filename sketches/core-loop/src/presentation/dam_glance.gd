extends Node

# Shots do not count on this Warden, and neither does the hook. Where one meets the drawn drum it glances off:
# a grey spark, a dull knock, and the slats shake. A shot is also seen to fly off again, from as far away as a player tries it.
# The drum hangs still, because it only swings from a blow.

signal ticked(at: Vector3)
signal thrown(at: Vector3)

const Dam := preload("res://src/combat/warden_dam.gd")
const Fx := preload("res://src/presentation/fx_library.gd")

# Automatic weapons do not rattle.
const PAUSE := 0.15
# About as fast as the pilots' shots fly.
const FLIGHT := 130.0
const SPARKS := 5
const GREY := Color("8d9499")
# World and enemies: what stands in the way takes the shot.
const IN_THE_WAY := 5
# Shots spread, so one aimed this close beside the shell still meets it.
const BESIDE := 3.0
# A gun is answered from here even where its bolts die sooner. A claw's sweep, which ends within `SWEEP`, is not.
const FAR := 90.0
const SWEEP := 25.0
const PUFF := 28
# Dull iron, as loud as the answer to a blow, from as far away as it can be shot at.
const DULL_DB := 8.0
# What flies off: metres long and thick at `NEAR` metres from the lens, larger further away, so it stays as large
# in the picture.
const STREAK := Vector2(5.0, 0.22)
const NEAR := 25.0
const FLIES := 0.32
const FLIES_MPS := 26.0
const PALE := Color("dfe3e0")
const DARK := Color("23282a")

var _w
var _drum: Node3D
var _sound: Callable
var _since := PAUSE
# Shots on their way: seconds left, the place on the drum, and the way a gun's shot flies off from it.
var _coming: Array[Dictionary] = []
var _streaks: Array[Node3D] = []
var _next := 0


func build(w, drum: Node3D, sound: Callable) -> void:
	_w = w
	_drum = drum
	_sound = sound
	if w.fleet == null:
		return
	w.fleet.events().shot_fired.connect(func(_weapon: String, from: Vector3, to: Vector3): _shot(from, to))
	# Two, because the first still flies when the next shot arrives.
	for i in 2:
		_streaks.append(_streak())


func pose(dt: float) -> void:
	_since += dt
	for shot in _coming:
		shot.left -= dt
	for shot in _coming.filter(func(shot): return shot.left <= 0.0):
		_tick(_drum.global_position + shot.at, shot.off)
	_coming.assign(_coming.filter(func(shot): return shot.left > 0.0))
	for streak in _streaks:
		if streak.visible:
			var left: float = streak.get_meta("left") - dt
			streak.set_meta("left", left)
			streak.visible = left > 0.0
			streak.global_position -= streak.global_basis.z * FLIES_MPS * dt


# The streaks in flight.
func flying() -> Array[Node3D]:
	var out: Array[Node3D] = []
	out.assign(_streaks.filter(func(streak): return streak.visible))
	return out


# The rope flies to `at` and drops. On the drum's shell it finds nothing to hold and glances off as well.
func hook(at: Vector3, seconds: float) -> void:
	var ctx = _w.fleet.ctx
	var ball: Vector3 = ctx.player.shown_position()
	if ctx.root.get("presentation") != null:
		ctx.root.presentation.line_view.throw_to(at, seconds)
	thrown.emit(at)
	_meets(ball, at + ball.direction_to(at) * 0.2, ball.distance_to(at) / seconds)


func _shot(from: Vector3, to: Vector3) -> void:
	var way := from.direction_to(to)
	_meets(from, from + way * FAR if from.distance_to(to) > SWEEP else to, FLIGHT, BESIDE)


func _meets(from: Vector3, to: Vector3, speed: float, beside := 0.0) -> void:
	# The torn-off drum outlives its Warden.
	if not is_instance_valid(_w) or _w.hp <= 0.0:
		return
	var at := _crossing(from, to, beside)
	if not at.is_finite():
		return
	var ray := PhysicsRayQueryParameters3D.create(from, at, IN_THE_WAY)
	if _w.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		_coming.append({"left": from.distance_to(at) / speed, "at": at - _drum.global_position,
			"off": _off(from.direction_to(to), _drum.global_position.direction_to(at)) if beside > 0.0 else Vector3.ZERO})


# Where the line from `from` to `to` enters the drum, or the shell's nearest place when it passes no more than
# `beside` from it, or infinity.
func _crossing(from: Vector3, to: Vector3, beside: float) -> Vector3:
	var drum := _drum.global_position
	var hit := Geometry3D.segment_intersects_sphere(from, to, drum, Dam.CORE_RADIUS)
	if not hit.is_empty():
		return hit[0]
	var near := Geometry3D.get_closest_point_to_segment(drum, from, to)
	return drum + drum.direction_to(near) * Dam.CORE_RADIUS if near.distance_to(drum) < Dam.CORE_RADIUS + beside else Vector3.INF


# Across the player's view and a little back: straight back, they would see only its end.
static func _off(way: Vector3, shell: Vector3) -> Vector3:
	var aside := shell.slide(way)
	return ((aside.normalized() if aside.length() > 0.2 else Vector3.UP) - way * 0.35).normalized()


func _tick(at: Vector3, off: Vector3) -> void:
	if _since < PAUSE:
		return
	_since = 0.0
	Fx.burst(_drum, "brass_spark", at, SPARKS, GREY, _drum.global_position.direction_to(at), true)
	if off != Vector3.ZERO:
		Fx.burst(_drum, "slam_dust", at, PUFF, GREY, off, true)
		_fly(at, off)
	_sound.call("anchor_clunk", at, 1.4)
	_sound.call("clank", at, 0.62, DULL_DB)
	ticked.emit(at)


func _fly(at: Vector3, off: Vector3) -> void:
	var lens := _drum.get_viewport().get_camera_3d()
	var large := maxf(1.0, lens.global_position.distance_to(at) / NEAR) if lens != null else 1.0
	var streak := _streaks[_next]
	_next = (_next + 1) % _streaks.size()
	streak.global_transform = Transform3D(Basis.looking_at(off, Vector3.RIGHT if absf(off.y) > 0.9 else Vector3.UP).scaled_local(Vector3.ONE * large), at)
	streak.set_meta("left", FLIES)
	streak.show()


# A pale trail with a dark rim, so it shows before the sky, the dam and the drum alike. It starts on the shell,
# thin and faint, and is thickest at its tip.
func _streak() -> Node3D:
	var out := Node3D.new()
	out.top_level = true
	out.visible = false
	for layer in [[STREAK.y * 2.0, DARK, BaseMaterial3D.CULL_FRONT], [STREAK.y, PALE, BaseMaterial3D.CULL_BACK]]:
		var trail := CylinderMesh.new()
		trail.height = STREAK.x
		trail.top_radius = layer[0] * 0.5
		trail.bottom_radius = layer[0] * 0.15
		trail.radial_segments = 6
		var fade := GradientTexture2D.new()
		fade.gradient = Gradient.new()
		fade.gradient.colors = PackedColorArray([layer[1], layer[1], Color(layer[1], 0.0)])
		fade.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		# A cylinder's side is the upper half of its picture.
		fade.fill_to = Vector2(0.0, 0.5)
		fade.width = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = fade
		mat.cull_mode = layer[2]
		mat.render_priority = out.get_child_count()
		var view := MeshInstance3D.new()
		view.mesh = trail
		view.material_override = mat
		view.rotation.x = -PI * 0.5
		view.position.z = -STREAK.x * 0.5
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(view)
	_drum.add_child(out)
	return out
