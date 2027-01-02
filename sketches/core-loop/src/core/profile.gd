extends RefCounted


const SafeStore := preload("res://src/core/safe_store.gd")

const SCHEMA := 4
const CARD_OWED := "card_owed:"
const CARD_SHOWN := "card_shown:"
# A card with words of its own, a record or a chapter, is owed under this and its words.
const WORDS_CARD := "words:"
const MAX_GENERATION := SafeStore.MAX_SAFE_INT
const RUN_TALLY_KEYS := ["stages_cleared", "time", "kills", "deaths", "wardens_seen"]
const RUN_TALLY_PREFIX := "run_tallies."
const RUN_TALLY_BASE := "run_tally_base."
const RUN_TALLY_CLOSED := "run_tally_closed."
const CLOSED_KEEP := 16

const MIGRATIONS := {0: "_migrate_0", 1: "_migrate_1", 2: "_migrate_2", 3: "_migrate_3"}

const V2_FREE_PILOTS := ["runner_gunner", "demolitions_caster"]

const RETIRED_COSMETICS := {"outfit_kest_rigger": "paint_kest_rigger"}

const SHAPE := {
	"pilots": SafeStore.STRINGS,
	"worlds": SafeStore.STRINGS,
	"cosmetics": SafeStore.STRINGS,
	"achievements": SafeStore.NUMBERS,
	"equipped": SafeStore.STRING_MAP,
	"stats": SafeStore.NUMBERS,
	"settled": SafeStore.STRINGS,
	"companion": SafeStore.DICT,
	"seen": SafeStore.STRINGS,
	"options": SafeStore.STRINGS,
	"tunes": SafeStore.STRINGS,
	"radio": SafeStore.DICT,
	"camp": SafeStore.DICT,
	"kits": SafeStore.STRING_MAP,
	"days": SafeStore.DICT,
	"supper_owed": SafeStore.DICT,
	"memory": SafeStore.DICT,
}

const LOCK_WAIT_MS := 250
const LOCK_POLL_MS := 2

var path := ""
var last_error := ""
var can_save := false
var lock_stale_s := 5.0

var _doc := {}
var _refusal := ""
var _on_disk := false
var _loaded_generation := 0
var _backup_path := ""
var _backup_bytes := PackedByteArray()
var _loaded_tally_prefixes := {}
var _pending_tally_settlements := {}
var _pending_shift_stamps := {}
var _last_closed_tally_run := ""
var _lock_depth := 0
var _lock_refused := 0
var _lock_error := OK


func _init(file_path := "user://profile.json") -> void:
	path = file_path
	_refusal = "not saving: %s has not been loaded" % path
	_doc = _defaults()


func load_profile() -> bool:
	_doc = _defaults()
	last_error = ""
	_refusal = ""
	can_save = true
	_on_disk = false
	_loaded_generation = 0
	_backup_path = ""
	_backup_bytes = PackedByteArray()
	_loaded_tally_prefixes = {}
	_pending_tally_settlements = {}
	_pending_shift_stamps = {}
	_last_closed_tally_run = ""
	var read := _read()
	if read["state"] == "missing":
		return true
	if read["state"] == "newer" or read["state"] == "io_error":
		return refuse_saving("%s; playing without saving" % read["why"])
	var unsaved := ""
	if read["state"] != "ok":
		var copy: Dictionary = get_script().new(path + SafeStore.COPY_SUFFIX)._read()
		if copy["state"] != "ok":
			return _reject(read["why"])
		var err := SafeStore.put_back(path, copy["bytes"])
		if err != OK:
			unsaved = "%s and its copy could not be put back (%s); playing without saving" % [read["why"], error_string(err)]
		read = copy
	_doc = read["doc"]
	_on_disk = true
	_loaded_generation = int(_doc["generation"])
	_remember_run_tallies()
	if read["from_version"] < SCHEMA:
		_backup_path = "%s.v%d" % [path, read["from_version"]]
		_backup_bytes = read["bytes"]
	return true if unsaved.is_empty() else refuse_saving(unsaved)


func save() -> bool:
	if not can_save:
		last_error = _refusal
		return false
	var locked := _lock()
	if locked != OK:
		last_error = _lock_message(locked)
		return false
	var saved := _save_locked()
	_unlock()
	return saved


