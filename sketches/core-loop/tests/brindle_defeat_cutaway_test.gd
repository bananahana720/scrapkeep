extends SceneTree

const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const View := preload("res://src/boss/brindle_view.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

# A charge hit shoves the ball through Brindle's hull and cuts away the hull parts over it. If the last chunk is
# caught inside the shove's grace, the cutaway must end with the fight: no hull part stays see-through over the ball.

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
	plate.set_meta("bowl_surface", "Ramp")
	plate.set_meta("ramp_index", 0)
	var ribs: MultiMesh = boss.arena.get_node("RivetedRampChevrons").multimesh
	var upright := ribs.instance_count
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
	_t.check("D3 the foreground plate cuts away without an aim change", plate.layers == 0 and lens.global_basis == aim)
	_t.check("D3b the riveted ramp supports clear with the wedge", ribs.visible_instance_count == upright - 1)
	plate.position.x += 5.0
	view.clear_view(lens, point)
	_t.check("D4 a clear plate returns", not View.blocks(plate, lens.global_position, point) and plate.layers == 1)
	_t.check("D4b supports return with the wedge", ribs.visible_instance_count == upright)
	lens.global_position.y = point.y - 2.5
	view.clear_view(lens, point)
	_t.check("D5 the lens cannot look through the underside of the bowl", lens.global_position.y > boss.arena.ground(lens.global_position))
	var bank: Vector3 = boss.arena.point_at(0.0, 53.0, 1.2)
	lens.global_position = boss.arena.point_at(0.0, 64.0, 2.0)
	view.clear_view(lens, bank)
	_t.check("D6 a clear endpoint beyond the riveted rim retracts into the bowl",
		boss.arena.radius_of(lens.global_position) < boss.arena.BANK_R and lens.global_basis == aim)
	game.free()
	quit(_t.verdict())
