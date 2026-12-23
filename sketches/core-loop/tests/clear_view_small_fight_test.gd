extends SceneTree
# smoke: fixed-fps=60
# A machine between lens and ball is cut open round the ball in a fight of any size, through the running game.
# Plant: -- --plant=crowd (only the crowd list is handed over, which is empty in a small fight).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Intent := preload("res://src/movement/intent.gd")

var _t := T.new("clear_view_small_fight_test")
var _game
var _before: Enemy
var _others: Array[Enemy] = []


# Gets no machines while the fight is small.
class CrowdOnly extends Cover:
	func present(bodies: Array, eye: Vector3, ball: Vector3, radius: float, hulls: Array = []) -> void:
		super.present(bodies if bodies.size() > 8 else [], eye, ball, radius, hulls)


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
	quit(_t.verdict())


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
