extends "res://src/world/stage_map.gd"

# Flat ground with one ramp, one post to hook, one wall and one drop, all within a few seconds of the pack.
# Whoever gets through the pack has 60 m of free run behind it.

const Features := preload("res://src/world/features.gd")

const START := Vector2(0.0, -62.0)
const MIDDLE := Vector2(0.0, 0.0)
const RAMP := {"at": Vector2(-34.0, 6.0), "dir": Vector2(0.0, 1.0), "length": 14.0, "width": 10.0, "lip": 4.0}
const POST := Vector2(20.0, 10.0)
const POST_HEIGHT := 13.0
const WALL := {"at": Vector2(38.0, 30.0), "size": Vector3(26.0, 6.0, 1.6)}
# A trench across the far side: a sheer lip towards the pack, a slope out of it beyond.
const DROP_Z := 66.0
const DROP_DEEP := 14.0
const DROP_FLOOR := 30.0
const DROP_WAY_OUT := 44.0
const TILE := 8.0


func _init() -> void:
	title = "The Yard"
	spawn = START
	heading = Vector3(0.0, 0.0, 1.0)
	beacon = Vector2(150.0, -150.0)
	vault = Vector2(-150.0, -150.0)
	play_rect = Rect2(-170.0, -170.0, 340.0, 340.0)


func sample(x: float, z: float) -> Array:
	var h := Features.kicker(x, z, RAMP["at"], RAMP["dir"], RAMP["length"], RAMP["width"], RAMP["lip"])
	var into := z - DROP_Z
	if into > 0.0:
		h = -DROP_DEEP * (1.0 - smoothstep(DROP_FLOOR, DROP_FLOOR + DROP_WAY_OUT, into))
	var light := posmod(floori(x / TILE) + floori(z / TILE), 2) == 0
	return [h + Features.rim(x, z), Palette.SAND if light else Palette.SAND.darkened(0.16)]


func build_props(parent: Node3D, ground: Callable) -> void:
	grapple_post(parent, _on_ground(ground, POST), POST_HEIGHT)
	var size: Vector3 = WALL["size"]
	box(parent, size, _on_ground(ground, WALL["at"]) + Vector3.UP * size.y * 0.5, Palette.solid(Palette.RUST))


static func _on_ground(ground: Callable, at: Vector2) -> Vector3:
	return ground.call(at.x, at.y, 0.0)
