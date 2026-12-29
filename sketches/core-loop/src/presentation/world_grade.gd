extends RefCounted

const WorldLook := preload("res://src/presentation/world_look.gd")
const Worlds := preload("res://src/core/worlds.gd")

const BASE := {
	"tonemap_mode": Environment.TONE_MAPPER_AGX,
	"tonemap_agx_white": 16.29,
	"tonemap_agx_contrast": 1.25,
	"adjustment_enabled": true,
	"glow_normalized": true,
	"glow_intensity": 0.24,
	"glow_strength": 0.92,
	"glow_bloom": 0.0,
	"glow_hdr_threshold": 1.5,
	"glow_hdr_scale": 2.0,
	"glow_hdr_luminance_cap": 8.0,
	"glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN,
	"glow_levels/1": 0.0,
	"glow_levels/2": 0.45,
	"glow_levels/3": 1.0,
	"glow_levels/4": 0.72,
	"glow_levels/5": 0.38,
	"glow_levels/6": 0.14,
	"glow_levels/7": 0.0,
}

const DEFAULT_EXPOSURE_PROFILE := {
	"auto_exposure_scale": 0.42,
	"auto_exposure_min_sensitivity": 80.0,
	"auto_exposure_max_sensitivity": 135.0,
	"auto_exposure_speed": 0.85,
}

# Tightly bounded physical CameraAttributesPractical adaptation per world/arena look.
# Bright sunlit canyons gently pull back (lower min sensitivity), dark shafts and halls
# gently open up (higher max sensitivity), and speed stays smooth so luminance never pumps.
const EXPOSURE_PROFILES := {
	"spillway": {
		"auto_exposure_scale": 0.42,
		"auto_exposure_min_sensitivity": 78.0,
		"auto_exposure_max_sensitivity": 132.0,
		"auto_exposure_speed": 0.95,
	},
	"dig": {
		"auto_exposure_scale": 0.44,
		"auto_exposure_min_sensitivity": 85.0,
		"auto_exposure_max_sensitivity": 168.0,
		"auto_exposure_speed": 0.80,
	},
	"highdraft": {
		"auto_exposure_scale": 0.40,
		"auto_exposure_min_sensitivity": 72.0,
		"auto_exposure_max_sensitivity": 128.0,
		"auto_exposure_speed": 1.00,
	},
	"kilns": {
		"auto_exposure_scale": 0.43,
		"auto_exposure_min_sensitivity": 82.0,
		"auto_exposure_max_sensitivity": 156.0,
		"auto_exposure_speed": 0.85,
	},
	"camp": {
		"auto_exposure_scale": 0.42,
		"auto_exposure_min_sensitivity": 84.0,
		"auto_exposure_max_sensitivity": 136.0,
		"auto_exposure_speed": 0.72,
	},
	"waking": {
		"auto_exposure_scale": 0.44,
		"auto_exposure_min_sensitivity": 88.0,
		"auto_exposure_max_sensitivity": 162.0,
		"auto_exposure_speed": 0.75,
	},
	"mind": {
		"auto_exposure_scale": 0.41,
		"auto_exposure_min_sensitivity": 76.0,
		"auto_exposure_max_sensitivity": 138.0,
		"auto_exposure_speed": 0.85,
	},
	"brindle": {
		"auto_exposure_scale": 0.40,
		"auto_exposure_min_sensitivity": 74.0,
		"auto_exposure_max_sensitivity": 124.0,
		"auto_exposure_speed": 0.90,
	},
	"great": {
		"auto_exposure_scale": 0.43,
		"auto_exposure_min_sensitivity": 84.0,
		"auto_exposure_max_sensitivity": 148.0,
		"auto_exposure_speed": 0.78,
	},
	"hole": {
		"auto_exposure_scale": 0.41,
		"auto_exposure_min_sensitivity": 76.0,
		"auto_exposure_max_sensitivity": 134.0,
		"auto_exposure_speed": 0.82,
	},
}

const WORLD_CONTRAST := Worlds.LOOK_CONTRAST
const DEFAULT_CONTRAST := 1.05


static func contrast_for(look: Dictionary) -> float:
	var key := String(look.get("name", ""))
	return float(WORLD_CONTRAST.get(key, DEFAULT_CONTRAST))


static func exposure_profile(look: Dictionary) -> Dictionary:
	var key := String(look.get("name", ""))
	var profile: Dictionary = EXPOSURE_PROFILES.get(key, DEFAULT_EXPOSURE_PROFILE)
	return profile.duplicate()


static func menu(env: Environment, exposure: float) -> void:
	for key in BASE:
		env.set(key, BASE[key])
	env.tonemap_exposure = exposure
	env.adjustment_saturation = WorldLook.ROWS[1].saturation
