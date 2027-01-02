@warning_ignore_start("return_value_discarded")
extends SceneTree
# guards: src/core/machine_shadow.gd stand_in turn _dress _cast _join
# guards: src/presentation/machine_body.gd stand stock
# guards: src/combat/enemy.gd apply_shadow_lod
# guards: src/combat/off_shift.gd _settle_in _cast

# A crew machine's skin casts no shadow: a body of its own under the skin does, from a lighter mesh of the same outline.
# It goes dark and comes back with the machine's shadow, and nobody who gathers the drawn parts finds it.
# No screen here, so what the renderer alone knows is not seen: that the body is never drawn and that it bends.
# PLANT --plant-bodiless -> [prop_crew: one body casts for the skin]
# PLANT --plant-cast -> [prop_crew: the skin does not cast]
# PLANT --plant-drawn -> [prop_crew: no second drawn part]
# PLANT --plant-dark -> [prop_crew: casts from the first picture on]
# PLANT --plant-small -> [prop_crew: the shadow is as large as the skin]
# PLANT --plant-bones -> [prop_crew: each bone carries as much of the shadow]
# PLANT --plant-whole -> [prop_crew: the shadow is cheap from afar]
# PLANT --plant-loose-fight -> [prop_crew: a fight turns the shadow, not the skin]
# PLANT --plant-loose-wreck -> [prop_crew: a wreck turns the shadow, not the skin]

