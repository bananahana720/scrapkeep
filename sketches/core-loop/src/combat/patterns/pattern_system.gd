extends RefCounted

# What one design of travelling danger has to answer. The field (pattern_field.gd) calls it; a design extends this in
# `patterns/<name>/system.gd` and keeps everything else to itself.

const Danger := preload("res://src/combat/patterns/danger.gd")
const Palette := preload("res://src/core/palette.gd")


## The colour of what travels, for every design at once. Shape says it too: a danger is jagged, the player's own is smooth.
static func tint(mine: bool) -> Color:
	# danger: what stands up in this colour hurts the ball that touches it
	return Palette.ARC if mine else Palette.HAZARD


## Once, when the field stands. `_field` is the way to the ball, the ground, the machines and the blow.
func begin(_field: Node3D) -> void:
	pass


## Every physics step in which the game is played.
func step(_delta: float) -> void:
	pass


## A new park or a new try: nothing may be left over.
func clear() -> void:
	pass


## What may hurt within so many seconds, for the robot, the measures and the warnings. Never asked every frame by the game.
func dangers(_within_s: float) -> Array[Danger]:
	return []