func transact(change: Callable) -> Variant:
	if not can_save or _lock_depth > 0 or _lock_refused > 0:
		return change.call()
	var locked := _lock()
	if locked != OK:
		last_error = _lock_message(locked)
		_take_in_disk(_read())
		_lock_refused += 1
		_lock_error = locked
		var unlocked = change.call()
		_lock_refused -= 1
		return unlocked
	_take_in_disk(_read())
	var result = change.call()
	_unlock()
	return result


func _take_in_disk(read: Dictionary) -> void:
	if not _newer_on_disk(read):
		return
	var disk_doc: Dictionary = read["doc"]
	_discard_compacted_tallies(_doc["stats"], disk_doc["stats"])
	_doc = merge(_doc, disk_doc)
	_reconcile_pending_shift_stamps(_doc, disk_doc, true)
	_on_disk = true
	_loaded_generation = int(disk_doc["generation"])
	_remember_run_tallies()
	for run_id in _pending_tally_settlements.keys():
		if tallies_closed(String(run_id)):
			_pending_tally_settlements.erase(run_id)
	if _backup_path.is_empty() and read["from_version"] < SCHEMA:
		_backup_path = "%s.v%d" % [path, read["from_version"]]
		_backup_bytes = read["bytes"]


func _lock() -> Error:
	if _lock_refused > 0:
		return _lock_error
	if _lock_depth > 0:
		_lock_depth += 1
		return OK
	var dir := path + ".lock"
	var until := _now_ms() + LOCK_WAIT_MS
	while true:
		var err := DirAccess.make_dir_absolute(dir)
		if err == OK:
			_lock_depth = 1
			return OK
		if err != ERR_ALREADY_EXISTS:
			return err
		var made := FileAccess.get_modified_time(dir) if DirAccess.dir_exists_absolute(dir) else 0
		if made > 0 and absf(Time.get_unix_time_from_system() - made) > lock_stale_s and DirAccess.remove_absolute(dir) == OK:
			continue
		if _now_ms() >= until:
			return ERR_BUSY
		_rest()
	return ERR_BUSY


# quirk: on a computer with more work than cores a rest takes many times its length, so the wait counts by the clock.
func _rest() -> void:
	OS.delay_msec(LOCK_POLL_MS)


func _now_ms() -> int:
	return Time.get_ticks_msec()


func _lock_message(err: Error) -> String:
	if err == ERR_BUSY:
		return "not saving: another game is saving %s" % path
	return "not saving: could not take the save lock %s.lock: %s" % [path, error_string(err)]


func _unlock() -> void:
	_lock_depth -= 1
	if _lock_depth == 0:
		DirAccess.remove_absolute(path + ".lock")


func _newer_on_disk(read: Dictionary) -> bool:
	return read["state"] == "ok" and (not _on_disk or int(read["doc"]["generation"]) != _loaded_generation)


func _save_locked() -> bool:
	var read := _read()
	var next := _doc.duplicate(true)
	var backup_path := _backup_path
	var backup_bytes := _backup_bytes
	if read["state"] == "newer":
		return refuse_saving("%s was replaced by a newer build since it was loaded" % path)
	if read["state"] == "io_error":
		last_error = "not saving: %s" % read["why"]
		return false
	if read["state"] != "missing" and read["state"] != "ok":
		return refuse_saving("%s changed since it was loaded and cannot be read (%s)" % [path, read["why"]])
	if _newer_on_disk(read):
		_discard_compacted_tallies(next["stats"], read["doc"]["stats"])
		next = merge(next, read["doc"])
		_reconcile_pending_shift_stamps(next, read["doc"], false)
		if backup_path.is_empty() and read["from_version"] < SCHEMA:
			backup_path = "%s.v%d" % [path, read["from_version"]]
			backup_bytes = read["bytes"]
	if int(next["generation"]) >= MAX_GENERATION:
		return refuse_saving("%s generation reached its limit" % path)
	if not backup_path.is_empty():
		var kept := SafeStore.keep_backup(backup_path, backup_bytes)
		if kept != OK:
			last_error = "could not keep the old save as %s: %s" % [backup_path, error_string(kept)]
			return false
		_backup_path = ""
		_backup_bytes = PackedByteArray()
	_compact_run_tallies(next["stats"])
	_trim_closed_tallies(next["stats"])
	next["generation"] = int(next["generation"]) + 1
	var err := SafeStore.write_kept(path, JSON.stringify(next, "  ", true, true))
	if err != OK:
		last_error = "could not write %s: %s" % [path, error_string(err)]
		return false
	_doc = next
	_on_disk = true
	_loaded_generation = int(next["generation"])
	_remember_run_tallies()
	if not _pending_tally_settlements.is_empty():
		_last_closed_tally_run = _pending_tally_settlements.keys().back()
		_pending_tally_settlements.clear()
	_pending_shift_stamps.clear()
	last_error = ""
	return true


