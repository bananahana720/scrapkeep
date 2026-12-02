extends SceneTree

# Track 3 (Worlds 2 & 3 Scott Pilgrim Comic Flourishes) falsifiable test suite.
# Covers all 8 new World 2 & 3 stage/warden/rescue/handoff flourishes,
# World 1 SpillwayStory.STINGS invariance, 1920x1080 & 1280x720 layout sweeps,
# live hooks + SEEN_PREFIX full->short retirement, and planted negative controls.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rows := preload("res://src/presentation/flourish_rows.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const SpillwayStory := preload("res://src/presentation/spillway_story.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")

const SEED := 41
const W2_NEW := ["dig_cold_open", "swarm_warden_reveal", "kest_freed", "waking_handoff"]
const W3_NEW := ["highdraft_cold_open", "hand_warden_reveal", "tally_freed", "crown_handoff"]
const ALL_NEW := [
	"dig_cold_open", "swarm_warden_reveal", "kest_freed", "waking_handoff",
	"highdraft_cold_open", "hand_warden_reveal", "tally_freed", "crown_handoff",
]
const W1_STINGS_EXPECTED := {
	"cold_open": "sting_cold_open",
	"rivet_freed": "sting_rivet_cage",
	"flume_warden_reveal": "sting_warden_reveal",
	"bowl_handoff": "sting_bowl_handoff",
	"spillway_clear": "sting_spillway_clear",
}

var _t := T.new("tom_world_flourishes_test")
var _game


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	_check_world1_invariance()
	_check_row_contracts()
	_check_planted_traps()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	var player = _game.presentation.flourish
	_check_stage_name_once()
	await _check_layout_at_resolution(player, Vector2i(1920, 1080), "1080p")
	await _check_layout_at_resolution(player, Vector2i(1280, 720), "720p")
	await _check_live_hooks_and_retirement(player)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


func _check_world1_invariance() -> void:
	_t.eq("01 SpillwayStory.STINGS intact for audio.gd:393", SpillwayStory.STINGS, W1_STINGS_EXPECTED)
	_t.eq("02 SpillwayStory.ROWS intact", SpillwayStory.ROWS,
		["cold_open", "rivet_freed", "flume_warden_reveal", "bowl_handoff", "spillway_clear"])


func _validate_row_data(id: String, row: Dictionary) -> Array[String]:
	var issues: Array[String] = []
	for form in ["full", "short"]:
		var list: Array = row.get(form, [])
		var end := 0.0
		for piece in list:
			end = maxf(end, float(piece.get("at", 0.0)) + float(piece.get("for", 0.0)))
			var kind := String(piece.get("kind", ""))
			if not kind in Rows.KINDS:
				issues.append("%s %s unknown kind %s" % [id, form, kind])
			if piece.has("slot") and not String(piece.slot) in Rows.SLOTS:
				issues.append("%s %s unknown slot %s" % [id, form, piece.slot])
		var cap := Rows.MAX_SHORT_SECONDS if form == "short" else Rows.MAX_SECONDS
		if end <= 0.0 or end > cap:
			issues.append("%s %s length %.2fs exceeds cap %.2fs" % [id, form, end, cap])
	for form in ["full", "short"]:
		for piece in row.get(form, []):
			var lines: Array = []
			for field in piece.get("card", []):
				lines.append(String(field))
			for key in ["text", "texts"]:
				if not piece.has(key):
					continue
				var vals: Array = piece[key] if piece[key] is Array else [piece[key]]
				for v in vals:
					if v is Array:
						for s in v:
							lines.append(String(s))
					else:
						lines.append(String(v))
			for line in lines:
				if Rows.words(line) > Rows.LINE_WORD_CAP:
					issues.append("%s over %d words: %s" % [id, Rows.LINE_WORD_CAP, line])
				if line.contains("!") or line.contains("—") or line.contains("–") or line.contains("..."):
					issues.append("%s tone/W6 violation: %s" % [id, line])
				if id == "tally_freed" and line.contains("PAID"):
					issues.append("%s forbidden PAID token: %s" % [id, line])
	return issues


