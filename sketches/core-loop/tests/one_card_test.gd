extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Parts := preload("res://src/build/parts.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const CrestCeremony := preload("res://src/ui/crest_ceremony.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const CrewTicket := preload("res://src/presentation/crew_ticket.gd")
const FlourishRows := preload("res://src/presentation/flourish_rows.gd")
const DamageNumbers := preload("res://src/presentation/damage_numbers.gd")

# Each card has its own test, so none of them sees two come up at once. This one plays the busiest
# moments of a run on the real game, raising everything that can speak in the same frame, and looks
# at the screen on every frame:
#   - at most one card is up besides the job line;
#   - no card is cut off by the screen's edge, and no line of one is clipped by its own plate;
#   - no card covers the job line, the radio chip, another card, the ball, the health gauge, the tools
#     or the count of cogs, which shows in every moment;
#   - the game is never stopped without a choice open;
#   - a box without words is never drawn.
#
# PLANT --plant-two-cards -> [one card at a time]
# PLANT --plant-cut-off -> [nothing is cut off]
# PLANT --plant-on-ball -> [nothing covers the ball or other words]
# PLANT --plant-on-count -> [nothing covers the ball or other words]
# PLANT --plant-stop -> [no stop without a choice]
# PLANT --plant-empty-box -> [a box without words is never drawn]

const WATCH_S := 8.0
const SEEN_ALPHA := 0.05
const GAUGES := ["health", "count", "tools", "friend"]


class Faller extends Node:
	func falling() -> bool:
		return true

class OpenCore extends Node3D:
	func weak_points() -> Array:
		return [{"at": global_position}]


# A last boss with its guard broken: it lists no weak point, and the job line says smash.
class Reeling extends Node3D:
	func staggered() -> bool:
		return true


class ReelingBoss extends Node:
	var warden: Node3D

	func active() -> bool:
		return true


# Runs after every other node, so what it signals is the frame as the picture is drawn.
class LastInFrame extends Node:
	signal ran

	func _init() -> void:
		process_priority = 1 << 30
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		ran.emit()


# The name over a ball that has just hit a piece off a rack waits for no card (part_name.gd). It must still cover none.
const BOUGHT := "bought name"
const STORY_KINDS := ["card", "caption", "panels", "stamp"]

var _t := T.new("one_card_test")
var _game
var _faults := {"two": "", "cut": "", "cover": "", "stop": ""}
var _seen := {}
var _frames := 0
var _last := LastInFrame.new()


# A screen that says yes to everything: every card comes up at once.
class NoOwner extends "res://src/ui/screen_busy.gd":
	func claim(_key: String, _rank: Rank, _aboard := false) -> bool:
		return true

	func holds(_key: String) -> bool:
		return true

	func open_to(_key: String, _rank: Rank, _aboard := false) -> bool:
		return true


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _busy():
	return _game.ctx.screen_busy


func _alpha(item: CanvasItem) -> float:
	if not item.is_visible_in_tree():
		return 0.0
	var alpha := item.self_modulate.a
	var node: Node = item
	while node != null:
		if node is CanvasItem:
			alpha *= (node as CanvasItem).modulate.a
		elif node is CanvasLayer and not (node as CanvasLayer).visible:
			return 0.0
		node = node.get_parent()
	return alpha


func _screen_rect(item: Control) -> Rect2:
	return item.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, item.size)


func _put(out: Array, name: String, rect: Rect2, node: Node = null) -> void:
	out.append({"name": name, "rect": rect, "node": node})
	_seen[name] = true


