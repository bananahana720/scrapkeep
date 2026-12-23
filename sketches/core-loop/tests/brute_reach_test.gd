# smoke: solo timeout=600s fixed-fps=90
extends SceneTree

# The brute slams a circle round itself. It walks up until the ball is well inside, so a ball that stands is hit, by
# one of the crew and by a leader. A ball that rolls past 4 m away is hit too, and one that boosts 0.2 s after the
# mark appears is out in time.
# --part=stands, rolls or boosts runs one part, --who=crew or leader one of the two.
# PLANT --plant-old-reach -> [crew: a standing ball is hit within 9 s]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Rig := preload("res://tools/support/hit_rig.gd")
const T := preload("res://tests/support/t.gd")

const AT := Vector2(-20.0, -85.0)
const FROM_M := [6.0, 12.0]
const HIT_WITHIN_S := 9.0
# What it was before: it started from here, whatever its circle, and came no nearer than this.
const OLD_START := 6.5
const OLD_NEAR := 5.85

var _t := T.new("brute_reach_test")
var _game
var _begun := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.YARD_TABLE
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard = Yard.hook(_game, "one_chaser")
	_game.player.source = Intent.Scripted.new()
	while yard.pack.is_empty():
		await physics_frame
	var rig := Rig.new(_game)
	var ended := 0
	for crew in [true, false]:
		rig.crew = crew
		var who := "crew: " if crew else "leader: "
		if not _asked("--who=", "crew" if crew else "leader"):
			continue
		if _asked("--part=", "stands"):
			for far in FROM_M:
				_begun += 1
				await _stands(who, crew, far)
				ended += 1
		if _asked("--part=", "rolls"):
			_begun += 1
			var past := []
			for pace in [14.0, 20.0]:
				past.append_array(await rig.roll("plated_brute", "past", pace))
			var sum := Rig.count(past)
			_t.check(who + "a ball that rolls past 4 m away is hit", sum.fell >= 5 and sum.share >= 75.0, "%d of %d" % [sum.landed, sum.fell])
			ended += 1
		if _asked("--part=", "boosts"):
			_begun += 1
			var away := []
			for pace in [14.0, 20.0, 28.0]:
				away.append_array(await rig.roll("plated_brute", "past", pace, "boosts"))
			var sum := Rig.count(away)
			_t.check(who + "a ball that boosts is out in time", sum.fell >= 6 and sum.share <= 20.0, "%d of %d hit" % [sum.landed, sum.fell])
			ended += 1
	_t.check("every part ran to its end", _begun > 0 and ended == _begun, "%d of %d" % [ended, _begun])
	quit(_t.verdict())


func _asked(option: String, value: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(option):
			return arg.trim_prefix(option) == value
	return true


# Nobody touches the ball. How long until a slam has found it.
func _stands(who: String, crew: bool, far: float) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	await physics_frame
	AttackBudget.reset_tree(self)
	_game.run.set_max_hp(9999.0)
	var ground = _game.ctx.terrain
	_game.player.reset_to(ground.drop_point(AT.x, AT.y, 1.0))
	var rank: Dictionary = PackMuster.recruit("plated_brute") if crew else PackMuster.ranks(["plated_brute"])[0]
	var brute: Node3D = PackMuster.send(_game.ctx.spawner, rank, ground.drop_point(AT.x + far, AT.y, 2.4))
	brute.set_meta(AttackBudget.PACK_META, 1)
	if T.plant_active("--plant-old-reach"):
		brute.attack_range = OLD_START
		brute.keep_far = OLD_NEAR
	var hits := [0]
	brute.hit_player.connect(func(_amount, _shove): hits[0] += 1)
	var hz := Engine.physics_ticks_per_second
	var took := INF
	var empty := 0
	for i in roundi(20.0 * hz):
		await physics_frame
		if hits[0] > 0:
			took = i / float(hz)
			break
		empty = brute.slams
	var off: Vector3 = brute.global_position - _game.player.ball_position()
	print("brute_reach: %sfrom %.0f m, starts within %.2f m: hit after %.2f s, %d slams missed, stands %.1f m away" % [who, far,
		brute.attack_range, took, empty, Vector2(off.x, off.z).length()])
	_t.check("%sa standing ball is hit within %.0f s, from %.0f m" % [who, HIT_WITHIN_S, far], took <= HIT_WITHIN_S and empty == 0,
		"%.2f s, %d missed" % [took, empty])
