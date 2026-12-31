extends Node3D

# How the ride's flood looks and sounds: the water sheets, the spray at its head and over the rims in front of it, the
# water off the broken edge, and the splash where it runs past a ball. It reads the ride and changes nothing in it.

const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const FloodDrift := preload("res://src/presentation/flood_drift.gd")
const WATER := preload("res://src/world/trough_water.gdshader")
const FALL := preload("res://src/world/trough_fall.gdshader")

# Water bursts over the rims this far in front of the head, so the rider sees it overtake before it arrives.
const RIM_AHEAD_M := 26.0
# The spray of the head and the jets on the rims take turns, one a frame, the head every other time, unless the water has run
# this much further since.
const TURNS := [0, 1, 0, 2]
const LAGS_M := 3.0
const HEARD_FROM_M := 170.0
# The spray leaves the crest this far over the boards, and leans up the outside wall with it.
const HEAD_UP_M := 3.9
const HEAD_BACK_M := 2.0
# The broken edge drips from the moment it breaks, and pours while the flood goes over it.
const DRIP := 0.4
# How much faster than the ball the water has to run before it splashes past it.
const SPLASH_SLIP_MPS := 6.0
const SPLASH_AGAIN_S := 4.0
const LIFT_IDLE := 0.35
# Behind its head the water runs this fast, as trough_water.gdshader draws it.
const FLOW_MPS := 24.0
# So far back that not even the foam ahead of the water is to be seen.
const DRY_M := -1e4
# Where the bridge's joints burst, as a share of the way over it, how long after the first leg, and for how long.
const DUST_AT: Array[float] = [0.75, 0.92, 0.52]
const DUST_S: Array[float] = [0.0, 0.35, 0.7]
const DUST_FOR_S := 1.8
# trough_shell.gdshader holds the lean of the fast water at the start of each of this many stretches of this length.
const LEANS := 90
const LEAN_CELL_M := 12.0

var _trough: Trough
var _shell: ShaderMaterial
var _sheets: Array[MeshInstance3D] = []
var _fall: MeshInstance3D
var _told: Array[Dictionary] = [{}, {}]
var _drift: FloodDrift
var _head: Node3D
var _rims: Array[Node3D] = []
var _placed_m := [INF, INF, INF]
var _turn := 0
var _lip: Node3D
var _splash: Node3D
var _dust: Array[Node3D] = []
var _way_back: Node3D
var _flow := 0.0
var _slip := 0.0
var _was_caught := false
var _splash_wait := 0.0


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
			water.set_shader_parameter("bow_span", of.bow_span())
			water.set_shader_parameter("bow_m", Vector2(of.sag_m, of.lip_m))
		_sheets.append(_view(["TroughWater", "GroundWater"][i], sheets[i], water))
	var leans := PackedFloat32Array()
	for i in LEANS:
		leans.append(of.lean(minf(i * LEAN_CELL_M, of.line.total)))
	shell.set_shader_parameter("leans", leans)
	for row: Array in [["radius_m", of.radius], ["flat_m", of.flat], ["crest_deep_m", TroughRide.CREST_M], ["body_deep_m", TroughRide.BODY_DEEP_M]]:
		shell.set_shader_parameter(row[0], row[1])
	_drift = FloodDrift.new()
	_drift.setup(of, shell.get_shader_parameter("boards_ah"))
	add_child(_drift)
	if fall != null:
		var curtain := ShaderMaterial.new()
		curtain.shader = FALL
		_fall = _view("Fall", fall, curtain)
		_lip = _anchor("spill_surge_lip")
		_lip.position = of.line.at(of.spans[of.break_span].x) + Vector3.DOWN * 3.0
		_lip.basis = _facing(of.line.tangent(of.spans[of.break_span].x))
		for d: float in DUST_AT:
			var puff := _anchor("spill_bridge")
			var at := lerpf(of.spans[of.break_span - 1].x, of.spans[of.break_span].y, d)
			var way := of.inner_side() * 2.0 - 1.0
			puff.transform = Transform3D(_facing(of.line.side(at) * way), of.on_wall(at, of.arcs(at)[0 if way < 0.0 else 1] * way * 0.8))
			_dust.append(puff)
	_head = _anchor("spill_surge_head")
	_rims = [_anchor("spill_surge_rim"), _anchor("spill_surge_rim")]
	_splash = _anchor("spill_surge_ball")
	_way_back = _anchor("spill_surge_lift")
	show_lift(Vector3.INF, false)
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


