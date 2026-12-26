extends "res://src/dev/sandbox_entry.gd"

# F11 lays the twist in front of the ball. Where the ground is too tight it waits and lies down as soon as there is room.

const Twists := preload("res://src/world/twists/twists.gd")
const TRY_EVERY := 30

var twist := ""
var _wanted := false
var _ticks := 0


func start(_room) -> void:
	_wanted = false


func stop(room) -> void:
	_wanted = false
	Twists.of(room.game.ctx).clear()


func poke(_room) -> void:
	_wanted = true
	_ticks = 0


func step(room, _delta: float) -> void:
	if _wanted and _ticks % TRY_EVERY == 0:
		_wanted = Twists.of(room.game.ctx).call_up(twist) != ""
	_ticks += 1
