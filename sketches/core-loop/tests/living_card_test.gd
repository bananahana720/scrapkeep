extends SceneTree

# The title's still picture during a first start:
#   - the ball follows the keys, hops and comes to rest, and never leaves its cradle, at 60, 90 and 120 pictures a second;
#   - the lamps feel a knock, and all of it stands still for whoever wants less motion;
#   - the bulbs come on as the world gets ready and never go out again;
#   - the edges of the picture stay outside the window wherever the mouse is, on narrow and wide screens.

const LivingCard := preload("res://src/ui/living_card.gd")
const CradleBall := preload("res://src/ui/cradle_ball.gd")
const CARD := "res://assets/ui/title/card.webp"
const T := preload("res://tests/support/t.gd")

var _t := T.new("living_card_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: float in [60.0, 90.0, 120.0]:
		_rocks(hz)
	_same_at_any_rate()
	await _in_the_picture()
	await _edges()
	quit(_t.verdict())


func _ball() -> CradleBall:
	var ball := CradleBall.new()
	ball.setup(load(CradleBall.SHEET_PATH))
	return ball


func _rocks(hz: float) -> void:
	var ball := _ball()
	var most := Vector3.ZERO
	var rang := 0.0
	# The keys at their worst: against the swing, both ways at once, with hops.
	for i in int(hz * 12.0):
		var push := Vector2(signf(sin(i / hz * 5.0)), signf(sin(i / hz * 6.6)))
		rang = maxf(rang, ball.step(1.0 / hz, push, i % int(hz) == 0))
		most = most.max(ball.at.abs())
	_t.check("the ball rocks and hops (%d Hz)" % hz, most.x > 0.15 and most.y > 0.04 and most.z > 0.2, str(most))
	_t.check("and never leaves its cradle (%d Hz)" % hz, most.x <= CradleBall.REACH_M.x and most.y <= CradleBall.REACH_M.y and most.z < 0.4, str(most))
	_t.check("a chock rings when it is struck (%d Hz)" % hz, rang > CradleBall.RINGS)
	for i in int(hz * 8.0):
		ball.step(1.0 / hz, Vector2.ZERO, false)
	_t.check("left alone it comes to rest (%d Hz)" % hz, ball.at.length() < 0.01, str(ball.at))
	ball.step(1.0 / hz, Vector2(1.0, 0.0), false)
	_t.eq("the pilot looks where it goes (%d Hz)" % hz, ball.looks_at(), "right")


func _same_at_any_rate() -> void:
	var seen: Array[float] = []
	for hz: float in [60.0, 120.0]:
		var ball := _ball()
		for i in int(hz * 0.5):
			ball.step(1.0 / hz, Vector2(1.0, 0.0), false)
		seen.append(ball.at.x)
	_t.check("half a second of a key moves it as far at 60 as at 120 pictures a second", absf(seen[0] - seen[1]) < 0.01, str(seen))


func _card(window: Vector2) -> LivingCard:
	var card := LivingCard.new()
	card.setup(load(CARD))
	root.add_child(card)
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.size = window
	return card


func _in_the_picture() -> void:
	var card := _card(Vector2(1920, 1080))
	card.play(0.1, Vector2.RIGHT, true)
	_t.check("without a wait there is no ball", not card.waits())
	card.wait_here()
	for i in 600:
		card.advance(1.0 / 60.0)
		if card.waits():
			break
		await process_frame
	_t.check("the ball lies in the cradle once its picture is read", card.waits())
	_t.eq("no bulb burns yet", card.burning(), 0)
	card.light_up(0.5)
	_steps(card, 2.0)
	var half := card.burning()
	card.light_up(0.2)
	_steps(card, 2.0)
	_t.check("half the bulbs burn at half the way, and none goes out again", half == roundi(LivingCard.BULBS.size() * 0.5) and card.burning() == half, "%d then %d" % [half, card.burning()])
	_steps(card, 60.0)
	_t.check("without news it goes on, but not to the end", card.lit() > 0.75 and card.lit() < 1.0, "%.2f" % card.lit())
	card.light_up(1.0)
	_steps(card, 2.0)
	_t.check("all burn when the world is ready", card.lit() == 1.0 and card.burning() == LivingCard.BULBS.size(), str(card.burning()))
	var calm := card.swings()
	card.knock(0.5)
	_steps(card, 1.0)
	_t.check("the lamps swing after a knock", card.swings() > calm + 0.05, "%.3f, before %.3f" % [card.swings(), calm])
	card.calm = true
	card.look(Vector2.ONE)
	card.knock(0.5)
	_steps(card, 0.5)
	_t.check("for whoever wants less motion nothing sways or drifts", card.swings() == 0.0 and card.aside(1.0) == Vector2.ZERO)
	card.free()


func _steps(card: LivingCard, seconds: float) -> void:
	for i in int(seconds * 60.0):
		card.advance(1.0 / 60.0)


func _edges() -> void:
	for window: Vector2 in [Vector2(1280, 800), Vector2(1920, 1080), Vector2(3440, 1440), Vector2(3840, 1080)]:
		var card := _card(window)
		var bad := []
		for way: Vector2 in [Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
			card.look(way)
			for i in 400:
				card.advance(1.0 / 60.0)
				for near: float in [0.0, 0.5, 1.0]:
					var from: Vector2 = card.onto() * card.aside(near)
					var to: Vector2 = card.onto() * (card.picture_size() + card.aside(near))
					if from.x > 0.5 or from.y > 0.5 or to.x < window.x - 0.5 or to.y < window.y - 0.5:
						bad.append([way, near, from, to])
		_t.check("no edge of the picture shows in a window of %s" % window, bad.is_empty(), str(bad.slice(0, 2)))
		card.free()
