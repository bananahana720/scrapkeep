extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Registry := preload("res://src/core/content_registry.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Worlds := preload("res://src/core/worlds.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# Intro lines: the Warden's row plays when warden_sighted fires, before the fight, and clears
# when warden_engaged fires; the boss's row plays when boss_arena_entered fires. Each is written
# once per run and zone, waits out an exchange and a pause, and the registry keeps the rows on
# real zones with the boss their world owns. Every boss has one threat line per pilot at its
# arena zone, and the pilot's line wins there. A name card comes first, and the line is written when
# it has gone; a boss's line also waits out an announced attack. A line that finds no such moment is
# dropped, and one on a Warden goes when the fight starts. Either way the retry writes it.
#
# PLANT --plant-cards-stay -> [Warden line shows at the sighting], [Reach exchange is playing], [the Warden's line is written when the card has gone]
# PLANT --plant-line-read -> [a Warden line the fight cut off is written on the retry]
# PLANT --plant-fall-read -> [a line the retry itself cut off is written once more]
# PLANT --plant-late-fight -> [a fight that starts under the card drops the waiting line]
# PLANT --plant-card-cut -> [nothing is written under the boss's name card], [nothing is written under the Warden's name card]
# PLANT --plant-no-warning -> [nor while an attack is announced]
# PLANT --plant-warning-stays -> [boss line shows after the exchange and the card]
# PLANT --plant-short-wait -> [a boss's line that finds no gap is dropped], [a Warden's line that finds no gap is dropped]
# PLANT --plant-no-danger -> [a warning goes up while the boss's line waits]
# PLANT --plant-line-cut -> [the retry writes the boss's line when its title has gone]
# PLANT --plant-no-retry -> [Reach Warden line shows on the retry], [the next sighting writes the dropped line], [intro plays once the pause lifts]

const ARENA_ZONES := {"brindle": "1-2", "waking": "2-2", "mind": "3-2"}

const SETTLE_FRAMES := 12

var _game
var _bubble
var _phase := "boot"
var _frames := 0
var _t := T.new("intro_lines_test")


# The ball reaches the Warden's spot: flow's own sighting read, as its frame would run it.
func _sight() -> void:
	_game.flow._read_sighting(_game.flow._warden_at)


# The same with no card, whoever has one: only the bubble hears it. The listeners keep their
# order, the cards before the bubble.
func _without_card(heard: Signal, happens: Callable) -> void:
	var listeners: Array = heard.get_connections()
	for c in listeners:
		if c["callable"].get_object() != _bubble:
			heard.disconnect(c["callable"])
	happens.call()
	for c in listeners:
		if heard.is_connected(c["callable"]):
			heard.disconnect(c["callable"])
		heard.connect(c["callable"], c["flags"])


func _fight_starts() -> void:
	_game.flow._engage()


func _sight_again() -> void:
	_without_card(_game.events.warden_sighted, func(): _game.events.warden_sighted.emit(_game.run.stage))


func _arrive() -> void:
	_game.events.boss_arena_entered.emit()


# The cards have been read and the ball lies still: nobody talks to a ball in the air.
func _cards_read() -> void:
	_game.player.state.grounded = true
	_game.player.state.velocity = Vector3.ZERO
	if not T.plant_active("--plant-cards-stay"):
		ClearScreen.cards(_game)


func _announce_attack(seconds: float) -> void:
	if not T.plant_active("--plant-no-warning"):
		_game.events.boss_attack_telegraphed.emit("test", seconds)


func _initialize() -> void:
	_check_registry()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "alpha"
	root.add_child(_game)


func _intro(zone: String, subject: String, pilot := "") -> Dictionary:
	for row in LoreRows.ROWS:
		if row["kind"] == "intro" and row["zone"] == zone and row["subject"] == subject and row.get("pilot", "") == pilot:
			return row
	return {}


func _showing(row: Dictionary) -> bool:
	return _bubble.visible and _bubble.text == row["text"]


func _silent() -> bool:
	return not _bubble.visible and _bubble.text == ""


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event, true)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	root.push_input(event, true)


