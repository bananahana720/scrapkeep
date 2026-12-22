extends Node3D

# These pieces live under the stage's destructible host. Its teardown
# removes the ropes, both collision decks and all release state together.
const Parts := preload("res://src/world/crown_parts.gd")
const Cargo := preload("res://src/world/crown_cargo.gd")
const Crews := preload("res://src/world/crown_crews.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const RELEASE_DELAY := 0.12
const RELEASE_TIME := 0.80
const DECK_THICK := 0.36
# How far a ball may dip into the sheet and still count as resting on it.
const TOUCH := 0.2
const CANVAS := Color("317986")
const SEAM := Color("fff0c2")
const BRASS := Color("ffae36")
const IRON := Color("203044")
const HEMP := Color("a9824f")
const ROPE_M := 0.11
const ROPE_SURFACE := "res://assets/textures/pbr/w3_tarred_rope_"

var destructibles
var _sheet: StaticBody3D
var _ledge: StaticBody3D
var _ties := {}
var _winch := ""
var _fall := 0.0
var _beats := 0
var _lowered := false
var _angle := 0.0
var _sheet_span := 0.0
var _sheet_width := 0.0
var _draw := false
var _cargo := Cargo.new()
var _crews := Crews.new()
var _world
var _snaps := []
var _tails := []
var _time := 0.0


static func owns(row: Dictionary) -> bool:
	return row.get("family") == "lacing_peg" or Cargo.owns(row)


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
	_world = world
	_crews.build(world, draw, self)
	add_child(_cargo)
	_cargo.build(rows, pieces, world, draw)
	_winch = sheet["home"]
	var at := Vector3(sheet["hinge"][0], 0, sheet["hinge"][1])
	var span := float(sheet["length_m"])
	var width := float(sheet["width_m"])
	var drop := float(sheet["drop_m"])
	# The canvas falls along Z. Sink the near seam under its lowest edge
	# so a ball on that edge can never strike the face of the hinge.
	at.y = minf(world.terrain.height(at.x, at.z - width / 2.0), world.terrain.height(at.x, at.z + width / 2.0)) - 0.15
	_sheet_span = span
	_sheet_width = width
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
		for i in 10:
			var hem := _box(_ledge, Vector3(-13.0, -0.65, (i - 4.5) * width / 10.0), Vector3(0.16, 1.9 if i % 2 else 2.7, width * 0.098), SEAM if i % 3 == 0 else CANVAS)
			hem.rotation.z = -0.34
		for side in [-1, 1]:
			var tail := Node3D.new()
			_ledge.add_child(tail)
			tail.position = Vector3(-2, 3.2, side * (width / 2.0 - 1.0))
			_box(_ledge, tail.position - Vector3.UP * 1.6, Vector3(0.22, 3.3, 0.22), BRASS)
			_box(tail, Vector3.DOWN * 1.38, Vector3(0.14, 2.76, 0.14), SEAM)
			_box(tail, Vector3.DOWN * 2.76, Vector3(0.32, 0.46, 0.32), BRASS)
			_tails.append(tail)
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
			Parts.dress(row)
			row.visual.find_child("RopeLoose", true, false).hide()
			var knot := peg + Vector3.UP * 0.06
			lines.position = knot
			_rope(lines, drum - knot)
			_rope(lines, Vector3(at.x - span * cos(_angle), at.y + drop, knot.z) - knot)
		pieces.add_piece(row)


func camp_broken(home: String) -> void:
	_crews.stop(home)
	if home != _winch:
		return
	for id in _ties:
		destructibles.settle_broken(id)
		_snaps.push_front(_ties[id])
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
	_fall = -RELEASE_DELAY


func ledge_open() -> bool:
	return _lowered and _sheet.collision_layer == 1 and _ledge.collision_layer == 1


func warden_chunk_loose() -> bool:
	return _cargo.meter_silenced()


func quiet() -> bool:
	return _crews.quiet()


func step(delta: float) -> void:
	_crews.step(delta)
	_cargo.step(delta)
	_time += delta
	if _lowered and _fall < RELEASE_TIME:
		_fall = minf(RELEASE_TIME, _fall + delta)
		if _fall >= 0.0:
			_drop_corner()
	if _lowered and _fall >= RELEASE_TIME and _sheet.collision_layer == 0 and not _ball_in_sheet():
		_sheet.collision_layer = 1
	if _lowered and _draw:
		for i in _tails.size():
			_tails[i].rotation.x = sin(_time * 2.3 + i * PI) * 0.85


# Each remaining tie carries one share of the load. The corner catches
# briefly on the next line before its cut. A last peg alone drops it whole.
func _drop_corner() -> void:
	var count := maxi(1, _snaps.size())
	var progress := _fall * count / RELEASE_TIME
	var beat := mini(count - 1, floori(progress))
	if _beats == 0:
		_sheet.collision_layer = 0
		_ledge.visible = true
		_ledge.collision_layer = 1
		_sound("warn_flap", _sheet.position, 0.56)
	while _beats <= beat:
		if not _snaps.is_empty():
			_sound("line_bite", _snaps[_beats].position, 0.86 + _beats * 0.12)
		_beats += 1
	var share := (beat + smoothstep(0.08, 0.82, progress - beat)) / count
	_sheet.rotation.z = lerpf(-_angle, _angle, share)
	if _draw:
		for i in _snaps.size():
			var tie: Node3D = _snaps[i]
			var cut := clampf(progress - i, 0.0, 1.0)
			tie.visible = cut < 1.0
			if not tie.visible:
				continue
			var hem := _sheet.to_global(Vector3(-_sheet_span, 0, tie.position.z - _sheet.position.z))
			_tension(tie.get_child(1), hem - tie.position)
			if cut > 0.0:
				for line in tie.get_children():
					var whip: Vector3 = line.get_meta("stretched") * (1.0 - cut)
					whip += Vector3(-3.0, 10.0, 5.0) * sin(PI * cut)
					_tension(line, whip)
	if _fall >= RELEASE_TIME:
		_snaps.clear()
		destructibles.raise_dust(_ledge.position, Vector3(2, 1, 8), "wood", Vector3.LEFT)
		_sound("drop_thud", _ledge.position, 0.76)


# A sheet that turns solid round a ball stops it dead, so it waits until the ball is through.
func _ball_in_sheet() -> bool:
	var at: Vector3 = _sheet.to_local(_world.ctx.player.shown_position())
	var reach := Tuning.RADIUS - TOUCH
	return at.x > -_sheet_span - reach and at.x < reach \
		and at.y > -DECK_THICK - reach and at.y < reach \
		and absf(at.z) < _sheet_width / 2.0 + reach


func _sound(key: String, at: Vector3, pitch: float) -> void:
	var audio = _world.ctx.root.audio() if _draw else null
	if is_instance_valid(audio):
		audio.play_at("canvas_drop", at, 3.0, pitch, "SFX", key)


func _deck(label: String, at: Vector3, span: float, width: float, color: Color) -> StaticBody3D:
	var deck := StaticBody3D.new()
	deck.name = label
	deck.position = at
	add_child(deck)
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(span, DECK_THICK, width)
	shape.shape = block
	shape.position = Vector3(-0.5 * span, -DECK_THICK / 2.0, 0)
	deck.add_child(shape)
	if _draw:
		_box(deck, shape.position, block.size, color)
	return deck


# Round hemp, thin enough to see the ball past it. What comes near the camera fades.
func _rope(parent: Node3D, end: Vector3) -> void:
	var line := MeshInstance3D.new()
	line.mesh = CylinderMesh.new()
	line.mesh.top_radius = ROPE_M
	line.mesh.bottom_radius = ROPE_M
	line.mesh.height = 1.0
	line.mesh.radial_segments = 8
	line.mesh.rings = 0
	var hemp := StandardMaterial3D.new()
	hemp.albedo_color = HEMP
	hemp.normal_enabled = true
	hemp.normal_texture = load(ROPE_SURFACE + "normal.png")
	hemp.roughness_texture = load(ROPE_SURFACE + "roughness.png")
	# One lay of the rope every 0.7 m, however long it is.
	hemp.uv1_scale = Vector3(1.0, end.length() / 0.7, 1.0)
	line.mesh.material = ClearViewProps.material(hemp)
	parent.add_child(line)
	line.set_meta("stretched", end)
	_tension(line, end)


func _tension(line: MeshInstance3D, end: Vector3) -> void:
	line.position = end * 0.5
	line.basis = Basis.looking_at(end) * Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(1.0, end.length(), 1.0))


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
