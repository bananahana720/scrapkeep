# smoke: solo timeout=180s fixed-fps=90 (one physics tick per frame on the sheet approach)
extends SceneTree

const Game = preload("res://src/game.gd")
const BotDriver = preload("res://tools/bot_driver.gd")
const Run = preload("res://src/core/run_state.gd")
const Reactor = preload("res://src/combat/warden_reactor.gd")
const Arena = preload("res://tests/posture_bands_reactor_test.gd")
const SimClock = preload("res://src/core/sim_clock.gd")
const Posture = preload("res://src/combat/boss_posture.gd")
const Combat = preload("res://src/combat/combat.gd")
const T = preload("res://tests/support/t.gd")
const RUN_SEED := 1
var t = T.new("park_reactor_boundary_test")

class Hands extends BotDriver:
	func _specials(_fight, _evading: bool) -> void: pass
	func _act(steer: Vector3, aim, delta: float, fight: Node3D = null, evade := true) -> void:
		super._act(steer, aim, delta, fight, evade)
		source.hold.erase("fire_held")

func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()

func _run() -> void:
	# Run small first on the fresh Jolt world; HeightMapShape3D's diagonal shifts the sheet foot by 5 um and small after grown otherwise misses 2.30 m by 1.2 mm.
	await _fight(Run.HEFT_CLASS_AT[0], "small")
	await _fight(Run.HEFT_CLASS_AT[2], "grown")
	quit(t.verdict())

func _fight(heft: float, label: String) -> Dictionary:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	# Wall grip's downforce can press the contact inside family-point reach.
	game.player.tuning.set_option("grip", "off")
	game.flow.force_warden = true
	# The Warden picks a sheet lane from the run seed, independently of the bot's steering.
	seed(RUN_SEED)
	game.run.run_seed_override = RUN_SEED
	var bot = Hands.new(game, "skipper", RUN_SEED)
	bot.start()
	game.run.grant_start_mass((heft - Run.HEFT_CLASS_AT[0]) / Run.HEFT_PER_MASS)
	for i in 40: await physics_frame
	var w = game.flow.warden
	w.spec.erase("sheet_dir")
	var sheet = w.mount_driver
	sheet.sheet_dir = Vector3.ZERO
	var dir: Vector3 = sheet._face_heading(w)
	var foot: Vector3 = w.home + dir * minf(BotDriver.RUNUP, Reactor.SHEET_RUN - BotDriver.RUNUP_EDGE)
	game.player.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z, game.player.tuning.RADIUS), Vector3.ZERO)
	var boundary: Array = []
	game.events.enemy_struck.connect(func(enemy, kind, force):
		if enemy != w or kind not in ["ram", "stomp", "slam"]: return
		var distance: float = game.player.ball_position().distance_to(w.family_point_at())
		if distance <= w.FAMILY_POINT_RADIUS + game.player.tuning.RADIUS or not sheet.sheet_live() or sheet.entered_sheet_cycle != sheet.gates_opened: return
		var pm = w.posture_model()
		var prior: float = float(pm.gain_in_frame) if Engine.get_physics_frames() == int(pm.gain_frame) else (float(sheet.paid_gain) if sheet.paid_cycle == sheet.gates_opened else 0.0)
		boundary.append({"kind": kind, "force": force, "before": w.posture(), "prior": prior, "heft": game.run.heft(), "colliding": game.player.body().get_colliding_bodies().has(w), "distance": distance, "entry": sheet.entered_sheet_cycle, "cycle": sheet.gates_opened, "live": sheet.sheet_live()}))
	for i in ceili(1.5 * Arena.EXPECT_GROWN_S * Engine.physics_ticks_per_second):
		bot.tick(1.0 / Engine.physics_ticks_per_second)
		await physics_frame
		if not boundary.is_empty(): break
	t.check(label + " observes a real solver boundary contact", not boundary.is_empty(), str(boundary))
	if not boundary.is_empty():
		var hit: Dictionary = boundary[0]
		t.check(label + " solver publication is live with current-cycle entry", hit.colliding and hit.live and hit.entry == hit.cycle and hit.distance > w.FAMILY_POINT_RADIUS + game.player.tuning.RADIUS, str(hit))
		var stage: Dictionary = game.ctx.stages.DEFS[game.run.stage - 1]
		var numbers: Dictionary = stage.get("posture", {})
		var strike: Array = Combat.STRIKE_DAMAGE[hit.kind]
		var punch: float = (float(strike[0]) + float(hit.force) * float(strike[1])) * float(hit.heft)
		var grown_punch: float = (float(strike[0]) + float(hit.force) * float(strike[1])) * Run.HEFT_CLASS_AT[2]
		var low: float = numbers.get("mult_min", Posture.MULT_MIN)
		var high: float = numbers.get("mult_max", Posture.MULT_MAX)
		# 2026-10-15 WT-PARK-BOT merge: the sheet ram uses the mount's own heft curve, not the stage's.
		var curve: float = Reactor.MOUNTED_POSTURE.heft_curve
		var plating: float = stage.warden_plating
		var full_expected: float = Posture.FULL / float(Reactor.MOUNTED_POSTURE.sheet_ram_breaks) * pow(clampf(punch / plating, low, high), curve) / pow(clampf(grown_punch / plating, low, high), curve)
		var expected: float = minf(maxf(0.0, full_expected - float(hit.prior)), maxf(0.0, Posture.FULL - float(hit.before)))
		t.check(label + " boundary solver contact has positive unpaid sheet gain", expected > 0.0, str(hit))
		t.near(label + " boundary solver contact receives class-scaled sheet gain", w.posture() - float(hit.before), expected)
	game.free()
	await physics_frame
	return {}