# Every card on screen this frame: the job line, the boss bar and the gauges are not cards.
func _cards() -> Array:
	var out := []
	var hud = _game.hud
	var presentation = _game.presentation
	var size: Vector2 = root.get_visible_rect().size
	if hud.launch_card.showing() and _alpha(hud.launch_card) > SEEN_ALPHA:
		_put(out, "stage card", _screen_rect(hud.launch_card), hud.launch_card)
	var boxes: Dictionary = hud.card_nodes()
	var message: Control = boxes["message"]
	if hud.toast_on_screen() != "" and _alpha(message) > SEEN_ALPHA:
		_put(out, "message", _screen_rect(message), message)
	var view = presentation.ceremony.view
	if presentation.ceremony.active():
		_put(out, "trophy", Rect2())
	elif not view.card.is_empty() and view.card_alpha() > SEEN_ALPHA and _alpha(view) > SEEN_ALPHA:
		_put(out, "find card", Rect2(view.card_rest(size), view.CARD))
	if presentation.banner.showing() and _alpha(presentation.banner) > SEEN_ALPHA:
		_put(out, "side card", _screen_rect(presentation.banner), presentation.banner)
	var flourish = presentation.flourish
	for node in flourish.live_nodes():
		if is_instance_valid(node) and node is Control and String(node.get_meta("flourish_kind", "")) in STORY_KINDS and _alpha(node) > SEEN_ALPHA:
			_put(out, "story " + String(node.get_meta("flourish_kind")), _screen_rect(node), node)
	for piece in hud.why_callout.callouts():
		if _alpha(piece) > SEEN_ALPHA:
			_put(out, "symbol card", _screen_rect(piece), piece)
	if hud.pickup_lines.showing() and _alpha(hud.pickup_lines) > SEEN_ALPHA:
		_put(out, "pickup names", hud.pickup_lines.rect())
	if hud.part_name.visible and hud.part_name.left > 0.0 and _alpha(hud.part_name) > SEEN_ALPHA:
		_put(out, BOUGHT if hud.part_name.bought else "part name", hud.part_name.rect())
	var dial = _game.radio_deck.dial if _game.radio_deck != null else null
	if dial != null and dial.swollen() and _alpha(dial) > SEEN_ALPHA:
		_put(out, "radio card", _screen_rect(dial), dial)
	var shop = _game.get_node_or_null("Workshop")
	if shop != null and shop.bubble.visible and _alpha(shop.bubble) > SEEN_ALPHA:
		_put(out, "crew line", _screen_rect(shop.bubble), shop.bubble)
	for name in ["unlock note", "note pill"]:
		var box: Control = boxes[name]
		if box.visible and _alpha(box) > SEEN_ALPHA:
			_put(out, name, _screen_rect(box), box)
	return out


func _ball_rect() -> Rect2:
	var cam: Camera3D = _game.camera.cam
	var at: Vector3 = _game.player.shown_position()
	if cam.is_position_behind(at):
		return Rect2()
	# A ball this close to the lens, and off to one side, is not a disc on the screen.
	if -cam.to_local(at).z < Tuning.RADIUS * 3.0:
		return Rect2()
	var centre := cam.unproject_position(at)
	var half := centre.distance_to(cam.unproject_position(at + cam.global_basis.x * Tuning.RADIUS))
	return Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)


func _standing_words() -> Array:
	var out := []
	var hud = _game.hud
	var job: Rect2 = hud.objective_rect()
	if job.has_area():
		out.append({"name": "job line", "rect": job})
	var chip = hud.card_nodes()["radio chip"]
	if chip != null and not chip.swollen() and _alpha(chip) > SEEN_ALPHA:
		out.append({"name": "radio chip", "rect": _screen_rect(chip)})
	for name in GAUGES:
		var gauge: Control = hud.card_nodes()[name]
		if _alpha(gauge) > SEEN_ALPHA:
			_seen[name] = true
			out.append({"name": name, "rect": _screen_rect(gauge)})
	return out


func _clipped_line(node: Node) -> String:
	if node == null:
		return ""
	for label in node.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.autowrap_mode == TextServer.AUTOWRAP_OFF and label.get_minimum_size().x > label.size.x + 1.0:
			return label.text
	return ""


func _note(kind: String, moment: String, detail: String) -> void:
	if _faults[kind] == "":
		_faults[kind] = "%s, frame %d: %s" % [moment, _frames, detail]


func _plant() -> void:
	var hud = _game.hud
	var plate: Control = hud.card_nodes()["message"]
	# The column the message's row sits in.
	var column: Control = plate.get_parent().get_parent()
	if T.plant_active("--plant-cut-off") and hud.toast_on_screen() != "":
		column.position.x = root.get_visible_rect().size.x - 80.0
	if T.plant_active("--plant-on-ball") and hud.toast_on_screen() != "":
		var ball := _ball_rect()
		column.position += ball.get_center() - _screen_rect(plate).get_center()
	if T.plant_active("--plant-on-count") and hud.toast_on_screen() != "":
		column.position += _screen_rect(hud.card_nodes()["count"]).get_center() - _screen_rect(plate).get_center()


