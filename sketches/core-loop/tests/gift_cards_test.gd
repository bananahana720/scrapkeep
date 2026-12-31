extends SceneTree

# smoke: timeout=240s
# Small gifts (a first find, a set, a trick two parts do together) come while one steers. Their cards:
#   - come one at a time, and after each the next waits GIFT_REST_S, whichever of the two owners has it;
#   - never come while a red warning stands. One that is up then goes, and comes again if nobody can have read it;
#   - what the player worked for does not wait out the rest;
#   - a key that drives the ball does not put a card away before it can have been read;
#   - the pause page names them all, shown or not.
# The queue is stepped at 60, 90 and 120 Hz; the owners are the running game's.
#
# PLANT --plant-no-rest -> [90 Hz: the next gift waits out the rest]
# PLANT --plant-stays -> [90 Hz: a card that is up goes when a warning stands, unread only after 0.5 s]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const CodexBanner := preload("res://src/presentation/codex_banner.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Synergies := preload("res://src/build/synergies.gd")

const UP_S := 4.0
const GIFTS: Array[String] = ["find:a", "set:b", "part:c"]
const LONG_S := 60.0

var _t := T.new("gift_cards_test")
var _game
var _clock := 0.0
var _went := []


func _initialize() -> void:
	if T.plant_active("--plant-no-rest"):
		_plant("const GIFT_REST_S := 12.0", "const GIFT_REST_S := 0.0")
	if T.plant_active("--plant-stays"):
		_plant("if held_back() or warned and _gift != \"\" and _holder == _gift:", "if held_back():")
	_run.call_deferred()


func _plant(good: String, bad: String) -> void:
	var script: GDScript = ScreenBusy
	_t.check("the plant finds its place", script.source_code.contains(good))
	script.source_code = script.source_code.replace(good, bad)
	script.reload()


func _run() -> void:
	for hz in [60, 90, 120]:
		_in_turn(hz)
		_warned(hz)
		_earned(hz)
		_kept_place(hz)
		_left_the_line(hz)
	await _in_the_game()
	quit(_t.verdict())


func _queue() -> Node:
	var busy := ScreenBusy.new()
	root.add_child(busy)
	busy.set_process(false)
	return busy


# Steps the queue as its owners do, until `key` has the card. Says how long it took, or INF.
func _until(busy: Node, key: String, hz: int, most := LONG_S) -> float:
	for i in roundi(most * hz):
		if busy.may_show_gift(key):
			return float(i) / hz
		busy.step(1.0 / hz)
	return INF


func _pass(busy: Node, seconds: float, hz: int) -> void:
	for i in roundi(seconds * hz):
		busy.step(1.0 / hz)


func _in_turn(hz: int) -> void:
	var busy := _queue()
	for key in GIFTS:
		busy.request(key)
	_t.near("%d Hz: the first gift comes at once" % hz, _until(busy, GIFTS[0], hz), 0.0, 0.05)
	_t.check("%d Hz: one card at a time" % hz, not busy.may_show_gift(GIFTS[1]) and not busy.may_show_gift(GIFTS[2]))
	for k in range(1, GIFTS.size()):
		_pass(busy, UP_S, hz)
		busy.done(GIFTS[k - 1])
		_t.near("%d Hz: the next gift waits out the rest" % hz, _until(busy, GIFTS[k], hz), 12.0, 0.1)
	busy.free()


func _warned(hz: int) -> void:
	var busy := _queue()
	_until(busy, GIFTS[0], hz)
	busy.lost.connect(func(key: String): _went.append([key, busy.gift_unread(key)]))
	for up: float in [0.5, UP_S]:
		_went.clear()
		_t.check("%d Hz: it is up" % hz, _until(busy, GIFTS[0], hz) < LONG_S)
		_pass(busy, up, hz)
		var warning := Node.new()
		warning.add_to_group(Threat.GROUP)
		root.add_child(warning)
		_pass(busy, 0.1, hz)
		_t.eq("%d Hz: a card that is up goes when a warning stands, unread only after %.1f s" % [hz, up], _went, [[GIFTS[0], up < ScreenBusy.GIFT_READ_S]])
		_t.eq("%d Hz: none comes while it stands" % hz, _until(busy, GIFTS[1], hz, ScreenBusy.GIFT_REST_S + 5.0), INF)
		warning.free()
		_t.near("%d Hz: and none before it has been quiet" % hz, _until(busy, GIFTS[1], hz), ScreenBusy.FIND_HOLD, 0.1)
		busy.done(GIFTS[1])
	busy.free()


