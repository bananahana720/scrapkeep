extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Icons := preload("res://src/ui/icons.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")

const GRAVITY := 26.0
const BLAST_RADIUS := 3.6
const DAMAGE := 12.0
const SHOVE := 5.0
const HIT_RADIUS := 0.9
const SHELL_RADIUS := 0.75
const RETURN_FLIGHT := 0.9
const COVER_CLEAR_SECONDS := 0.15
const COVER_MASK := 1
const COVER_SEAT_BAND := 0.25
const RIM_SIZE := 3.6
const RIM_PING := "vault_rise"
const RIM_PING_DB := -2.0
const MORTAR_MODEL_PATH := "res://assets/models/vfx/ordnance_lobber_mortar.glb"

signal hit_player(amount: float, shove: Vector3)
signal exploded(at: Vector3, radius: float, hit: bool)
signal returned_landed(shell: Node3D)
signal hit_friend(friend: Node3D)

var target
var terrain
var world_root: Node
var live := Callable()
var lobber: Node3D
## What flies instead of a shell, set before setup(). Empty for a shell.
var thing: Mesh
var claim_cluster_hit := Callable()
var origin := Vector3.ZERO
var landing := Vector3.ZERO
var flight := 1.9
var launch := Vector3.ZERO
var ring: Node3D
var returned := false
var covered := false
var rim_cue_enabled := true
var pings := 0

# Cached meshes and materials prevent per-volley shader compile hitches.
static var _shell_mesh: ArrayMesh
static var _shell_body_mat: Material
static var _shell_band_mat: StandardMaterial3D
static var _returned_body_mat: StandardMaterial3D
static var _returned_band_mat: StandardMaterial3D
static var _trail_mesh: ArrayMesh
static var _trail_mat: StandardMaterial3D
static var _returned_trail_mat: StandardMaterial3D
static var _rim_quad: QuadMesh
static var _held_rim: StandardMaterial3D


static func reset_for_tests() -> void:
	_shell_mesh = null
	_shell_body_mat = null
	_shell_band_mat = null
	_returned_body_mat = null
	_returned_band_mat = null
	_trail_mesh = null
	_trail_mat = null
	_returned_trail_mat = null
	_rim_quad = null
	_held_rim = null

var _age := 0.0
var _shell_pivot: Node3D
var _shell: MeshInstance3D
var _stones := false
var _trail: MeshInstance3D
var _spin_angle := 0.0
var _rim: MeshInstance3D
var _rim_material: StandardMaterial3D
var _pinged := false
var _rim_clock := 0.0


static func lob_velocity(from: Vector3, to: Vector3, seconds: float) -> Vector3:
	var v := (to - from) / seconds
	v.y += 0.5 * GRAVITY * seconds
	return v


func setup(target_ref, terrain_ref, root_ref: Node, live_ref: Callable, from: Vector3, to: Vector3, seconds: float,
		lobber_ref: Node3D = null, cover_ref := false) -> void:
	covered = cover_ref
	target = target_ref
	terrain = terrain_ref
	world_root = root_ref
	live = live_ref
	lobber = lobber_ref
	origin = from
	landing = to
	flight = seconds
	launch = lob_velocity(from, to, seconds)
	add_to_group("enemy_shot")
	position = from
	_ensure_visual_assets()
	_shell_pivot = Node3D.new()
	_shell_pivot.name = "ShellPivot"
	add_child(_shell_pivot)
	# A built machine throws what lay in its tool.
	var machine = lobber.get("machine") if is_instance_valid(lobber) else null
	_shell = machine.shot() if machine != null and thing == null else null
	if thing != null:
		_shell = MeshInstance3D.new()
		_shell.mesh = thing
	_stones = _shell != null
	if not _stones:
		_shell = MeshInstance3D.new()
		_shell.mesh = _shell_mesh
	_shell.name = "MortarShell"
	_apply_shell_materials(false)
	_shell_pivot.add_child(_shell)
	_trail = MeshInstance3D.new()
	_trail.name = "VelocityTrail"
	_trail.mesh = _trail_mesh
	_trail.material_override = _trail_mat
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell_pivot.add_child(_trail)
	_orient_shell(launch, 0.0)
	_build_rim()
	ring = Telegraph.ring(root_ref, terrain_ref, Threat.Type.PROJECTILE, to, BLAST_RADIUS)
	ring.set_flight(from, Threat.lob_bump(GRAVITY, seconds))