# Setting an anchor walks through all its emitters, so it only hears what changes.
static func _tell(anchor: Node3D, level: float, paused := false) -> void:
	var ends := level <= 0.0 or level >= 1.0
	var was: float = anchor.get(&"level")
	if anchor.get(&"paused") != paused or absf(was - clampf(level, 0.0, 1.0)) > (0.0 if ends else 0.01):
		anchor.set_level(level, paused)


# Follows the ride for one drawn frame. A null ride is a dry trough.
func show_ride(ride: TroughRide, ball: Vector3, velocity: Vector3, delta: float) -> void:
	var live := ride != null and ride.phase == TroughRide.RUNNING
	for i in 2:
		_wet(i, "front_m", _front_of(i, ride) if live else DRY_M)
	_wet(0, "gone_m", _gone(ride) if live else Vector2.ZERO)
	_shell.set_shader_parameter("front_m", ride.trough_front if live else DRY_M)
	var at_m := 0.0
	if live:
		at_m = ride.line().locate(ball).x
		var slip := velocity.dot(ride.line().tangent(at_m)) - FLOW_MPS
		_slip = lerpf(_slip, slip, 1.0 - exp(-4.0 * delta))
		for i in 2 if ride.on_ground_line else 1:
			_sheets[i].material_override.set_shader_parameter("slip_mps", _slip)
			_sheets[i].material_override.set_shader_parameter("ball_back_m", ride.front - at_m)
	if live:
		_drift.show_ride(ride, ball, at_m, delta)
	elif not _drift.is_still():
		_drift.still()
	_show_head(ride if live and ride.front < ride.line().total else null, at_m)
	_show_fall(ride, live, delta)
	_show_dust(ride)
	_show_splash(ride if live else null, ball, at_m, velocity, delta)


# A setting costs the same whether it changes or not, so the water only hears what does.
func _wet(sheet: int, what: StringName, value: Variant) -> void:
	if _told[sheet].get(what) != value:
		_told[sheet][what] = value
		_sheets[sheet].material_override.set_shader_parameter(what, value)


# Where the water of a sheet starts. The flood in the trough runs on after the ball has gone on below, as long as any of it stands.
func _front_of(sheet: int, ride: TroughRide) -> float:
	if sheet == 1:
		return ride.front if ride.on_ground_line else DRY_M
	return ride.trough_front if not ride.on_ground_line or ride.standing() > 0 else DRY_M


# The stretch of the trough that has come down. Below, the water at the mouth belongs to the other sheet.
func _gone(ride: TroughRide) -> Vector2:
	return Vector2(0.0 if ride.on_ground_line else _trough.spans[0].x, ride.gone_until())


func _show_head(ride: TroughRide, ball_m: float) -> void:
	if ride == null:
		_placed_m.fill(INF)
		for anchor in [_head] + _rims:
			_tell(anchor, 0.0, true)
		return
	var over := ride.line()
	var near := 1.0 - clampf(absf(ball_m - ride.front) / HEARD_FROM_M, 0.0, 1.0)
	_turn = (_turn + 1) % TURNS.size()
	if _is_due(0, ride.front):
		var crest := maxf(ride.front - HEAD_BACK_M, 0.0)
		var facing := _facing(over.tangent(crest))
		var lean := 0.0 if ride.on_ground_line else _trough.lean(crest)
		var foot := over.at(crest) if ride.on_ground_line else _trough.on_wall(crest, lean)
		var off_wall := Vector3.UP * cos(lean) - over.side(crest) * sin(lean)
		_head.transform = Transform3D(facing.rotated(facing.z, lean * signf(over.side(crest).dot(facing.x))), foot + off_wall * HEAD_UP_M)
		_tell(_head, near)
	var d := minf(ride.front + RIM_AHEAD_M, over.total)
	for i in 2:
		if not _is_due(i + 1, ride.front):
			continue
		var way := i * 2.0 - 1.0
		var at := over.at(d) + over.side(d) * TroughRide.GROUND_HALF_M * way if ride.on_ground_line else _trough.on_wall(d, _trough.arcs(d)[i] * way)
		_rims[i].transform = Transform3D(_facing(over.tangent(d)), at)
		_tell(_rims[i], near, d < _trough.mouth_m)


