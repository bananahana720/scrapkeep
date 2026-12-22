extends Node3D

# Loads knocked loose, such as rope spools. They roll ahead of the ball that hit them, down the slope of the deck and
# off its edge, knock over whoever stands in the way, and a park's net throws them back up. They never touch the ball.

const HazardHits := preload("res://src/world/events/hazard_hits.gd")

const LEAD := 1.15
const MIN_SPEED := 18.0
const DAMAGE := 110.0
const TOSS := 22.0
const REACH_M := 1.0
const LIFE_S := 14.0
const FADE_S := 0.6
const DRAG := 0.12
const DROP_M := 0.6
const NET_DEEP_M := 6.0
const NET_THROWS := 0.8
const SOURCE := "rolling_load"


class Load extends RefCounted:
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var radius := 1.5
	var spin := 0.0
	var left := LIFE_S
	var struck := {}
	var view: Node3D


var _height := Callable()
var _gravity := 30.0
var _net_y := -INF
var _throw := 0.0
var _loads: Array[Load] = []


# `net` is the park's air row, or nothing where there is ground below.
func setup(height: Callable, gravity: float, net: Dictionary) -> void:
	_height = height
	_gravity = gravity
	if net.has("net_y"):
		_net_y = float(net["net_y"])
		_throw = float(net["throw_up"]) * NET_THROWS


func rolling() -> int:
	return _loads.size()


func furthest(from: Vector3) -> float:
	var out := 0.0
	for load_ in _loads:
		out = maxf(out, Vector2(load_.at.x - from.x, load_.at.z - from.z).length())
	return out


# `going` is the way and speed of the ball. The load is sent off faster, so it stays ahead.
func send(at: Vector3, going: Vector3, radius: float, view: Node3D) -> void:
	var flat := Vector3(going.x, 0.0, going.z)
	var way := flat.normalized() if flat.length_squared() > 0.01 else Vector3.BACK
	var it := Load.new()
	it.at = at
	it.radius = radius
	it.velocity = way * maxf(MIN_SPEED, flat.length() * LEAD)
	it.view = view
	if view != null:
		add_child(view)
	_loads.append(it)
	_show(it)


func step(delta: float) -> void:
	for i in range(_loads.size() - 1, -1, -1):
		var it := _loads[i]
		_move(it, delta)
		it.left -= delta
		if it.left <= 0.0:
			if it.view != null:
				it.view.queue_free()
			_loads.remove_at(i)
		else:
			_show(it)


func _move(it: Load, delta: float) -> void:
	var from := it.at
	var floor_y := float(_height.call(from.x, from.z)) + it.radius
	if from.y > floor_y + DROP_M:
		it.velocity.y -= _gravity * delta
		if it.velocity.y < 0.0 and from.y < _net_y - NET_DEEP_M:
			it.velocity.y = _throw
	else:
		var slope := Vector3(float(_height.call(from.x - 1.0, from.z)) - float(_height.call(from.x + 1.0, from.z)), 0.0,
			float(_height.call(from.x, from.z - 1.0)) - float(_height.call(from.x, from.z + 1.0))) * 0.5
		# The edge of a deck is no slope to speed up on. It rolls straight off.
		it.velocity += slope.limit_length(0.4) * _gravity * delta
		it.velocity *= 1.0 - DRAG * delta
		it.velocity.y = 0.0
	it.at += it.velocity * delta
	var under := float(_height.call(it.at.x, it.at.z)) + it.radius
	if it.at.y < under:
		if under - it.at.y > it.radius * 2.0 + DROP_M and it.velocity.y <= 0.0:
			# A wall ahead: it stops against it and drops.
			it.at = Vector3(from.x, it.at.y, from.z)
			it.velocity = Vector3(0.0, it.velocity.y, 0.0)
		elif under - it.at.y <= it.radius * 2.0 + DROP_M:
			it.at.y = under
	elif it.velocity.y == 0.0 and it.at.y - under <= DROP_M:
		it.at.y = under
	it.spin += Vector2(it.velocity.x, it.velocity.z).length() * delta / it.radius
	if it.velocity.y == 0.0 and it.velocity.length_squared() > 16.0 and is_inside_tree():
		_strike(it, from)


func _strike(it: Load, from: Vector3) -> void:
	var push := it.velocity.normalized()
	var to := it.at
	var reach := it.radius + REACH_M
	HazardHits.strike(get_tree(), func(feet: Vector3) -> bool:
		var body := feet + Vector3.UP
		return body.distance_squared_to(Geometry3D.get_closest_point_to_segment(body, from, to)) <= reach * reach,
		SOURCE, DAMAGE, TOSS, it.struck, func(_feet: Vector3) -> Vector3: return push)


func _show(it: Load) -> void:
	if it.view == null:
		return
	var yaw := atan2(it.velocity.x, it.velocity.z) if Vector2(it.velocity.x, it.velocity.z).length() > 0.5 else it.view.rotation.y
	it.view.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, it.spin)).scaled(Vector3.ONE * clampf(it.left / FADE_S, 0.01, 1.0))
	it.view.position = it.at