func bat() -> bool:
	if returned or _age >= flight:
		return false
	returned = true
	var home := origin
	if is_instance_valid(lobber) and not lobber.is_dead():
		home = lobber.global_position
	var to := Vector3(home.x, terrain.height(home.x, home.z), home.z)
	origin = position
	landing = to
	flight = RETURN_FLIGHT
	_age = 0.0
	launch = lob_velocity(origin, landing, flight)
	_apply_shell_materials(true)
	if is_instance_valid(_trail):
		_trail.material_override = _returned_trail_mat
	_orient_shell(launch, 0.0)
	if is_instance_valid(ring):
		ring.queue_free()
	# Only says where the sent-back shell comes down.
	ring = Telegraph.own_ring(world_root, terrain, to, BLAST_RADIUS, 3.5, Palette.AMBER, Threat.Type.PROJECTILE)
	ring.set_flight(origin, Threat.lob_bump(GRAVITY, flight))
	return true


func _physics_process(delta: float) -> void:
	if live.is_valid() and not live.call():
		return
	var before := position
	_age = minf(_age + delta, flight)
	position = origin + launch * _age + Vector3.DOWN * 0.5 * GRAVITY * _age * _age
	_orient_shell(launch + Vector3.DOWN * GRAVITY * _age, delta)
	if covered and not returned and _age < flight and _age > COVER_CLEAR_SECONDS and _burst_on_cover(before):
		return
	if not returned and _age > COVER_CLEAR_SECONDS and _burst_on_hooked(before):
		return
	_step_rim(delta)
	if is_instance_valid(ring):
		ring.set_progress(_age / flight)
	if _age < flight:
		return
	if returned:
		returned_landed.emit(self)
		exploded.emit(landing, BLAST_RADIUS, false)
		queue_free()
		return
	var hit := false
	if is_instance_valid(ring) and target != null and ring.contains(target.ball_position()) \
			and (not claim_cluster_hit.is_valid() or claim_cluster_hit.call()):
		hit = true
		var away: Vector3 = target.ball_position() - landing
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.ZERO
		hit_player.emit(DAMAGE, away * SHOVE + Vector3.UP * 3.0)
	exploded.emit(landing, BLAST_RADIUS, hit)
	queue_free()


# It bursts where it flies and hurts nobody. One the pilot has sent back flies on.
func call_off() -> void:
	if returned or is_queued_for_deletion():
		return
	exploded.emit(position, BLAST_RADIUS, false)
	queue_free()


# The ball can hold a machine up as a shield.
func _burst_on_hooked(from: Vector3) -> bool:
	var friend := OnTheHook.caught(target)
	if friend == null or not OnTheHook.in_the_way(friend, from, position, SHELL_RADIUS):
		return false
	hit_friend.emit(friend)
	exploded.emit(position, BLAST_RADIUS, false)
	if is_instance_valid(ring):
		ring.queue_free()
	queue_free()
	return true