func _earned(hz: int) -> void:
	var busy := _queue()
	_until(busy, GIFTS[0], hz)
	busy.done(GIFTS[0])
	_t.check("%d Hz: what was worked for does not wait out the rest" % hz, not busy.may_show_gift(GIFTS[2]) and busy.may_show_gift(GIFTS[1], true))
	busy.free()


# Who waits out the rest keeps the place, by either way of standing in line, and that is no asking.
func _kept_place(hz: int) -> void:
	for refused: bool in [true, false]:
		var way := "refused" if refused else "standing in line"
		var busy: ScreenBusy = _queue()
		var _ok1 := _until(busy, GIFTS[0], hz)
		# It has asked while another card was up, as an owner does.
		if refused:
			var _ok: bool = busy.may_show_gift(GIFTS[1])
		busy.done(GIFTS[0])
		var came := ""
		var talk := true
		for i in roundi(LONG_S * hz):
			# The younger one joins after a second and then asks first in every frame.
			if i >= hz and busy.may_show_gift(GIFTS[2]):
				came = GIFTS[2]
			elif refused or i > roundi(ScreenBusy.GIFT_REST_S * hz):
				if busy.may_show_gift(GIFTS[1]):
					came = GIFTS[1]
			else:
				busy.stand_in_line(GIFTS[1])
			if came != "":
				break
			# Once the rest is over, asking is asking again.
			if i < roundi(ScreenBusy.GIFT_REST_S * hz) - 1:
				talk = talk and not busy.card_waiting()
			busy.step(1.0 / hz)
		var _ok2 := _t.eq("%d Hz, %s: the one that waited longest comes first" % [hz, way], came, GIFTS[1])
		var _ok3 := _t.check("%d Hz, %s: keeping a place is no asking" % [hz, way], talk)
		busy.free()


func _left_the_line(hz: int) -> void:
	var busy: ScreenBusy = _queue()
	var _ok4 := _until(busy, GIFTS[0], hz)
	busy.done(GIFTS[0])
	for i in roundi(ScreenBusy.GIFT_REST_S * hz):
		busy.stand_in_line(GIFTS[1])
		busy.step(1.0 / hz)
	var _ok5 := _t.check("%d Hz: a gift that stands in line holds up no note" % hz, busy.may_show("note", ScreenBusy.SETTLE, ScreenBusy.Rank.NOTE))
	busy.done("note")
	var _ok6 := _t.near("%d Hz: one that stands in line no longer holds nobody up for long" % hz, _until(busy, GIFTS[2], hz), ScreenBusy.ASK_WINDOW, 0.05)
	busy.free()


# A card that a warning takes down unread goes back before what stands in line behind it.
func _back_in_front(owner: String, raise: Callable) -> void:
	var busy: ScreenBusy = _game.ctx.screen_busy
	raise.call()
	var title := await _next_up("a card of the %s" % owner)
	var key: String = busy.showing()
	busy.request("find:later")
	await _settle(0.4)
	var warning := Node.new()
	warning.add_to_group(Threat.GROUP)
	root.add_child(warning)
	await _settle(0.1)
	var _ok7 := _t.eq("the %s's card, taken down unread, is first in line" % owner, busy.waiting(), [key, "find:later"])
	warning.free()
	busy.done("find:later")
	var _ok8 := _t.eq("and the %s brings it again" % owner, await _next_up("that card again"), title)
	await _settle(ScreenBusy.GIFT_READ_S + 0.2)
	while not _up().is_empty():
		await _settle(0.1)


