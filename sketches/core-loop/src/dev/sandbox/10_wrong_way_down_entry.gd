extends "res://src/dev/sandbox_item_entry.gd"

# Two walls face each other with a crowd between them: hit one, ride back, hit the other.


func _init() -> void:
	use("wrong_way_down")
	poke_name = "turn it"
	# A free lane down the middle, so the first ride reaches the wall.
	for x in [-10, -6, 6, 10]:
		for z in [2, 9, 16]:
			machines.append(["chaser", x, z])


func start(room) -> void:
	super(room)
	if room.on_yard:
		room.block(Vector2(0, -44), Vector3(44, 8, 2))
		room.block(Vector2(26, 0), Vector3(2, 8, 60))


# As if the ball had hit the wall behind the crowd.
func poke(room) -> void:
	var ball: Vector3 = room.game.player.ball_position()
	var ahead: Vector3 = -room.game.camera.yaw_basis().z
	fitted.turn_down(ball + ahead * 24.0 + Vector3.UP, -ahead)