func _burst_on_cover(from: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var query := PhysicsRayQueryParameters3D.create(from, position, COVER_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var at: Vector3 = hit["position"]
	if Vector2(at.x - landing.x, at.z - landing.z).length() <= BLAST_RADIUS:
		return false
	if is_instance_valid(ring) and at.y <= ring.center.y + COVER_SEAT_BAND:
		return false
	exploded.emit(at, BLAST_RADIUS, false)
	if is_instance_valid(ring):
		ring.queue_free()
	queue_free()
	return true


func ball_can_reach() -> bool:
	if returned or target == null or _age >= flight or not target.has_method("planar_velocity"):
		return false
	if target.has_method("speed_tier") and target.speed_tier() < SpeedTier.CRUISE:
		return false
	var ball: Vector3 = target.ball_position()
	var heading: Vector3 = target.planar_velocity()
	var speed := Vector2(heading.x, heading.z).length()
	if speed < 0.01:
		return false
	var away := Vector2(ball.x - landing.x, ball.z - landing.z).length()
	return away / speed < flight - _age


func rim_on() -> bool:
	return rim_cue_enabled and ball_can_reach()


func rim_visible() -> bool:
	return _rim != null and _rim.visible


func rim_color() -> Color:
	var color := _rim_material.albedo_color
	color.a = 1.0
	return color


static func _rim_paint() -> StandardMaterial3D:
	var paint := Palette.solid(EventKinds.state_color("will_break"), 0.0, false)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.billboard_keep_scale = true
	paint.no_depth_test = true
	paint.albedo_texture = Icons.shape("ring")
	return paint


static func _rim_mesh() -> QuadMesh:
	if _rim_quad == null:
		_rim_quad = QuadMesh.new()
		_rim_quad.size = Vector2.ONE * RIM_SIZE
	return _rim_quad


# A shell on its way out and one knocked back, each with its trail, and the ring that says "hit it now".
static func warm_views() -> Array[Node3D]:
	_ensure_visual_assets()
	var out: Array[Node3D] = []
	for paints: Array in [[_shell_body_mat, _shell_band_mat], [_returned_body_mat, _returned_band_mat]]:
		var shell := MeshInstance3D.new()
		shell.mesh = _shell_mesh
		for i in mini(_shell_mesh.get_surface_count(), paints.size()):
			shell.set_surface_override_material(i, paints[i])
		out.append(shell)
	for row: Array in [[_trail_mesh, _trail_mat], [_trail_mesh, _returned_trail_mat], [_rim_mesh(), _rim_paint()]]:
		var view := MeshInstance3D.new()
		view.mesh = row[0]
		view.material_override = row[1]
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(view)
	return out


# What a built machine throws, knocked back. Nothing where the machine throws an ordinary shell.
static func warm_load(machine) -> MeshInstance3D:
	var stones: MeshInstance3D = machine.shot() if machine != null and machine.has_method("shot") else null
	if stones != null:
		_ensure_visual_assets()
		stones.material_override = _returned_body_mat
	return stones


func _build_rim() -> void:
	_rim_material = _rim_paint()
	if _held_rim == null:
		_held_rim = _rim_material
	_rim = MeshInstance3D.new()
	_rim.name = "BatRim"
	_rim.mesh = _rim_mesh()
	_rim.material_override = _rim_material
	_rim.visible = false
	add_child(_rim)


func _step_rim(delta: float) -> void:
	var on := rim_on()
	_rim.visible = on
	if not on:
		_rim_clock = 0.0
		return
	var row := EventKinds.state_row("will_break")
	var color := EventKinds.state_color("will_break")
	if String(row.get("motion", "none")) == "pulse":
		_rim_clock += delta
		color.a = 0.8 + 0.2 * sin(TAU * 2.0 * _rim_clock)
	_rim_material.albedo_color = color
	if not _pinged:
		_pinged = true
		pings += 1
		_ping()


func _ping() -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = SfxBank.stream(RIM_PING)
	player.volume_db = SfxBank.trim_db(RIM_PING) + RIM_PING_DB
	player.bus = "SfxWarn" if AudioServer.get_bus_index("SfxWarn") >= 0 else "SFX"
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _exit_tree() -> void:
	if is_instance_valid(ring):
		ring.queue_free()


static func _load_mortar_glb_mesh() -> ArrayMesh:
	if not ResourceLoader.exists(MORTAR_MODEL_PATH):
		return null
	var packed := ResourceLoader.load(MORTAR_MODEL_PATH) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	var found: ArrayMesh = null
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh is ArrayMesh and mi.mesh.get_surface_count() >= 2:
			found = mi.mesh as ArrayMesh
			break
	inst.free()
	return found


static func _ensure_visual_assets() -> void:
	if _shell_mesh == null:
		_shell_mesh = _load_mortar_glb_mesh()
		if _shell_mesh == null:
			_shell_mesh = _build_mortar_mesh()
	if _shell_body_mat == null:
		var body_mat := Palette.solid(Palette.HAZARD, Enemy.FlashGuard.spike(0.8, 5.8))
		body_mat.roughness = 0.22
		body_mat.metallic = 0.28
		body_mat.rim_enabled = true
		body_mat.rim = 0.85
		body_mat.rim_tint = 0.65
		_shell_body_mat = body_mat
	if _shell_band_mat == null:
		_shell_band_mat = Palette.solid(Palette.HAZARD, Enemy.FlashGuard.spike(0.7, 1.45))
	if _returned_body_mat == null:
		_returned_body_mat = Palette.solid(Palette.AMBER, Enemy.FlashGuard.spike(0.25, 0.55))
		_returned_body_mat.metallic = 0.42
		_returned_body_mat.roughness = 0.38
	if _returned_band_mat == null:
		_returned_band_mat = Palette.solid(Palette.SAND, Enemy.FlashGuard.spike(0.65, 1.25))
	if _trail_mesh == null:
		_trail_mesh = _build_trail_mesh()
	if _trail_mat == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.32, 0.75, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 0.94, 0.72, Enemy.FlashGuard.alpha(0.86)),
			Color(Palette.HAZARD.r, Palette.HAZARD.g, Palette.HAZARD.b, Enemy.FlashGuard.alpha(0.68)),
			Color(Palette.HAZARD.r * 0.9, Palette.HAZARD.g * 0.45, 0.08, Enemy.FlashGuard.alpha(0.24)),
			Color(Palette.HAZARD.r * 0.6, 0.18, 0.04, 0.0),
		])
		var trail_tex := GradientTexture2D.new()
		trail_tex.gradient = grad
		trail_tex.width = 8
		trail_tex.height = 64
		trail_tex.fill_from = Vector2(0.0, 0.0)
		trail_tex.fill_to = Vector2(0.0, 1.0)
		_trail_mat = Palette.unshaded(Color.WHITE)
		_trail_mat.albedo_texture = trail_tex
		_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_trail_mat.emission_enabled = true
		_trail_mat.emission = Palette.HAZARD
		_trail_mat.emission_texture = trail_tex
		_trail_mat.emission_energy_multiplier = Enemy.FlashGuard.spike(0.45, 3.2)
	if _returned_trail_mat == null:
		_returned_trail_mat = Palette.unshaded(Color(Palette.AMBER.lerp(Palette.SAND, 0.25), Enemy.FlashGuard.alpha(0.72)))
		_returned_trail_mat.emission_enabled = true
		_returned_trail_mat.emission = Palette.AMBER
		_returned_trail_mat.emission_energy_multiplier = Enemy.FlashGuard.spike(0.6, 1.15)


