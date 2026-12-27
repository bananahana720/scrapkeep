extends Node3D

# The line on which stones climb to the Warden, up out of the cloud and into the rock he hangs from. One of his rides
# crosses it, and there a stone in a cream net holds it together: a ball that rides into it bursts it. What hung
# below falls back into the cloud. What hung above tears off the rock and runs out like a chain, stone after stone,
# across the way the rider looks and down into the gap before him. He has no more then. It is all only drawn and takes
# nothing off the ball. No other stone comes near to where the ball is.

const Tuning := preload("res://src/movement/tuning.gd")
const Ballast := preload("res://src/combat/island_ballast.gd")

# For each park that has one: where it comes up out of the cloud, the rock it runs into, how high a ride crosses it, and
# the way its upper part runs out from the rock when it is cut.
const LINES := {
	"park_islands": {"foot": Vector3(-191, -75, 97), "rock": Vector3(-30, 215, 520), "crossed_y": 76.7,
		"runs_out": [Vector3(-70, 142, 415), Vector3(-50, 126, 332), Vector3(-40, 97, 286), Vector3(-43, 20, 268), Vector3(-46, -90, 262)]},
}
const HEMP := "res://assets/textures/pbr/w1_mooring_rope_%s.png"
const SNAPS := "warp_snapped"
const ROPE_R := 0.9
const SIDES := 8
const STONES := 10
const STONE_SCALE := 2.0
# So far under the line hangs the middle of a stone.
const HANGS_M := 10.5
const CLIMBS_MPS := 9.0
# The stone that holds it: how large, and how near to it a ball bursts it.
const HELD_SCALE := 1.2
const CUT_M := Ballast.RADIUS * HELD_SCALE + Tuning.RADIUS
# The line is wound in cream on both sides of it.
const COLLAR_R := 1.7
const COLLAR_M := 5.0
# Warmer than the cream on paper: up here the light is blue, and it would turn grey.
const CREAM := Color("ffe2a6")
# How fast it runs out: at once, and how much faster in each second. It has left its old place after so long, and all of
# it is under the cloud in the end.
const RUNS_MPS := 28.0
const RUNS_MPS2 := 36.0
const SWINGS_S := 0.7
const GONE_S := 4.6
# So many straight pieces draw the running rope.
const LINKS := 30

# What the stone breaks into flies on ahead of the ball: which way from the ball's own, how fast, and how hard up.
const CHIPS := [[8.0, 46.0, 9.0, 1.3], [-10.0, 42.0, 12.0, 1.1], [22.0, 38.0, 6.0, 1.0], [-24.0, 40.0, 5.0, 0.9], [36.0, 34.0, 13.0, 0.8], [-38.0, 33.0, 10.0, 0.8]]
const CHIPS_FALL := 24.0

var _foot := Vector3.ZERO
var _way := Vector3.UP
var _length := 0.0
var _crossing := Vector3.ZERO
var _events
var _climbed := 0.0
var _gone_for := -1.0
var _rope: Node3D
var _lower: Node3D
var _links: Array[MeshInstance3D] = []
var _rock := Vector3.ZERO
var _run_out := Curve3D.new()
var _stones: Array[Node3D] = []
var _held: Node3D
var _chips: Array[Node3D] = []
var _flights: Array[Vector3] = []


static func install(map_id: String, parent: Node, events, draw: bool) -> Node3D:
	if not LINES.has(map_id):
		return null
	var line: Node3D = load("res://src/world/stone_line.gd").new()
	line.name = "StoneLine"
	parent.add_child(line)
	line._build(LINES[map_id], events, draw)
	return line


# Does the Warden still get stones?
func feeds() -> bool:
	return _gone_for < 0.0


# Where a ball cuts it.
func crossing() -> Vector3:
	return to_global(_crossing)


# The middle of each drawn stone.
func stones() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for stone in _stones:
		if stone.visible:
			out.append(stone.global_position)
	return out


func step(delta: float, ball: Vector3, going: Vector3) -> void:
	if _gone_for >= GONE_S:
		return
	if feeds():
		if ball.distance_to(crossing()) <= CUT_M:
			_cut(going)
		_climbed = fposmod(_climbed + CLIMBS_MPS * delta, _length / STONES)
		_hang()
		return
	_gone_for += delta
	_run(RUNS_MPS * _gone_for + 0.5 * RUNS_MPS2 * _gone_for * _gone_for)
	for i in _chips.size():
		_flights[i] += Vector3.DOWN * CHIPS_FALL * delta
		_chips[i].position += _flights[i] * delta
		_chips[i].rotate(Vector3.RIGHT.rotated(Vector3.UP, i), 7.0 * delta)


func _cut(going: Vector3) -> void:
	_gone_for = 0.0
	var way := going.slide(Vector3.UP).normalized()
	if _held != null:
		_held.visible = false
		_rope.visible = false
	for i in _chips.size():
		_chips[i].visible = true
		_chips[i].position = _crossing + way * 4.0
		_flights.append(way.rotated(Vector3.UP, deg_to_rad(CHIPS[i][0])) * float(CHIPS[i][1]) + Vector3.UP * float(CHIPS[i][2]))
	_events.world_fact.emit(SNAPS, crossing())