static func merge(ours: Dictionary, theirs: Dictionary) -> Dictionary:
	var out := ours.duplicate(true)
	for key in ["pilots", "worlds", "cosmetics", "settled", "seen", "options", "tunes"]:
		if not out.has(key):
			out[key] = []
		for id in theirs.get(key, []):
			if not out[key].has(id):
				out[key].append(id)
	if bool(theirs.get("rewards_settled", false)):
		out["rewards_settled"] = true
	assert(not bool(ours.get("rewards_settled", false)) or bool(out.get("rewards_settled", false)), "rewards_settled must not regress")
	var mine: Dictionary = out.get("companion", {})
	var other: Dictionary = theirs.get("companion", {})
	if mine.is_empty():
		out["companion"] = other.duplicate(true)
	elif not other.is_empty():
		var owned: Array = mine.get("owned", []).duplicate()
		for id in other.get("owned", []):
			if not owned.has(id):
				owned.append(id)
		mine["owned"] = owned
		if mine.get("sockets", []).is_empty() and not other.get("sockets", []).is_empty():
			mine["sockets"] = other["sockets"].duplicate()
		out["companion"] = mine
	out["camp"] = _merge_camp(out.get("camp", {}), theirs.get("camp", {}))
	out["memory"] = _merge_memory(out.get("memory", {}), theirs.get("memory", {}))
	var times: Dictionary = theirs.get("achievements", {})
	for id in times:
		if not out["achievements"].has(id) or times[id] < out["achievements"][id]:
			out["achievements"][id] = times[id]
	var stats: Dictionary = theirs.get("stats", {})
	for stat_name in stats:
		if not out["stats"].has(stat_name) or stats[stat_name] > out["stats"][stat_name]:
			out["stats"][stat_name] = stats[stat_name]
	# A second writer can record its first kill after the run has already closed.
	for stat_name in out["stats"].keys():
		if String(stat_name).begins_with(RUN_TALLY_CLOSED):
			var prefix := RUN_TALLY_PREFIX + String(stat_name).trim_prefix(RUN_TALLY_CLOSED) + "."
			for key in RUN_TALLY_KEYS:
				out["stats"].erase(prefix + key)
	for key in RUN_TALLY_KEYS:
		if out["stats"].has(RUN_TALLY_BASE + key):
			out["stats"][key] = float(out["stats"][RUN_TALLY_BASE + key]) + _run_contributions(out["stats"], key)
	var worn: Dictionary = theirs.get("equipped", {})
	for slot in worn:
		if not out["equipped"].has(slot):
			out["equipped"][slot] = worn[slot]
	var kits: Dictionary = out.get("kits", {})
	kits.merge(theirs.get("kits", {}))
	out["kits"] = kits
	var days: Dictionary = theirs.get("days", {})
	var their_mornings = days.get("mornings", 0)
	var our_mornings = out.get("days", {}).get("mornings", 0)
	if SafeStore.is_count(their_mornings) and (not SafeStore.is_count(our_mornings) or int(their_mornings) > int(our_mornings)):
		out["days"] = days.duplicate(true)
	for key in theirs:
		if not out.has(key):
			out[key] = theirs[key]
	var ours_gen: Variant = ours.get("generation", 0)
	var theirs_gen: Variant = theirs.get("generation", 0)
	out["generation"] = maxi(
		int(ours_gen) if SafeStore.is_count(ours_gen) else 0,
		int(theirs_gen) if SafeStore.is_count(theirs_gen) else 0
	)
	return out


