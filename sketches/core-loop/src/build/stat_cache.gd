extends RefCounted

const BuildSheet := preload("res://src/build/build_sheet.gd")
const Parts := preload("res://src/build/parts.gd")
const PartDef := preload("res://src/build/part_def.gd")
const Synergies := preload("res://src/build/synergies.gd")


signal recomputed(categories: Array)

const CATEGORIES := PartDef.STAT_CATEGORIES
const ROW_FED := ["mods", "patterns", "elements"]

var recomputes := 0
var last_dirty: Array = []
var _sheet: RefCounted
var _live: Array = []
var _live_w52: Array = []
var _held: Array = []
var _tier := -1
var _table = null
var _primed := false


func _init() -> void:
	_sheet = BuildSheet.new()


func sync(held: Array) -> RefCounted:
	var tier := Parts.active_tier()
	if _primed and tier == _tier and is_same(Synergies.table, _table) and held == _held:
		last_dirty = []
		return copy()
	var dirty: Array = []
	if not _primed or tier != _tier or not is_same(Synergies.table, _table):
		dirty = CATEGORIES.duplicate()
	else:
		for category in CATEGORIES:
			if _touching(_held, category) != _touching(held, category):
				dirty.append(category)
	_primed = true
	_tier = tier
	_table = Synergies.table
	var before: Array = _held
	_held = held.duplicate()
	_sheet.parts = held.duplicate()
	last_dirty = []
	if "synergy" in dirty:
		_refold_synergy(held, dirty, before)
	var pending: Array = CATEGORIES.filter(func(category): return category in dirty and not category in last_dirty)
	if not pending.is_empty():
		var counted := BuildSheet.counted_defs(held)
		for category in pending:
			_refold(category, counted)
	recomputes += last_dirty.size()
	if not last_dirty.is_empty():
		recomputed.emit(last_dirty.duplicate())
	return copy()


func copy() -> RefCounted:
	return _sheet.clone()


static func _touching(held: Array, category: String) -> Array:
	var out: Array = []
	for part_id in held:
		var d: Resource = Parts.def(part_id)
		if d != null and category in d.stat_touches:
			out.append(part_id)
	return out


func _refold_synergy(held: Array, dirty: Array, before: Array) -> void:
	var old_rows: Array = _live.duplicate()
	var old_w52: Array = _live_w52.duplicate()
	var old_evolved := _evolved_live(before)
	var counted_makers := Parts.maker_counts(held)
	_live = Synergies.active(counted_makers)
	_live_w52 = Synergies.active_w52(counted_makers)
	_sheet.synergies = _live.duplicate()
	_sheet.w52_synergies = _live_w52.duplicate()
	_sheet.transformers = []
	_sheet.dials = {}
	for row in _rows():
		_sheet.fold_synergy_meta(row)
	last_dirty.append("synergy")
	if old_rows != _live or old_w52 != _live_w52:
		for category in ROW_FED:
			if not category in dirty:
				dirty.append(category)
	var now_evolved := _evolved_live(held)
	for part_id in Synergies.all_evolutions_w52():
		if (part_id in old_evolved) != (part_id in now_evolved) and part_id in held:
			for category in Parts.def(part_id).stat_touches:
				if not category in dirty:
					dirty.append(category)


static func _evolved_live(held: Array) -> Array:
	return Synergies.all_evolutions_w52().keys().filter(func(part_id): return part_id in held and Synergies.evolution_live(part_id, held))


func _rows() -> Array:
	var out: Array = []
	for key in _live:
		out.append(Synergies.row_any(key))
	for key in _live_w52:
		out.append(Synergies.row_any(key))
	return out


func _refold(category: String, counted: Array) -> void:
	last_dirty.append(category)
	match category:
		"mods":
			_sheet.mods = {}
			for d in counted:
				_sheet.fold_mods(d.mods)
			for row in _rows():
				_sheet.fold_mods(row.get("mods", {}))
		"patterns":
			_sheet.patterns = {}
			for d in counted:
				_sheet.fold_patterns(d.patterns)
			for row in _rows():
				_sheet.fold_patterns(row.get("patterns", {}))
		"elements":
			_sheet.triggers = {}
			for d in counted:
				_sheet.fold_elements(d.elements)
			for row in _rows():
				_sheet.fold_elements(row.get("elements", {}))
		"cooldown":
			_sheet.cooldown_scale = 1.0
			for d in counted:
				_sheet.cooldown_scale *= d.cooldown_scale
		"magnet":
			_sheet.magnet = 1.0
			for d in counted:
				_sheet.magnet *= d.magnet
		"kill_scrap":
			_sheet.kill_scrap = 1.0
			for d in counted:
				_sheet.kill_scrap *= d.kill_scrap
		"max_hp":
			_sheet.max_hp_bonus = 0.0
			for d in counted:
				_sheet.max_hp_bonus += d.max_hp_bonus
		"punch":
			_sheet.punch = 0.0
			for d in counted:
				_sheet.punch += d.punch