func _apply_shell_materials(is_returned: bool) -> void:
	if not is_instance_valid(_shell):
		return
	if _stones:
		_shell.material_override = _returned_body_mat if is_returned else null
		return
	_shell.material_override = null
	_shell.set_surface_override_material(0, _returned_body_mat if is_returned else _shell_body_mat)
	if _shell_mesh != null and _shell_mesh.get_surface_count() > 1:
		_shell.set_surface_override_material(1, _returned_band_mat if is_returned else _shell_band_mat)


func _orient_shell(vel: Vector3, delta: float) -> void:
	if not is_instance_valid(_shell_pivot):
		return
	if vel.length_squared() > 0.01:
		var y_axis := vel.normalized()
		var ref := Vector3.RIGHT if absf(y_axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		var x_axis := y_axis.cross(ref).normalized()
		var z_axis := x_axis.cross(y_axis).normalized()
		_shell_pivot.basis = Basis(x_axis, y_axis, z_axis)
	if is_instance_valid(_shell) and not MotionPrefs.reduced_motion and delta > 0.0:
		var spin_rate := 10.5 if returned else 5.5
		_spin_angle = fmod(_spin_angle + spin_rate * delta, TAU)
		_shell.rotation = Vector3(0.18 * sin(_spin_angle * 0.5), _spin_angle, 0.14 * cos(_spin_angle * 0.5))
	elif is_instance_valid(_shell) and MotionPrefs.reduced_motion:
		_shell.rotation = Vector3.ZERO
	if is_instance_valid(_trail):
		var stretch := 0.65 if MotionPrefs.reduced_motion else clampf(vel.length() / 16.0, 0.55, 1.35)
		_trail.scale = Vector3(1.18 if returned else 1.0, stretch * (1.25 if returned else 1.0), 1.18 if returned else 1.0)


static func _build_mortar_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_band := SurfaceTool.new()
	st_band.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := SHELL_RADIUS
	add_bevel_cyl(st_body, Vector3(0.0, -0.04, 0.0), r * 0.58, r * 0.60, r * 0.76, 10, 0.04)
	add_bevel_cyl(st_body, Vector3(0.0, r * 0.52, 0.0), r * 0.56, r * 0.22, r * 0.42, 10, 0.03)
	add_bevel_cyl(st_body, Vector3(0.0, -r * 0.54, 0.0), r * 0.34, r * 0.54, r * 0.34, 10, 0.03)
	add_bolt_ring(st_body, Vector3(0.0, r * 0.34, 0.0), r * 0.50, 6, 0.035, 0.035)
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * float(i)
		var xf := Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * r * 0.56, -r * 0.34, sin(a) * r * 0.56))
		add_bevel_box(st_body, Vector3.ZERO, Vector3(r * 0.48, r * 0.40, 0.075), 0.018, xf)
		var tip_xf := Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * r * 0.76, -r * 0.34, sin(a) * r * 0.76))
		add_bevel_box(st_band, Vector3.ZERO, Vector3(r * 0.14, r * 0.36, 0.085), 0.015, tip_xf)
	add_bevel_ring(st_band, Vector3(0.0, r * 0.18, 0.0), r * 0.52, r * 0.72, r * 0.22, 10, 0.025)
	add_bevel_cyl(st_band, Vector3(0.0, r * 0.78, 0.0), r * 0.20, r * 0.08, r * 0.20, 10, 0.02)
	add_bevel_ring(st_band, Vector3(0.0, -r * 0.68, 0.0), r * 0.18, r * 0.32, 0.08, 10, 0.015)
	st_body.generate_tangents()
	st_body.commit(mesh)
	mesh.surface_set_name(0, "mortar_casing")
	st_band.generate_tangents()
	st_band.commit(mesh)
	mesh.surface_set_name(1, "mortar_band")
	return mesh


