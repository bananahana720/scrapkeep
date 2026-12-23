extends RefCounted

const DangerMark := preload("res://src/ui/danger_mark.gd")

# The danger mark's own rules (ui/danger_mark.gd): it shows only for a run of 0 to 1, and it
# draws nothing until it knows where the ball is.


func run(t) -> void:
	var mark = DangerMark.new()
	t.check("no warning, no mark", not mark.shown() and mark.wedge().is_empty() and mark.rect() == Rect2(), "run %.2f" % mark.run)
	mark.show_run(0.25)
	t.check("a warning without a ball on screen draws nothing", mark.shown() and mark.wedge().is_empty() and mark.arrows().is_empty(), "rect %s" % mark.rect())
	mark.ball_box = Rect2(770.0, 570.0, 60.0, 60.0)
	mark.pointer = Vector2.LEFT
	mark.way = Vector2.RIGHT
	t.check("the red stands on the attacker's side and the arrows on the other", mark.wedge()[0].x < 770.0 and mark.arrows()[0][0].x > 830.0, "wedge %s arrows %s" % [mark.wedge(), mark.arrows()])
	mark.show_run(7.0)
	t.check("a run past the landing reads full", is_equal_approx(mark.run, 1.0), "run %.2f" % mark.run)
	mark.show_run(-1.0)
	t.check("the mark goes with the warning", not mark.shown() and mark.arrows().is_empty(), "run %.2f" % mark.run)
	mark.free()