# The writer that has met more runs knows the last one; every line keeps its latest hearing.
static func _merge_memory(mine: Dictionary, other: Dictionary) -> Dictionary:
	var newer: bool = int(other.get("runs", 0)) > int(mine.get("runs", 0))
	var out: Dictionary = (other if newer else mine).duplicate(true)
	var older: Dictionary = mine if newer else other
	var heard: Dictionary = out.get("heard", {})
	for id in older.get("heard", {}):
		heard[id] = maxi(int(heard.get(id, 0)), int(older.heard[id]))
	if not heard.is_empty():
		out["heard"] = heard
	return out


static func _merge_camp(mine: Dictionary, other: Dictionary) -> Dictionary:
	var out := mine.duplicate(true)
	if other.has("skee_best") and (not out.has("skee_best") or int(other["skee_best"]) > int(out["skee_best"])):
		out["skee_best"] = other["skee_best"]
	var theirs_trial: Variant = other.get("trial")
	if theirs_trial is Dictionary and theirs_trial.has("best_ms"):
		var ours_trial: Variant = out.get("trial")
		if not (ours_trial is Dictionary) or not ours_trial.has("best_ms") or int(theirs_trial["best_ms"]) < int(ours_trial["best_ms"]):
			out["trial"] = (theirs_trial as Dictionary).duplicate(true)
	var theirs_ring: Variant = other.get("ring")
	if theirs_ring is Dictionary:
		var ours_ring: Dictionary = (out["ring"] as Dictionary).duplicate() if out.get("ring") is Dictionary else {}
		for pilot in theirs_ring:
			if _whole(theirs_ring[pilot]) and int(theirs_ring[pilot]) > int(ours_ring.get(pilot, 0)):
				ours_ring[pilot] = theirs_ring[pilot]
		out["ring"] = ours_ring
	if other.get("wishes") is Dictionary:
		out["wishes"] = _merge_wishes(out.get("wishes"), other["wishes"])
	if out.get("trail") is Dictionary and other.get("trail") is Dictionary:
		out["trail"] = _merge_trail(out["trail"], other["trail"])
	for key in other:
		if not out.has(key):
			out[key] = other[key]
	return out


# The better ride of each park (trail.gd).
static func _merge_trail(mine: Dictionary, other: Dictionary) -> Dictionary:
	var out := mine.duplicate(true)
	var score := func(row: Variant) -> float:
		var ride: Dictionary = row if row is Dictionary else {}
		return str(ride.get("rank", -1)).to_float() + str(ride.get("far", 0)).to_float()
	for park: String in other:
		if score.call(other[park]) > score.call(out.get(park)):
			out[park] = other[park]
	return out


# What is home in either copy is home (camp_wishes.gd).
static func _merge_wishes(mine: Variant, other: Dictionary) -> Dictionary:
	var out: Dictionary = (mine as Dictionary).duplicate(true) if mine is Dictionary else {}
	for id in other:
		var theirs: Variant = other[id]
		if theirs is Dictionary and (not out.get(id) is Dictionary or (str(theirs.get("state")) == "home" and str(out[id].get("state")) != "home")):
			out[id] = theirs.duplicate(true)
	return out


func generation() -> int:
	return int(_doc["generation"])


func has_pilot(id: String) -> bool:
	return _doc["pilots"].has(id)


# In the order they came.
func pilot_ids() -> Array:
	return _doc["pilots"].duplicate()


func unlock_pilot(id: String) -> void:
	_add(_doc["pilots"], id)


func has_world(id: String) -> bool:
	return _doc["worlds"].has(id)


func unlock_world(id: String) -> void:
	_add(_doc["worlds"], id)


func has_cosmetic(id: String) -> bool:
	return _doc["cosmetics"].has(id)


func unlock_cosmetic(id: String) -> void:
	_add(_doc["cosmetics"], id)


func earned(id: String) -> bool:
	return _doc["achievements"].has(id)


func earned_at(id: String) -> int:
	return int(_doc["achievements"].get(id, 0))


func earn(id: String, at: float) -> bool:
	if earned(id):
		return false
	_doc["achievements"][id] = int(floorf(at))
	return true


func equipped(pilot: String, slot: String) -> String:
	return String(_doc["equipped"].get("%s/%s" % [pilot, slot], ""))


func equip(pilot: String, slot: String, cosmetic_id: String) -> void:
	_doc["equipped"]["%s/%s" % [pilot, slot]] = cosmetic_id