func _check_row_contracts() -> void:
	_t.eq("10 all 8 World 2 & 3 rows exist", ALL_NEW.filter(func(id): return Rows.has(id)), ALL_NEW)
	for id in ALL_NEW:
		_t.eq("11 %s passes row validator" % id, _validate_row_data(id, Rows.row(id)), [])
	var w2_short := Rows.length("dig_clear", true)
	for id in W2_NEW:
		w2_short += Rows.length(id, true)
	_t.check("12 World 2 repeat-run short budget <= 10.0 s", w2_short <= 10.0, "%.2f s" % w2_short)
	var w3_short := Rows.length("highdraft_clear", true)
	for id in W3_NEW:
		w3_short += Rows.length(id, true)
	_t.check("13 World 3 repeat-run short budget <= 10.0 s", w3_short <= 10.0, "%.2f s" % w3_short)

	# Freshness vs TitleIntros cards.
	var dig_title: Array = TitleIntros.row("dig").card
	var dig_card: Array = Rows.pieces("dig_cold_open", false).filter(func(p): return p.kind == "card")[0].card
	_t.eq("14 dig_cold_open card stats fresh vs title reel",
		dig_card.slice(2).filter(func(f): return f in dig_title.slice(2)), [])
	var hd_title: Array = TitleIntros.row("highdraft").card
	var hd_card: Array = Rows.pieces("highdraft_cold_open", false).filter(func(p): return p.kind == "card")[0].card
	_t.eq("15 highdraft_cold_open card stats fresh vs title reel",
		hd_card.slice(2).filter(func(f): return f in hd_title.slice(2)), [])

	# Seed determinism & variant diversity.
	for id in ALL_NEW:
		_t.eq("16 %s deterministic for same seed" % id, Rows.resolve(id, false, 19), Rows.resolve(id, false, 19))
	var seen_dig := {}
	var seen_hd := {}
	var seen_kest := {}
	var seen_tally := {}
	for s in 16:
		seen_dig[Rows.resolve("dig_cold_open", false, s)[0].text] = true
		seen_hd[Rows.resolve("highdraft_cold_open", false, s)[0].text] = true
		seen_kest[Rows.resolve("kest_freed", false, s)[1].texts[2]] = true
		seen_tally[Rows.resolve("tally_freed", false, s)[1].texts[2]] = true
	_t.check("17 variants vary across seeds",
		seen_dig.size() > 1 and seen_hd.size() > 1 and seen_kest.size() > 1 and seen_tally.size() > 1,
		"dig=%d hd=%d kest=%d tally=%d" % [seen_dig.size(), seen_hd.size(), seen_kest.size(), seen_tally.size()])


func _check_planted_traps() -> void:
	# Trap A: 15-word over-budget line MUST be rejected.
	var bad_words := Rows.row("dig_cold_open").duplicate(true)
	bad_words["full"][0]["text"] = "One two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen."
	var res_a := _validate_row_data("trap_words", bad_words)
	_t.check("20 trap A 15-word line rejected", not res_a.is_empty(), str(res_a))

	# Trap B: exclamation mark in dry crew line MUST be rejected.
	var bad_tone := Rows.row("waking_handoff").duplicate(true)
	bad_tone["full"][1]["text"] = "Next stop the sinkhole!"
	var res_b := _validate_row_data("trap_tone", bad_tone)
	_t.check("21 trap B exclamation mark rejected", not res_b.is_empty(), str(res_b))

	# Trap C: over-budget timing (> 6.0 s full, > 2.5 s short) MUST be rejected.
	var bad_time := Rows.row("swarm_warden_reveal").duplicate(true)
	bad_time["full"][0]["for"] = 6.5
	bad_time["short"][0]["for"] = 3.0
	var res_c := _validate_row_data("trap_time", bad_time)
	_t.check("22 trap C over-cap duration rejected", res_c.size() >= 2, str(res_c))

	# Trap D: planted HUD collision rectangle MUST be flagged.
	var screen := Vector2(1280.0, 720.0)
	var bad_rect := Rect2(Vector2(20.0, 10.0), Vector2(400.0, 120.0))
	var hits := _rect_hud_clashes("trap_card", bad_rect, screen)
	_t.check("23 trap D planted HUD/top-band overlap caught", not hits.is_empty(), str(hits))


