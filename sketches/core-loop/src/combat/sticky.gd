extends Node3D

const Palette := preload("res://src/core/palette.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const GRAVITY := 26.0
const CONTACT_REACH := 0.6
const WORLD_MASK := 1
const ARC_POINTS := 16
const FLIGHT_SPEED := 22.0
const FLIGHT_MIN := 0.35
const FLIGHT_MAX := 1.1
const RING_SEGMENTS := 32
const RING_MIN_RADIUS := 0.45
# Charges that wait for the call: how many may lie out, and how far apart they go off.
const WAIT_LIVE := 10
const CALL_GAP := 0.04
const SATCHEL_MODEL_PATH := "res://assets/models/vfx/ordnance_sticky_satchel.glb"

static var _satchel_glb_mesh: ArrayMesh
static var _led_collar_meshes := {}

var charges: Array = []
# Nothing goes off by itself: no fuse, no touch. A machine that touches a charge carries it.
var waits := false
var ledger = null
var _evicted: Array = []
var _ring_mesh: ImmediateMesh
var _ring_view: MeshInstance3D

signal stuck(at: Vector3)
signal bounced(at: Vector3)


static func reset_for_tests() -> void:
	_satchel_glb_mesh = null
	_led_collar_meshes.clear()


static func load_satchel_glb_mesh() -> ArrayMesh:
	if _satchel_glb_mesh != null:
		return _satchel_glb_mesh
	if not ResourceLoader.exists(SATCHEL_MODEL_PATH):
		return null
	var packed := ResourceLoader.load(SATCHEL_MODEL_PATH) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh is ArrayMesh:
			_satchel_glb_mesh = mi.mesh as ArrayMesh
			break
	inst.free()
	return _satchel_glb_mesh


static func _st_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


static func _st_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_st_tri(st, a, b, c, col)
	_st_tri(st, a, c, d, col)


static func build_satchel_puck_mesh(mini: bool) -> ArrayMesh:
	var r := 0.28 if mini else 0.42
	var h := 0.16 if mini else 0.24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull_col := Palette.CHARCOAL.lerp(Palette.STEEL, 0.25)
	var bevel_col := Palette.STEEL.lerp(Palette.COPPER, 0.35)
	var clamp_col := Palette.COPPER
	var cap_col := Palette.BRASS
	var sides := 8
	var r_top := r * 0.78
	var y_top := h * 0.5
	var y_mid := h * 0.18
	var y_bot := -h * 0.5
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var t0 := d0 * r_top + Vector3(0.0, y_top, 0.0)
		var t1 := d1 * r_top + Vector3(0.0, y_top, 0.0)
		var m0 := d0 * r + Vector3(0.0, y_mid, 0.0)
		var m1 := d1 * r + Vector3(0.0, y_mid, 0.0)
		var b0 := d0 * r + Vector3(0.0, y_bot, 0.0)
		var b1 := d1 * r + Vector3(0.0, y_bot, 0.0)
		_st_tri(st, Vector3(0.0, y_top, 0.0), t1, t0, hull_col)
		_st_quad(st, t0, t1, m1, m0, bevel_col)
		_st_quad(st, m0, m1, b1, b0, hull_col)
		_st_tri(st, Vector3(0.0, y_bot, 0.0), b0, b1, hull_col)
	for j in 4:
		var ang := TAU * float(j) / 4.0 + PI * 0.25
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var jaw_w := r * 0.22
		var inner := dir * (r * 0.68)
		var outer := dir * (r * 1.14)
		var top_y := Vector3(0.0, y_top + h * 0.16, 0.0)
		var bot_y := Vector3(0.0, y_bot - h * 0.04, 0.0)
		_st_quad(st, inner - side * jaw_w + top_y, inner + side * jaw_w + top_y,
			outer + side * jaw_w + top_y * 0.6, outer - side * jaw_w + top_y * 0.6, clamp_col)
		_st_quad(st, outer - side * jaw_w + top_y * 0.6, outer + side * jaw_w + top_y * 0.6,
			outer + side * jaw_w + bot_y, outer - side * jaw_w + bot_y, clamp_col)
	var cap_r := r * 0.34
	var cap_h := y_top + h * 0.34
	for i in 6:
		var a0 := TAU * float(i) / 6.0
		var a1 := TAU * float(i + 1) / 6.0
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var c0 := d0 * cap_r + Vector3(0.0, y_top, 0.0)
		var c1 := d1 * cap_r + Vector3(0.0, y_top, 0.0)
		var u0 := d0 * (cap_r * 0.72) + Vector3(0.0, cap_h, 0.0)
		var u1 := d1 * (cap_r * 0.72) + Vector3(0.0, cap_h, 0.0)
		_st_quad(st, c0, c1, u1, u0, cap_col)
		_st_tri(st, Vector3(0.0, cap_h, 0.0), u1, u0, cap_col)
	st.generate_normals()
	return st.commit()


static func build_led_collar_mesh(mini: bool) -> ArrayMesh:
	if _led_collar_meshes.has(mini):
		return _led_collar_meshes[mini]
	var r := 0.28 if mini else 0.42
	var h := 0.16 if mini else 0.24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := r * 0.36
	var r_out := r * 0.70
	var y_lo := h * 0.54
	var y_hi := h * 0.72
	var segs := 12
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var i0 := d0 * r_in + Vector3(0.0, y_hi, 0.0)
		var i1 := d1 * r_in + Vector3(0.0, y_hi, 0.0)
		var o0 := d0 * r_out + Vector3(0.0, y_lo, 0.0)
		var o1 := d1 * r_out + Vector3(0.0, y_lo, 0.0)
		_st_quad(st, i0, i1, o1, o0, Color.WHITE)
	st.generate_normals()
	var mesh := st.commit()
	_led_collar_meshes[mini] = mesh
	return mesh


static func flight_time(origin: Vector3, landing: Vector3) -> float:
	var flat := Vector2(landing.x - origin.x, landing.z - origin.z).length()
	return clampf(flat / FLIGHT_SPEED, FLIGHT_MIN, FLIGHT_MAX)


static func launch_velocity(origin: Vector3, landing: Vector3, flight: float) -> Vector3:
	return (landing - origin) / flight + Vector3.UP * 0.5 * GRAVITY * flight


static func arc_point(origin: Vector3, velocity: Vector3, t: float, gravity := GRAVITY) -> Vector3:
	return origin + velocity * t + Vector3.DOWN * 0.5 * gravity * t * t


static func arc_points(origin: Vector3, landing: Vector3) -> PackedVector3Array:
	var flight := flight_time(origin, landing)
	var velocity := launch_velocity(origin, landing, flight)
	var points := PackedVector3Array()
	for i in ARC_POINTS + 1:
		points.append(arc_point(origin, velocity, flight * float(i) / float(ARC_POINTS)))
	return points


static func ballistic_launch_velocity(aim_dir: Vector3, player_vel: Vector3, frac: float, opts: Dictionary = {}) -> Vector3:
	var dir := aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var spd_range: Vector2 = opts.get("speed_range", Vector2(14.0, 32.0))
	var loft_range: Vector2 = opts.get("loft_deg_range", Vector2(12.0, 22.0))
	var f := clampf(frac, 0.0, 1.0)
	var spd := lerpf(spd_range.x, spd_range.y, f)
	if bool(opts.get("primer_hot", false)):
		spd *= float(opts.get("primer_speed_mult", 1.25))
	var loft_deg := lerpf(loft_range.x, loft_range.y, f) + float(opts.get("loft_climb_deg", 0.0))
	var right := dir.cross(Vector3.UP)
	var lofted := dir.rotated(right.normalized(), deg_to_rad(loft_deg)) if right.length_squared() > 0.0001 else dir
	var vel := lofted.normalized() * spd
	var fwd_share := float(opts.get("inherit_fwd_share", 0.55))
	var lat_share := float(opts.get("inherit_lat_share", 0.55))
	var h_vel := Vector3(player_vel.x, 0.0, player_vel.z)
	var h_dir := Vector3(dir.x, 0.0, dir.z)
	if h_dir.length_squared() > 0.0001:
		var hn := h_dir.normalized()
		var fwd_v := h_vel.dot(hn)
		var lat_v := h_vel - hn * fwd_v
		vel += hn * maxf(fwd_v, 0.0) * fwd_share + lat_v * lat_share
	return vel


static func arc_points_ballistic(origin: Vector3, velocity: Vector3, max_t := 1.1, gravity := GRAVITY) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in ARC_POINTS + 1:
		points.append(arc_point(origin, velocity, max_t * float(i) / float(ARC_POINTS), gravity))
	return points


func throw(origin: Vector3, landing: Vector3, damage: float, radius: float, fuse: float, crit: bool,
		reach := CONTACT_REACH, born := 0.0, ride := false, tail_drop := false, ballistic_opts := {}) -> Dictionary:
	var use_bal := not tail_drop and not ballistic_opts.is_empty()
	var flight := 0.0 if tail_drop else (float(ballistic_opts.get("max_flight", 2.4)) if use_bal else flight_time(origin, landing))
	var vel: Vector3 = Vector3.ZERO if tail_drop else (ballistic_opts.get("velocity", launch_velocity(origin, landing, maxf(flight, 0.1))) if use_bal else launch_velocity(origin, landing, flight))
	var start := landing if tail_drop else origin
	var charge := _add({"origin": start, "velocity": vel, "t": 0.0,
		"flight": flight, "pos": start, "landing": landing, "stuck": tail_drop, "fuse": fuse, "fuse_max": fuse,
		"age": 0.0, "led_phase": 0.0, "arm": 0.0, "damage": damage, "radius": radius, "crit": crit, "mini": false,
		"reach": reach, "born": born, "ride": ride, "rider": null,
		"snap_token": 0, "snap_window": Vector2.ZERO, "snap_state": "",
		"ballistic": use_bal,
		"gravity": float(ballistic_opts.get("gravity", GRAVITY)),
		"bounces_left": int(ballistic_opts.get("bounces", 1)) if use_bal else 0,
		"restitution": float(ballistic_opts.get("restitution", 0.52)),
		"stick_normal_y": float(ballistic_opts.get("stick_normal_y", 0.55)),
		"bank_bonus_mult": float(ballistic_opts.get("bank_bonus_mult", 1.25)),
		"banked": false,
		"primer_hot": bool(ballistic_opts.get("primer_hot", false))})
	if tail_drop:
		stuck.emit(landing)
	return charge


func drop(at: Vector3, damage: float, radius: float, fuse: float, arm: float, reach := CONTACT_REACH, born := 0.0) -> Dictionary:
	return _add({"origin": at, "velocity": Vector3.ZERO, "t": 0.0, "flight": 0.0, "pos": at, "landing": at,
		"stuck": true, "fuse": fuse, "fuse_max": fuse, "age": 0.0, "led_phase": 0.0, "arm": arm, "damage": damage, "radius": radius,
		"crit": false, "mini": true, "reach": reach, "born": born, "ride": false, "rider": null,
		"snap_token": 0, "snap_window": Vector2.ZERO, "snap_state": ""})


func set_snap_cue(charge: Dictionary, window_s: Vector2, token: int) -> void:
	charge["snap_token"] = token
	charge["snap_window"] = window_s
	charge["snap_state"] = "waiting" if window_s.y > window_s.x else ""
	_draw_fuse_rings()


func sync_snap_state(token: int, state: String) -> void:
	if token <= 0:
		return
	var changed := false
	for charge in charges:
		if int(charge.get("snap_token", 0)) == token:
			if String(charge.get("snap_state", "")) != state:
				charge["snap_state"] = state
				changed = true
	if changed:
		_draw_fuse_rings()


static func fuse_ring_color(charge: Dictionary) -> Color:
	var state := String(charge.get("snap_state", ""))
	if state == "open":
		return Palette.live()
	var win: Vector2 = charge.get("snap_window", Vector2.ZERO)
	if state == "spent" or (win.y > win.x and float(charge.get("age", 0.0)) > win.y):
		return Palette.SLATE
	return ClassDef.KEST_COLOR


static func fuse_ring_radius(charge: Dictionary) -> float:
	var max_r := maxf(float(charge.get("radius", 3.0)), RING_MIN_RADIUS)
	var fuse_max := float(charge.get("fuse_max", 1.2))
	if not is_finite(fuse_max) or fuse_max <= 0.001:
		return max_r
	var age := clampf(float(charge.get("age", 0.0)), 0.0, fuse_max)
	var frac := clampf(1.0 - age / fuse_max, 0.0, 1.0)
	return lerpf(RING_MIN_RADIUS, max_r, frac)


func live(mini := false) -> Array:
	return charges.filter(func(c): return c["mini"] == mini)


func is_idle() -> bool:
	return charges.is_empty() and _evicted.is_empty()


func step(delta: float, space: PhysicsDirectSpaceState3D, enemies: Array) -> Array:
	var gone := []
	for charge in charges:
		if not waits or charge.has("called"):
			charge["fuse"] -= delta
			charge["age"] = float(charge.get("age", 0.0)) + delta
		charge["arm"] -= delta
		var rider = charge.get("rider")
		if rider != null and not DamageDoor.dead(rider):
			charge["pos"] = rider.global_position + charge.get("grip", Vector3.UP * 0.6)
		elif not charge["stuck"]:
			_fly(charge, delta, space)
		var cnode := charge.get("node") as Node3D
		if is_instance_valid(cnode):
			if cnode.is_inside_tree():
				cnode.global_position = charge["pos"]
			else:
				cnode.position = charge["pos"]
		_update_led_collar(charge, delta)
		if ledger != null:
			ledger.move(int(charge.get("device_id", 0)), charge["pos"])
		if charge["fuse"] <= 0.0:
			gone.append(charge)
		elif charge["arm"] <= 0.0 and rider == null:
			var touched = _touching(charge, enemies)
			if touched != null and waits:
				charge["rider"] = touched
				charge["stuck"] = true
				charge["grip"] = charge["pos"] - touched.global_position
				stuck.emit(charge["pos"])
			elif touched != null and charge.get("ride", false):
				charge["rider"] = touched
				charge["stuck"] = true
			elif touched != null:
				gone.append(charge)
	for charge in gone:
		take(charge)
	gone.append_array(_evicted)
	_evicted = []
	_draw_fuse_rings()
	return gone


# Sets every waiting charge off as one roll, the nearest first.
func call_all(from: Vector3) -> int:
	var order := charges.filter(func(c): return not c.has("called"))
	order.sort_custom(func(a, b):
		var near: float = from.distance_squared_to(a["pos"])
		var far: float = from.distance_squared_to(b["pos"])
		return near < far if not is_equal_approx(near, far) else int(a.get("device_id", 0)) < int(b.get("device_id", 0)))
	for i in order.size():
		order[i]["called"] = true
		order[i]["fuse"] = CALL_GAP * float(i + 1)
	return order.size()


func take(charge: Dictionary) -> Dictionary:
	_forget(charge)
	_free(charge)
	_draw_fuse_rings()
	return charge


func recall(device_id: int) -> bool:
	for charge in charges:
		if int(charge.get("device_id", 0)) == device_id:
			_forget(charge)
			_free(charge)
			_draw_fuse_rings()
			return true
	return false


func clear() -> void:
	for charge in charges.duplicate():
		take(charge)
	_evicted = []
	if _ring_mesh != null:
		_ring_mesh.clear_surfaces()


func _forget(charge: Dictionary) -> void:
	charges.erase(charge)
	if ledger != null:
		var id := int(charge.get("device_id", 0))
		charge.erase("device_id")
		if id > 0:
			ledger.remove(id, "destroyed")


func _free(charge: Dictionary) -> void:
	var node = charge.get("node")
	if is_instance_valid(node):
		node.queue_free()


func _fly(charge: Dictionary, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var before: Vector3 = charge["pos"]
	var g := float(charge.get("gravity", GRAVITY))
	charge["t"] = minf(float(charge["t"]) + delta, charge["flight"])
	var after := arc_point(charge["origin"], charge["velocity"], charge["t"], g)
	var hit := {}
	if space != null:
		hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(before, after, WORLD_MASK))
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"]
		var n: Vector3 = (hit.get("normal", Vector3.UP) as Vector3).normalized()
		if bool(charge.get("ballistic", false)) and int(charge.get("bounces_left", 0)) > 0 \
				and n.y < float(charge.get("stick_normal_y", 0.55)):
			var t_hit := float(charge["t"])
			var v_now: Vector3 = (charge["velocity"] as Vector3) + Vector3.DOWN * (g * t_hit)
			var v_ref: Vector3 = v_now.bounce(n) * float(charge.get("restitution", 0.52))
			var lift := hit_pos + n * 0.08
			charge["origin"] = lift
			charge["pos"] = lift
			charge["velocity"] = v_ref
			charge["t"] = 0.0
			charge["bounces_left"] = int(charge["bounces_left"]) - 1
			if not bool(charge.get("banked", false)):
				charge["banked"] = true
				charge["damage"] = float(charge["damage"]) * float(charge.get("bank_bonus_mult", 1.25))
			bounced.emit(lift)
			return
		charge["pos"] = hit_pos
		charge["stuck"] = true
		stuck.emit(charge["pos"])
	elif charge["t"] >= charge["flight"]:
		charge["pos"] = after if bool(charge.get("ballistic", false)) else charge["landing"]
		charge["stuck"] = true
		stuck.emit(charge["pos"])
	else:
		charge["pos"] = after


func _touching(charge: Dictionary, enemies: Array) -> Variant:
	var reach: float = charge.get("reach", CONTACT_REACH)
	var at: Vector3 = charge["pos"]
	for enemy in enemies:
		if DamageDoor.dead(enemy):
			continue
		var machine := enemy as EnemyBase
		var away: float = enemy.global_position.distance_to(at)
		if machine == null:
			if away - (float(enemy.get("radius")) if enemy.get("radius") != null else 1.0) <= reach:
				return enemy
		elif away - machine.radius <= reach or (machine.body_reach > 0.0 and away - machine.body_reach <= reach and Footprint.gap(machine, at) <= reach):
			return enemy
	return null


func _add(charge: Dictionary) -> Dictionary:
	if ledger != null:
		var placed: Dictionary = ledger.deploy("mini" if charge["mini"] else "sticky", charge["pos"])
		for id in placed["evicted"]:
			for old in charges.duplicate():
				if int(old.get("device_id", 0)) == id:
					charges.erase(old)
					_free(old)
					if not waits:
						_evicted.append(old)
		if int(placed["id"]) <= 0:
			return charge
		charge["device_id"] = int(placed["id"])
	var node := MeshInstance3D.new()
	node.name = "SatchelMini" if charge["mini"] else "SatchelPuck"
	var glb_mesh := load_satchel_glb_mesh()
	if glb_mesh != null:
		node.mesh = glb_mesh
		if glb_mesh.get_surface_count() > 0:
			var mat0 := glb_mesh.surface_get_material(0) as StandardMaterial3D
			if mat0 != null:
				mat0.vertex_color_use_as_albedo = true
				mat0.metallic = 0.45
				mat0.roughness = 0.40
		if charge["mini"]:
			node.scale = Vector3.ONE * 0.68
	else:
		node.mesh = build_satchel_puck_mesh(bool(charge["mini"]))
		var body_mat := StandardMaterial3D.new()
		body_mat.vertex_color_use_as_albedo = true
		body_mat.vertex_color_is_srgb = true
		body_mat.metallic = 0.45
		body_mat.roughness = 0.42
		node.material_override = body_mat
	var collar := MeshInstance3D.new()
	collar.name = "LedCollar"
	collar.mesh = build_led_collar_mesh(false if glb_mesh != null else bool(charge["mini"]))
	var led_mat := Palette.solid(ClassDef.KEST_COLOR, 2.2, false)
	collar.material_override = led_mat
	node.add_child(collar)
	add_child(node)
	if node.is_inside_tree():
		node.global_position = charge["pos"]
	else:
		node.position = charge["pos"]
	charge["node"] = node
	charge["led_mat"] = led_mat
	charges.append(charge)
	if ledger != null:
		node.tree_exiting.connect(func(): _forget(charge))
	return charge


func _update_led_collar(charge: Dictionary, delta := 0.0) -> void:
	var led_mat = charge.get("led_mat")
	if not (led_mat is StandardMaterial3D):
		return
	var mat := led_mat as StandardMaterial3D
	var col := fuse_ring_color(charge)
	var fuse_max := float(charge.get("fuse_max", 1.2))
	var fuse_left := float(charge.get("fuse", fuse_max))
	var urgency := 0.0
	if is_finite(fuse_max) and fuse_max > 0.001 and is_finite(fuse_left):
		urgency = clampf(1.0 - fuse_left / fuse_max, 0.0, 1.0)
	var calm := MotionPrefs.reduced_motion
	var hz := FlashGuard.rate(lerpf(1.2, 2.5, urgency))
	if not calm and delta > 0.0:
		charge["led_phase"] = fposmod(float(charge.get("led_phase", 0.0)) + delta * hz, 1.0)
	var osc := 0.0 if calm else sin(float(charge.get("led_phase", 0.0)) * TAU)
	var wave := 0.62 + 0.38 * osc
	var base_e := lerpf(1.4, 2.6, urgency)
	var rest_e := base_e * 0.62
	mat.albedo_color = col
	mat.emission = col
	mat.emission_energy_multiplier = FlashGuard.spike(rest_e, base_e * wave)


func _ensure_ring_view() -> void:
	if _ring_mesh != null and is_instance_valid(_ring_view):
		return
	_ring_mesh = ImmediateMesh.new()
	_ring_view = MeshInstance3D.new()
	_ring_view.name = "FuseRings"
	_ring_view.mesh = _ring_mesh
	_ring_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = 1
	_ring_view.material_override = mat
	_ring_view.top_level = true
	add_child(_ring_view)


func _draw_fuse_rings() -> void:
	var cued := false
	for charge in charges:
		var win: Vector2 = charge.get("snap_window", Vector2.ZERO)
		if not charge.get("mini", false) and win.y > win.x and is_finite(float(charge.get("fuse", INF))):
			cued = true
			break
	if not cued:
		if _ring_mesh != null:
			_ring_mesh.clear_surfaces()
		return
	_ensure_ring_view()
	_ring_mesh.clear_surfaces()
	_ring_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for charge in charges:
		var win: Vector2 = charge.get("snap_window", Vector2.ZERO)
		if charge.get("mini", false) or win.y <= win.x or not is_finite(float(charge.get("fuse", INF))):
			continue
		var r := fuse_ring_radius(charge)
		var col := Color(fuse_ring_color(charge), 0.9)
		var at: Vector3 = charge["pos"] + Vector3.UP * 0.18
		var prev := at + Vector3(r, 0.0, 0.0)
		for i in range(1, RING_SEGMENTS + 1):
			var ang := TAU * float(i) / float(RING_SEGMENTS)
			var pt := at + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
			_ring_mesh.surface_set_color(col)
			_ring_mesh.surface_add_vertex(prev)
			_ring_mesh.surface_set_color(col)
			_ring_mesh.surface_add_vertex(pt)
			prev = pt
	_ring_mesh.surface_end()
