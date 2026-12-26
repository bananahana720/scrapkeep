extends "res://src/dev/sandbox_entry.gd"

const Handmade := preload("res://src/core/handmade.gd")
const BallDents := preload("res://src/presentation/ball_dents.gd")

var _turn := 0


func _init() -> void:
	title = "The ball keeps its dents"
	how = "Hit the walls hard, head-on and at a slant, then look at the shell."
	poke_name = "three hard knocks"


func start(room) -> void:
	Handmade.dents = true
	for row in [[-14.0, 10.0, 0.0], [14.0, 10.0, 0.0], [0.0, 34.0, 0.0]]:
		room.block(Vector2(row[0], row[1]), Vector3(10.0, 5.0, 2.0), room.Palette.RUST, row[2])
	_show(room)


func stop(room) -> void:
	Handmade.dents = false
	_show(room)


func poke(room) -> void:
	var dents: BallDents = room.game.presentation.get_node("BallDents")
	var cam: Basis = room.game.camera.cam.global_basis
	for i in 3:
		_turn += 1
		var side := Vector3(cos(_turn * 2.4), sin(_turn * 2.4), 0.45).normalized()
		dents.knock(cam * side, 20.0 + 7.0 * (_turn % 4))


func _show(room) -> void:
	room.get_tree().call_group(Handmade.FOLLOWERS, "handmade_changed")