func stat(stat_name: String) -> float:
	return float(_doc["stats"].get(stat_name, 0.0))


func add_stat(stat_name: String, amount := 1.0) -> void:
	_doc["stats"][stat_name] = stat(stat_name) + amount


func set_stat(stat_name: String, value: float) -> void:
	_doc["stats"][stat_name] = value


func record_run_tallies(run_id: String, totals: Dictionary) -> bool:
	if run_id.is_empty() or totals.size() != RUN_TALLY_KEYS.size():
		return false
	if run_id == _last_closed_tally_run or _pending_tally_settlements.has(run_id) or tallies_closed(run_id):
		return false
	var prefix := RUN_TALLY_PREFIX + run_id + "."
	for key in RUN_TALLY_KEYS:
		var value = totals.get(key)
		if not (value is int or value is float) or not is_finite(value) or value < 0.0:
			return false
		if key != "time" and value != floorf(value):
			return false
		if value < stat(prefix + key) or not is_finite(stat(key) + value - stat(prefix + key)):
			return false
	var changed := false
	for key in RUN_TALLY_KEYS:
		changed = changed or float(totals[key]) > stat(prefix + key)
	if not changed:
		return false
	for key in RUN_TALLY_KEYS:
		if not _doc["stats"].has(RUN_TALLY_BASE + key):
			set_stat(RUN_TALLY_BASE + key, stat(key) - _run_contributions(_doc["stats"], key))
		var value := float(totals[key])
		var delta := value - stat(prefix + key)
		if delta > 0.0:
			add_stat(key, delta)
			set_stat(prefix + key, value)
	return changed


func settle_run_tallies(run_id: String) -> bool:
	if run_id.is_empty() or run_id == _last_closed_tally_run or _pending_tally_settlements.has(run_id) or tallies_closed(run_id):
		return false
	_pending_tally_settlements[run_id] = true
	return true


func settle_previous_run_tallies() -> bool:
	var run_ids: Array[String] = []
	for stat_name in _doc["stats"]:
		var key := String(stat_name)
		if key.begins_with(RUN_TALLY_PREFIX):
			var run_id := key.substr(RUN_TALLY_PREFIX.length(), key.rfind(".") - RUN_TALLY_PREFIX.length())
			if not run_ids.has(run_id):
				run_ids.append(run_id)
	run_ids.sort()
	var changed := false
	for run_id in run_ids:
		changed = settle_run_tallies(run_id) or changed
	return changed


func _remember_run_tallies() -> void:
	_loaded_tally_prefixes = {}
	for stat_name in _doc["stats"]:
		if String(stat_name).begins_with(RUN_TALLY_PREFIX):
			_loaded_tally_prefixes[String(stat_name).substr(0, String(stat_name).rfind(".") + 1)] = true


func _discard_compacted_tallies(stats: Dictionary, saved: Dictionary) -> void:
	for prefix in _loaded_tally_prefixes:
		var still_open := false
		for key in RUN_TALLY_KEYS:
			still_open = still_open or saved.has(prefix + key)
		if not still_open:
			for key in RUN_TALLY_KEYS:
				stats.erase(prefix + key)


func _compact_run_tallies(stats: Dictionary) -> void:
	if _pending_tally_settlements.is_empty():
		return
	var order := 0.0
	for stat_name in stats:
		if String(stat_name).begins_with(RUN_TALLY_CLOSED):
			order = maxf(order, float(stats[stat_name]))
	for run_id in _pending_tally_settlements:
		if stats.has(RUN_TALLY_CLOSED + run_id):
			continue
		order += 1.0
		stats[RUN_TALLY_CLOSED + run_id] = order
		var prefix: String = RUN_TALLY_PREFIX + run_id + "."
		for key in RUN_TALLY_KEYS:
			var base: String = RUN_TALLY_BASE + key
			if not stats.has(base):
				stats[base] = float(stats.get(key, 0.0)) - _run_contributions(stats, key)
			stats[base] += float(stats.get(prefix + key, 0.0))
			stats.erase(prefix + key)
	for key in RUN_TALLY_KEYS:
		if stats.has(RUN_TALLY_BASE + key):
			stats[key] = float(stats[RUN_TALLY_BASE + key]) + _run_contributions(stats, key)
	_trim_closed_tallies(stats)


