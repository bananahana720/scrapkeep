extends SceneTree
# PLANT --plant-share-without-line -> [no line: nothing is built, the line let go early: nothing is built]

const T := preload("res://tests/support/t.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const RADIUS := 24.0
const SPEED := 20.0
var t := T.new("flume_build_share_test")


class Unhooked extends Pump:
	func build_share() -> float:
		return clampf(swing.lift, 0.0, 1.0)


func _initialize() -> void:
	for hz: int in [60, 90, 120]:
		_wind(hz)
	quit(t.verdict())


func _pump() -> Pump:
	return Unhooked.new() if T.plant_active("--plant-share-without-line") else Pump.new()


# Rolls round the pump on a tight line for one tick, or without one.
func _roll(pump: Pump, hz: int, tick: int, attached := true, released := false) -> Swing.Beat:
	var at := Vector2.RIGHT.rotated(tick * SPEED / (RADIUS * hz))
	return pump.swing.step(1.0 / hz, at * RADIUS, -at.orthogonal() * SPEED, attached, 0.0, released)


func _wind(hz: int) -> void:
	var case := "%d Hz, " % hz
	var pump := _pump()
	t.eq(case + "at the start nothing is built", pump.build_share(), 0.0)
	pump.swing.lift = 0.45
	_roll(pump, hz, 0, false)
	t.eq(case + "no line: nothing is built", pump.build_share(), 0.0)
	pump.swing.lift = 0.0
	var tick := 0
	var last := 0.0
	var falls := 0
	var apart := 0
	while not pump.swing.ready() and tick < hz * 20:
		_roll(pump, hz, tick)
		tick += 1
		falls += int(pump.build_share() < last)
		apart += int(pump.build_share() != pump.swing.lift)
		last = pump.build_share()
	t.eq(case + "it follows the cap", apart, 0)
	t.eq(case + "it never falls while the wheel is wound", falls, 0)
	t.eq(case + "it ends full", pump.build_share(), 1.0)
	for i in roundi(hz * 0.2):
		_roll(pump, hz, tick + i)
	t.eq(case + "it stays full on the open cap", pump.build_share(), 1.0)
	t.eq(case + "letting go opens the cap", _roll(pump, hz, tick, false, true), Swing.Beat.OPEN)
	pump.swing.advance()
	t.eq(case + "after the horn is torn off nothing is built", pump.build_share(), 0.0)
	pump = _pump()
	for i in roundi(hz * 0.5):
		_roll(pump, hz, i)
	t.check(case + "partly wound, something is built", pump.build_share() > 0.0 and pump.build_share() < 1.0, "%.2f" % pump.build_share())
	_roll(pump, hz, 0, false)
	t.check(case + "the cap keeps part of its lift", pump.swing.lift > 0.0)
	t.eq(case + "the line let go early: nothing is built", pump.build_share(), 0.0)
	t.eq(case + "a new fight starts with nothing", _pump().build_share(), 0.0)
