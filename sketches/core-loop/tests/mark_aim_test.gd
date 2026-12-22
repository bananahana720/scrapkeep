extends SceneTree

const Shape := preload("res://tools/mark_shape.gd")
const MarkRows := preload("res://src/combat/mark_rows.gd")
const DamVent := preload("res://src/combat/dam_vent.gd")

# The aim check the fight builders call (tools/mark_shape.gd): an AIMED mark
# catches a ball that rolls straight and does nothing, and every mark lets a
# ball at cruise leave it. Planted fault: a lead capped at 18 m/s catches at 14
# and misses at 24.

const WARN := 1.2
const RADIUS := 5.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var true_lead := func(ball: Vector3, velocity: Vector3) -> Dictionary:
		return {"marks": [Shape.disc(ball + velocity * WARN, RADIUS)], "warn": WARN}
	var capped := func(ball: Vector3, velocity: Vector3) -> Dictionary:
		return {"marks": [Shape.disc(ball + velocity.limit_length(18.0) * WARN, RADIUS)], "warn": WARN}
	_check("a true lead catches a straight ball at 14, 24 and 30", Shape.misses(true_lead).is_empty())
	_check("planted: a lead capped at 18 still catches at 14", Shape.misses(capped, [14.0]).is_empty())
	var at_24 := Shape.misses(capped, [24.0])
	_check("planted: a lead capped at 18 fails at 24 (%s)" % [at_24[0] if not at_24.is_empty() else "it passed"],
			at_24.size() == Shape.HEADINGS)
	_check("a 5 m mark that warns 1.2 s lets cruise out", Shape.holds_cruise(true_lead).is_empty())
	var wide := func(ball: Vector3, _velocity: Vector3) -> Dictionary:
		return {"marks": [Shape.disc(ball, 20.0)], "warn": WARN}
	_check("planted: a 20 m mark that warns 1.2 s holds a ball at cruise", Shape.holds_cruise(wide).size() == Shape.HEADINGS)
	_shapes()
	_check("every row names its attack and its fight", MarkRows.ROWS.values().all(
			func(row: Dictionary): return row.name != "" and row.fight != ""))
	_check("a volley's marks share their attack's row", MarkRows.base_id("waking_cave_in_2") == "waking_cave_in"
			and MarkRows.base_id("crane_0") == "crane" and MarkRows.base_id("E09") == "E09")
	# Read, not judged: what the one aim that is a plain function does today.
	var vent := DamVent.new()
	var steam := func(ball: Vector3, velocity: Vector3) -> Dictionary:
		return {"marks": [Shape.disc(vent.predict(ball, velocity), DamVent.RADIUS)], "warn": DamVent.WARNING}
	for line in Shape.misses(steam):
		print("[dam_steam] %s" % line)
	print("mark_aim_test: %s, %d checks" % ["PASS" if _failures == 0 else "FAIL (%d)" % _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _shapes() -> void:
	var disc := Shape.disc(Vector3(10, 0, 0), 4.0)
	_check("disc edge", is_equal_approx(Shape.edge(disc, Vector3.ZERO), 6.0) and is_equal_approx(Shape.edge(disc, Vector3(11, 3, 0)), -3.0))
	var lane := Shape.lane(Vector3.ZERO, Vector3.FORWARD, 2.0, 10.0, 1.5)
	_check("lane edge", is_equal_approx(Shape.edge(lane, Vector3(4.5, 0, -5)), 3.0) and is_equal_approx(Shape.edge(lane, Vector3(0, 0, 5)), 3.0)
			and Shape.edge(lane, Vector3(0, 0, -5)) < 0.0)
	_check("nearest point of a lane", Shape.nearest(lane, Vector3(4.5, 0, -5)).distance_to(Vector3(1.5, 0, -5)) < 0.05)
	var sweep := {"form": "radial", "centre": Vector3.ZERO, "r_in": 4.0, "r_out": 10.0, "a0": 0.0, "a1": PI * 0.5}
	_check("sector edge", Shape.edge(sweep, Vector3(5, 0, 5)) < 0.0 and is_equal_approx(Shape.edge(sweep, Vector3(2, 0, 0)), 2.0)
			and Shape.edge(sweep, Vector3(-7, 0, 0)) > 7.0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("[%s] -> %s" % [label, "PASS" if ok else "FAIL"])
