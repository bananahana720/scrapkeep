extends Node3D

# Says who plays. A cream hammer stands over the caller: it goes up through the call and comes down on every beat of the
# rows. Cream, because it is what the ball should hit. The small machines that carry a place of the rows wear a torn plate.
# After a ram the hammer is the player's: it turns teal and hangs over the machine that can be thrown.

const Palette := preload("res://src/core/palette.gd")
const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const Phrase := preload("res://src/combat/patterns/call/phrase.gd")
const View := preload("res://src/combat/patterns/call/plates_view.gd")

const LOW_M := 1.6
const HIGH_M := 5.0
const DOWN_SHARE := 0.35
const PLATE_UP_M := 1.4

var _hammer: Node3D
var _paint: StandardMaterial3D
var _plates: Array[MeshInstance3D] = []
var _carried := {}
var _mine: Node3D


func setup() -> void:
	_paint = Palette.solid(Palette.LEDGER_CREAM, 0.3).duplicate()
	_hammer = Node3D.new()
	add_child(_hammer)
	_box(Vector3(2.6, 1.3, 1.3), Vector3(0.0, 1.9, 0.0))
	_box(Vector3(0.35, 2.4, 0.35), Vector3.ZERO)
	_hammer.hide()
	# danger: this machine carries a part of the row that hurts the ball
	var torn: StandardMaterial3D = Palette.solid(PatternSystem.tint(false)).duplicate()
	torn.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var plate := MeshInstance3D.new()
		plate.mesh = View.torn()
		plate.material_override = torn
		plate.scale = Vector3(0.9, 1.3, 1.0)
		plate.hide()
		add_child(plate)
		_plates.append(plate)


func _box(size: Vector3, at: Vector3) -> void:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	part.mesh = box
	part.position = at
	part.material_override = _paint
	_hammer.add_child(part)


func hand_out(carriers: Dictionary) -> void:
	_carried = carriers


# The machine that the player took the phrase from, or null once it is spent.
func stolen(enemy: Node3D, _rows: int) -> void:
	_mine = enemy
	var tint := PatternSystem.tint(true) if enemy != null else Palette.LEDGER_CREAM
	_paint.albedo_color = tint
	_paint.emission = tint


func step(delta: float, caller: Node3D, playing: bool, clock: float, beat_s: float) -> void:
	var i := 0
	for id: int in _carried:
		var enemy := instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
		if enemy != null and i < _plates.size():
			_plates[i].show()
			_plates[i].global_position = enemy.global_position + Vector3.UP * PLATE_UP_M
			_plates[i].rotate_y(delta)
			i += 1
	while i < _plates.size():
		_plates[i].hide()
		i += 1
	var over := caller if playing else _mine
	_hammer.visible = is_instance_valid(over) and over.is_inside_tree()
	if not _hammer.visible:
		if _mine != null and not playing:
			stolen(null, 0)
		return
	if playing and _mine != null:
		stolen(null, 0)
	var up := HIGH_M
	if playing:
		var call_s := Phrase.STANDS_BEATS * beat_s
		if clock < call_s:
			up = lerpf(LOW_M, HIGH_M, clock / call_s)
		else:
			# Down hard on the beat, then up again through the rest of it.
			up = lerpf(LOW_M, HIGH_M, smoothstep(0.0, 1.0 - DOWN_SHARE, fposmod(clock, beat_s) / beat_s))
	_hammer.global_position = over.global_position + Vector3.UP * up
