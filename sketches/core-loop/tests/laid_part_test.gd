extends SceneTree
# smoke: fixed-fps=60
# The ramp plate and the pit jaw go thin while they stand between the lens and the ball: ball and danger ring can be
# read through them. Whole again when they are out of the way, without a flicker at the edge. Drawn, it also counts dots.
# Plant: -- --plant=solid (the part never thins), --plant=edge (one threshold instead of two) or --plant=rim (the rim
# stays over the ball too). Beaten in the middle of its attack nothing of a machine stays thin, and the jaws lie in the wreck.
# They fold while the ball lies or rolls between them, and it goes the way it goes with no machine there.
# Plant: -- --plant=catch (the folded jaws are solid).

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LaidPart := preload("res://src/combat/laid_part.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const PLATE := "res://assets/models/world_one/enemy_ramp_flipper.glb"
const JAW := "res://assets/models/world_two/enemy_pit_jaw.glb"
const BALL := Vector3(0.0, 1.05, -3.4)
const EYE := Vector3(0.0, 2.2, 5.6)
const TILT := 0.92

var _t := T.new("laid_part_test")
var _stage: Node3D
var _view: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_stage = Node3D.new()
	root.add_child(_stage)
	_view = Camera3D.new()
	_stage.add_child(_view)
	_look(EYE)
	_view.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.4, 0.0)
	_stage.add_child(sun)
	var plate := _part(PLATE, "RampPlate")
	var laid := LaidPart.new([plate], Vector2.ONE * 2.88, 0.22)
	for hz: int in [60, 90, 120]:
		_plate_cases(laid, plate, 1.0 / hz, hz)
	_lip()
	if AppShell.headless():
		print("headless: nothing is drawn, the dots are not counted")
	else:
		await _dots(laid, plate)
	_stage.free()
	await _in_the_fight()
	quit(_t.verdict())


func _part(path: String, part_name: String) -> MeshInstance3D:
	var model := (load(path) as PackedScene).instantiate()
	var part := model.find_child(part_name, true, false) as MeshInstance3D
	part.get_parent().remove_child(part)
	model.free()
	part.owner = null
	_stage.add_child(part)
	return part


func _look(from: Vector3) -> void:
	_view.look_at_from_position(from, BALL)


# Its near edge comes up, so the lens sees the underside.
func _tip(plate: MeshInstance3D, tilt: float) -> void:
	plate.global_transform = Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(0.0, 0.1, 0.0))


func _hold(laid: LaidPart, ball: Vector3, dt: float, seconds := 0.5) -> void:
	for i in ceili(seconds / dt):
		laid.step(not T.plant_active("--plant=solid"), ball, dt)


func _plate_cases(laid: LaidPart, plate: MeshInstance3D, dt: float, hz: int) -> void:
	_look(EYE)
	_tip(plate, 0.0)
	_hold(laid, BALL, dt)
	_t.near("%d Hz: flat on the ground it is whole" % hz, laid.kept(plate), 1.0, 0.001)
	_tip(plate, TILT)
	_hold(laid, BALL, dt, 0.13)
	_t.near("%d Hz: tipped up before the ball it is thin within an eighth of a second" % hz, laid.kept(plate), LaidPart.THIN, 0.001)
	# The far edge comes up and the ball lies behind it: the lens sees the upper side.
	_look(Vector3(0.0, 2.4, 6.5))
	_tip(plate, -0.9)
	laid.step(false, BALL, 9.0)
	_hold(laid, Vector3(0.0, 1.05, -4.5), dt)
	_t.near("%d Hz: it is thin with its far edge before the ball too" % hz, laid.kept(plate), LaidPart.THIN, 0.001)
	_hold(laid, Vector3(0.0, 1.05, 3.5), dt)
	_t.near("%d Hz: the ball on this side of it, it is whole" % hz, laid.kept(plate), 1.0, 0.001)
	# The lens trembles across the edge of the rule: the part must not come and go.
	_tip(plate, TILT)
	if T.plant_active("--plant=edge"):
		laid.above = Vector2.ONE * LaidPart.ABOVE.x
		laid.hold_s = 0.001
	var up := plate.global_basis.y
	var turns := 0
	var was := false
	for i in ceili(2.0 / dt):
		var over := LaidPart.ABOVE.x + 0.3 * sin(TAU * 2.0 * i * dt)
		_view.global_position = Vector3(6.0, 0.0, 7.0) + up * (over - Vector3(6.0, -0.1, 7.0).dot(up))
		_hold(laid, Vector3(16.0, 1.05, -6.0), dt, dt * 0.5)
		var thin := laid.kept(plate) < 0.6
		turns += int(thin != was)
		was = thin
	_t.check("%d Hz: a lens that trembles at the edge changes it once" % hz, turns == 1, "%d changes" % turns)
	laid.step(false, BALL, 9.0)
	_t.near("%d Hz: carried again it is whole" % hz, laid.kept(plate), 1.0, 0.001)