static func _build_trail_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Smooth 8-sided tapered plasma plume so launches read as a soft glowing wake instead of a flat cone.
	var rings := [
		[-SHELL_RADIUS * 0.48, SHELL_RADIUS * 0.42, 0.0],
		[-SHELL_RADIUS * 0.95, SHELL_RADIUS * 0.34, 0.32],
		[-SHELL_RADIUS * 1.65, SHELL_RADIUS * 0.21, 0.68],
		[-SHELL_RADIUS * 2.55, 0.03, 1.0],
	]
	var segs := 8
	for r_i in rings.size() - 1:
		var y0: float = rings[r_i][0]
		var rad0: float = rings[r_i][1]
		var v0: float = rings[r_i][2]
		var y1: float = rings[r_i + 1][0]
		var rad1: float = rings[r_i + 1][1]
		var v1: float = rings[r_i + 1][2]
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var p00 := Vector3(cos(a0) * rad0, y0, sin(a0) * rad0)
			var p10 := Vector3(cos(a1) * rad0, y0, sin(a1) * rad0)
			var p11 := Vector3(cos(a1) * rad1, y1, sin(a1) * rad1)
			var p01 := Vector3(cos(a0) * rad1, y1, sin(a0) * rad1)
			var n := Vector3(cos((a0 + a1) * 0.5), -0.18, sin((a0 + a1) * 0.5)).normalized()
			var u0 := float(i) / float(segs)
			var u1 := float(i + 1) / float(segs)
			for vert in [[p00, u0, v0], [p10, u1, v0], [p11, u1, v1], [p00, u0, v0], [p11, u1, v1], [p01, u0, v1]]:
				st.set_normal(n)
				st.set_uv(Vector2(vert[1], vert[2]))
				st.add_vertex(vert[0])
	st.commit(mesh)
	mesh.surface_set_name(0, "velocity_trail")
	return mesh


