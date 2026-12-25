extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const Rows := preload("res://src/presentation/flourish_rows.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const T := preload("res://tests/support/t.gd")
const Worlds := preload("res://src/core/worlds.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")

# World 1's stage beats (unit 4) and the shared flourish player.
#   rows     every row's full form is 6 s or less and its short form 2.5 s or less; piece kinds and
#            slots are known; every line keeps the word cap and lore lines carry no exclamation mark
#   seeds    the same seed resolves the same words; across seeds the variant lines do vary
#   budget   the repeat run's short forms of world 1's rows add to 10 s or less (ledger: 30 s for all)
#   live     in a park Game: a returning player's stage 1 entry plays cold_open in full, held at 0 s; it
#            stays out of the top, toast, prompts and bottom bands; a fresh press before SKIP_GRACE does
#            nothing, one after ends it and is not consumed; a paused tree hides it and stops its
#            clock; the run's "flourishes" meta records it; a second run plays the short form
#   order    a higher row ends a lower one; an equal or lower one waits and plays after
#   once     Brindle's rout is named once (ruling cx, FX-08): only the rout row's stamp says
#            ROUTED; the victory heading, the shift log after it and its lines never name the rout or
#            the Admiral; the arrival card shares no stat with the title reel's card
#   hooks    rescue_completed("rivet"), the meltdown Warden's engage, world 1's last unseal and
#            world 2's entry each start their row, and the title screen ends a row and its queue
# Evidence limit: headless rules and layout rectangles, not how it reads at the sitting.

const SEED := 23
const WORLD_ONE := ["cold_open", "rivet_freed", "flume_warden_reveal", "spillway_clear", "brindle_chase"]

# One place to roll to before the Warden, as the park's layout file writes it.
const STOP := {"at": [40, -300], "until": [35, -305, 45, -295]}


# The words of the finds at the gates.
class GateWords:
	extends Node
	var words := Rect2()

	func keep_clear_rects() -> Array[Rect2]:
		return [words]


var _t := T.new("flourish_test")
var _game


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	_rows()
	_named_once()
	_fight_cards()
	_seeds()
	_last_lines()
	_budget()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	var player = _game.presentation.flourish
	_t.check("10 presentation builds the player", player is FlourishPlayer, str(player))
	_stage_name_once()
	await _live(player)
	await _held_stamp(player)
	_ticket_timing(player)
	await _sweep(player)
	await _order(player)
	await _hooks(player)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


func _held_stamp(player) -> void:
	var previous: Callable = player.hold_intro
	player.hold_intro = func(): return true
	player.play("cold_open", SEED, {}, "full")
	var waiting: Control = player.live_nodes()[0]
	_t.check("Drive holds the crew ticket from its first frame", not waiting.is_visible_in_tree())
	await _frames(2)
	_t.check("a held ticket has its full reading time left", player.clock == 0.0 and not waiting.is_visible_in_tree())
	player.stop_all()
	player.play("spillway_clear", SEED, {}, "short")
	var stamp: Control = player.live_nodes()[0]
	_t.check("the next stamp appears immediately without flashing the held ticket",
		stamp.is_visible_in_tree() and not waiting.is_visible_in_tree())
	paused = true
	player.advance(0.0)
	_t.check("pausing hides the stamp even on a manual step", not stamp.is_visible_in_tree())
	paused = false
	player.advance(0.0)
	_t.check("a manual step restores the stamp before the next process frame", stamp.is_visible_in_tree())
	player.stop_all()
	player.hold_intro = previous


func _ticket_timing(player) -> void:
	var saved := FlourishPlayer.reduced_motion
	for hz in [60, 90, 120]:
		for calm in [false, true]:
			FlourishPlayer.reduced_motion = calm
			player.play("cold_open", SEED, {}, "full")
			var crew = player.live_nodes()[0]
			var badge: Rect2 = crew.badge_rect()
			var before: float = crew.size.x
			var dt: float = 1.0 / hz
			var folding := false
			var ticks := 0
			while crew.size.x > badge.size.x and ticks < hz * 3:
				player.advance(dt)
				ticks += 1
				folding = folding or (crew.size.x < before and crew.size.x > badge.size.x)
			var span: float = crew.READ + (0.0 if calm else crew.FOLD)
			_t.check("at %d Hz a crew line folds once, still %s" % [hz, calm],
				before > badge.size.x and folding != calm and absf(ticks * dt - span) <= dt + 0.0001
				and crew.size.x == badge.size.x, "%.3fs" % (ticks * dt))
			player.stop_all()
	FlourishPlayer.reduced_motion = saved


func _rows() -> void:
	for id in Rows.ROWS:
		_t.check("01 %s full form within %s s" % [id, Rows.cap(id, false)], Rows.length(id, false) > 0.0 and Rows.length(id, false) <= Rows.cap(id, false),
			"%.2f s" % Rows.length(id, false))
		_t.check("02 %s short form within %s s" % [id, Rows.cap(id, true)], Rows.length(id, true) > 0.0 and Rows.length(id, true) <= Rows.cap(id, true),
			"%.2f s" % Rows.length(id, true))
		var bad: Array = []
		for form in ["full", "short"]:
			for piece in Rows.pieces(id, form == "short"):
				if not piece.kind in Rows.KINDS or (piece.has("slot") and not piece.slot in Rows.SLOTS):
					bad.append("%s %s" % [form, piece.kind])
		_t.eq("03 %s pieces have known kinds and slots" % id, bad, [])
		var long_lines: Array = Rows.lines(id).filter(func(line): return Rows.words(line) > Rows.LINE_WORD_CAP)
		_t.eq("04 %s lines within %d words" % [id, Rows.LINE_WORD_CAP], long_lines, [])
		var loud: Array = []
		for form in ["full", "short"]:
			for piece in Rows.pieces(id, form == "short"):
				if piece.kind in ["caption", "card"]:
					for line in Rows.lines(id):
						if line.contains("!") and not line in loud and _in_piece(piece, line):
							loud.append(line)
		_t.eq("05 %s lore lines are dry (no exclamation marks)" % id, loud, [])
	_t.eq("06 world 1's rows are all present", WORLD_ONE.filter(func(id): return Rows.has(id)), WORLD_ONE)


# The card before a big fight tells what to do in its first minute, and it is read in the 1.3 s it stands there.
func _fight_cards() -> void:
	var fights: Array = Rows.ROWS.keys().filter(func(id): return String(Rows.row(id).get("on", "")) in ["warden_reveal", "arrival"])
	_t.eq("07 the big fights that have a card", fights.size(), 8)
	for id in fights:
		var said := []
		for short in [false, true]:
			for piece in Rows.pieces(id, short).filter(func(p): return p.has("card")):
				said.append(piece.card)
		_t.check("08 %s says the same at every meeting: a name and one line" % id,
			said.size() == 2 and said[0] == said[1] and said[0].size() == 2 and said[0][1] is String, str(said))
		_t.check("09 %s in seven words at most" % id, said.all(func(card): return card[1] is String and Rows.words(card[1]) <= 7), str(said))
	_t.eq("10 the pump's card is silent about the flood, which comes only in the last round",
		Rows.lines("flume_warden_reveal").filter(func(line): return String(line).to_lower().contains("flood")), [])


func _in_piece(piece: Dictionary, line: String) -> bool:
	return str(piece.get("text", "")).contains(line) or str(piece.get("card", "")).contains(line)


# The stage card owns the stage's name, so the cold open's captions do not open with it.
func _stage_name_once() -> void:
	var names: Array = [String(_game.ctx.stages.of(1)["name"]), String(Worlds.ROWS[0]["name"])]
	var begins: Array = []
	var seen := 0
	for piece in Rows.pieces("cold_open", false).filter(func(p): return p.kind == "caption"):
		var variants: Array = piece.text if piece.text is Array else [piece.text]
		for line in variants:
			seen += 1
			if names.any(func(n): return String(line).begins_with(n)):
				begins.append(line)
	_t.check("c1 no cold open caption begins with the stage's name", seen > 0 and begins.is_empty(), "%d lines, names %s, begin with one: %s" % [seen, names, begins])


func _named_once() -> void:
	var boss: Dictionary = Worlds.BOSSES["brindle"]
	var stamps := Rows.pieces("brindle_rout", false).filter(func(p): return p.kind == "stamp")
	_t.eq("23 the rout stamp names the defeated boss", stamps.map(func(p): return p.text), ["BRINDLE ROUTED"])
	var after := [String(boss.title), String(boss.victory)]
	after.append_array(Rows.lines("spillway_clear"))
	var named := after.filter(func(line): return String(line).to_lower().contains("rout") or String(line).to_lower().contains("admiral"))
	_t.eq("24 the victory card and the shift log never name the rout again", named, [])
	var title_card: Array = TitleIntros.row("brindle").card
	var arrival: Array = Rows.pieces("brindle_arrival", false).filter(func(p): return p.kind == "card")[0].card
	var shared := arrival.slice(2).filter(func(field): return field in title_card.slice(2))
	_t.eq("25 the arrival card's stats are not the title reel's", shared, [])


func _seeds() -> void:
	_t.eq("20 the same seed gives the same words", Rows.resolve("dig_cold_open", false, 7), Rows.resolve("dig_cold_open", false, 7))
	var seen := {}
	for s in 16:
		seen[Rows.resolve("dig_cold_open", false, s)[0].text] = true
	_t.check("21 sixteen seeds show more than one cold-open line", seen.size() > 1, "%d distinct" % seen.size())
	var plain := []
	var rammed := []
	for id in ["rivet_freed", "kest_freed", "tally_freed"]:
		for short in [false, true]:
			plain.append_array(Rows.resolve(id, short, SEED))
			rammed.append(Rows.resolve(id, short, SEED, "rammed").map(func(p): return [p.kind, p.get("text", ""), float(p.at) + float(p["for"])]))
	_t.eq("22 a freeing writes nothing: the freed one comes out and shows it", plain, [])
	var told := [["caption", "Opened from outside.", 2.0]]
	_t.eq("22b a rammed cage is told in one two-second line, the same for all three pilots", rammed, [told, told, told, told, told, told])


# A line after a boss has fallen stands on the boss's own dark plate, over any ground.
func _last_lines() -> void:
	for id in ["brindle_rout", "mind_hired"]:
		var line: Dictionary = Rows.pieces(id, false).filter(func(p): return p.kind == "caption")[0]
		var player := FlourishPlayer.new()
		root.add_child(player)
		player.setup(null)
		player.play(id, 1, {}, "full")
		player.advance(float(line.at) + 0.05)
		var plates := player.live_nodes().filter(func(node): return node.get_meta("flourish_kind", "") == "caption")
		var plate = plates[0] if plates.size() == 1 else null
		_t.check("31 %s's line is on the dark plate" % id, plate is PanelContainer and (plate.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == Palette.STEEL_PLATE, str(plates))
		if plate != null:
			var label: Label = plate.find_children("*", "Label", true, false)[0]
			_t.check("32 with its words whole and large enough", label.text == line.text and label.get_theme_font_size("font_size") >= WordBudget.CAPTION_MIN_PX, "%s %d" % [label.text, label.get_theme_font_size("font_size")])
		player.free()


func _budget() -> void:
	var total := 0.0
	for id in WORLD_ONE:
		total += Rows.length(id, true)
	_t.check("30 world 1's repeat-run beats are 10 s or less on screen", total <= 10.0, "%.2f s" % total)


# The goal's lamp stands at the edge where the note lies: `stop`: for a stop on the way, else for the Warden.
func _caption_arrow(player, size: Vector2, stop: bool) -> void:
	var what := "stop on the way" if stop else "Warden"
	_t.check("the goal is the %s" % what, _game.flow.goal_stop().is_finite() == stop)
	var caption := Rect2()
	for node in player.live_nodes():
		if node is Control and node.get_meta("flourish_kind", "") == "caption":
			caption = node.get_global_rect()
			break
	var marks = _game.hud.edge_markers
	var view := EdgeMarkers.view_rect(size)
	var centre := size * 0.5
	var home := Vector2(view.position.x, caption.get_center().y)
	var cam: Camera3D = _game.camera.cam
	var target := cam.project_position(centre + (home - centre) * 1.5, 20.0)
	# One lamp stands at the edge, and it is the goal's: a stop, or the place the Warden sends the player to.
	# Neither can be moved, so the camera turns.
	var warden: Node3D = _game.flow.warden
	var place = warden.where_now() if warden.has_method("where_now") else null
	var goal: Vector3 = _game.flow.goal_stop() if stop else (place if place != null else warden.global_position)
	var looked := cam.global_basis
	var smooth := cam.physics_interpolation_mode
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var eye := cam.global_position
	cam.global_basis = Basis(Quaternion(eye.direction_to(target), eye.direction_to(goal))) * looked
	var heading := (home - centre).normalized()
	var arrows: Array = marks.markers(size).filter(func(row):
		return row.has("dir") and row.dir.dot(heading) > 0.999999)
	cam.global_basis = looked
	cam.physics_interpolation_mode = smooth
	if not _t.eq("The lamp for the %s, aimed through a shift note, remains on the edge" % what, arrows.size(), 1):
		return
	var arrow: Dictionary = arrows.front()
	var home_box := EdgeMarkers.edge_footprint(home, arrow.dir, arrow.size)
	var actual := EdgeMarkers.edge_footprint(arrow.at, arrow.dir, arrow.size)
	_t.check("The lamp for the %s clears the visible shift note" % what, home_box.intersects(caption) and not actual.intersects(caption),
		"note %s, home %s, drawn %s" % [caption, home_box, actual])


# The player chooses by the gates' own words: a crew line over them waits, and stays away until they are clear of it.
func _at_the_gates(player, line: Control) -> void:
	var gates := GateWords.new()
	gates.add_to_group(FlourishPlayer.SPEECH_KEEP_CLEAR_GROUP)
	gates.words = Rect2(line.get_global_rect().end + Vector2(6.0, 0.0), Vector2(200.0, 60.0))
	root.add_child(gates)
	await _frames(2)
	_t.check("44c a crew line beside a gate's words stays", line.is_visible_in_tree())
	var beside := gates.words
	gates.words = line.get_global_rect()
	await _frames(2)
	var held: float = player.clock
	await _frames(2)
	_t.check("44d over a gate's words it waits, and its clock with it", not line.is_visible_in_tree() and player.clock == held)
	gates.words = beside
	await _frames(2)
	_t.check("44e it does not come back while they are close by", not line.is_visible_in_tree())
	gates.free()
	await _frames(2)
	_t.check("44f it is back when they are gone", line.is_visible_in_tree())


func _live(player) -> void:
	# The first time a player meets the cold open it draws no ticket (first_minute_test). These checks
	# are about the ticket, so that time is behind them.
	_game.ctx.profile.mark_seen(Rows.SEEN_PREFIX + "cold_open" + FlourishPlayer.NO_TICKET)
	_game.ctx.terrain.map_for(1).goal_stops = [STOP]
	# What a park shows before its Warden is park_lead_test's.
	_game.world.park_lead.set_physics_process(false)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# A run opens with the ball falling in, and nothing new comes up in flight: these checks are about
	# the card, so the ball is held at rest.
	_game.player.set_frozen(true)
	_game.player.set_physics_process(false)
	_game.player.state.grounded = true
	_game.player.state.velocity = Vector3.ZERO
	await _frames(3)
	_t.check("40 a run's stage 1 entry plays cold_open", player.playing and player.id == "cold_open", "%s %s" % [player.playing, player.id])
	_t.check("41 first play is the full form", not player.short, "short %s" % player.short)
	_t.check("42 the profile is not marked until the row has shown", not _game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "cold_open"), "")
	var lessons = _game.hud.first_steps
	_t.check("a park opens with the ticket: no driving lesson and no stage card",
		not lessons.drive_leads() and not _game.hud.launch_card.visible and player.live_nodes()[0].is_visible_in_tree(), str(player.clock))
	while not lessons.retired("roll"):
		lessons.profile.add_use("roll")
	var gate = _game.ctx.screen_busy
	player.stop_all()
	_game.hud.launch_card.show_card("obj_beacon", "Stage", Color.WHITE)
	await _frames(1)
	player.play("cold_open")
	await _frames(1)
	_t.check("a hidden crew line leaves discovery chimes free", not gate.opening_line.call())
	await _frames(2)
	_t.check("the crew line waits behind the stage card", gate.showing() == "hud:launch" and not player.live_nodes()[0].is_visible_in_tree(),
		"holder '%s'" % gate.showing())
	_game.hud.launch_card.hide()
	await _frames(2)
	player.advance(1.6)
	await _frames(1)
	var size: Vector2 = root.get_visible_rect().size
	_caption_arrow(player, size, true)
	# Past the stop the Warden is the goal.
	var began: Vector3 = _game.player.ball_position()
	_game.player.reset_to(Vector3(STOP.at[0], began.y, STOP.at[1]))
	for i in 3:
		await physics_frame
	_game.player.reset_to(began)
	await _frames(1)
	_caption_arrow(player, size, false)
	_t.check("a visible crew line holds discoveries", gate.opening_line.call())
	var ticket := Rect2()
	var lines := []
	for node in player.live_nodes():
		for label in node.find_children("*", "Label", true, false):
			if label.is_visible_in_tree():
				lines.append(label.text)
		var bounds: Rect2 = node.get_global_rect()
		ticket = ticket.merge(bounds) if ticket.has_area() else bounds
	_t.check("one shift ticket keeps the lane ahead of the ball clear",
		player.live_kinds() == ["caption"] and lines.size() == 1 and lines[0] in Rows.pieces("cold_open", false)[0].text
		and player.live_nodes()[0].accessibility_name == "Pump Crew"
		and ticket.end.x <= size.x * 0.34 and ticket.size.y <= size.y * 0.17,
		"%s at %s" % [player.live_kinds(), ticket])
	var clashes: Array = []
	for node in player.live_nodes():
		if not node is Control:
			continue
		var rect: Rect2 = node.get_global_rect()
		for band in ["top", "toasts", "prompts", "bottom"]:
			if rect.intersects(ScreenRegions.rect(band, size)):
				clashes.append("%s over %s" % [node.name, band])
	_t.check("43 nothing over the top, toast, prompts or bottom bands", clashes.is_empty() and player.live_nodes().size() == 1 and lines.size() == 1,
		"%d pieces; %s" % [player.live_nodes().size(), clashes])
	paused = true
	var before: float = player.clock
	await _frames(3)
	_t.check("44 a paused tree hides the row and stops its clock", not player._layer.visible and player.clock == before, "clock %.3f -> %.3f" % [before, player.clock])
	paused = false
	await _frames(2)
	var resumed = player.live_nodes()[0]
	_t.check("44b after a pause only the crew helmet returns", resumed.is_visible_in_tree()
		and resumed.size.x == resumed.badge_rect().size.x and resumed.size.x < ticket.size.x
		and not resumed.find_children("*", "Label", true, false).any(func(label): return label.is_visible_in_tree()))
	await _at_the_gates(player, resumed)
	player.stop_all()
	_t.check("42b a full row cut before SEEN_SHARE stays unseen", not _game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "cold_open"), "")
	_game.run.set_meta("flourishes", [])
	player.play("cold_open")
	var press := InputEventKey.new()
	press.keycode = KEY_SPACE
	press.pressed = true
	root.push_input(press)
	_t.check("45 a press inside the grace leaves the row up", player.playing, "clock %.2f" % player.clock)
	player.advance(FlourishPlayer.SKIP_GRACE)
	var steer := InputEventKey.new()
	steer.keycode = KEY_W
	steer.physical_keycode = KEY_W
	steer.pressed = true
	root.push_input(steer)
	_t.check("45b steering after the grace leaves the row up", player.playing, "")
	var steer_up := steer.duplicate()
	steer_up.pressed = false
	root.push_input(steer_up)
	var heard := [false]
	var listener := Listener.new()
	listener.heard = heard
	root.add_child(listener)
	var press2 := InputEventKey.new()
	press2.keycode = KEY_SPACE
	press2.pressed = true
	root.push_input(press2)
	_t.check("46 a press after the grace ends the row", not player.playing, "playing %s" % player.playing)
	_t.check("47 and the press still reaches play", heard[0], "")
	listener.free()
	var log: Array = _game.run.get_meta("flourishes", [])
	_t.check("48 the run's flourishes meta records it", log.size() == 1 and log[0].id == "cold_open" and log[0].skipped and log[0].cut == "skipped"
		and log[0].held == 0.0 and log[0].full, str(log))
	player.play("cold_open")
	_t.check("48b an early skip leaves the full form for next time", not player.short, "")
	player.advance(Rows.length("cold_open", false) + 0.01)
	_t.check("48c a row shown out marks the profile", _game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "cold_open"), "")
	player.play("cold_open")
	_t.check("49 a seen row plays its short form", player.short, "")
	player.advance(Rows.length("cold_open", true) + 0.01)
	_t.check("50 it ends on its own after its length", not player.playing and player.played.back().skipped == false, str(player.played.back()))


