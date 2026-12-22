extends SceneTree
# The bowl's floor and bank stay in the picture. The see-through hole round the ball leaves them out
# by the same curve the ball rides on, and the lens always ends on the playing side of the bank.
# PLANT --plant-flat-curve -> [the shader's bowl is the bowl the ball rides on]
# PLANT --plant-sunk-lens -> [the lens stays above the bank]
# PLANT --plant-shut-lip -> [the bank never hides a ball at the rim]
# PLANT --plant-blind-deck -> [everything behind the rim opens for a lens out there]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_bank_view_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	var boss = _game.boss
	boss.set_physics_process(false)
	var arena = boss.arena
	var curve: Dictionary = arena.ground_curve()
	if T.plant_active("--plant-flat-curve"):
		curve.rise = 0.0
	var off := 0.0
	for r in range(0, 60, 2):
		var at: Vector3 = arena.point_at(r * 0.7, r)
		var run := maxf(Vector2(at.x - curve.flat.x, at.z - curve.flat.z).length() - curve.flat.w, 0.0)
		off = maxf(off, absf(curve.flat.y + curve.rise * run * run - arena.ground(at)))
	_t.check("the shader's bowl is the bowl the ball rides on", off < 0.05, "worst %.3f m" % off)
	_lens(boss)
	_rim(boss)
	_beyond(boss)
	_game.free()
	quit(_t.verdict())


func _lens(boss) -> void:
	var view = boss.works.get_node("Sightline")
	var arena = boss.arena
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var worst := INF
	var where := ""
	var views := 0
	for r in [30.0, 44.0, 49.0, 54.0, 58.0]:
		var ball: Vector3 = arena.point_at(0.8, r, 1.05)
		for turn in range(0, 360, 20):
			for pitch in [-35.0, -12.0, 0.0, 15.0]:
				lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(turn), 0.0))
				lens.global_position = ball + lens.global_basis.z * 8.5
				view.clear_view(lens, ball)
				if T.plant_active("--plant-sunk-lens"):
					lens.global_position.y -= 0.6
				var gap: float = lens.global_position.y - arena.ground(lens.global_position)
				views += 1
				if gap < worst:
					worst = gap
					where = "r %.0f turn %d pitch %.0f" % [r, turn, pitch]
	_t.check("the lens stays above the bank", worst > 0.3, "%d views, lowest %.2f m at %s" % [views, worst, where])
	lens.free()


# High on the bank there is no room behind the ball. The lens may stand outside the rim there, and
# then the lip opens like a mast; from inside, no bank lies between the lens and the ball.
func _rim(boss) -> void:
	var view = boss.works.get_node("Sightline")
	var arena = boss.arena
	var bank: MeshInstance3D = arena.find_child("Bank", true, false)
	var mesh: TriangleMesh = bank.mesh.generate_triangle_mesh()
	var to_bank := bank.global_transform.affine_inverse()
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var hidden := 0
	var opened := 0
	var views := 0
	for r in [50.0, 54.0, 56.0, 58.0, 59.0]:
		var ball: Vector3 = arena.point_at(2.0, r, 1.05)
		for turn in range(0, 360, 20):
			for pitch in [-25.0, -12.0, 0.0]:
				lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(turn), 0.0))
				lens.global_position = ball + lens.global_basis.z * 8.5
				view.clear_view(lens, ball)
				views += 1
				var crossed: bool = not mesh.intersect_segment(to_bank * lens.global_position,
					to_bank * ball.lerp(lens.global_position, 0.15)).is_empty()
				if crossed and view.looking_in() and not T.plant_active("--plant-shut-lip"):
					opened += 1
				elif crossed:
					hidden += 1
	_t.check("the bank never hides a ball at the rim", hidden == 0 and opened > 0,
		"%d views, %d hidden, %d through the open lip" % [views, hidden, opened])
	lens.global_position = arena.point_at(2.0, 40.0, 6.0)
	view.clear_view(lens, arena.point_at(2.0, 34.0, 1.05))
	_t.check("the bank is whole again once the lens is back inside", not view.looking_in(), "")
	lens.free()


# A lens outside the rim may stand below the yard deck or behind a stand. Whatever cuts its line to the
# ball there has to wear the shared see-through paint, or the picture goes black.
func _beyond(boss) -> void:
	var arena = boss.arena
	var deck: Node = arena.get_node_or_null("ArenaBowlDress/FleetYard/YardDeck")
	if T.plant_active("--plant-blind-deck") and deck != null:
		for i in deck.mesh.get_surface_count():
			deck.set_surface_override_material(i, StandardMaterial3D.new())
	var near := []
	for part: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree() or boss.ship.is_ancestor_of(part):
			continue
		var box: AABB = arena.global_transform.affine_inverse() * part.global_transform * part.get_aabb()
		if box.end.y > arena.BANK_H:
			near.append({"part": part, "tris": part.mesh.generate_triangle_mesh(), "to": part.global_transform.affine_inverse(), "opens": _opens(part)})
	var view = boss.works.get_node("Sightline")
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var views := 0
	var under := 0
	var blind := {}
	for degrees in range(0, 360, 10):
		var angle := deg_to_rad(degrees)
		var out: Vector3 = arena.dir(angle)
		for lift in [1.05, 3.0, 5.0]:
			var ball: Vector3 = arena.point_at(angle, 58.8, lift)
			for turn in [-45.0, 0.0, 45.0]:
				for pitch in [-22.0, -8.0, 0.0, 12.0]:
					lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), atan2(out.x, out.z) + deg_to_rad(turn), 0.0))
					lens.global_position = ball + lens.global_basis.z * 8.5
					view.clear_view(lens, ball)
					if arena.radius_of(lens.global_position) < arena.BANK_R:
						continue
					views += 1
					var crossed := false
					for row in near:
						if row.tris.intersect_segment(row.to * lens.global_position, row.to * ball.lerp(lens.global_position, 0.15)).is_empty():
							continue
						crossed = crossed or row.part == deck
						if not row.opens:
							blind[String(row.part.name)] = blind.get(String(row.part.name), 0) + 1
					under += int(crossed)
	_t.check("everything behind the rim opens for a lens out there", blind.is_empty() and under > 0,
		"%d views, %d through the deck, blind: %s" % [views, under, blind])
	lens.free()


func _opens(part: MeshInstance3D) -> bool:
	for i in part.mesh.get_surface_count():
		var paint := part.get_active_material(i) as ShaderMaterial
		if paint == null or not "chase_clearance" in paint.shader.code:
			return false
	return true
