extends SceneTree

# In the Sinkhole the ground is as brown as rust and timber. There the machines' iron and wood are bleached, and the rock
# that breaks is paler than the solid rock beside it. Everywhere else all looks as before.
# `--plant` leaves the machines and the wall as they are elsewhere and must go red.

const WornPaint := preload("res://src/core/worn_paint.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const Game := preload("res://src/game.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const HERE := "park_sinkhole"
const READ := ["paints", "dust_color", "dust_amount", "iron_bleach", "timber_bleach"]

var _t := T.new("bleached_things_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var plant := T.plant_active("--plant")
	var usual := _looks()
	for row: Dictionary in ParkDefs.DEFS:
		WornPaint.stand_in("" if plant else String(row.map))
		if row.map == HERE:
			_t.check("the machines' iron is paler in %s" % row.map, _look("iron_bleach").y > 1.5, str(_look("iron_bleach")))
			_t.check("their timber too", _look("timber_bleach").y > 1.5, str(_look("timber_bleach")))
			_t.check("a danger mark lies on a wide dark edge", Threat.underlay_width() >= 0.3, "%.2f m" % Threat.underlay_width())
			_t.check("and it is colder, against the brown ground", _look("iron_bleach").z > _look("iron_bleach").x, "")
		else:
			_t.eq("%s keeps the usual paint" % row.map, _looks(), usual)
			_t.eq("%s keeps the usual danger marks" % row.map, Threat.underlay_width(), Threat.HOSTILE_UNDERLAY)
	EnemyCampBodies.set_surface_applier(CampSurfaces.apply_to_node)
	var wall := _stand("crust_wall")
	var solid := _stand("rock_jamb")
	if plant:
		wall = solid
	_t.check("the wall that breaks has rock to look at", not wall.is_empty() and not solid.is_empty(), "%d, %d" % [wall.size(), solid.size()])
	for pale: float in wall:
		_t.check("rock that breaks is much paler than solid rock", pale > 3.0 * solid.max(), "%.1f" % pale)
	_t.check("solid rock is not bleached", solid.max() == 1.0, str(solid.max()))
	_posts(plant)
	_walls(plant)
	await _through_the_game(plant)
	quit(_t.verdict())


# Every lamp post that can be rammed is dried out and split, and a sleeve covers the amber paint of the straight one.
func _posts(plant: bool) -> void:
	for kit: String in ["lamp_post", "lamp_post_false"]:
		var rows := SmashKits.rows([{"id": kit, "kit": kit, "at": [0.0, 0.0, 0.0]}], func(_x: float, _z: float) -> float: return 0.0, true)
		var post: Node3D = rows[0].visual
		var pale := 0
		for view: MeshInstance3D in post.find_children("*", "MeshInstance3D", true, false):
			for i in view.mesh.get_surface_count():
				var source := view.mesh.surface_get_material(i)
				if source != null and source.resource_name in SmashKits.TIMBERS:
					var wood := view.get_active_material(i) as BaseMaterial3D if not plant else null
					# Its scan is orange. Amber is the colour of the goal, so blue has to be raised most.
					pale += int(wood != null and not wood.vertex_color_use_as_albedo and wood.albedo_color.b > 2.0 * wood.albedo_color.r)
		_t.check("%s has a shaft of pale grey wood" % kit, pale > 0, str(pale))
		if plant:
			post.get_node(SmashKits.SLEEVE).free()
		var sleeve := post.get_node_or_null(SmashKits.SLEEVE) as MeshInstance3D
		_t.check("%s has its paint covered" % kit, sleeve != null, "")
		if sleeve != null and kit == "lamp_post":
			var box := (sleeve.transform * sleeve.get_aabb()).grow(0.001)
			var paint := AABB(Vector3(-0.2, 3.12 - 2.1, -0.2), Vector3(0.4, 0.36, 0.4))
			_t.check("it covers the amber paint", box.encloses(paint), "%s, %s" % [box, paint])
		post.free()
		rows[0].remains.free()


# The rock that stays has none of the joints of the columns that break, and a wall that was hit hangs in loose pieces.
func _walls(plant: bool) -> void:
	_t.check("the rock that stays shows no columns", _joints("rock_jamb" if not plant else "crust_wall") == 0, "")
	_t.check("the wall that breaks does", _joints("crust_wall") > 100, "")
	var rows := SmashKits.rows([{"id": "wall", "kit": "crust_wall", "at": [0.0, 0.0, 0.0]}], func(_x: float, _z: float) -> float: return 0.0, true)
	var wall: Node3D = rows[0].visual
	var kit: Dictionary = SmashKits.KITS.crust_wall
	var left := LoosePaint.views_of(rows[0].remains).map(func(view): return view.get_aabb().end.y)
	_t.check("and no whole column of it stays, for a pale one says that it breaks", not left.is_empty() and left.max() < 1.0 and not plant, str(left))
	var first := wall.find_child(kit.part_names[0], true, false) as Node3D
	var home := first.position
	if not plant:
		rows[0].on_hit_fx.call("wall", 0.5, Vector3.ZERO)
	var once := first.position
	_t.check("a wall that was hit hangs in loose pieces", first.visible and not (wall.get_child(0) as Node3D).visible and rows[0].remains.visible, "")
	_t.check("each stays within reach of its solid", once != home and once.distance_to(home) < 0.4, "%.2f m" % once.distance_to(home))
	rows[0].on_hit_fx.call("wall", 0.2, Vector3.ZERO)
	if not plant:
		_t.eq("a second hit does not move them on", first.position, once)
	wall.free()
	rows[0].remains.free()


# Corners at which the rock's shader is told how large a column's side is.
func _joints(kit: String) -> int:
	var model: Node3D = load(SmashKits.MODELS % SmashKits.KITS[kit].model).instantiate()
	var out := 0
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var sizes: Variant = view.mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV2]
			for size: Vector2 in (sizes if sizes != null else PackedVector2Array()):
				out += int(size.x > 0.0)
	model.free()
	return out


func _look(what: String) -> Variant:
	return WornPaint.material().get_shader_parameter(what)


func _looks() -> Array:
	return READ.map(_look)


# How bleached each rock surface of this piece is.
func _stand(kit: String) -> Array:
	var rows := SmashKits.rows([{"id": kit, "kit": kit, "at": [0.0, 0.0, 0.0]}], func(_x: float, _z: float) -> float: return 0.0, true)
	var out := []
	for view: MeshInstance3D in (rows[0].visual as Node3D).find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var rock := view.get_active_material(i) as ShaderMaterial
			if rock != null:
				var bleach: Variant = rock.get_shader_parameter("bleach")
				out.append(1.0 if bleach == null else (bleach as Vector3).y)
	rows[0].visual.free()
	rows[0].remains.free()
	return out


# The paint changes when a player gets there, and changes back in the next park.
func _through_the_game(plant: bool) -> void:
	WornPaint.stand_in("")
	var usual := _looks()
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	var here := 1 + ParkDefs.DEFS.find_custom(func(row: Dictionary) -> bool: return row.map == HERE)
	for stage: int in [here, 1]:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 30:
			await physics_frame
		if plant:
			WornPaint.stand_in("" if stage == here else HERE)
		_t.check("a player who gets to park %d finds %s" % [stage, "the bleached paint" if stage == here else "the usual paint"],
				(_looks() != usual) == (stage == here), str(_looks()))
