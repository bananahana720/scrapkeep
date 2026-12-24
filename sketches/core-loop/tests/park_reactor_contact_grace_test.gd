# smoke: solo fixed-fps=90 timeout=180s
extends SceneTree

const Game := preload("res://src/game.gd")
const Posture := preload("res://src/combat/boss_posture.gd")
const Warden := preload("res://src/combat/warden.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("park_reactor_contact_grace_test")
var game
# Where each of them hangs when it is not the Dam.
const ELSEWHERE := {"swarm": "headframe", "mind": "spires", "reactor": "flume"}


func _initialize() -> void:
	_run.call_deferred()


# One ride pays for one piece. A ball that stays on the drum after its hit takes nothing more until it rides again.
func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	var w = game.flow.warden
	var d = w.mount_driver
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	p.reset_to(game.ctx.terrain.drop_point(0, 520, 1.05))
	game.ctx.spawner.strike(w, "ram", 1.0)
	for tick in hz * 5:
		if d.sheet_live():
			break
		await physics_frame
	var foot: Vector3 = d.foot(w)
	p.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z + 1.0, 1.05), Vector3.BACK * 24.0)
	for tick in hz * 3:
		await physics_frame
		if w.chunks_left() < 3:
			break
	t.eq("the ride takes one piece", w.chunks_left(), 2)
	var touched := 0
	for tick in hz * 2:
		var core: Vector3 = w.family_point_at()
		p.reset_to(core, Vector3.BACK * 24.0)
		await physics_frame
		touched += int(p.shown_position().distance_to(w.family_point_at()) <= Dam.CORE_RADIUS + p.tuning.RADIUS)
	t.check("the ball stays on the drum", touched >= hz, str(touched))
	t.eq("the same visit takes no second piece", w.chunks_left(), 2)
	t.eq("the winch has no guard that fills or drains", w.posture(), 0.0)
	_other_families()
	await physics_frame
	game.free()
	quit(t.verdict())


# The Dam's own rules stay on the Dam: the swarm and the mind keep a body and a guard that drains, the Flume its pump.
# PLANT --plant-no-drain -> [outside the Dam keeps its guard's drain]
func _other_families() -> void:
	for family in ["swarm", "mind", "reactor"]:
		var other := Warden.new()
		game.add_child(other)
		other.setup(game.player, game.ctx.terrain, game, Callable(game.flow, "in_play"), 1.0, {"family": family,
			"mounting": ELSEWHERE[family], "variant": "meltdown" if family == "reactor" else "",
			"fleet": game.ctx.spawner.fleet if family == "reactor" else null, "park_landmark": true, "anchor": [0, 22, 590],
			"harpoon_anchor": true})
		if family != "reactor":
			t.check(family + " outside the Dam keeps its body",
				Array(other.get_shape_owners()).any(func(owner): return not other.is_shape_owner_disabled(owner)))
			if T.plant_active("--plant-no-drain"):
				other.posture_model().drain_rate_scale = 0.0
			other.posture_model().apply({"contact": true, "gain": 40.0}, 1)
			other.posture_model().step(Posture.DRAIN_DELAY + 0.5)
			t.eq(family + " outside the Dam keeps its guard's drain", other.posture(), 40.0 - Posture.DRAIN_RATE * 0.5)
		else:
			t.check("the Flume's Warden is a pump", other.mount_driver is Pump)
		t.check(family + " outside the Dam has another driver", not other.mount_driver is Dam)
		t.check(family + " outside the Dam has another guard", not other.posture_model() is Dam.GatePosture)
		other.queue_free()
