extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const HitScrape := preload("res://src/presentation/hit_scrape.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const T := preload("res://tests/support/t.gd")

# A blow that cost something shows for 0.6 s on the ball's own rim, on the side it came from, also
# when the attacker is off the picture, and the attacker keeps its red light as long. Nothing is drawn
# before the scrape knows where the ball is and how large.
# PLANT --plant-early-scrape -> [nothing is drawn before the ball's place is known]

var _t := T.new("hit_scrape_test")
var _game
var _spot := Vector3.ZERO


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_sides()
	_run.call_deferred()


func _sides() -> void:
	# The lens looks along -Z and a little down, as it does behind the ball.
	var lens := Basis.from_euler(Vector3(-0.3, 0.0, 0.0))
	for row in [["in front", Vector3.FORWARD, Vector2.UP], ["behind", Vector3.BACK, Vector2.DOWN], ["left", Vector3.LEFT, Vector2.LEFT],
			["right", Vector3.RIGHT, Vector2.RIGHT], ["above", Vector3.UP, Vector2.UP]]:
		_t.check("a blow from %s shows on that side" % row[0], HitScrape.screen_way(lens, row[1]).dot(row[2]) > 0.99, str(HitScrape.screen_way(lens, row[1])))
	_t.check("at most a quarter of the rim", maxf(HitScrape.SPAN, HitScrape.BIG_SPAN) <= PI * 0.5)


func _heaviest() -> void:
	var scrape := HitScrape.new()
	root.add_child(scrape)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 4.0, 9.0), Vector3.ZERO)
	_t.check("a blow from nowhere shows nothing", not scrape.strike(Vector3.ZERO, 5.0) and not scrape.shown())
	var drawn := [0]
	scrape.draw.connect(func() -> void: drawn[0] += 1)
	_t.check("a blow shows", scrape.strike(Vector3.LEFT, 5.0))
	if "--plant-early-scrape" in OS.get_cmdline_user_args():
		scrape.visible = true
	for i in 3:
		await process_frame
	_t.check("nothing is drawn before the ball's place is known", drawn[0] == 0, "drawn %d times" % drawn[0])
	scrape.step(0.1, cam, Vector3.ZERO)
	for i in 3:
		await process_frame
	_t.check("and then it is", drawn[0] > 0 and scrape.visible)
	_t.check("a lighter one does not take its place", not scrape.strike(Vector3.RIGHT, 3.0) and scrape.toward().x < 0.0)
	_t.check("a heavier one does", scrape.strike(Vector3.RIGHT, 9.0, true))
	scrape.step(0.05, cam, Vector3.ZERO)
	_t.check("and points its way", scrape.toward().x > 0.9, str(scrape.toward()))
	scrape.step(HitScrape.SECONDS - 0.1, cam, Vector3.ZERO)
	_t.check("it stays as long as promised", scrape.shown())
	scrape.step(0.1, cam, Vector3.ZERO)
	_t.check("then it is gone", not scrape.shown() and not scrape.visible)
	scrape.gives_way = func() -> bool: return true
	scrape.strike(Vector3.LEFT, 5.0)
	scrape.step(0.01, cam, Vector3.ZERO)
	_t.check("where another mark tells the side it stays away", not scrape.visible)
	scrape.gives_way = Callable()
	scrape.step(0.01, cam, Vector3.ZERO)
	_t.check("and shows where none does", scrape.visible)
	scrape.step(1.0, cam, Vector3.ZERO)
	scrape.strike(Vector3.LEFT, 2.5, false, DamageRule.Hurt.LITTLE)
	_t.check("a little blow's scrape is shorter", is_equal_approx(scrape.span(), HitScrape.SPAN * HitScrape.LITTLE_SPAN), str(scrape.span()))
	_t.check("an unpaid one does not take its place", not scrape.strike(Vector3.RIGHT, 0.0, false, DamageRule.Hurt.NONE))
	_t.check("a lot does, however little it took", scrape.strike(Vector3.RIGHT, 2.0, false, DamageRule.Hurt.LOT))  # gone-name-ok
	scrape.step(HitScrape.SECONDS + 0.02, cam, Vector3.ZERO)
	scrape.strike(Vector3.LEFT, 2.5, false, DamageRule.Hurt.LITTLE)
	scrape.step(HitScrape.seconds_of(DamageRule.Hurt.LITTLE) - 0.02, cam, Vector3.ZERO)
	_t.check("a little one stays for less time", scrape.shown() and scrape.seconds() < HitScrape.SECONDS)
	scrape.step(0.04, cam, Vector3.ZERO)
	_t.check("and no longer", not scrape.shown())
	_sizes(scrape, cam)
	scrape.free()
	cam.free()


