extends Node3D

signal struck(part: String, broken: bool)

const View := preload("res://src/boss/brindle_view.gd")
const Load := preload("res://src/boss/crane_load.gd")
const Palette := preload("res://src/core/palette.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const QUOTAS := [0, 4, 4, 4]
var loads: Array[Load] = []
var vents: Array[Node3D] = []
var opened := 0
var hits := 0
var reminders := 0
var _burst: Callable
var _idle := 0.0
var _audio
var _mouth: MeshInstance3D
var _cases: Array[Node3D] = []


func build(arena, ship, ctx, burst: Callable) -> void:
	_burst = burst
	name = "RiverWorks"
	arena.add_child(self)
	var presentation = ctx.root.get("presentation")
	_audio = presentation.audio if presentation != null else null
	for i in 2:
		var bundle := Load.new()
		add_child(bundle)
		bundle.build(ctx.events)
		loads.append(bundle)
	for degrees in arena.VENT_ANGLES:
		var vent := MeshInstance3D.new()
		vent.name = "Quench"
		var wheel := TorusMesh.new()
		wheel.outer_radius = 2.5
		wheel.inner_radius = 1.8
		vent.mesh = wheel
		vent.material_override = Palette.unshaded(Palette.ARC)
		add_child(vent)
		vent.global_position = arena.point_at(deg_to_rad(degrees), arena.VENT_R, 2.5)
		vent.rotation = Vector3(PI / 2.0, -deg_to_rad(degrees), 0.0)
		vents.append(vent)
	_mouth = MeshInstance3D.new()
	_mouth.name = "FurnaceThroat"
	var lip := TorusMesh.new()
	lip.inner_radius = 1.95
	lip.outer_radius = 2.6
	_mouth.mesh = lip
	_mouth.material_override = Palette.unshaded(Palette.HAZARD)
	ship.add_child(_mouth)
	_mouth.position = Vector3(0.0, 7.0, -3.5)
	var sight := View.new()
	add_child(sight)
	sight.bind(arena, ctx.player, ship)


func enter(phase: int) -> void:
	hits = 0
	if phase <= 2:
		opened = 0
	_idle = 0.0
	for vent in vents:
		vent.visible = phase == 2
	for bundle in loads:
		bundle.retire()
	if _mouth != null:
		_mouth.visible = phase <= 2


func score(phase: int, at: Vector3, part := "cockpit") -> void:
	hits += 1
	_burst.call(self, "brass_spark", at, 24)
	_idle = 0.0
	if _audio != null:
		_audio.play_at("slammed", at, -2.0, 0.78, "SFX", "smash_crack")
	struck.emit(part, hits >= QUOTAS[phase])


func mouth() -> Vector3:
	return _mouth.global_position


func lift(i: int, ball: Vector3, run) -> void:
	var amount := clampi(roundi(run.mass * Rules.STEAL_SHARE), Rules.STEAL_MIN, Rules.STEAL_MAX)
	var stolen: int = run.lose_scrap(mini(amount, int(run.mass)), ball, "crane")
	loads[i].lift(ball, stolen)


func open_vent(ball: Vector3, speed: float) -> bool:
	if speed < 4.0:
		return false
	for i in vents.size():
		var at := vents[i].global_position
		if vents[i].visible and ball.distance_squared_to(at) <= 18.0:
			opened |= 1 << i
			vents[i].hide()
			if _burst.is_valid():
				_burst.call(self, "steam_puff", at, 20)
			return true
	return false


func cooled(point: Vector3) -> bool:
	var p := to_local(point)
	var index := (0 if p.z >= 0.0 else 3) if p.x >= 0.0 else (1 if p.z >= 0.0 else 2)
	return (opened & (1 << index)) != 0


func nearest(ball: Vector3, phase: int) -> Node3D:
	var target: Node3D
	for node in loads if phase == 1 else vents:
		if not node.visible or (phase == 1 and node.is_dead()):
			continue
		if target == null or node.global_position.distance_squared_to(ball) < target.global_position.distance_squared_to(ball):
			target = node
	return target


func nudge(dt: float, target: Node3D) -> void:
	_idle += dt
	if _idle < 20.0 or not is_instance_valid(target):
		return
	_idle = 0.0
	reminders += 1
	if _audio != null:
		_audio.play_at("slammed", target.global_position, -3.0, 1.1, "SFX", "womp")
	_burst.call(self, "steam_puff", target.global_position, 14)
	if target is Load:
		target.rattle()
	elif target in vents:
		target.create_tween().tween_property(target, "rotation:z", PI * 0.5, 0.5).as_relative()


func fit_scooter(scooter: Node3D) -> void:
	for i in loads.size():
		if loads[i].stolen == 0:
			continue
		var cache := MeshInstance3D.new()
		cache.name = "SalvageCase%d" % i
		var drum := CylinderMesh.new()
		drum.top_radius = 0.76
		drum.bottom_radius = 0.66
		drum.height = 2.2
		cache.mesh = drum
		cache.material_override = Palette.solid(Palette.BRASS)
		cache.position = Vector3(-1.55 if i == 0 else 1.55, 0.45, 0.48)
		cache.rotation.x = PI * 0.5
		scooter.add_child(cache)
		_cases.append(cache)


func shed_case(at: Vector3) -> bool:
	if _cases.is_empty():
		return false
	var cache: Node3D = _cases.pop_back()
	_burst.call(self, "brass_spark", at, 20)
	cache.reparent(self)
	var tween := cache.create_tween()
	tween.tween_property(cache, "global_position", at + Vector3.UP * 3.0, 0.25)
	tween.tween_property(cache, "scale", Vector3.ONE * 0.01, 0.34)
	tween.tween_callback(cache.queue_free)
	if _audio != null:
		_audio.play_at("slammed", at, -2.0, 1.12, "SFX", "smash_crack")
	return true
