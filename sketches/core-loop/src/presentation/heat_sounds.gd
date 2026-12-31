extends Node

# What the heat works sound like (world/heat_works.gd), beside what they look like (heat_view.gd). Each thing that answers
# the ball has a sound of its own: the ball that catches fire, steam that throws it, glass that runs, wax that fizzes, a
# bubble, a door, a kiln. Bubbles in a row climb a scale of five notes.

const HeatWorks := preload("res://src/world/heat_works.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const Harmony := preload("res://src/presentation/harmony.gd")

# What is heard of a thing while nothing happens to it, only by standing near it.
const STANDING := {"fire": "heat_fire", "pool": "heat_pool", "draught": "rising_air"}
const VOICE_M := 70.0
const CLIMB: Array[int] = [0, 2, 4, 7, 9, 12]
const CLIMB_S := 1.6

var _ball: Callable
var _play: Callable
var _works: HeatWorks
var _hot := false
var _popped := 0
var _since_pop := INF


# `ball` tells where the ball is, `play` is audio.play_at.
func setup(ball: Callable, play: Callable) -> void:
	_ball = ball
	_play = play


func listen(works: HeatWorks) -> void:
	_works = works
	_hot = false
	var all: Array[int] = [
		works.thrown.connect(func(at: Vector3, heat: float, _velocity: Vector3) -> void: _say("steam_throw", at, lerpf(-6.0, 0.0, clampf(heat, 0.0, 1.0)))),
		works.melted.connect(func(at: Vector3, _size: Vector3) -> void: _say("glass_run", at)),
		works.lit.connect(func(at: Vector3) -> void: _say("fire_catch", at, -4.0, 1.25)),
		works.fuse_lit.connect(func(id: String) -> void: _say("wax_fizz", _place_of(id))),
		works.opened.connect(func(id: String) -> void: _say("destructible_masonry", _place_of(id), 0.0, 0.8)),
		works.burst.connect(func(at: Vector3) -> void: _say("prop_crew_collapse", at, 0.0, 0.8)),
		works.kiln_lit.connect(func(at: Vector3) -> void: _say("fire_catch", at, 2.0, 0.6)),
		works.kiln_fired.connect(func(at: Vector3) -> void: _say("fire_catch", at, 4.0, 0.45)),
		works.popped.connect(_pop)]
	assert(all.all(func(error: int) -> bool: return error == OK))
	for row: Dictionary in works.rows:
		if STANDING.has(row["kind"]):
			_stand(works, String(STANDING[row["kind"]]), row)


# A long pool or draught speaks at every VOICE_M along it. world_fx.gd lets only the nearest of them be heard.
func _stand(parent: Node3D, id: String, row: Dictionary) -> void:
	var frame: Transform3D = row["frame"]
	var size: Vector3 = row["size"]
	var along := Vector3(size.x, 0.0, 0.0) if size.x > size.z else Vector3(0.0, 0.0, size.z)
	var voices := maxi(1, ceili(along.length() / VOICE_M))
	for i in voices:
		var voice := Anchor.make(id)
		# The rows are in world metres, wherever the works hang.
		voice.top_level = true
		voice.position = frame * (along * ((i + 0.5) / voices - 0.5))
		parent.add_child(voice)


func _process(delta: float) -> void:
	_since_pop += delta
	if not is_instance_valid(_works):
		return
	var hot: bool = _works.glow.hot()
	if hot and not _hot:
		_say("fire_catch", _ball_at())
	_hot = hot


func _pop(at: Vector3) -> void:
	_popped = _popped + 1 if _since_pop < CLIMB_S else 0
	_since_pop = 0.0
	_say("clay_bubble", at, 0.0, Harmony.ratio(CLIMB[mini(_popped, CLIMB.size() - 1)]))


func _ball_at() -> Vector3:
	return _ball.call()


# Where a thing with no place of its own stands: a fuse begins at its first point.
func _place_of(id: String) -> Vector3:
	for row: Dictionary in _works.rows:
		if row["id"] == id:
			var line: Array = row.get("line", [])
			var frame: Transform3D = row.get("frame", Transform3D.IDENTITY)
			return line[0] if not line.is_empty() else frame.origin
	return _ball_at()


func _say(sound: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	_play.call("world_fact", at, db, pitch, "SFX", sound)
