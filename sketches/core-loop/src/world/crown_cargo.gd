extends Node3D

const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Parts := preload("res://src/world/crown_parts.gd")

class Load:
	var at: Vector3
	var velocity: Vector3
	var struck := {}
	var view: Node3D
	var radius: float
	var left := 4.0

var _glass: Array[Decal] = []
var _next := 0
var _world
var _draw := false
var _bell_view: Node3D
var _wire_start: Vector3
var _wire_span: Vector3
var _bead: MeshInstance3D
var _announced := false
var _needles: Array[Node3D] = []
var _swing := 0.0
var _rolling: Array[Load] = []
var _meters := 0
var _kites := 0
var _lines := {}
var _wind := 0.0
var _pulse := 1.0
var _house: Vector3
var _lamp: Node3D


static func owns(row: Dictionary) -> bool:
	return row.get("family") in ["storm_kite", "meter_cabinet", "freight_bale", "freight_barrel"]


func build(destructible_rows: Array, pieces, world, draw: bool) -> void:
	_world = world
	_draw = draw
	if draw:
		var texture := load("res://assets/park/crown_glass.svg") as Texture2D
		for i in 12:
			var scar := Decal.new()
			scar.texture_albedo = texture
			scar.normal_fade = 0.85
			scar.size = Vector3(9, 0.85, 9)
			scar.hide()
			add_child(scar)
			_glass.append(scar)
	for source in destructible_rows:
		if not owns(source):
			continue
		var row: Dictionary = source.duplicate()
		row.at = world.terrain.drop_point(source.at[0], source.at[2], source.size[1] * 0.5)
		match row.family:
			"storm_kite":
				if draw:
					_fly(row.id, row.at, _kites)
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
					ClearViewProps.mark(row.visual)
					ClearViewProps.mark(row.remains)
					_needles.append(row.visual.find_child("Needle", true, false))
		pieces.add_piece(row)
	world.ctx.events.world_fact.connect(_bell)


func meter_silenced() -> bool:
	return _meters == 0


func _silence(_id: String, _at: Vector3) -> void:
	_meters -= 1
	if _lamp != null and meter_silenced():
		_lamp.visible = false


func _bell(fact: String, at: Vector3) -> void:
	if fact != "lightning_mark_landed" or not _draw:
		return
	_pulse = 0.0
	_ring()
	# The same signal carries aerial discharges, which leave no mark.
	var ground = _world.terrain
	var mark := Vector2(at.x, at.z)
	if mark.distance_to(ground.map().beacon) > ground.map().reach_m:
		return
	var floor_at: Vector3 = ground.drop_point(at.x, at.z, 0.0)
	if absf(at.y - floor_at.y) > 2.0:
		return
	for old in _glass:
		if old.visible and old.position.distance_squared_to(floor_at) < 4.0:
			return
	var glass := _glass[_next]
	_next = (_next + 1) % _glass.size()
	glass.position = floor_at
	glass.rotation.y = mark.angle()
	glass.show()


func _ring() -> void:
	if meter_silenced() or _bell_view == null:
		return
	_swing = 0.8
	var audio = _world.ctx.root.audio()
	if is_instance_valid(audio):
		audio.play_at("meter_bell", _bell_view.global_position, 4.0, 0.8, "SFX", "bay_bell_ring")


func _bell_wire(end: Vector3) -> void:
	_wire_start = _world.terrain.drop_point(4, 69, 0.18)
	_wire_span = end - _wire_start
	var wire := _strand("BellWire", 0.16, _wire_span.length(), Color("ffb848"))
	wire.position = _wire_start + _wire_span * 0.5
	_bead = _strand("BellPulse", 0.64, 4.0, Color("9affff"))
	_bead.hide()


