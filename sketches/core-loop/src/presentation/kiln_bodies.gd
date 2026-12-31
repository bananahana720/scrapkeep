extends Node3D
# A brick bottle kiln as it is drawn (tools/blender/kilns/bottle_kiln.py): its wall follows the one the ball touches
# (heat_works.gd BOTTLE). Whole, with a ball inside, fired and burst are all this one node's.

const HeatWorks := preload("res://src/world/heat_works.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const KilnStuff := preload("res://src/world/kiln_stuff.gd")
const KILN: Array[PackedScene] = [preload("res://assets/models/kilns/bottle_kiln.glb"), preload("res://assets/models/kilns/bottle_kiln_lod1.glb"), preload("res://assets/models/kilns/bottle_kiln_lod2.glb")]
const WICKET := preload("res://assets/models/kilns/kiln_wicket.glb")
# The size the model has.
const SIZE_M := Vector3(22.0, 26.0, 22.0)
const WICKET_M := Vector3(7.4, 7.4, 1.2)
const BELTS := 7
const PIECES := 10
# Each level of detail begins where the one before it ends.
const LOD_M: Array[float] = [0.0, 60.0, 150.0]
const FALL_S := 2.6
const SINK_S := 1.1

var _row: Dictionary
var _crown := Node3D.new()
var _stump := Node3D.new()
var _outsides: Array[Node3D] = []
var _belts: Array[GeometryInstance3D] = []
var _glowing: Array[GeometryInstance3D] = []
var _torn: Node3D
var _pieces: Array[Node3D] = []
var _seats: Array[Vector3] = []
var _fall_s := INF
var _was_open := false
var _shown_share := -1.0


# The bricked-up door of a kiln, fitted to a gate of that size.
static func wicket(size: Vector3) -> Node3D:
	var out: Node3D = WICKET.instantiate()
	KilnStuff.dress(out)
	out.scale = size / WICKET_M
	return out


func build(r: Dictionary) -> void:
	_row = r
	var size: Vector3 = r.size
	scale = size / SIZE_M
	_crown.name = "Crown"
	_stump.name = "Stump"
	add_child(_crown)
	add_child(_stump)
	for level in KILN.size():
		var model := KILN[level].instantiate()
		KilnStuff.dress(model)
		for side: String in ["Out", "In"]:
			var _upper := _take(model, "Crown" + side, _crown, level)
			var _lower := _take(model, "Stump" + side, _stump, level)
		if level == 0:
			for i in BELTS:
				# The lowest is on the part that stays.
				_belts.append(_take(model, "Belt_%d" % i, _stump if i == 0 else _crown, -1))
			_torn = _take(model, "Break", self, -1)
			_torn.visible = false
			for i in PIECES:
				var piece := _take(model, "Piece_%d" % i, self, -1)
				piece.visible = false
				LoosePaint.wear(piece)
				_pieces.append(piece)
				_seats.append(piece.position)
		model.free()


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
	if _fall_s < FALL_S:
		_fall_s += delta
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


# Slabs of the wall go outward, turn, come down and sink into their own dust. Nothing is left where a ball would roll through it.
func _fall(t: float) -> void:
	for i in _pieces.size():
		var seat := _seats[i]
		var out := Vector3(seat.x, 0.0, seat.z).normalized()
		var odd := fposmod(sin(i * 12.9) * 437.5, 1.0)
		var rise := 7.0 + 5.0 * odd
		var fall := 16.0
		var foot := SIZE_M.y * 0.5 - 1.0
		# When it reaches the ground.
		var down := (rise + sqrt(rise * rise + 2.0 * fall * (seat.y + foot))) / fall
		var air := minf(t, down)
		var at := seat + out * (7.0 + 6.0 * odd) * air + Vector3.UP * (rise * air - 0.5 * fall * air * air)
		at.y -= 5.0 * maxf(0.0, t - down) / SINK_S
		var turn := Vector3.UP.cross(out)
		_pieces[i].transform = Transform3D(Basis(turn, air * (0.9 + odd)), at)
		_pieces[i].visible = t < minf(FALL_S, down + SINK_S)
