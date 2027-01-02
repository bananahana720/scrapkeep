extends RefCounted

const BodyPixels := preload("res://src/core/body_pixels.gd")
const Forge := preload("res://src/combat/creature_forge.gd")
const Kit := preload("res://src/combat/enemy_model_kit.gd")
const Geo := preload("res://src/combat/projectile.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const STONES := 14
const EARTH_CLODS := 8
const PLUMES := 7
const SETTLE := 0.55
const CLOD_GRAVITY := 22.0
const CLOD_LIFE := 2.4


class DroppedClods extends Node3D:
	var _terrain
	var _items: Array[Dictionary] = []
	var _age := 0.0

	func setup(origin: Vector3, terrain_ref, clod_mesh: ArrayMesh, mat: Material) -> void:
		name = "BurrowClods"
		top_level = true
		_terrain = terrain_ref
		global_position = origin
		for i in EARTH_CLODS:
			var angle := TAU * (float(i) + 0.17 * float(i % 3)) / float(EARTH_CLODS)
			var dir := Vector3(cos(angle), 0.0, sin(angle))
			var size := 0.55 + 0.28 * float((i * 5) % 4) / 3.0
			var mi := MeshInstance3D.new()
			mi.mesh = clod_mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = dir * (0.45 + 0.35 * float(i % 2)) + Vector3.UP * 0.16
			var turn := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, 0.3 * float(i % 3))
			mi.basis = turn.scaled(Vector3(1.0, 0.75, 0.88) * size)
			add_child(mi)
			var out_spd := 2.2 + 1.8 * float(i % 3) * 0.5
			var up_spd := 3.2 + 1.4 * float((i + 1) % 3) * 0.5
			_items.append({"node": mi, "vel": dir * out_spd + Vector3.UP * up_spd, "spin": dir.cross(Vector3.UP) * 6.0, "turn": turn, "size": size, "landed": false})

	func _physics_process(delta: float) -> void:
		_age += delta
		if _age >= CLOD_LIFE:
			queue_free()
			return
		var fade := clampf((CLOD_LIFE - _age) / 0.35, 0.05, 1.0)
		for item in _items:
			var mi: MeshInstance3D = item.node
			if not item.landed:
				var vel: Vector3 = item.vel
				vel.y -= CLOD_GRAVITY * delta
				mi.position += vel * delta
				var turn: Basis = item.turn
				var spin: Vector3 = item.spin
				if spin.length_squared() > 0.01:
					turn = turn.rotated(spin.normalized(), spin.length() * delta)
					item.turn = turn
				var world_at := global_position + mi.position
				var floor_y: float = float(_terrain.height(world_at.x, world_at.z)) if _terrain != null else global_position.y
				var rest_y := floor_y - global_position.y + 0.09 * float(item.size)
				if mi.position.y <= rest_y:
					mi.position.y = rest_y
					if vel.y < -1.8:
						vel.y = -vel.y * 0.22
						vel.x *= 0.42
						vel.z *= 0.42
						item.spin = spin * 0.35
					else:
						vel = Vector3.ZERO
						item.spin = Vector3.ZERO
						item.landed = true
				item.vel = vel
			mi.basis = (item.turn as Basis).scaled(Vector3(1.0, 0.75, 0.88) * float(item.size) * fade)

var _stones: Forge.Assembly
var _haze: Forge.Assembly
var _breach := Vector3.ZERO
var _wake := Vector3.ZERO
var _earth := false


func _init(parent: Node3D) -> void:
	_stones = _batch(parent, "BasaltClods", STONES + PLUMES, _clod)
	_stones.material_override = Kit.shared_archetype_material("burrow_basalt", {
		"use_vertex_color": true, "mask_reaction": true, "use_painted_tex": false, "roughness": 0.93,
	})
	_stones.set_meta(BodyPixels.GROUND, true)
	var stone := _stones.material_override as ShaderMaterial
	stone.shader = BodyPixels.for_ground(stone.shader)
	_stones.set_instance_shader_parameter(&"inst_emit_color", Color("ff9220").srgb_to_linear())
	_haze = _batch(parent, "BurrowContact", PLUMES + 1, _falloff)


