extends SceneTree

const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const View := preload("res://src/boss/brindle_view.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

# A charge hit shoves the ball through Brindle's hull and cuts away the hull parts over it. If the last chunk is
# caught inside the shove's grace, the cutaway must end with the fight: no hull part stays see-through over the ball.

# PLANT --plant-cropped-fall -> [D11 the falling admiral fits below the hat on a downhill skid]
# PLANT --plant-cross-bank -> [D10 a cross-bank turn clears the sandstone without losing the ball]
# PLANT --plant-short-dolly -> [D9 the winner can roll past without taking the lens through Brindle]
# PLANT --plant-tall-post -> [all four valve lips stay below the rolling centre and fade on the sightline]
var _t := T.new("brindle_defeat_cutaway_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.start_run(game)
	Harness.enter(game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	await physics_frame
	var boss = game.boss
	var posts := (boss.arena as Node).find_children("VentNozzle_*", "MeshInstance3D", false, false)
	var clear := posts.size() == 4
	for post: MeshInstance3D in posts:
		if T.plant_active("--plant-tall-post"):
			post.scale.y = 1.0
		var height: float = (post.global_transform * post.get_aabb()).end.y - boss.arena.ground(post.global_position)
		clear = clear and height > 0.5 and height < 1.0
		for i in post.mesh.get_surface_count():
			var paint := post.get_active_material(i) as ShaderMaterial
			clear = clear and paint != null and paint.shader == ClearViewProps.PAINT
	_t.check("all four valve lips stay below the rolling centre and fade on the sightline", clear)
	var ship = boss.ship
	var hull := ship.model.find_child("Hull", true, false) as MeshInstance3D
	game.ctx.calm = false
	game.run.max_hp = 1000.0
	game.run.hp = 1000.0
	var at: Vector3 = ship.global_position + Vector3.UP * 2.0
	Harness.put_ball(game, at)
	boss._commit_charge()
	boss._charge_hit(boss._charge["hazard"], at)
	await physics_frame
	var clear_lens := Camera3D.new()
	boss.arena.add_child(clear_lens)
	clear_lens.global_position = at + Vector3.UP * 8.0
	boss.works.get_node("Sightline").clear_view(clear_lens, at)
	var cut_mat := hull.material_override as StandardMaterial3D
	_t.check("D0 the shove cuts the hull away over the ball",
		ship.is_cutaway(hull) and cut_mat != null and cut_mat.albedo_color.a < 0.2 and hull.layers == 0,
		"cutaway=%s alpha=%s trans=%.2f" % [ship.is_cutaway(hull), cut_mat.albedo_color.a if cut_mat != null else -1.0, hull.transparency])
	Harness.defeat(game)
	# Ending shove grace clears the material. The independent lens cutaway
	# must remain until the camera and rider have both left the hull.
	Harness.put_ball(game, boss.arena.point_at(PI / 4.0, 43.0, 1.0))
	await physics_frame
	clear_lens.global_position = boss.arena.point_at(PI / 4.0, 40.0, 6.0)
	boss.works.get_node("Sightline").clear_view(clear_lens, boss.arena.point_at(PI / 4.0, 43.0, 1.0))
	_t.check("D1 defeat inside the grace makes the hull opaque again",
		not ship.is_cutaway(hull) and hull.layers != 0 and hull.transparency == 0.0,
		"cutaway=%s trans=%.2f" % [ship.is_cutaway(hull), hull.transparency])
	# A clear endpoint and a ball inside the frustum can still leave the entire
	# sightline opaque. Plant a plate halfway along it, outside the rider column.
	var dummy := Node3D.new()
	boss.arena.add_child(dummy)
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(6.0, 5.0, 0.1)
	plate.mesh = box
	plate.material_override = ClearViewProps.material(StandardMaterial3D.new())
	plate.set_meta("bowl_surface", "Ramp")
	var ribs: MultiMesh = boss.arena.get_node("RivetedRampChevrons").multimesh
	var upright := ribs.visible_instance_count
	boss.arena.add_child(plate)
	var view := View.new()
	dummy.add_child(view)
	view.bind(boss.arena, game.player, dummy)
	var lens := Camera3D.new()
	dummy.add_child(lens)
	var point: Vector3 = boss.arena.global_position + Vector3.UP * 2.0
	lens.global_position = point + Vector3.BACK * 8.0
	plate.global_position = point + Vector3.BACK * 4.0
	var aim := lens.global_basis
	_t.check("D2 centred ball behind planted plate fails the sightline", View.blocks(plate, lens.global_position, point))
	view.clear_view(lens, point)
	_t.check("D3 the foreground solid keeps its silhouette and aim", plate.layers == 1 and lens.global_basis == aim)
	var rib_paint := ribs.mesh.surface_get_material(0) as ShaderMaterial
	_t.check("D3b the supports use the same foreground fade", rib_paint != null and rib_paint.shader == ClearViewProps.PAINT)
	view.rout = true
	for target in get_nodes_in_group("brindle_rout_focus"):
		target.remove_from_group("brindle_rout_focus")
	dummy.add_to_group("brindle_rout_focus")
	dummy.global_position = point
	lens.global_position = point + Vector3.BACK * 8.0
	plate.global_position = point + Vector3.BACK * 4.0
	view.clear_view(lens, point)
	_t.check("D3c a rout softens the solid without removing it", plate.layers != 0 and is_equal_approx(plate.get_instance_shader_parameter("rout_fade"), 0.82))
	plate.position.x += 5.0
	view.clear_view(lens, point)
	_t.check("D4 a clear plate returns", not View.blocks(plate, lens.global_position, point) and plate.layers == 1 and plate.get_instance_shader_parameter("rout_fade") == 0.0)
	_t.check("D4b supports return with the wedge", ribs.visible_instance_count == upright)
	lens.global_position.y = point.y - 2.5
	view.clear_view(lens, point)
	_t.check("D5 the lens cannot look through the underside of the bowl", lens.global_position.y > boss.arena.ground(lens.global_position))
	var bank: Vector3 = boss.arena.point_at(0.0, 53.0, 1.2)
	lens.global_position = boss.arena.point_at(0.0, 64.0, 2.0)
	view.clear_view(lens, bank)
	_t.check("D6 a clear endpoint beyond the riveted rim retracts into the bowl",
		boss.arena.radius_of(lens.global_position) < boss.arena.BANK_R and lens.global_basis == aim)
	view.rout = false
	lens.fov = 65.0
	bank = boss.arena.point_at(0.0, 45.0, 1.05)
	lens.global_position = boss.arena.point_at(0.0, 59.0, 0.45)
	lens.look_at(lens.global_position + Vector3.LEFT + Vector3.DOWN * 0.18)
	aim = lens.global_basis
	view.clear_view(lens, bank)
	var centre := lens.unproject_position(bank).y / root.get_visible_rect().size.y
	_t.check("D7 the bank keeps the ball above the bar without changing aim", centre < 0.75 and lens.global_basis.is_equal_approx(aim)
		and lens.global_position.y > boss.arena.global_position.y, "centre %.3f" % centre)
	bank = boss.arena.point_at(0.0, 57.0, 1.05)
	lens.global_position = boss.arena.point_at(0.0, 66.0, 4.0)
	view.clear_view(lens, bank)
	centre = lens.unproject_position(bank).y / root.get_visible_rect().size.y
	_t.check("D8 a steep inward view leaves room for the whole ball", centre < 0.75 and lens.global_basis.is_equal_approx(aim)
		and -lens.to_local(bank).z > 7.0, "centre %.3f" % centre)
	view.rout = true
	dummy.global_position = boss.arena.global_position + Vector3.UP * 2.0
	lens.global_basis = Basis.IDENTITY
	lens.global_position = dummy.global_position + Vector3.FORWARD * 20.0
	var start := lens.global_position
	view.clear_view(lens, start + Vector3.FORWARD * 8.0)
	if T.plant_active("--plant-short-dolly"):
		lens.global_position = start + Vector3.BACK * 18.0
	_t.check("D9 the winner can roll past without taking the lens through Brindle",
		-lens.to_local(dummy.global_position).z >= 6.49 and lens.global_basis == Basis.IDENTITY)
	# Recorded just before touchdown with the winner still rolling uphill.
	dummy.global_position = boss.arena.global_position + Vector3.UP * 4.0
	lens.global_position = dummy.global_position - Vector3(9.06, -7.15, 2.85)
	view.clear_view(lens, dummy.global_position + Vector3.UP * 5.0)
	if T.plant_active("--plant-cropped-fall"):
		lens.global_position = dummy.global_position - Vector3(9.06, -7.15, -12.95)
	var feet := lens.unproject_position(dummy.global_position + Vector3.DOWN * 3.25) / root.get_visible_rect().size
	_t.check("D11 the falling admiral fits below the hat on a downhill skid",
		feet.y <= 0.91 and feet.x < 0.96 and lens.global_basis == Basis.IDENTITY, "feet %s" % feet)
	view.rout = false
	bank = boss.arena.point_at(0.0, 54.0, 1.25)
	lens.global_position = bank + Vector3(4.5, 6.0, 7.0)
	lens.look_at(lens.global_position + Vector3(-4.5, 0.0, -7.0))
	aim = lens.global_basis
	view.clear_view(lens, bank)
	if T.plant_active("--plant-cross-bank"):
		lens.global_position = bank + Vector3(4.5, 1.8, 7.0)
	centre = lens.unproject_position(bank).y / root.get_visible_rect().size.y
	var gap: float = lens.global_position.y - boss.arena.ground(lens.global_position)
	_t.check("D10 a cross-bank turn clears the sandstone without losing the ball",
		gap > 0.2 and centre < 0.75 and lens.global_basis.is_equal_approx(aim), "gap %.3f centre %.3f" % [gap, centre])
	game.free()
	quit(_t.verdict())
