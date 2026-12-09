extends RefCounted

const WorldLook := preload("res://src/presentation/world_look.gd")

const BASE := {
	"tonemap_mode": Environment.TONE_MAPPER_AGX,
	"tonemap_agx_white": 16.29,
	"tonemap_agx_contrast": 1.25,
	"adjustment_enabled": true,
	"glow_intensity": 0.18,
	"glow_hdr_threshold": 1.5,
}

# Unified 3-world illustrated contrast and cool-shadow / warm-key ratios anchored to PR-01 boards.
const WORLD_CONTRAST := {
	"spillway": 1.06,
	"dig": 1.11,
	"highdraft": 1.09,
	"camp": 1.06,
	"brindle": 1.07,
	"waking": 1.10,
	"mind": 1.08,
}
const DEFAULT_CONTRAST := 1.05


static func contrast_for(look: Dictionary) -> float:
	var key := String(look.get("name", ""))
	return float(WORLD_CONTRAST.get(key, DEFAULT_CONTRAST))


static func menu(env: Environment, exposure: float) -> void:
	for key in BASE:
		env.set(key, BASE[key])
	env.tonemap_exposure = exposure
	env.adjustment_saturation = WorldLook.ROWS[1].saturation