func _hang() -> void:
	for i in _stones.size():
		_stones[i].position = _foot + _way * (_climbed + i * _length / STONES) + Vector3.DOWN * HANGS_M


# Everything `run` metres on its way down.
func _run(run: float) -> void:
	if _lower == null:
		return
	var above := _crossing.distance_to(_rock)
	_lower.position = -_way * run
	_lower.visible = _gone_for < GONE_S
	for i in _stones.size():
		var from_rock := _length - _climbed - i * _length / STONES
		if from_rock > above:
			_stones[i].position = _rock - _way * (from_rock + run) + Vector3.DOWN * HANGS_M
			_stones[i].visible = from_rock + run < _length
		else:
			_stones[i].position = _running(from_rock, run) + Vector3.DOWN * HANGS_M
			_stones[i].visible = from_rock + run < _run_out.get_baked_length()
	for i in _links.size():
		var from := _running(above * i / LINKS, run)
		var to := _running(above * (i + 1) / LINKS, run)
		_links[i].visible = _gone_for < GONE_S and from.distance_to(to) > 0.1
		if _links[i].visible:
			_links[i].transform = Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(to))) * Basis.from_scale(Vector3(1, from.distance_to(to), 1)), (from + to) * 0.5)


# Where the piece of the upper part is that hung so far under the rock.
func _running(from_rock: float, run: float) -> Vector3:
	return (_rock - _way * from_rock).lerp(_run_out.sample_baked(from_rock + run, true), smoothstep(0.0, SWINGS_S, _gone_for))


func _build(row: Dictionary, events, draw: bool) -> void:
	_events = events
	_foot = row.foot
	_length = _foot.distance_to(row.rock)
	_way = _foot.direction_to(row.rock)
	_crossing = _foot + _way * ((float(row.crossed_y) - _foot.y) / _way.y)
	if not draw:
		return
	_rock = row.rock
	var stops: Array = [_rock] + row.runs_out
	for i in stops.size():
		var lean: Vector3 = (stops[mini(i + 1, stops.size() - 1)] - stops[maxi(i - 1, 0)]) / 6.0
		_run_out.add_point(stops[i], -lean, lean)
	var hemp := Ballast.scanned("w1_mooring_rope", 0.0)
	_rope = Node3D.new()
	add_child(_rope)
	_lower = Node3D.new()
	add_child(_lower)
	_tube(_lower, _foot, _crossing, ROPE_R, hemp)
	_tube(_rope, _crossing, _rock, ROPE_R, hemp)
	for i in LINKS:
		var link := _tube(self, Vector3.ZERO, Vector3.UP, ROPE_R, hemp)
		link.visible = false
		_links.append(link)
	var cream := StandardMaterial3D.new()
	cream.albedo_color = CREAM
	cream.normal_enabled = true
	cream.normal_texture = load(HEMP % "normal")
	cream.roughness_texture = load(HEMP % "roughness")
	# It keeps its colour in the shade, and gives way to the lens as the ball goes through.
	cream.emission_enabled = true
	cream.emission = CREAM
	cream.emission_energy_multiplier = 0.4
	cream.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	cream.distance_fade_min_distance = 9.0
	cream.distance_fade_max_distance = 16.0
	_held = Ballast.netted(0.0, cream)
	_held.scale = Vector3.ONE * HELD_SCALE
	_held.position = _crossing
	_held.basis = _held.basis.rotated(Vector3.RIGHT, 0.4)
	add_child(_held)
	for side: float in [-1.0, 1.0]:
		var near := _crossing + _way * side * Ballast.RADIUS * HELD_SCALE
		_tube(_rope, near, near + _way * side * COLLAR_M, COLLAR_R, cream)
	for i in CHIPS.size():
		var chip := Ballast.chip(i, CHIPS[i][3])
		chip.visible = false
		add_child(chip)
		_chips.append(chip)
	for i in STONES:
		var stone := Ballast.netted(HANGS_M / STONE_SCALE)
		stone.scale = Vector3.ONE * STONE_SCALE
		stone.rotation.y = i * 1.3
		add_child(stone)
		_stones.append(stone)
	_hang()


func _tube(parent: Node3D, from: Vector3, to: Vector3, thick: float, look: Material) -> MeshInstance3D:
	var tube := CylinderMesh.new()
	tube.top_radius = thick
	tube.bottom_radius = thick
	tube.height = from.distance_to(to)
	tube.radial_segments = SIDES
	tube.rings = 1
	var view := MeshInstance3D.new()
	view.mesh = tube
	view.material_override = look
	view.transform = Transform3D(Basis(Quaternion(Vector3.UP, _way)), (from + to) * 0.5)
	parent.add_child(view)
	return view