func _look(moment: String) -> void:
	_plant()
	_frames += 1
	var cards := _cards()
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
	var single := cards.filter(func(c): return c["name"] != BOUGHT)
	if single.size() > 1:
		_note("two", moment, str(single.map(func(c): return c["name"])))
	var ball := _ball_rect()
	for i in cards.size():
		var card: Dictionary = cards[i]
		var rect: Rect2 = card["rect"]
		var clipped := _clipped_line(card["node"])
		if clipped != "":
			_note("cut", moment, "%s clips '%s'" % [card["name"], clipped])
		if not rect.has_area():
			continue
		if not screen.encloses(rect):
			_note("cut", moment, "%s at %s runs off the screen" % [card["name"], rect])
		if ball.has_area() and rect.intersects(ball):
			_note("cover", moment, "%s at %s covers the ball at %s" % [card["name"], rect, ball])
		for other in _standing_words() + cards.slice(i + 1):
			if other["rect"].has_area() and rect.intersects(other["rect"]):
				_note("cover", moment, "%s at %s covers %s at %s" % [card["name"], rect, other["name"], other["rect"]])
	_look_at_trophy(moment, screen, ball)
	var shop = _game.get_node_or_null("Workshop")
	if paused and not _game.menu_held() and not (shop != null and shop.pausing()):
		_note("stop", moment, "the game is stopped with nothing to choose")


# The trophy veils the screen while the ball still rolls: its words stay off the ball, and the
# signs in the world wait behind it.
func _look_at_trophy(moment: String, screen: Rect2, ball: Rect2) -> void:
	var ceremony = _game.presentation.ceremony
	if not ceremony.active() or ceremony.view.card_alpha() <= SEEN_ALPHA:
		return
	for sign in _game.build.gates.keep_clear_rects():
		_note("cover", moment, "a gate sign at %s shows through the trophy" % [sign])
	if not ceremony.view.ceremony.has("victor"):
		return
	_seen["trophy words"] = true
	var layout := CrestCeremony.crown_layout(screen.size, ceremony.view.ceremony)
	for part in [layout.words, layout.footer]:
		if ball.has_area() and part.intersects(ball):
			_note("cover", moment, "the trophy's words at %s cover the ball at %s" % [part, ball])


# While a ride or a fall holds the screen back, no card comes up and nothing on the hushed list
# shows; what was due then comes once it lets go. A pilot's first words that were up before it
# finish, and nothing else comes up under it.
func _held_back(moment: String, hold: Callable, hushed: Array) -> void:
	_everything()
	var first_words: bool = _busy().kept()
	hold.call(true)
	await _watch(moment, 1.0)
	_everything()
	var shown := []
	var words := []
	for i in 90:
		await process_frame
		first_words = first_words and _busy().kept()
		for card in _cards():
			if not (first_words and card["name"] == "crew line"):
				shown.append(card["name"])
		for name in hushed:
			var node: CanvasItem = _game.hud.card_nodes()[name]
			if node != null and node.is_visible_in_tree() and _alpha(node) > SEEN_ALPHA:
				words.append(name)
	_t.check("%s: no card comes up" % moment, shown.is_empty(), str(shown.slice(0, 4)))
	_t.check("%s: the words stay down" % moment, words.is_empty(), str(words.slice(0, 4)))
	hold.call(false)
	var came := false
	for i in 600:
		await process_frame
		_look(moment)
		first_words = first_words and _busy().kept()
		came = came or not (first_words or _cards().is_empty())
	_t.check("%s: what waited comes afterwards" % moment, came, "waiting %s" % [_busy().waiting()])


# The Warden's name plate waits, clock and all, while the ball or the thing to hit is behind it.
func _check_plate() -> void:
	var flourish = _game.presentation.flourish
	var hud = _game.hud
	_game.get_node("Workshop").armed = false
	flourish.stop_all()
	await _settle()
	var ball: Rect2 = hud.ball_rect()
	_t.check("a plate over the ball is in the way, and one clear of it is not",
		ball.has_area() and hud.plate_in_the_way([ball.grow(40.0)], false) and not hud.plate_in_the_way([Rect2(0, 0, 4, 4)], false), str(ball))
	var wired: bool = flourish.in_the_way == hud.plate_in_the_way
	var covered := [true]
	flourish.in_the_way = func(_plates, _waiting): return covered[0]
	# A danger warning outranks the plate, so none may be up when it plays.
	_game.world.set_physics_process(false)
	for id in hud.edge_markers.held_ids():
		hud.edge_markers.note_incoming(id, 0.0, Vector3.INF)
	hud.clear_toasts()
	# A crew line still due would take the slot the covered plate gives up, and the plate would wait for it.
	var bubble = _game.get_node("Workshop").bubble
	bubble.stand_down()
	bubble.set_process(false)
	_busy().drop_all()
	flourish.play("flume_warden_reveal")
	# A few frames each: a held plate gives up after QUEUE_WAIT seconds, and a slow machine's frames are long.
	for i in 5:
		await process_frame
	var hidden: bool = flourish.keep_clear_rects().is_empty()
	var stood: float = flourish.clock
	covered[0] = false
	for i in 5:
		await process_frame
	var frozen := paused
	bubble.set_process(true)
	_t.check("a covered Warden plate waits and comes once there is room", wired and hidden and stood < 0.1 and not flourish.keep_clear_rects().is_empty() and flourish.clock > stood,
		"wired %s, hidden %s, clock %.2f then %.2f, shown %s, last %s, holder '%s', settling %s, paused %s, message '%s'" % [wired, hidden, stood, flourish.clock, flourish.keep_clear_rects(),
			flourish.played.back() if not flourish.playing and not flourish.played.is_empty() else "playing", _busy().showing(), _busy().settling(), frozen, hud.toast_on_screen()])
	flourish.in_the_way = hud.plate_in_the_way
	flourish.stop_all()
	_game.world.set_physics_process(true)


