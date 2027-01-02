# smoke: solo timeout=300s fixed-fps=15
# slow: every trick is waited for once in each place, and each place shut another way out before.
extends SceneTree

# guards: src/combat/elite_affixes.gd laid
# guards: src/combat/enemy.gd _trick_laid
# guards: src/combat/sight.gd can_roll
# PLANT --plant-blind -> [cave_tremor of a hooker, a wall behind: the ball that follows the arrow gets out]
# PLANT --plant-turn-back -> [cave_tremor of a hooker, in the open, rolling at it: the ball that follows the arrow gets out]
# PLANT --plant-small-ring -> [cave_tremor of a hooker, a wall behind: a ball that stands, or goes another way, is hit]
# PLANT --plant-climb -> [cave_tremor of a hooker, on a bank: the ball that follows the arrow gets out]
#
# The mark of an elite's trick lies on the ball and leaves one way out. A ball that starts from its brakes SEEN_S after the
# mark and steers where the arrow points gets out of it without a boost: in the open, with a wall behind it or beside it,
# and in a corner. One that stands is hit, and so is one that goes as far any other way out of a light machine's mark.
# On a bank with the machine below it, the way back is a climb that a ball is not up in time: another way is open there.
# A ball that already rolls has its way out ahead of it, or as near to its roll as one is open.
# The armoured machine stands so near that its body shuts the way at it. `--all` plays every trick in every place.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Affixes := preload("res://src/combat/elite_affixes.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")
const T := preload("res://tests/support/t.gd")
const SEEN_S := 0.35
const WAIT_S := 3.0
# From the ball's middle to a wall: it does not quite touch it.
const WALL_M := 1.1
# Where the walls stand, as angles from the way back.
const PLACES := {
	"in the open": [],
	"a wall behind": [0.0],
	"a wall beside it": [PI * 0.5],
	"in a corner": [-PI * 0.25, PI * 0.25],
	"in a dead end that opens aslant": [-PI * 0.75, -PI * 0.25, PI * 0.75],
}
# A bank of the first park that rises by about 18 degrees, and the way up it.
const BANK := Vector2(129.6, -391.0)
const BANK_UP := Vector3.FORWARD
# Speeds straight at the machine, in the open.
const ROLLS: Array[float] = [3.0, 5.0, 8.0]
# A planted play goes red in one case, so it plays that one alone.
const PLANTED_CASE := {
	"--plant-blind": "cave_tremor of a hooker, a wall behind",
	"--plant-turn-back": "cave_tremor of a hooker, in the open, rolling at it",
	"--plant-small-ring": "cave_tremor of a hooker, a wall behind",
	"--plant-climb": "cave_tremor of a hooker, on a bank",
}

var game: Game
var t := T.new("elite_ways_out_test")
var ball := Vector3.ZERO
var back := Vector3.FORWARD.rotated(Vector3.UP, 0.3)
var walls: Array[Node] = []


func _initialize() -> void:
	if t.refused:
		return
	PlantLines.lay({"--plant-climb": ["res://src/combat/elite_affixes.gd", "if climbs > CLIMB:", "if false:"]})
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.trim_prefix("--hz="))
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or game.combat == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	game.flow.choose_class(0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	@warning_ignore("unsafe_method_access")
	ball = game.ctx.terrain.drop_point(169.0, 481.0, 1.05)
	await _cases()
	_clear()
	game.free()
	quit(t.verdict())


func _cases() -> void:
	var all := OS.get_cmdline_user_args().has("--all")
	for id: String in Affixes.ROWS:
		var row := Affixes.row(id)
		if row.has("lean") or row.has("aside"):
			for place: String in PLACES:
				# A wall beside the ball shuts only the way of a mark that leaves one there.
				if not id in Affixes.IDS and (all or row.has("aside") or not place in ["a wall beside it", "in a dead end that opens aslant"]):
					await _case(id, "hooker", place)
				if all or place == "in a corner" or (id == "arc_fence" and place == "a wall behind"):
					await _case(id, "plated_brute", place)
			if row.has("lean") and not id in Affixes.IDS and row.telegraph != Affixes.Threat.Type.LANE:
				for speed: float in ROLLS:
					await _case(id, "hooker", "in the open", speed)
	@warning_ignore("unsafe_method_access")
	ball = game.ctx.terrain.drop_point(BANK.x, BANK.y, 1.05)
	back = BANK_UP
	for id: String in Affixes.ROWS:
		if Affixes.row(id).has("lean") and not id in Affixes.IDS:
			await _case(id, "hooker", "on a bank")


func _clear() -> void:
	for group: String in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			node.free()
	for wall: Node in walls:
		wall.free()
	walls.clear()
	AttackBudget.reset_tree(self)


func _wall(out: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24.0, 8.0, 0.6)
	shape.shape = box
	body.add_child(shape)
	body.collision_layer = 1
	root.add_child(body)
	body.global_transform = Transform3D(Basis.looking_at(out), ball + out * (WALL_M + 0.3))
	walls.append(body)


func _carrier(id: String, kind: String) -> Node3D:
	var from := ball - back * (4.8 if kind == "plated_brute" else 11.0)
	@warning_ignore("unsafe_method_access")
	var carrier: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(from.x, from.z, 1.8))
	@warning_ignore("return_value_discarded")
	Affixes.apply_to_enemy(carrier, id, int(Affixes.row(id)["biome"]))
	@warning_ignore("unsafe_method_access")
	carrier.take_rank({"size": PackMuster.size_of(kind, true), "lead": true})
	@warning_ignore("unsafe_property_access")
	carrier.walk_speed = 0.0
	@warning_ignore("unsafe_property_access", "unsafe_method_access")
	carrier.world_root.set_meta(AttackBudget.OFF_META, true)
	if kind == "plated_brute":
		@warning_ignore("unsafe_method_access")
		carrier.trigger_affix_warn(ball - carrier.global_position)
	else:
		# Its own attacks stay out of this.
		@warning_ignore("unsafe_property_access")
		carrier.attack_range = 0.0
	return carrier


