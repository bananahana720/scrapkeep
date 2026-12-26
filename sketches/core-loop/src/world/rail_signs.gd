extends Node3D

# A crew's sign beside each rail or cable of a park that is seen too late without one: the ball on
# a track, or hung from a cable. Built like every other sign of that world. A ball that runs into the post lays it down and
# loses no speed.

const CrewSign := preload("res://src/world/crew_sign.gd")
const Palette := preload("res://src/core/palette.gd")

# Signs for rails and cables that lie too low or behind an edge to be seen while there is still time to steer to them.
# "at" is the foot of the post, beside the road and never on it, with no tree before it. "face_light": see crew_sign.gd.
# "read_from": where the ball is two seconds before; a wooden sign shows its picture that way.
const ROWS := {
	"park_dam": [{"rail": "crest_rail", "shape": "rail", "at": Vector2(-153.0, 661.0), "face_light": 0.45}, {"rail": "pipeline_bridge", "shape": "rail", "at": Vector2(137.0, 213.0), "face_light": 0.45}],
	"park_flume": [{"rail": "forecourt_headhouse_zip", "shape": "cable", "at": Vector2(122.0, 298.0), "face_light": 0.45}],
	"park_pit": [{"rail": "skip_cable", "shape": "cable", "at": Vector2(135.0, -194.6), "read_from": Vector2(94.7, -229.4)}],
	"park_sinkhole": [{"rail": "haulage_rails", "shape": "rail", "at": Vector2(169.8, 121.4), "read_from": Vector2(149.3, 71.4)}, {"rail": "bore_rails", "shape": "rail", "at": Vector2(135.2, 179.9), "read_from": Vector2(106.2, 131.7)}],
}
# At 60 m, two seconds away at 30 m/s, and with the picture as wide as speed makes it, the plate is still 40 pixels wide.
const WIDTH_M := 4.4
const CENTRE_M := 7.0

var signs: Array[Node3D] = []

var _rows: Array = []
var _ground: Callable
var _world_row := {}


func setup(rows: Array, ground: Callable, world_row: Dictionary) -> void:
	name = "RailSigns"
	_rows = rows
	_ground = ground
	_world_row = world_row
	reset()


func reset() -> void:
	for sign: Node3D in signs:
		remove_child(sign)
		sign.queue_free()
	signs.clear()
	for row: Dictionary in _rows:
		var how := _world_row.merged(row)
		if row.has("read_from"):
			var way: Vector2 = row["read_from"] - row["at"]
			how["front"] = Vector3(way.x, 0.0, way.y).normalized()
		var post: Node3D = CrewSign.make(row["shape"], Palette.LEDGER_CREAM, WIDTH_M, CENTRE_M, how)
		post.name = "RailSign_" + String(row["rail"])
		post.position = _ground.call(row["at"].x, row["at"].y, 0.0)
		add_child(post)
		signs.append(post)


# What the world hears: a ball that knocks a sign over.
func step(ball: Vector3, velocity: Vector3) -> Array:
	var facts := []
	for sign: Node3D in signs:
		if sign.brush(ball, velocity):
			facts.append({"kind": "fact", "fact": sign.knock_fact(), "at": ball})
		sign.turn_to(ball)
	return facts
