extends Node

# --start-drive=<x>,<z>,<m/s>[,<live wall>[,<facing x>,<facing z>]]: an ordinary run whose ball waits at one point of the
# first park, facing down +z or at the named point, until any control is touched, and then leaves at that speed.

const FLAG := "--start-drive="
const DROP_CLEAR_M := 1.1

var game
var _from := Vector2.ZERO
var _speed := 0.0
var _wall := ""
var _heading := Vector3.BACK
var _placed := false


static func attach(game_ref) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(FLAG):
			var parts := arg.trim_prefix(FLAG).split(",")
			if parts.size() < 3:
				push_error("start_drive: want %s<x>,<z>,<m/s>[,<live wall>[,<facing x>,<facing z>]]" % FLAG)
				return
			var node = load("res://src/dev/start_drive.gd").new()
			node.name = "StartDrive"
			node._read(game_ref, parts)
			game_ref.add_child(node)
			return


func _read(game_ref, parts: PackedStringArray) -> void:
	game = game_ref
	_from = Vector2(parts[0].to_float(), parts[1].to_float())
	_speed = parts[2].to_float()
	_wall = parts[3] if parts.size() > 3 else ""
	if parts.size() > 5:
		var facing := (Vector2(parts[4].to_float(), parts[5].to_float()) - _from).normalized()
		_heading = Vector3(facing.x, 0.0, facing.y)


func _physics_process(_delta: float) -> void:
	if not game.flow.in_play():
		game.flow.press_start()
		game.flow.choose_class(0)
		return
	if not _placed:
		_placed = true
		if _wall != "" and "live_halls" in game.world:
			for hall in game.world.live_halls:
				hall.use_wall(_wall)
		game.camera.snap(_heading)
	var released := Input.is_anything_pressed()
	game.player.reset_to(
		game.world.terrain.drop_point(_from.x, _from.y, DROP_CLEAR_M), _heading * _speed if released else Vector3.ZERO)
	if released:
		queue_free()
