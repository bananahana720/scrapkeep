extends "res://src/world/park/park_map.gd"

# A park that needs no bake: its height is its own ground rows, read straight from the stamps.

const ParkStamps := preload("res://src/world/park/park_stamps.gd")

var _frames: Array = []


func _init(park_path: String) -> void:
	super(park_path)
	if ok:
		for row: Dictionary in park.park_rows:
			_frames.append(ParkStamps.frame(row))


func sample(x: float, z: float) -> Array:
	var h := 0.0
	for frame: Dictionary in _frames:
		h += ParkStamps.offset(frame, x, z)
	return [h, Palette.SAND]