# While a core is open numbers stand beside the middle third and sound words keep out of it.
func _check_open_core() -> void:
	var hud = _game.hud
	var shut: Rect2 = hud.open_core_rect()
	var real = _game.flow.warden
	var core := OpenCore.new()
	_game.add_child(core)
	_game.flow.warden = core
	var open: Rect2 = hud.open_core_rect()
	var kept: bool = open in hud.keep_clear_rects()
	_game.flow.warden = real
	core.queue_free()
	var real_boss = _game.ctx.boss
	var reeling := ReelingBoss.new()
	reeling.warden = Reeling.new()
	_game.add_child(reeling.warden)
	_game.add_child(reeling)
	_game.ctx.boss = reeling
	var broken: Rect2 = hud.open_core_rect()
	_game.ctx.boss = real_boss
	reeling.warden.queue_free()
	reeling.queue_free()
	_t.check("a boss with its guard broken keeps the middle clear too", broken == open and open.has_area(), str(broken))
	var ball := Rect2(760.0, 400.0, 100.0, 100.0)
	var below := AimReticle.word_mid(Vector2(810.0, 300.0), 15.0, 70.0, ball)
	var above := AimReticle.word_mid(Vector2(810.0, 385.0), 15.0, 70.0, ball)
	var nowhere := AimReticle.word_mid(Vector2(810.0, 450.0), 15.0, 70.0, ball.grow(60.0))
	_t.check("the reticle's word steps off the ball", below > 300.0 and not Rect2(775.0, below - 7.5, 70.0, 15.0).intersects(ball)
			and above < 385.0 and not Rect2(775.0, above - 7.5, 70.0, 15.0).intersects(ball) and is_inf(nowhere),
		"below %.0f, above %.0f, nowhere %.0f" % [below, above, nowhere])
	var width: float = root.get_visible_rect().size.x
	var left :=DamageNumbers.beside_x(Rect2(open.position.x + 10.0, 300.0, 60.0, 30.0), open, 4.0)
	var right := DamageNumbers.beside_x(Rect2(open.end.x - 70.0, 300.0, 60.0, 30.0), open, 4.0)
	var clear := DamageNumbers.beside_x(Rect2(40.0, 300.0, 60.0, 30.0), open, 4.0)
	_t.check("an open core keeps the middle third to aim in", not shut.has_area() and is_equal_approx(open.size.x, width / 3.0) and kept
			and left + 60.0 <= open.position.x and right >= open.end.x and clear == 40.0,
		"shut %s, open %s, kept %s, numbers to %.0f, %.0f, %.0f" % [shut, open, kept, left, right, clear])


# A boss's name card is short, and gone at the first hit.
# A stage card that has to wait behind a boss stays out of sight, and the job line
# comes back instead of waiting with it.
func _check_job_line_waits() -> void:
	var hud = _game.hud
	_game.presentation.flourish.stop_all()
	ClearScreen.now(_game)
	hud.clear_toasts()
	hud.launch_card.show_stage(_game.ctx.stages, _game.ctx.stages.first_of(2), Color.WHITE, "")
	await process_frame
	await process_frame
	var under_card: bool = hud.objective_rect().has_area()
	_busy().claim("test_boss", ScreenBusy.Rank.BOSS)
	await process_frame
	await process_frame
	var waiting: bool = not hud.launch_card.showing()
	var back: bool = hud.objective_rect().has_area()
	_busy().done("test_boss")
	hud.launch_card.hide()
	_t.check("the job line comes back while the stage card waits its turn", not under_card and waiting and back,
		"under the card %s, waiting %s, back %s" % [under_card, waiting, back])


