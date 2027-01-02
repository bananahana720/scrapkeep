extends SceneTree

# PLANT --plant-no-warning -> [the recorder names the great ball and its shadow]

# The run recorder (tools/bot_fairness.gd) has to name the great ball as what hurt the player, and say whether its shadow
# lay on them long enough before: the one on its round and the one loose in the bowl.

const T := preload("res://tests/support/t.gd")
const BotFairness := preload("res://tools/bot_fairness.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const DT := 1.0 / 60.0
const PLAN := {"ring": 88.0, "mouths": [[-120.0, -84.0]], "fire": [-70.0, 0.0, 20.0], "water": [66.0, 0.0, 19.0], "gates": [], "foot": [0.0, 96.0]}
const ROUND := [[0.0, 0.0, 0.0, 20.0], [200.0, 0.0, 0.0, 20.0], [200.0, 0.0, 200.0, 20.0], [0.0, 0.0, 200.0, 20.0], [0.0, 0.0, 0.0, 20.0]]


class Hand:
	var at := Vector3(0, 500, 0)
	var state := {"velocity": Vector3.ZERO}
	var kit := {"hooked": false, "anchor_body": null}
	var tuning := Tuning.new()

	func release_grapple() -> void:
		pass

	func add_external_accel(_more: Vector3) -> void:
		pass

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Run:
	var stage := 1

	func alive() -> bool:
		return true


class Flow:
	func in_stage() -> bool:
		return true

	func state_name() -> String:
		return "stage"


class Game:
	extends Node
	var flow := Flow.new()
	var run := Run.new()
	var player := Hand.new()


# The ball comes to stand where the stone is in `meets_s`, so long before it. What the recorder says of the blow.
func _blow(loose: bool, meets_s: float, before_s: float) -> Variant:
	var game := Game.new()
	root.add_child(game)
	var fair := BotFairness.new()
	fair.setup(game, Callable())
	var stone: Node3D = _stone(loose, game.player)
	var struck := [false]
	stone.set("lands", func() -> bool:
		struck[0] = true
		fair.hit(GreatBall.CAUSE, 10.0)
		return true)
	if T.plant_active("--plant-no-warning"):
		stone.remove_from_group("world_telegraphs")
	var twin: Node3D = _stone(loose, Hand.new())
	for i in roundi(meets_s / DT):
		var _twin_rolls: Variant = twin.call("step", DT)
	var place: Vector3 = twin.call("centre")
	if loose:
		place = twin.to_global(place)
	twin.free()
	for i in roundi((meets_s + 2.0) / DT):
		if i == roundi((meets_s - before_s) / DT):
			game.player.at = place
		fair.tick(DT)
		var _rolls: Variant = stone.call("step", DT)
		if struck[0]:
			break
	var said: Variant = fair.record(true)["killing_hit"]
	stone.free()
	game.free()
	return said


func _stone(loose: bool, hand: Hand) -> Node3D:
	if loose:
		var bout := GreatBout.new()
		root.add_child(bout)
		bout.set_physics_process(false)
		bout.setup(hand, PLAN, func(_x: float, _z: float) -> float: return 6.0)
		return bout
	var ball := GreatBall.new()
	root.add_child(ball)
	ball.set_physics_process(false)
	ball.setup(hand, ROUND)
	return ball


func _initialize() -> void:
	var t := T.new("great_ball_record_test")
	await process_frame
	for loose: bool in [false, true]:
		var name := "loose" if loose else "on its round"
		var long: Variant = _blow(loose, 4.0, 3.5)
		var _named := t.check("%s: the recorder names the great ball and its shadow" % name, long == {"source": GreatBall.CAUSE, "bucket": "telegraphed"}, str(long))
		var short: Variant = _blow(loose, 4.0, 0.9)
		var _late := t.check("%s: whoever lands right before it was not warned" % name, short == {"source": GreatBall.CAUSE, "bucket": "untelegraphed"}, str(short))
		var stone := _stone(loose, Hand.new())
		var warns: Array = stone.call("telegraphs", Vector3(0, 500, 0))
		var _clear := t.check("%s: no warning for who is far from it" % name, warns.is_empty())
		stone.free()
	quit(t.verdict())
