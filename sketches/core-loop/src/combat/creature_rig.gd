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
var _bank: float
var _roll := 0.0
var _dive := 0.0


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
		_pair = Forge.cluster(parent, fitting.style, 2, fitting.get("light", Paint.ICE))
		_bank = fitting.get("bank", 0.0)
		if _bank > 0.0:
			var yoke := Forge.cluster(_pair, "FlightYoke", 1, Paint.COPPER)
			yoke.place(0, Transform3D(Basis.from_scale(Vector3.ONE * _size), Vector3(0.0, _hinge.y, _hinge.z)))
	reset()


func reset() -> void:
	_clock = 0.0
	_roll = 0.0
	_dive = 0.0
	if _stride != null:
		_stride.reset()
	if _pair != null:
		_pair.transform = Transform3D.IDENTITY
		_spread(0.0, 0.0, 0.0)


func step(delta: float, travel: Vector3, charge: float, strike_age: float, amount: float) -> void:
	_clock += delta * amount
	if _stride != null:
		_stride.advance(delta, travel, _stride.shoes.global_transform, amount)
	if _pair != null:
		var strike := 0.0
		if strike_age >= 0.0:
			strike = (1.0 - smoothstep(0.0, 0.34, strike_age)) * cos(21.0 * strike_age)
		if _bank > 0.0:
			_fly(delta, travel, charge, strike_age, amount)
		_spread(smoothstep(0.0, 1.0, charge), strike, amount)


func _fly(delta: float, travel: Vector3, charge: float, strike_age: float, amount: float) -> void:
	var speed := travel / maxf(delta, 0.0001)
	var right := _pair.get_parent_node_3d().global_basis.x.normalized()
	var turn := clampf(speed.dot(right) / 5.0, -1.0, 1.0)
	var plunge := maxf(smoothstep(0.32, 0.96, charge), smoothstep(0.0, 9.0, -speed.y))
	if strike_age >= 0.0:
		plunge = maxf(plunge, 1.0 - smoothstep(0.12, 0.47, strike_age))
	var follow := 1.0 - exp(-13.0 * delta) if amount > 0.0 else 1.0
	_roll = lerpf(_roll, -_bank * turn * amount, follow)
	_dive = lerpf(_dive, plunge * amount, follow)
	var bank := _roll + _bank * 0.38 * sin(_clock * 3.1) * (1.0 - _dive) * amount
	var nose := Basis(Vector3.BACK, bank) * Basis(Vector3.RIGHT, _dive * 0.64)
	var hub := Vector3(0.0, _hinge.y, _hinge.z)
	_pair.transform = Transform3D(nose, hub - nose * hub + Vector3(0.0, -0.15, 0.24) * _dive)


func _spread(charge: float, strike: float, amount: float) -> void:
	var beat := sin(_clock * (8.0 if _flutter > 0.1 else 3.3))
	var tension := charge + strike * amount
	var angle := _open + _sweep * tension * (0.32 + 0.68 * amount) + beat * _flutter * (1.0 - charge) * amount
	var hinge := _hinge + Vector3(0.0, -0.12 * tension + 0.12 * strike, -0.06 * tension) * _size * amount
	if _stride != null:
		_pair.position = _stride.weight
	var fold := Basis(Vector3.BACK, angle).scaled(Vector3.ONE * _size)
	for index in 2:
		var side := 1 - index * 2
		var mirror := Basis(Vector3.UP, PI * index)
		var wing := mirror * fold
		if _bank > 0.0:
			var lag := cos(_clock * 8.0) * _flutter * 0.48 * (1.0 - charge) * amount
			wing = Basis(Vector3.UP, side * (0.52 * _dive + 0.19 * amount)) * Basis(Vector3.BACK, lag) * wing
		_pair.place(index, Transform3D(wing, Vector3(hinge.x * side, hinge.y, hinge.z)))
