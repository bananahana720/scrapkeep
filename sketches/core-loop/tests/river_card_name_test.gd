# smoke: solo fixed-fps=90 timeout=600s
extends SceneTree

# Where a river carries the ball out of the park, the card it took is named on the ball: for about a second, with the
# part's sign, under the ball and its gear, off the way ahead, inside the picture and clear of the gauge, in the colour of
# what is the player's own. The radio's sign waits until it is gone, unless the player turns the dial. A park that ends with a
# wipe has the name there, and none on the ball.
# Its faults are planted by hand: a name that nobody asks for, and one seated over the ball.

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const RadioDial := preload("res://src/ui/radio_dial.gd")
const Palette := preload("res://src/core/palette.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")

# Stage, and whether a river ends it: the Dam, the Flume, the Pit.
const PARKS := [[1, true], [2, true], [3, false]]
const SPEED := 14.0
const OPENS_S := 12
const WATCHED_S := 10
# The plate's top edge lies this far under the ball at least: the gear at its side ends there.
const UNDER_PX := 42.0
const NAMED_S := Vector2(0.8, 1.5)

var t := T.new("river_card_name_test")
var _c
var _taken := ""


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _run() -> void:
	for park: Array in PARKS:
		await _ride(park[0], park[1])
	quit(t.verdict())


func _ride(stage: int, river: bool) -> void:
	var hz := Engine.physics_ticks_per_second
	_c = Continued.new(self, "river_card_%d" % stage)
	await _c.start(stage)
	await _c.built()
	var game = _c.game
	var gates = game.build.gates
	game.flow.warden.give_out()
	for i in OPENS_S * hz:
		if gates.is_open() and gates.visible and range(gates.offers.size()).all(gates.armed):
			break
		await physics_frame
	if not t.check("stage %d: the gates open" % stage, gates.is_open() and gates.armed(1)):
		_c.close()
		return
	t.eq("stage %d: a river ends it" % stage, game.flow.riding_exit(), river)
	_taken = ""
	game.events.reward_chosen.connect(func(id: String) -> void: _taken = id)
	var facing: Vector3 = gates.offers[1]["facing"]
	var from: Vector3 = gates.offers[1]["at"] - facing * SPEED
	game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, game.player.tuning.RADIUS + 0.05), facing * SPEED)
	game.camera.snap(facing)
	var said := []
	var ticks := 0
	var last := Engine.get_physics_frames()
	var off := []
	var colors := {}
	var opens := false
	# Without sound the radio is not live, so its sign is opened here: by itself in the Dam, by the player in the Flume.
	var dial: Control = game.hud.find_children("*", "Control", true, false).filter(func(node): return node is RadioDial)[0]
	var may_open: Callable = dial.may_open
	var asked: bool = stage == 2
	dial.set_process(false)
	dial.may_open = Callable()
	dial.swell(asked)
	for i in WATCHED_S * hz:
		await physics_frame
		await process_frame
		# A picture may take more than one step of the game.
		var steps := Engine.get_physics_frames() - last
		last += steps
		if game.run.stage != stage:
			break
		var words: PackedStringArray = game.hud.part_name.drawn_words()
		if words.is_empty() or _taken == "":
			continue
		ticks += steps
		if not words[0] in said:
			said.append(words[0])
		var plate: Rect2 = game.hud.part_name.rect()
		var screen: Rect2 = root.get_visible_rect()
		colors[game.hud.part_name.word_colors()[0]] = true
		opens = opens or may_open.call(false)
		if plate.position.y < game.hud.ball_rect().end.y + UNDER_PX or not screen.encloses(plate) \
				or plate.intersects(ScreenRegions.corner(screen.size)):
			off.append([plate, game.hud.ball_rect()])
	t.check("stage %d: a card is taken" % stage, _taken != "")
	if river:
		var title := String(RewardGates.taken_look(_taken).get("name", "?"))
		t.check("stage %d: the ball says that card's name and no other" % stage, said.size() == 1 and title.begins_with(said[0]), "%s of %s" % [said, title])
		var named := float(ticks) / hz
		t.check("stage %d: for about a second" % stage, named >= NAMED_S.x and named <= NAMED_S.y, "%.2f s" % named)
		t.check("stage %d: the letters are teal" % stage, colors.has(Color(Palette.ARC, 1.0)) and not colors.has(Color(Palette.AMBER, 1.0)), str(colors.keys().slice(0, 3)))
		t.check("stage %d: no radio sign comes up by itself meanwhile" % stage, not opens)
		t.eq("stage %d: one that is up makes way unless the player asked for it" % stage, dial.swollen(), asked)
		t.check("stage %d: under the ball, in the picture, clear of the gauge" % stage, off.is_empty(), str(off.slice(0, 3)))
	else:
		t.eq("stage %d: nothing on the ball, the wipe says it" % stage, said, [])
	_c.close()
	await process_frame