func _next(phase: String) -> void:
	_phase = phase
	_frames = 0


func _issues_for(rows: Array, id: String) -> Array:
	var tables := Registry.snapshot()
	tables["lore_rows.ROWS"] = rows
	return Registry.validate_table("lore_rows.ROWS", rows, tables, false).filter(func(issue): return issue["row"] == id)


func _check_registry() -> void:
	var shipped: Array = Registry.snapshot()["lore_rows.ROWS"].duplicate(true)
	var all := Registry.validate_table("lore_rows.ROWS", shipped, Registry.snapshot(), false)
	_t.eq("shipped intro rows validate", all, [])
	var no_stage := {"id": "lore.test.nostage", "kind": "intro", "zone": "9-1", "subject": "warden", "text": "Nobody home."}
	var wrong_boss := {"id": "lore.test.wrongboss", "kind": "intro", "zone": "2-1", "subject": "brindle", "text": "Wrong world."}
	var rows: Array = shipped.duplicate(true)
	rows.append(no_stage)
	rows.append(wrong_boss)
	var stage_issues := _issues_for(rows, "lore.test.nostage").filter(func(issue): return issue["detail"].contains("has no stage"))
	_t.check("zone with no stage is rejected", stage_issues.size() == 1, str(stage_issues))
	_t.check("second line for a boss the world lacks is rejected", _issues_for(rows, "lore.test.wrongboss").size() == 1, str(_issues_for(rows, "lore.test.wrongboss")))
	var pilots: Array = ClassDef.all().map(func(p): return p.id)
	_t.eq("seven pilots", pilots.size(), 7)
	_t.eq("three bosses", ARENA_ZONES.keys().size(), Worlds.BOSSES.size())
	for boss in Worlds.BOSSES:
		for pilot in pilots:
			var found := shipped.filter(func(row): return row["kind"] == "intro" and row.get("subject") == boss and row.get("pilot") == pilot)
			_t.check("%s has one threat line for %s" % [boss, pilot], found.size() == 1, str(found.size()))
			_t.check("%s line for %s sits at the arena zone" % [boss, pilot], found.size() == 1 and found[0]["zone"] == ARENA_ZONES[boss], str(found))
	var pilot_lines := shipped.filter(func(row): return row["kind"] == "intro" and row.has("pilot"))
	_t.eq("twenty-one threat lines", pilot_lines.size(), 21)
	var early := {"id": "lore.test.early", "kind": "intro", "zone": "1-1", "subject": "brindle", "pilot": "tally", "text": "Too soon."}
	var stranger := {"id": "lore.test.stranger", "kind": "intro", "zone": "1-2", "subject": "brindle", "pilot": "nobody", "text": "Who?"}
	var warden_pilot := {"id": "lore.test.wardenpilot", "kind": "intro", "zone": "1-2", "subject": "warden", "pilot": "tally", "text": "Not mine."}
	rows = shipped.duplicate(true)
	rows.append_array([early, stranger, warden_pilot])
	_t.check("pilot line before the arena zone is rejected", _issues_for(rows, "lore.test.early").size() == 1, str(_issues_for(rows, "lore.test.early")))
	_t.check("pilot line for an unknown pilot is rejected", _issues_for(rows, "lore.test.stranger").size() == 1, str(_issues_for(rows, "lore.test.stranger")))
	_t.check("pilot line on a Warden is rejected", _issues_for(rows, "lore.test.wardenpilot").size() == 1, str(_issues_for(rows, "lore.test.wardenpilot")))


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_frames += 1
	if _phase != "boot" and _frames < SETTLE_FRAMES:
		return false
	var spillway_warden := _intro("1-1", "warden")
	var reach_warden := _intro("1-2", "warden")
	var pilot: String = _game.run.class_id()
	var reach_boss := _intro("1-2", "brindle", pilot)
	var dig_boss := _intro("2-2", "waking", pilot)
	var named := false
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = Intent.Scripted.new()
			_bubble = _game.get_node("Workshop").bubble
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_next("warden")
		"warden":
			# A run's first cards and lesson hold the screen, and the Warden's line waits for them.
			_cards_read()
			_bubble._process(0.016)
			_bubble.dismiss_exchange()
			_without_card(_game.events.warden_sighted, _sight)
			_t.check("Warden line shows at the sighting", _showing(spillway_warden), _bubble.text)
			_t.near("intro holds about four seconds", _bubble._hold, 4.0, 0.01)
			if T.plant_active("--plant-line-read"):
				_press("cl_interact")
			_fight_starts()
			_t.check("engagement clears the Warden line", _silent(), _bubble.text)
			_game.flow.enter_stage(1, Vector3.ZERO, true)
			_next("again")
		"again":
			_cards_read()
			_bubble._process(0.016)
			_bubble.dismiss_exchange()
			_without_card(_game.events.warden_sighted, _sight)
			_t.check("a Warden line the fight cut off is written on the retry", _showing(spillway_warden), _bubble.text)
			if T.plant_active("--plant-fall-read"):
				_press("cl_interact")
			_game.flow.enter_stage(1, Vector3.ZERO, true)
			_next("after a fall")
		"after a fall":
			_cards_read()
			_bubble._process(0.016)
			_bubble.dismiss_exchange()
			_without_card(_game.events.warden_sighted, _sight)
			_t.check("a line the retry itself cut off is written once more", _showing(spillway_warden), _bubble.text)
			_press("cl_interact")
			_sight_again()
			_t.check("once read, another sighting in the same run shows nothing", _silent(), _bubble.text)
			# A calm test game places no Warden; the name card reads the real one's kind.
			_game.flow.force_warden = true
			_game.flow.enter_stage(2, Vector3.ZERO, false)
			_next("exchange")
		"exchange":
			_cards_read()
			_bubble._process(0.016)
			_t.check("Reach exchange is playing", _bubble.visible and not _showing(reach_boss), _bubble.text)
			_arrive()
			named = _game.presentation.introducing(false)
			if T.plant_active("--plant-card-cut"):
				_cards_read()
			_bubble._process(0.016)
			_t.check("nothing is written under the boss's name card", named and _silent(), "card %s, bubble '%s'" % [named, _bubble.text])
			_announce_attack(1.0)
			_cards_read()
			_bubble._process(0.016)
			_t.check("arena entry waits behind the exchange", _bubble.visible and not _showing(reach_boss), _bubble.text)
			_press("cl_interact")
			_press("cl_interact")
			_t.check("exchange still running before its last line", _bubble.visible and not _showing(reach_boss), _bubble.text)
			_press("cl_interact")
			_t.check("pilot's own boss line is the one queued", pilot != "" and not reach_boss.is_empty(), pilot)
			# Past the moment his title has at the door, so only the attack holds the line back.
			_bubble._process(0.1)
			_t.check("nor while an attack is announced", _silent(), _bubble.text)
			# The warning is the chooser's (line_director_test); here it only has to get past the line that waits.
			if not T.plant_active("--plant-no-danger") and _bubble.open_for_line(true):
				_bubble.say_line("moss", "Hull is low.", true)
			_t.check("a warning goes up while the boss's line waits", _bubble.visible and _bubble.caller() == "moss", _bubble.text)
			_bubble.hush()
			_bubble.hide()
			_cards_read()
			_bubble._process(0.1 if T.plant_active("--plant-warning-stays") else 1.0)
			_t.check("boss line shows after the exchange and the card", _showing(reach_boss), _bubble.text)
			_press("cl_interact")
			_t.check("interact dismisses the intro", _silent(), _bubble.text)
			_without_card(_game.events.boss_arena_entered, _arrive)
			_t.check("arena entry twice in a run shows nothing", _silent(), _bubble.text)
			# Arena, then a sighting, is this test's order and not a run's.
			# And that arena's fight is over: a Warden's line waits for a fight before it.
			_game.ctx.screen_busy.fight_over()
			_sight()
			named = _game.presentation.introducing(true)
			if T.plant_active("--plant-card-cut"):
				_cards_read()
			_bubble._process(0.016)
			_t.check("nothing is written under the Warden's name card", named and _silent(), "card %s, bubble '%s'" % [named, _bubble.text])
			_cards_read()
			_bubble._process(0.016)
			_t.check("the Warden's line is written when the card has gone", _showing(reach_warden), _bubble.text)
			_fight_starts()
			_t.check("the fight takes it down", _silent(), _bubble.text)
			_game.flow.enter_stage(2, Vector3.ZERO, true)
			_next("exchange again")
		"exchange again":
			_cards_read()
			if not T.plant_active("--plant-no-retry"):
				_without_card(_game.events.warden_sighted, _sight)
			_t.check("Reach Warden line shows on the retry", _showing(reach_warden), _bubble.text)
			_fight_starts()
			_t.check("Reach engagement clears it", _silent(), _bubble.text)
			_game.flow.enter_stage(4, Vector3.ZERO, false)
			_next("paused")
		"paused":
			_cards_read()
			_bubble._process(0.016)
			_bubble.dismiss_exchange()
			_sight()
			named = _game.presentation.introducing(true)
			_bubble._process(1.0 if T.plant_active("--plant-short-wait") else _bubble.INTRO_FRESH_S + 0.1)
			_cards_read()
			_bubble._process(0.016)
			_t.check("a Warden's line that finds no gap is dropped", named and _silent(), "card %s, bubble '%s'" % [named, _bubble.text])
			if not T.plant_active("--plant-no-retry"):
				_sight_again()
			_t.check("the next sighting writes the dropped line", _showing(_intro("2-2", "warden")), _bubble.text)
			_press("cl_interact")
			_arrive()
			_announce_attack(_bubble.INTRO_FRESH_S)
			_cards_read()
			_bubble._process(1.0 if T.plant_active("--plant-short-wait") else 0.0)
			_bubble._process(_bubble.INTRO_FRESH_S + (-1.0 if T.plant_active("--plant-short-wait") else 0.1))
			_bubble._process(0.016)
			_t.check("a boss's line that finds no gap is dropped", _silent(), _bubble.text)
			# The retry: his title comes up in place of the name card.
			_arrive()
			_next("boss retry")
		"boss retry":
			_t.check("nothing is written under the title of a retry", _game.hud.launch_card.showing() and _silent(),
				"title %s, bubble '%s'" % [_game.hud.launch_card.showing(), _bubble.text])
			if T.plant_active("--plant-line-cut"):
				_bubble.stand_down()
			_cards_read()
			_bubble._process(0.1)
			_t.check("the retry writes the boss's line when its title has gone", _showing(dig_boss), _bubble.text)
			_game.flow.enter_stage(6, Vector3.ZERO, false)
			_next("paused arena")
		"paused arena":
			_cards_read()
			_bubble._process(0.016)
			_bubble.dismiss_exchange()
			_sight()
			named = _game.presentation.introducing(true)
			if not T.plant_active("--plant-late-fight"):
				_fight_starts()
			_cards_read()
			_bubble._process(0.016)
			_t.check("a fight that starts under the card drops the waiting line", named and _silent(), "card %s, bubble '%s'" % [named, _bubble.text])
			paused = true
			if not T.plant_active("--plant-no-retry"):
				_without_card(_game.events.boss_arena_entered, _arrive)
			_t.check("no intro while paused", _silent(), _bubble.text)
			paused = false
			_bubble._process(0.1)
			_t.check("intro plays once the pause lifts", _showing(_intro("3-2", "mind", pilot)), _bubble.text)
			print("intro_lines_test: %s" % ("PASS" if _t.verdict() == 0 else "FAIL"))
			quit(_t.verdict())
			return true
	return false