# Every world 1 row in both forms, sampled at each piece's start: no piece over a reserved band,
# and no two column pieces (cards, captions, panels) on top of each other.
func _sweep(player) -> void:
	var size: Vector2 = root.get_visible_rect().size
	var clashes: Array = []
	for id in WORLD_ONE:
		for form in ["full", "short"]:
			player.stop_all()
			player.play(id, SEED, {}, form)
			var times: Array = Rows.pieces(id, form == "short").map(func(p): return float(p.at) + 0.05)
			times.sort()
			for at in times:
				player.advance(at - player.clock)
				await _frames(1)
				var column: Array = []
				for node in player.live_nodes():
					if not node is Control:
						continue
					var rect: Rect2 = node.get_global_rect()
					for band in ["top", "toasts", "prompts", "bottom"]:
						if rect.intersects(ScreenRegions.rect(band, size)):
							clashes.append("%s %s %s over %s" % [id, form, node.name, band])
					if not String(node.get_meta("flourish_kind", "")) in ["stamp", "sfx_word"]:
						for other in column:
							if rect.intersects(other.get_global_rect()):
								clashes.append("%s %s %s on %s" % [id, form, node.name, other.name])
						column.append(node)
	_t.eq("55 every row's pieces keep their bands and do not stack", clashes, [])
	player.stop_all()


