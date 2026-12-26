extends "res://src/dev/sandbox_entry.gd"

# Machines that set each other off, against a mixed horde.

const SetOff := preload("res://src/combat/set_off.gd")
const PACE := 5.5

var rule: Node


func _init() -> void:
	title = "Set them off"
	how = "Ram a machine while it winds up: it goes off where you knock it, and so does whoever it meets."
	poke_name = "set one off"
	for row in 4:
		for i in 6:
			machines.append([_kind(row, i), (i - 2.5) * PACE + (PACE * 0.5 if row % 2 else 0.0), 2.0 + row * PACE])


# Runners in front and between, a few throwers behind, two heavy ones.
static func _kind(row: int, i: int) -> String:
	if row == 3:
		return ["lobber", "hooker", "chaser", "chaser", "hooker", "lobber"][i]
	if row == 2 and i in [1, 4]:
		return "plated_brute"
	return "chaser"


func start(room) -> void:
	rule = SetOff.new()
	room.stand.add_child(rule)
	rule.setup(room.game.ctx)


func stop(_room) -> void:
	if is_instance_valid(rule):
		rule.get_parent().remove_child(rule)
		rule.free()
	rule = null


# The nearest machine ahead goes off along the way you look, as if hit at the last moment.
func poke(room) -> void:
	var ball: Vector3 = room.game.player.ball_position()
	var ahead: Vector3 = -room.game.camera.yaw_basis().z
	for enemy in room.game.ctx.spawner.nearest_enemies(ball, 40.0, 40):
		if SetOff.may_go_off(enemy) and (enemy.global_position - ball).dot(ahead) > 0.0:
			rule.set_off(enemy, ahead, SetOff.links_for(1.0))
			return
