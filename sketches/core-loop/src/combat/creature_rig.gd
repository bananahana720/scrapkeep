extends RefCounted

const Forge := preload("res://src/combat/creature_forge.gd")
const Paint := preload("res://src/core/palette.gd")

class Treads extends "res://src/combat/planted_stride.gd":
	var shoes: Forge.Assembly
	var size: float

	func _init(parent: Node3D, heel: Vector3, scale_factor: float) -> void:
		super([heel, heel * Vector3(-1, 1, 1)], scale_factor * 0.83, scale_factor * 0.29, Vector2(0.08, 0.07))
		size = scale_factor
		shoes = Forge.cluster(parent, "Treads", 2, Paint.SODIUM)

	func _place(index: int, point: Vector3, roll: float) -> void:
		var foot := Basis(Vector3.RIGHT, -0.32 * roll).scaled(Vector3.ONE * size)
		shoes.place(index, Transform3D(foot, point))


var _pair: Forge.Assembly
var _stride: Treads
var _hinge: Vector3
var _size: float
var _open: float
var _sweep: float
var _flutter: float
var _clock := 0.0


func _init(parent: Node3D, fitting: Dictionary, chassis: Node3D, half_height: float) -> void:
	if fitting.has("heel"):
		var heel: Vector2 = fitting.heel
		_stride = Treads.new(chassis, Vector3(heel.x, -half_height, heel.y), fitting.get("boot", 1.0))
	if fitting.has("style"):
		_hinge = fitting.hinge
		_size = fitting.get("size", 1.0)
		_open = fitting.get("open", 0.0)
		_sweep = fitting.get("sweep", -0.52)
		_flutter = fitting.get("flutter", 0.055)
		_pair = Forge.cluster(parent, fitting.style, 2, fitting.get("light", Paint.ARC))
	reset()


func reset() -> void:
	_clock = 0.0
	if _stride != null:
		_stride.reset()
	if _pair != null:
		_spread(0.0, 0.0, 0.0)


func step(delta: float, travel: Vector3, charge: float, strike_age: float, amount: float) -> void:
	_clock += delta * amount
	if _stride != null:
		_stride.advance(delta, travel, _stride.shoes.global_transform, amount)
	if _pair != null:
		var strike := 0.0
		if strike_age >= 0.0:
			strike = (1.0 - smoothstep(0.0, 0.34, strike_age)) * cos(21.0 * strike_age)
		_spread(smoothstep(0.0, 1.0, charge), strike, amount)


func _spread(charge: float, strike: float, amount: float) -> void:
	var beat := sin(_clock * (8.0 if _flutter > 0.1 else 3.3))
	var tension := charge + strike * amount
	var angle := _open + _sweep * tension * (0.32 + 0.68 * amount) + beat * _flutter * (1.0 - charge) * amount
	var hinge := _hinge + Vector3(0.0, -0.12 * tension + 0.12 * strike, -0.06 * tension) * _size * amount
	_pair.position = _stride.weight if _stride != null else Vector3.ZERO
	var fold := Basis(Vector3.BACK, angle).scaled(Vector3.ONE * _size)
	for index in 2:
		var mirror := Basis(Vector3.UP, PI * index)
		_pair.place(index, Transform3D(mirror * fold, Vector3(hinge.x * (1 - index * 2), hinge.y, hinge.z)))