func _check_introductions() -> void:
	var flourish = _game.presentation.flourish
	var long := []
	for id in FlourishRows.ROWS:
		if id.ends_with("warden_reveal") or String(FlourishRows.row(id).get("on", "")) == "arrival":
			for piece in FlourishRows.pieces(id, false):
				if piece.kind == "card" and float(piece["for"]) > 2.0:
					long.append(id)
	flourish.stop_all()
	ClearScreen.now(_game)
	var covered: Callable = flourish.in_the_way
	flourish.in_the_way = Callable()
	_game.world.set_physics_process(false)
	await _settle()
	flourish.play("flume_warden_reveal")
	for i in 5:
		await process_frame
	var up := _story_cards()
	_game.events.player_hit.emit(1.0, "test")
	await process_frame
	await process_frame
	_t.check("a boss's name card is two seconds or less and leaves at the first hit", long.is_empty() and up == 1 and _story_cards() == 0,
		"long %s, up %d, after the hit %d" % [long, up, _story_cards()])
	flourish.in_the_way = covered
	_game.world.set_physics_process(true)


func _story_cards() -> int:
	var up := 0
	for node in _game.presentation.flourish.live_nodes():
		if is_instance_valid(node) and not node.is_queued_for_deletion() and String(node.get_meta("flourish_kind", "")) == "card":
			up += 1
	return up


# Every way a card or caption comes up, handed no words: none of them draws its box.
func _check_empty_boxes() -> void:
	var shop = _game.get_node("Workshop")
	var hud = _game.hud
	_game.presentation.flourish.stop_all()
	ClearScreen.now(_game)
	hud.clear_toasts()
	hud.pickup_lines.lines.clear()
	shop.bubble.stand_down()
	shop.armed = false
	await _settle()
	var message: Control = hud.card_nodes()["message"]
	var banner = _game.presentation.banner
	var raises := {
		"message": [func(): hud.toast("  "), func(): return message.is_visible_in_tree() and hud.toast_on_screen().strip_edges() == ""],
		"crew line": [func(): shop.bubble.bark({"text": ""}, "shop_bought"), func(): return shop.bubble.is_visible_in_tree() and shop.bubble.text.strip_edges() == ""],
		"find banner": [func(): banner.show_discovery("", "part", "", "Found", "blank"), func(): return banner.has_queued("blank")],
		"pickup names": [func(): hud.pickup_lines.show_line(" ", Color.WHITE, 0, 2.0), func(): return hud.pickup_lines.lines.any(func(entry: Array): return String(entry[0]).strip_edges() == "")],
	}
	var drawn := []
	for name in raises:
		_busy().drop_all()
		raises[name][0].call()
		if name == "crew line" and T.plant_active("--plant-empty-box"):
			shop.bubble.visible = true
		for i in 20:
			await process_frame
			if raises[name][1].call() and not name in drawn:
				drawn.append(name)
	_t.check("a box without words is never drawn", drawn.is_empty(), "drawn %s" % [drawn])

	# The opening crew ticket folds: its plate leaves with its words.
	var line := Label.new()
	line.text = "Boots are here. They aren’t."
	var ticket := CrewTicket.new(line, 424.0, 64.0)
	var blank := CrewTicket.new(Label.new(), 424.0, 64.0)
	root.add_child(ticket)
	root.add_child(blank)
	ticket.advance(CrewTicket.READ + CrewTicket.FOLD * 0.2, false)
	var half: float = ticket.box_alpha()
	var same := is_equal_approx(half, line.modulate.a)
	ticket.advance(CrewTicket.READ + CrewTicket.FOLD, false)
	_t.check("the crew ticket's plate goes with its words", blank.box_alpha() == 0.0 and same and half > 0.0 and ticket.box_alpha() == 0.0,
		"blank %.2f, half folded %.2f, folded %.2f" % [blank.box_alpha(), half, ticket.box_alpha()])
	ticket.queue_free()
	blank.queue_free()

	var wordless := _wordless(FlourishRows.ROWS)
	var planted := _wordless({"planted": {"full": [{"kind": "caption", "text": ["Words.", " "]}]}})
	_t.check("every written card and caption has words", wordless.is_empty() and planted == ["planted"], "wordless %s, planted %s" % [wordless, planted])


# Rows with a card, stamp, caption or panel that would come up blank.
func _wordless(rows: Dictionary) -> Array:
	var out := []
	for id in rows:
		for cut in ["full", "short"]:
			for piece in rows[id].get(cut, []):
				var words = null
				match String(piece.get("kind", "")):
					"card":
						words = piece["card"][0]
					"stamp", "caption":
						words = piece["text"]
					"panels":
						words = piece["texts"]
				if words != null and _blank(words) and not id in out:
					out.append(id)
	return out


func _blank(words) -> bool:
	if words is Array:
		return words.is_empty() or words.any(_blank)
	return String(words).strip_edges() == ""


