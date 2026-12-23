extends SceneTree
# smoke: fixed-fps=60
# A machine between lens and ball is cut open round the ball in a fight of any size, through the running game.
# Plant: -- --plant=crowd (only the crowd list is handed over, which is empty in a small fight)
# or --plant=apart (a part laid down far from its machine is not reported)
# or --plant=lens (a part gets the coat only on the line to the ball, not at the lens)
# or --plant=paint (the coat loses the glow mask and the layers over the paint).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const Intent := preload("res://src/movement/intent.gd")

var _t := T.new("clear_view_small_fight_test")
var _game
var _before: Enemy
var _others: Array[Enemy] = []


# Gets no machines while the fight is small.
class CrowdOnly extends Cover:
	func present(bodies: Array, eye: Vector3, ball: Vector3, radius: float, hulls: Array = []) -> void:
		super.present(bodies if bodies.size() > 8 else [], eye, ball, radius, hulls)


# Knows only the line to the ball.
class LineOnly extends Cover:
	func _at_lens(_box: AABB, _eye: Vector3) -> bool:
		return false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await process_frame
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.player.source = Intent.Scripted.new()
	_game.world.director.paused = true
	if T.plant_active("--plant=crowd"):
		_game.combat.view_cover = CrowdOnly.new()
	for i in 30:
		await physics_frame
	for e in get_nodes_in_group("enemy"):
		e.queue_free()
	await _wait(4, false)
	_t.check("The field is empty", _count() == 0, str(_count()))

	for size: int in [1, 8, 9]:
		await _fill(size)
		await _wait(6, true)
		_t.check("%d alive: the machine before the ball is open" % size, _count() == size and _open() > 0, "%d alive, %d parts open" % [_count(), _open()])
		await _wait(6, false)
		_t.check("%d alive: out of the way it is whole again" % size, _open() == 0, "%d parts open" % _open())

	# The rim of a plate says whether a hit breaks it. Its coat must say the same.
	var plates := _before.hull_parts().filter(func(part): return part.material_override is StandardMaterial3D and part.material_override.emission_texture != null)
	_t.check("The hammer has a plate with a lit rim", not plates.is_empty())
	for plate: MeshInstance3D in plates:
		var own: StandardMaterial3D = plate.material_override
		own.emission_enabled = true
		var source: StandardMaterial3D = own
		if T.plant_active("--plant=paint"):
			source = own.duplicate()
			source.emission_texture = null
			source.next_pass = null
		var edge := ModelKit.opened_pass(source.next_pass)
		_t.check("%s keeps its worn edge and its line while it is open" % plate.name, _passes(own.next_pass) == 2 and _passes(edge) == 2,
			"%d of its own, %d while open" % [_passes(own.next_pass), _passes(edge)])
		_t.check("%s: both layers open with the hole" % plate.name, edge != null and [edge, edge.next_pass].all(func(layer): return layer.shader.code.count("horde_sight_ball") > 1))
		var coat := ShaderMaterial.new()
		coat.shader = ModelKit.shared_archetype_material("foreground").shader
		Cover.copy_paint(coat, source)
		_t.check("%s lights only its rim while it is open" % plate.name, coat.get_shader_parameter("use_glow_mask") == true
			and coat.get_shader_parameter("glow_mask") == own.emission_texture, str(coat.get_shader_parameter("use_glow_mask")))

	var printed := StandardMaterial3D.new()
	printed.albedo_texture = Palette.stripe_texture(Color.YELLOW, Color.BLACK)
	printed.uv1_scale = Vector3(2.0, 3.0, 1.0)
	var over := ShaderMaterial.new()
	over.shader = ModelKit.shared_archetype_material("foreground").shader
	Cover.copy_paint(over, printed)
	_t.check("A picture laid on by UV stays where it is", over.get_shader_parameter("use_own_uv") == true
		and over.get_shader_parameter("own_uv") == Vector4(2.0, 3.0, 0.0, 0.0))
	printed.uv1_triplanar = true
	Cover.copy_paint(over, printed)
	_t.check("One laid on from three sides is not read by UV", over.get_shader_parameter("use_own_uv") == false)

	# Nine become eight while the one before the ball is open.
	await _wait(6, true)
	var open := _open()
	_others.pop_back().queue_free()
	var least := open
	var alive := 9
	for i in 20:
		await _wait(1, true)
		least = mini(least, _open())
		alive = _count()
	_t.check("Nine fall to eight: it stays open without a gap", alive == 8 and open > 0 and least == open, "%d alive, %d parts, fewest %d" % [alive, open, least])
	await _wait(6, false)
	_t.check("Nine fell to eight: out of the way it is whole again", _open() == 0, "%d parts open" % _open())
	# And the way up.
	await _wait(6, true)
	open = _open()
	_add_other()
	least = open
	for i in 20:
		await _wait(1, true)
		least = mini(least, _open())
	_t.check("Eight grow to nine: it stays open without a gap", _count() == 9 and open > 0 and least == open, "%d alive, %d parts, fewest %d" % [_count(), open, least])
	# The open one itself dies or is taken away.
	_before.queue_free()
	await _wait(6, false)
	_t.check("The open machine may leave the fight", _count() == 8, str(_count()))
	_before = null
	for kind: String in ["ramp_flipper", "pit_jaw"]:
		_apart(kind)
	_past_the_lens()
	quit(_t.verdict())


