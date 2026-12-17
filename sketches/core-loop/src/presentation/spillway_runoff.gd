extends Node3D

const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const WaterView := preload("res://src/world/events/natural.gd").WaterView
const GLAZE := preload("res://assets/park/spillway_glaze.tres")
const RUNOFF := preload("res://assets/park/spillway_runoff.tres")

var _works
var _player
var _channels := {}
var _flowing := {}


# Every visit gets a fresh event family. The spill geometry and signals live
# with the stage, which can already have been built before this visit.
func bind(ctx, stage: int) -> void:
	var world = ctx.root.get("world")
	_player = ctx.player
	var next_works = world.contraptions.get(stage)
	if _works != next_works:
		if is_instance_valid(_works) and _works.has_signal("item_built") and _works.item_built.is_connected(_on_contraption_built):
			_works.item_built.disconnect(_on_contraption_built)
		_works = next_works
		if is_instance_valid(_works) and _works.has_signal("item_built") and not _works.item_built.is_connected(_on_contraption_built):
			_works.item_built.connect(_on_contraption_built)
	_dress_glaze()
	if is_instance_valid(_works) and _works.get_node_or_null("GlazeSheen") == null and not _works.child_entered_tree.is_connected(_on_works_child):
		_works.child_entered_tree.connect(_on_works_child)
	var natural = world.event_families.get("natural")
	if natural != null and not natural.child_entered_tree.is_connected(_flood):
		natural.child_entered_tree.connect(_flood, CONNECT_DEFERRED)
	if not ctx.events.world_fact.is_connected(_fact):
		ctx.events.world_fact.connect(_fact)
	for sheet: MeshInstance3D in _channels.values():
		sheet.hide()
	_flowing.clear()
	set_process(false)


func _on_works_child(node: Node) -> void:
	if node.name == "GlazeSheen":
		_dress_glaze()


# The glaze marks the two accelerating strips. Its limits come directly
# from the strip geometry used to accelerate the rider.
func _dress_glaze() -> void:
	if not is_instance_valid(_works):
		return
	var band: MeshInstance3D = _works.get_node_or_null("GlazeSheen")
	if band == null or band.material_override == GLAZE:
		return
	for glaze in _works.glazes:
		if glaze.spec.get("sheen", false) and glaze.strips.size() == 1:
			var strip: Dictionary = glaze.strips[0]
			band.mesh = _bank_tiles(strip, band.get_aabb())
			band.material_override = GLAZE
			band.set_instance_shader_parameter(&"channel", Vector4(strip.centre.x, strip.centre.y, strip.along.x, strip.along.y))
			band.set_instance_shader_parameter(&"extent", Vector3(strip.half, strip.inner, strip.outer))
			return


# Match the heightfield grid and its diagonal. Long chords laid along
# the run would cut into a rise and span the hollow on the other side.
func _bank_tiles(strip: Dictionary, bounds: AABB) -> ArrayMesh:
	var step := ParkTerrain.STEP
	var along: Vector2 = strip.along
	var side := Vector2(along.y, -along.x)
	var cells := SurfaceTool.new()
	cells.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := {}
	for z in range(floori(bounds.position.z / step), ceili(bounds.end.z / step)):
		for x in range(floori(bounds.position.x / step), ceili(bounds.end.x / step)):
			var centre: Vector2 = (Vector2(x, z) + Vector2(0.5, 0.5)) * step - strip.centre
			var across := absf(centre.dot(side))
			if absf(centre.dot(along)) > strip.half + step or across < strip.inner - step or across > strip.outer + step:
				continue
			for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]:
				var key := Vector2i(x, z) + Vector2i(offset)
				if not corners.has(key):
					corners[key] = corners.size()
					cells.add_vertex(_works.ground.call(key.x * step, key.y * step, 0.14))
				cells.add_index(corners[key])
	cells.generate_normals()
	return cells.commit()


func _flood(water) -> void:
	if not is_instance_valid(water) or not water is WaterView:
		return
	# The event owns projection, visibility, damage and depth. Only shade the
	# matching water surface. Its foam and telegraph remain separate children.
	var area: Dictionary = water.geometry
	var run := Vector2(sin(area.yaw), cos(area.yaw))
	for part in water.get_children():
		if part is MeshInstance3D and part.mesh == water.surface.mesh:
			_dress(part, area.at, run, area.half, false)
			_flowing[part] = {}
			set_process(true)


func _fact(kind: String, _at: Vector3) -> void:
	if kind not in ["sluice_warning", "sluice_open"] or not is_visible_in_tree() or not is_instance_valid(_works):
		return
	for valve in _works.sluice_valves:
		var id: String = valve.spec.id
		if valve.state not in ["warning", "surging"]:
			continue
		if not _channels.has(id):
			_channels[id] = _channel(valve)
		if valve.state == "surging":
			var sheet: MeshInstance3D = _channels[id]
			sheet.show()
			_flowing[sheet] = valve
			set_process(true)


func _channel(valve: Dictionary) -> MeshInstance3D:
	var origin: Vector3 = valve.lane_from
	var run: Vector3 = valve.dir
	var across := Vector3.UP.cross(run)
	var half := Vector2(valve.half_width, valve.length * 0.5)
	var centre := origin + run * half.y
	# Fit the existing wash, including the banked chute. A single level quad
	# would vanish into each rise and hang over the next dip.
	var w := ceili(half.x * 2.0)
	var h := ceili(half.y * 2.0)
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in h + 1:
		for i in w + 1:
			var p := centre + across * half.x * (2.0 * i / w - 1.0) + run * half.y * (2.0 * j / h - 1.0)
			strip.add_vertex(_works.ground.call(p.x, p.z, 0.18))
			if i > 0 and j > 0:
				var k := j * (w + 1) + i
				for index in [k - w - 2, k - w - 1, k, k - w - 2, k, k - 1]:
					strip.add_index(index)
	var sheet := MeshInstance3D.new()
	sheet.name = "Wash_" + String(valve.spec.id)
	sheet.mesh = strip.commit()
	sheet.hide()
	_dress(sheet, centre, Vector2(run.x, run.z), half, true)
	add_child(sheet)
	return sheet


func _dress(sheet: MeshInstance3D, mid: Vector3, run: Vector2, half: Vector2, fast: bool) -> void:
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.material_override = RUNOFF
	sheet.set_instance_shader_parameter(&"channel", Vector4(mid.x, mid.z, run.x, run.y))
	sheet.set_instance_shader_parameter(&"extent", Vector3(half.x, half.y, 1.0 if fast else 0.0))


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(_player):
		set_process(false)
		return
	var at: Vector3 = _player.shown_position()
	var v: Vector3 = _player.planar_velocity()
	for sheet in _flowing.keys():
		if not is_instance_valid(sheet):
			_flowing.erase(sheet)
			continue
		var valve: Dictionary = _flowing[sheet]
		if not valve.is_empty() and valve.state != "surging":
			sheet.hide()
			_flowing.erase(sheet)
			continue
		if sheet.is_visible_in_tree():
			sheet.set_instance_shader_parameter(&"rider", at)
			sheet.set_instance_shader_parameter(&"velocity", Vector2(v.x, v.z))
	if _flowing.is_empty():
		set_process(false)


func _on_contraption_built(kind: String, _item: Dictionary) -> void:
	if kind == "glaze":
		_dress_glaze()


func _exit_tree() -> void:
	if is_instance_valid(_works) and _works.has_signal("item_built") and _works.item_built.is_connected(_on_contraption_built):
		_works.item_built.disconnect(_on_contraption_built)
