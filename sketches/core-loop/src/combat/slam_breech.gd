extends RefCounted

# A breech for the gun that charges. A charged shot throws it open, and until it is shut again the gun is dead. It cranks
# itself shut slowly. A ball that rams a machine, slams down or falls from high up slams a whole shot home, whether the breech hangs
# open, stands shut or is being charged: the next pull fires it at once, and that throws the breech open again. A pull
# while it hangs open jams the crank for a moment.

const Weapons := preload("res://src/combat/weapons.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const Tuning := preload("res://src/combat/slam_breech_tuning.gd")

signal opened(charge: float, slammed: bool, row: int)
signal slammed_shut(row: int)
signal cranked_shut
signal clacked
signal unloaded
signal kicked(gain: float)

const OFF := ""
const SHUT := "shut"
const OPEN := "open"
const LOADED := "loaded"
const STEERS_ALONG := 0.5
const SLAMS := ["ram", "slam", "stomp"]

var tuning: Tuning
var state := SHUT
# Slammed shots one after the other, without the crank or a clack between them.
var row := 0

var _left := 0.0
var _whole := 1.0
var _late := 0.0
var _jammed := false
var _air := 0.0
var _down := 0.0
var _dead := false
var _slammed_last := false


func _init(numbers: Tuning) -> void:
	tuning = numbers


func reset() -> void:
	state = SHUT
	row = 0
	_left = 0.0
	_late = 0.0
	_jammed = false
	_air = 0.0
	_down = 0.0
	_dead = false
	_slammed_last = false


# How far the crank has come, 0 to 1. 1 when it is shut.
func shut_share() -> float:
	return 1.0 - clampf(_left / _whole, 0.0, 1.0) if state == OPEN else 1.0


func jammed() -> bool:
	return state == OPEN and _jammed


# Every tick, whatever weapon is in hand: the crank, the wait of a loaded shot, and how long the ball has been in the
# air. The landing is told in the tick after the last one in the air at the latest, so that time stands a moment longer.
func tick(delta: float, grounded: bool) -> void:
	if grounded:
		_down += delta
		if _down > 0.05:
			_air = 0.0
	else:
		_air += delta
		_down = 0.0
	_late = maxf(0.0, _late - delta)
	if state == SHUT:
		return
	_left -= delta
	if _left > 0.0:
		return
	var was := state
	state = SHUT
	row = 0
	if was == OPEN:
		cranked_shut.emit()
	else:
		unloaded.emit()


# Before the driver's step: what the breech does to the trigger in this tick.
func before(delta: float, pulled: bool, held: bool, context: Dictionary, driver: WeaponDriver) -> void:
	if state == OPEN:
		# Only a pull into the open breech waits for it. A finger still down from the last shot has to pull again.
		_dead = pulled or (_dead and held)
		if pulled:
			_pull_open(delta)
		context["silent"] = true
	elif not context.get("silent", false):
		# Shut again under a finger that never let go counts as a pull now.
		if _late > 0.0 or (_dead and held and not pulled):
			context["late_pull"] = true
		_late = 0.0
		_dead = false
	if state == LOADED:
		if driver.breech != LOADED:
			driver.make_ready()
		driver.arm_instant_max_charge(_left + delta)
	driver.breech = state


# Another weapon is in hand: a pull that waited is forgotten.
func put_away() -> void:
	_late = 0.0
	_dead = false


func _pull_open(delta: float) -> void:
	if _left <= tuning.early_pull_s:
		_late = tuning.early_pull_s + delta
	elif not _jammed:
		_jammed = true
		_left += tuning.clack_s
		_whole += tuning.clack_s
		row = 0
		clacked.emit()


# After it: what the slammed shot is, and the breech falls open. The later bolts of a shot that comes in several hit
# as hard as the first, but it is one shot: they neither open the breech nor use up a loaded one. True if one opened it.
func after(shots: Array, driver: WeaponDriver) -> bool:
	var fell := false
	for shot: Dictionary in shots:
		if String(shot.get("kind", "")) != WeaponDriver.SHOT_CHARGED:
			continue
		if shot.has("follow"):
			if _slammed_last:
				_make_heavy(shot)
			continue
		var charge := float(shot.get("charge", 0.0))
		_slammed_last = state == LOADED
		row = row + 1 if _slammed_last else 0
		if _slammed_last:
			_make_heavy(shot)
		if charge < tuning.opens_at:
			continue
		state = OPEN
		_jammed = false
		_late = 0.0
		_left = tuning.crank_s
		_whole = tuning.crank_s
		driver.breech = state
		opened.emit(charge, _slammed_last, row)
		fell = true
	return fell


func _make_heavy(shot: Dictionary) -> void:
	shot["damage_mult"] = float(shot["damage_mult"]) * tuning.damage_mult
	shot["pierce_pass"] = int(shot.get("pierce_pass", 0)) + tuning.through
	shot["knock_mult"] = float(shot.get("knock_mult", 1.0)) * tuning.knock_mult


# What the ball gains along its own way from a shot this charged: only from one that points behind it, and never while
# the player steers somewhere else. `wish` is where they steer, zero when they let it roll.
func push(charge: float, aim: Vector3, going: Vector3, wish: Vector3) -> float:
	var flat := Vector2(going.x, going.z)
	var steer := Vector2(wish.x, wish.z)
	if flat.length() < 1.0 or (steer.length() > 0.1 and steer.normalized().dot(flat.normalized()) < STEERS_ALONG):
		return 0.0
	var behind := -Vector2(aim.x, aim.z).dot(flat.normalized())
	return tuning.push_on * charge * clampf((behind - tuning.push_from) / (1.0 - tuning.push_from), 0.0, 1.0)


func tell_push(gain: float) -> void:
	kicked.emit(gain)


func on_landed() -> void:
	if _air >= tuning.air_s:
		_slam()
	_air = 0.0


func on_struck(kind: String) -> void:
	if kind in SLAMS:
		_slam()


func _slam() -> void:
	_left = tuning.loaded_s
	_whole = tuning.loaded_s
	if state == LOADED:
		return
	state = LOADED
	_jammed = false
	slammed_shut.emit(row)
