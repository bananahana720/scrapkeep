extends RefCounted

# One blow that goes off, or will.

const EnemyBase := preload("res://src/combat/enemy.gd")

var enemy: EnemyBase
var epoch := 0
var form := ""
var row := {}
var from := Vector3.ZERO
var dir := Vector3.FORWARD
var length := 0.0
# At the end stands a wall.
var walled := false
# How much higher the end of its lane lies than where it stands.
var rise := 0.0
var link := 0
# Seconds until it goes off. INF: it waits for the blow before it.
var wait := INF
var clock := -1.0
var ends := 0.0
# In the order they are met: {enemy, epoch, at (seconds), next (the Blow that starts there, or null)}
var hits: Array = []
var met := 0
# What it has taken since it was set off. It falls when its own blow is over.
var owed := 0.0
var climb := 0.0
# How far beside its lane it stood when it went off.
var off := Vector3.ZERO


func end_point() -> Vector3:
	return from + dir * length + Vector3.UP * rise


# How high the lane lies `along` metres out: it follows the slope.
func height(along: float) -> float:
	return from.y + rise * clampf(along / maxf(length, 0.1), 0.0, 1.0)


# Where the ring is or the shell comes down, INF for a lane.
func ring_middle() -> Vector3:
	if form == "burst":
		return from
	return end_point() if form == "lob" else Vector3.INF


func alive() -> bool:
	return is_instance_valid(enemy) and not enemy.is_dead() and enemy.spawn_epoch == epoch
