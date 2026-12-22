extends SceneTree

# Orange and red at the edge of the picture mean "you lost health", and nothing else. A blow that
# costs something draws the red edge from its side; a throw, a slam, a grown build's speed lines and
# a turned-away blow stay cream or white.
const T := preload("res://tests/support/t.gd")
const EdgeFlash := preload("res://src/presentation/edge_flash.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")

var t := T.new("edge_rule_test")


func _initialize() -> void:
	_run.call_deferred()


# Saturated and between magenta-red and amber: the colours that read as harm.
static func _harm(c: Color) -> bool:
	return c.a > 0.0 and c.v > 0.4 and c.s > 0.45 and (c.h < 0.125 or c.h > 0.95)


func _run() -> void:
	t.check("control: the harm test sees red and orange, not cream", _harm(Color.RED) and _harm(Color(1.0, 0.6, 0.15))
		and not _harm(EdgeFlash.ACCENT) and not _harm(Color.WHITE))
	var edge := EdgeFlash.new()
	root.add_child(edge)
	edge.size = Vector2(1280.0, 720.0)
	edge.hurt(0.0, Vector2.LEFT, Color.RED, 0.8, 0.4)
	t.check("a blow that cost nothing draws no edge", edge.alpha == 0.0 and not edge.notch_shown(), str(edge.alpha))
	edge.hurt(8.0, Vector2.LEFT, Color.RED, 0.8, 0.4)
	t.check("a blow that cost health draws red from its side", edge.alpha > 0.0 and edge.color == Color.RED
		and edge.weight(Vector2.LEFT) > edge.weight(Vector2.RIGHT) * 4.0)
	var free := edge.center_clear_rect()
	t.check("the middle two thirds stay free", free.size.x >= 1280.0 * 2.0 / 3.0 and free.size.y >= 720.0 * 2.0 / 3.0 - 0.001, str(free))
	var other := EdgeFlash.new()
	root.add_child(other)
	other.accent(0.5, 0.3)
	t.check("every other moment at the edge is cream", other.alpha > 0.0 and not _harm(other.color) and not other.notch_shown(), str(other.color))

	var frame := PlayerFx.ImpactFrame.new()
	root.add_child(frame)
	frame.fire(Vector2(640.0, 360.0), 1.0, 7, 1.0)
	var drawn: Array = frame.shapes(Vector2(1280.0, 720.0))
	var warm := drawn.filter(func(shape: Dictionary):
		var colours: Array = Array(shape["colors"]) if shape.has("colors") else [shape["color"]]
		return colours.any(func(c: Color): return _harm(c)))
	t.check("the hottest speed lines carry no red or orange", drawn.size() > 20 and warm.is_empty(), "%d of %d" % [warm.size(), drawn.size()])
	quit(t.verdict())
