extends Node3D

# How the ride's flood looks and sounds: the water sheets, the spray at its head and over the rims in front of it, the
# water off the broken edge, and the splash where it runs past a ball. It reads the ride and changes nothing in it.

const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const WATER := preload("res://src/world/trough_water.gdshader")
const FALL := preload("res://src/world/trough_fall.gdshader")

# Water bursts over the rims this far in front of the head, so the rider sees it overtake before it arrives.
const RIM_AHEAD_M := 26.0
const HEARD_FROM_M := 170.0
const HEAD_UP_M := 2.5
# The broken edge drips from the moment it breaks, and pours while the flood goes over it.
const DRIP := 0.4
const FALL_MPS := 7.0
const FALL_GRAVITY := 14.0
const FALL_STEPS := 14
# How much faster than the ball the water has to run before it splashes past it.
const SPLASH_SLIP_MPS := 6.0
const SPLASH_AGAIN_S := 4.0

var _trough: Trough
var _shell: ShaderMaterial
var _sheets: Array[MeshInstance3D] = []
var _fall: MeshInstance3D
var _head: Node3D
var _rims: Array[Node3D] = []
var _lip: Node3D
var _splash: Node3D
var _flow := 0.0
var _was_caught := false
var _splash_wait := 0.0


# The curtain off the broken edge: UV holds [-1 to 1 across, metres fallen], UV2.x how high over the floor it leaves.
static func fall_sheet(of: Trough, drop_m: float) -> Array:
	var d := of.spans[of.break_span].x
	var edge := of.ring(d)
	var along := of.line.tangent(d)
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var floor_y := of.line.at(d).y
	var last := sqrt(2.0 * drop_m / FALL_GRAVITY)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var heights := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in FALL_STEPS + 1:
		var time := last * j / FALL_STEPS
		var fallen := 0.5 * FALL_GRAVITY * time * time
		for k in edge.size():
			points.append(edge[k] + flat * FALL_MPS * time + Vector3.DOWN * fallen)
			normals.append(flat)
			uvs.append(Vector2(float(k) / (edge.size() - 1) * 2.0 - 1.0, fallen))
			heights.append(Vector2(edge[k].y - floor_y, 0.0))
			if j > 0 and k > 0:
				var b := j * edge.size() + k
				var a := b - edge.size()
				indices.append_array([a - 1, b - 1, a, a, b - 1, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = heights
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


# `sheets`: the water on the trough, then the water on the ground below it. `fall` may be null.
func setup(of: Trough, sheets: Array, fall: Mesh, shell: ShaderMaterial) -> void:
	name = "Flood"
	_trough = of
	_shell = shell
	for i in 2:
		var water := ShaderMaterial.new()
		water.shader = WATER
		water.set_shader_parameter("radius_m", of.radius)
		water.set_shader_parameter("flat_m", of.flat)
		water.set_shader_parameter("body_m", TroughRide.BODY_M)
		water.set_shader_parameter("crest_deep_m", TroughRide.CREST_M)
		water.set_shader_parameter("body_deep_m", TroughRide.BODY_DEEP_M)
		water.set_shader_parameter("tongue_m", TroughRide.SURF_AHEAD_M)
		water.set_shader_parameter("wide_half_m", TroughRide.GROUND_HALF_M)
		water.set_shader_parameter("wide_until_m", of.mouth_m + of.mouth_len_m if i == 0 else 1e6)
		if i == 0 and of.break_span >= 0:
			water.set_shader_parameter("gap_m", of.spans[of.break_span])
		_sheets.append(_view(["TroughWater", "GroundWater"][i], sheets[i], water))
	if fall != null:
		var curtain := ShaderMaterial.new()
		curtain.shader = FALL
		_fall = _view("Fall", fall, curtain)
		_lip = _anchor("spill_surge_lip")
		_lip.position = of.line.at(of.spans[of.break_span].x) + Vector3.DOWN * 3.0
		_lip.basis = _facing(of.line.tangent(of.spans[of.break_span].x))
	_head = _anchor("spill_surge_head")
	_rims = [_anchor("spill_surge_rim"), _anchor("spill_surge_rim")]
	_splash = _anchor("spill_surge_ball")
	show_ride(null, Vector3.ZERO, Vector3.ZERO, 0.0)


func _view(title: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = title
	view.mesh = mesh
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.extra_cull_margin = 24.0
	add_child(view)
	return view


func _anchor(set_id: String) -> Node3D:
	var out := Anchor.make(set_id)
	add_child(out)
	return out


static func _facing(along: Vector3) -> Basis:
	return Basis(Vector3.UP.cross(along).normalized(), along.cross(Vector3.UP.cross(along)).normalized(), along.normalized())


# Follows the ride for one drawn frame. A null ride is a dry trough.
func show_ride(ride: TroughRide, ball: Vector3, velocity: Vector3, delta: float) -> void:
	var live := ride != null and ride.phase == TroughRide.RUNNING
	for i in 2:
		_sheets[i].material_override.set_shader_parameter("front_m", ride.front if live and (i == 1) == ride.on_ground_line else -1.0)
	_shell.set_shader_parameter("front_m", ride.trough_front if live else -1e4)
	_show_head(ride if live and ride.front < ride.line().total else null, ball)
	_show_fall(ride, live, delta)
	_show_splash(ride if live else null, ball, velocity, delta)


func _show_head(ride: TroughRide, ball: Vector3) -> void:
	if ride == null:
		for anchor in [_head] + _rims:
			anchor.set_level(0.0, true)
		return
	var over := ride.line()
	var near := 1.0 - clampf(absf(over.locate(ball).x - ride.front) / HEARD_FROM_M, 0.0, 1.0)
	_head.transform = Transform3D(_facing(over.tangent(ride.front)), over.at(ride.front) + Vector3.UP * HEAD_UP_M)
	_head.set_level(near)
	var d := minf(ride.front + RIM_AHEAD_M, over.total)
	var arcs := _trough.arcs(d)
	for i in 2:
		var way := i * 2.0 - 1.0
		var at := over.at(d) + over.side(d) * TroughRide.GROUND_HALF_M * way if ride.on_ground_line else _trough.on_wall(d, arcs[i] * way)
		_rims[i].transform = Transform3D(_facing(over.tangent(d)), at)
		_rims[i].set_level(near, d < _trough.mouth_m)


func _show_fall(ride: TroughRide, live: bool, delta: float) -> void:
	if _fall == null:
		return
	var want := 0.0
	if live and ride.fallen[_trough.break_span] == 1:
		var back := ride.trough_front - _trough.spans[_trough.break_span].x
		want = maxf(DRIP, TroughRide.depth_behind(back) / TroughRide.BODY_DEEP_M) if back < TroughRide.BODY_M else 0.0
	_flow = move_toward(_flow, minf(want, 1.0), delta * 1.5)
	_fall.material_override.set_shader_parameter("flow", _flow)
	_lip.set_level(_flow, _flow < 0.02)


func _show_splash(ride: TroughRide, ball: Vector3, velocity: Vector3, delta: float) -> void:
	_splash_wait -= delta
	var caught := ride != null and ride.caught
	var along := ride.line().tangent(ride.line().locate(ball).x) if caught else Vector3.BACK
	var slip := TroughRide.FRONT_MPS - velocity.dot(along)
	if caught and not _was_caught and _splash_wait <= 0.0:
		_splash_wait = SPLASH_AGAIN_S
		WorldFx.fire("ball_splash", ball)
	_was_caught = caught
	_splash.transform = Transform3D(_facing(along), ball)
	_splash.set_level(clampf(slip / TroughRide.FRONT_MPS, 0.0, 1.0), not caught or slip < SPLASH_SLIP_MPS)