# A Warden's name behind a card is given up in time, but not behind words that keep the card to their end.
func _check_kept_words() -> void:
	var flourish = _game.presentation.flourish
	var covered: Callable = flourish.in_the_way
	flourish.in_the_way = Callable()
	_game.world.set_physics_process(false)
	var left := {}
	for keeps in [false, true]:
		flourish.stop_all()
		ClearScreen.now(_game)
		await _settle()
		_busy().claim("words", ScreenBusy.Rank.VICTORY)
		_busy().keep("words", keeps)
		flourish.play("flume_warden_reveal")
		for i in ceili(flourish.QUEUE_WAIT) + 2:
			flourish._process(1.0)
		left[keeps] = [flourish.playing, flourish.clock > 0.1]
		_busy().done("words")
	for i in 5:
		await process_frame
	_t.eq("a Warden's name waits out the words that keep the card, and gives up behind any other", left, {false: [false, false], true: [true, false]})
	_t.check("and it is up as soon as they are gone", flourish.playing and flourish.clock > 0.0, "clock %.2f" % flourish.clock)
	flourish.stop_all()
	flourish.in_the_way = covered
	_game.world.set_physics_process(true)


# A line with no later chance is read before the park's stamp, which comes when it would have come. With no time for that
# it waits until the stamp is gone. A ride holds off everything else, not this.
func _check_last_line() -> void:
	const NEEDS := 3.3
	const STEP := 1.0 / 60.0
	var flourish = _game.presentation.flourish
	var bubble = _game.get_node("Workshop").bubble
	_game.world.set_physics_process(false)
	var due := {}
	var may := {}
	var up_to := 0.0
	for spoken in [false, true]:
		flourish.stop_all()
		ClearScreen.now(_game)
		await _settle()
		flourish.play("highdraft_clear")
		var clock := 0.0
		while clock < 12.0 and flourish.playing:
			clock += STEP
			if spoken and clock >= 0.5 and not may.has("early"):
				may.early = bubble.open_for_last(NEEDS)
				bubble.say_last("cannon", "Words that have to be read now.")
				up_to = clock + NEEDS
			if spoken and clock >= up_to and up_to > 0.0:
				if up_to < INF:
					may.stood = bubble.still_up("Words that have to be read now.")
				up_to = INF
				bubble.give_way()
			if not spoken and clock >= 2.0 and not may.has("late"):
				may.late = bubble.open_for_last(NEEDS)
			if not due.has(spoken) and flourish.clock > 0.0:
				due[spoken] = clock
				may["under the stamp"] = bubble.open_for_last(0.1)
			flourish._process(STEP)
			bubble._process(STEP)
		# Words that were up take a few drawn frames to fade, so this is asked where none were.
		if not spoken:
			may.after = bubble.open_for_last(NEEDS)
	_t.check("the stamp comes when it would have come without the line", due.size() == 2 and absf(due[true] - due[false]) <= 0.5, str(due))
	_t.eq("the last line goes before it or after it", may,
		{"late": false, "under the stamp": false, "after": true, "early": true, "stood": true})
	flourish.stop_all()
	ClearScreen.now(_game)
	await _settle()
	_game.ctx.carry.ride("test", true)
	var riding: Array = [bubble.open_for_line(false), bubble.open_for_last(NEEDS)]
	bubble.say_last("cannon", "Words that have to be read now.")
	for i in 30:
		bubble._process(STEP)
	riding.append(bubble.still_up("Words that have to be read now."))
	_game.ctx.carry.ride("test", false)
	_t.eq("on a ride it may start, any other may not, and it stays", riding, [false, true, true])
	bubble.stand_down()
	_game.world.set_physics_process(true)


# A card taken by words that keep it comes back when they let go, though the ball was thrown meanwhile. Any other
# card waits until the ball is down, also one that a warning took.
func _check_lent() -> void:
	var busy = _busy()
	var back := {}
	for keeps in [true, false]:
		busy.drop_all()
		busy.claim("stamp", busy.Rank.STAGE)
		busy.claim("words", busy.Rank.BOSS)
		busy.keep("words", keeps)
		_game.events.player_hit.emit(1.0, "test")
		var early: bool = busy.claim("stamp", busy.Rank.STAGE) and keeps
		busy.keep("words", false)
		busy.claim("words", busy.Rank.LINE)
		var other: bool = busy.claim("other", busy.Rank.STAGE)
		back[keeps] = [early, other, busy.claim("stamp", busy.Rank.STAGE)]
	busy.drop_all()
	_t.eq("a card lent to kept words comes back in the air, and no other does", back, {true: [false, false, true], false: [false, false, false]})


