extends RefCounted

const LineRows := preload("res://src/core/line_rows.gd")

# A run's first seconds hold the screen with the stage card, the crew's opening and the driving
# lesson, and only one card is up at a time (screen_busy.gd). A test that raises a card of its
# own puts those away first. Call it after choose_class.


static func now(game) -> void:
	cards(game)
	var crew = game.get_node_or_null("Workshop")
	if crew != null:
		crew.bubble.stand_down()


# The cards and the lesson only: the crew's hello stays due, and has the screen next.
static func cards(game) -> void:
	arrived(game)
	game.presentation.flourish.stop_all()
	# drop_all forgets who holds the card without telling them, so a find card comes down here.
	game.presentation.ceremony.view.card = {}
	game.ctx.screen_busy.drop_all()


# The place has shown its name and driving is learned: what the crew's lines wait for, for a test in
# which too few frames pass for either to run out. The lines themselves stay as they are.
static func arrived(game) -> void:
	var lessons = game.hud.first_steps
	while not lessons.retired("roll"):
		lessons.profile.add_use("roll")
	lessons.new_run()
	game.hud.launch_card.hide()
	game.hud.first_words.begin({}, true)
	game.ctx.screen_busy.only_speech = false
	game.ctx.screen_busy.view_first = false


# This player has heard every pilot's opening. Until then a pilot's first words go before any card that waits, in the
# first calm there is: for a test that times a card of its own.
static func openings_heard(game) -> void:
	var director = game.ctx.lines.director
	for row in LineRows.ROWS:
		if row.moment == "opening":
			director.heard[row.id] = 0
	director.forget("opening")


# No new sign comes up while the ball is thrown or fast (screen_busy.gd settling, hud.gd place_prompts), and
# a run begins with the drop in. For a test about where signs stand: the ball holds still from the next frame.
static func hold_ball(game, on := true) -> void:
	game.player.body().freeze = on
	if on:
		game.player.state.velocity = Vector3.ZERO
