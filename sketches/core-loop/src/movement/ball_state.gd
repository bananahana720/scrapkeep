extends RefCounted

const SpeedTier := preload("res://src/movement/speed_tier.gd")
const MAX_SLOPE_DOT := 0.45
const SWING_FADE_S := 0.15

var velocity := Vector3.ZERO
var grounded := false
var contact_normal := Vector3.UP
var air_actions := 1
var coyote := 0.0
var jump_buffer := 0.0
var boost_cooldown := 0.0
var boost_buffer := 0.0
var impact := 0.0
var tier := 0
var cruise_boost := 1.0
var steer_boost := 1.0
var grip_hold := 0.0
var carving := false
# How much a tight rope on something that does not give swings the ball: 0 not at all, 1 fully.
var swing := 0.0
# The wall the ball has just bounced off, and the seconds left in which that counts. Zero: none.
var bounced_off := Vector3.ZERO
var bounce_left := 0.0


# A fresh catch takes the ball over at once: every moment of steering left there costs the swing its speed.
func swing_from_catch() -> void:
	swing = 1.0


# The hook says on every tick whether the rope swings the ball. The change takes SWING_FADE_S either way.
func swing_on_rope(swings: bool, delta: float) -> void:
	swing = move_toward(swing, 1.0 if swings else 0.0, delta / SWING_FADE_S)


func bounce_off(normal: Vector3, seconds: float) -> void:
	bounced_off = normal
	bounce_left = seconds


func on_floor() -> bool:
	return grounded and contact_normal.y > MAX_SLOPE_DOT


func speed() -> float:
	return velocity.length()


func planar_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func refresh_tier(cruise: float) -> void:
	tier = SpeedTier.of(velocity.length(), cruise)


func tick_timers(delta: float) -> void:
	coyote = maxf(0.0, coyote - delta)
	jump_buffer = maxf(0.0, jump_buffer - delta)
	boost_cooldown = maxf(0.0, boost_cooldown - delta)
	boost_buffer = maxf(0.0, boost_buffer - delta)
	impact = maxf(0.0, impact - delta * 18.0)
	bounce_left = maxf(0.0, bounce_left - delta)
	if bounce_left <= 0.0:
		bounced_off = Vector3.ZERO


func reset() -> void:
	velocity = Vector3.ZERO
	grounded = false
	contact_normal = Vector3.UP
	air_actions = 1
	coyote = 0.0
	jump_buffer = 0.0
	boost_cooldown = 0.0
	boost_buffer = 0.0
	impact = 0.0
	tier = 0
	cruise_boost = 1.0
	steer_boost = 1.0
	grip_hold = 0.0
	carving = false
	swing = 0.0
	bounced_off = Vector3.ZERO
	bounce_left = 0.0
