extends SceneTree

# The strokes of the five machines of the high world: never a jump, the blow early in the turn, wound up on
# the whole turn, where a late tick stops them.
# PLANT --plant-jump -> [anchor_crew never jumps], [line_cutter never jumps]: a part skips ahead when a turn begins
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
		body.queue_free()
		_shows(kind, rows)
	t.check("cloth hangs still on the whole turn and cracks after it", TickWatch.crack_of(12.0).y == 0.0
		and TickWatch.crack_of(12.1).y > 0.6 and TickWatch.crack_of(12.999).y < 0.001)
	quit(t.verdict())


# The named parts alone, each 1 m up, with a mesh to take paint from.
func _body(rows: Array) -> Node3D:
	var body := Node3D.new()
	root.add_child(body)
	for row: Dictionary in rows:
		for key in ["node", "paint", "beside"]:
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


# The arm on the machine as it is built: its foot on the roof, its tip far over on one tick and back on the next,
# its blade above any jump. The visual's middle is the machine's middle.
func _shows(kind: String, rows: Array) -> void:
	var visual := Bodies.build_visual(kind)
	var strokes := WorkStrokes.bind(visual, rows)
	var arms := strokes.filter(func(s: WorkStrokes.Stroke): return s.move == WorkStrokes.Move.SWAY)
	t.eq(kind + " has one arm", arms.size(), 1)
	var arm: Node3D = arms[0].node
	var over_ground := Vector3.UP * float(Bodies.spec_for(kind)["size"].y) * 0.5
	var foot := _in(visual, arm).origin + over_ground
	var roof := 0.0
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var box := _in(visual, part) * part.get_aabb()
		if part != arm and Rect2(box.position.x, box.position.z, box.size.x, box.size.z).has_point(Vector2(foot.x, foot.z)):
			roof = maxf(roof, box.end.y + over_ground.y)
	t.check(kind + " carries its arm on the roof", absf(foot.y - roof) < 0.4, "foot %.2f m, roof %.2f m" % [foot.y, roof])
	var low := INF
	var tips := []
	for k in STEPS * 2 + 1:
		WorkStrokes.pose(strokes, 4.0 + float(k) / STEPS)
		if k % STEPS == 0:
			tips.append(_in(visual, arm) * Vector3(0.0, WorkStrokes.ARM_M.y, 0.0))
		for side in [-0.5, 0.5]:
			low = minf(low, (_in(visual, arm) * Vector3(WorkStrokes.BLADE_M.x * side, WorkStrokes.ARM_M.y - WorkStrokes.BLADE_M.y, 0.0)).y)
	t.check(kind + " swings an arm that a passing ball can see", tips[0].distance_to(tips[1]) > 5.0 and tips[0].is_equal_approx(tips[2]), str(tips))
	t.check(kind + " keeps the blade above a jump", low + over_ground.y > ABOVE_JUMP_M, "%.1f m" % (low + over_ground.y))
	_strip(visual)
	visual.free()


# A lit lamp wears its own paint under the light. Freed together, that paint goes first and the engine asks for it once more.
func _strip(visual: Node3D) -> void:
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		for i in part.get_surface_override_material_count():
			part.set_surface_override_material(i, null)


# Where a part stands in the machine. The scene tree has no world positions yet while a test script starts.
func _in(visual: Node3D, part: Node3D) -> Transform3D:
	var at := part.transform
	var above := part.get_parent()
	while above != visual:
		at = (above as Node3D).transform * at
		above = above.get_parent()
	return at
