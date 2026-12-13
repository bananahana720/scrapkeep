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
var _sheet := BuildSheet.new()
var _inputs := {}
var _tier := -1
var _table = null


func sync(held: Array) -> RefCounted:
	var tier := Parts.active_tier()
	var rules_changed := tier != _tier or not is_same(Synergies.table, _table)
	last_dirty = []
	if not rules_changed and held == _sheet.parts:
		return copy()
	_tier = tier
	_table = Synergies.table
	_sheet.parts = held.duplicate()
	var inputs := {}
	for id in held:
		var part: PartDef = Parts.def(id)
		if part == null:
			continue
		var source := [id, Synergies.evolution_live(id, held)]
		for category in part.stat_touches:
			inputs.get_or_add(category, []).append(source)
	var counted := BuildSheet.counted_defs(held)
	var makers := Parts.maker_counts(held)
	var live := Synergies.active(makers)
	var extra := Synergies.active_w52(makers)
	var rows_changed := live != _sheet.synergies or extra != _sheet.w52_synergies
	var rows: Array = (live + extra).map(Synergies.row_any)
	for category in CATEGORIES:
		var changed: bool = rules_changed or inputs.get(category) != _inputs.get(category)
		if category == "synergy":
			if changed or rows_changed:
				_sheet.synergies = live
				_sheet.w52_synergies = extra
				_sheet.transformers = []
				_sheet.dials = {}
				for row in rows:
					_sheet.fold_synergy_meta(row)
				last_dirty.push_front(category)
		elif changed or (rows_changed and category in ROW_FED):
			_refold(category, counted, rows)
			last_dirty.append(category)
	_inputs = inputs
	recomputes += last_dirty.size()
	if not last_dirty.is_empty():
		recomputed.emit(last_dirty.duplicate())
	return copy()


func copy() -> RefCounted:
	return _sheet.clone()


func _refold(category: String, counted: Array, rows: Array) -> void:
	match category:
		"mods":
			_sheet.mods = {}
			for d in counted:
				_sheet.fold_mods(d.mods)
			for row in rows:
				_sheet.fold_mods(row.get("mods", {}))
		"patterns":
			_sheet.patterns = {}
			for d in counted:
				_sheet.fold_patterns(d.patterns)
			for row in rows:
				_sheet.fold_patterns(row.get("patterns", {}))
		"elements":
			_sheet.triggers = {}
			for d in counted:
				_sheet.fold_elements(d.elements)
			for row in rows:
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
