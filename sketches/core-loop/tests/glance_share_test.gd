# smoke: solo timeout=300s fixed-fps=90
extends SceneTree

# What a pack's ordinary blow costs a ball at speed (LandingBook.glance_share, DamageRule.at_pace), on the real game.
# With a share of 0 it glances off for nothing. With a share it costs that part of what a slow ball pays: in health and
# in what armour and health pay together. It takes no speed either way, and two inside the stage's gap cost once.
# It says "glanced" only when it cost nothing.
# Whatever hurts the ball, `hull` in player_blow is the health really taken and `armoured` what armour paid: sound and
# picture go by `hull`.
# PLANT --plant-no-share -> [share 0.25, no armour: that part of the health is taken]
# PLANT --plant-tells-a-whole-hit -> [share 0.25, no armour: the blow names that health]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const ChallengeDials := preload("res://src/core/challenge_dials.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const SLOW := 0.5
const FAST := 1.4

var _t := T.new("glance_share_test")
var _game
var _hitter: Node3D
var _told := {}
var _glances := 0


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
	_hitter = yard.pack[0]
	_hitter.set_physics_process(false)
	_game.events.player_blow.connect(func(blow):
		_told = blow.duplicate()
		if T.plant_active("--plant-tells-a-whole-hit") and not blow.marked:
			_told.hull = DamageRule.ordinary(LandingBook.hit_share(_game.run.stage)))
	_game.events.blow_glanced.connect(func(_from): _glances += 1)
	for armour in [false, true]:
		var with := "with armour" if armour else "no armour"
		var whole := await _blow(SLOW, 0.0, armour)
		_t.check("%s: a slow ball pays" % with, whole.health > 0.0 and whole.lost > 0.0, str(whole))
		for share in [0.0, 0.25, 0.4]:
			var label := "share %.2f, %s: " % [share, with]
			var fast := await _blow(FAST, share, armour)
			_t.near(label + "that part of the health is taken", fast.health, whole.health * share, 0.01)
			_t.near(label + "and of what armour and health pay together", fast.lost, whole.lost * share, 0.01)
			_names_it(label, fast)
			_t.check(label + "health goes only for a share", (fast.hull > 0.0) == (share > 0.0), "%.2f" % fast.hull)
			_t.eq(label + "it glances only when it costs nothing", fast.glances, 1 if share == 0.0 else 0)
			_t.check(label + "the ball keeps its speed", fast.kept > 0.98, "%.3f" % fast.kept)
	var twice := await _blow(FAST, 0.25, false, 2)
	var once := await _blow(FAST, 0.25, false)
	_t.near("two blows inside the gap cost once", twice.health, once.health, 0.01)
	for armour in [false, true]:
		var with := "with armour" if armour else "no armour"
		var ways := {
			"boiling ground at speed": func(): _game.combat.boils.deal.call(9.0, Vector3.LEFT * 6.0),
			"a marked blow": func(): _game.run.big_hit("warden"),
			"the world": func(): _game.run.damage(7.0, "lightning"),
		}
		for way in ways:
			# No two marked blows land closer than the gap between them.
			for i in ceili(DamageRule.BIG_HIT_GAP_S * Engine.physics_ticks_per_second) + 1:
				await physics_frame
			var one := await _dealt(ways[way], FAST, 0.25, armour)
			_t.check("%s, %s: it costs something" % [way, with], one.paid > 0.0, str(one))
			_names_it("%s, %s: " % [way, with], one)
	for share in [0.25, 0.4]:
		var label := "share %.2f, armour takes all: " % share
		var none := await _dealt(func(): _hitter.hit_player.emit(9.0, Vector3.LEFT * 6.0), FAST, share, true, 1.0)
		_t.check(label + "armour pays and health does not", none.armoured > 0.0 and none.hull == 0.0, str(none))
		_names_it(label, none)
	ChallengeDials.reset()
	quit(_t.verdict())


func _names_it(label: String, one: Dictionary) -> void:
	_t.near(label + "the blow names that health", one.hull, one.health, 0.01)
	_t.near(label + "and what armour paid", one.armoured, one.paid - one.health, 0.01)


# One blow of the chaser's on a ball at `pace` cruising speeds.
func _blow(pace: float, share: float, armour: bool, times := 1) -> Dictionary:
	return await _dealt(func():
		for i in times:
			_hitter.hit_player.emit(9.0, Vector3.LEFT * 6.0), pace, share, armour)


# `takes` is the part of a hit that armour pays while it lasts.
func _dealt(deal: Callable, pace: float, share: float, armour: bool, takes := DamageRule.ARMOUR_SHARE) -> Dictionary:
	var asked := 0.0 if T.plant_active("--plant-no-share") else share
	ChallengeDials.set_overrides({"mobs.glance_share_by_stage": [asked, asked, asked, asked, asked, asked]})
	AttackBudget.reset_tree(self)
	var run = _game.run
	run.armor_mode = armour
	run.armour_share = takes
	run.grant_start_mass(400.0)
	run.hp = run.max_hp - 10.0
	var speed: float = pace * _game.ctx.tuning.f("cruise")
	_game.player.reset_to(_game.ctx.terrain.drop_point(-60.0, -80.0, 1.0), Vector3.RIGHT * speed)
	for i in 3:
		_game.player.set_velocity_now(Vector3.RIGHT * speed + Vector3.UP * _game.player.state.velocity.y)
		await physics_frame
	_told = {}
	_glances = 0
	var before: float = run.hp
	var scrap: float = run.mass
	var was: float = _game.player.planar_velocity().length()
	deal.call()
	var health: float = before - run.hp
	var paid: float = health + (scrap - run.mass) / run.scrap_per_hp
	await physics_frame
	await physics_frame
	return {"health": health, "paid": paid, "lost": float(_told.get("lost", 0.0)), "hull": float(_told.get("hull", 0.0)), "armoured": float(_told.get("armoured", 0.0)), "glances": _glances,
		"kept": _game.player.planar_velocity().length() / maxf(was, 0.1)}