func _strand(label: String, width: float, length_m: float, tint: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	var line := BoxMesh.new()
	line.size = Vector3(width, width, length_m)
	line.material = ClearViewProps.material(Palette.unshaded(tint))
	view.mesh = line
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.basis = Basis.looking_at(_wire_span)
	add_child(view)
	return view


# The ferrules stay on the raft. Four sails ride the same wind into the
# Yard, and each strike runs down the lines to show what is taking it.
func _fly(id: String, foot: Vector3, index: int) -> void:
	var anchor := Node3D.new()
	add_child(anchor)
	anchor.position = foot
	var reach := Vector3(222 - index * 30, 37 + index * 6, -17 + index * 7)
	var sail := Parts.model("storm_kite")
	anchor.add_child(sail)
	sail.scale = Vector3.ONE * 2.1
	sail.rotation_degrees = Vector3(-66, 14, 0)
	sail.position = reach
	var cord := MeshInstance3D.new()
	var line := BoxMesh.new()
	line.size = Vector3(0.14, 0.14, reach.length())
	var hemp := Palette.solid(Color(0.68, 0.65, 0.58))
	hemp.albedo_texture = Palette.painted_texture()
	hemp.uv1_triplanar = true
	hemp.uv1_scale = Vector3.ONE / 1.2
	hemp.roughness = 0.96
	hemp.metallic = 0.0
	line.material = hemp
	cord.mesh = line
	cord.position = reach * 0.5
	cord.basis = Basis.looking_at(reach)
	anchor.add_child(cord)
	var spark := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.68, 0.68, 8.0)
	mesh.material = Palette.unshaded(Color("8cffff"))
	spark.mesh = mesh
	spark.basis = cord.basis
	spark.visible = false
	anchor.add_child(spark)
	_lines[id] = {"anchor": anchor, "sail": sail, "spark": spark, "reach": reach, "phase": index * 0.7}


func _cut(id: String, _at: Vector3) -> void:
	if _lines.has(id):
		_lines[id].anchor.queue_free()
		_lines.erase(id)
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
	# The load lies across its way, so it leaves at a right angle to its axle.
	bale.velocity = Vector3.RIGHT.rotated(Vector3.UP, yaw - PI) * maxf(18.0, speed * 1.15)
	if _draw:
		bale.view = Parts.centred(family, radius)
		bale.view.rotation.y = yaw
		add_child(bale.view)
		bale.view.position = at
	_rolling.append(bale)


# How far a kite's line and the kite itself lean over in the wind. With "Less motion" they stand still.
static func kite_rolls(phase: float) -> Vector2:
	return Vector2.ZERO if MotionPrefs.reduced_motion else Vector2(0.022 * sin(phase), 0.24 * sin(phase + 0.8))


func step(delta: float) -> void:
	_wind += delta
	_pulse = minf(1.0, _pulse + delta)
	for rig in _lines.values():
		var rolls := kite_rolls(_wind * 1.9 + rig.phase)
		rig.anchor.rotation.z = rolls.x
		rig.sail.rotation.z = rolls.y
		rig.spark.visible = _pulse < 1.0
		rig.spark.position = rig.reach * (1.0 - _pulse)
	# A charged landing can skip every nearby lightning mark.
	if _bead != null and not _announced and _world.ctx.player.shown_position().distance_squared_to(_wire_start) < 24.0 * 24.0:
		_announced = true
		if _swing == 0.0:
			_ring()
	if _swing > 0.0:
		_swing = maxf(_swing - delta, 0.0)
		_bead.visible = _swing > 0.0 and not meter_silenced()
		_bead.position = _wire_start + _wire_span * (1.0 - _swing / 0.8)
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
	# Seat the planked floor on the slope in both directions. The shell
	# and all five solid panels share this frame, with the door downhill.
	var terrain = _world.terrain
	var x := _house.x
	var z := _house.z
	var across := Vector3(14, terrain.height(x + 7, z) - terrain.height(x - 7, z), 0)
	var along := Vector3(0, terrain.height(x, z + 4) - terrain.height(x, z - 4), 8)
	var up := along.cross(across).normalized()
	shed.name = "MeterHouse"
	shed.position = _house - up * 0.12
	shed.basis = Basis.looking_at(along, up)
	for side in [-1, 1]:
		_wall(shed, Vector3(side * 6.35, 3.2, 0), Vector3(0.44, 6.4, 7.4))
		_wall(shed, Vector3(0, 7.85, side * 1.9), Vector3(14, 0.36, 5.1), side * 0.7)
	_wall(shed, Vector3(0, 3.2, -3.45), Vector3(12.4, 6.4, 0.44))
	if _draw:
		var house := Parts.model("meter_house")
		shed.add_child(house)
		ClearViewProps.mark(house)
		_lamp = house.find_child("Lamp", true, false)
		_bell_view = house.find_child("Bell", true, false)
		_bell_wire(shed.transform * _bell_view.position)


func _wall(shed: StaticBody3D, at: Vector3, size: Vector3, pitch := 0.0) -> void:
	var wall := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	wall.shape = box
	wall.position = at
	wall.rotation.x = pitch
	shed.add_child(wall)