const Enemy := preload("res://src/combat/enemy.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const MachineShadow := preload("res://src/core/machine_shadow.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const T := preload("res://tests/support/t.gd")

const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const PLANTED := "prop_crew"
# The far side of a fight.
const FAR_M := 30.0
# The engine takes a step of detail while its error is smaller than this share of the distance.
const ERROR_SHARE := 0.00164
# A wreck casts only with the ball near it, and looks for the ball a few times a second.
const NEAR := Vector3(0.0, 0.0, 10.0)
const FAR := Vector3(0.0, 0.0, 100.0)
const LOOKS_WITHIN := 30
const MOST_SHARE := 1.0 / 3.0
const OFF_BY_M := 0.003
# How much of the whole surface one bone may gain or lose.
const OFF_BY_SHARE := 0.005


# All a beaten machine asks of the ball.
class Ball:
	extends RefCounted
	var at := FAR

	func shown_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


var _wrecks := 0
var t := T.new("machine_shadow_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for kind: String in MachineBody.BUILT:
		var enemy := Enemy.new()
		var yard := Node3D.new()
		root.add_child(yard)
		var machine: MachineBody = MachineBody.stand(kind, yard, 0.0)
		await _look(kind, machine, enemy, yard)
		enemy.free()
		yard.free()
	t.check("some machines stay as wrecks", _wrecks > 0, "%d kinds" % _wrecks)
	quit(t.verdict())


func _look(kind: String, machine: MachineBody, enemy: Enemy, yard: Node3D) -> void:
	var skin := machine.skin
	var shape: MachineShadow.Shape = MachineBody.stock(kind).shadow
	if kind == PLANTED and T.plant_active("--plant-dark"):
		skin.cast_shadow = OFF
	t.check("%s: casts from the first picture on" % kind, MachineShadow.shades(skin) and (skin.cast_shadow != OFF) != _bodies(skin)[0].get_base().is_valid())
	while shape.mesh() == null or not _bodies(skin)[0].get_base().is_valid():
		await process_frame
	var mesh := shape.mesh()
	_plant(kind, skin, mesh)
	var bodies := _bodies(skin)
	var one := t.check("%s: one body casts for the skin" % kind, bodies.size() == 1 and (bodies[0] as VisualInstance3D).get_base() == mesh.get_rid() and (bodies[0] as Node3D).is_visible_in_tree(), "%d bodies" % bodies.size())
	t.check("%s: the skin does not cast" % kind, skin.cast_shadow == OFF)
	# What turns it on and off is looked at by itself below.
	skin.cast_shadow = OFF
	var drawn := skin.find_children("*", "GeometryInstance3D", true, false)
	t.check("%s: no second drawn part" % kind, drawn.is_empty(), "%d under the skin" % drawn.size())
	_look_at_mesh(kind, skin.mesh, _planted_mesh(kind, mesh))
	if not one:
		return
	var body: Node3D = bodies[0]
	machine.reparent(enemy, false)
	_loosen(kind, skin, "--plant-loose-fight")
	var said: Array[String] = []
	for on: bool in [false, true, false, true]:
		enemy.apply_shadow_lod(on)
		said.append(_wrong(skin, body, on))
	t.check("%s: a fight turns the shadow, not the skin" % kind, said.all(_is_empty), " ".join(said))
	skin.set_meta(MachineShadow.LINK, body)
	# Only some kinds stay behind when they are beaten.
	if OffShift.manner_of(kind) == "":
		return
	_wrecks += 1
	machine.reparent(yard, false)
	_loosen(kind, skin, "--plant-loose-wreck")
	var ball := Ball.new()
	OffShift.take(machine, {"kind": kind, "radius": 1.0, "half_height": 1.0, "velocity": Vector3.ZERO, "player": ball})
	said = [_wrong(skin, body, false)]
	for on: bool in [true, false]:
		ball.at = NEAR if on else FAR
		for i in LOOKS_WITHIN:
			await physics_frame
			if _wrong(skin, body, on) == "":
				break
		said.append(_wrong(skin, body, on))
	t.check("%s: a wreck turns the shadow, not the skin" % kind, said.all(_is_empty), " ".join(said))


func _look_at_mesh(kind: String, seen: Mesh, mesh: ArrayMesh) -> void:
	var was := _measured(seen)
	var now := _measured(mesh)
	var off := maxf((was.box.position - now.box.position).abs()[(was.box.position - now.box.position).abs().max_axis_index()], (was.box.end - now.box.end).abs()[(was.box.end - now.box.end).abs().max_axis_index()])
	t.check("%s: the shadow is as large as the skin" % kind, off <= OFF_BY_M, "%.1f mm off" % (off * 1000.0))
	var most := 0.0
	for bone: int in was.shares.size():
		most = maxf(most, absf(was.shares[bone] - now.shares[bone]))
	t.check("%s: each bone carries as much of the shadow" % kind, most <= OFF_BY_SHARE, "%.2f %% off" % (most * 100.0))
	var steps := _steps(mesh)
	var cheap := _triangles_at(steps, FAR_M)
	t.check("%s: the shadow is cheap from afar" % kind, cheap > 0.0 and cheap <= steps[0].y * MOST_SHARE, "%d of %d triangles, steps %s" % [cheap, steps[0].y, steps])


func _plant(kind: String, skin: MeshInstance3D, mesh: Mesh) -> void:
	if kind != PLANTED:
		return
	if T.plant_active("--plant-bodiless"):
		_bodies(skin)[0].free()
	if T.plant_active("--plant-cast"):
		skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if T.plant_active("--plant-drawn"):
		var second := MeshInstance3D.new()
		second.mesh = mesh
		skin.add_child(second)


# The mesh with a fault in it, or as it is.
func _planted_mesh(kind: String, mesh: ArrayMesh) -> ArrayMesh:
	var small := T.plant_active("--plant-small")
	var bones := T.plant_active("--plant-bones")
	if kind != PLANTED or not (small or bones or T.plant_active("--plant-whole")):
		return mesh
	var made := mesh.surface_get_arrays(0)
	if small:
		var points: PackedVector3Array = made[Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i] *= 0.98
		made[Mesh.ARRAY_VERTEX] = points
	if bones:
		var held: PackedInt32Array = made[Mesh.ARRAY_BONES]
		held.fill(0)
		made[Mesh.ARRAY_BONES] = held
	var out := ArrayMesh.new()
	if T.plant_active("--plant-whole"):
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
		return out
	var steps := ImporterMesh.new()
	steps.add_surface(Mesh.PRIMITIVE_TRIANGLES, made)
	steps.generate_lods(MachineShadow.SPLIT_DEG, 0.0, [])
	return steps.get_mesh()


# As if the skin did not know what casts for it.
func _loosen(kind: String, skin: MeshInstance3D, plant: String) -> void:
	if kind == PLANTED and T.plant_active(plant):
		skin.remove_meta(MachineShadow.LINK)


static func _bodies(skin: Node) -> Array:
	return skin.get_children().filter(func(child: Node) -> bool: return is_instance_of(child, MachineShadow))


static func _is_empty(words: String) -> bool:
	return words == ""


static func _wrong(skin: MeshInstance3D, body: Node3D, on: bool) -> String:
	var asked := "on" if on else "off"
	if skin.cast_shadow != OFF:
		return "asked %s: the skin casts" % asked
	return "" if body.visible == on else "asked %s: the body did not follow" % asked


# The box round what the triangles of the first surface use, and each bone's share of their area.
static func _measured(mesh: Mesh) -> Dictionary:
	var held := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = held[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = held[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = held[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = held[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bones.size() / points.size()
	var box := AABB(points[index[0]], Vector3.ZERO)
	var shares := PackedFloat64Array()
	shares.resize(256)
	var sum := 0.0
	for j in range(0, index.size(), 3):
		var a := points[index[j]]
		var b := points[index[j + 1]]
		var c := points[index[j + 2]]
		box = box.expand(a).expand(b).expand(c)
		var area := (b - a).cross(c - a).length()
		sum += area
		for k in per:
			shares[bones[index[j] * per + k]] += area * weights[index[j] * per + k]
	for bone in shares.size():
		shares[bone] /= sum
	return {"box": box, "shares": shares}


# The surface whole and then each lower step: x is how far it is off, y its triangles.
static func _steps(mesh: Mesh) -> Array[Vector2]:
	var held := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var out: Array[Vector2] = [Vector2(0.0, held.index_count / 3.0)]
	var bytes := 2 if held.vertex_count <= 65536 else 4
	for step: Dictionary in held.get("lods", []):
		var data: PackedByteArray = step.index_data
		out.append(Vector2(step.edge_length, data.size() / (bytes * 3.0)))
	return out


static func _triangles_at(steps: Array[Vector2], metres: float) -> float:
	var drawn := 0.0
	for step in steps:
		if step.x * MachineShadow.SOONER > metres * ERROR_SHARE:
			break
		drawn = step.y
	return drawn
