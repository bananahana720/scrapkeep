extends OmniLight3D
# The light a ball gives off by itself: `cold` always, up to `white` when it glows. The one who owns the ball calls show_at() every frame.

const FlashGuard := preload("res://src/core/flash_guard.gd")

const RANGE_M := 30.0
const UP_M := 1.5
const COLD_COLOR := Color(1.0, 0.9, 0.75)
# From this share of the glow on the light has the glow's own colour.
const COLOR_FULL := 0.25

var cold := 1.2
var white := 7.0


func _init(cold_energy := 1.2, white_energy := 7.0) -> void:
	cold = cold_energy
	white = white_energy
	omni_range = RANGE_M
	shadow_enabled = true
	top_level = true


# `at` is the ball's shown place, `glow` runs from 0 to 1 and a little past it.
func show_at(at: Vector3, glow: float, color: Color) -> void:
	global_position = at + Vector3.UP * UP_M
	light_color = COLD_COLOR.lerp(color, clampf(glow / COLOR_FULL, 0.0, 1.0))
	light_energy = maxf(cold, FlashGuard.spike(cold, glow * white))
	visible = light_energy > 0.0
