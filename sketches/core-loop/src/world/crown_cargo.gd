extends Node3D

const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Parts := preload("res://src/world/crown_parts.gd")

class Load:
	var at: Vector3
	var velocity: Vector3
	var struck := {}
	var view: Node3D
	var radius: float
	var left := 4.0

var _world
var _draw := false
var _bell_view: Node3D
var _needles: Array[Node3D] = []
var _swing := 0.0
var _rolling: Array[Load] = []
var _meters := 0
var _kites := 0
var _house: Vector3
var _lamp: Node3D


static func owns(row: Dictionary) -> bool:
	return row.get("family") in ["storm_kite", "meter_cabinet", "freight_bale", "freight_barrel"]


func build(destructible_rows: Array, pieces, world, draw: bool) -> void:
	_world = world
	_draw = draw
	for source in destructible_rows:
		if not owns(source):
			continue
		var row: Dictionary = source.duplicate()
		row.at = world.terrain.drop_point(source.at[0], source.at[2], source.size[1] * 0.5)
		match row.family:
			"storm_kite":
				_kites += 1
				row.on_break = _cut
			"meter_cabinet":
				_meters += 1
				row.on_break = _silence
				if row.has("house"):
					_house = world.terrain.drop_point(row["house"][0], row["house"][1], 0)
					_shelter()
			_:
				row.on_break = _roll.bind(row.family, row.size[1] * 0.5, deg_to_rad(row.yaw_deg))
		if draw:
			if row.family.begins_with("freight_"):
				row.visual = Parts.centred(row.family, row.size[1] * 0.5)
			else:
				Parts.dress(row)
				if row.family == "meter_cabinet":
					_needles.append(row.visual.find_child("Needle", true, false))
		pieces.add_piece(row)
	world.ctx.events.world_fact.connect(_bell)


func meter_silenced() -> bool:
	return _meters == 0


func _silence(_id: String, _at: Vector3) -> void:
	_meters -= 1
	if _lamp != null and meter_silenced():
		_lamp.visible = false


func _bell(fact: String, _at: Vector3) -> void:
	if fact == "lightning_mark_landed" and not meter_silenced() and _draw:
		_swing = 0.8
		var audio = _world.ctx.root.audio()
		if is_instance_valid(audio):
			audio.play_at("meter_bell", _house + Vector3.UP * 6, 4.0, 0.8, "SFX", "bay_bell_ring")


func _cut(_id: String, _at: Vector3) -> void:
	_kites -= 1
	if _kites == 0:
		var field = _world.strike_field()
		if field != null:
			field.carry.free_kites()


func _roll(_id: String, at: Vector3, family: String, radius: float, yaw: float) -> void:
	var bale := Load.new()
	bale.at = at
	bale.radius = radius
	# Fire the load out in front of the roller. Gravity then draws it
	# towards the trough rather than letting it coast along the bank.
	var speed: float = _world.ctx.player.planar_velocity().length()
	bale.velocity = Vector3.BACK * maxf(18.0, speed * 1.15)
	if _draw:
		bale.view = Parts.centred(family, radius)
		bale.view.rotation.y = yaw
		add_child(bale.view)
		bale.view.position = at
	_rolling.append(bale)


func step(delta: float) -> void:
	if _swing > 0.0:
		_swing = maxf(_swing - delta, 0.0)
		_bell_view.rotation.x = sin(_swing * TAU * 2.5) * _swing
		for needle in _needles:
			needle.rotation.z = -2.0 * _swing
	for i in range(_rolling.size() - 1, -1, -1):
		var bale := _rolling[i]
		var ground = _world.terrain
		var start := bale.at
		var slope := Vector3(ground.height(start.x - 0.5, start.z) - ground.height(start.x + 0.5, start.z),
			0, ground.height(start.x, start.z - 0.5) - ground.height(start.x, start.z + 0.5))
		bale.velocity += slope * _world.ctx.tuning.f("gravity") * delta
		var to := start + bale.velocity * delta
		to.y = ground.height(to.x, to.z) + bale.radius
		bale.at = to
		var push := bale.velocity.normalized()
		HazardHits.strike(get_tree(), func(feet: Vector3) -> bool:
			var point := feet + Vector3.UP
			return point.distance_squared_to(Geometry3D.get_closest_point_to_segment(point, start, to)) <= pow(1.0 + bale.radius, 2),
			"freight", 110.0, 22.0, bale.struck, func(_feet): return push)
		if bale.view != null:
			bale.view.position = to
			bale.view.rotate(Vector3.UP.cross(push), start.distance_to(to) / bale.radius)
		bale.left -= delta
		if bale.left <= 0.0 or absf(start.y - to.y) > 4.0:
			if bale.view != null:
				bale.view.queue_free()
			_rolling.remove_at(i)


func _shelter() -> void:
	var shed := StaticBody3D.new()
	add_child(shed)
	# Face the open long side down the terrace. Sink the planked threshold
	# flush with the canvas and leave a clear roll-in under the bell.
	shed.position = _house - Vector3.UP * 0.22
	shed.rotation.y = PI
	for side in [-1, 1]:
		_wall(shed, Vector3(side * 6.35, 3.2, 0), Vector3(0.44, 6.4, 7.4))
		_wall(shed, Vector3(0, 7.85, side * 1.9), Vector3(14, 0.36, 5.1), side * 0.7)
	_wall(shed, Vector3(0, 3.2, -3.45), Vector3(12.4, 6.4, 0.44))
	if _draw:
		var house := Parts.model("meter_house")
		shed.add_child(house)
		_lamp = house.find_child("Lamp", true, false)
		_bell_view = house.find_child("Bell", true, false)


func _wall(shed: StaticBody3D, at: Vector3, size: Vector3, pitch := 0.0) -> void:
	var wall := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	wall.shape = box
	wall.position = at
	wall.rotation.x = pitch
	shed.add_child(wall)