static func _uv_for(p: Vector3, n: Vector3) -> Vector2:
	var an := Vector3(absf(n.x), absf(n.y), absf(n.z))
	if an.y >= an.x and an.y >= an.z:
		return Vector2(p.x, p.z) * 0.5
	if an.x >= an.z:
		return Vector2(p.z, p.y) * 0.5
	return Vector2(p.x, p.y) * 0.5


static func add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var nn := n.normalized()
	if nn.length_squared() < 0.0001:
		return
	var p1 := b
	var p2 := c
	if (p1 - a).cross(p2 - a).length_squared() < 1e-12:
		return
	if (p1 - a).cross(p2 - a).dot(nn) > 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
	st.set_normal(nn)
	st.set_uv(_uv_for(a, nn))
	st.add_vertex(a)
	st.set_normal(nn)
	st.set_uv(_uv_for(p1, nn))
	st.add_vertex(p1)
	st.set_normal(nn)
	st.set_uv(_uv_for(p2, nn))
	st.add_vertex(p2)


static func add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	add_tri(st, a, b, c, n)
	add_tri(st, a, c, d, n)


static func add_bevel_box(st: SurfaceTool, center: Vector3, size: Vector3, bevel := 0.04, xf := Transform3D.IDENTITY) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.42)
	var xi := h.x - b
	var yi := h.y - b
	var zi := h.z - b
	var pt := func(x: float, y: float, z: float) -> Vector3:
		return xf * (center + Vector3(x, y, z))
	var nrm := func(v: Vector3) -> Vector3:
		return (xf.basis * v).normalized()
	add_quad(st, pt.call(-xi, -yi, h.z), pt.call(xi, -yi, h.z), pt.call(xi, yi, h.z), pt.call(-xi, yi, h.z), nrm.call(Vector3.BACK))
	add_quad(st, pt.call(xi, -yi, -h.z), pt.call(-xi, -yi, -h.z), pt.call(-xi, yi, -h.z), pt.call(xi, yi, -h.z), nrm.call(Vector3.FORWARD))
	add_quad(st, pt.call(h.x, -yi, zi), pt.call(h.x, -yi, -zi), pt.call(h.x, yi, -zi), pt.call(h.x, yi, zi), nrm.call(Vector3.RIGHT))
	add_quad(st, pt.call(-h.x, -yi, -zi), pt.call(-h.x, -yi, zi), pt.call(-h.x, yi, zi), pt.call(-h.x, yi, -zi), nrm.call(Vector3.LEFT))
	add_quad(st, pt.call(-xi, h.y, zi), pt.call(xi, h.y, zi), pt.call(xi, h.y, -zi), pt.call(-xi, h.y, -zi), nrm.call(Vector3.UP))
	add_quad(st, pt.call(-xi, -h.y, -zi), pt.call(xi, -h.y, -zi), pt.call(xi, -h.y, zi), pt.call(-xi, -h.y, zi), nrm.call(Vector3.DOWN))
	if b <= 0.0001:
		return
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n: Vector3 = (xf.basis * Vector3(0.0, sy, sz)).normalized()
			add_quad(st, pt.call(-xi, sy * h.y, sz * zi), pt.call(xi, sy * h.y, sz * zi), pt.call(xi, sy * yi, sz * h.z), pt.call(-xi, sy * yi, sz * h.z), n)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var n: Vector3 = (xf.basis * Vector3(sx, sy, 0.0)).normalized()
			add_quad(st, pt.call(sx * xi, sy * h.y, -zi), pt.call(sx * xi, sy * h.y, zi), pt.call(sx * h.x, sy * yi, zi), pt.call(sx * h.x, sy * yi, -zi), n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n: Vector3 = (xf.basis * Vector3(sx, 0.0, sz)).normalized()
			add_quad(st, pt.call(sx * h.x, -yi, sz * zi), pt.call(sx * h.x, yi, sz * zi), pt.call(sx * xi, yi, sz * h.z), pt.call(sx * xi, -yi, sz * h.z), n)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var n: Vector3 = (xf.basis * Vector3(sx, sy, sz)).normalized()
				add_tri(st, pt.call(sx * h.x, sy * yi, sz * zi), pt.call(sx * xi, sy * h.y, sz * zi), pt.call(sx * xi, sy * yi, sz * h.z), n)


static func add_bevel_cyl(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, height: float, segs := 10, bevel := 0.03, xf := Transform3D.IDENTITY) -> void:
	var hh := height * 0.5
	var b := minf(bevel, minf(hh * 0.4, minf(r_bot, r_top) * 0.35))
	var rings := [[-hh, maxf(0.002, r_bot - b)], [-hh + b, r_bot], [hh - b, r_top], [hh, maxf(0.002, r_top - b)]]
	if b <= 0.0001:
		rings = [[-hh, r_bot], [hh, r_top]]
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var mid := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for r_idx in rings.size() - 1:
			var y0: float = rings[r_idx][0]
			var rad0: float = rings[r_idx][1]
			var y1: float = rings[r_idx + 1][0]
			var rad1: float = rings[r_idx + 1][1]
			var p00: Vector3 = xf * (center + Vector3(c0 * rad0, y0, s0 * rad0))
			var p10: Vector3 = xf * (center + Vector3(c1 * rad0, y0, s1 * rad0))
			var p11: Vector3 = xf * (center + Vector3(c1 * rad1, y1, s1 * rad1))
			var p01: Vector3 = xf * (center + Vector3(c0 * rad1, y1, s0 * rad1))
			var fn: Vector3 = (xf.basis * (mid * (y1 - y0) + Vector3.UP * (rad0 - rad1))).normalized()
			add_quad(st, p00, p10, p11, p01, fn)
		var top_r: float = rings[-1][1]
		var top_y: float = rings[-1][0]
		add_tri(st, xf * (center + Vector3(0.0, top_y, 0.0)), xf * (center + Vector3(c0 * top_r, top_y, s0 * top_r)), xf * (center + Vector3(c1 * top_r, top_y, s1 * top_r)), (xf.basis * Vector3.UP).normalized())
		var bot_r: float = rings[0][1]
		var bot_y: float = rings[0][0]
		add_tri(st, xf * (center + Vector3(0.0, bot_y, 0.0)), xf * (center + Vector3(c1 * bot_r, bot_y, s1 * bot_r)), xf * (center + Vector3(c0 * bot_r, bot_y, s0 * bot_r)), (xf.basis * Vector3.DOWN).normalized())


static func add_bevel_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs := 14, bevel := 0.02, xf := Transform3D.IDENTITY) -> void:
	var hh := height * 0.5
	var b := minf(bevel, minf(hh * 0.42, (r_out - r_in) * 0.25))
	var prof := [
		Vector2(r_in + b, hh), Vector2(r_out - b, hh), Vector2(r_out, hh - b), Vector2(r_out, -hh + b),
		Vector2(r_out - b, -hh), Vector2(r_in + b, -hh), Vector2(r_in, -hh + b), Vector2(r_in, hh - b),
	]
	if b <= 0.0001:
		prof = [Vector2(r_in, hh), Vector2(r_out, hh), Vector2(r_out, -hh), Vector2(r_in, -hh)]
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var radial := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for k in prof.size():
			var p0: Vector2 = prof[k]
			var p1: Vector2 = prof[(k + 1) % prof.size()]
			var fn: Vector3 = (xf.basis * (radial * -(p1.y - p0.y) + Vector3.UP * (p1.x - p0.x))).normalized()
			add_quad(st, xf * (center + Vector3(c0 * p0.x, p0.y, s0 * p0.x)), xf * (center + Vector3(c1 * p0.x, p0.y, s1 * p0.x)), xf * (center + Vector3(c1 * p1.x, p1.y, s1 * p1.x)), xf * (center + Vector3(c0 * p1.x, p1.y, s0 * p1.x)), fn)


static func add_bolt_ring(st: SurfaceTool, center: Vector3, ring_r: float, count: int, bolt_r: float, bolt_h: float, xf := Transform3D.IDENTITY) -> void:
	for i in count:
		var a := TAU * float(i) / float(count)
		var pos := center + Vector3(cos(a) * ring_r, 0.0, sin(a) * ring_r)
		add_bevel_cyl(st, pos, bolt_r, bolt_r * 0.86, bolt_h, 6, bolt_r * 0.2, xf)
