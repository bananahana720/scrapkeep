extends Node3D

const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const BRASS := Color("ffae36")
const IRON := Color("203044")
const SEAM := Color("fff0c2")
const RED := Color("c63d24")

class Load:
	var at: Vector3
	var velocity: Vector3
	var struck := {}
	var view: Node3D
	var left := 4.0

var _world
var _draw := false
var _box: Callable
var _rolling: Array[Load] = []
var _meters := 0
var _kites := 0
var _house: Vector3
var _lamp: Node3D


static func owns(row: Dictionary) -> bool:
	return row.get("family") in ["storm_kite", "meter_cabinet", "freight_bale", "freight_barrel"]


func build(destructible_rows: Array, pieces, world, draw: bool, box: Callable) -> void:
	_world = world
	_draw = draw
	_box = box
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
					if draw:
						_shelter()
			_:
				row.on_break = _roll.bind(row.family)
		if draw:
			row.visual = _model(row.family)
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
		var audio = _world.ctx.root.audio()
		if is_instance_valid(audio):
			audio.play_at("meter_bell", _house + Vector3.UP * 6, 4.0, 0.8, "SFX", "bay_bell_ring")


func _cut(_id: String, _at: Vector3) -> void:
	_kites -= 1
	if _kites == 0:
		var field = _world.strike_field()
		if field != null:
			field.carry.free_kites()


func _roll(_id: String, at: Vector3, family: String) -> void:
	var bale := Load.new()
	bale.at = at
	# Fire the load out in front of the roller. Gravity then draws it
	# towards the trough rather than letting it coast along the bank.
	var speed: float = _world.ctx.player.planar_velocity().length()
	bale.velocity = Vector3.BACK * maxf(18.0, speed * 1.15)
	if _draw:
		bale.view = _model(family)
		add_child(bale.view)
		bale.view.position = at
	_rolling.append(bale)


func step(delta: float) -> void:
	for i in range(_rolling.size() - 1, -1, -1):
		var bale := _rolling[i]
		var ground = _world.terrain
		var start := bale.at
		var slope := Vector3(ground.height(start.x - 0.5, start.z) - ground.height(start.x + 0.5, start.z),
			0, ground.height(start.x, start.z - 0.5) - ground.height(start.x, start.z + 0.5))
		bale.velocity += slope * _world.ctx.tuning.f("gravity") * delta
		var to := start + bale.velocity * delta
		to.y = ground.height(to.x, to.z) + 1.5
		bale.at = to
		var push := bale.velocity.normalized()
		HazardHits.strike(get_tree(), func(feet: Vector3) -> bool:
			var point := feet + Vector3.UP
			return point.distance_squared_to(Geometry3D.get_closest_point_to_segment(point, start, to)) <= 6.25,
			"freight", 110.0, 22.0, bale.struck, func(_feet): return push)
		if bale.view != null:
			bale.view.position = to
			bale.view.rotate(Vector3.UP.cross(push), start.distance_to(to) / 1.5)
		bale.left -= delta
		if bale.left <= 0.0 or absf(start.y - to.y) > 4.0:
			if bale.view != null:
				bale.view.queue_free()
			_rolling.remove_at(i)


func _shelter() -> void:
	var shed := Node3D.new()
	shed.name = "crown_meter_house"
	add_child(shed)
	shed.position = _house
	for x in [-4.8, 4.8]:
		for z in [-3.8, 3.8]:
			_box.call(shed, Vector3(x, 4, z), Vector3(0.4, 11, 0.4), IRON)
	_box.call(shed, Vector3.UP * 9, Vector3(10, 0.6, 8), RED)
	_box.call(shed, Vector3.UP * 11, Vector3(0.48, 5.8, 0.48), IRON)
	_lamp = _box.call(shed, Vector3.UP * 13, Vector3(1.9, 2, 1.9), SEAM)
	_box.call(shed, Vector3.UP * 7.4, Vector3(1.6, 2.4, 1.6), BRASS)
	_box.call(shed, Vector3.UP * 6.1, Vector3(2.5, 0.5, 2.5), BRASS)


func _model(family: String) -> Node3D:
	var model := Node3D.new()
	model.name = "crown_" + family
	match family:
		"storm_kite":
			_box.call(model, Vector3.ZERO, Vector3(2, 3, 2), BRASS)
			_box.call(model, Vector3.UP * 6, Vector3(0.16, 12, 0.16), SEAM)
			var wing: Node3D = _box.call(model, Vector3.UP * 12, Vector3(4.2, 4.2, 0.28), RED)
			wing.rotation.z = PI / 4
			_box.call(model, Vector3.UP * 12, Vector3(6, 0.22, 0.38), SEAM)
			_box.call(model, Vector3.UP * 12, Vector3(0.22, 6, 0.38), BRASS)
		"meter_cabinet":
			_box.call(model, Vector3.ZERO, Vector3(2.2, 3, 2.2), IRON)
			_box.call(model, Vector3.UP * 0.64, Vector3(2.25, 1.0, 2.25), BRASS)
			_box.call(model, Vector3.UP * 0.6, Vector3(0.15, 0.8, 2.3), SEAM)
		"freight_barrel":
			var drum := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 1.5
			mesh.bottom_radius = 1.5
			mesh.height = 3.0
			var mat := StandardMaterial3D.new()
			mat.albedo_color = RED
			mesh.material = mat
			drum.mesh = mesh
			drum.rotation.z = PI / 2
			model.add_child(drum)
			_box.call(model, Vector3.ZERO, Vector3(3.1, 0.45, 0.45), BRASS)
		_:
			_box.call(model, Vector3.ZERO, Vector3.ONE * 3, Color("9f6841"))
			for x in [-0.88, 0.88]:
				_box.call(model, Vector3.RIGHT * x, Vector3(0.28, 3.06, 3.06), SEAM)
	return model
