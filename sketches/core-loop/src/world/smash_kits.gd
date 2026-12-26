extends RefCounted
## Things to smash that are more than a box. A `destructible_rows` row's `kit` names the models, the solid
## size, how hard it is and what is left of it; the row gives only its id, place and heading.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")

const MODELS := "res://assets/models/world_two/%s.glb"
const SURFACE_WORLD := 2
## A node in this group is a lit lamp at its own position.
const LAMP_GROUP := "park_lamp"
## One stroke of a standing pump; the knock under it is heard between strokes once every few.
const STROKE_S := 1.15
const KNOCK_EVERY := 3

## A false lamp that walks gets up when the ball comes this near.
const WAKE_M := 30.0
## The node name of what an enemy wears.
const COSTUME := "Costume"
## What a broken wall leaves is named after the wall, with this behind it.
const RUBBLE := "_rubble"
## The cream collar round a post that can be rammed.
const BAND := "Band"
const BAND_CREAM := Color("e2d8c5")
const BAND_WIDE_M := 0.48

# band: the lower and upper end of the cream collar round a post. size: the solid box, its foot on the floor. parts: a model whose Part nodes fly off when it breaks.
const KITS := {
	"lamp_post": {"model": "sink_lamp_post", "remains": "sink_lamp_post_stump", "size": Vector3(0.9, 4.2, 0.9),
		"hp": 30.0, "tier": 2, "family": "timber", "dust": "timber", "scrap": 2, "lamp": Vector3(0.0, 3.05, 1.04), "band": [Vector3(0.0, 2.84, 0.0), Vector3(0.0, 3.72, 0.0)]},
	"lamp_post_false": {"model": "sink_lamp_post_false", "remains": "sink_lamp_post_stump", "size": Vector3(0.9, 4.2, 0.9),
		"hp": 30.0, "tier": 2, "family": "timber", "dust": "iron", "scrap": 6, "lamp": Vector3(1.28, 3.72, 0.83), "band": [Vector3(0.39, 1.95, 0.09), Vector3(0.58, 2.81, 0.13)]},
	# Not a piece: it stands as a false post until the ball comes near, then walks as the enemy it names.
	"lamp_post_walker": {"model": "sink_lamp_post_false", "size": Vector3(0.9, 4.2, 0.9), "walks": "lamp_swarm",
		"lamp": Vector3(1.28, 3.72, 0.83), "band": [Vector3(0.39, 1.95, 0.09), Vector3(0.58, 2.81, 0.13)]},
	"crust_wall": {"model": "crust_wall", "remains": "crust_wall_ring", "bleach": Vector3(5.2, 4.9, 4.4), "size": Vector3(10.0, 8.0, 1.0),
		"hp": 60.0, "tier": 3, "family": "masonry", "dust": "rock", "scrap": 4, "parts": "crust_wall_plates",
		"part_names": ["Plate_1", "Plate_2", "Plate_3", "Plate_4", "Plate_5", "Plate_6", "Plate_7", "Plate_8", "Plate_9", "Plate_10", "Plate_11",
			"Plate_12", "Plate_13", "Plate_14", "Plate_15", "Plate_16", "Plate_17", "Plate_18", "Plate_19", "Plate_20", "Plate_21", "Plate_22"]},
	# The solid rock round an alcove: it does not break.
	"rock_jamb": {"model": "crust_jamb", "remains": "crust_jamb", "size": Vector3(10.0, 8.0, 1.0),
		"hp": 1.0e12, "tier": 4, "family": "masonry", "dust": "rock", "scrap": 0},
	"crew_cache": {"model": "", "remains": "", "size": Vector3(1.6, 1.3, 1.6), "hp": 30.0, "tier": 1, "family": "scrap",
		"dust": "iron", "scrap": 18},
	"pump_house": {"model": "pit_pump_housing", "remains": "pit_pump_housing_broken", "size": Vector3(3.6, 3.0, 3.0),
		"hp": 70.0, "tier": 3, "family": "scrap", "dust": "iron", "scrap": 8, "noisy": true},
}


## The destructible rows the park's rows stand for: kit rows filled out with their models, the rest as they are.
## `height` is the ground under (x, z); nothing is loaded when `draw` is off. Noisy pieces are listed in
## `standing` by id and strike themselves off as they break. Rows that walk are left to `walkers`.
static func rows(destructible_rows: Array, height: Callable, draw: bool, standing: Dictionary = {}) -> Array:
	var out: Array = []
	for row: Dictionary in destructible_rows:
		if not _kit(row).has("walks"):
			out.append(_filled(row, height, draw, standing) if row.has("kit") else row)
	return out