func _check_stage_name_once() -> void:
	var w2_names := [String(_game.ctx.stages.of(3)["name"]), String(Worlds.ROWS[1]["name"])]
	var w3_names := [String(_game.ctx.stages.of(5)["name"]), String(Worlds.ROWS[2]["name"])]
	var bad: Array = []
	for pair in [["dig_cold_open", w2_names], ["highdraft_cold_open", w3_names]]:
		var id: String = pair[0]
		var names: Array = pair[1]
		for piece in Rows.pieces(id, false).filter(func(p): return p.kind == "caption"):
			var variants: Array = piece.text if piece.text is Array else [piece.text]
			for line in variants:
				if names.any(func(n): return String(line).begins_with(n)):
					bad.append("%s: %s" % [id, line])
	_t.eq("25 cold open captions never repeat stage/world name at start", bad, [])


func _rect_hud_clashes(label: String, rect: Rect2, size: Vector2) -> Array[String]:
	var clashes: Array[String] = []
	for band in ["top", "toasts", "prompts", "bottom"]:
		if rect.intersects(ScreenRegions.rect(band, size)):
			clashes.append("%s over %s" % [label, band])
	var viewport := Rect2(Vector2.ZERO, size)
	if not viewport.encloses(rect):
		clashes.append("%s clipped outside viewport %s (rect=%s)" % [label, size, rect])
	return clashes


func _check_layout_at_resolution(player, res: Vector2i, tag: String) -> void:
	root.size = res
	await _frames(2)
	var size: Vector2 = root.get_visible_rect().size
	var clashes: Array = []
	for id in ALL_NEW:
		for form in ["full", "short"]:
			player.stop_all()
			player.play(id, SEED, {}, form)
			var times: Array = Rows.pieces(id, form == "short").map(func(p): return float(p.at) + 0.05)
			times.sort()
			for at in times:
				player.advance(at - player.clock)
				await _frames(6)
				var column: Array = []
				for node in player.live_nodes():
					if not node is Control:
						continue
					var rect: Rect2 = node.get_global_rect()
					clashes.append_array(_rect_hud_clashes("%s %s %s" % [id, form, node.name], rect, size))
					if not String(node.get_meta("flourish_kind", "")) in ["stamp", "sfx_word"]:
						for other in column:
							if rect.intersects(other.get_global_rect()):
								clashes.append("%s %s %s on %s" % [id, form, node.name, other.name])
						column.append(node)
	_t.eq("30 %s all 8 new rows keep HUD bands clear, unclipped, and non-overlapping" % tag, clashes, [])
	player.stop_all()


