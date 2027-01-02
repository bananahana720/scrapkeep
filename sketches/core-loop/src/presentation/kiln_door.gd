extends Node3D
# The door of a kiln, bricked up for a firing (tools/blender/kilns/bottle_kiln.py, wicket). It gives way outward, from the fire's side:
# the middle goes first and furthest, what stood on it comes down after it, and nothing of it bounces. The arch round it stays.

const BlastDust := preload("res://src/world/blast_dust.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const KilnStuff := preload("res://src/world/kiln_stuff.gd")
const MODEL := preload("res://assets/models/kilns/kiln_wicket.glb")
const SIZE_M := Vector3(7.4, 7.4, 1.2)

const FALL := 14.0
# How fast the middle leaves the wall and how much of that its edge has.
const OUT_MPS := 9.0
const EDGE_SHARE := 0.35
# The upper courses wait until those under them are gone: this long for the highest.
const LATE_S := 0.32
const LIES_S := 1.8
const SINKS_S := 0.9
const SINK_M := 0.9
# How thick a lump lies on the ground.
const HALF_LUMP_M := 0.2
# Its dust comes up when the first lumps are down, at so many places.
const DUST_LATE_S := 0.3
const DUST_AT := 15

var _row: Dictionary
var _whole: Node3D
var _lumps: Array[Node3D] = []
var _seats: Array[Vector3] = []
var _dust := BlastDust.new()
var _since := INF


func build(r: Dictionary) -> void:
	_row = r
	var size: Vector3 = r.size
	var model: Node3D = MODEL.instantiate()
	KilnStuff.dress(model)
	model.scale = size / SIZE_M
	add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name == "Whole":
			_whole = part
			continue
		LoosePaint.wear(part)
		part.visible = false
		_lumps.append(part)
		_seats.append(part.position)
	var over := Node3D.new()
	add_child(over)
	over.top_level = true
	over.transform = Transform3D.IDENTITY
	# Where the lumps come down, there and back.
	var line := PackedVector3Array()
	for i in DUST_AT:
		var across := (absf(2.0 * i / (DUST_AT - 1) - 1.0) - 0.5) * size.x
		var _added := line.append(r.frame * Vector3(across, -size.y * 0.5, 1.0 + 3.5 * i / DUST_AT))
	_dust.build_along(over, line, hash(r.frame.origin), BlastDust.CLAY)


func show_now(delta: float) -> void:
	var open: bool = _row.open
	if open == _whole.visible:
		_whole.visible = not open
		_since = 0.0 if open else INF
		_dust.pose(-1.0)
		for i in _lumps.size():
			_lumps[i].visible = open
			_lumps[i].transform = Transform3D(Basis.IDENTITY, _seats[i])
		return
	if not open or is_inf(_since):
		return
	_since += delta
	_dust.pose(_since - DUST_LATE_S)
	var left := false
	for i in _lumps.size():
		_lumps[i].transform = fallen(_seats[i], i, _since)
		_lumps[i].visible = not gone(_seats[i], i, _since)
		left = left or _lumps[i].visible
	if not left:
		_since = INF


static func _odd(i: int, k: int) -> float:
	return fposmod(sin(i * 12.9 + k * 78.2) * 437.5, 1.0)


# When a lump leaves its seat, how fast, and when it is on the ground.
static func _flight(seat: Vector3, i: int) -> Array:
	var from_mid := Vector2(seat.x, seat.y + 1.2).length() / (SIZE_M.y * 0.6)
	var up := clampf(seat.y / SIZE_M.y + 0.5, 0.0, 1.0)
	var late := LATE_S * up * (0.7 + 0.6 * _odd(i, 1))
	var speed := OUT_MPS * lerpf(1.0, EDGE_SHARE, clampf(from_mid, 0.0, 1.0)) * (0.8 + 0.4 * _odd(i, 2))
	var rise := 2.6 * maxf(0.0, 1.0 - from_mid) * _odd(i, 3)
	var high := seat.y + SIZE_M.y * 0.5 - HALF_LUMP_M
	var down := late + (rise + sqrt(maxf(0.0, rise * rise + 2.0 * FALL * high))) / FALL
	return [late, Vector3(seat.x * 0.35 * (0.5 + _odd(i, 4)), rise, speed), down]


# Where a lump is so long after the door gave way.
static func fallen(seat: Vector3, i: int, since: float) -> Transform3D:
	var flight := _flight(seat, i)
	var late: float = flight[0]
	var way: Vector3 = flight[1]
	var down: float = flight[2]
	var air := clampf(since, late, down) - late
	var at := seat + way * air + Vector3.DOWN * 0.5 * FALL * air * air
	# It slides on a little where it lands, slower and slower.
	var slid := clampf((since - down) / 0.45, 0.0, 1.0)
	at += Vector3(way.x, 0.0, way.z) * 0.12 * (1.0 - (1.0 - slid) * (1.0 - slid))
	at.y -= SINK_M * smoothstep(0.0, 1.0, (since - down - LIES_S) / SINKS_S)
	# It has turned flat, on its face or its back, when it is down.
	var turn := clampf(air / maxf(0.01, down - late), 0.0, 1.0)
	var yaw := (_odd(i, 5) - 0.5) * 1.6 * turn
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5 * turn), at)


static func gone(seat: Vector3, i: int, since: float) -> bool:
	return since > float(_flight(seat, i)[2]) + LIES_S + SINKS_S
