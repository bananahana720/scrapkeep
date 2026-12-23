# smoke: solo timeout=360s fixed-fps=120
extends SceneTree

# A ball that crawls along, as one does after a shove with no key held, is hit like one that stands still. The
# chaser comes from in front, from either side and from behind, alone and as one of a pack, and strikes when it
# likes. A ball that pushes off across the lane or turns off its line once the mark is down still gets out.
# --hz=60, 90 or 120 runs one tick rate.
# PLANT --plant-aims-where-it-is -> [60 Hz, crawling at 3.9 m/s: at least 8 of 10 lunges hit]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [2.0, 3.0, 3.9]
const FROM_DEG := [0.0, 90.0, 180.0, 270.0, 45.0]
const FROM_M := 8.0
const TRIES := 10
const HITS_LEAST := 8
# It crawls this long before anybody comes, and whoever comes has this long to strike.
const BEFORE_S := 1.2
const WATCH_S := 12.0
const PUSH_OFF := 9.0

var _t := T.new("crawling_ball_test")
var _game
var _hits := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.YARD_TABLE
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard = Yard.hook(_game, "one_chaser")
	_game.player.source = Intent.Scripted.new()
	while yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_game.run.events.player_hit.connect(func(_amount, source): _hits += int(source == "chaser"))
	var was := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		if not _asked(hz):
			continue
		Engine.physics_ticks_per_second = hz
		for speed in SPEEDS:
			var hit := 0
			var seen := PackedStringArray()
			for i in TRIES:
				var out := await _meet(speed, i, "crawls")
				hit += int(out == "hit")
				seen.append("%.0f deg%s %s" % [FROM_DEG[i % FROM_DEG.size()], " pack" if i >= FROM_DEG.size() else "", out])
			_t.check("%d Hz, crawling at %.1f m/s: at least %d of %d lunges hit" % [hz, speed, HITS_LEAST, TRIES], hit >= HITS_LEAST,
				"%d hit, %s" % [hit, seen])
		for way in ["pushes off", "turns off"]:
			var seen := PackedStringArray()
			for i in FROM_DEG.size():
				seen.append("%.0f deg %s" % [FROM_DEG[i], await _meet(SPEEDS[-1], i, way)])
			_t.check("%d Hz, a ball that %s during the warning gets out" % [hz, way],
				Array(seen).all(func(line: String) -> bool: return line.ends_with("missed")), "%s" % [seen])
	Engine.physics_ticks_per_second = was
	quit(_t.verdict())


func _asked(hz: int) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			return arg == "--hz=%d" % hz
	return true


# One chaser and one lunge: "hit", "missed", or what kept it from striking.
func _meet(speed: float, number: int, way: String) -> String:
	for group in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			node.free()
	AttackBudget.reset_tree(self)
	var hz := Engine.physics_ticks_per_second
	var player = _game.player
	var roll := Vector3.BACK * speed
	player.reset_to(_game.ctx.terrain.drop_point(YardMap.MIDDLE.x, YardMap.MIDDLE.y - 20.0, 1.0))
	for i in roundi(BEFORE_S * hz):
		_drive(player, roll)
		await physics_frame
	var at: Vector3 = player.ball_position() + Vector3.BACK.rotated(Vector3.UP, deg_to_rad(FROM_DEG[number % FROM_DEG.size()])) * FROM_M
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.8))
	enemy.hp = 1.0e6
	if number >= FROM_DEG.size():
		enemy.set_meta(AttackBudget.PACK_META, 900 + number)
	_hits = 0
	var warned := false
	for i in roundi(WATCH_S * hz):
		_drive(player, roll)
		await physics_frame
		if not is_instance_valid(enemy):
			return "gone"
		var state: String = enemy.state_name()
		var mark: Node3D = enemy.telegraph()
		if mark != null and not warned:
			warned = true
			if T.plant_active("--plant-aims-where-it-is"):
				var to: Vector3 = player.ball_position() - mark.center
				mark.dir = Vector3(to.x, 0.0, to.z).normalized()
				mark.length = Vector2(to.x, to.z).length() + 1.0
			var across: Vector3 = mark.dir.cross(Vector3.UP)
			if way == "pushes off":
				roll = across * PUSH_OFF * (1.0 if roll.dot(across) >= 0.0 else -1.0)
			elif way == "turns off":
				roll = _turned_off(roll, mark, player.ball_position())
		if _hits > 0:
			return "hit"
		if warned and mark == null:
			return "missed"
		if warned and state not in ["windup", "lunge"]:
			return "missed" if state == "recover" else state
	return "never struck"


# Across the lane by its nearer side, at the pace of a ball that is steered.
func _turned_off(roll: Vector3, mark: Node3D, ball: Vector3) -> Vector3:
	var across: Vector3 = mark.dir.cross(Vector3.UP)
	var off: float = (ball - mark.center).dot(across)
	return across * (1.0 if off >= 0.0 else -1.0) * maxf(roll.length(), 5.0)


func _drive(player, roll: Vector3) -> void:
	player.set_velocity_now(roll + Vector3.UP * player.state.velocity.y)
