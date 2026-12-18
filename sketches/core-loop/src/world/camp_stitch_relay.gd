extends "res://src/world/camp_mail_meshes.gd"

const Play := preload("res://src/world/camp_play_meshes.gd")
const PALM := Vector3(-0.17, -0.08, 0.67)
const LOB := 0.44
const PASS := 0.54
const PICKUP := 4.1
const RELEASE := 5.6
const YARD := 11.0
const SHOW := 4.2
enum Phase { READY, CARRY, THROW, STITCH, RESTOCK }

var _phase := Phase.READY
var _started := 0.0
var _launch: Transform3D
var _courier: Node3D
var _bundle: MeshInstance3D
var _tailor: Node3D
var _tail: MeshInstance3D
var _arm: MeshInstance3D
var _pennant: MeshInstance3D
var _line: MeshInstance3D
var _line_home: Transform3D
var _hoisted := -INF
var _glints: MultiMesh
var _axes := Layout.ridge().basis


func set_up(parent: Node3D, courier: Node3D, cargo: MeshInstance3D, tailor: Node3D) -> void:
	_courier = courier
	_bundle = cargo
	_bundle.mesh = _sewing_kit()
	_tailor = tailor
	_glints = Play.new().sparks(parent, "GoldThread", 12, Play.GOLD)
	_make_line(parent)
	_pennant = resident(parent, "PawPennant", _banner())
	_begin()
	_oval(Vector3(-0.06, 0, 0.27), Vector3(0.19, 0.22, 0.46), BLUE)
	_oval(PALM, Vector3.ONE * 0.23, LEATHER)
	_turned(PALM, Basis(Vector3.RIGHT, PI / 2), [[-0.32, 0.2, BRASS], [-0.21, 0.19, CREAM]], 8)
	_arm = resident(tailor, "StitchArm", _finish())
	_arm.position = Vector3(-0.49, 0.89, 0.05)
	_begin()
	var russet := Color("dc552c")
	_turned(Vector3.ZERO, Basis.IDENTITY, [[0, 0.17, LEATHER], [0.49, 0.34, russet], [0.77, 0.41, LEATHER],
		[1.05, 0.42, russet], [1.35, 0.36, LEATHER], [1.56, 0.3, russet], [1.94, 0, CREAM]], 9)
	_tail = resident(tailor, "RingTail", _finish())
	_tail.position = Vector3(0, 0.47, -0.33)


func step(clock: float, visitor: Vector3) -> void:
	var distance := visitor.distance_to(_courier.position)
	var yard := visitor.distance_to(_tailor.position)
	if not visitor.is_finite() or clock < _started:
		_hoisted = -INF
		_phase = Phase.READY
		_started = 0.0
	elif _phase == Phase.READY and distance <= PICKUP and yard > YARD and absf(visitor.y - _courier.position.y) < 2.6:
		_launch = _bundle.transform
		_phase = Phase.CARRY
		_started = clock
	var age := clock - _started
	var sidecar: Transform3D
	if _phase == Phase.CARRY:
		sidecar = Transform3D(_axes, visitor - _axes.x * 1.59 + Vector3.UP * (0.94 + 0.13 * sin(clock * 7.2)))
	if _phase == Phase.CARRY and age >= LOB:
		if yard <= YARD and absf(visitor.y - _tailor.position.y) < 3.7:
			_launch = sidecar
			_phase = Phase.THROW
			_started = clock
			age = 0.0
		elif age >= 24.0 or yard > 68.0:
			_phase = Phase.RESTOCK
	if _phase == Phase.THROW and age >= PASS:
		_phase = Phase.STITCH
		_started += PASS
		_hoisted = _started
		age = clock - _started
	if _phase == Phase.STITCH and age >= SHOW:
		_phase = Phase.RESTOCK
	if _phase == Phase.RESTOCK and distance > RELEASE:
		_phase = Phase.READY
	if _line.visible != is_finite(_hoisted):
		_line.visible = is_finite(_hoisted)
	if _line.visible:
		var lift := smoothstep(0.04, 0.86, clock - _hoisted)
		var pose := _line_home.rotated_local(Vector3.RIGHT, 0.12 * sin(clock * 3.3))
		pose.origin.y = 3.2 + 3.4 * lift
		_line.transform = pose.scaled_local(Vector3(1, 0.08 + 0.92 * lift, 1))
	_bundle.visible = _phase != Phase.STITCH and _phase != Phase.RESTOCK
	_pennant.visible = _phase == Phase.STITCH
	_glints.visible_instance_count = 0
	var reach := smoothstep(0.0, PASS, age) if _phase == Phase.THROW else 0.0
	_tail.rotation = Vector3(-0.68 + 0.17 * sin(clock * 3.8), 0, 0.84 + 0.55 * sin(clock * 2.9))
	_arm.rotation = Vector3(-0.86 * reach, -0.56, 0.11 * sin(clock * 4.4))
	match _phase:
		Phase.CARRY:
			var toss := clampf(age / LOB, 0.0, 1.0)
			_courier.rotation.x -= 0.53 * sin(PI * toss)
			_fly(sidecar.rotated_local(Vector3.BACK, 0.16 * sin(clock * 6.1)), toss, 1.63)
		Phase.THROW:
			_fly(Transform3D(_axes, _palm()), age / PASS, 2.31)
		Phase.STITCH:
			_unfurl(age)


