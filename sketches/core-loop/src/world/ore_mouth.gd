extends Node3D

# The mouth of the ore chute (ore_ride.gd): a timbered bin in front of the wall, boarded up until its park's Warden falls.
# Then the boards fall in and the lamps inside show the way down. Rough version: boxes.

const OreRide := preload("res://src/world/park/ore_ride.gd")
const StageMap := preload("res://src/world/stage_map.gd")
const Palette := preload("res://src/core/palette.gd")
const OreChute := preload("res://src/world/ore_chute.gd")
const BOARDS := 9
const FALLS_S := 0.9
const LAMP_ROWS := 7

var _ctx
var _row: Dictionary
var _boards: Array[Node3D] = []
var _shut: StaticBody3D
var _inside: Node3D
var _open := false
var _dust := Callable()


static func raise(ctx, map, ground: Callable, dress: Callable, dust: Callable) -> Array:
	var row := OreRide.mouth_of(map.title)
	if row.is_empty():
		return []
	var mouth = (load("res://src/world/ore_mouth.gd") as Script).new()
	ctx.root.add_child(mouth)
	mouth.setup(ctx, row, ground, dress, dust)
	return [mouth]


func setup(ctx, row: Dictionary, ground: Callable, dress: Callable, dust: Callable) -> void:
	name = "OreMouth"
	_ctx = ctx
	_row = row
	_dust = dust
	var x := float(row["at"][0])
	var z := float(row["at"][1])
	position = Vector3(x, float(ground.call(x, z)), z)
	rotation.y = deg_to_rad(float(row["facing_deg"]))
	var timber: Material = dress.call("timber") if dress.is_valid() else null
	var beam: Material = dress.call("timber_beam") if dress.is_valid() else null
	var iron: Material = dress.call("penstock_iron") if dress.is_valid() else null
	var half := float(row["half_m"])
	var high := float(row["high_m"])
	var deep := float(row["deep_m"])
	for side: float in [-1.0, 1.0]:
		StageMap.box(self, Vector3(1.6, high + 2.0, deep), Vector3(side * (half + 0.8), high * 0.5, deep * 0.5), timber)
		StageMap.box(self, Vector3(3.2, high + 6.0, 3.2), Vector3(side * (half + 1.6), high * 0.5 + 2.0, 0.0), beam)
	StageMap.box(self, Vector3(half * 2.0 + 8.0, 3.4, 3.0), Vector3(0.0, high + 1.7, 0.0), beam)
	StageMap.box(self, Vector3(half * 2.0 + 3.2, 1.2, deep), Vector3(0.0, high + 0.6, deep * 0.5), timber)
	# The bin the ore was tipped into, leaning on the wall behind.
	StageMap.box(self, Vector3(half * 1.5, 8.0, deep * 0.7), Vector3(0.0, high + 5.2, deep * 0.62), iron)
	StageMap.box(self, Vector3(half * 1.62, 1.0, deep * 0.78), Vector3(0.0, high + 9.4, deep * 0.62), beam)
	_inside = Node3D.new()
	add_child(_inside)
	_inside.visible = false
	var night := Palette.solid(OreChute.NIGHT, 0.0, false)
	_sheet(Vector2(half * 2.0, high), Transform3D(Basis.IDENTITY, Vector3(0.0, high * 0.5, deep - 3.0)), night)
	_sheet(Vector2(half * 2.0, deep - 3.0), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, high - 0.1, (deep - 3.0) * 0.5)), night)
	_sheet(Vector2(half * 2.0, deep - 7.0), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.06, 4.0 + (deep - 7.0) * 0.5)), night)
	# The rows of lamps draw together and sink: seen from the arches they run downhill.
	var lamp := Palette.solid(OreChute.LAMP, OreChute.LAMP_GLOW, false)
	for i in LAMP_ROWS:
		var share := float(i) / (LAMP_ROWS - 1)
		for side: float in [-1.0, 1.0]:
			var view := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.9, 0.9, 0.9) * lerpf(1.0, 0.22, share)
			view.mesh = box
			view.material_override = lamp
			view.position = Vector3(side * lerpf(half - 1.4, 4.0, sqrt(share)), lerpf(high - 2.5, 2.4, sqrt(share)), lerpf(1.5, deep - 3.6, share))
			_inside.add_child(view)
	var wide := half * 2.0 / BOARDS
	for i in BOARDS:
		var hinge := Node3D.new()
		hinge.position = Vector3(-half + wide * (i + 0.5), 0.0, 0.5)
		var view := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(wide - 0.12, high + (0.5 if i % 2 == 0 else 0.0), 0.5)
		view.mesh = box
		view.position.y = high * 0.5
		view.material_override = timber
		hinge.add_child(view)
		add_child(hinge)
		_boards.append(hinge)
	_shut = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = Vector3(half * 2.0, high, 0.6)
	shape.shape = solid
	shape.position = Vector3(0.0, high * 0.5, 0.5)
	_shut.add_child(shape)
	add_child(_shut)


func _sheet(size: Vector2, place: Transform3D, mat: Material) -> void:
	var view := MeshInstance3D.new()
	var board := BoxMesh.new()
	board.size = Vector3(size.x, size.y, 0.05)
	view.mesh = board
	view.transform = place
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _physics_process(_delta: float) -> void:
	if _open or not _ctx.flow.riding_exit():
		return
	_open = true
	_shut.queue_free()
	_inside.visible = true
	for i in _boards.size():
		var fall := create_tween()
		fall.tween_interval(0.06 * absi(i - BOARDS / 2))
		fall.tween_property(_boards[i], "rotation:x", PI * 0.5, FALLS_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_callback(_boards[i].hide)
	if _dust.is_valid():
		_dust.call(global_position + Vector3.UP * 3.0, Vector3(float(_row["half_m"]), 3.0, 2.0), "stone", -global_basis.z, 12.0, 10)