static func _trim_closed_tallies(stats: Dictionary) -> void:
	var closed := stats.keys().filter(func(k): return String(k).begins_with(RUN_TALLY_CLOSED))
	if closed.size() <= CLOSED_KEEP:
		return
	closed.sort_custom(func(a, b):
		var oa := float(stats[a])
		var ob := float(stats[b])
		return oa > ob if oa != ob else String(a) > String(b))
	for stale in closed.slice(CLOSED_KEEP):
		stats.erase(stale)


func tallies_closed(run_id: String) -> bool:
	return _doc["stats"].has(RUN_TALLY_CLOSED + run_id)


static func _run_contributions(stats: Dictionary, key: String) -> float:
	var total := 0.0
	for stat_name in stats:
		if String(stat_name).begins_with(RUN_TALLY_PREFIX) and String(stat_name).ends_with("." + key):
			total += float(stats[stat_name])
	return total


func run_tallies(run_id: String) -> Dictionary:
	var totals := {}
	for key in RUN_TALLY_KEYS:
		totals[key] = stat(RUN_TALLY_PREFIX + run_id + "." + key)
	return totals


# What the supper of a won run still has to show; empty when none is owed (src/core/flow.gd).
func supper_owed() -> Dictionary:
	return _doc["supper_owed"].duplicate(true)


func set_supper_owed(owed: Dictionary) -> void:
	_doc["supper_owed"] = owed.duplicate(true)


func last_pilot() -> String:
	return String(_doc["last_pilot"])


func set_last_pilot(id: String) -> void:
	_doc["last_pilot"] = id


# The first kit pick a pilot last rolled with. A run started without the pilot page takes it again.
func kept_kit(pilot: String) -> String:
	return String(_doc["kits"].get(pilot, ""))


func keep_kit(pilot: String, node_id: String) -> void:
	_doc["kits"][pilot] = node_id


# Read it through core/last_day.gd.
func days() -> Dictionary:
	return _doc["days"].duplicate(true)


func set_days(doc: Dictionary) -> void:
	_doc["days"] = doc.duplicate(true)


func companion() -> Dictionary:
	return _doc["companion"].duplicate(true)


func set_companion(doc: Dictionary) -> void:
	_doc["companion"] = doc.duplicate(true)


func is_settled(id: String) -> bool:
	return _doc["settled"].has(id)


func settle(id: String) -> bool:
	if is_settled(id):
		return false
	_doc["settled"].append(id)
	return true


func settled_ids() -> Array:
	return _doc["settled"].duplicate()


func record_shift_stamp(receipt: String, stat_name: String) -> bool:
	if not receipt.is_empty() and not settle(receipt):
		return false
	if not stat_name.is_empty():
		add_stat(stat_name, 1.0)
		if can_save and not receipt.is_empty():
			_pending_shift_stamps[receipt] = stat_name
	return true


func _reconcile_pending_shift_stamps(target: Dictionary, disk_doc: Dictionary, prune: bool) -> void:
	if _pending_shift_stamps.is_empty():
		return
	var disk_settled: Array = disk_doc.get("settled", [])
	var disk_stats: Dictionary = disk_doc.get("stats", {})
	var unseen := {}
	for receipt in _pending_shift_stamps.keys():
		if disk_settled.has(receipt):
			if prune:
				_pending_shift_stamps.erase(receipt)
			continue
		var stat_name := String(_pending_shift_stamps[receipt])
		unseen[stat_name] = int(unseen.get(stat_name, 0)) + 1
	for stat_name in unseen:
		var merged_val := float(target["stats"].get(stat_name, 0.0))
		var disk_val := float(disk_stats.get(stat_name, 0.0))
		target["stats"][stat_name] = maxf(merged_val, disk_val + float(unseen[stat_name]))


func is_seen(id: String) -> bool:
	return _doc["seen"].has(id)


func mark_seen(id: String) -> bool:
	if is_seen(id):
		return false
	_doc["seen"].append(id)
	return true


func seen_ids() -> Array:
	return _doc["seen"].duplicate()