func _palm() -> Vector3:
	return _tailor.transform * (_arm.transform * PALM)


func _fly(end: Transform3D, progress: float, height: float) -> void:
	_bundle.transform = _launch.interpolate_with(end, progress).translated(Vector3.UP * (height * sin(PI * progress)))
	if progress >= 1.0:
		return
	_glints.visible_instance_count = _glints.instance_count
	for index in _glints.instance_count:
		var turn := maxf(progress - (index + 1) * 0.035, 0.0)
		var point := _launch.origin.lerp(end.origin, turn) + Vector3.UP * (height * sin(PI * turn))
		var size := maxf(0.001, (0.22 - 0.016 * index) * sin(PI * turn))
		_glints.set_instance_transform(index, Transform3D(_axes.scaled(Vector3.ONE * size), point))


func _unfurl(age: float) -> void:
	var tug := sin(PI * smoothstep(0.0, 0.32, age))
	var cheer := sin(PI * smoothstep(0.28, 0.98, age))
	var wave := sin(age * 8.4)
	var spread := smoothstep(0.14, 0.68, age) * (1.0 - smoothstep(SHOW - 0.55, SHOW, age))
	_arm.rotation = Vector3(-0.86 + 1.22 * tug - 0.41 * cheer, -0.56 - 0.34 * spread, -0.35 * wave * spread)
	_tail.rotation.z += 0.67 * cheer
	_tailor.position.y += 0.52 * cheer
	_tailor.rotate_object_local(Vector3.BACK, 0.23 * tug - 0.18 * cheer)
	var pole := Layout.place(_palm(), -0.48 + 0.27 * wave).rotated_local(Vector3.BACK, -0.08 + 0.15 * cos(6.4 * age))
	_pennant.transform = pole.scaled_local(Vector3(maxf(0.04, spread + 0.16 * cheer), maxf(0.02, spread), 1))
	if age > 1.41:
		return
	_glints.visible_instance_count = _glints.instance_count
	for index in _glints.instance_count:
		var turn := clampf((age - 0.027 * index) / 1.08, 0.0, 1.0)
		var angle := TAU * index * 0.382
		var offset := Vector3(cos(angle) * 2.13, 1.8 + sin(angle) * 1.56, 0.37 * sin(angle * 2.0))
		var point := pole.origin + pole.basis * offset * turn + Vector3.UP * sin(PI * turn)
		_glints.set_instance_transform(index, Layout.place(point, -0.48).scaled_local(Vector3.ONE * maxf(0.001, 0.27 * sin(PI * turn))))


