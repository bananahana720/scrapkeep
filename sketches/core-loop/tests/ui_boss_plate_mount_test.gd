# smoke: fixed-fps=60 (the camera settles on frames; on a busy machine the wall clock ran ahead of it)
extends SceneTree

const BossPlate := preload("res://src/ui/boss_plate.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Fisher := preload("res://src/combat/rogue_fisher.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const T := preload("res://tests/support/t.gd")

# The HUD seats the boss plate itself (LEGIBILITY section 4):
# - on the slice, striking the posture Warden engages it and the plate goes up top-centre,
#   bound to that Warden, with the objective plate beside it;
# - a retry takes it down, and engaging again puts it back;
# - breaking the Warden takes it down;
# - while a Warden's bar is up no sign that names a price or a stake is seated, and any other sign is;
# - a rogue machine that comes down to fight with the slot free puts the plate up in the Rogue's hand
#   (while it only stands there, awake and far off, there is none), stencilled with its crew number; an engaged Warden takes the plate from it and the
#   rogue does not take it back; the rogue's leaving and its death take its plate down.

const LEAVES_WITHIN_S := 25

var _t := T.new("ui_boss_plate_mount_test")
# F6 2026-10-04: the local plating row is gone; every Warden gets a plate.

var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _start(table: String) -> Node3D:
	_game = Game.new()
	_game.test_mode = true
	if table != "":
		_game.table = table
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(36)
	_game.run.set_max_hp(99999.0)
	return _game.flow.warden


func _plates() -> Array:
	return _game.hud.get_children().filter(func(child): return child is BossPlate)


func _strike(warden: Node3D) -> void:
	_game.ctx.spawner.strike(warden, "ram", 1.0)
	await _frames(2)


# Which of three signs gets a seat, each alone beside the ball in front of the camera.
func _seated_signs() -> Array:
	ClearScreen.hold_ball(_game)
	await _frames(3)
	var ball: Vector3 = _game.player.shown_position()
	var ahead: Vector3 = -_game.camera.cam.global_basis.z.slide(Vector3.UP).normalized()
	var anchor := Node3D.new()
	_game.add_child(anchor)
	anchor.global_position = ball + ahead * 4.0 + Vector3.UP * 2.0
	var seated := []
	for kind: String in ["plain", "price", "stake"]:
		var prompt := WorldPrompt.new()
		match kind:
			"plain": prompt.set_parts("Relay")
			"price": prompt.set_parts("Fabricator", "40 cogs")
			"stake": prompt.set_stakes({"reward_kind": "maker", "cogs": 30})
		prompt.attach(anchor, Vector3.ZERO, 200.0)
		anchor.add_child(prompt)
		_game.hud.place_prompts(root.get_visible_rect().size, true)
		if _game.hud.prompt_rects.has(prompt):
			seated.append(kind)
		_game.hud.prompt_rects.erase(prompt)
		prompt.free()
	anchor.free()
	ClearScreen.hold_ball(_game, false)
	return seated


func _slice() -> void:
	var warden: Node3D = await _start("slice")
	_t.check("the slice Warden fights by posture", is_instance_valid(warden) and warden.fight() == "posture")
	_t.eq("before the fight no plate is up", _plates().size(), 0)
	_t.eq("before the fight the offers have their signs", await _seated_signs(), ["plain", "price", "stake"])
	await _strike(warden)
	var up := _plates()
	_t.eq("striking the Warden puts one plate up", up.size(), 1)
	if up.size() == 1:
		var plate: Control = up[0]
		_t.check("it is bound to that Warden and shows its name", plate.active() and plate.drawn_words().size() > 0, "words %s" % [plate.drawn_words()])
		var screen: Vector2 = _game.hud._screen_size()
		var mounted := plate.get_global_rect()
		_t.check("it sits top-centre inside the screen", absf(mounted.get_center().x - screen.x * 0.5) < 2.0 and mounted.position.y >= 0.0 and mounted.end.y < screen.y * 0.5,
			"plate %s on a %s screen" % [mounted, screen])
		var card: Control = _game.hud.launch_card
		if card.is_visible_in_tree():
			_t.check("the station name clears the boss plate", card.get_global_rect().position.y >= mounted.end.y)
		for tick in Engine.physics_ticks_per_second * 3:
			if not card.is_visible_in_tree():
				break
			await physics_frame
		await process_frame
		var objective: Rect2 = _game.hud.objective_rect()
		_t.check("the objective plate sits beside it", objective.has_area() and objective.end.x < mounted.position.x
			and objective.position.y >= mounted.position.y and objective.end.y <= mounted.end.y,
			"objective %s, plate %s" % [objective, mounted])
		plate.watch(true, 0.0)
		_t.check("the begun fight has its bar", _game.hud.boss_bar_up())
		_t.eq("in the fight no sign offers anything", await _seated_signs(), ["plain"])
	_game.flow.retry_stage()
	await _frames(4)
	_t.eq("a retry takes the plate down", _plates().size(), 0)
	warden = _game.flow.warden
	await _strike(warden)
	_t.eq("engaging again puts it back", _plates().size(), 1)
	var guard := 0
	while is_instance_valid(warden) and not warden.is_dead() and guard < 60:
		# The slice row's rams do not shatter, so these are smashes: a smash fills the bar and, once it
		# is open, shatters the chunk at once.
		_game.player.smash_landing = warden
		_game.ctx.spawner.strike(warden, "ram", 40.0)
		await _frames(2)
		guard += 1
	_t.check("the Warden broke", not is_instance_valid(warden) or warden.is_dead(), "%d strikes" % guard)
	await _frames(4)
	_t.eq("breaking the Warden takes the plate down", _plates().size(), 0)
	_game.free()
	await _frames(2)


# The world wakes this attempt's rogue as it does in play: a plan whose site is under the ball.
func _wake_rogue() -> Node3D:
	var ball: Vector3 = _game.player.shown_position()
	_game.ctx.calm = false
	_game.world.rogue_plan = {"kind": "rogue_crane", "site": "test", "at": Vector2(ball.x, ball.z), "radius_m": 12.0, "trigger_m": 20.0}
	_game.world._watch_rogue(ball)
	_game.ctx.calm = true
	var rogue: Node3D = _game.world.rogue
	_t.eq("a rogue that only stands there has no plate", _plates().size(), 0)
	rogue.begin_act(Fisher.Act.OPEN)
	_t.check("the rogue that comes to fight puts up its plate before the next draw", _plates().size() == 1 and _plates()[0].hand() == UiTokens.Hand.ROGUE)
	await _frames(3)
	return rogue


func _rogue() -> void:
	var warden: Node3D = await _start("slice")
	_t.eq("before the rogue wakes no plate is up", _plates().size(), 0)
	var rogue: Node3D = await _wake_rogue()
	_t.check("the rogue machine woke", is_instance_valid(rogue) and not rogue.is_dead())
	var up := _plates()
	_t.eq("a woken rogue puts one plate up", up.size(), 1)
	if up.size() == 1:
		var plate: Control = up[0]
		_t.check("the HUD mounts it top-centre", _game.hud.boss_plate == plate and _game.hud._plate == plate)
		_t.eq("the rogue's plate is in the Rogue's hand", plate.hand(), UiTokens.Hand.ROGUE)
		_t.eq("it stencils the rogue's crew number", plate.drawn_number(), String(Rogue.ROWS["rogue_crane"]["crew"]))
	await _strike(warden)
	up = _plates()
	_t.eq("striking the Warden leaves one plate up", up.size(), 1)
	if up.size() == 1:
		_t.eq("the engaged Warden takes the plate from the rogue", up[0].hand(), UiTokens.Hand.OLD_WORKS)
		_t.check("the plate shows the Warden's name", up[0].drawn_words().size() > 0, str(up[0].drawn_words()))
	await _frames(4)
	_t.check("the rogue does not take it back while the Warden is engaged", _plates().size() == 1 and _plates()[0].hand() == UiTokens.Hand.OLD_WORKS)
	_game.flow.retry_stage()
	await _frames(4)
	_t.eq("a retry takes the plate down", _plates().size(), 0)
	rogue = await _wake_rogue()
	_t.check("the next attempt's rogue wakes with its plate up", is_instance_valid(rogue) and _plates().size() == 1 and _plates()[0].hand() == UiTokens.Hand.ROGUE)
	rogue.break_off()
	var waited := 0
	while is_instance_valid(rogue) and waited < LEAVES_WITHIN_S * Engine.physics_ticks_per_second:
		await physics_frame
		waited += 1
	_t.check("a rogue that has had enough gets away", not is_instance_valid(rogue), "%d ticks" % waited)
	_t.eq("it takes its plate with it", _plates().size(), 0)
	await _frames(2)
	rogue = await _wake_rogue()
	rogue.meet(2)
	var guard := 0
	while is_instance_valid(rogue) and not rogue.is_dead() and guard < 120:
		rogue.take_damage(rogue.max_hp)
		if not is_instance_valid(rogue) or rogue.is_dead():
			_t.eq("the killing hit clears the rogue's plate before the next draw", _plates().size(), 0)
		await _frames(2)
		guard += 1
	_t.check("the rogue died", not is_instance_valid(rogue) or rogue.is_dead(), "%d hits" % guard)
	await _frames(2)
	_t.eq("the rogue's death takes its plate down", _plates().size(), 0)
	_t.check("the HUD lets the plate go", _game.hud.boss_plate == null and _game.hud._plate == null)
	_game.free()
	await _frames(2)


func _run() -> void:
	await _slice()
	await _rogue()
	quit(_t.verdict())