# An unlock card the player has not had yet is two marks in the seen list, under names no other
# reader of that list asks for: owed when it is earned, shown once it has had its time. A save
# without them owes nothing.
func owe_card(id: String) -> void:
	mark_seen(CARD_OWED + id)


func card_shown(id: String) -> bool:
	return mark_seen(CARD_SHOWN + id)


# The unlocks whose card is still owed, by their ids.
func owed_cards() -> Array[String]:
	return _owed().filter(func(id: String) -> bool: return not id.begins_with(WORDS_CARD))


func owed_word_cards() -> Array[String]:
	return _owed().filter(func(id: String) -> bool: return id.begins_with(WORDS_CARD))


func _owed() -> Array[String]:
	var out: Array[String] = []
	for mark in _doc["seen"]:
		var id := String(mark).trim_prefix(CARD_OWED)
		if id != mark and not is_seen(CARD_SHOWN + id):
			out.append(id)
	return out


func has_option(id: String) -> bool:
	return _doc["options"].has(id)


func open_option(id: String) -> bool:
	if has_option(id):
		return false
	_doc["options"].append(id)
	return true


func option_ids() -> Array:
	return _doc["options"].duplicate()


func has_tune(id: String) -> bool:
	return _doc["tunes"].has(id)


func hear_tune(id: String) -> bool:
	if has_tune(id):
		return false
	_doc["tunes"].append(id)
	return true


func tune_ids() -> Array:
	return _doc["tunes"].duplicate()


func radio() -> Dictionary:
	return _doc["radio"].duplicate(true)


func set_radio(doc: Dictionary) -> void:
	_doc["radio"] = doc.duplicate(true)


# What the lines remember from run to run (line_memory.gd).
func memory() -> Dictionary:
	return _doc["memory"].duplicate(true)


func set_memory(doc: Dictionary) -> void:
	_doc["memory"] = doc.duplicate(true)


func camp() -> Dictionary:
	return _doc["camp"].duplicate(true)


func set_camp(doc: Dictionary) -> void:
	_doc["camp"] = doc.duplicate(true)


func camp_get(key: String, fallback: Variant = null) -> Variant:
	var got = _doc["camp"].get(key, fallback)
	if got is Dictionary or got is Array:
		return got.duplicate(true)
	return got


func camp_set(key: String, value: Variant) -> void:
	_doc["camp"][key] = value.duplicate(true) if (value is Dictionary or value is Array) else value


func rewards_settled() -> bool:
	return bool(_doc["rewards_settled"])


func mark_rewards_settled() -> bool:
	if rewards_settled():
		return false
	_doc["rewards_settled"] = true
	return true


func _add(list: Array, id: String) -> void:
	if not list.has(id):
		list.append(id)


func refuse_saving(why: String) -> bool:
	can_save = false
	_refusal = "not saving: %s" % why
	last_error = why
	return false


func _reject(why: String) -> bool:
	var kept := SafeStore.quarantine(path)
	if kept.is_empty():
		return refuse_saving("%s and could not be moved aside; not saving this session" % why)
	last_error = "%s; kept as %s" % [why, kept]
	return false


func _read() -> Dictionary:
	var raw := SafeStore.read_json(path)
	var raw_state: String = raw["state"]
	if raw_state == "missing":
		return {"state": "missing"}
	if raw_state == "io_error":
		return {"state": "io_error", "error": raw["error"], "why": "could not read %s: %s" % [path, error_string(int(raw["error"]))]}
	if raw_state != "ok":
		return {"state": "unreadable", "why": "unreadable %s" % path}
	var bytes: PackedByteArray = raw["bytes"]
	var parsed: Dictionary = raw["doc"]
	var version := 0
	if parsed.has("schema"):
		if not SafeStore.is_count(parsed["schema"]):
			return {"state": "bad_schema", "why": "%s has schema %s" % [path, str(parsed["schema"])]}
		version = int(parsed["schema"])
	if version > SCHEMA:
		return {"state": "newer", "why": "%s is schema %d, written by a newer build; this build reads up to %d" % [path, version, SCHEMA]}
	var from_version := version
	while version < SCHEMA:
		parsed = call(MIGRATIONS[version], parsed)
		version += 1
	if not _shape_ok(parsed):
		return {"state": "wrong_type", "why": "%s has fields of the wrong type" % path}
	var doc := _defaults()
	for key in parsed:
		doc[key] = parsed[key]
	doc["schema"] = SCHEMA
	doc["generation"] = int(doc["generation"])
	var earned: Dictionary = doc["achievements"]
	for id in earned:
		earned[id] = int(floorf(earned[id]))
	if earned.has("ach_patch_trail"):
		var at: int = earned["ach_patch_trail"]
		earned["patch_spliced"] = mini(at, earned.get("patch_spliced", at))
		earned.erase("ach_patch_trail")
	_retire_cosmetics(doc)
	_sanitize_records(doc)
	return {"state": "ok", "doc": doc, "from_version": from_version, "bytes": bytes}