func _lip() -> void:
	_look(EYE)
	var lip := _part(JAW, "PitJawA")
	var laid := LaidPart.new([lip], Vector2(1.3, 2.18), 0.16, true)
	lip.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.06, -0.4))
	_hold(laid, BALL, 0.011)
	_t.near("a lip that lies open is whole", laid.kept(lip), 1.0, 0.001)
	lip.global_basis = Basis(Vector3.RIGHT, -0.94 * PI * 0.5)
	_hold(laid, BALL, 0.011)
	_t.near("the lip that shuts before the ball is thin", laid.kept(lip), LaidPart.THIN, 0.001)
	lip.free()


# Both machines attack a ball that lies still, and the lens looks at their part from below.
func _in_the_fight() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.world.director.paused = true
	for i in 30:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	var lens := Camera3D.new()
	root.add_child(lens)
	var start: Vector3 = game.player.shown_position()
	for row: Array in [["pit_jaw", "PitJawA"], ["ramp_flipper", "RampPlate"]]:
		# The attack before may have thrown it.
		game.player.reset_to(start)
		for i in 60:
			await physics_frame
		var at := start + Vector3(9.0, 0.0, 0.0)
		var machine: Node3D = game.combat.spawn_enemy(row[0], game.ctx.terrain.drop_point(at.x, at.z, 1.8))
		var part := machine.find_child(row[1], true, false) as MeshInstance3D
		var paint := part.get_active_material(0) as ShaderMaterial
		_t.check("%s wears the shader that can go thin from the start" % row[1], paint != null and paint.shader == LaidPart.SHADER)
		var least := 1.0
		var last := 1.0
		var laid_for := 0
		for i in 60 * 12:
			await process_frame
			lens.make_current()
			var laid := _laid_down(part, machine)
			var ball: Vector3 = game.player.shown_position()
			lens.global_position = part.global_position - part.global_basis.y.normalized() * 4.0 + (part.global_position - ball) * Vector3(1.0, 0.0, 1.0) if laid else ball + Vector3(0.0, 4.0, 8.0)
			var kept: Variant = part.get_instance_shader_parameter(&"kept")
			last = kept if kept != null else 1.0
			least = minf(least, last)
			laid_for += int(laid)
			if laid_for > 0 and not laid and last == 1.0:
				break
		_t.check("%s of a real attack goes thin and is whole again on its machine" % row[1], laid_for > 0 and least < 0.25 and last == 1.0, "laid %d pictures, least %.2f, last %.2f" % [laid_for, least, last])
		machine.queue_free()
		await physics_frame
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	for row: Array in [["pit_jaw", ["PitJawA", "PitJawB"], 0.0], ["pit_jaw", ["PitJawA", "PitJawB"], 20.0], ["ramp_flipper", ["RampPlate"], 20.0]]:
		await _beaten_while_thin(game, lens, start, row[0], row[1], row[2])
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false


func _beaten_while_thin(game: Node, lens: Camera3D, start: Vector3, kind: String, names: Array, speed: float) -> void:
	game.player.reset_to(start)
	for i in 60:
		await physics_frame
	var at := start + Vector3(9.0, 0.0, 0.0)
	var machine: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(at.x, at.z, 1.8))
	var parts := names.map(func(one: String) -> Node: return machine.find_child(one, true, false))
	var thin := false
	for i in 60 * 12:
		await process_frame
		lens.make_current()
		var laid := _laid_down(parts[0], machine)
		var ball: Vector3 = game.player.shown_position()
		lens.global_position = parts[0].global_position - parts[0].global_basis.y.normalized() * 4.0 + (parts[0].global_position - ball) * Vector3(1.0, 0.0, 1.0) if laid else ball + Vector3(0.0, 4.0, 8.0)
		thin = laid and _kept(parts[0]) < 0.25
		if thin:
			break
	_t.check("%s: its part is thin and apart from it" % kind, thin)
	var middle: Vector3 = game.ctx.terrain.drop_point(parts[0].global_position.x, parts[0].global_position.z, 1.05)
	game.player.reset_to(middle, Vector3.RIGHT * speed)
	machine.take_damage(machine.hp + 99999.0)
	if T.plant_active("--plant=catch"):
		var solid := StaticBody3D.new()
		var ball_shape := CollisionShape3D.new()
		ball_shape.shape = SphereShape3D.new()
		solid.add_child(ball_shape)
		parts[0].add_child(solid)
	_t.check("%s: beaten there, its part is whole at once" % kind, parts.all(func(part: Node) -> bool: return _kept(part) == 1.0), str(parts.map(_kept)))
	if OffShift.manner_of(kind) == "":
		return
	var way: Array = await _way_of(game.player)
	var left := OffShift.standing(self)
	_t.check("%s: it stays as a wreck" % kind, left.size() == 1)
	var lie := left.size() == 1
	for part: Variant in parts:
		lie = lie and is_instance_valid(part) and left[0].is_ancestor_of(part) and part.is_visible_in_tree() and not _laid_down(part, left[0]) and _kept(part) == 1.0
	_t.check("%s: and all it bites with lies in the wreck" % kind, lie)
	OffShift.clear(self)
	for i in 5:
		await physics_frame
	game.player.reset_to(middle, Vector3.RIGHT * speed)
	var free: Array = await _way_of(game.player)
	var off := 0.0
	for i in way.size():
		off = maxf(off, way[i].distance_to(free[i]))
	_t.check("%s: the ball between its jaws at %.0f m/s is neither pushed nor caught" % [kind, speed], off < 0.05, "%.3f m off its way at the most, it went %.1f m" % [off, way[-1].distance_to(way[0])])


