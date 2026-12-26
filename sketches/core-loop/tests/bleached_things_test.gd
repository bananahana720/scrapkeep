extends SceneTree

# In the Sinkhole the ground is as brown as rust and timber. There the machines' iron and wood are bleached, and the rock
# that breaks is paler than the solid rock beside it. Everywhere else all looks as before.
# `--plant` leaves the machines and the wall as they are elsewhere and must go red.

const WornPaint := preload("res://src/core/worn_paint.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const Game := preload("res://src/game.gd")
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
			_t.check("and it is colder, against the brown ground", _look("iron_bleach").z > _look("iron_bleach").x, "")
		else:
			_t.eq("%s keeps the usual paint" % row.map, _looks(), usual)
	EnemyCampBodies.set_surface_applier(CampSurfaces.apply_to_node)
	var wall := _stand("crust_wall")
	var solid := _stand("rock_jamb")
	if plant:
		wall = solid
	_t.check("the wall that breaks has rock to look at", not wall.is_empty() and not solid.is_empty(), "%d, %d" % [wall.size(), solid.size()])
	for pale: float in wall:
		_t.check("rock that breaks is much paler than solid rock", pale > 3.0 * solid.max(), "%.1f" % pale)
	_t.check("solid rock is not bleached", solid.max() == 1.0, str(solid.max()))
	_bands(plant)
	await _through_the_game(plant)
	quit(_t.verdict())


# Every lamp post that can be rammed wears a cream collar round its shaft, and it covers the amber paint of the straight one.
func _bands(plant: bool) -> void:
	for kit: String in ["lamp_post", "lamp_post_false"]:
		var rows := SmashKits.rows([{"id": kit, "kit": kit, "at": [0.0, 0.0, 0.0]}], func(_x: float, _z: float) -> float: return 0.0, true)
		var post: Node3D = rows[0].visual
		if plant:
			post.get_node(SmashKits.BAND).free()
		var band := post.get_node_or_null(SmashKits.BAND) as MeshInstance3D
		_t.check("%s wears a cream collar" % kit, band != null, "")
		if band != null and kit == "lamp_post":
			var box := (band.transform * band.get_aabb()).grow(0.001)
			var paint := AABB(Vector3(-0.2, 3.12 - 2.1, -0.2), Vector3(0.4, 0.36, 0.4))
			_t.check("it covers the amber paint", box.encloses(paint), "%s, %s" % [box, paint])
		post.free()
		rows[0].remains.free()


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