func _is_due(part: int, front: float) -> bool:
	if TURNS[_turn] != part and absf(front - _placed_m[part]) < LAGS_M:
		return false
	_placed_m[part] = front
	return true


func _show_fall(ride: TroughRide, live: bool, delta: float) -> void:
	if _fall == null:
		return
	var want := 0.0
	if live and ride.fallen[_trough.break_span] == 1 and ride.fallen[_trough.break_span - 1] == 0:
		var back := ride.trough_front - _trough.spans[_trough.break_span].x
		want = maxf(DRIP, TroughRide.depth_behind(back) / TroughRide.BODY_DEEP_M) if back < TroughRide.BODY_M else 0.0
	_flow = move_toward(_flow, minf(want, 1.0), delta * 1.5)
	_fall.material_override.set_shader_parameter("flow", _flow)
	_tell(_lip, _flow, _flow < 0.02)


# Dust bursts out of the joints of the bridge, over the rim on the side the rider sees.
func _show_dust(ride: TroughRide) -> void:
	for i in _dust.size():
		var late := ride.breaking_s - DUST_S[i] if ride != null and ride.breaking_s >= 0.0 else -1.0
		_tell(_dust[i], clampf(1.0 - late / DUST_FOR_S, 0.0, 1.0) if late >= 0.0 else 0.0, late < 0.0 or late > DUST_FOR_S)


func _show_splash(ride: TroughRide, ball: Vector3, ball_m: float, velocity: Vector3, delta: float) -> void:
	_splash_wait -= delta
	var caught := ride != null and ride.caught
	var along := ride.line().tangent(ball_m) if caught else Vector3.BACK
	var slip := TroughRide.FRONT_MPS - velocity.dot(along)
	if caught and not _was_caught and _splash_wait <= 0.0:
		_splash_wait = SPLASH_AGAIN_S
		WorldFx.fire("surge_splash", ball)
	_was_caught = caught
	if caught:
		_splash.transform = Transform3D(_facing(along), ball)
	_tell(_splash, clampf(slip / TroughRide.FRONT_MPS, 0.0, 1.0), not caught or slip < SPLASH_SLIP_MPS)


# The deck bends while the bridge breaks, and the water on it and off its edge goes with it.
func show_bow(sag: float, tip: float) -> void:
	if _fall != null:
		var up_m := _trough.bow(_trough.spans[_trough.break_span].x, sag, tip)
		_sheets[0].material_override.set_shader_parameter("bow", Vector2(sag, tip))
		_fall.position.y = up_m
		_lip.position.y = _trough.line.at(_trough.spans[_trough.break_span].x).y - 3.0 + up_m


# The lift that throws back onto the trough blows a tall plume, so a rider who fell out sees and hears where it stands.
# `at` is INF for a lift that throws nobody. It blows full while `wanted`.
func show_lift(at: Vector3, wanted: bool) -> void:
	var armed := at != Vector3.INF
	if armed:
		_way_back.position = at
	_tell(_way_back, (1.0 if wanted else LIFT_IDLE) if armed else 0.0, not armed)


# 0 to 1: how high the lift's plume stands.
func plume() -> float:
	return 0.0 if _way_back.paused else _way_back.level


# Nothing drifts, sprays, pours or roars.
func still() -> bool:
	return _drift.is_still() and ([_head, _splash] + _rims + ([_lip] if _lip != null else [])).all(func(a: Node3D) -> bool: return a.get(&"paused"))


# 0 to 1: how much of its roar and spray the head of the water has now.
func roar() -> float:
	return _head.level


# Where the jets over the two rims stand.
func boards() -> Array[Transform3D]:
	return _drift.boards()


# How far behind the front the water takes the ball to be, below 0 while it has yet to come.
func ball_back() -> float:
	var water: ShaderMaterial = _sheets[0].material_override
	return water.get_shader_parameter("ball_back_m")


func jets() -> Array:
	return _rims.map(func(a): return a.position)


# 0 to 1: how much water leaves the broken edge.
func pour() -> float:
	return _flow