func _order(player) -> void:
	player.stop_all()
	player.play("cold_open")
	player.play("rivet_freed")
	_t.eq("60 a higher row ends a lower one", player.id, "rivet_freed")
	_t.check("61 the ended one is logged skipped", player.played.back().id == "cold_open" and player.played.back().skipped, str(player.played.back()))
	player.play("spillway_clear")
	_t.eq("62 a lower row waits", player.queued(), ["spillway_clear"])
	player.advance(Rows.length("rivet_freed", player.short) + 0.01)
	_t.eq("63 and plays after", player.id, "spillway_clear")
	player.stop_all()
	_t.check("64 stop_all ends it and empties the queue", not player.playing and player.queued().is_empty(), "")
	var chain := func(done: String, _skipped: bool):
		if done == "cold_open":
			player.play("spillway_clear")
	player.finished.connect(chain)
	player.play("cold_open")
	player.play("rivet_freed")
	_t.check("65 a row a finished listener starts during a preempt keeps playing; the preempting row waits",
		player.id == "spillway_clear" and player.queued() == ["rivet_freed"] and player.live_kinds().all(func(k): return k in ["stamp", "caption", "sfx_word"]),
		"%s %s %s" % [player.id, player.queued(), player.live_kinds()])
	player.finished.disconnect(chain)
	player.stop_all()
	var cage := Node3D.new()
	root.add_child(cage)
	player.play("rivet_freed", SEED, {"cage": cage}, "full")
	player.advance(0.1)
	cage.free()
	player.advance(0.2)
	_t.check("66 a freed anchor leaves the row running", player.playing and player.id == "rivet_freed", player.id)
	player.stop_all()
	var blocker := Control.new()
	blocker.add_to_group(FlourishPlayer.AVOID_GROUP)
	var size: Vector2 = root.get_visible_rect().size
	blocker.position = Vector2(0.25, 0.17) * size
	blocker.size = Vector2(0.5, 0.23) * size
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(blocker)
	var over: Array = []
	for at in [0.7, 1.5, 4.3]:
		player.play("cold_open", SEED, {}, "full")
		player.advance(at)
		# Let the three-frame overshoot settle; the rectangle is read at rest.
		await _frames(6)
		for node in player.live_nodes():
			if node is Control and node.get_global_rect().intersects(blocker.get_global_rect()):
				over.append("%s at %.1f" % [node.get_meta("flourish_kind"), at])
		player.stop_all()
	_t.eq("67 nothing lands on a visible avoided Control (the start pick card)", over, [])
	player.play("cold_open", SEED, {}, "full")
	player.advance(1.5)
	await _frames(6)
	var crew = player.live_nodes()[0]
	var caption: Label = crew.find_child("*", true, false)
	var badge: Rect2 = crew.badge_rect()
	_t.check("68 the helmet and the crew line fit separately beside the pick card",
		badge.has_area() and caption.is_visible_in_tree() and not badge.intersects(caption.get_rect())
		and Rect2(Vector2.ZERO, crew.size).encloses(caption.get_rect()), str(caption.get_rect()))
	player.stop_all()
	layer.free()