func _batch(parent: Node3D, label: String, count: int, build: Callable) -> Forge.Assembly:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = label == "BurrowContact"
	batch.mesh = Kit.cached_mesh(label, build)
	batch.instance_count = count
	var part := Forge.Assembly.new(batch)
	part.name = label
	part.top_level = true
	part.visible = false
	part.set_meta("no_shadow", true)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _clod() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Color(0.085, 0.105, 0.130, 0.0))
	Geo.add_bevel_cyl(surface, Vector3.DOWN * 0.14, 0.44, 0.49, 0.46, 5, 0.06)
	surface.set_color(Color(1.0, 0.44, 0.06, 1.0))
	Geo.add_bevel_cyl(surface, Vector3.UP * 0.095, 0.47, 0.41, 0.075, 5, 0.0)
	surface.set_color(Color(0.145, 0.175, 0.210, 0.0))
	Geo.add_bevel_cyl(surface, Vector3(0.04, 0.28, -0.02), 0.42, 0.18, 0.34, 5, 0.05)
	return surface.commit()


func _falloff() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 16:
		surface.set_color(Color.WHITE)
		surface.add_vertex(Vector3.ZERO)
		surface.set_color(Color.TRANSPARENT)
		for edge in [index, index + 1]:
			surface.add_vertex(Vector3.RIGHT.rotated(Vector3.UP, TAU * edge / 16.0))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.set_material(material)
	return surface.commit()


func breach(point: Vector3) -> void:
	_breach = point


func dive(point: Vector3) -> void:
	_wake = point


func hide() -> void:
	_stones.visible = false
	_haze.visible = false


# Built burrowers kick up small matte earth clods matching the park ground (no orange, no blue, no ink outline).
func use_earth_clods(mat: Material = null) -> void:
	_earth = true
	_stones.multimesh.mesh = _shared_earth_clod()
	_stones.material_override = mat if mat != null else WornPaint.material()
	_stones.set_instance_shader_parameter(&"inst_emit_energy", 0.0)


# Spawns 8 small earth clods on world_root that arc out, land, and stay down even if the burrower is freed.
static func drop_earth_clods(parent: Node, origin: Vector3, terrain_ref, mat: Material) -> Node3D:
	if parent == null:
		return null
	var clods := DroppedClods.new()
	parent.add_child(clods)
	clods.setup(origin, terrain_ref, _shared_earth_clod(), mat)
	return clods


