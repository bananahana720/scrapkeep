extends Node3D

# These pieces live under the stage's destructible host. Its teardown
# removes the ropes, both collision decks and all release state together.
const CANVAS := Color("317986")
const SEAM := Color("fff0c2")
const BRASS := Color("ffae36")
const IRON := Color("203044")

var destructibles
var _sheet: StaticBody3D
var _ledge: StaticBody3D
var _ties := {}
var _winch := ""
var _fall := 0.0
var _lowered := false
var _angle := 0.0
var _draw := false


static func install(rows: Array, pieces, world, draw: bool):
	var works
	for row in rows:
		if row.has("sheet"):
			works = new()
			pieces.add_child(works)
			works.build(rows, pieces, world, draw, row.sheet)
			break
	return works


func build(rows: Array, pieces, world, draw: bool, sheet: Dictionary) -> void:
	destructibles = pieces
	_draw = draw
	_winch = sheet["home"]
	var at := Vector3(sheet["hinge"][0], 0, sheet["hinge"][1])
	var span := float(sheet["length_m"])
	var width := float(sheet["width_m"])
	var drop := float(sheet["drop_m"])
	# The canvas falls along Z. Sink the near seam under its lowest edge
	# so a ball on that edge can never strike the face of the hinge.
	at.y = minf(world.terrain.height(at.x, at.z - width / 2.0), world.terrain.height(at.x, at.z + width / 2.0)) - 0.15
	_angle = asin(drop / span)
	_sheet = _deck("TensionedCorner", at, span, width, CANVAS)
	_sheet.rotation.z = -_angle
	_ledge = _deck("WestLedge", at + Vector3(-cos(_angle) * span, -drop - 0.18, 0), 13.0, width, IRON)
	_ledge.visible = false
	_ledge.collision_layer = 0
	if draw:
		# Sewn ribs read across the storm, even edge on.
		for z in [-0.46, 0.0, 0.46]:
			_box(_sheet, Vector3(-span / 2.0, 0.02, width * z), Vector3(span, 0.07, 0.38), SEAM)
		for i in 6:
			_box(_ledge, Vector3(-1.0 - i * 2.1, -0.02, 0), Vector3(1.91, 0.12, width), BRASS if i in [0, 5] else CANVAS)
	var post: Dictionary
	for home in world.terrain.map().park.home_rows:
		if home.id == _winch:
			post = home.post
	var drum := Vector3(post.at[0], world.terrain.height(post.at[0], post.at[1]) + 2.5, post.at[1])
	for source in rows:
		if source.family != "lacing_peg":
			continue
		var row: Dictionary = source.duplicate()
		var peg := Vector3(row.at[0], world.terrain.height(row.at[0], row.at[2]) + row.size[1] * 0.5, row.at[2])
		row.at = peg
		row.on_break = _peg_broken
		var lines := Node3D.new()
		add_child(lines)
		_ties[row.id] = lines
		if draw:
			var visual := Node3D.new()
			visual.name = "crown_lacing_peg"
			_box(visual, Vector3.ZERO, Vector3(0.85, 2.5, 0.85), IRON)
			_box(visual, Vector3.UP * 0.72, Vector3(1.6, 0.8, 1.6), BRASS)
			_box(visual, Vector3.UP * 0.26, Vector3(1.2, 0.18, 1.2), SEAM)
			row.visual = visual
			var knot := peg + Vector3.UP * 0.72
			_rope(lines, drum, knot)
			_rope(lines, knot, Vector3(at.x - span * cos(_angle), at.y + drop, knot.z))
		pieces.add_piece(row)


func camp_broken(home: String) -> void:
	if home != _winch:
		return
	for id in _ties:
		destructibles.settle_broken(id)
		_ties[id].visible = false
	_ties.clear()
	_release()


func _peg_broken(id: String, _at: Vector3) -> void:
	_ties[id].visible = false
	_ties.erase(id)
	if _ties.is_empty():
		_release()


func _release() -> void:
	if _lowered:
		return
	_lowered = true
	_sheet.collision_layer = 0
	_ledge.visible = true
	_ledge.collision_layer = 1


func ledge_open() -> bool:
	return _lowered and _sheet.collision_layer == 1 and _ledge.collision_layer == 1


func step(delta: float) -> void:
	if _lowered and _fall < 1.0:
		_fall = minf(1.0, _fall + delta / 0.68)
		_sheet.rotation.z = lerpf(-_angle, _angle, _fall * _fall)
		if _fall >= 1.0:
			_sheet.collision_layer = 1


func _deck(label: String, at: Vector3, span: float, width: float, color: Color) -> StaticBody3D:
	var deck := StaticBody3D.new()
	deck.name = label
	deck.position = at
	add_child(deck)
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(span, 0.36, width)
	shape.shape = block
	shape.position = Vector3(-0.5 * span, -0.18, 0)
	deck.add_child(shape)
	if _draw:
		_box(deck, shape.position, block.size, color)
	return deck


func _rope(parent: Node3D, start: Vector3, end: Vector3) -> void:
	var line := _box(parent, (start + end) * 0.5, Vector3(0.27, 0.27, start.distance_to(end)), SEAM)
	line.look_at(end)


func _box(parent: Node3D, centre: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color == BRASS or color == SEAM:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.45
	mesh.material = mat
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = centre
	parent.add_child(view)
	return view