# The lens 6 m behind the ball, the part halfway, its machine 26 m off.
func _apart(kind: String) -> void:
	var body := _spawn(kind, Vector3(26, 2, 0))
	var part := body.find_child("RampPlate" if kind == "ramp_flipper" else "PitJawA", true, false) as MeshInstance3D
	if not _t.check("%s has its part" % kind, part != null):
		return
	var laid: Node3D = part if kind == "ramp_flipper" else part.get_parent()
	var ball: Vector3 = _game.player.shown_position()
	var eye := ball + Vector3(0, 0, 6)
	var cover := Cover.new()
	cover.present([body], eye, ball, 1.05)
	var folded := cover.covers(part)
	laid.top_level = true
	laid.global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), ball.lerp(eye, 0.5))
	if T.plant_active("--plant=apart"):
		# In the same place, but nobody says that it lies apart.
		var at := laid.global_transform
		laid.top_level = false
		laid.global_transform = at
	cover.present([body], eye, ball, 1.05)
	_t.check("%s: the part opens where it lies, its machine far away" % kind, cover.covers(part) and not folded)
	laid.global_position = ball + Vector3(20, 0, -20)
	cover.present([body], eye, ball, 1.05)
	_t.check("%s: out of the way it is whole again" % kind, not cover.covers(part))
	# At the lens, but beside the line to the ball: it fills the picture all the same.
	laid.global_position = eye + Vector3(0, 0, 1.5 + laid.global_basis.y.length())
	cover.present([body], eye, ball, 1.05)
	_t.check("%s: it opens at the lens too" % kind, cover.covers(part))
	cover.clear()
	body.queue_free()


# A large hull and a hammer pass close to the lens, across the line to the ball and out again.
func _past_the_lens() -> void:
	var ball: Vector3 = _game.player.shown_position()
	var eye := ball + Vector3(0, 0, 14)
	var hull := MeshInstance3D.new()
	hull.mesh = BoxMesh.new()
	hull.mesh.size = Vector3(4, 4, 1)
	hull.material_override = StandardMaterial3D.new()
	root.add_child(hull)
	var hammer := _spawn("miniboss", Vector3(60, 2, 0))
	for off: float in [3.7, 3.0]:
		_pass_by("hull %.1f m off" % off, hull, [hull], off, eye, ball)
		_pass_by("hammer %.1f m off" % off, hammer, hammer.hull_parts().filter(func(part): return is_instance_valid(part) and part is MeshInstance3D and part.is_visible_in_tree()), off, eye, ball)
	hull.queue_free()
	hammer.queue_free()