# Thrown or just hit, nothing new comes up but danger; at speed no sign stands ahead of the ball.
func _check_settling() -> void:
	var busy = _busy()
	var player = _game.player
	var hud = _game.hud
	busy.drop_all()
	player.state.grounded = false
	player.state.velocity = Vector3(0.0, 0.0, -20.0)
	busy.step(busy.FLIGHT_S + 0.05)
	var thrown: bool = busy.claim("probe", busy.Rank.STORY)
	var danger: bool = busy.claim("warning", busy.Rank.BOSS)
	busy.done("warning")
	player.state.grounded = true
	busy.step(0.02)
	var landed: bool = busy.claim("probe", busy.Rank.STORY)
	busy.done("probe")
	_game.events.player_hit.emit(1.0, "test")
	var struck: bool = busy.claim("probe", busy.Rank.STORY)
	busy.step(busy.HIT_S + 0.05)
	var after: bool = busy.claim("probe", busy.Rank.STORY)
	busy.done("probe")
	_t.check("thrown or just hit only danger comes up", not thrown and danger and landed and not struck and after,
		"thrown %s, danger %s, landed %s, struck %s, a second later %s" % [thrown, danger, landed, struck, after])
	var cam: Camera3D = _game.camera.cam
	var size: Vector2 = root.get_visible_rect().size
	var anchor := Node3D.new()
	_game.add_child(anchor)
	anchor.global_position = cam.project_position(size * 0.5, 6.0)
	var sign := WorldPrompt.new()
	hud.add_child(sign)
	sign.attach(anchor, Vector3.ZERO, 500.0)
	sign.set_parts("Cache")
	var ahead := Rect2(size.x / 3.0, 0.0, size.x / 3.0, size.y)
	player.state.velocity = Vector3.ZERO
	hud.place_prompts(size, true)
	sign.set_interact("obj_vault", "", "", -1.0)
	hud.place_prompts(size, true)
	_t.check("a sign with nothing to say draws no plate", not sign.visible)
	sign.set_interact("obj_vault", "", "", 0.4)
	hud.place_prompts(size, true)
	_t.check("a filling ring is something to say", sign.visible)
	sign.set_parts("Cache")
	sign.gauge = -1.0
	hud.place_prompts(size, true)
	var slow: bool = sign.visible and Rect2(sign.position, sign.size).intersects(ahead)
	player.state.velocity = Vector3(0.0, 0.0, -25.0)
	hud.place_prompts(size, true)
	var fast: bool = sign.visible and Rect2(sign.position, sign.size).intersects(ahead)
	player.state.velocity = Vector3.ZERO
	_t.check("no sign ahead of the ball at speed", slow and not fast, "standing %s, at 25 m/s %s" % [slow, fast])
	sign.free()
	anchor.free()


func _check_bar() -> void:
	var hud = _game.hud
	var home: Vector2 = hud.ability_bar.position
	var bar := Rect2(home, Vector2(400, 90))
	_t.check("a ball at the tools' edge has its own limit for leaving", not hud.bar_behind(Rect2(home - Vector2(170, 0), Vector2(160, 90)), bar, false)
		and hud.bar_behind(Rect2(home - Vector2(170, 0), Vector2(160, 90)), bar, true))
	var player = _game.player
	var was: Vector3 = player.shown_position()
	var cam: Camera3D = _game.camera.cam
	var moved := 0
	var dimmed := 1.0
	for i in 30:
		player.reset_to(cam.project_position(home + Vector2(60, 30), 8.0), Vector3.ZERO)
		await process_frame
		moved += int(hud.ability_bar.position != home)
		dimmed = minf(dimmed, hud.ability_bar.modulate.a)
	_t.check("the tools keep their place when the ball rolls behind them, and let it show through",
		dimmed < 1.0 and moved == 0, "moved in %d of 30 frames, seen at %.2f" % [moved, dimmed])
	player.reset_to(was, Vector3.ZERO)


func _watch(moment: String, seconds := WATCH_S) -> void:
	var left := seconds
	var frame := 0
	while left > 0.0:
		# At a frame's start the layout is last frame's and the camera already this one's.
		await _last.ran
		left -= maxf(_game.get_process_delta_time(), 1.0 / 240.0)
		frame += 1
		if frame % 60 == 1:
			_game.run.add_cogs(1)
		if T.plant_active("--plant-stop") and frame == 20:
			paused = true
		_look(moment)
		if T.plant_active("--plant-stop") and frame == 22:
			paused = false


func _fresh_part() -> String:
	for id in Parts.ids():
		if not _game.run.parts.has(id) and not _game.presentation.ceremony.seen(id):
			return id
	return ""


# Lets a jump of the test's own (a cleared screen, a moved ball) play out before looking again.
func _settle() -> void:
	for i in 60:
		await process_frame


