extends "res://src/movement/intent.gd".Scripted

# The bot's own keys, with the stick swinging left and right as a hand does:
# 15 degrees each way, one full swing every 1.5 s. self_play.gd --self-play-weave.

const DEGREES := 15.0
const PERIOD_S := 1.5

var _ticks := 0


func poll(out) -> void:
	super(out)
	_ticks += 1
	var t := float(_ticks) / Engine.physics_ticks_per_second
	out.move = out.move.rotated(deg_to_rad(DEGREES) * sin(TAU * t / PERIOD_S))