static func warm_clod(mat: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _shared_earth_clod()
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


static func _shared_earth_clod() -> ArrayMesh:
	return Kit.cached_mesh("burrow_earth_clod", _build_earth_clod)


static func _build_earth_clod() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	var segs := 6
	for r in rings:
		var t0 := float(r) / rings * PI
		var t1 := float(r + 1) / rings * PI
		for s in segs:
			var a0 := float(s) / segs * TAU
			var a1 := float(s + 1) / segs * TAU
			var p00 := _clod_pt(t0, a0)
			var p10 := _clod_pt(t1, a0)
			var p11 := _clod_pt(t1, a1)
			var p01 := _clod_pt(t0, a1)
			for p: Vector3 in [p00, p01, p11, p00, p11, p10]:
				var shade := 0.84 + 0.18 * clampf(p.y / 0.18, -1.0, 1.0)
				st.set_color(Color(shade, shade, shade, 1.0))
				st.set_uv(Vector2(p.x * 2.0, p.z * 2.0))
				st.set_uv2(Vector2(12.5 / 16.0, 0.0))
				st.add_vertex(p)
	st.generate_normals()
	var mesh := st.commit()
	mesh.set_meta("ink_hull", false)
	return mesh


static func _clod_pt(theta: float, alpha: float) -> Vector3:
	var rad := 0.22 * (1.0 + 0.18 * sin(alpha * 3.0 + theta * 2.0) + 0.12 * cos(alpha * 2.0))
	return Vector3(sin(theta) * cos(alpha) * rad, cos(theta) * rad * 0.72, sin(theta) * sin(alpha) * rad)


func pose(point: Vector3, clock: float, charge: float, live: float, wake: float, motion: float) -> void:
	var surfaced := live >= 0.0
	var trailing := wake >= 0.0 and wake < SETTLE and motion > 0.0
	var eject := surfaced and live < SETTLE and motion > 0.0
	_haze.visible = surfaced or trailing
	if _haze.visible:
		_haze.global_position = point
		_haze.multimesh.visible_instance_count = PLUMES + 1 if trailing or eject else 1
		_haze.place(0, Transform3D(Basis.from_scale(Vector3(1.38, 1.0, 1.15)), Vector3.UP * 0.045))
		_haze.multimesh.set_instance_color(0, Color(0.022, 0.013, 0.017, 0.85 if surfaced else 0.0))
	_stones.visible = not surfaced or eject
	if not _stones.visible:
		return
	_stones.global_position = _breach if eject else point
	_stones.multimesh.visible_instance_count = STONES + PLUMES if trailing else STONES
	if not _earth:
		_stones.set_instance_shader_parameter(&"inst_emit_energy", 0.38 + 2.4 * charge * charge)
	var age := clampf((live if eject else wake) / SETTLE, 0.0, 1.0)
	if eject or trailing:
		_scatter((_breach if eject else _wake) - point, age, trailing)
	for index in STONES:
		var inner := index < 5
		var turn := TAU * (index / 5.0 if inner else (index - 5) / 9.0)
		var seed_angle := index * 2.4
		var beat := sin(clock * 9.0 + seed_angle) * motion
		var radius := (1.15 if inner else 1.72) if _earth else (0.37 if inner else 0.94)
		var height := ((0.18 if inner else 0.02) + 0.05 * beat + charge * 0.08) if _earth else ((0.19 if inner else 0.02) + 0.075 * beat + charge * (0.28 if inner else 0.12))
		var size := (0.62 + 0.24 * cos(seed_angle)) if _earth else (0.85 + 0.18 * cos(seed_angle))
		var tall := (0.85 + 0.22 * sin(seed_angle)) if _earth else ((1.32 + 0.16 * sin(seed_angle)) if inner else (0.76 + 0.16 * absf(sin(seed_angle))))
		var roll := (0.34 if inner else 0.54) * sin(seed_angle) + 0.24 * beat - (0.28 if inner else 0.12)
		if eject:
			var arc := 4.0 * age * (1.0 - age)
			radius += age * (1.1 if _earth else 1.5)
			height = (0.10 + arc * 1.9 * size) if _earth else (0.15 + arc * 1.55 * size)
			size *= 1.0 - smoothstep(0.0, 0.95, age) * 0.94
			roll += age * 5.0
		var radial := Basis(Vector3.UP, turn + 0.62 * clock * motion)
		var stone := radial * Basis(Vector3.BACK, roll) * Basis.from_scale(Vector3(1.0, tall, 0.86) * size)
		_stones.place(index, Transform3D(stone, radial * Vector3(radius, height, 0.0)))


func _scatter(offset: Vector3, age: float, trailing: bool) -> void:
	for index in PLUMES:
		var drift := Vector3.RIGHT.rotated(Vector3.UP, TAU * index / PLUMES)
		var center := offset + drift * (0.46 + age * 1.3) + Vector3.UP * (0.13 + 0.38 * age)
		var puff := Basis(drift, 0.72) * Basis.from_scale(Vector3.ONE * (0.62 + age * 0.72))
		_haze.place(index + 1, Transform3D(puff, center))
		_haze.multimesh.set_instance_color(index + 1, Color(0.62, 0.41, 0.25, 0.60 * (1.0 - age)))
		if trailing:
			var chip := Basis(drift, age * 7.0).scaled(Vector3.ONE * (0.32 - 0.28 * age))
			var hop := age * (1.0 - age) * (1.4 + 0.5 * sin(index * 2.4))
			_stones.place(STONES + index, Transform3D(chip, offset + drift * (0.87 + age) + Vector3.UP * hop))
