extends Node3D
## The day that falls into a dark room through its windows. The lamps hang outside, so the real bars and piers of the
## windows cut their light into patches. Presentation keeps them for the whole session: a room only aims them, because
## a light that is freed with its stage crashes the renderer.

const GROUP := "window_lamps"
## They stand this far outside, so that their light comes in nearly parallel. One serves this many metres of wall.
const BACK_M := 26.0
const WALL_M := 22.0
const MOST := 3
const RANGE_M := 62.0
const ENERGY := 7.0
const LIGHT := Color(1.0, 0.94, 0.84)
## The outer walls of the room carry this layer alone, and no lamp lights them.
const WALL_LAYER := 13

var _lamps: Array[SpotLight3D] = []
var _room: Node


func _init() -> void:
	name = "WindowLamps"
	add_to_group(GROUP)


## Lights the windows whose middles these are, in one row along a wall, for as long as `room` stands.
func aim(room: Node, middles: Array[Vector3], day: Vector3) -> void:
	_room = room
	var ends := [middles[0], middles[0]]
	for middle in middles:
		if middle.distance_to(ends[0]) > ends[1].distance_to(ends[0]):
			ends[1] = middle
	for middle in middles:
		if middle.distance_to(ends[1]) > ends[0].distance_to(ends[1]):
			ends[0] = middle
	var count := clampi(roundi(ends[0].distance_to(ends[1]) / WALL_M), 1, MOST)
	while _lamps.size() < count:
		_lamps.append(_lamp())
	for k in _lamps.size():
		_lamps[k].visible = k < count
		if k < count:
			var at: Vector3 = ends[0].lerp(ends[1], (k + 0.5) / count)
			_lamps[k].look_at_from_position(at - day * BACK_M, at)


func leave(room: Node) -> void:
	if room == _room:
		_room = null
		for lamp in _lamps:
			lamp.visible = false


func _lamp() -> SpotLight3D:
	var lamp := SpotLight3D.new()
	lamp.light_color = LIGHT
	lamp.light_energy = ENERGY
	lamp.light_cull_mask &= ~(1 << (WALL_LAYER - 1))
	lamp.spot_range = RANGE_M
	lamp.spot_attenuation = 0.05
	lamp.spot_angle = 24.0
	lamp.spot_angle_attenuation = 0.2
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.04
	add_child(lamp)
	return lamp