func _hooks(player) -> void:
	var events = _game.events
	events.rescue_completed.emit("rivet")
	_t.eq("70 rescue_completed rivet plays rivet_freed", player.id, "rivet_freed")
	player.stop_all()
	events.rescue_completed.emit("dig")
	_t.check("71 another quest plays nothing", not player.playing, player.id)
	var last := 1
	while not _game.ctx.stages.is_world_last(last):
		last += 1
	events.beacon_unsealed.emit(last)
	_t.check("72 world 1's last unseal names no next place", not player.playing, player.id)
	events.beacon_unsealed.emit(1 if last != 1 else 0)
	_t.check("73 another stage's unseal plays nothing", not player.playing, player.id)
	_game.flow.warden = VariantStub.new("meltdown")
	root.add_child(_game.flow.warden)
	events.warden_sighted.emit(last)
	_t.eq("74 the Pump Warden's sighting plays flume_warden_reveal", player.id, "flume_warden_reveal")
	player.advance(1.0)
	events.warden_engaged.emit(last)
	_t.check("74b the Warden's engagement ends the reveal: no card inside a fight", not player.playing and player.played.back().id == "flume_warden_reveal"
		and player.played.back().cut == "stopped", str(player.played.back()))
	events.warden_sighted.emit(last)
	_t.check("75 once per run", not player.playing, player.id)
	_game.flow.warden.free()
	_game.flow.warden = null
	player.stop_all()
	var gone := Node3D.new()
	root.add_child(gone)
	player.play("rivet_freed", SEED, {}, "short")
	player.play("flume_warden_reveal", SEED, {"warden": gone})
	gone.free()
	player.advance(Rows.length("rivet_freed", true) + 0.01)
	_t.check("75c a queued row whose anchor is gone is dropped and logged expired",
		not player.playing and player.played.back().id == "flume_warden_reveal" and player.played.back().cut == "expired", str(player.played.back()))
	events.beacon_unsealed.emit(last)
	for i in 2:
		await process_frame
	_t.check("75b the hand-off plays once per run", not player.playing, player.id)
	events.world_entered.emit(2)
	_t.check("76a world 2's entry without Brindle beaten plays nothing (a Continue)", not player.playing, player.id)
	# The cards earlier checks raised would queue ahead of the shift log; this check is about the world card.
	_game.hud.clear_achievement_toasts()
	events.boss_defeated.emit()
	events.world_entered.emit(2)
	# The win itself has said it (post_brindle_turns_test).
	var stamped := false
	var waited := 0.0
	while waited < 3.0:
		await process_frame
		waited += _game.get_process_delta_time()
		stamped = stamped or player.has("spillway_clear")
	_t.check("76 a park entered after Brindle's defeat brings no word about the world before", not stamped)
	player.play("spillway_clear")
	events.stage_entered.emit(1, true)
	_t.check("76b a retry ends the row", not player.playing, player.id)
	player.play("cold_open")
	events.flow_changed.emit("title")
	_t.check("77 the title screen ends the row and its queue", not player.playing and player.queued().is_empty(), "")
	player.play("cold_open")
	player.advance(1.0)
	events.warden_engaged.emit(1)
	_t.check("78 a Warden's engagement ends the cold open: no card inside a fight", not player.playing and player.played.back().id == "cold_open"
		and player.played.back().cut == "stopped", str(player.played.back()))
	var was_engaged: bool = _game.flow._engaged
	var was_sealed: bool = _game.flow.sealed
	_game.flow._engaged = true
	_game.flow.sealed = true
	events.rescue_completed.emit("rivet")
	_t.check("79 a beat that lands inside a Warden fight waits", not player.playing, player.id)
	_game.flow._engaged = was_engaged
	_game.flow.sealed = was_sealed
	events.beacon_unsealed.emit(1 if last != 1 else 0)
	_t.eq("79b it plays on the unseal", player.id, "rivet_freed")
	player.stop_all()


class VariantStub extends Node3D:
	var family := "reactor"
	var variant := ""

	func _init(value: String) -> void:
		variant = value


# Sees every key press that reaches the tree's unhandled input, as the ball's input does.
class Listener extends Node:
	var heard: Array

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed:
			heard[0] = true