func _sewing_kit() -> ArrayMesh:
	_begin()
	var box := Basis(Vector3.UP, PI / 4) * Basis.from_scale(Vector3(1.32, 1, 1.32))
	_turned(Vector3.ZERO, box, [[-0.4, 0, INK], [-0.4, 0.55, Play.BERRY], [0.19, 0.55, POPPY],
		[0.2, 0.6, BRASS], [0.35, 0.6, Play.BERRY], [0.35, 0, POPPY]], 4)
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(0.2 * side, 0.45, 0), Vector3(0.28, 0.15, 0.15), BRASS, 7, 0.48 * side)
		var face := Vector3(0, 0, 0.57 * side)
		_oval(face, Vector3(0.37, 0.35, 0.055), CREAM, 9)
		_paw(face * 1.11, Basis(Vector3.RIGHT, PI * 0.5 * side).scaled(Vector3.ONE * 0.52))
		for feather in 3:
			var tip := Vector3(side * (0.71 + 0.11 * feather), -0.16 + 0.22 * feather, 0)
			_oval(tip, Vector3(0.33 + 0.11 * feather, 0.126, 0.09), CREAM if feather else BRASS, 6, side * (0.15 + 0.19 * feather))
	return _finish()


func _banner() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.36, 0.066, LEATHER], [1.95, 0.06, BRASS], [2.07, 0.14, LIGHT], [2.26, 0, BRASS]], 7)
	for layer in 2:
		var top := Vector3(0, 1.93 - layer * 0.11, layer * 0.022)
		var low := Vector3(0, 0.38 + layer * 0.11, top.z)
		var tip := Vector3(-2.47 + layer * 0.2, 1.11, top.z)
		var edge := Vector3.LEFT * (1.69 - layer * 0.07)
		var tint := Play.BERRY if layer else BRASS
		_panel(low, top, top + edge, low + edge, tint, tint)
		_panel(low + edge, top + edge, tip, tip, tint, tint)
	_oval(Vector3(-0.96, 1.15, 0.05), Vector3(0.63, 0.6, 0.05), CREAM, 11)
	_paw(Vector3(-0.96, 1.15, 0.108), Basis(Vector3.RIGHT, PI / 2))
	for index in 5:
		_oval(Vector3(-0.31 - 0.31 * index, 0.44, 0.045), Vector3(0.092, 0.035, 0.025), CREAM, 5)
	return _finish()


func _make_line(parent: Node3D) -> void:
	var half := 10.8
	_begin()
	for side: float in [-1.0, 1.0]:
		_turned(Vector3.RIGHT * side * half, Basis.IDENTITY, [[-0.3, 0.17, LEATHER], [6.4, 0.1, HEMP],
			[6.6, 0.17, BRASS], [6.9, 0.23, LIGHT], [7.15, 0, BRASS]], 8)
	var posts := resident(parent, "YardMasts", _finish())
	posts.transform = Layout.ridge().translated_local(Vector3(-0.7, 0, -20.6))
	_begin()
	var a := Vector3.LEFT * half
	for index in 13:
		var u := (index + 1) / 13.0
		var b := Vector3(half * 2.0 * u - half, -2.0 * u * (1.0 - u), 0)
		var hem := Vector3.UP * 0.075
		_panel(a, b, b + hem, a + hem, LEATHER, BRASS)
		var centre := a.lerp(b, 0.5)
		var tip := centre + Vector3(0, -1.32, 0.16)
		var tint: Color = [Play.BERRY, ENAMEL, POPPY, BLUE][index % 4]
		_panel(a, b, tip, tip, CREAM, BRASS)
		var front := Vector3.BACK * 0.025
		var edge := (b - a) * 0.41
		_panel(centre - edge + front, centre + edge + front, tip + front + hem * 3, tip + front + hem * 3, tint, tint)
		if index % 2 == 0:
			var patch := centre + Vector3(0, -0.4, 0.09)
			_oval(patch, Vector3(0.32, 0.31, 0.04), CREAM)
			_paw(patch + Vector3.BACK * 0.05, Basis(Vector3.RIGHT, PI / 2).scaled(Vector3.ONE * 0.49))
		a = b
	_line = resident(parent, "StitchedLine", _finish())
	_line_home = posts.transform
	_line.transform = _line_home
	_line.visible = false