func _case(id: String, kind: String, place: String, rolls := 0.0) -> void:
	var said := "%s of a %s, %s%s" % [id, kind, place, "" if rolls == 0.0 else ", rolling at it" if rolls == ROLLS[0] else ", rolling at it with %d m/s" % rolls]
	for flag: String in PLANTED_CASE:
		if T.plant_active(flag) and said != PLANTED_CASE[flag]:
			return
	_clear()
	@warning_ignore("unsafe_method_access")
	game.run.set_max_hp(99999.0)
	@warning_ignore("unsafe_method_access")
	game.player.reset_to(ball)
	game.player.source.hold = {"brake_held": true}
	for angle: float in PLACES.get(place, []):
		_wall(back.rotated(Vector3.UP, angle))
	for frame in 10:
		await physics_frame
	var carrier := _carrier(id, kind)
	var hits := []
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	carrier.hit_player.connect(func(amount: float, _shove: Vector3) -> void: hits.append(amount))
	var rate := Engine.physics_ticks_per_second
	var mark: Variant = null
	var age := 0
	var start := Vector3.ZERO
	var end := Vector3.ZERO
	var stood := false
	var others := []
	for frame in int(WAIT_S * rate):
		@warning_ignore("unsafe_method_access")
		game.camera.snap(Vector3.FORWARD)
		if mark == null and rolls != 0.0:
			@warning_ignore("unsafe_method_access")
			game.player.reset_to(ball, -back * rolls)
			game.player.source.hold = {}
		await physics_frame
		if not is_instance_valid(carrier):
			break
		if mark == null:
			@warning_ignore("unsafe_method_access")
			mark = carrier.telegraph() if kind == "plated_brute" else carrier.elite_mark()
			if mark == null:
				continue
			hits.clear()
			@warning_ignore("unsafe_method_access")
			start = game.player.ball_position()
			if T.plant_active("--plant-blind") and Affixes.row(id).has("lean"):
				mark.center = start - back * mark.radius * float(Affixes.row(id)["lean"])
			if T.plant_active("--plant-turn-back") and rolls > 0.0:
				mark.center = start - back * mark.radius * float(Affixes.row(id)["lean"])
			if T.plant_active("--plant-small-ring"):
				mark.radius *= 0.6
		@warning_ignore("unsafe_property_access", "unsafe_method_access")
		if not is_instance_valid(mark) or mark.is_queued_for_deletion() or (kind == "plated_brute" and carrier.phase != carrier.Phase.WARN):
			break
		age += 1
		@warning_ignore("unsafe_method_access")
		end = game.player.ball_position()
		# The mark lies still, so what holds now holds when it lands.
		@warning_ignore("unsafe_method_access")
		stood = mark.contains(start)
		var gone := (end - start).slide(Vector3.UP)
		@warning_ignore("unsafe_method_access")
		others = [PI * 0.5, PI, PI * 1.5].filter(func(turn: float) -> bool: return not mark.contains(start + gone.rotated(Vector3.UP, turn)))
		if age > int(SEEN_S * rate):
			@warning_ignore("unsafe_method_access")
			_steer(game.combat.near_miss.escape().get("dir", Vector3.ZERO), (end - start).normalized())
	await _after()
	_judge(said, id, rolls, age, stood, others, hits, start, end, kind)
	if is_instance_valid(carrier):
		carrier.free()


# The pilot's hand: along the arrow, and on as it went once there is none.
func _steer(arrow: Vector3, went: Vector3) -> void:
	var way := went if arrow == Vector3.ZERO else arrow
	game.player.source.hold = {"move": Vector2(way.x, -way.z)}


# What goes on between the blow and the verdict.
func _after() -> void:
	await physics_frame


func _judge(said: String, _id: String, rolls: float, age: int, stood: bool, others: Array, hits: Array, start: Vector3, end: Vector3, kind: String) -> void:
	@warning_ignore("return_value_discarded")
	t.check("%s: the ball that follows the arrow gets out" % said, age > 0 and hits.is_empty(),
		"%d ticks, hits %s, it went %s" % [age, hits, (end - start).rotated(Vector3.UP, -0.3).snappedf(0.1)])
	if rolls > 0.0:
		return
	# The bank bends the ball's path downhill, so the same path turned round is no way that a ball takes there.
	@warning_ignore("return_value_discarded")
	t.check("%s: a ball that stands, or goes another way, is hit" % said, stood and (others.is_empty() or kind == "plated_brute" or back == BANK_UP),
		"stands %s, ways that miss %s" % [stood, others])