# From a ball that fills the picture to one that is a dot.
func _sizes(scrape: HitScrape, cam: Camera3D) -> void:
	# Moved many times within one frame, so it may not be smoothed between ticks.
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var torn := []
	var seen := 0
	for i in 120:
		var away := 2.0 * pow(1.06, i)
		cam.look_at_from_position(Vector3(0.0, 0.4, 0.9).normalized() * away, Vector3.ZERO)
		scrape.strike(Vector3.LEFT, 5.0, i % 2 == 1)
		scrape.step(0.01, cam, Vector3.ZERO)
		if scrape.visible:
			seen += 1
			if Geometry2D.triangulate_polygon(scrape.shape(HitScrape.MIN_PX, scrape.span() * 0.5, HitScrape.EDGE)).is_empty():
				torn.append(snappedf(away, 0.1))
		scrape.step(1.0, cam, Vector3.ZERO)
	_t.check("its edge is whole at every size it is drawn", torn.is_empty() and seen > 0, "%d sizes, torn at %s m" % [seen, torn])
	_t.check("on a ball that is a dot it stays away", seen < 120, "%d of 120 drawn" % seen)
	_t.check("and on every larger one it shows", seen > 40, "%d of 120 drawn" % seen)


func _run() -> void:
	await _heaviest()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.force_warden = false
	Harness.start_run(_game)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 120:
		await physics_frame
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_spot = _game.player.ball_position()
	var scrape = _game.presentation.vfx.scrape
	var cam: Camera3D = _game.camera.cam

	# The attacker stands to the left of the picture and well outside it. It pushes the ball along,
	# not away, so only its own place tells the side.
	var left := -cam.global_basis.x.slide(Vector3.UP).normalized()
	var foe: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _spot + left * 40.0 + Vector3.UP)
	foe.set_physics_process(false)
	foe.set_process(false)
	await _blow(foe, 0.0, left.rotated(Vector3.UP, PI * 0.5) * 4.0)
	_t.check("a blow from off the picture still shows its side", scrape.shown() and scrape.toward().x < -0.7, "%s %s" % [scrape.shown(), scrape.toward()])
	_t.check("the red arc shows it, so the rim stays whole", _game.hud.hurt_mark.shown() and not scrape.visible)
	_t.check("the attacker keeps its red light", foe.strike_flashing())
	var mark = _game.hud.hurt_mark
	_t.check("a full ordinary hit keeps the arc and the scrape as large as ever",
		is_equal_approx(mark.shape().half, mark.HALF.x) and is_equal_approx(scrape.span(), HitScrape.SPAN),
		"%.2f %.2f" % [mark.shape().half, scrape.span()])
	foe.global_position = _spot + left * 55.0
	foe.set_physics_process(true)
	for i in ceili(HitScrape.SECONDS * Engine.physics_ticks_per_second) + 20:
		await physics_frame
	foe.set_physics_process(false)
	_t.check("and gives it back", not foe.strike_flashing())

	scrape.step(1.0, cam, _spot)
	await _blow(foe, float(_game.ctx.tuning.f("cruise")) + 4.0, left * -4.0)
	var rim: HitScrape = scrape
	var shown: bool = rim.slid() and rim.toward().x < -0.7 and not foe.strike_flashing()
	var taken := rim.strike(left, 5.0) and not rim.slid()
	var kept := not rim.slide(left) and not rim.slid()
	rim.step(1.0, cam, _spot)
	@warning_ignore("return_value_discarded")
	_t.check("a crowd that grazes the ball does not light them again at once", not rim.shown() and not rim.slide(left))
	@warning_ignore("return_value_discarded")
	_t.eq("a blow that slides off a fast ball shows as pale lines and lights nobody, one that costs something takes their place, and they never take its place", [shown, taken, kept], [true, true, true])
	await _boss_blow(scrape, cam)
	_game.free()
	quit(_t.verdict())


# A boss has a hull of its own and no pack machine's light.
func _boss_blow(scrape, cam: Camera3D) -> void:
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	for i in 30:
		await physics_frame
	scrape.step(1.0, cam, _game.player.shown_position())
	while not _game.run.big_hit_open():
		await physics_frame
	var ship = _game.boss.ship
	_t.check("(premise) the boss is dark and nothing shows", not ship.strike_flashing() and not scrape.shown())
	_t.check("a boss's blow lands", _game.run.big_hit("brindle_test"))
	_t.check("it shows on the ball and keeps the boss lit", scrape.shown() and ship.strike_flashing())


func _blow(foe: Node3D, speed: float, shove: Vector3) -> void:
	while not LandingBook.open():
		await physics_frame
	Harness.put_ball(_game, _spot, _game.camera.cam.global_basis.x.slide(Vector3.UP).normalized() * speed)
	await physics_frame
	foe.hit_player.emit(10.0, shove)
	_game.presentation.vfx.scrape.step(0.0, _game.camera.cam, _game.player.shown_position())
