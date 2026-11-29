extends RefCounted

const Intent := preload("res://src/movement/intent.gd")

const MASSES := [0.0, 450.0, 990.0]
const SPEED := 30.0
const TURN_SPEED := 14.0
const TURN_FRAMES := 30
const SETTLE_FRAMES := 5
const CLASS_INDEX := 1


class Dummy:
	extends Node3D
	var hp := 1.0e9

	func take_damage(amount: float, _source := "") -> float:
		hp -= amount
		return amount

	func is_dead() -> bool:
		return false


func measure(game, mass: float):
	game.run.mass = mass
	var combat = game.combat
	var kit = game.player.kit
	var dummy := Dummy.new()
	game.add_child(dummy)
	kit.sprinting = true
	var ram: Dictionary = combat.resolve(dummy, "ram", SPEED)
	var before: float = dummy.hp
	combat.strike(dummy, "ram", SPEED)
	var ram_delivered: float = before - dummy.hp
	kit.sprinting = false
	var smash: Dictionary = combat.resolve(dummy, "slam", SPEED)
	dummy.queue_free()
	var heading = await _turn(game)
	return {"mass": mass, "heft": combat.heft(), "ram_dealt": float(ram["dealt"]), "ram_delivered": ram_delivered,
		"smash_dealt": float(smash["dealt"]), "heading": heading}


func _turn(game):
	var ctx = game.ctx
	var spawn: Vector3 = ctx.terrain.spawn_point(1)
	var at: Vector3 = ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.source = Intent.Scripted.new()
	game.player.reset_to(at, Vector3(0.0, 0.0, -TURN_SPEED))
	for _i in SETTLE_FRAMES:
		await game.get_tree().physics_frame
		game.player.reset_to(at, Vector3(0.0, 0.0, -TURN_SPEED))
	var source := Intent.Scripted.new()
	source.hold = {"move": Vector2(1.0, 0.0)}
	game.player.source = source
	for _i in TURN_FRAMES:
		await game.get_tree().physics_frame
	var v: Vector3 = game.player.planar_velocity()
	game.player.source = Intent.Scripted.new()
	return atan2(v.x, -v.z)