func _pass_by(who: String, mover: Node3D, parts: Array, off: float, eye: Vector3, ball: Vector3) -> void:
	var cover: Cover = LineOnly.new() if T.plant_active("--plant=lens") else Cover.new()
	mover.global_position = eye
	var front := -INF
	for part: MeshInstance3D in parts:
		front = maxf(front, (part.global_transform * part.get_aabb()).end.z - eye.z)
	var last := {}
	var most := 0.0
	var least := 1.0
	for i in 301:
		# 6 m/s at 60 pictures a second.
		mover.global_position = eye + Vector3(-15.0 + 0.1 * i, 0, -off - front)
		cover.present([mover] if mover is Enemy else [], eye, ball, 1.05, [] if mover is Enemy else parts)
		for part: MeshInstance3D in parts:
			var kept := _kept(part, eye) if cover.covers(part) else PackedFloat32Array()
			for at in 64:
				var now := kept[at] if not kept.is_empty() else 1.0
				most = maxf(most, absf(now - last.get([part, at], now)))
				least = minf(least, now)
				last[[part, at]] = now
	_t.check("%s: no spot changes by more than a fifth in one picture" % who, most <= 0.2 and least < 0.8, "most %.2f, least kept %.2f" % [most, least])
	_t.check("%s: once past, it is whole again" % who, parts.all(func(part): return not cover.covers(part)))
	cover.clear()


# What the coat's fade at the lens leaves of 64 spots on the side of its box towards the lens.
# The hole round the ball is not in it: its soft rim wanders over the part by design.
func _kept(part: MeshInstance3D, eye: Vector3) -> PackedFloat32Array:
	var box := part.global_transform * part.get_aabb()
	var out := PackedFloat32Array()
	for i in 64:
		var at := box.position + box.size * Vector3((i % 8) / 7.0, floorf(i / 8.0) / 7.0, 1.0)
		out.append(smoothstep(ModelKit.LENS_FADE.x, ModelKit.LENS_FADE.y, at.distance_to(eye)))
	return out


func _passes(from: Material) -> int:
	var n := 0
	while from != null:
		n += 1
		from = from.next_pass
	return n


func _count() -> int:
	return _game.combat.spatial_hash.size()


func _open() -> int:
	var n := 0
	if is_instance_valid(_before):
		for part: Variant in _before.hull_parts():
			if is_instance_valid(part) and _game.combat.view_cover.covers(part):
				n += 1
	return n


# Fills the field up to `size` machines, one of them for the place before the ball.
func _fill(size: int) -> void:
	if not is_instance_valid(_before):
		_before = _spawn("miniboss", Vector3(0, 2, 40))
	while _others.size() < size - 1:
		_add_other()
	await _wait(6, false)


func _add_other() -> void:
	_others.append(_spawn("chaser", Vector3(30.0 + 4.0 * _others.size(), 2, -30)))


func _spawn(kind: String, off: Vector3) -> Enemy:
	var at: Vector3 = _game.player.shown_position() + off
	at.y = _game.ctx.terrain.height(at.x, at.z) + 2.0
	var body := _game.ctx.spawner.spawn_enemy(kind, at) as Enemy
	# It stands where the test puts it.
	body.process_mode = Node.PROCESS_MODE_DISABLED
	return body


func _wait(pictures: int, in_the_way: bool) -> void:
	for i in pictures:
		_game.run.hp = _game.run.max_hp
		if is_instance_valid(_before):
			var eye: Vector3 = root.get_camera_3d().global_position
			var ball: Vector3 = _game.player.shown_position()
			var to := (eye - ball).normalized()
			_before.global_position = ball.lerp(eye, 0.5) if in_the_way else ball - to * 25.0
			_before.reset_physics_interpolation()
		await process_frame