static func _sanitize_records(doc: Dictionary) -> void:
	var camp: Dictionary = doc["camp"]
	if camp.has("skee_best") and not _whole(camp["skee_best"]):
		push_warning("profile: camp skee_best %s is not a number; dropped" % str(camp["skee_best"]))
		camp.erase("skee_best")
	if camp.has("ring"):
		var ring = camp["ring"]
		if not (ring is Dictionary) or not (ring as Dictionary).values().all(func(v): return _whole(v)):
			push_warning("profile: camp ring is malformed; dropped")
			camp.erase("ring")
	if camp.has("trial"):
		var trial = camp["trial"]
		if not (trial is Dictionary) or not _whole(trial.get("best_ms")):
			push_warning("profile: camp trial is malformed; dropped")
			camp.erase("trial")
		elif trial.has("ghost") and not (trial["ghost"] is Dictionary):
			trial.erase("ghost")


static func _whole(value) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _retire_cosmetics(doc: Dictionary) -> void:
	for old in RETIRED_COSMETICS:
		if not doc["cosmetics"].has(old):
			continue
		doc["cosmetics"].erase(old)
		doc["seen"].erase(old)
		if not doc["cosmetics"].has(RETIRED_COSMETICS[old]):
			doc["cosmetics"].append(RETIRED_COSMETICS[old])
		for slot in doc["equipped"]:
			if doc["equipped"][slot] == old:
				doc["equipped"][slot] = ""


func _shape_ok(doc: Dictionary) -> bool:
	if not SafeStore.shape_ok(doc, SHAPE):
		return false
	if doc.has("last_pilot") and typeof(doc["last_pilot"]) != TYPE_STRING:
		return false
	if doc.has("generation") and not SafeStore.is_count(doc["generation"]):
		return false
	if doc.has("rewards_settled") and typeof(doc["rewards_settled"]) != TYPE_BOOL:
		return false
	return true


func _defaults() -> Dictionary:
	return {
		"schema": SCHEMA,
		"generation": 0,
		"pilots": [],
		"worlds": [],
		"achievements": {},
		"cosmetics": [],
		"equipped": {},
		"stats": {},
		"last_pilot": "",
		"kits": {},
		"days": {},
		"settled": [],
		"companion": {},
		"rewards_settled": false,
		"seen": [],
		"options": [],
		"tunes": [],
		"radio": {},
		"camp": {},
		"supper_owed": {},
		"memory": {},
	}


func _migrate_0(doc: Dictionary) -> Dictionary:
	var out := _defaults()
	for key in doc:
		out[key] = doc[key]
	out["schema"] = 1
	return out


func _migrate_1(doc: Dictionary) -> Dictionary:
	var out := _defaults()
	for key in doc:
		out[key] = doc[key]
	out["schema"] = 2
	return out


func _migrate_2(doc: Dictionary) -> Dictionary:
	var out := _defaults()
	for key in doc:
		out[key] = doc[key]
	if out["pilots"] is Array:
		var pilots: Array = (out["pilots"] as Array).duplicate()
		for id in V2_FREE_PILOTS:
			if not pilots.has(id):
				pilots.append(id)
		out["pilots"] = pilots
	out["schema"] = 3
	return out


func _migrate_3(doc: Dictionary) -> Dictionary:
	var out := _defaults()
	for key in doc:
		out[key] = doc[key]
	if out["seen"] is Array and out["cosmetics"] is Array:
		var seen: Array = (out["seen"] as Array).duplicate()
		for id in out["cosmetics"]:
			if id is String and not seen.has(id):
				seen.append(id)
		out["seen"] = seen
	out["schema"] = 4
	return out
