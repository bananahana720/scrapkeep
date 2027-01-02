extends RefCounted

const WorldLook := preload("res://src/presentation/world_look.gd")
const Worlds := preload("res://src/core/worlds.gd")

const TONEMAP_MODE: Environment.ToneMapper = Environment.TONE_MAPPER_AGX

const BASE := {
	"tonemap_mode": TONEMAP_MODE,
	"tonemap_agx_white": 16.29,
	"tonemap_agx_contrast": 1.25,
	"adjustment_enabled": true,
	"glow_intensity": 0.18,
	"glow_hdr_threshold": 1.5,
}

const WORLD_CONTRAST := Worlds.LOOK_CONTRAST
const DEFAULT_CONTRAST := 1.05


static func contrast_for(look: Dictionary) -> float:
	var key := String(look.get("name", ""))
	return float(WORLD_CONTRAST.get(key, DEFAULT_CONTRAST))


static func menu(env: Environment, exposure: float) -> void:
	for key in BASE:
		env.set(key, BASE[key])
	env.tonemap_exposure = exposure
	env.adjustment_saturation = WorldLook.ROWS[1].saturation
