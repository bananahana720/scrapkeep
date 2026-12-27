# 2026-10-12 FIXTURE-ADAPT: 38addaa made bot hands read kit.hooked and player.abilities; keep them idle here.
extends SceneTree

const AbilityState := preload("res://src/core/ability_state.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const T := preload("res://tests/support/t.gd")

# The engineer's plant precedence in bot_driver.gd _act: while the fight climb is on, the climb
# waypoint is the steer; off the climb, a plant face can still replace it. The kit, threats
# and the stick are stubbed so only _act's choice is under test.

const CLIMB_STEP := Vector3(10.0, 24.0, -62.0)
const FACE := Vector3(4.0, 30.0, -76.0)


class FakeKit:
	var mounted := false
	var hooked := false


class FakePlayer:
	var kit := FakeKit.new()
	var abilities := AbilityState.new()
	var in_reach := false

	func mount_ready() -> bool:
		return in_reach

	func ball_position() -> Vector3:
		return Vector3(20.0, 17.0, -42.0)


class FakeGame:
	var bot_driven := false
	var player := FakePlayer.new()


class Probe extends BotDriver:
	var climbing := false
	var plants := 0
	var steered := Vector3.INF

	func _init(game_ref) -> void:
		super(game_ref, "completionist", 6)

	func _engineer() -> bool:
		return true

	func _climbing(_ball: Vector3, _at: Vector3) -> bool:
		return climbing

	func _plant(_fight: Node3D, _delta: float) -> Vector3:
		plants += 1
		return FACE

	func _threats() -> Array:
		return []

	func _specials(_fight: Node3D, _pressed_by_threat: bool) -> void:
		pass

	func _drive(steer: Vector3, _aim, _delta: float, _cornering := false) -> void:
		steered = steer

	func check_mount(t, target: Node3D, delta: float) -> void:
		_plant_state = "seek"
		_plant_face = game.player.ball_position() + Vector3.FORWARD * 2.0
		for _tick in 3:
			super._plant(target, delta)
		t.check("a nearby face outside mount reach gets no presses", not source.press.has("mount_pressed"))
		game.player.in_reach = true
		var face := _plant_face
		t.eq("the bot keeps steering toward the face", super._plant(target, delta), face)
		t.check("the first usable mount gets the press", source.press.get("mount_pressed", false))

	func check_ram(t, warden: Node3D, fight: Node3D, step: Vector3, delta: float) -> void:
		_plant_state = "seek"
		_hoist_fight(warden, delta)
		t.eq("open hoist Warden: the bot rolls at him", steered, warden.mount_driver.pit.rig.global_position)
		t.eq("open hoist Warden: the plant cycle does not run", plants, 0)
		t.eq("open hoist Warden: a seek in progress drops to idle", _plant_state, "idle")
		_act(step, null, delta, fight)
		t.eq("after the opening the plant cycle runs again", plants, 1)


class FakeRig:
	var global_position := Vector3(2.0, 0.0, 3.0)


class FakePit:
	var rig := FakeRig.new()

	func job(_target: Node3D) -> String:
		return "ram_warden"


class FakeDriver:
	var pit := FakePit.new()


class OpenWarden extends Node3D:
	var mount_driver := FakeDriver.new()

	func staggered() -> bool:
		return true


var _done := false


func _process(_delta: float) -> bool:
	if _done:
		return false
	_done = true
	var t := T.new("bot_plant_climb_test")
	var fight := Node3D.new()
	root.add_child(fight)
	fight.global_position = Vector3(-20.0, 37.6, -115.0)

	var up := Probe.new(FakeGame.new())
	up.climbing = true
	up._act(CLIMB_STEP, null, 1.0 / 90.0, fight)
	t.check("climbing: the climb waypoint stays the steer", up.steered == CLIMB_STEP, str(up.steered))
	t.eq("climbing: the plant cycle does not run", up.plants, 0)

	var stale := Probe.new(FakeGame.new())
	stale._plant_state = "seek"
	stale.climbing = true
	stale._act(CLIMB_STEP, null, 1.0 / 90.0, fight)
	t.eq("climbing: a seek in progress drops to idle", stale._plant_state, "idle")
	t.check("climbing: the dropped seek does not steer", stale.steered == CLIMB_STEP, str(stale.steered))

	var level := Probe.new(FakeGame.new())
	level.climbing = false
	level._act(CLIMB_STEP, null, 1.0 / 90.0, fight)
	t.check("level: the plant face replaces the steer", level.steered == FACE, str(level.steered))
	t.eq("level: the plant cycle runs", level.plants, 1)

	var warden := OpenWarden.new()
	root.add_child(warden)
	Probe.new(FakeGame.new()).check_ram(t, warden, fight, CLIMB_STEP, 1.0 / 90.0)
	warden.free()

	Probe.new(FakeGame.new()).check_mount(t, fight, 1.0 / 90.0)
	fight.free()
	quit(t.verdict())
	return false