## The false lamps that get up. `ball` gives the ball's position; `wake` spawns the named enemy at a
## point and returns it, or null if it cannot yet.
static func walkers(destructible_rows: Array, height: Callable, draw: bool, ball: Callable, wake: Callable) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for row: Dictionary in destructible_rows:
		var kit := _kit(row)
		if not kit.has("walks"):
			continue
		var at: Array = row["at"]
		var x := float(at[0])
		var z := float(at[at.size() - 1])
		var post := Node3D.new()
		post.name = String(row.id)
		post.position = Vector3(x, float(height.call(x, z)), z)
		post.rotation.y = deg_to_rad(float(row.get("yaw_deg", 0.0)))
		var worn := Node3D.new()
		worn.name = COSTUME
		post.add_child(worn)
		if draw:
			_model(worn, kit.model, Vector3.ZERO)
			_band(worn, kit, Vector3.ZERO)
		var lamp := Marker3D.new()
		lamp.name = "Lamp"
		lamp.position = kit.lamp
		lamp.add_to_group(LAMP_GROUP)
		worn.add_child(lamp)
		var timer := Timer.new()
		timer.wait_time = 0.2
		timer.autostart = true
		post.add_child(timer)
		var kind := String(kit.walks)
		timer.timeout.connect(func() -> void:
			var from: Vector3 = ball.call()
			if Vector2(from.x - x, from.z - z).length() > WAKE_M:
				return
			var enemy: Node3D = wake.call(kind, post.position)
			if enemy == null:
				return
			post.remove_child(worn)
			enemy.add_child(worn)
			worn.position = Vector3.DOWN * enemy.global_position.y + Vector3.UP * post.position.y
			post.queue_free())
		out.append(post)
	return out


## Takes back what a pooled enemy wore last time.
static func strip(enemy: Node3D) -> void:
	var worn := enemy.get_node_or_null(COSTUME)
	if worn != null:
		worn.free()


static func _kit(row: Dictionary) -> Dictionary:
	return KITS.get(String(row.get("kit", "")), {})


## The noisy pieces' strokes, and the knock a row's `knock_at` names: faint under them, loud once they
## are all broken. Null when the park has neither.
static func noise(destructible_rows: Array, standing: Dictionary, height: Callable, sfx: Callable) -> Timer:
	var knock: Variant = null
	for row: Dictionary in destructible_rows:
		if row.has("knock_at"):
			var at: Array = row.knock_at
			knock = Vector3(float(at[0]), float(height.call(float(at[0]), float(at[1]))), float(at[1]))
	if knock == null and standing.is_empty():
		return null
	var timer := Timer.new()
	timer.name = "ParkNoise"
	timer.wait_time = STROKE_S
	timer.autostart = true
	var strokes := [0]
	timer.timeout.connect(func() -> void:
		strokes[0] += 1
		for at: Vector3 in standing.values():
			sfx.call("bench_clank", at, -8.0, 0.55)
		if knock != null and strokes[0] % KNOCK_EVERY == 0:
			sfx.call("active_quake_knock", knock, -14.0 if not standing.is_empty() else 6.0, 0.7))
	return timer


static func _filled(row: Dictionary, height: Callable, draw: bool, standing: Dictionary) -> Dictionary:
	var kit: Dictionary = KITS.get(String(row.kit), {})
	if kit.is_empty():
		push_warning("smash_kits: %s names no kit %s" % [row.get("id", ""), row.kit])
		return row
	var size: Vector3 = kit.size
	var at: Array = row["at"]
	var x := float(at[0])
	var z := float(at[at.size() - 1])
	var y := float(at[1]) if at.size() == 3 else float(height.call(x, z))
	var out := {"id": row.id, "tier": kit.tier, "at": Vector3(x, y + size.y * 0.5, z), "size": size,
		"yaw_deg": float(row.get("yaw_deg", 0.0)), "hp": float(row.get("hp", kit.hp)), "family": kit.family,
		"dust_kind": kit.dust, "scrap_reward": int(row.get("scrap_reward", kit.scrap))}
	if kit.has("noisy"):
		standing[row.id] = out.at
		out["on_break"] = func(id: String, _at: Vector3) -> void:
			standing.erase(id)
	# A kit with no model of its own draws as the plain piece.
	if not draw or String(kit.model) == "":
		return out
	var drop := Vector3.DOWN * size.y * 0.5
	var visual := Node3D.new()
	visual.name = String(row.id)
	_model(visual, kit.model, drop)
	if kit.has("parts"):
		var parts := _model(visual, kit.parts, drop)
		var specs: Array = []
		var i := 0
		for part_name: String in kit.part_names:
			var part := parts.find_child(part_name, true, false) as Node3D
			if part != null:
				part.visible = false
			var k := i % 7
			specs.append({"node": part_name, "fwd": 0.7 + 0.06 * k, "lift": 2.0 + 0.5 * (k % 3), "side": -1.8 + 0.6 * k,
				"spin": Vector3(2.0 + k * 0.3, 1.0, 1.6 - k * 0.4), "roll": false})
			i += 1
		out["fly_parts"] = specs
	_bleach(visual, kit)
	_band(visual, kit, drop)
	if kit.has("lamp"):
		var lamp := Marker3D.new()
		lamp.name = "Lamp"
		lamp.position = (kit.lamp as Vector3) + drop
		lamp.add_to_group(LAMP_GROUP)
		visual.add_child(lamp)
		out["on_break"] = func(_id: String, _at: Vector3) -> void:
			if is_instance_valid(lamp):
				lamp.remove_from_group(LAMP_GROUP)
	out["visual"] = visual
	var remains := Node3D.new()
	remains.name = String(row.id) + "_remains"
	_bleach(_model(remains, kit.remains, drop), kit)
	LoosePaint.wear_left(remains)
	out["remains"] = remains
	return out


