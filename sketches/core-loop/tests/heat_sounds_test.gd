extends SceneTree

# Rule: what the heat works do to the ball, or for it, is heard, each with a sound of its own; the ball that catches fire
# is heard once, and bubbles in a row climb (presentation/heat_sounds.gd).

const T := preload("res://tests/support/t.gd")
const Works := preload("res://src/world/heat_works.gd")
const Sounds := preload("res://src/presentation/heat_sounds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")

@warning_ignore_start("return_value_discarded")

var _t := T.new("heat_sounds_test")
var _heard: Array[Dictionary] = []


func _initialize() -> void:
	var works := Works.new()
	root.add_child(works)
	works.setup(null, [{"kind": "fuse", "id": "fuse", "points": [[3, 1, -40], [0, 1, -60]], "opens": "gate"},
		{"kind": "gate", "id": "gate", "at": [50, 1, 0], "size": [4, 4, 1]}])
	works.set_physics_process(false)
	var sounds := Sounds.new()
	root.add_child(sounds)
	sounds.setup(func() -> Vector3: return Vector3.ONE, _hear)
	sounds.listen(works)
	works.thrown.emit(Vector3.ZERO, 1.0, Vector3.UP)
	works.melted.emit(Vector3.ZERO, Vector3.ONE)
	works.fuse_lit.emit("fuse")
	works.opened.emit("gate")
	works.burst.emit(Vector3.ZERO)
	_t.eq("each answer has its own sound", _names(), ["steam_throw", "glass_run", "wax_fizz", "destructible_masonry", "prop_crew_collapse"])
	_t.check("each is in the bank", _heard.all(func(one: Dictionary) -> bool: return SfxBank.TRIM_DB.has(one["sound"])))
	_t.eq("a fuse and a door sound where they stand", [_heard[2]["at"], _heard[3]["at"]], [Vector3(3, 1, -40), Vector3(50, 1, 0)])
	_heard.clear()
	for i in 3:
		works.popped.emit(Vector3.ZERO)
	var pitches := _heard.map(func(one: Dictionary) -> float: return one["pitch"])
	_t.check("bubbles in a row climb", pitches[0] < pitches[1] and pitches[1] < pitches[2], str(pitches))
	_heard.clear()
	works.glow.value = 1.0
	sounds._process(0.1)
	sounds._process(0.1)
	_t.eq("the ball catches fire once", _names(), ["fire_catch"])
	works.free()
	sounds._process(0.1)
	sounds.free()
	quit(_t.verdict())


func _names() -> Array:
	return _heard.map(func(one: Dictionary) -> String: return one["sound"])


func _hear(_kind: String, at: Vector3, _db: float, pitch: float, _bus: String, sound: String) -> void:
	_heard.append({"sound": sound, "at": at, "pitch": pitch})
