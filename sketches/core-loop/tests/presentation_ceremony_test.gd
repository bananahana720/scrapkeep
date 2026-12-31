extends SceneTree

# smoke: fixed-fps=90
# At this rate a hint used to go before the find that had waited longer.

const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Codex := preload("res://src/core/codex.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Hud := preload("res://src/ui/hud.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Parts := preload("res://src/build/parts.gd")
const Ceremony := preload("res://src/presentation/reward_ceremony.gd")
const CrestCeremony := preload("res://src/ui/crest_ceremony.gd")
const VictorySeal := preload("res://src/ui/victory_seal.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const PartName := preload("res://src/ui/part_name.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const Push := preload("res://tests/workshop/push.gd")
const Synergies := preload("res://src/build/synergies.gd")
const SliceDefs := preload("res://src/core/slice_defs.gd")

# The reward ceremony (v3 W13). A real run, the ceremony's pause armed as in play:
#   - the tier follows rarity, a first find, a completed synergy, the ceremony sources
#     and the short setting, and every card's effect line is at most six words;
#   - a vault find queues while an enemy is near and pauses the tree only once it is gone;
#   - the ball's velocity is identical across the pause;
#   - a reveal card showing when the crate opens plays again after it;
#   - a key during the build jumps to the reveal, a second key closes it;
#   - the payoff accent waits for the part to land, then fires once on its first effect;
#   - a completed synergy's card snaps a wire to the partner's glyph;
#   - a part that feeds a maker trick hints at the piece still to find, and on the slice
#     table never at a synergy the slice cuts;
#   - short plays a gate find at the rare tier with no pause, its stop drawn from the
#     shared hit-stop budget (the fight word budget with a flare up is ui_word_budget_test);
#   - a find that never calms waits as long as it takes: no card, no pause, never demoted.

const SETTLE_MS := 1500
const DEADLINE_MS := 45000

# 2026-10-04: the default table is the alpha ruleset (twelve parts, five synergies, class pick on); this test checks the full catalogue so it runs on the legacy FirstWorld table.
class LegacyGame extends "res://src/game.gd":
	func _chosen_table():
		return preload("res://tests/doubles/two_world_defs.gd").FirstWorld

var _game
var _ceremony
var _failures := 0
var _phase := "boot"
var _since := 0
var _enemy: Node3D
var _started := ""
var _revealed := ""
var _at0 := Vector3.ZERO
var _clock_ms := 0.0
var _card_after := false
var _armed_on_landing := false


func _initialize() -> void:
	if T.new("presentation_ceremony_test").refused:
		return
	_check_crest()
	_check_tiers()
	_check_slice_hints()
	_game = LegacyGame.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _check_crest() -> void:
	var held := [BossRules.CREST_PART]
	var admiral := {"kind": "brindle"}
	_report("only the defeated Admiral yields this seal", Ceremony.earned_trophy(held, admiral) == BossRules.CREST_PART and Ceremony.earned_trophy([], admiral, true) == ""
		and Ceremony.earned_trophy(held, {"kind": "mind"}) == "" and Ceremony.earned_trophy(["hot_rivets"], admiral) == "", "the run must hold the matching trophy")
	for token in Parts.TOKENS:
		var boss := {"kind": Parts.token(token).boss}
		_report("the last boss owns the seal: " + token, Ceremony.earned_trophy(held, boss, true) == token
			and CrestCeremony.PORTRAITS.has(token) and Ceremony.earned_trophy([], boss) == "", "no trophy for an unfinished fight")
	for hz in [60, 90, 120]:
		_check_pin.call_deferred(hz)
		var probe := Ceremony.new()
		probe.view = Ceremony.RewardView.new()
		probe.add_child(probe.view)
		for tick in hz:
			probe.advance(Engine.time_scale / float(hz))
		_report("ceremony clock", probe.view.now == 1000, "%d Hz gives %d ms" % [hz, probe.view.now])
		probe.free()
	var halfway := CrestCeremony.pose(0.45, -1.0, false)
	_report("crest builds in order", halfway.plate == 1.0 and halfway.portrait == 1.0 and halfway.port > 0.0 and halfway.starboard == 0.0,
		"the portrait lands before the wings slide in one by one")
	var skip := CrestCeremony.pose(0.01, 0.0, false)
	_report("skip completes the crest", skip.plate == 1.0 and skip.portrait == 1.0 and skip.port == 1.0 and skip.starboard == 1.0 and skip.strike == 1.0,
		"the reveal starts with both wings attached")
	var still := CrestCeremony.pose(0.0, -1.0, true)
	_report("reduced motion", still == CrestCeremony.pose(1.0, 0.1, true) and still.starboard == 1.0 and still.strike == 0.0,
		"the complete crest stays still through reveal")
	var headroom_ok := true
	for screen in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]:
		var low := CrestCeremony.crown_layout(screen, {"victor": screen * Vector2(0.5, 0.55), "victor_top": screen * Vector2(0.5, 0.37)})
		var high := CrestCeremony.crown_layout(screen, {"victor": screen * Vector2(0.5, 0.25), "victor_top": screen * Vector2(0.5, 0.08)})
		var half_h: float = 220.0 * float(low.crown_size) * float(low.scale)
		headroom_ok = headroom_ok and low.centre.y - half_h >= 20.0 * float(low.scale) and high.centre.y - half_h >= 20.0 * float(high.scale)
		headroom_ok = headroom_ok and is_equal_approx(low.crown_size, CrestCeremony.CROWN_SCALE) and low.centre.y < low.top.y
	_report("crown framing preserves headroom above victor", headroom_ok, "1280x720, 1600x900, and 1920x1080 keep crest inside top edge and above victor")
	var sample_run := {"run_time": 65.4, "stage": 2, "kills": 9, "parts": ["hot_rivets"], "scrap": 42}
	var sample_run_2 := {"run_time": 11.2, "stage": 2, "kills": 1, "parts": ["a", "b"], "scrap": 4}
	_report("crest tally formats run stats cleanly",
		Ceremony.tally_line(null) == ""
		and Ceremony.tally_line(sample_run, 2) == "1:05  ·  STAGES 2/2  ·  9 CLOCKED OUT  ·  1 PART  ·  42 SCRAP"
		and Ceremony.tally_line(sample_run_2, 0) == "0:11  ·  STAGE 2  ·  1 CLOCKED OUT  ·  2 PARTS  ·  4 SCRAP",
		"handles null run, pluralization, and stage totals")


func _check_pin(hz: int) -> void:
	var screen := Vector2(1280, 720)
	var slot := Rect2(440, 280, 400, 360)
	var row := HBoxContainer.new()
	var seal := VictorySeal.new(BossRules.CREST_PART)
	root.add_child(row)
	root.add_child(seal)
	seal.pin(row, true)
	var last := CrestCeremony.dock(screen)
	var continuous := VictorySeal.placement(screen, slot, 0.0).is_equal_approx(last)
	var landed := -1.0
	for frame in hz:
		var elapsed := (frame + 1.0) / hz
		seal.advance(1.0 / hz)
		var current := VictorySeal.placement(screen, slot, elapsed)
		continuous = continuous and current.position.y >= last.position.y and current.size.x <= last.size.x
		continuous = continuous and seal.is_processing() == (elapsed < VictorySeal.TRAVEL + VictorySeal.SETTLE)
		if landed < 0.0 and current.is_equal_approx(VictorySeal.placement(screen, slot, 1.0)):
			landed = elapsed
		last = current
	_report("%d Hz crest stays intact from victory to the page" % hz, continuous and slot.encloses(last) and is_equal_approx(landed, 0.4)
		and not seal.is_processing(), "pinned after %.3f seconds" % landed)
	row.hide()
	var hidden := not seal.visible
	row.show()
	_report("%d Hz the ending hides the seal with its slot" % hz, hidden and seal.visible, "honours row visibility")
	seal.free()
	var still := VictorySeal.new(BossRules.CREST_PART)
	still.pin(row, false)
	_report("%d Hz reduced motion pins without travel or glint" % hz, not still.is_processing(), "no animated frames")
	still.free()
	row.free()


func _check_unlocks() -> void:
	var events := GameEvents.new()
	var probe := Ceremony.new()
	probe.setup({"root": _game, "events": events, "run": _game.run, "player": _game.player}, _ceremony.audio, null, null)
	probe.short = false
	events.maker_set_completed.emit(MakerSets.FLEET, "bench_teeth")
	_report("no unearned set", probe.view.card.is_empty(), "a mismatched bonus earns nothing")
	for maker in MakerSets.SETS:
		var row: Dictionary = MakerSets.SETS[maker]
		events.maker_set_completed.emit(maker, row.bonus)
		var card: Dictionary = probe.view.card
		var fit := Ceremony.RewardView.verb_fit(row.text, 252.0)
		_report("maker unlock: " + maker, card.get("milestone") == "set" and card.name == row.bonus_name
			and card.verb == row.text and card.stamp == String(row.name).to_upper() + " SET"
			and not probe.seen(card.part) and probe.armed().is_empty() and not probe.active()
			and fit.lines.all(func(line): return UiFonts.width(line, fit.size) <= 252.0), row.text)
		events.run_started.emit("pylon_engineer")
	probe.short = true
	events.maker_set_completed.emit(MakerSets.FLEET, "rounded_up")
	_report("short rewards", probe.view.card.is_empty(), "set unlocks respect the short preference")
	probe.short = false
	for part in ["relic:crater_heart", "rime_heart", "hot_rivets"]:
		var card := probe.card_state(probe.find_of(part, "vault"), 0, true)
		_report("relic mark: " + part, (card.milestone == "relic") == (part != "hot_rivets") and not card.crest,
			"the jewel is reserved for relics, distinct from the boss trophy")
	probe.crest_armed = true
	var repeat := probe.find_of(BossRules.CREST_PART, "boss")
	repeat.first = false
	probe.present(repeat)
	probe.present(repeat.duplicate())
	_report("repeat win", probe.queued() == 1, "a repeat victory still opens exactly one crest")
	probe.free()
	events.free()


func _check_slice_hints() -> void:
	Synergies.table = SliceDefs
	var leaks: Array = []
	for part_id in Parts.ids():
		var fed: Array = Ceremony._fed(part_id, [])
		if not fed.is_empty() and not Synergies.in_play(fed[0]):
			leaks.append("%s -> %s" % [part_id, fed[0]])
	Synergies.table = null
	_report("slice never hints a cut synergy", leaks.is_empty() and Synergies.in_play("storm_lattice"),
		"on the slice table no part feeds a cut synergy; leaks %s" % [leaks])


func _check_tiers() -> void:
	var cases := [
		["common", {}, "common"], ["rare", {}, "rare"], ["relic", {}, "reveal"],
		["evolved", {}, "ceremony"], ["common", {"first": true}, "reveal"], ["rare", {"synergy": "storm_lattice"}, "reveal"],
		["common", {"source": "gate"}, "ceremony"], ["rare", {"source": "vault"}, "ceremony"], ["common", {"source": "boss"}, "ceremony"],
		["relic", {"source": "gate", "short": true}, "rare"], ["common", {"first": true, "short": true}, "rare"],
		["relic", {"source": "shop"}, "reveal"], ["common", {"source": "fabricator"}, "common"],
	]
	var wrong: Array = []
	for c in cases:
		var got := Ceremony.tier_for(c[0], c[1])
		if got != c[2]:
			wrong.append("%s %s -> %s, wanted %s" % [c[0], c[1], got, c[2]])
	_report("tiers", wrong.is_empty(), "%d rarity and context cases; wrong %s" % [cases.size(), wrong])
	var by_part := {"hot_rivets": "common", "sunforged_core": "rare", "tempest_core": "reveal", "slag_rounds": "common"}
	var part_wrong: Array = []
	for id in by_part:
		if Ceremony.tier_of(id) != by_part[id]:
			part_wrong.append("%s -> %s" % [id, Ceremony.tier_of(id)])
	_report("tier from the part row", part_wrong.is_empty(), "tier_of reads each row's rarity; wrong %s" % [part_wrong])
	var long: Array = []
	for id in Parts.ids():
		if WordBudget.words_in(Ceremony.card_words(id)) > int(EventKinds.reward_row("reveal")["words"]):
			long.append(id)
	_report("six words", long.is_empty(), "%d parts, each card line at most 6 words; over %s" % [Parts.ids().size(), long])
	var tokens: Array = []
	for id in Parts.TOKENS:
		var row: Dictionary = Parts.token(id)
		if Parts.def(id) != null or String(row.get("name", "")) == "" or String(row.get("stamp", "")) == "" \
				or Ceremony.card_words(id) != String(row.get("verb", "")) or Ceremony.card_words(id) == "":
			tokens.append(id)
	var found: Dictionary = Presentation.part_card(BossRules.CREST_PART)
	_report("run tokens", tokens.is_empty() and not Parts.token(BossRules.CREST_PART).is_empty() and PartName.name_of(BossRules.CREST_PART) == "Admiral's Crest"
			and found == {"title": "Admiral's Crest", "detail": "Fleet property. Yours now."} and Presentation.part_card("hot_rivets")["title"] == Parts.display_name("hot_rivets"),
		"%d run tokens, each with a name, a stamp and a card line inside six words, and no catalogue row; Brindle's crest is one and its found card reads %s; wrong %s"
			% [Parts.TOKENS.size(), found, tokens])


func _next(phase: String) -> void:
	_phase = phase
	_since = int(_clock_ms)


# The finds' quiet hold plus 60 frames, from the source's own constant; three held cards' lives for the drain.
const FIND_MS := int(ScreenBusy.FIND_HOLD * 1000.0) + 1000
# The crate is still on screen for its out phase when this phase starts; the card it pushed off comes back after.
var OUT_MS := int(float(EventKinds.reward_row("ceremony")["out_s"]) * 1000.0)
# The held reveal cards drain one card's life each (the reveal row's in, hold and out) plus 60 frames, up to MAX_HELD,
# with the screen's rest between two small gifts before each.
var REVEAL_MS := int((float(EventKinds.reward_row("reveal")["in_s"]) + float(EventKinds.reward_row("reveal")["hold_s"]) \
		+ float(EventKinds.reward_row("reveal")["out_s"])) * 1000.0)
var DRAIN_MS := FIND_MS + Ceremony.MAX_HELD * (REVEAL_MS + 1000 + int(ScreenBusy.GIFT_REST_S * 1000.0))


var _ahead_ms := 0


func _elapsed() -> int:
	return int(_clock_ms) - _since


func _physics_process(_delta: float) -> bool:
	# Fixed simulation ticks continue through the ceremony's tree pause.
	_clock_ms += 1000.0 / Engine.physics_ticks_per_second
	# The screen's quiet seconds follow this test's own clock (screen_busy.gd).
	_game.ctx.screen_busy.step(1.0 / Engine.physics_ticks_per_second)
	if _game == null or _game.flow == null:
		return false
	if int(_clock_ms) > DEADLINE_MS + DRAIN_MS:
		_report("deadline", false, "stuck in phase %s" % _phase)
		return _finish()
	if _ceremony != null:
		_ceremony.advance(1.0 / Engine.physics_ticks_per_second)
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = Intent.Scripted.new()
			_game.flow.press_start()
			_game.flow.choose_class(0)
			# The run's opening story runs on the wall clock and takes the card from a find while it
			# speaks; this test times cards on its own clock, so the story is put away first.
			_game.presentation.flourish.stop_all()
			# This ball lies still. A player who has never steered would get the driving lesson over the cards.
			ClearScreen.arrived(_game)
			# Rammed while it winds up, the chaser shows a trick this player has not seen, and that card can come first.
			var codex: Codex = _game.codex
			var _new := codex.mark_discovered("counter_ram")
			_ceremony = _game.presentation.ceremony
			_check_unlocks()
			_ceremony.set_process(false)
			_ceremony.now_ms = func() -> int: return int(_clock_ms)
			_ceremony.crest_armed = true
			_ceremony.started.connect(func(part: String): _on_started(part))
			_ceremony.revealed.connect(func(part: String): _revealed = part)
			_next("settle")
		"settle":
			if _elapsed() > SETTLE_MS:
				var ball: Vector3 = _game.player.ball_position()
				_enemy = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(ball.x + 6.0, ball.z + 6.0, 1.0))
				# A boss card is up, so the drop has to wait its turn.
				_game.ctx.screen_busy.claim("test:card", ScreenBusy.Rank.BOSS)
				_game.run.add_part("gatling_heart", "vault")
				_game.ctx.spawner.strike(_enemy, "shell", 1.0)
				_next("near")
		"near":
			if _elapsed() > 900:
				_report("no payoff before it lands", _ceremony.payoffs.filter(func(p: Array): return p[0] == "gatling_heart").is_empty()
						and not _ceremony.armed().has("gatling_heart"),
					"a strike while the vault find waits: payoffs %s, armed %s" % [_ceremony.payoffs, _ceremony.armed()])
				_game.ctx.spawner.strike(_enemy, "ram", 9999.0)
				_game.ctx.screen_busy.done("test:card")
				_next("landing")
		"landing":
			if _ceremony.view.card.get("part", "") == "gatling_heart":
				_armed_on_landing = _ceremony.armed().has("gatling_heart")
				var ball: Vector3 = _game.player.ball_position()
				_enemy = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(ball.x + 6.0, ball.z + 6.0, 1.0))
				_ceremony.present(_ceremony.find_of(BossRules.CREST_PART, "boss"))
				_next("fighting")
			elif _elapsed() > 8000:
				_report("the waiting find takes its turn", false, "gatling_heart never came up once the boss card cleared")
				return _finish()
		"fighting":
			if _elapsed() > 700:
				_report("queued while not calm", _ceremony.queued() == 1 and not _ceremony.active() and not paused and not _ceremony.calm(),
					"an enemy %.1f m off: queued %d, active %s, paused %s" % [_enemy.global_position.distance_to(_game.player.ball_position()),
						_ceremony.queued(), _ceremony.active(), paused])
				_game.ctx.spawner.strike(_enemy, "ram", 9999.0)
				_game.run.add_part("tempest_core", "milestone")
				_game.player.set_velocity_now(Vector3(4.0, 0.0, 3.0))
				_next("calming")
		"calming":
			if _started != "":
				_next("build")
			elif _elapsed() > 8000:
				_report("begins when calm", false, "no ceremony began within 8 s of the enemy's death (calm %s)" % _ceremony.calm())
				return _finish()
		"build":
			if _elapsed() > 300:
				var moved: float = _game.player.shown_position().distance_to(_at0)
				_report("the world runs on behind the trophy", not paused and _ceremony.phase() == "build" and moved > 0.3,
					"paused %s, phase %s, the ball has rolled %.2f m since it began" % [paused, _ceremony.phase(), moved])
				Push.key(root, KEY_TAB)
				_report("skip to the reveal", _ceremony.phase() == "reveal" and _revealed == BossRules.CREST_PART and not paused and not _game.notes_held(),
					"press and release Tab in the build: phase %s, revealed %s, paused %s" % [_ceremony.phase(), _revealed, paused])
				Push.pad(root, JOY_BUTTON_BACK)
				_report("closes", not paused and _ceremony.phase() == "out", "press and release Back: paused %s, phase %s" % [paused, _ceremony.phase()])
				_card_after = true
				# The HUD's own cards (a note, an achievement) go first, ACH_TOTAL each; one more for a note raised meanwhile.
				var hud = _game.hud
				_ahead_ms = int((hud.ach_waiting().size() + hud.tune_waiting().size() + (1 if hud._lore_due or hud._lore_left > 0.0 else 0) + (0 if hud._ach_entry.is_empty() else 1) + 1) * Hud.ACH_TOTAL * 1000.0)
				_next("payoff")
		"payoff":
			# The card the crate pushed off comes back, oldest first, once the screen is quiet again: polled each
			# frame (its life is short) and failed at the bound.
			if _card_after:
				var shown: Dictionary = _ceremony.view.card
				var back: bool = shown.get("part", "") == "gatling_heart" and not shown.get("ceremony", true)
				if back or _elapsed() > FIND_MS + OUT_MS + _ahead_ms:
					_card_after = false
					_report("a card the crate interrupted comes back", back, "after the ceremony the card shows %s (bound %d ms)" % [shown.get("part", "nothing"), FIND_MS + OUT_MS + _ahead_ms])
			if _elapsed() > FIND_MS + OUT_MS + _ahead_ms and not _card_after:
				var ball: Vector3 = _game.player.ball_position()
				var target: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(ball.x + 5.0, ball.z - 5.0, 1.0))
				_game.ctx.spawner.strike(target, "shell", 1.0)
				_game.ctx.spawner.strike(target, "shell", 1.0)
				var paid: Array = _ceremony.payoffs.filter(func(p: Array): return p[0] == "gatling_heart")
				_report("payoff once", _armed_on_landing and paid.size() == 1 and paid[0][1] == "enemy_struck"
						and _ceremony.view.flashes.size() >= 1,
					"armed on landing %s; every strike since paid %s; flashes %d" % [_armed_on_landing, paid, _ceremony.view.flashes.size()])
				_game.ctx.spawner.strike(target, "ram", 9999.0)
				_next("synergy")
		"synergy":
			if _elapsed() > 200:
				var find: Dictionary = _ceremony.find_of("loose_trigger", "test")
				# The first Highdraft piece hints at its maker's trick; the second piece is any part of that maker.
				_report("synergy hint", find["link"] == "hint" and find["synergy"] in Synergies.of_maker("highdraft_roosts") and find["partner"] == "",
					"loose_trigger with no Highdraft part held feeds %s: link %s, partner '%s'" % [find["synergy"], find["link"], find["partner"]])
				# Two Redjaw parts that form no evolution (cross_split and pin_setter evolve into
				# Grapeshot Press since W45-B2 U8, whose own ceremony would queue here).
				_game.run.add_part("pin_setter", "test")
				_game.run.add_part("hairline_fracture", "test")
				var wired: Dictionary = _ceremony.find_of("hairline_fracture", "test")
				var card: Dictionary = _ceremony.card_state(wired, int(_clock_ms), false)
				_report("synergy snaps", wired["link"] == "lit" and wired["tier"] == "reveal" and card["partner_icon"] == Ceremony.icon_of("pin_setter"),
					"hairline_fracture after pin_setter (both Redjaw) completes %s: link %s, tier %s, partner glyph %s"
						% [wired["synergy"], wired["link"], wired["tier"], card["partner_icon"]])
				var earned: Dictionary = _ceremony.find_of(BossRules.CREST_PART, "boss")
				var crest: Dictionary = _ceremony.card_state(earned, int(_clock_ms), false)
				_report("only the boss trophy assembles", not crest.crest and _ceremony.card_state(earned, 0, true).crest
					and not _ceremony.card_state(_ceremony.find_of(BossRules.CREST_PART, "vault"), 0, true).crest
					and not _ceremony.card_state(_ceremony.find_of("hairline_fracture", "boss"), 0, true).crest,
					"cards, vaults and ordinary boss drops keep their usual presentation")
				_report("crest card", crest["name"] == "Admiral's Crest" and crest["stamp"] == "TROPHY" and crest["verb"] == "Fleet property. Yours now.",
					"Brindle's crest reveals as %s · %s, \"%s\"" % [crest["stamp"], crest["name"], crest["verb"]])
				_next("short")
		"short":
			if _elapsed() > FIND_MS:
				_ceremony.short = true
				_game.presentation.juice.reset_stops()
				var before: int = _game.presentation.juice.hit_stop_log.size()
				_game.run.add_part("tempest_core", "vault")
				var last: Array = _ceremony.presented.back()
				var stops: Array = _game.presentation.juice.hit_stop_log.slice(before).filter(func(s: Array): return s[2] == "reward_rare")
				var row := EventKinds.reward_row("rare")
				_report("short is rare", last[1] == "rare" and _ceremony.queued() == 0 and not _ceremony.active() and not paused
						and stops.size() == 1 and float(stops[0][1]) <= float(row["stop_ms"]) / 1000.0 + 0.0001,
					"a vault find with short on: tier %s, queued %d, paused %s, stop asked %s" % [last[1], _ceremony.queued(), paused, stops])
				_ceremony.short = false
				_next("wait")
		"wait":
			# Nobody chooses here, and a gate's name goes before the cards that wait for its place.
			if _game.build.gates.is_open():
				_game.build.gates.close()
			# The reveal cards held so far take their turns first (a crate counts them against its cap).
			if _elapsed() > DRAIN_MS and not _ceremony._cards.is_empty():
				_report("never calm keeps waiting", false, "%d held reveal cards never took their turns within %d ms" % [_ceremony._cards.size(), DRAIN_MS])
				return _finish()
			if _elapsed() > 300 and _ceremony._cards.is_empty():
				var ball: Vector3 = _game.player.ball_position()
				_enemy = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(ball.x - 6.0, ball.z + 6.0, 1.0))
				_ceremony.present(_ceremony.find_of(BossRules.CREST_PART, "boss"))
				_ceremony.now_ms = func() -> int: return int(_clock_ms) + 11000
				_next("demoted")
		"demoted":
			if _elapsed() > 200:
				var last: Array = _ceremony.presented.back()
				_report("never calm keeps waiting", last[0] == BossRules.CREST_PART and last[1] == "ceremony" and _ceremony.queued() == 1
						and not _ceremony.active() and not paused and _ceremony.view.card.get("part", "") != BossRules.CREST_PART,
					"11 s with an enemy near: last %s, queued %d, paused %s, card shows %s"
						% [last, _ceremony.queued(), paused, _ceremony.view.card.get("part", "nothing")])
				return _finish()
	return false


func _on_started(part: String) -> void:
	_started = part
	_at0 = _game.player.shown_position()
	_report("begins when calm", part == BossRules.CREST_PART and not paused and _ceremony.queued() == 0,
		"the enemy gone: began %s, paused %s, queued %d" % [part, paused, _ceremony.queued()])


func _finish() -> bool:
	print("presentation_ceremony_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	paused = false
	_game.free()
	quit(0 if _failures == 0 else 1)
	return true
