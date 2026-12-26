class_name MindSurfaces
extends RefCounted

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const SHADER_PATH := "res://assets/shaders/mind_machine.gdshader"
const AH_PATH := "res://assets/textures/surfaces/mind_ah.webp"
const NR_PATH := "res://assets/textures/surfaces/mind_nr.webp"
const GLASS_NORMAL_PATH := "res://assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png"

const SLOT_MODES := {
	"mn_iron": 0,
	"mn_brass": 1,
	"mn_enamel": 2,
	"mn_oiled_iron": 3,
	"mn_leather": 4,
	"mn_cuff_band": 5,
	"mn_guide": 6,
	"mn_sign_plate": 7,
	"mn_sign_bar": 8,
	"hall_ashlar_bank": 9,
	"hall_rib_iron": 10,
	"mn_weak_green": 11,
	"mn_lamp_dead": 12,
}

static var _cache := {}


static func reset_for_tests() -> void:
	_cache.clear()


static func material_for(slot: String, tint := Color.WHITE) -> Material:
	var key := "%s:%s" % [slot, tint.to_html(true)]
	if _cache.has(key):
		return _cache[key]
	var mat: Material
	if SLOT_MODES.has(slot):
		var sm := ShaderMaterial.new()
		sm.resource_name = slot
		sm.shader = load(SHADER_PATH)
		sm.set_shader_parameter("mind_ah", BackgroundLoads.scan(AH_PATH))
		sm.set_shader_parameter("mind_nr", BackgroundLoads.scan(NR_PATH))
		sm.set_shader_parameter("slot_mode", int(SLOT_MODES[slot]))
		sm.set_shader_parameter("tint", tint)
		sm.set_shader_parameter("dim_factor", 1.0)
		sm.set_shader_parameter("chase_cut_max_dist", CHASE_CUT_MAX_DIST)
		mat = sm
	elif slot == "lamp_glass":
		# Off state = dull dark red glass, zero shine. Fight code raises emission to #ff3420 only during attacks.
		var lm := StandardMaterial3D.new()
		lm.resource_name = "lamp_glass"
		lm.albedo_color = Color("3c1412")
		lm.roughness = 0.24
		lm.metallic = 0.08
		lm.normal_enabled = true
		lm.normal_texture = load(GLASS_NORMAL_PATH) as Texture2D
		lm.normal_scale = 0.12
		lm.emission_enabled = false
		lm.emission = Color("ff3420")
		lm.emission_energy_multiplier = 0.0
		mat = lm
	elif slot == "mn_lamp_lit" or slot.begins_with("mn_lamp_") and slot != "mn_lamp_dead":
		# Dimmable warm window/lamp/dial glow; unique mn_lamp_1..9 slots let each head lamp die independently!
		var wm := StandardMaterial3D.new()
		wm.resource_name = slot
		wm.albedo_color = Color("dfc692")
		wm.roughness = 0.42
		wm.normal_enabled = true
		wm.normal_texture = load(GLASS_NORMAL_PATH) as Texture2D
		wm.normal_scale = 0.14
		wm.emission_enabled = true
		wm.emission = Color("e8b96a")
		wm.emission_energy_multiplier = FlashGuard.emit(0.46)
		mat = wm
	elif slot == "mn_glass":
		var gm := StandardMaterial3D.new()
		gm.resource_name = "mn_glass"
		gm.albedo_color = Color(0.84, 0.90, 0.92, 0.10)
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.roughness = 0.08
		gm.metallic = 0.10
		gm.normal_enabled = true
		gm.normal_texture = load(GLASS_NORMAL_PATH) as Texture2D
		gm.normal_scale = 0.08
		mat = gm
	else:
		return null
	_cache[key] = mat
	return mat


const CHASE_CUT_MAX_DIST := 16.0


static func cut_allowed(eye_pos: Vector3, ball_pos: Vector3, ball_radius: float, max_dist := CHASE_CUT_MAX_DIST) -> bool:
	return ball_radius > 0.0 and eye_pos.distance_to(ball_pos) < max_dist


static func solid_material_for(slot: String, tint := Color.WHITE) -> Material:
	return material_for(slot, tint)


static func dress(root: Node, cuff_tint := Color.WHITE) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var orig := mi.mesh.surface_get_material(s)
			if orig == null:
				continue
			var sname := String(orig.resource_name)
			var use_tint := cuff_tint if sname == "mn_cuff_band" else Color.WHITE
			var dressed := material_for(sname, use_tint)
			if dressed != null:
				mi.set_surface_override_material(s, dressed)


static func set_lamp_dead(root: Node, index: int, dead := true) -> void:
	var lamp := root.find_child("Lamp_%d" % index, true, false) as MeshInstance3D
	if lamp == null or lamp.mesh == null:
		return
	var slot := "mn_lamp_dead" if dead else ("mn_lamp_%d" % index)
	var m := material_for(slot)
	if m != null:
		lamp.set_surface_override_material(0, m)


static func set_dim(root: Node, factor: float) -> void:
	var f := clampf(factor, 0.15, 1.0)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s)
			if m is ShaderMaterial and String(m.resource_name) in ["mn_guide", "mn_weak_green"]:
				m.set_shader_parameter("dim_factor", f)
			elif m is StandardMaterial3D and String(m.resource_name).begins_with("mn_lamp_"):
				m.emission_energy_multiplier = FlashGuard.emit(0.46 * f)