# Everything that can speak, in one frame.
func _everything() -> void:
	var events = _game.events
	_game.run.add_part(_fresh_part(), "cache")
	events.achievement_earned.emit("first_win")
	_game.codex.lore_found.emit("test_note")
	events.event_announced.emit("monsoon_buildup", 8.0, Vector3.INF)
	events.panel_gained.emit(load("res://src/build/panels.gd").ids()[0], 1, _game.player.shown_position(), false)
	_game.hud.toast("A message raised with everything else")
	if _game.radio_deck != null:
		_game.radio_deck.dial.swell()
	_game.build.field_rig.reacted.emit("Thermal Shatter Steam", _game.player.shown_position())


func _run() -> void:
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	root.add_child(_last)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	if T.plant_active("--plant-two-cards"):
		var yes := NoOwner.new()
		_game.ctx.screen_busy.add_child(yes)
		yes.setup(_game.ctx)
		_game.ctx.screen_busy = yes
		_game.hud._busy = yes
		_game.hud.pickup_lines.busy = yes
		_game.presentation.banner._busy = yes

	# The first moment of control: the stage's name, the crew's line, the driving lesson and a chosen part.
	_game.run.add_part(_fresh_part(), "gate")
	await _watch("first moment of a stage")
	_everything()
	await _watch("everything at once")

	var flourish = _game.presentation.flourish
	_game.events.warden_sighted.emit(_game.run.stage)
	_everything()
	await _watch("the Warden comes into view")

	flourish.play("brindle_arrival")
	_everything()
	await _watch("the boss arrives")

	flourish.play("brindle_rout")
	# Under test a trophy comes up as a small card unless its staging is switched on.
	_game.presentation.ceremony.crest_armed = true
	_game.run.add_part(BossRules.CREST_PART, "boss")
	_everything()
	await _watch("the boss falls", WATCH_S * 1.5)

	_game.hud.launch_card.show_stage(_game.ctx.stages, _game.ctx.stages.first_of(2), Color.WHITE, "")
	flourish.play("dig_clear")
	flourish.play("dig_cold_open")
	_everything()
	await _watch("arriving in a new world")

	_game.hud.clear_toasts()
	# Whatever the world raised last goes, so the card the player asks for has an empty screen.
	_game.presentation.banner.dismiss()
	ClearScreen.cards(_game)
	_game.radio_deck.turn(1)
	_look("the player turns the radio dial")
	await _watch("the player turns the radio dial", 1.0)
	_everything()
	await _watch("everything lands on an open radio card")

	# Everything lands while a forge is within reach: each takes its turn.
	flourish.stop_all()
	_game.radio_deck.dial.fold()
	ClearScreen.now(_game)
	await _settle()
	_game.get_node("Workshop").armed = true
	_game.run.add_cogs(500)
	_game.player.reset_to(_game.world.activities.sites[0].global_position + Vector3.UP * 8.0)
	await _settle()
	_everything()
	await _watch("a forge within reach")
	# A choice that opened there stops the game until it is made, and nobody makes it here.
	_game.get_node("Workshop").armed = false
	_game.get_node("Workshop").close_all()
	await _settle()
	_t.check("the game runs on after the forge", not paused, "holder '%s'" % _busy().showing())

	_game.player.reset_to(_game.world.activities.sites[0].global_position + Vector3.UP * 30.0)
	_game.hud.clear_toasts()
	ClearScreen.cards(_game)
	await _held_back("a ride through a tube", func(on: bool): _game.ctx.carry.ride("test", on), ["job line", "key prompts", "radio chip"])
	var faller := Faller.new()
	_game.add_child(faller)
	await _held_back("a big enemy falling", func(on: bool):
		if on:
			faller.add_to_group(ScreenCards.FALLING)
		else:
			faller.remove_from_group(ScreenCards.FALLING), [])

	await _check_bar()
	_check_settling()
	_check_lent()
	await _check_plate()
	await _check_empty_boxes()
	_check_open_core()
	await _check_job_line_waits()
	await _check_introductions()
	await _check_kept_words()
	await _check_last_line()

	for name in ["stage card", "message", "find card", "story card", "story stamp", "radio card", "trophy words", "health", "count", "tools"]:
		_t.check("the moments raised a %s" % name, _seen.has(name), "seen %s" % [_seen.keys()])
	_t.check("one card at a time", _faults["two"] == "", _faults["two"])
	_t.check("nothing is cut off", _faults["cut"] == "", _faults["cut"])
	_t.check("nothing covers the ball or other words", _faults["cover"] == "", _faults["cover"])
	_t.check("no stop without a choice", _faults["stop"] == "", _faults["stop"])
	quit(_t.verdict())