func _settle(seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		await process_frame
		_clock += _game.get_process_delta_time()


func _up() -> Array:
	var up := []
	if _game.presentation.banner.showing():
		up.append(_game.presentation.banner.last_title)
	if not _game.presentation.ceremony.view.card.is_empty():
		up.append(_game.presentation.ceremony.view.card.name)
	return up


# The next card, with the rest wound on. No two at a time. A card that is up already has no rest before it, and would
# grow old by the winding: the queue would take it for read.
func _next_up(label: String) -> String:
	if _up().is_empty():
		_game.ctx.screen_busy.step(ScreenBusy.GIFT_REST_S)
	var until := _clock + ScreenBusy.FIND_HOLD + 2.0
	while _clock < until:
		await _settle(0.02)
		_game.hud.clear_toasts()
		var up := _up()
		if not up.is_empty():
			_t.check("%s: one card" % label, up.size() == 1, str(up))
			return up[0]
	_t.check("%s comes" % label, false, "waiting %s" % [_game.ctx.screen_busy.waiting()])
	return ""


func _in_the_game() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	await _settle(0.1)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _settle(0.1)
	ClearScreen.now(_game)
	await _settle(1.0)
	for node in get_nodes_in_group("enemy"):
		node.queue_free()
	var banner = _game.presentation.banner
	banner.cards = true
	banner.now_ms = func() -> int: return roundi(_clock * 1000.0)
	# The tricks and the set of one maker, as two parts of it bring them.
	var maker: String = Synergies.ROWS.pinwheel.maker
	var tricks: Array = Synergies.of_maker(maker)
	var parts: Array = Parts.ids().filter(func(id): return Parts.maker_of(id) == maker)
	for part_id: String in parts.slice(0, 4):
		_game.run.parts.append(part_id)
	for id: String in tricks:
		_game.events.synergy_discovered.emit(id, "build", true)
	# The set's own card the game raises by itself.
	var wanted: Array = tricks.map(func(id): return Synergies.ROWS[id].name) + [MakerSets.SETS[maker].bonus_name]
	var first := await _next_up("the first gift")
	await _settle(0.4)
	_drive_key()
	_t.eq("a driving key leaves a card nobody can have read", _up(), [first])
	var warning := Node.new()
	warning.add_to_group(Threat.GROUP)
	root.add_child(warning)
	await _settle(0.1)
	_t.eq("a warning takes it down", _up(), [])
	warning.free()
	var came := []
	for k in wanted.size():
		var title := await _next_up("gift %d" % (k + 1))
		came.append(title)
		await _settle(ScreenBusy.GIFT_READ_S + 0.2)
		if banner.showing():
			_drive_key()
			_t.check("a driving key puts a card away that has been up long enough", not banner.showing())
		while not _up().is_empty():
			await _settle(0.1)
	_t.check("the one nobody had read comes again", first in came, "%s, first %s" % [came, first])
	came.sort()
	wanted.sort()
	_t.eq("every gift has its card once", came, wanted)
	var listed: Array = BuildReadout.describe(_game.run.parts, _game.run.extra).synergies
	_t.check("the pause page names every trick", tricks.all(func(id): return Synergies.ROWS[id].name in listed), str(listed))
	_t.eq("no gift is left waiting", _game.ctx.screen_busy.waiting(), [])
	var events: GameEvents = _game.events
	await _back_in_front("ceremony", func() -> void: events.maker_set_completed.emit(maker, MakerSets.SETS[maker].bonus))
	var cards: CodexBanner = banner
	await _back_in_front("banner", func() -> void: cards.show_discovery("Again", "build", "", "New synergy", "part:again"))


func _drive_key() -> void:
	var press := InputEventAction.new()
	press.action = "cl_forward"
	press.pressed = true
	_game.presentation.banner._input(press)
	var key := InputEventKey.new()
	for event in InputMap.action_get_events("cl_forward"):
		if event is InputEventKey:
			key = event.duplicate()
	key.pressed = true
	_game.presentation.banner._input(key)