# Where the ball is in each step of the second and a half in which the wreck goes down.
func _way_of(player: Node) -> Array:
	var way := []
	for i in 90:
		await physics_frame
		way.append(player.shown_position())
	return way


func _kept(part: GeometryInstance3D) -> float:
	var kept: Variant = part.get_instance_shader_parameter(&"kept")
	return kept if kept != null else 1.0


# A drawn lip hangs one node deeper than one that is not drawn.
func _laid_down(part: Node3D, machine: Node3D) -> bool:
	var at := part
	while at != null and at != machine:
		if at.top_level:
			return true
		at = at.get_parent() as Node3D
	return false


# A red disc for the danger ring and a white ball, seen past a plate that stands up before them.
func _dots(laid: LaidPart, plate: MeshInstance3D) -> void:
	_look(EYE)
	_tip(plate, TILT)
	var ball := SphereMesh.new()
	ball.radius = 1.05
	ball.height = 2.1
	var ring := CylinderMesh.new()
	ring.top_radius = 3.6
	ring.bottom_radius = 3.6
	ring.height = 0.02
	_mark(ball, BALL, Color.WHITE)
	_mark(ring, Vector3(0.0, 0.02, 0.0), Color.RED)
	plate.visible = false
	var bare := await _shot()
	plate.visible = true
	laid.step(false, BALL, 9.0)
	var solid := await _shot()
	_hold(laid, BALL, 0.011)
	var thin := await _shot()
	var all := [0, 0]
	var seen := [0, 0, 0, 0]
	var drawn := 0
	for y in bare.get_height():
		for x in bare.get_width():
			var dot := bare.get_pixel(x, y)
			var which := 0 if dot.r > 0.9 and dot.g > 0.9 else (1 if dot.r > 0.9 and dot.g < 0.1 else -1)
			drawn += int(thin.get_pixel(x, y) != dot)
			if which >= 0:
				all[which] += 1
				seen[which] += int(solid.get_pixel(x, y).is_equal_approx(dot))
				seen[which + 2] += int(thin.get_pixel(x, y).is_equal_approx(dot))
	var said := "ball %d of %d, solid %d; ring %d of %d, solid %d; plate still drawn on %d" % [seen[2], all[0], seen[0], seen[3], all[1], seen[1], drawn]
	# Of the ring only the dots behind the solid plate count: most of it lies on this side.
	var behind: int = all[1] - seen[1]
	_t.check("the solid plate hides the ball and a part of the ring here", seen[0] < all[0] * 0.5 and behind > 5000, said)
	_t.check("through the thin one most of the ball and of the hidden ring is seen", seen[2] > all[0] * 0.6 and seen[3] - seen[1] > behind * 0.6, said)
	_t.check("the plate still reads as a plate", drawn > 300, said)
	await _rim_over_ball(plate)


# From one of these heights the rim lies right across the ball.
func _rim_over_ball(plate: MeshInstance3D) -> void:
	var least := {false: 1.0, true: 1.0}
	for step in 12:
		_look(Vector3(0.0, 1.0 + 0.4 * step, 5.6))
		plate.visible = false
		var bare := await _shot()
		plate.visible = true
		for knows: bool in least:
			ModelKit.set_ball_silhouette(BALL, 1.05 if knows and not T.plant_active("--plant=rim") else 0.0)
			var shot := await _shot()
			var all := 0
			var seen := 0
			for y in bare.get_height():
				for x in bare.get_width():
					var dot := bare.get_pixel(x, y)
					if dot.r > 0.9 and dot.g > 0.9:
						all += 1
						seen += int(shot.get_pixel(x, y).is_equal_approx(dot))
			least[knows] = minf(least[knows], seen / maxf(all, 1.0))
	ModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	_t.check("where the rim crosses the ball it goes thin too", least[true] > 0.72 and least[true] > least[false] + 0.05,
		"of the ball at least %.2f is seen, with a whole rim %.2f" % [least[true], least[false]])


func _mark(mesh: Mesh, at: Vector3, tone: Color) -> void:
	var mark := MeshInstance3D.new()
	mark.mesh = mesh
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = tone
	mark.material_override = paint
	_stage.add_child(mark)
	mark.global_position = at


func _shot() -> Image:
	for i in 3:
		await process_frame
	return root.get_texture().get_image()
