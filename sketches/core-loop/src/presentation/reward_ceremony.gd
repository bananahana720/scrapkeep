extends Node

const EventKinds := preload("res://src/core/event_kinds.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Relics := preload("res://src/build/relics.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Hunts := preload("res://src/build/hunts.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const RewardView := preload("res://src/ui/reward_view.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Crest := preload("res://src/core/crest_mark.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")


signal started(part_id: String)
signal revealed(part_id: String)
signal closed(part_id: String)
# A part's own card went up, so its codex record needs no card of its own.
signal carded(part_id: String)

const SETTING := "ceremony"
const SEEN_FILE := "reward-finds.json"
const PAYOFF_FACTS := ["enemy_struck", "shot_fired", "dashed", "slammed", "element_resolved", "grapple_fired",
	"boosted", "scrap_collected", "special_used", "player_hit"]
const PAYOFF_BY_MOD := {"weapon_rate": "shot_fired", "weapon_range": "shot_fired", "dash_impulse": "dashed",
	"rope_range": "grapple_fired", "cruise": "boosted"}
const MAX_HELD := 3
const VICTOR_TOP_M := 1.7
const FIND_CARD := "part:"
const CREST_SEEN_MS := 1500
const CLOSE_SCREENS := ["title", "class_select", "summary", "dead"]

var ctx
var audio
var juice
var vfx
var view
var short := false
# Off under test, where a trophy comes up as a card instead of the staged reveal.
var crest_armed := true
var rout_stamp_visible: Callable
var _elapsed_s := 0.0
var now_ms: Callable = func() -> int: return roundi(_elapsed_s * 1000.0)
var presented: Array = []
var payoffs: Array = []

var _seen := {}
var _seen_path := ""
var last_error := ""
var _save_blocked := false
var _pending_seen := false
var _retry_load := false
var _queue: Array = []
var _cards: Array = []
var _slot := ""
var _trophy_claiming := false
var _active := {}
var _embers: Control
var _ember_ms := -1
var _calm_since := -1
var _armed: Array = []
var _paid := {}


static func victory_trophy(ctx) -> String:
	var boss: Dictionary = ctx.flow.boss_row(ctx.stages.world_of(ctx.run.stage))
	var module = ctx.get("boss")
	var routed: bool = is_instance_valid(module) and module.has_method("routed") and module.routed()
	return earned_trophy(ctx.run.parts, boss, routed)


static func earned_trophy(parts: Array, boss: Dictionary, routed := false) -> String:
	for token in Parts.TOKENS:
		var row := Parts.token(token)
		if row.has("boss") and boss.get("kind") == row.boss and (routed if row.get("on_rout", false) else token in parts):
			return token
	return ""


func setup(ctx_ref, audio_ref, juice_ref, vfx_ref) -> void:
	ctx = ctx_ref
	audio = audio_ref
	juice = juice_ref
	vfx = vfx_ref
	name = "RewardCeremony"
	process_mode = Node.PROCESS_MODE_ALWAYS
	var game = ctx.root
	var dir: String = game.get("storage_dir") if game != null and game.get("storage_dir") != null else "user://"
	crest_armed = not (game != null and bool(game.get("test_mode")))
	short = float(SettingsStore.new(dir).comfort.get(SETTING, 1.0)) < 0.5
	_seen_path = dir.path_join(SEEN_FILE)
	_load_seen()
	if _busy() != null:
		_busy().add_source(active)
		_busy().lost.connect(_on_card_lost)
	var layer := CanvasLayer.new()
	layer.name = "RewardLayer"
	layer.layer = 41
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	view = RewardView.new()
	layer.add_child(view)
	_embers = Control.new()
	_embers.hide()
	_embers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_embers.draw.connect(_draw_handoff)
	view.add_child(_embers)
	var events = ctx.events
	events.part_gained.connect(_on_part_gained)
	if events.has_signal("maker_set_completed"):
		events.maker_set_completed.connect(_on_maker_set)
	events.run_started.connect(func(_class_id: String): _reset(true))
	events.player_died.connect(func(): _reset(false))
	events.run_ended.connect(func(_won: bool): _drop_finds())
	events.stage_entered.connect(func(_stage: int, retry: bool):
		flush_pending()
		if retry:
			_reset(false)
		else:
			_step_aside())
	events.flow_changed.connect(func(state: String):
		if state == "victory":
			var trophy := victory_trophy(ctx)
			if Parts.token(trophy).get("on_rout", false):
				present(find_of(trophy, "boss"))
		elif state in CLOSE_SCREENS:
			_reset(false))
	if events.has_signal("stage_content_cleared"):
		events.stage_content_cleared.connect(func(reason: String):
			if reason == "arena_retry":
				_reset(false))
	for fact in PAYOFF_FACTS:
		if events.has_signal(fact):
			events.connect(fact, _on_effect.bind(fact).unbind(_argc(events, fact)))


static func _argc(events: Object, signal_name: String) -> int:
	for info in events.get_signal_list():
		if info["name"] == signal_name:
			return (info["args"] as Array).size()
	return 0


static func rarity_of(part_id: String) -> String:
	var d: Resource = Parts.def(part_id)
	return String(d.rarity) if d != null else "common"


static func tier_of(part_id: String, context := {}) -> String:
	return tier_for(rarity_of(part_id), context)


static func tier_for(rarity: String, context := {}) -> String:
	if context.get("short", false):
		return "rare"
	if String(context.get("source", "")) in EventKinds.CEREMONY_SOURCES:
		return "ceremony"
	var tier: String = EventKinds.REWARD_TIER_BY_RARITY.get(rarity, "common")
	if tier == "ceremony":
		return tier
	if context.get("first", false) or String(context.get("synergy", "")) != "":
		return "reveal"
	return tier


static func flares(rarity: String) -> bool:
	return EventKinds.REWARD_TIER_BY_RARITY.get(rarity, "common") != "common"


static func rung_pitch(rarity: String) -> float:
	return Harmony.ratio(Harmony.pentatonic_step(int(EventKinds.REWARD_RUNGS.get(rarity, 0))))


static func card_words(part_id: String) -> String:
	var d: Resource = Parts.def(part_id)
	var line: String = d.verb if d != null and d.verb != "" else (d.text if d != null else String(Parts.token(part_id).get("verb", "")))
	var words := line.split(" ", false)
	var limit := int(EventKinds.reward_row("reveal").get("words", 6))
	return " ".join(words.slice(0, mini(words.size(), limit)))


static func relic_of(part_id: String) -> String:
	return Relics.relic_of(part_id)


static func icon_of(part_id: String) -> String:
	var d: Resource = Parts.def(part_id)
	return "cat_" + String(d.icon_category) if d != null and d.icon_category != "" else "cat_utility"


static func payoff_fact(part_id: String) -> String:
	var d: Resource = Parts.def(part_id)
	if d == null:
		return "enemy_struck"
	if d.trigger != "":
		return "proc"
	if not d.patterns.is_empty():
		return "shot_fired"
	if d.elements.has("dash"):
		return "dashed"
	if d.elements.has("slam"):
		return "slammed"
	if not d.elements.is_empty():
		return "element_resolved"
	if d.punch <= 0.0:
		for key in d.mods:
			if PAYOFF_BY_MOD.has(key):
				return PAYOFF_BY_MOD[key]
		if d.cooldown_scale != 1.0:
			return "boosted"
		if d.magnet != 1.0 or d.kill_scrap != 1.0:
			return "scrap_collected"
		if not d.charges.is_empty():
			return "special_used"
		if d.max_hp_bonus > 0.0:
			return "player_hit"
	return "enemy_struck"


func _on_part_gained(part_id: String, source: String) -> void:
	# The half that closes a hunted pair belongs to its lock.
	if Hunts.closes(part_id, ctx.run.parts):
		return
	var find := find_of(part_id, source)
	# The half that opens the hole is heard; the hole on the ball says the rest.
	if Hunts.pair_of(part_id) != "":
		find["tier"] = "common"
	present(find)


func _on_maker_set(maker: String, bonus: String) -> void:
	var row: Dictionary = MakerSets.SETS.get(maker, {})
	var key := "set:" + maker
	if short or row.get("bonus") != bonus or _is_held(key) or view.card.get("part") == key:
		return
	_hold_card({"part": key, "maker": maker, "source": "maker", "tier": "reveal", "first": false,
		"rarity": "rare", "partner": "", "link": ""})


func find_of(part_id: String, source: String) -> Dictionary:
	var held: Array = ctx.run.parts.duplicate() if ctx.run != null else []
	var before := held.duplicate()
	var at := before.rfind(part_id)
	if at >= 0:
		before.remove_at(at)
	var first := not _seen.has(part_id)
	var synergy := Parts.completed_by(part_id, before)
	var partner := ""
	var link := ""
	if synergy != "":
		link = "lit"
		partner = _partner(synergy, part_id, before)
	else:
		var fed := _fed(part_id, before)
		if not fed.is_empty():
			link = "hint"
			synergy = fed[0]
			partner = fed[1]
	var rarity := rarity_of(part_id)
	var tier := tier_for(rarity, {"source": source, "first": first, "synergy": synergy if link == "lit" else "", "short": short})
	return {"part": part_id, "source": source, "rarity": rarity, "tier": tier, "first": first, "synergy": synergy,
		"partner": partner, "link": link, "at": int(now_ms.call())}


static func _partner(synergy: String, part_id: String, before: Array) -> String:
	if Synergies.pair_only(synergy):
		return Synergies.other_half(synergy, part_id)
	var maker := String(Synergies.row(synergy).get("maker", ""))
	if maker == "":
		return ""
	for other in before:
		if other != part_id and Parts.maker_of(other) == maker:
			return other
	return ""


static func _fed(part_id: String, before: Array) -> Array:
	var maker := Parts.maker_of(part_id)
	if maker == "" or part_id in before or int(Parts.maker_counts(before).get(maker, 0)) != 0:
		return []
	var tricks := Synergies.of_maker(maker)
	return [tricks[0], ""] if not tricks.is_empty() and Synergies.AT > 1 else []


func present(find: Dictionary) -> void:
	if find["source"] in EventKinds.CHOSEN_SOURCES:
		# They just picked it: the chime and the ring on the ball say it landed.
		find["tier"] = "rare" if flares(find["rarity"]) else "common"
	elif find["tier"] == "ceremony" and not _is_crest(find):
		find["tier"] = "reveal"
	if find["tier"] in ["reveal", "ceremony"] and not _may_hold(find):
		find["tier"] = "rare" if find["tier"] == "reveal" and flares(find["rarity"]) else "common"
	presented.append([find["part"], find["tier"], find["source"], find["at"]])
	match String(find["tier"]):
		"common":
			audio.play("reward_common", 0.0, rung_pitch(find["rarity"]))
			_rung_voice(find)
		"rare":
			_flare(find)
		"reveal":
			if flares(find["rarity"]):
				_flare(find)
			else:
				audio.play("reward_common", 0.0, rung_pitch(find["rarity"]))
			_hold_card(find)
		"ceremony":
			audio.play("reward_common", 0.0, rung_pitch(find["rarity"]))
			if crest_armed:
				_calm_since = -1
				_queue.append(find)
			else:
				_demote(find)


func _may_hold(find: Dictionary) -> bool:
	return not _is_held(find["part"]) and (_is_crest(find) or find["first"] and _queue.size() + _cards.size() < MAX_HELD)


func _is_held(part_id: String) -> bool:
	for find in _queue + _cards:
		if find["part"] == part_id:
			return true
	return not _active.is_empty() and _active["find"]["part"] == part_id


func has_card(part_id: String) -> bool:
	return _is_held(part_id) or not view.card.is_empty() and view.card.get("find", {}).get("part", "") == part_id


# No room to hold another find: one more is named at the ball and never carded.
func full() -> bool:
	return _queue.size() + _cards.size() >= MAX_HELD


func may_show_card() -> bool:
	return _busy() == null or _busy().settled(ScreenBusy.FIND_HOLD)


func _rung_voice(find: Dictionary) -> void:
	var voice := String(EventKinds.REWARD_RUNG_CUES.get(find["rarity"], ""))
	if voice != "":
		audio.play("reward_rare", 0.0, 1.0, "SFX", voice)


func _flare(find: Dictionary) -> void:
	var row := EventKinds.reward_row("rare")
	audio.play("reward_rare", 0.0, rung_pitch(find["rarity"]))
	_rung_voice(find)
	if juice != null:
		if may_show_card():
			juice.request_hit_stop(float(row["stop_ms"]) / 1000.0, "reward_rare")
	if vfx != null and ctx.player != null:
		var ball: Vector3 = ctx.player.shown_position()
		var tint := RewardGates.rarity_color(find["rarity"])
		vfx.glyph("reward_rare", ball + Vector3.UP * 0.3, 1.0, float(row["ring_m"]), float(row["flare_s"]), Vector3.ZERO, "ring", tint)
		vfx.glyph("reward_rare", ball + Vector3.UP * 2.4, 0.4, 1.8, float(row["flare_s"]), Vector3.ZERO, "star", tint)


func _demote(find: Dictionary) -> void:
	var shown := find.duplicate()
	shown["tier"] = "reveal"
	presented.append([shown["part"], "reveal", shown["source"], int(now_ms.call())])
	_flare(shown)
	_hold_card(shown)


func _hold_card(find: Dictionary) -> void:
	_cards.append(find)
	if _busy() != null:
		_busy().request("find:" + String(find["part"]))
	if view.card.is_empty() or view.card.get("ceremony", false) and _active.is_empty():
		_next_card()


func _next_card() -> void:
	_release_slot()
	view.card = {}
	if _cards.is_empty() or not _cards[0].has("aside") and not may_show_card() or not _take_slot(_cards[0]):
		return
	var find: Dictionary = _cards.pop_front()
	_show_card(find, int(now_ms.call()), false)
	audio.play("reward_reveal", 0.0, rung_pitch(find["rarity"]))
	if find["link"] == "lit":
		audio.play("reward_reveal", -4.0, 1.0, "SFX", String(EventKinds.reward_row("reveal")["sound_snap"]))
	_arm(find)


func _busy():
	return ctx.get("screen_busy") if ctx != null else null


func _take_slot(find: Dictionary) -> bool:
	if _busy() == null:
		return true
	var key := "find:" + String(find["part"])
	var ready: bool = _trophy_may_follow(key) if find.has("aside") else _busy().may_show_gift(key)
	if not ready:
		return false
	_slot = key
	return true


# A trophy from the place before comes right after the name of this one, ahead of the lesson, the stamp and the
# crew, or the first fight would swallow it. While it has to wait for a fight it keeps its place before them.
func _trophy_may_follow(key: String) -> bool:
	if get_tree().paused:
		return false
	var hud = ctx.root.get("hud") if ctx.root != null else null
	if _busy().fighting() or hud != null and hud.launch_card.showing():
		_busy().ready(key)
		return false
	return _busy().take(key, ScreenBusy.Rank.STAGE)


func _release_slot() -> void:
	if _slot != "" and _busy() != null:
		_busy().done(_slot)
	_slot = ""


static func _is_crest(find: Dictionary) -> bool:
	return find["source"] == "boss" and Parts.token(find["part"]).has("boss")


func _show_card(find: Dictionary, start: int, in_ceremony: bool) -> void:
	if not _display_only(find):
		_mark_seen(find["part"])
		carded.emit(find["part"])
	view.card = card_state(find, start, in_ceremony)


func card_state(find: Dictionary, start: int, in_ceremony: bool) -> Dictionary:
	var row := EventKinds.reward_row("reveal")
	var d: Resource = Parts.def(find["part"])
	var rarity: String = find["rarity"]
	var stamps: Dictionary = row["stamps"]
	var stamp: String = stamps.get(rarity, "")
	if find["first"] and rarity in ["common", "rare"]:
		stamp = "%s %s" % [stamps["first"], stamp]
	stamp = String(Parts.token(find["part"]).get("stamp", stamp))
	var element := String(d.element) if d != null else ""
	var relic := relic_of(find["part"])
	var title: String = Relics.name_of(relic) if relic != "" else Parts.display_name(find["part"])
	var body: String = String(Relics.row(relic).get("text", "")) if relic != "" else card_words(find["part"])
	var milestone := "relic" if rarity == "relic" else ""
	if find.has("maker"):
		var maker: Dictionary = MakerSets.SETS[find.maker]
		milestone = "set"
		title = maker.bonus_name
		body = maker.text
		stamp = String(maker.name).to_upper() + " SET"
	var tally := tally_line(ctx.run if ctx != null else null, _stage_count()) if in_ceremony and _is_crest(find) else ""
	return {"part": find["part"], "name": title, "verb": body, "stamp": stamp, "rarity": rarity,
		"crest": in_ceremony and _is_crest(find), "tally": tally, "milestone": milestone,
		"icon": icon_of(find["part"]), "element_icon": "el_" + element if element != "" else "",
		"tint": RewardGates.rarity_color(rarity), "heart": row["heart"] if rarity == "relic" else false,
		"partner_icon": icon_of(find["partner"]) if String(find["partner"]) != "" else "", "link": find["link"],
		"class_color": _class_color(), "start_ms": start, "in_s": row["in_s"], "hold_s": row["hold_s"], "out_s": row["out_s"],
		"snap_s": row["snap_s"], "seed": absi(String(find["part"]).hash()), "ceremony": in_ceremony, "find": find}


static func tally_line(run, stage_total := 0) -> String:
	if run == null:
		return ""
	var secs := int(maxf(0.0, float(run.run_time)))
	var stage_num := int(run.stage)
	var stage_text := "STAGES %d/%d" % [stage_num, stage_total] if stage_total > 0 else "STAGE %d" % stage_num
	var parts_n := (run.parts as Array).size()
	var part_word := "PART" if parts_n == 1 else "PARTS"
	return "%d:%02d  ·  %s  ·  %d CLOCKED OUT  ·  %d %s  ·  %d SCRAP" % [
		secs / 60, secs % 60, stage_text, int(run.kills), parts_n, part_word, int(run.scrap)]


func _stage_count() -> int:
	if ctx != null and ctx.get("stages") != null and ctx.stages.has_method("count"):
		return int(ctx.stages.count())
	return 0


static func snap_cadence_ms() -> int:
	return 0 if RewardView.is_reduced_motion() else int(round(RewardView.FOCUS_SNAP_S * 1000.0))


func _class_color() -> Color:
	if ctx.player != null and ctx.player.has_method("class_color"):
		return ctx.player.class_color()
	return EventKinds.reward_row("ceremony")["color"]


func calm() -> bool:
	var row := EventKinds.reward_row("ceremony")
	var game = ctx.root
	var state: String = ctx.flow.state_name()
	if not (ctx.flow.in_play() or state == "victory" and (ctx.flow.roams() or not ctx.flow.plays_out())) or state == "launch":
		return false
	if get_tree().paused or (game != null and game.menu_held()) or ctx.player.frozen():
		return false
	if ctx.flow.roams():
		return true
	var st = ctx.player.state
	if not st.grounded and absf(st.velocity.y) > float(row["fall_speed"]):
		return false
	var at: Vector3 = ctx.player.ball_position()
	for node in get_tree().get_nodes_in_group("threat"):
		if not node.has_method("threat_at") and not node is Node3D:
			continue
		var where: Vector3 = node.threat_at() if node.has_method("threat_at") else (node as Node3D).global_position
		if where.distance_to(at) < float(row["threat_m"]):
			return false
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and enemy.is_inside_tree() and not enemy.is_queued_for_deletion() \
				and not (enemy.has_method("is_dead") and enemy.is_dead()) \
				and (enemy as Node3D).global_position.distance_to(at) < float(row["enemy_m"]):
			return false
	return true


func queued() -> int:
	return _queue.size()


func active() -> bool:
	return not _active.is_empty()


# The trophy is up or still to come: later beats of the win wait for it.
func pending() -> bool:
	return active() or not _queue.is_empty()


func phase() -> String:
	return String(_active.get("phase", ""))


# The ball already rolls in the next stage. A trophy still up or due leaves the middle of the screen and its
# darkening, and comes as a small card at the edge as soon as the place has shown its name. One that has been
# read is done.
func _step_aside() -> void:
	var due := _queue.filter(_is_crest)
	_queue = _queue.filter(func(find: Dictionary): return not _is_crest(find))
	if not _active.is_empty() and _is_crest(_active["find"]):
		var find: Dictionary = _active["find"]
		if phase() == "build" or phase() == "reveal" and int(now_ms.call()) < int(_active["burst"]) + CREST_SEEN_MS:
			due.push_front(find)
		if _embers != null:
			_embers.hide()
		_active = {}
		_release_crate(find)
		audio.stop(String(EventKinds.reward_row("ceremony")["sound"]))
		view.set_ceremony({})
		view.card = {}
		closed.emit(find["part"])
	for find: Dictionary in due:
		_release_crate(find)
		find["tier"] = "reveal"
		find["aside"] = true
		_cards.push_front(find)
		if _busy() != null:
			_busy().give_back("find:" + String(find["part"]))


# A fight or a warning may cut the small card short. The name of a trophy is never lost by that.
func _unread_trophy() -> bool:
	return view.card.get("find", {}).has("aside") and int(now_ms.call()) < int(view.card["start_ms"]) + CREST_SEEN_MS


# Something that matters more took the screen. The find has had its chime.
func _on_card_lost(key: String) -> void:
	# The trophy's own claim keeps the card it pushes aside, to show again after it (_begin).
	if key == _slot and not _trophy_claiming:
		# Taken down for a ride or a fall, or for a warning before it was read, it comes back afterwards.
		if view.card.has("find") and (_busy().held_back() or _busy().gift_unread(key) or _unread_trophy()):
			_cards.push_front(view.card["find"])
		_slot = ""
		view.card = {}


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_elapsed_s += delta / maxf(Engine.time_scale, 0.01)
	var now := int(now_ms.call())
	view.now = now
	if not _active.is_empty():
		_frame_victor()
		_step_ceremony(now)
	elif not _queue.is_empty():
		_step_queue(now)
	if _embers != null and _embers.visible:
		if _active.get("phase") != "build" or now - _active.start > 840:
			_embers.hide()
		elif now != _ember_ms:
			_ember_ms = now
			_embers.queue_redraw()
	if view.card.is_empty() and not _cards.is_empty() and _active.is_empty():
		_next_card()
	if not view.card.is_empty() and not view.card.get("ceremony", false) and WhyCallout.warden_fight_live(ctx.flow):
		if _unread_trophy():
			_cards.push_front(view.card["find"])
		_release_slot()
		view.card = {}
	if not view.card.is_empty() and not view.card.get("ceremony", false):
		var c: Dictionary = view.card
		if now - int(c["start_ms"]) > int((float(c["in_s"]) + float(c["hold_s"]) + float(c["out_s"])) * 1000.0):
			_next_card()
	view.flashes = view.flashes.filter(func(f: Dictionary): return now - int(f["start_ms"]) < int(float(f["life_s"]) * 1000.0))
	_step_payoffs()


func _step_queue(now: int) -> void:
	var row := EventKinds.reward_row("ceremony")
	if _busy() != null:
		_busy().request(crate_key(_queue[0]["part"]), true)
	if not calm():
		_calm_since = -1
		return
	if _calm_since < 0:
		_calm_since = now
	if rout_stamp_visible.is_valid() and rout_stamp_visible.call():
		if _busy() != null:
			_busy().ready(crate_key(_queue[0]["part"]))
		return
	if now - _calm_since >= int(float(row["calm_hold_s"]) * 1000.0) and _take_crate_slot(_queue[0]):
		_calm_since = -1
		_begin(_queue.pop_front())


static func crate_key(part_id: String) -> String:
	return "crate:" + part_id


func _take_crate_slot(find: Dictionary) -> bool:
	if _busy() == null:
		return true
	_trophy_claiming = true
	var taken: bool = _busy().take(crate_key(find["part"]), ScreenBusy.Rank.VICTORY)
	_trophy_claiming = false
	return taken


func _release_crate(find: Dictionary) -> void:
	if _busy() != null:
		_busy().done(crate_key(find["part"]))


func _begin(find: Dictionary) -> void:
	var row := EventKinds.reward_row("ceremony")
	var now := int(now_ms.call())
	var burst := now + int((float(row["in_s"]) + float(row["build_s"])) * 1000.0)
	_active = {"find": find, "phase": "build", "start": now, "burst": burst}
	if not view.card.is_empty() and not view.card.get("ceremony", false):
		_cards.push_front(view.card["find"])
		if _busy() != null and _slot != "":
			_busy().give_back(_slot)
		_slot = ""
	_show_card(find, now, true)
	view.card["rolls"] = _is_crest(find) and ctx.flow.roams()
	if view.card.get("crest", false) and find.part == "admirals_crest" and is_inside_tree():
		var badge := get_tree().get_first_node_in_group("brindle_anchor_badge") as Marker3D
		if badge != null and badge.get_viewport() == view.get_viewport():
			_active["badge"] = badge
			_embers.show()
	view.set_ceremony({"start_ms": now, "burst_ms": -1, "close_ms": -1, "in_s": row["in_s"], "build_s": row["build_s"],
		"hold_s": row["hold_s"], "out_s": row["out_s"], "tint": RewardGates.rarity_color(find["rarity"]),
		"class_color": _class_color(), "seed": absi(String(find["part"]).hash())})
	audio.play("reward_ceremony")
	started.emit(find["part"])


func _frame_victor() -> void:
	if view.ceremony.is_empty() or not view.card.get("crest", false):
		return
	var camera: Camera3D = view.get_viewport().get_camera_3d() if view.is_inside_tree() else null
	var ball: Vector3 = ctx.player.shown_position() if ctx.player != null else Vector3.ZERO
	if camera == null or ctx.player == null or camera.is_position_behind(ball):
		view.ceremony.erase("victor")
		view.ceremony.erase("victor_top")
		return
	view.ceremony["victor"] = camera.unproject_position(ball)
	view.ceremony["victor_top"] = camera.unproject_position(ball + Vector3.UP * VICTOR_TOP_M)


static func ember_at(origin: Vector2, screen: Vector2, phase: float, strand: int, to := Vector2.INF) -> Vector2:
	var curl := Vector2.from_angle(phase * TAU * 1.35 + strand * TAU / 3.0)
	var span := minf(screen.x / 1600.0, screen.y / 900.0)
	return origin.lerp(screen * 0.5 if to == Vector2.INF else to, phase) + (curl * Vector2(81, 35) + Vector2.UP * 116) * sin(PI * phase) * span


func _draw_handoff() -> void:
	if not _active.has("badge") or _active.phase != "build" or RewardView.is_reduced_motion():
		return
	var seconds: float = (view.now - _active.start) / 1000.0
	var badge: Marker3D = _active.badge
	var camera := get_viewport().get_camera_3d()
	if seconds > 0.84 or not is_instance_valid(badge) or camera == null or camera.is_position_behind(badge.global_position):
		return
	var origin := camera.unproject_position(badge.global_position)
	var screen := get_viewport().get_visible_rect().size
	var span := minf(screen.x / 1600.0, screen.y / 900.0)
	# The embers fly to where the emblem stands: over the ball when it is crowned.
	var emblem_at: Vector2 = view.emblem_at(screen)
	for index in 30:
		var phase := (seconds - index * 0.012) / 0.49
		if phase < 0.0 or phase > 1.0:
			continue
		var at := ember_at(origin, screen, phase, index % 3, emblem_at)
		var tail := ember_at(origin, screen, maxf(0.0, phase - 0.035), index % 3, emblem_at)
		var alpha := FlashGuard.alpha(1.0 - smoothstep(0.8, 1.0, phase))
		Crest.glow(_embers, at, Vector2.ONE * 30 * span, Color(Crest.GOLD, alpha * 0.64))
		_embers.draw_line(tail, at, Color(Crest.GOLD, alpha), 4.0 * span, true)
		_embers.draw_circle(at, (3 + index % 3) * span, Color(Crest.IVORY, alpha))


func _step_ceremony(now: int) -> void:
	match String(_active["phase"]):
		"build":
			if now >= int(_active["burst"]):
				_burst(now)
		"reveal":
			var row := EventKinds.reward_row("ceremony")
			if now >= int(_active["burst"]) + int(float(row["hold_s"]) * 1000.0):
				_close(now)
		"out":
			if now >= int(_active["close"]) + int(float(EventKinds.reward_row("ceremony")["out_s"]) * 1000.0):
				var find: Dictionary = _active["find"]
				_active = {}
				_release_crate(find)
				view.set_ceremony({})
				view.card = {}
				_next_card()
				closed.emit(find["part"])


func _burst(now: int) -> void:
	var row := EventKinds.reward_row("ceremony")
	var find: Dictionary = _active["find"]
	_active["phase"] = "reveal"
	_active["burst"] = now
	view.ceremony["burst_ms"] = now
	view.card["start_ms"] = now - int(float(EventKinds.reward_row("reveal")["in_s"]) * 1000.0)
	audio.stop(String(row["sound"]))
	audio.play("reward_ceremony", 0.0, 1.0, "SFX", String(row["sound_burst"]))
	_rung_voice(find)
	if find["link"] == "lit":
		audio.play("reward_reveal", -4.0, 1.0, "SFX", String(EventKinds.reward_row("reveal")["sound_snap"]))
	revealed.emit(find["part"])


func _close(now: int) -> void:
	_active["phase"] = "out"
	_active["close"] = now
	view.ceremony["close_ms"] = now
	if view.card.get("crest", false) and ctx.flow.state_name() == "victory":
		view.card["dock"] = true
	_arm(_active["find"])


func skip() -> void:
	if _active.is_empty():
		return
	var now := int(now_ms.call())
	match String(_active["phase"]):
		"build":
			_burst(now)
		"reveal":
			_close(now)


# A crest comes up while the ball is still being driven: a key that plays the game is no wish to skip it before it has
# been seen.
func _still_driving(event: InputEvent) -> bool:
	if not _is_crest(_active["find"]) or not FlourishPlayer.play_verb(event):
		return false
	return view.card.get("rolls", false) or String(_active["phase"]) == "build" or int(now_ms.call()) < int(_active["burst"]) + CREST_SEEN_MS


func _input(event: InputEvent) -> void:
	if _active.is_empty() or String(_active["phase"]) == "out":
		return
	var pressed := false
	if event is InputEventKey:
		pressed = event.pressed and not event.echo
	elif event is InputEventMouseButton or event is InputEventJoypadButton:
		pressed = event.pressed
	if pressed:
		if not _still_driving(event):
			skip()
		# A driving key still drives.
		if not FlourishPlayer.play_verb(event):
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	flush_pending()


static func _display_only(find: Dictionary) -> bool:
	return find.has("maker") or Parts.token(find["part"]).get("on_rout", false)


func _arm(find: Dictionary) -> void:
	var part: String = find["part"]
	if _display_only(find) or _paid.has(part):
		return
	for armed in _armed:
		if armed["part"] == part:
			return
	var fact := payoff_fact(part)
	var base := 0
	if fact == "proc":
		base = int(_procs().get(part, 0))
	_armed.append({"part": part, "fact": fact, "base": base, "rarity": find["rarity"]})


func armed() -> Array:
	return _armed.map(func(a: Dictionary): return a["part"])


func _procs() -> Dictionary:
	var build = ctx.build_module() if ctx.has_method("build_module") else null
	return build.item_procs() if build != null and build.has_method("item_procs") else {}


func _on_effect(fact: String) -> void:
	if _armed.is_empty() or not _active.is_empty():
		return
	for armed in _armed.duplicate():
		if armed["fact"] == fact:
			_pay(armed, fact)


func _step_payoffs() -> void:
	if not _active.is_empty():
		return
	var procs := {}
	for armed in _armed.duplicate():
		if armed["fact"] != "proc":
			continue
		if procs.is_empty():
			procs = _procs()
		if int(procs.get(armed["part"], 0)) > int(armed["base"]):
			_pay(armed, "proc")


func _pay(armed: Dictionary, fact: String) -> void:
	_armed.erase(armed)
	var part: String = armed["part"]
	_paid[part] = true
	var now := int(now_ms.call())
	payoffs.append([part, fact, now])
	var row := EventKinds.reward_row("payoff")
	audio.play("reward_payoff", 0.0, rung_pitch(armed["rarity"]))
	var tint := RewardGates.rarity_color(armed["rarity"])
	var ball: Vector3 = ctx.player.shown_position()
	if vfx != null:
		vfx.glyph("reward_payoff", ball + Vector3.UP * 0.3, 1.0, 3.5, float(row["flash_s"]), Vector3.ZERO, "ring", _class_color())
	var cam = ctx.camera.cam if ctx.camera != null else null
	var at := Vector2(800.0, 450.0)
	if cam != null and cam.is_inside_tree() and not cam.is_position_behind(ball):
		at = cam.unproject_position(ball + Vector3.UP * 1.6)
	view.flashes.append({"icon": icon_of(part), "tint": tint, "class_color": _class_color(), "at": at, "start_ms": now,
		"life_s": row["flash_s"]})


func _load_seen() -> void:
	_seen = {}
	_pending_seen = false
	_merge_seen(true)


func _merge_seen(loading := false) -> bool:
	var read := SafeStore.load_or_quarantine(_seen_path, SafeStore.STRINGS)
	_retry_load = (loading or _retry_load) and read.get("retryable", false)
	_save_blocked = read.state == "blocked" and not read.get("retryable", false)
	last_error = read.get("why", "")
	for id in read.get("doc", []):
		_seen[String(id)] = true
	return read.state != "blocked"


func _mark_seen(part_id: String) -> void:
	if _seen.has(part_id):
		return
	_seen[part_id] = true
	_pending_seen = true
	if not _retry_load:
		flush_pending()


func flush_pending() -> void:
	if _save_blocked or not (_pending_seen or _retry_load):
		return
	if not _merge_seen() or not _pending_seen:
		return
	var err := SafeStore.write_atomic(_seen_path, JSON.stringify(_seen.keys()))
	_pending_seen = err != OK
	last_error = "" if err == OK else "cannot save %s: %s" % [_seen_path, error_string(err)]


func seen(part_id: String) -> bool:
	return _seen.has(part_id)


# With the run over nobody can use a find any more, and the screen belongs to the ending. The trophy stays.
func _drop_finds() -> void:
	_drop_waiting()
	if not view.card.is_empty() and not view.card.get("ceremony", false):
		_release_slot()
		view.card = {}


func _drop_waiting() -> void:
	if _busy() != null:
		for find in _cards:
			_busy().done("find:" + String(find["part"]))
	_cards.clear()


func _reset(new_run: bool) -> void:
	for find in _queue:
		_release_crate(find)
	_queue.clear()
	_drop_waiting()
	_calm_since = -1
	if not _active.is_empty():
		if _embers != null:
			_embers.hide()
		_release_crate(_active["find"])
		_active = {}
		audio.stop(String(EventKinds.reward_row("ceremony")["sound"]))
	view.set_ceremony({})
	_release_slot()
	view.card = {}
	if new_run:
		_armed.clear()
		_paid.clear()
		return
	var held: Array = ctx.run.parts if ctx.run != null else []
	_armed = _armed.filter(func(a: Dictionary): return held.has(a["part"]))
