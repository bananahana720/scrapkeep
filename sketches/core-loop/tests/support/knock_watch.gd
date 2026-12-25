extends RefCounted
# How hard the ball was knocked, in metres a second within one tick, beyond what a mere bump explains. A machine that
# walks into the ball, or one the ball rolls into, pushes it by up to one and a half times the speed they meet at.

const TOUCH_M := 3.5
const BUMP := 1.5

var worst := 0.0
var by := ""

var _was := Vector3.ZERO


func _init(player) -> void:
	_was = player.state.velocity


func step(player, foes: Array) -> void:
	var now: Vector3 = player.state.velocity
	var knock := (now - _was).slide(Vector3.UP).length()
	var near := "nobody near"
	for foe in foes:
		var gap: float = foe.global_position.distance_to(player.ball_position())
		if gap < TOUCH_M:
			knock -= BUMP * (_was - foe.velocity).slide(Vector3.UP).length()
			near = "%s at %.1f m, %.1f m/s" % [foe.kind, gap, foe.velocity.length()]
	if knock > worst:
		worst = knock
		by = near
	_was = now
