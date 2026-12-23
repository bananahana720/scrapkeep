extends RefCounted
# How hot the ball is, from 0 cold to 1 white, and past white in the few fires that burn blue. Fire fills it, air takes it back slowly, water takes all of it at once
# and pays it back as steam. Knows nothing of nodes: the fires and pools are world/heat_works.gd.

# Seconds in fire from cold to white, and in air from white to cold.
const FILL_S := 0.55
const COOL_S := 16.0
# From here on wax runs, glass lets go and a fuse catches.
const HOT := 0.35
# A white ball may stay this long in fire before its shell goes soft, and then pays one big hit every so often.
const SOFT_S := 1.6
const BURN_EVERY_S := 1.2
# What steam gives: straight up, and along the way the ball already rolls.
const STEAM_UP := Vector2(12.0, 29.0)
const STEAM_ON := 7.0
const STEAM_FROM := 0.12
# Coming down hard into the water: more height, no push onward.
const PLUNGE_UP := 1.3
# Clock sums fall a hair short of round seconds.
const SLACK_S := 0.0001

var value := 0.0
var _over_s := 0.0
var _next_burn := SOFT_S


func hot() -> bool:
	return value >= HOT


# 0 to 1: how close the shell is to going soft.
func softness() -> float:
	return clampf(_over_s / SOFT_S, 0.0, 1.0)


func reset() -> void:
	value = 0.0
	_over_s = 0.0
	_next_burn = SOFT_S


# `top` is how hot this fire can make a ball. True on the tick a burn lands.
func step(delta: float, in_fire: bool, top := 1.0) -> bool:
	if not in_fire:
		value = maxf(0.0, value - delta / COOL_S)
		_over_s = maxf(0.0, _over_s - delta * 2.0)
		_next_burn = SOFT_S
		return false
	var room := maxf(0.0, top - value) * FILL_S
	value = maxf(value - delta / COOL_S, minf(top, value + delta / FILL_S))
	_over_s += maxf(0.0, delta - room)
	if _over_s < _next_burn - SLACK_S:
		return false
	_next_burn += BURN_EVERY_S
	return true


# The speed a ball leaves the water with, or `velocity` itself when it is too cold to make steam. It never loses speed
# along its way, however it came in.
func quench(velocity: Vector3, plunging := false) -> Vector3:
	if value < STEAM_FROM:
		value = 0.0
		return velocity
	var heat := value
	reset()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var up := lerpf(STEAM_UP.x, STEAM_UP.y, heat) * (PLUNGE_UP if plunging else 1.0)
	if not plunging and flat.length() > 1.0:
		flat += flat.normalized() * STEAM_ON * heat
	return Vector3(flat.x, maxf(up, velocity.y), flat.z)
