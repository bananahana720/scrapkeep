extends Node


const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const FieldTools := preload("res://src/core/field_tools.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Secrets := preload("res://src/core/secrets.gd")
const ShiftBoard := preload("res://src/core/shift_board.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")

signal work_order_changed(order_id: String, phase: String, summary: Dictionary)
signal story_chapter_punched(cast_id: String, chapter: int, chapter_id: String)

const STAT_PREFIX := "ach."
const SHIFT_RECEIPT := "shift_paid:"
const SAVE_POINTS := ["player_died", "run_ended"]
const LEDGER_WORLDS := 3
const LEDGER_FOUND := "ledger.found.%d"
const LEDGER_RETURNED := "ledger.returned.%d"
const LEDGER_FACT := "ledger_returned"
const SAVE_IDLE_S := 1.5
const SAVE_RETRY_MAX_S := 30.0

var rows: Dictionary = Achievements.ROWS

var warnings := 0
var board_line := ""

var _events
var _run
var _profile
var _now := Callable()
var _world := 0
var _won := false
var _rows_on := {}
var _active_rows := {}
var _codex
var _board_before: Array = []
var _camp_story := {}
var _wo_tracker := {}
var _story_chapter_hook := Callable()
var _killed_by_kind := {}
var _killed_any: Array = []
var _pending_profile_save := false
var _pending_save_idle := 0.0
var _pending_save_wait := 0.0


func take_camp_story() -> Dictionary:
	var story := _camp_story
	_camp_story = {}
	return story


func set_story_chapter_hook(resolver: Callable) -> void:
	_story_chapter_hook = resolver


func setup(events, run, profile, now := Callable(), codex = null) -> void:
	_events = events
	_run = run
	_profile = profile
	_codex = codex
	_now = now if now.is_valid() else Callable(Time, "get_unix_time_from_system")
	_board_before = ShiftBoard.stamped_ids(profile)
	_wo_tracker = {}
	_set_pending_save(false)
	_active_rows = Achievements.all_rows() if rows == Achievements.ROWS else rows
	_rows_on.clear()
	_killed_by_kind.clear()
	_killed_any.clear()
	for id in _active_rows:
		var row: Dictionary = _active_rows[id]
		var on := String(row.get("on", ""))
		if not _rows_on.has(on):
			_rows_on[on] = []
		_rows_on[on].append(id)
		if on == "enemy_killed":
			var where_d: Dictionary = row.get("where", {})
			if where_d.has("kind"):
				var wk := String(where_d["kind"])
				if not _killed_by_kind.has(wk):
					_killed_by_kind[wk] = []
				(_killed_by_kind[wk] as Array).append(id)
			else:
				_killed_any.append(id)
	var wanted := {"world_entered": true, "run_started": true, "stage_cleared": true, "boss_defeated": true, "trade_taken": true}
	for on in _rows_on:
		wanted[on] = true
	for on in WorkOrders.all_signals():
		wanted[on] = true
	for on in SAVE_POINTS:
		wanted[on] = true
	var arg_names := {}
	for info in events.get_signal_list():
		var names: Array = []
		for arg in info["args"]:
			names.append(arg["name"])
		arg_names[info["name"]] = names
	for signal_name in wanted:
		if arg_names.has(signal_name):
			_connect(signal_name, arg_names[signal_name])
	if arg_names.has("field_tool") and not events.field_tool.is_connected(_on_field_tool):
		events.field_tool.connect(_on_field_tool)
	backfill_rewards()
	backfill_discoveries()
	backfill_secrets()
	var opened := _profile != null and not MetaOptions.open_earned(_profile).is_empty()
	if open_met_pilots() > 0 or opened:
		_save_now_or_defer("progress: earned unlocks opened but not saved")


func backfill_rewards() -> int:
	if _profile == null:
		return 0
	var active: Dictionary = _active_rows if not _active_rows.is_empty() else (Achievements.all_rows() if rows == Achievements.ROWS else rows)
	var owed: Array = []
	for id in active:
		if not _profile.earned(id):
			continue
		var reward: Dictionary = active[id].get("reward", {})
		for kind in reward:
			if _paid_in_memory(id, String(kind), String(reward[kind])):
				_grant_reward_now(id, String(kind), String(reward[kind]))
			else:
				owed.append([id, String(kind), String(reward[kind])])
	if owed.is_empty():
		return 0
	return int(_transact(_backfill_now.bind(owed)))


func _backfill_now(owed: Array) -> int:
	var granted := 0
	for row in owed:
		if _grant_reward(row[0], row[1], row[2]):
			granted += 1
	return granted


func _grant_reward(id: String, kind: String, target: String) -> bool:
	if _paid_in_memory(id, kind, target):
		return _grant_reward_now(id, kind, target)
	return bool(_transact(_grant_reward_now.bind(id, kind, target)))


func _paid_in_memory(id: String, kind: String, target: String) -> bool:
	var legacy := "reward:%s:%s" % [id, kind]
	return _is_settled("%s:%s" % [legacy, target]) or (_profile.is_settled(legacy) and not _has_targeted(legacy))


func _grant_reward_now(id: String, kind: String, target: String, save := true) -> bool:
	var legacy := "reward:%s:%s" % [id, kind]
	var key := "%s:%s" % [legacy, target]
	if _profile.is_settled(legacy) and not _has_targeted(legacy):
		settle(key, false)
		return false
	if _is_settled(key):
		return false
	settle(legacy, false)
	return grant_once(key, kind, target, save)


func _is_settled(id: String) -> bool:
	return (_profile != null and _profile.is_settled(id)) or (_run != null and _run.settled.has(id))


func _has_targeted(legacy: String) -> bool:
	var prefix := legacy + ":"
	var ids: Array = _profile.settled_ids() if _profile != null else []
	if _run != null:
		ids = ids + Array(_run.settled)
	for settled_id in ids:
		if String(settled_id).begins_with(prefix):
			return true
	return false


func backfill_discoveries() -> int:
	if _profile == null or _codex == null or not _codex.has_method("known"):
		return 0
	var earned := 0
	for id in rows:
		var row: Dictionary = rows[id]
		if row.get("on", "") != "synergy_discovered" or _profile.earned(id):
			continue
		var where: Dictionary = row.get("where", {})
		if not where.has("synergy_id") or not _codex.known(String(where["synergy_id"])):
			continue
		if _profile.stat(STAT_PREFIX + id) < float(row.get("count", 1)):
			_profile.set_stat(STAT_PREFIX + id, float(row.get("count", 1)))
		_earn(id, row)
		earned += 1
	return earned


func backfill_secrets() -> int:
	if _profile == null or not _profile.earned(Secrets.UNLOCK):
		return 0
	var earned := 0
	for pilot in Secrets.PAINT_ROWS:
		var id: String = Secrets.PAINT_ROWS[pilot]
		if not rows.has(id) or _profile.earned(id):
			continue
		_profile.set_stat(STAT_PREFIX + id, maxf(_profile.stat(STAT_PREFIX + id), float(rows[id].get("count", 1))))
		_earn(id, rows[id])
		earned += 1
	return earned


func count_of(id: String) -> float:
	return _profile.stat(STAT_PREFIX + id) if _profile != null else 0.0


# The worlds whose last guardian this profile has beaten at least once. Saves from before the ledger show it by
# what they earned there, or by having come to the world behind it.
static func worlds_beaten(profile) -> Array[int]:
	const SHOWN := {1: ["ach_d7_mushroom"], 2: ["waking_stilled", "highdraft_reached"], 3: ["mind_quieted"]}
	var out: Array[int] = []
	for world: int in SHOWN:
		if profile.is_settled(LEDGER_FOUND % world) or SHOWN[world].any(func(id: String) -> bool: return profile.earned(id)):
			out.append(world)
	return out


# Whether the cage of this quest was opened in any run so far.
static func cage_opened(profile, quest: String) -> bool:
	return profile != null and profile.earned(ClassDef.unlock_row("rescue:" + quest))


# The share of all deeds this profile has done, 0 to 1.
static func deeds_share(profile) -> float:
	var ids := Achievements.ROWS.keys().filter(func(id: String) -> bool: return not Secrets.out_of_reach(id, profile))
	return float(ids.filter(func(id: String) -> bool: return profile.earned(id)).size()) / ids.size()


func settle(id: String, save := true) -> bool:
	var fresh := true
	if _run != null:
		if _run.settled.has(id):
			fresh = false
		else:
			_run.settled.append(id)
	if _profile != null:
		if not _profile.settle(id):
			fresh = false
		var opened := save and not MetaOptions.open_earned(_profile).is_empty()
		if save and (fresh or opened):
			_save_now_or_defer("progress: %s settled but not saved" % id)
	return fresh


func reconcile_settled() -> void:
	if _run == null or _profile == null:
		return
	if _pending_profile_save:
		flush_pending_io()
	for id in _profile.settled_ids():
		if String(id).begins_with(SHIFT_RECEIPT):
			continue
		if not _run.settled.has(id):
			_run.settled.append(id)
	var added := not MetaOptions.open_earned(_profile).is_empty()
	for id in _run.settled:
		var sid := String(id)
		if sid.begins_with("reward:") or sid.begins_with("order:") or sid.begins_with("license:"):
			continue
		if _profile.settle(id):
			added = true
	if added:
		_save_now_or_defer("progress: restored rewards could not be saved")
	if not _is_bot_driven() and "extra" in _run and _run.extra is Dictionary:
		var saved_wo = _run.extra.get(WorkOrders.RUN_KEY)
		if saved_wo is Dictionary and not (saved_wo as Dictionary).is_empty():
			_wo_tracker = saved_wo
		elif not _wo_tracker.is_empty():
			_run.extra[WorkOrders.RUN_KEY] = _wo_tracker
	_reconcile_shift_orders()
	for id: String in _active_rows:
		_earn_along(id)


func _reconcile_shift_orders() -> void:
	if _run == null or _profile == null:
		return
	var run_id := _run_id_of(_run)
	if run_id.is_empty():
		return
	var pinned: Array = _wo_tracker["pinned"] if _wo_tracker.get("pinned") is Array else []
	var done_list: Array = _wo_tracker["completed"] if _wo_tracker.get("completed") is Array else []
	for sid in WorkOrders.SHIFT_ORDERS:
		var order_id := String(sid)
		var settle_key := WorkOrders.SETTLE_ORDER_PREFIX + order_id
		if _profile.is_settled(SHIFT_RECEIPT + order_id + ":" + run_id):
			if not _run.settled.has(settle_key):
				_run.settled.append(settle_key)
			if pinned.has(order_id) and not done_list.has(order_id):
				done_list.append(order_id)
		elif done_list.has(order_id) and not _run.settled.has(settle_key):
			done_list.erase(order_id)
	if not _wo_tracker.is_empty():
		_wo_tracker["completed"] = done_list


func grant_once(id: String, kind: String, target: String, save := true) -> bool:
	if not settle(id, false):
		return false
	match kind:
		"pilot":
			open_met_pilots()
			if ClassDef.by_id(target) == null:
				_profile.unlock_pilot(target)
		"cosmetic":
			_profile.unlock_cosmetic(target)
		"world":
			_profile.unlock_world(target)
		"item":
			pass
	if save:
		_save_now_or_defer("progress: %s granted but not saved" % id)
	return true


func open_met_pilots() -> int:
	if _profile == null:
		return 0
	var earned := Callable(_profile, "earned")
	var opened := 0
	for def in ClassDef.all():
		if not def.starter and not _profile.has_pilot(def.id) and ClassDef.unlock_open(def.unlock, earned):
			_profile.unlock_pilot(def.id)
			opened += 1
	return opened


func leaves_returned() -> int:
	if _profile == null:
		return 0
	var count := 0
	for w in range(1, LEDGER_WORLDS + 1):
		if _profile.is_settled(LEDGER_RETURNED % w):
			count += 1
	return count


func shelf_preview_unlocked() -> bool:
	return _profile.has_option("shelf_preview")


func pinned_maker() -> String:
	return WorkOrders.pinned_action(_profile).get("maker", "")


func has_extra_reroll() -> bool:
	return _profile != null and MetaOptions.run_effects(_profile).has("extra_reroll")


func return_leaves(at: Vector3) -> Array:
	if _profile == null:
		return []
	var returned: Array = []
	for w in range(1, LEDGER_WORLDS + 1):
		if _profile.is_settled(LEDGER_FOUND % w) and not _profile.is_settled(LEDGER_RETURNED % w):
			settle(LEDGER_RETURNED % w, false)
			returned.append(w)
	if returned.is_empty():
		return returned
	_save_now_or_defer("progress: ledger leaves %s returned but not saved" % [returned])
	for w in returned:
		_events.world_fact.emit(LEDGER_FACT, at)
	return returned


func earned_at(id: String) -> int:
	if _profile == null:
		return 0
	return _profile.earned_at(id)


func _connect(signal_name: String, names: Array) -> void:
	var sig: Signal = Signal(_events, signal_name)
	match names.size():
		0:
			sig.connect(func(): _fact(signal_name, names, []))
		1:
			sig.connect(func(a): _fact(signal_name, names, [a]))
		2:
			sig.connect(func(a, b): _fact(signal_name, names, [a, b]))
		3:
			sig.connect(func(a, b, c): _fact(signal_name, names, [a, b, c]))
		4:
			sig.connect(func(a, b, c, d): _fact(signal_name, names, [a, b, c, d]))
		_:
			push_warning("progress: %s has %d arguments; not listened to" % [signal_name, names.size()])


func _world_now() -> int:
	if _world >= 1:
		return _world
	if _run != null and _run.get("world") != null:
		return int(_run.get("world"))
	return 0


func _run_tier_now() -> int:
	if _run == null:
		return 0
	if _run.has_method("selected_run_tier"):
		return int(_run.selected_run_tier())
	if _run.get("run_tier") != null:
		return int(_run.get("run_tier"))
	return 0


func _on_field_tool(id: String, phase: String, _at: Vector3) -> void:
	if phase != "fit" or _is_bot_driven() or not FieldTools.fitted(_run, id):
		return
	if FieldTools.record_recovery(_profile, id) and _profile.can_save:
		_save_earned(id)


func _is_bot_driven() -> bool:
	if _run != null and _run.get("bot_driven") is bool and bool(_run.get("bot_driven")):
		return true
	var parent := get_parent()
	if parent != null and parent.get("bot_driven") is bool:
		return bool(parent.get("bot_driven"))
	return false


func _is_sitting() -> bool:
	var parent := get_parent()
	var t = parent.get("tuning") if parent != null else null
	return t != null and t.has_method("sitting") and bool(t.sitting())


func _fact(signal_name: String, names: Array, values: Array) -> void:
	var fact := {}
	for i in names.size():
		fact[names[i]] = values[i]
	var is_bot := _is_bot_driven()
	var new_wire := ""
	var was_retrying := _in_save_backoff()
	if signal_name == "world_entered":
		_world = int(fact.get("world", 0))
	elif signal_name == "run_started":
		if _pending_profile_save:
			flush_pending_io()
		if _profile != null and not MetaOptions.open_earned(_profile).is_empty():
			_save_now_or_defer("progress: earned options opened but not saved")
		_won = false
		_board_before = ShiftBoard.stamped_ids(_profile)
		board_line = ""
		_camp_story.clear()
		if _run != null:
			for sid in WorkOrders.SHIFT_ORDERS:
				_run.settled.erase(WorkOrders.SETTLE_ORDER_PREFIX + String(sid))
		_wo_tracker = WorkOrders.begin_run(_run, _profile, is_bot, _is_sitting())
	elif signal_name == "run_ended":
		_won = bool(fact.get("won", false))
	elif signal_name == "boss_defeated" and _world_now() >= 1 and _world_now() <= LEDGER_WORLDS:
		settle(LEDGER_FOUND % _world_now())
	elif signal_name == "enemy_killed" and not is_bot:
		var rogue_id := PilotStory.patch_rogue_for_kind(String(fact.get("kind", "")))
		if rogue_id != "":
			PilotStory.note_rogue_beaten(_run, _codex, rogue_id, fact.get("at", Vector3.ZERO))
			if _codex != null and _codex.has_method("mark_known"):
				_codex.mark_known(rogue_id)
			if _events != null and _events.has_signal("world_fact"):
				_events.world_fact.emit("rogue_downed", fact.get("at", Vector3.ZERO))
	elif signal_name == "world_fact":
		var kind := String(fact.get("kind", ""))
		if not is_bot and PilotStory.is_wire(kind):
			if settle(kind, false):
				new_wire = kind
			fact.kind = "patch_wire_found"
	elif signal_name == "trade_taken" and _profile != null and not is_bot:
		var tkind := String(fact.get("kind", ""))
		if tkind == "trade_risk":
			_profile.add_stat("habit.trade_risk", 1.0)
		elif tkind == "trade_safe":
			_profile.add_stat("habit.trade_safe", 1.0)
	if signal_name == "enemy_killed":
		var kkind := String(fact.get("kind", ""))
		for id in _killed_any:
			_evaluate(id, fact)
		if _killed_by_kind.has(kkind):
			for id in (_killed_by_kind[kkind] as Array):
				_evaluate(id, fact)
	else:
		for id in _rows_on.get(signal_name, []):
			_evaluate(id, fact)
	if not _wo_tracker.is_empty() and _profile != null and not is_bot:
		var ctx := {"world": _world_now(), "pilot": _run.class_id() if _run != null else "", "run_tier": _run_tier_now()}
		var done_orders := WorkOrders.eval_fact(_wo_tracker, signal_name, fact, ctx)
		for order_id in done_orders:
			_complete_work_order(order_id)
	if signal_name == "run_ended":
		_record_run_habits()
		WorkOrders.close_run(_run, _profile, _wo_tracker, is_bot, _is_sitting())
		_close_shift()
	if new_wire != "" and _profile.can_save and not _profile.earned("patch_spliced"):
		_save_earned(new_wire)
	if SAVE_POINTS.has(signal_name) or signal_name == "stage_cleared":
		if _pending_profile_save:
			# Flush older work here, but give an award that just failed its full retry delay.
			if was_retrying or not _in_save_backoff():
				flush_pending_io()
		elif signal_name != "stage_cleared" and _profile != null and _profile.can_save:
			_write_profile("progress: could not save at " + signal_name)
	if signal_name == "run_ended":
		_won = false


func _record_run_habits() -> void:
	if _profile == null or _is_bot_driven():
		return
	_profile.add_stat("habit.runs_total", 1.0)
	if _run != null:
		var pilot_id := String(_run.class_id())
		if pilot_id != "":
			_profile.add_stat("habit.pilot_runs." + pilot_id, 1.0)
			if _won and _run_tier_now() >= 1:
				_camp_story.hard_clear = _run_tier_now()
				PilotStory.record_overtime(pilot_id, _camp_story.hard_clear, _profile)
		if _run.has_method("heft_class") and int(_run.call("heft_class")) >= 4:
			_profile.add_stat("habit.runs_heft_high", 1.0)
		var is_cursed := false
		if _run.has_method("cursed"):
			is_cursed = bool(_run.call("cursed"))
		elif _run.get("cursed") is bool:
			is_cursed = _run.get("cursed")
		elif _run.get("extra") is Dictionary and _run.get("extra").get("cursed") is bool:
			is_cursed = _run.get("extra").get("cursed")
		if is_cursed:
			_profile.add_stat("habit.runs_cursed", 1.0)


func _run_id_of(run_obj) -> String:
	if run_obj == null or not ("run_id" in run_obj):
		return ""
	return str(run_obj.run_id)


func _complete_work_order(order_id: String) -> void:
	if _profile == null:
		return
	var result: Variant = _transact(_complete_work_order_now.bind(order_id))
	if result is Dictionary and not (result as Dictionary).is_empty():
		_camp_story.order_done = [order_id]
		if not result.new_license_tiers.is_empty():
			_camp_story.licenses_up = [result.maker]
		work_order_changed.emit(order_id, "completed", result)
		_notify_story_chapters(WorkOrders.SETTLE_ORDER_PREFIX + order_id)


func _complete_work_order_now(order_id: String) -> Dictionary:
	var row := WorkOrders.order(order_id)
	if row.is_empty():
		return {}
	var settle_key := WorkOrders.SETTLE_ORDER_PREFIX + order_id
	var is_shift := String(row.get("track", "")) == "shift"
	var maker := String(row.get("maker", ""))
	var tier_before := WorkOrders.license_tier(maker, _profile)
	if is_shift:
		if _run == null or _run.settled.has(settle_key):
			return {}
		# Continue can restore an entrance written before the profile paid this shift.
		var run_id := _run_id_of(_run)
		var receipt := SHIFT_RECEIPT + order_id + ":" + run_id if not run_id.is_empty() else ""
		var stat_key := WorkOrders.LICENSE_SHIFT_STAT_PREFIX + maker if maker != "" else ""
		if not _profile.record_shift_stamp(receipt, stat_key):
			if not _run.settled.has(settle_key):
				_run.settled.append(settle_key)
			return {}
		_run.settled.append(settle_key)
	else:
		if _is_settled(settle_key):
			return {}
		settle(settle_key, false)
	var pays: Dictionary = row.get("pays", {})
	for kind in pays:
		var target := String(pays[kind])
		match String(kind):
			"option":
				_profile.open_option(target)
			"tune":
				_profile.hear_tune(target)
	var tier_after := WorkOrders.license_tier(maker, _profile)
	var new_tiers: Array[int] = []
	for t in range(maxi(1, tier_before + 1), tier_after + 1):
		var lic_key := "%s%s:%d" % [WorkOrders.SETTLE_LICENSE_PREFIX, maker, t]
		if settle(lic_key, false):
			new_tiers.append(t)
	_save_now_or_defer("progress: work order %s completed but not saved" % order_id)
	return {
		"order_id": order_id,
		"maker": maker,
		"pays": pays.duplicate(true),
		"license_tier": tier_after,
		"new_license_tiers": new_tiers,
	}


func _notify_story_chapters(trigger_id: String) -> void:
	if not _story_chapter_hook.is_valid() or _profile == null:
		return
	var punched: Variant = _story_chapter_hook.call(trigger_id, _profile)
	if punched is Array:
		for item in punched:
			if item is Dictionary:
				if int(item.get("num", 0)) >= 3:
					_camp_story.chapter_punched = item
				story_chapter_punched.emit(String(item.get("cast", "")), int(item.get("num", 0)), String(item.get("id", "")))


func _evaluate(id: String, fact: Dictionary) -> void:
	if _profile.earned(id):
		return
	var row: Dictionary = _active_rows[id]
	var where: Dictionary = row.get("where", {})
	for key in where:
		if not fact.has(key) or fact[key] != where[key]:
			return
	var at_least: Dictionary = row.get("at_least", {})
	for key in at_least:
		var value = fact.get(key)
		if not (value is int or value is float) or float(value) < float(at_least[key]):
			return
	if row.has("pilot") and (_run == null or _run.class_id() != String(row["pilot"])):
		return
	var amount := 1.0
	if row.has("sum"):
		amount = float(fact.get(row["sum"], 0))
	if where.get("kind") == "patch_wire_found":
		var found := 0
		for key in PilotStory.PATCH_TRAIL:
			if PilotStory.is_wire(key) and _profile.is_settled(key):
				found += 1
		_profile.set_stat(STAT_PREFIX + id, float(found))
	else:
		_profile.add_stat(STAT_PREFIX + id, amount)
	if _profile.stat(STAT_PREFIX + id) < float(row.get("count", 1)):
		return
	if row.has("need") and not _need_met(row):
		return
	_earn(id, row)


func _close_shift() -> void:
	if _profile == null:
		return
	var fresh := ShiftBoard.stamped_ids(_profile).any(func(id): return not id in _board_before)
	var kills := int(_run.summary().get("kills", 0)) if _run != null else 0
	var punched := false
	if not fresh and kills >= int(ShiftBoard.TIME_CARD["min_kills"]):
		_profile.add_stat(ShiftBoard.PUNCH_STAT, 1.0)
		punched = true
	board_line = ShiftBoard.run_line(_board_before, _profile, punched)
	_board_before = ShiftBoard.stamped_ids(_profile)


func _need_met(row: Dictionary) -> bool:
	var key: String = row["need"]
	var value
	match key:
		"class":
			value = _run.class_id()
		"won":
			value = _won
		"world":
			value = _world_now()
		"run_tier":
			value = _run_tier_now()
		_:
			value = _run.summary().get(key)
			if value is Array:
				value = value.size()
	if row.has("min") or row.has("max"):
		if not (value is int or value is float or value is bool):
			return false
		var number := float(value)
		if row.has("min") and number < float(row["min"]):
			return false
		if row.has("max") and number > float(row["max"]):
			return false
		return true
	if value is String:
		return value != ""
	if value is bool:
		return value
	return float(value) != 0.0


func _earn(id: String, row: Dictionary) -> void:
	if not bool(_transact(_earn_now.bind(id, row))):
		return
	if id == "patch_spliced":
		_camp_story.patch_wires_all = true
	if not _silent(id):
		_events.achievement_earned.emit(id)
	_notify_story_chapters(id)
	_earn_along(id)


# What comes together with a row that is earned. Asked again when a run goes on: its save may be older than the pair.
func _earn_along(id: String) -> void:
	for other: String in Achievements.with(id):
		var profile: Object = _profile
		if _active_rows.has(other) and profile.call("earned", id) and not profile.call("earned", other):
			var entry: Dictionary = _active_rows[other]
			var held: float = profile.call("stat", STAT_PREFIX + other)
			profile.call("set_stat", STAT_PREFIX + other, maxf(held, float(entry.get("count", 1))))
			_earn(other, _active_rows[other])


func _earn_now(id: String, row: Dictionary) -> bool:
	if not _profile.earn(id, float(_now.call())):
		return false
	# Owed in the same save as the unlock, so closing the game cannot lose the card.
	if not _silent(id):
		_profile.owe_card(id)
	var reward: Dictionary = row.get("reward", {})
	for kind in reward:
		_grant_reward_now(id, String(kind), String(reward[kind]), false)
	open_met_pilots()
	_save_earned(id)
	return true


# A secret paint is found, never announced.
func _silent(id: String) -> bool:
	return Secrets.PAINT_ROWS.values().has(id)


func _save_earned(id: String) -> void:
	_save_now_or_defer("progress: %s earned but not saved" % id, false)


func _transact(change: Callable) -> Variant:
	if _should_defer_save() or _in_save_backoff():
		return change.call()
	return _profile.transact(change)


func _in_save_backoff() -> bool:
	return _pending_save_wait > 0.0 and _profile != null and _profile.can_save


func _should_defer_save() -> bool:
	if not Engine.is_in_physics_frame() or not is_inside_tree():
		return false
	var root_node = get_tree().root if get_tree() != null else null
	return root_node != null and bool(root_node.get_meta("horde_active", false))


func has_pending_io() -> bool:
	return _pending_profile_save and _profile != null and _profile.can_save


func _set_pending_save(pending: bool) -> void:
	_pending_profile_save = pending
	_pending_save_idle = 0.0
	if not pending:
		_pending_save_wait = 0.0
	set_process(pending)


func _save_now_or_defer(warn_prefix: String, require_can_save := true) -> void:
	if _profile == null:
		_set_pending_save(false)
		return
	if _should_defer_save():
		_set_pending_save(_profile.can_save)
	elif _in_save_backoff():
		return
	elif _profile.can_save or not require_can_save:
		_write_profile(warn_prefix)
	elif _pending_profile_save:
		_set_pending_save(false)


func _write_profile(warn_prefix: String) -> void:
	var saved: bool = _profile.save()
	if not saved and _profile.can_save and _pending_save_wait <= 0.0:
		_pending_save_wait = SAVE_IDLE_S
	_set_pending_save(not saved and _profile.can_save)
	if not saved:
		warnings += 1
		push_warning("%s: %s" % [warn_prefix, _profile.last_error])


func flush_pending_io() -> void:
	if not _pending_profile_save:
		return
	if _profile != null and _profile.can_save:
		_write_profile("progress: deferred save failed")
	else:
		_set_pending_save(false)


func _process(delta: float) -> void:
	if not _pending_profile_save or _profile == null or not _profile.can_save:
		_set_pending_save(false)
		return
	var root_node = get_tree().root if is_inside_tree() and get_tree() != null else null
	if root_node != null and bool(root_node.get_meta("horde_active", false)):
		_pending_save_idle = 0.0
		return
	_pending_save_idle += maxf(0.0, delta)
	if _pending_save_idle >= maxf(_pending_save_wait, SAVE_IDLE_S):
		if _pending_save_wait > 0.0:
			_pending_save_wait = minf(_pending_save_wait * 2.0, SAVE_RETRY_MAX_S)
		flush_pending_io()


func _exit_tree() -> void:
	flush_pending_io()
