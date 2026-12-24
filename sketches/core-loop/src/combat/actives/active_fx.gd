extends RefCounted

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const Reach := preload("res://src/combat/reach.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")

# The tone of the ball's own rings, as the ground light draws them.
const OWN_TONE := Palette.LEDGER_CREAM
const OWN_RING_M := 0.2
const OWN_RING_SEGMENTS := 48

const GLOW_SLOTS := ["glow", "ancient_light", "glass", "lens", "lamp", "flame"]


static func peak(color: Color) -> Color:
	return Color(color, FlashGuard.info(color.a))


# The mark of the ball's own strike: a thin flat band whose outer edge is `radius`, open inside.
static func thin_ring_mesh(radius: float, color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := radius - OWN_RING_M
	for i in OWN_RING_SEGMENTS:
		var a0 := TAU * float(i) / OWN_RING_SEGMENTS
		var a1 := TAU * float(i + 1) / OWN_RING_SEGMENTS
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		for point: Vector3 in [d0 * inner, d1 * radius, d1 * inner, d0 * inner, d0 * radius, d1 * radius]:
			st.set_color(color)
			st.set_normal(Vector3.UP)
			st.add_vertex(point)
	return st.commit()


static func _is_glow_slot(mat: Material, surface_name: String) -> bool:
	var low := (mat.resource_name + " " + surface_name).to_lower() if mat != null else surface_name.to_lower()
	for token in GLOW_SLOTS:
		if low.contains(token):
			return true
	if mat is BaseMaterial3D:
		var base := mat as BaseMaterial3D
		if base.emission_enabled and base.emission.get_luminance() * base.emission_energy_multiplier > 0.25:
			return true
	return false


static func hardware_material(color: Color, emit := 0.0, old_works := false) -> StandardMaterial3D:
	var mat := Palette.solid(color, emit)
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = Palette.painted_texture(128)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * (2.4 if old_works else 2.8)
	if old_works:
		mat.metallic = 0.0
		mat.roughness = 0.50
		mat.metallic_specular = 0.35
	else:
		mat.metallic = 0.50
		mat.roughness = 0.38
		mat.metallic_specular = 0.52
		mat.rim_enabled = true
		mat.rim = 0.35
		mat.rim_tint = 0.25
	if emit > 0.0 and FlashGuard.on:
		mat.emission_energy_multiplier = FlashGuard.info(emit)
	return mat


static func dress_model(inst: Node3D, old_works := false) -> Node3D:
	if inst == null:
		return null
	var views: Array = inst.find_children("*", "MeshInstance3D", true, false)
	if inst is MeshInstance3D:
		views.append(inst)
	for node in views:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		var mesh_copy: Mesh = mi.mesh.duplicate()
		for i in mesh_copy.get_surface_count():
			var orig := mesh_copy.surface_get_material(i)
			var sname := (mesh_copy as ArrayMesh).surface_get_name(i) if mesh_copy is ArrayMesh else ""
			var mat: StandardMaterial3D
			if orig is StandardMaterial3D:
				mat = (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				mat = StandardMaterial3D.new()
			if orig != null and orig.resource_name != "":
				mat.resource_name = orig.resource_name
			if _is_glow_slot(orig, sname):
				if mat.emission_enabled:
					var capped := minf(mat.emission_energy_multiplier, 1.15)
					mat.emission_energy_multiplier = FlashGuard.info(capped) if FlashGuard.on else capped
			else:
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = Color.WHITE
				mat.albedo_texture = Palette.painted_texture(128)
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3.ONE * (2.4 if old_works else 2.8)
				if old_works:
					mat.metallic = 0.0
					mat.roughness = 0.50
					mat.metallic_specular = 0.35
				else:
					mat.metallic = 0.50
					mat.roughness = 0.38
					mat.metallic_specular = 0.52
					mat.rim_enabled = true
					mat.rim = 0.35
					mat.rim_tint = 0.25
			mesh_copy.surface_set_material(i, mat)
		mi.mesh = mesh_copy
	return inst


static func scaled_damage(ctx, base: float, scale := 1.0) -> float:
	var punch := 0.0
	if ctx != null and ctx.build != null and ctx.build.has_method("punch_bonus"):
		punch = float(ctx.build.punch_bonus())
	var mult := float(ctx.tuning.mod("weapon_damage")) if ctx != null and ctx.tuning != null else 1.0
	return (base + punch) * mult * scale


static func pattern_level(ctx, id: String) -> int:
	if ctx != null and ctx.build != null and ctx.build.has_method("pattern_level"):
		return int(ctx.build.pattern_level(id))
	return ctx.run.parts.count(id) if ctx != null and ctx.run != null else 0


static func flat_aim(ctx) -> Vector3:
	var forward: Vector3 = ctx.aim_forward()
	forward.y = 0.0
	return forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD


static func target_spot(ctx, combat, lock_reach: float, ahead: float) -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	var near: Array = combat.nearest_enemies(ball, lock_reach, 1)
	if not near.is_empty() and is_instance_valid(near[0]):
		return (near[0] as Node3D).global_position
	return free_spot(combat, ball, ball + flat_aim(ctx) * ahead)


# Where a strike aimed at `at` with nothing to lock onto lands: at the foot of a wall in the way,
# since from on top of it the blow would not reach the ground the ball is on.
static func free_spot(combat, ball: Vector3, at: Vector3) -> Vector3:
	return Reach.foot(ball, at, func(point: Vector3) -> float: return Telegraph.ground_under(combat.ground, point))


static func enemy_hull(enemy: Node3D, fallback := 0.6) -> float:
	var r = enemy.get("radius")
	return float(r) if r != null else fallback


static func strike_and_chain(combat, enemy: Node3D, spec: Dictionary) -> void:
	var dmg := float(spec["damage"])
	var kind := String(spec["kind"])
	var knock := float(spec["knock"])
	var source := String(spec["source"])
	combat.apply_kit_hit(enemy, kind, dmg, spec["dir"], {
		"knock": knock,
		"source": source,
		"impact": String(spec.get("impact", "")),
	})
	var jumps := int(spec.get("jumps", 0))
	if jumps > 0:
		var bolt := {
			"damage": dmg,
			"chain_jumps": jumps,
			"chain_range": float(spec.get("chain_range", 8.0)),
			"chain_falloff": float(spec.get("chain_falloff", 0.7)),
			"kind": kind,
			"knock": knock,
			"source": source,
		}
		bolt["color"] = peak(spec["color"])
		combat.chain_from(enemy, spec.get("at", enemy.global_position), bolt)