## Dresses a solid wall another module owns in a kit's models. The returned call breaks it: the ring of
## rock stays under `parent`, and the plates are thrown the way the ball was going.
static func dress_wall(parent: Node3D, body: Node3D, kit_id: String, size: Vector3) -> Callable:
	var kit: Dictionary = KITS[kit_id]
	var drop := Vector3.DOWN * size.y * 0.5
	_bleach(_model(body, kit.model, drop), kit)
	return func(at: Transform3D, along: Vector3) -> void:
		var broken := Node3D.new()
		broken.name = body.name + RUBBLE
		parent.add_child(broken)
		broken.global_transform = at
		var left := _model(broken, kit.remains, drop)
		_bleach(left, kit)
		LoosePaint.wear_left(left)
		var parts := _model(broken, kit.parts, drop)
		_bleach(parts, kit)
		var local := broken.global_basis.inverse() * along
		var i := 0
		for part_name: String in kit.part_names:
			var part := parts.find_child(part_name, true, false) as Node3D
			if part == null:
				continue
			LoosePaint.wear(part)
			var reach := local * (7.0 + 1.3 * (i % 4)) + Vector3((i % 3 - 1) * 3.0, 0.0, 0.0)
			var tween := part.create_tween().set_parallel(true)
			tween.tween_property(part, "position:x", part.position.x + reach.x, 0.8)
			tween.tween_property(part, "position:z", part.position.z + reach.z, 0.8)
			tween.tween_property(part, "position:y", part.position.y + 2.0 + i % 3, 0.3).set_ease(Tween.EASE_OUT)
			tween.tween_property(part, "position:y", 0.3, 0.5).set_delay(0.3).set_ease(Tween.EASE_IN)
			tween.tween_property(part, "rotation", part.rotation + Vector3(2.0 + i % 7 * 0.3, 1.0, 1.6 - i % 7 * 0.4), 0.8)
			i += 1


# The rock of a piece that breaks is paler than the solid rock beside it.
static func _bleach(root: Node3D, kit: Dictionary) -> void:
	if not kit.has("bleach"):
		return
	var paler := {}
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var rock := view.get_active_material(i) as ShaderMaterial
			if rock == null:
				continue
			if not paler.has(rock):
				paler[rock] = rock.duplicate()
				paler[rock].set_shader_parameter("bleach", kit.bleach)
			view.set_surface_override_material(i, paler[rock])


static func _band(root: Node3D, kit: Dictionary, at: Vector3) -> void:
	if not kit.has("band"):
		return
	var foot: Vector3 = kit.band[0]
	var along: Vector3 = kit.band[1] - foot
	var collar := BoxMesh.new()
	collar.size = Vector3(BAND_WIDE_M, along.length(), BAND_WIDE_M)
	collar.material = PropMeshes.weathered_material(BAND_CREAM, 0.9, 0.0)
	var view := MeshInstance3D.new()
	view.name = BAND
	view.mesh = collar
	view.basis = Basis(Quaternion(Vector3.UP, along.normalized()))
	view.position = at + foot + along * 0.5
	root.add_child(view)


static func _model(parent: Node3D, model: String, at: Vector3) -> Node3D:
	var node: Node3D = (load(MODELS % model) as PackedScene).instantiate()
	EnemyCampBodies.dress(node, SURFACE_WORLD)
	# The crust closes a gap in the park's cliff and is made of the same stone.
	if model.begins_with("sink_crust_wall"):
		EnemyCampBodies.dress_rock(node, "plain_rock")
	parent.add_child(node)
	node.position = at
	return node
