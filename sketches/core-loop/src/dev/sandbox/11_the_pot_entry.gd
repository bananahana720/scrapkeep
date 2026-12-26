extends "res://src/dev/sandbox_item_entry.gd"

# A few machines to feed it, then a long lane to roll it down.


func _init() -> void:
	use("the_pot")
	poke_name = "+40 scrap"
	for x in [-5, 0, 5]:
		for z in [-8, 2, 8, 14, 20]:
			machines.append(["chaser", x, z])


func poke(room) -> void:
	var ahead: Vector3 = -room.game.camera.yaw_basis().z
	fitted.add(room.game.player.ball_position() + ahead * 12.0, 40)
