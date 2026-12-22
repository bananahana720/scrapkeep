extends RefCounted

# Every noise somebody could hear. How loud is in metres: how far away it can
# still be heard. `who` is a short name (ball, hook, pipe, tin, splash, warden),
# `machine` the body that made it, so that nobody runs towards its own noise.
#   NoiseCall.make(at, 30.0, "pipe")
#   NoiseCall.bus.made.connect(func(at, metres, who, machine): ...)
#   NoiseCall.heard(my_place, 2.0, self)  -> {} or the loudest: at, metres, who, machine, left, seconds
const Tuning := preload("res://src/movement/tuning.gd")

const KEPT := 64
const LANDING_METRES := 1.5
const SLAM_METRES := 45.0
const SMASH_METRES := 2.0
const ROLL_METRES := 1.0
const ROLL_EVERY_S := 0.25


class Bus:
	extends RefCounted
	signal made(at: Vector3, metres: float, who: String, machine: Node3D)


static var bus := Bus.new()
static var _kept: Array[Dictionary] = []
static var _rolled := -1


static func reset_for_tests() -> void:
	bus = Bus.new()
	_kept.clear()
	_rolled = -1


static func forget() -> void:
	_kept.clear()
	_rolled = -1


static func make(at: Vector3, metres: float, who: String, machine: Node3D = null) -> void:
	if metres <= 0.0:
		return
	if _kept.size() >= KEPT:
		_kept.pop_front()
	_kept.append({"at": at, "metres": metres, "who": who, "frame": Engine.get_physics_frames(),
		"machine": weakref(machine) if machine != null else null})
	bus.made.emit(at, metres, who, machine)


# The noise that came loudest to `place` in the last `seconds`, or {}. `left` is
# how many metres further it would still have carried.
static func heard(place: Vector3, seconds: float, listener: Node3D = null) -> Dictionary:
	var now := Engine.get_physics_frames()
	var ticks := float(Engine.physics_ticks_per_second)
	var best := {}
	for noise in _kept:
		var ago := float(now - int(noise.frame)) / ticks
		var machine = noise.machine.get_ref() if noise.machine != null else null
		if ago > seconds + 0.0001 or (listener != null and machine == listener):
			continue
		var left := carried(noise.at, place, noise.metres)
		if left >= 0.0 and (best.is_empty() or left > float(best.left)):
			best = {"at": noise.at, "metres": noise.metres, "who": noise.who, "machine": machine, "left": left, "seconds": ago}
	return best


# Metres a noise has left when it gets to `place`, below zero when it does not.
# Rock and rooms that swallow sound belong here.
static func carried(from: Vector3, place: Vector3, metres: float) -> float:
	return metres - from.distance_to(place)


static func follow_ball(events, player) -> void:
	events.run_started.connect(func(_class_id: String): forget())
	events.stage_entered.connect(func(_stage: int, _retry: bool): forget())
	events.landed.connect(func(impact: float): make(player.ball_position(), impact * LANDING_METRES, "ball"))
	events.slammed.connect(func(at: Vector3, strength: float, _flatness: float): make(at, strength * SLAM_METRES, "ball"))
	events.harpoon_smashed.connect(func(_enemy: Node3D, at: Vector3, speed: float): make(at, speed * SMASH_METRES, "hook"))


static func roll(player) -> void:
	var speed: float = player.planar_velocity().length()
	if speed < Tuning.ROLL_NOISE_SPEED or not player.state.grounded:
		return
	var now := Engine.get_physics_frames()
	if _rolled >= 0 and now - _rolled < roundi(ROLL_EVERY_S * Engine.physics_ticks_per_second):
		return
	_rolled = now
	make(player.ball_position(), speed * ROLL_METRES, "ball")
