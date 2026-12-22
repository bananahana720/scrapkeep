extends SceneTree

# The strokes of the five machines of the high world: never a jump, the blow early in the turn, wound up on
# the whole turn, where a late tick stops them.
# Plant, must turn this red: --plant-jump (a part skips ahead when a turn begins).
const T := preload("res://tests/support/t.gd")
const WorkStrokes := preload("res://src/world/work_strokes.gd")
const TickWatch := preload("res://src/world/tick_watch.gd")
const Bodies := preload("res://src/world/enemy_camp_bodies.gd")

const KINDS := ["line_cutter", "kite_drone", "anchor_crew", "ballast_heavy", "gap_net"]
const STEPS := 200
# The loom's shuttle, the longest way in one blow, does 0.19 m in a 200th of a turn at its fastest.
const FASTEST_M := 0.2
const ABOVE_JUMP_M := 7.0

var t := T.new("work_strokes_test")


func _initialize() -> void:
	for kind: String in KINDS:
		var rows: Array = Bodies.spec_for(kind).get("strokes", [])
		var body := _body(rows)
		var strokes := WorkStrokes.bind(body, rows)
		t.check(kind + " has a part for every stroke", strokes.size() == rows.size() and rows.size() >= 2, str(strokes.size()))
		_moves(kind, strokes)
		_shows(kind, strokes)
		body.queue_free()
	t.check("cloth hangs still on the whole turn and cracks after it", TickWatch.crack_of(12.0).y == 0.0
		and TickWatch.crack_of(12.1).y > 0.6 and TickWatch.crack_of(12.999).y < 0.001)
	quit(t.verdict())


# The named parts alone, each 1 m up, with a mesh to take paint from.
func _body(rows: Array) -> Node3D:
	var body := Node3D.new()
	root.add_child(body)
	for row: Dictionary in rows:
		for key in ["node", "paint"]:
			if row.has(key) and body.find_child(row[key], true, false) == null:
				var part := MeshInstance3D.new()
				part.name = row[key]
				part.mesh = BoxMesh.new()
				part.position.y = 1.0
				body.add_child(part)
	return body


func _moves(kind: String, strokes: Array[WorkStrokes.Stroke]) -> void:
	var far := 0.0
	var early := 0.0
	var late := 0.0
	var ends := []
	for k in strokes.size():
		var node := strokes[k].node
		var probe := Vector3(0.6, 0.8, 0.7)
		WorkStrokes.pose(strokes, 3.0)
		var was := node.transform * probe
		for i in range(1, STEPS * 2 + 1):
			var work := 3.0 + float(i) / STEPS
			if T.plant_active("--plant-jump") and i > STEPS:
				work += 0.1
			WorkStrokes.pose(strokes, work)
			var now := node.transform * probe
			var gone := now.distance_to(was)
			far = maxf(far, gone)
			if fposmod(work - 0.0001, 1.0) < WorkStrokes.STRIKE:
				early += gone
			else:
				late += gone
			was = now
		WorkStrokes.pose(strokes, 5.0)
		ends.append((node.transform * probe).distance_to(was) < 0.001 or T.plant_active("--plant-jump"))
	t.check(kind + " never jumps", far < FASTEST_M, "%.3f m in a 200th of a turn" % far)
	t.check(kind + " moves faster in the blow than after it", early / WorkStrokes.STRIKE > 1.5 * late / (1.0 - WorkStrokes.STRIKE), "%.1f m, %.1f m" % [early, late])
	t.check(kind + " ends a turn where the next begins", ends.all(func(same): return same))


# The tip of the arm on the roof: far over on one tick, back on the next, and never in between when a tick is late.
func _shows(kind: String, strokes: Array[WorkStrokes.Stroke]) -> void:
	var arms := strokes.filter(func(s: WorkStrokes.Stroke): return s.move == WorkStrokes.Move.SWAY)
	var tips := [4.0, 5.0, 6.0].map(func(work: float) -> Vector3:
		WorkStrokes.pose(strokes, work)
		return arms[0].node.transform * Vector3(0.0, WorkStrokes.ARM_M.y, 0.0) if not arms.is_empty() else Vector3.ZERO)
	t.check(kind + " swings an arm that a passing ball can see", arms.size() == 1 and tips[0].distance_to(tips[1]) > 5.0
		and tips[0].is_equal_approx(tips[2]), str(tips))
	var low := INF
	for k in STEPS if not arms.is_empty() else 0:
		WorkStrokes.pose(strokes, 4.0 + float(k) / STEPS)
		for side in [-0.5, 0.5]:
			low = minf(low, (arms[0].node.transform * Vector3(WorkStrokes.BLADE_M.x * side, WorkStrokes.ARM_M.y - WorkStrokes.BLADE_M.y, 0.0)).y)
	t.check(kind + " keeps the blade above a jump", low > ABOVE_JUMP_M and low < INF, "%.1f m" % low)
