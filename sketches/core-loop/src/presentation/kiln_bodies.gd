extends Node3D
# A brick bottle kiln as it is drawn (tools/blender/kilns/bottle_kiln.py): its wall follows the one the ball touches
# (heat_works.gd BOTTLE). Whole, with a ball inside, fired and burst are all this one node's.

const HeatWorks := preload("res://src/world/heat_works.gd")
const BlastDust := preload("res://src/world/blast_dust.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const KilnStuff := preload("res://src/world/kiln_stuff.gd")
const KILN: Array[PackedScene] = [preload("res://assets/models/kilns/bottle_kiln.glb"), preload("res://assets/models/kilns/bottle_kiln_lod1.glb"), preload("res://assets/models/kilns/bottle_kiln_lod2.glb")]
# The size the model has.
const SIZE_M := Vector3(22.0, 26.0, 22.0)
const BELTS := 7
const PIECES := 10
# Each level of detail begins where the one before it ends.
const LOD_M: Array[float] = [0.0, 60.0, 150.0]
const FALL_S := 4.4
const SINK_S := 1.1
const SINK_M := 5.0
const FALL := 16.0
# A slab lies on the ground so long before it goes under.
const LIES_S := 0.5
const HOOP_MPS := 5.0
# The break is this high over the foot of the kiln.
const BREAK_M := 9.0

var _row: Dictionary
var _crown := Node3D.new()
var _stump := Node3D.new()
# The iron belts of the crown. They come down as hoops.
var _hoops := Node3D.new()
var _outsides: Array[Node3D] = []
var _belts: Array[GeometryInstance3D] = []
var _glowing: Array[GeometryInstance3D] = []
var _torn: Node3D
var _pieces: Array[Node3D] = []
var _seats: Array[Vector3] = []
var _fall_s := INF
var _was_open := false
var _shown_share := -1.0
var _dust := BlastDust.new()


func build(r: Dictionary) -> void:
	_row = r
	var size: Vector3 = r.size
	scale = size / SIZE_M
	_crown.name = "Crown"
	_stump.name = "Stump"
	add_child(_crown)
	add_child(_stump)
	_hoops.name = "Hoops"
	add_child(_hoops)
	for level in KILN.size():
		var model := KILN[level].instantiate()
		KilnStuff.dress(model, true)
		for side: String in ["Out", "In"]:
			var _upper := _take(model, "Crown" + side, _crown, level)
			var _lower := _take(model, "Stump" + side, _stump, level)
		if level == 0:
			for i in BELTS:
				# The lowest is on the part that stays.
				_belts.append(_take(model, "Belt_%d" % i, _stump if i == 0 else _hoops, -1))
			_torn = _take(model, "Break", self, -1)
			_torn.visible = false
			for i in PIECES:
				var piece := _take(model, "Piece_%d" % i, self, -1)
				piece.visible = false
				LoosePaint.wear(piece)
				_pieces.append(piece)
				_seats.append(piece.position)
		model.free()
	var over := Node3D.new()
	add_child(over)
	over.top_level = true
	over.transform = Transform3D(Basis.IDENTITY, r.frame.origin - Vector3.UP * size.y * 0.5)
	var turned := Basis(r.frame.basis)
	var lands := PackedVector3Array()
	for i in _pieces.size():
		var down := _lands(i)
		var at := turned * (_slab(i, down).origin * scale)
		var _added := lands.append(Vector3(at.x, at.z, down))
	_dust.build_burst(over, size.x * 0.5, BREAK_M * scale.y, lands, hash(r.frame.origin))
	_dust.stand_on(over.position.y)


# One mesh of the model, at the distance its level is for. Level -1 is seen from everywhere.
func _take(model: Node, part: String, to: Node3D, level: int) -> MeshInstance3D:
	var view: MeshInstance3D = model.find_child(part, true, false)
	view.owner = null
	view.get_parent().remove_child(view)
	to.add_child(view)
	if level >= 0:
		view.name = "%s%d" % [part, level]
		view.visibility_range_begin = LOD_M[level]
		view.visibility_range_end = LOD_M[level + 1] if level + 1 < LOD_M.size() else 0.0
		if part.ends_with("Out"):
			_outsides.append(view)
		if part.ends_with("In") or part == "StumpOut" or part == "CrownOut":
			_glowing.append(view)
	return view


func show_now(ball_at: Vector3, delta: float) -> void:
	var open: bool = _row.open
	if open != _was_open:
		_was_open = open
		_crown.visible = not open
		_torn.visible = open
		_fall_s = 0.0 if open else INF
		for piece in _pieces:
			piece.visible = open
		_hoops.visible = true
		for hoop: Node3D in _hoops.get_children():
			hoop.transform = Transform3D.IDENTITY
		_dust.pose(0.0 if open else -1.0)
	if _fall_s < FALL_S:
		_fall_s += delta
		_dust.pose(_fall_s)
		_fall(_fall_s)
	# From within, the wall between the camera and the ball is not there: only the lining's far side is drawn.
	var outside := not HeatWorks.within(_row, ball_at)
	if outside != _outsides[0].visible:
		for view: Node3D in _outsides + _belts:
			view.visible = outside
	var share: float = _row.share
	if share == _shown_share:
		return
	_shown_share = share
	for view in _glowing:
		view.set_instance_shader_parameter("heat", share)
	for i in _belts.size():
		# They take the heat one after another from the lowest up.
		_belts[i].set_instance_shader_parameter("heat", clampf(share * _belts.size() - i, 0.0, 1.0))


# Slabs of the wall go outward, turn, come down flat and sink into their own dust. Nothing is left where a ball would roll through it.
func _fall(t: float) -> void:
	for i in _pieces.size():
		_pieces[i].transform = _slab(i, t)
		_pieces[i].visible = t < _lands(i) + LIES_S + SINK_S
	for hoop: Node3D in _hoops.get_children():
		var i := hoop.get_index()
		hoop.position.y = HOOP_MPS * t - 0.5 * FALL * t * t
		hoop.rotation.z = 0.22 * t * (1.0 if i % 2 else -1.0) * (0.5 + _odd(i))
	_hoops.visible = HOOP_MPS * t - 0.5 * FALL * t * t > -SIZE_M.y


static func _odd(i: int) -> float:
	return fposmod(sin(i * 12.9) * 437.5, 1.0)


# How long a slab is in the air.
func _lands(i: int) -> float:
	var rise := 7.0 + 5.0 * _odd(i)
	return (rise + sqrt(rise * rise + 2.0 * FALL * (_seats[i].y + SIZE_M.y * 0.5 - 1.0))) / FALL


func _slab(i: int, t: float) -> Transform3D:
	var seat := _seats[i]
	var out := Vector3(seat.x, 0.0, seat.z).normalized()
	var odd := _odd(i)
	var down := _lands(i)
	var air := minf(t, down)
	var at := seat + out * (7.0 + 6.0 * odd) * air + Vector3.UP * ((7.0 + 5.0 * odd) * air - 0.5 * FALL * air * air)
	var sunk := clampf((t - down - LIES_S) / SINK_S, 0.0, 1.0)
	at.y -= SINK_M * sunk * sunk
	# A quarter round, or three, and it lies on its face when it is down.
	return Transform3D(Basis(Vector3.UP.cross(out), air / down * PI * (0.5 if odd < 0.6 else 1.5)), at)