func _check_live_hooks_and_retirement(player) -> void:
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(3)
	player.stop_all()
	var events = _game.events

	# World 1 safety: rescue_completed("dig") in World 1 plays nothing.
	_game.run.stage = 1
	events.rescue_completed.emit("dig")
	_t.check("40 rescue_completed('dig') in World 1 plays nothing", not player.playing, player.id)

	# World 2: Stage 3 arrival -> dig_cold_open (full -> SEEN_PREFIX -> short).
	_game.run.stage = 3
	events.stage_entered.emit(3, false)
	_t.check("41 Stage 3 arrival plays dig_cold_open in full",
		player.playing and player.id == "dig_cold_open" and not player.short, "%s short=%s" % [player.id, player.short])
	player.advance(Rows.length("dig_cold_open", false) + 0.01)
	_t.check("42 dig_cold_open marks profile seen via SEEN_PREFIX",
		_game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "dig_cold_open"), "")
	player.play("dig_cold_open")
	_t.check("43 repeat dig_cold_open retires to short form", player.short, "")
	player.stop_all()

	# World 2: first Warden sighting -> swarm_warden_reveal; engage stops it; once per run.
	var w2_stub := Node3D.new()
	root.add_child(w2_stub)
	_game.flow.warden = w2_stub
	events.warden_sighted.emit(3)
	_t.eq("44 World 2 Warden sighting plays swarm_warden_reveal", player.id, "swarm_warden_reveal")
	player.advance(1.0)
	events.warden_engaged.emit(3)
	_t.check("45 World 2 Warden engagement stops reveal cleanly",
		not player.playing and player.played.back().id == "swarm_warden_reveal" and player.played.back().cut == "stopped",
		str(player.played.back()))
	events.warden_sighted.emit(4)
	_t.check("46 swarm_warden_reveal plays once per run", not player.playing, player.id)
	w2_stub.free()
	_game.flow.warden = null

	# World 2: Kest rescue ("dig") plays kest_freed; defers if fight live.
	events.rescue_completed.emit("dig")
	_t.eq("47 World 2 rescue_completed('dig') plays kest_freed", player.id, "kest_freed")
	player.advance(Rows.length("kest_freed", false) + 0.01)
	_t.check("48 kest_freed marks SEEN_PREFIX", _game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "kest_freed"), "")

	# World 2: Stage 4 beacon unsealed -> waking_handoff once per run.
	_game.run.stage = 4
	events.beacon_unsealed.emit(4)
	_t.eq("49 Stage 4 beacon unsealed plays waking_handoff", player.id, "waking_handoff")
	player.advance(Rows.length("waking_handoff", false) + 0.01)
	events.beacon_unsealed.emit(4)
	_t.check("50 waking_handoff plays once per run", not player.playing, player.id)

	# World 3: Stage 5 arrival -> highdraft_cold_open (full -> SEEN_PREFIX -> short).
	_game.run.stage = 5
	events.stage_entered.emit(5, false)
	_t.check("51 Stage 5 arrival plays highdraft_cold_open in full",
		player.playing and player.id == "highdraft_cold_open" and not player.short, "%s short=%s" % [player.id, player.short])
	player.advance(Rows.length("highdraft_cold_open", false) + 0.01)
	_t.check("52 highdraft_cold_open marks SEEN_PREFIX",
		_game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "highdraft_cold_open"), "")
	player.play("highdraft_cold_open")
	_t.check("53 repeat highdraft_cold_open retires to short form", player.short, "")
	player.stop_all()

	# World 3: first Warden sighting -> hand_warden_reveal; engage stops it; once per run.
	var w3_stub := Node3D.new()
	root.add_child(w3_stub)
	_game.flow.warden = w3_stub
	events.warden_sighted.emit(5)
	_t.eq("54 World 3 Warden sighting plays hand_warden_reveal", player.id, "hand_warden_reveal")
	player.advance(1.0)
	events.warden_engaged.emit(5)
	_t.check("55 World 3 Warden engagement stops reveal cleanly",
		not player.playing and player.played.back().id == "hand_warden_reveal" and player.played.back().cut == "stopped",
		str(player.played.back()))
	events.warden_sighted.emit(6)
	_t.check("56 hand_warden_reveal plays once per run", not player.playing, player.id)
	w3_stub.free()
	_game.flow.warden = null

	# World 3: Tally rescue ("isles") defers inside fight, plays on unseal!
	var was_engaged: bool = _game.flow._engaged
	var was_sealed: bool = _game.flow.sealed
	_game.flow._engaged = true
	_game.flow.sealed = true
	events.rescue_completed.emit("isles")
	_t.check("57 World 3 Tally rescue inside fight waits", not player.playing, player.id)
	_game.flow._engaged = was_engaged
	_game.flow.sealed = was_sealed
	events.beacon_unsealed.emit(5)
	_t.eq("58 deferred Tally rescue plays tally_freed on Stage 5 unseal", player.id, "tally_freed")
	player.advance(Rows.length("tally_freed", false) + 0.01)
	_t.check("59 tally_freed marks SEEN_PREFIX", _game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "tally_freed"), "")

	# World 3: Stage 6 beacon unsealed -> highdraft_clear plays first, crown_handoff queued and plays next!
	_game.run.stage = 6
	events.beacon_unsealed.emit(6)
	_t.check("60 Stage 6 unseal plays highdraft_clear and queues crown_handoff",
		player.id == "highdraft_clear" and "crown_handoff" in player.queued(),
		"id=%s queued=%s" % [player.id, player.queued()])
	player.advance(Rows.length("highdraft_clear", false) + 0.01)
	_t.eq("61 crown_handoff plays automatically after highdraft_clear", player.id, "crown_handoff")
	player.advance(Rows.length("crown_handoff", false) + 0.01)
	_t.check("62 crown_handoff marks SEEN_PREFIX", _game.ctx.profile.is_seen(Rows.SEEN_PREFIX + "crown_handoff"), "")
	events.beacon_unsealed.emit(6)
	_t.check("63 Stage 6 unseal plays once per run", not player.playing, player.id)

	# Retry cleans up active flourish cleanly.
	player.play("dig_cold_open")
	events.stage_entered.emit(3, true)
	_t.check("64 stage retry stops active World 2/3 flourish", not player.playing, player.id)
