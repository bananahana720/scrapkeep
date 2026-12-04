extends RefCounted

const Intent := preload("res://src/movement/intent.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const SkillBand := preload("res://tools/skill_band.gd")

var _game
var _source: Intent.Scripted
var _seed := 1
var _totals: Dictionary
var _index := 0
var _reload_rolled := false
var _reload_hit := false
var _reload_pressed := false
var _window_rolled := false
var _window_hit := false
var _window_pressed := false
var _lock_late := false
var _lob_reach_m := 0.0
var _lob_flight_s := 0.0


func _init(game_ref, source_ref: Intent.Scripted, seed_number: int, totals: Dictionary) -> void:
	_game = game_ref
	_source = source_ref
	_seed = seed_number
	_totals = totals


func reset() -> void:
	_reload_rolled = false
	_reload_hit = false
	_reload_pressed = false
	_window_rolled = false
	_window_hit = false
	_window_pressed = false
	_lock_late = false
	_lob_reach_m = 0.0
	_lob_flight_s = 0.0


func aim_lob(reach_m: float) -> void:
	_lob_reach_m = reach_m
	_lob_flight_s = 0.0 if reach_m == 0.0 else clampf(reach_m / 22.0, 0.35, 1.1)


func roll_window(band) -> bool:
	var idx := _index
	_index += 1
	if band != null:
		return band.hits_window(idx)
	return SkillBand.roll_window(_seed, idx, float(SkillBand.BANDS["expert"]["window_last"]))


func fire(band) -> void:
	var player = _game.get("player")
	var abilities = player.get("abilities") if player != null else null
	if abilities != null and abilities.selected != AbilityState.WEAPON:
		return
	var combat = _game.get("combat")
	if combat == null or combat.get("weapon_driver") == null:
		return
	var snap: Dictionary = combat.weapon_driver.state_snapshot()
	var wid: String = String(snap.get("weapon", ""))
	if wid == "" and combat.has_method("active_weapon"):
		wid = combat.active_weapon()
	var pat: Resource = combat.pattern(wid) if wid != "" and combat.has_method("pattern") else null
	var trig: String = String(snap.get("trigger", ""))
	if trig != Pattern.TRIGGER_PRESS and trig != Pattern.TRIGGER_TAP_CHARGE \
			and trig != Pattern.TRIGGER_LOB_SNAP and trig != Pattern.TRIGGER_BEATS \
			and trig != Pattern.TRIGGER_STAMP and trig != Pattern.TRIGGER_LOCK:
		if pat != null:
			trig = String(pat.trigger)
	var want_fire: bool = bool(_source.hold.get("fire_held", false))
	if trig == Pattern.TRIGGER_PRESS:
		var fan_hold: bool = pat != null and bool(pat.fan)
		if not bool(snap.get("reloading", false)):
			_reload_rolled = false
			_reload_hit = false
			_reload_pressed = false
			if want_fire and not fan_hold and bool(snap.get("ready", false)):
				_source.press["fire_pressed"] = true
			return
		if not want_fire:
			return
		if not _reload_rolled:
			if bool(snap.get("window_spent", false)):
				return
			_reload_rolled = true
			_reload_pressed = false
			_reload_hit = roll_window(band)
			_totals["cadence_windows"] = int(_totals["cadence_windows"]) + 1
		if _reload_hit and not _reload_pressed and bool(snap.get("window_open", false)):
			_source.press["fire_pressed"] = true
			_reload_pressed = true
			_totals["cadence_hits"] = int(_totals["cadence_hits"]) + 1
		return
	if trig == Pattern.TRIGGER_TAP_CHARGE:
		if not want_fire:
			if bool(snap.get("charge_armed", false)) and bool(snap.get("charging", false)) and float(snap.get("charge", 0.0)) >= 0.25:
				_source.press["fire_released"] = true
			_source.hold.erase("fire_held")
			return
		if bool(snap.get("charge_armed", false)):
			if float(snap.get("charge", 0.0)) >= 0.9999:
				_source.hold.erase("fire_held")
				_source.press["fire_released"] = true
				_totals["cadence_hits"] = int(_totals["cadence_hits"]) + 1
			else:
				_source.hold["fire_held"] = true
		elif bool(snap.get("ready", false)):
			var hit := roll_window(band)
			_totals["cadence_windows"] = int(_totals["cadence_windows"]) + 1
			_source.press["fire_pressed"] = true
			if hit:
				_source.hold["fire_held"] = true
			else:
				_source.hold.erase("fire_held")
		else:
			_source.hold.erase("fire_held")
		return
	if trig == Pattern.TRIGGER_LOB_SNAP:
		if bool(snap.get("lob_charging", false)):
			_window_rolled = false
			_window_hit = false
			_window_pressed = false
			return
		var win: String = String(snap.get("window", WeaponDriver.WINDOW_IDLE))
		if win == WeaponDriver.WINDOW_WAITING or win == WeaponDriver.WINDOW_OPEN:
			_source.hold.erase("fire_held")
			if not want_fire or _lob_reach_m > 14.5:
				return
			if not _window_rolled:
				_window_rolled = true
				_window_pressed = false
				_window_hit = roll_window(band)
				_totals["cadence_windows"] = int(_totals["cadence_windows"]) + 1
			if _window_hit and not _window_pressed and win == WeaponDriver.WINDOW_OPEN:
				var win_range: Vector2 = snap.get("window_range", Vector2.ZERO)
				var snap_at: float = clampf(_lob_flight_s - 0.02, win_range.x, maxf(win_range.x, win_range.y - 0.03))
				if float(snap.get("window_t", 0.0)) >= snap_at - 0.001:
					_source.press["fire_pressed"] = true
					_window_pressed = true
					_totals["cadence_hits"] = int(_totals["cadence_hits"]) + 1
			return
		_window_rolled = false
		_window_hit = false
		_window_pressed = false
		if bool(snap.get("snap_locked", false)):
			_source.hold.erase("fire_held")
			return
		if want_fire and bool(snap.get("ready", false)):
			_source.press["fire_pressed"] = true
		else:
			_source.hold.erase("fire_held")
		return
	if trig == Pattern.TRIGGER_BEATS:
		var win: String = String(snap.get("window", WeaponDriver.WINDOW_IDLE))
		if win == WeaponDriver.WINDOW_WAITING or win == WeaponDriver.WINDOW_OPEN:
			if not want_fire:
				return
			if not _window_rolled:
				_window_rolled = true
				_window_pressed = false
				_window_hit = roll_window(band)
				_totals["cadence_windows"] = int(_totals["cadence_windows"]) + 1
			if _window_hit:
				if not _window_pressed and win == WeaponDriver.WINDOW_OPEN:
					_source.press["fire_pressed"] = true
					_window_pressed = true
					_totals["cadence_hits"] = int(_totals["cadence_hits"]) + 1
			elif not _window_pressed and win == WeaponDriver.WINDOW_WAITING:
				_source.press["fire_pressed"] = true
				_window_pressed = true
			return
		_window_rolled = false
		_window_hit = false
		_window_pressed = false
		if want_fire and bool(snap.get("ready", false)):
			_source.press["fire_pressed"] = true
		return
	if trig == Pattern.TRIGGER_STAMP:
		_source.hold.erase("fire_held")
		var win: String = String(snap.get("window", "idle"))
		if win == WeaponDriver.WINDOW_WAITING or win == WeaponDriver.WINDOW_OPEN:
			if not want_fire:
				return
			if win == WeaponDriver.WINDOW_WAITING and _window_pressed and _window_hit:
				_window_rolled = false
				_window_hit = false
				_window_pressed = false
			if not _window_rolled:
				_window_rolled = true
				_window_pressed = false
				_window_hit = roll_window(band)
				_totals["cadence_windows"] = int(_totals["cadence_windows"]) + 1
			if _window_hit:
				if bool(snap.get("window_open", false)) and bool(snap.get("ready", false)):
					_source.press["fire_pressed"] = true
					if not _window_pressed:
						_window_pressed = true
						_totals["cadence_hits"] = int(_totals["cadence_hits"]) + 1
			elif not _window_pressed and win == WeaponDriver.WINDOW_WAITING:
				_source.press["fire_pressed"] = true
				_window_pressed = true
			return
		_window_rolled = false
		_window_hit = false
		_window_pressed = false
		if want_fire and bool(snap.get("ready", false)):
			_source.press["fire_pressed"] = true
		return
	if trig == Pattern.TRIGGER_LOCK:
		var painted: bool = bool(snap.get("painted", false))
		if not painted:
			_window_rolled = false
			_window_hit = false
			_window_pressed = false
			if want_fire and bool(snap.get("ready", false)):
				_window_rolled = true
				_window_hit = roll_window(band)
				_lock_late = (_index % 2) == 0
				_totals["cadence_windows"] = int(_totals["cadence_windows"]) + 1
				_source.press["fire_pressed"] = true
				_source.hold["fire_held"] = true
			else:
				_source.hold.erase("fire_held")
			return
		var win_open: bool = bool(snap.get("window_open", false))
		var win_spent: bool = bool(snap.get("window_spent", false))
		var win_range: Vector2 = snap.get("window_range", Vector2.ZERO)
		if not want_fire:
			_source.hold.erase("fire_held")
			_source.press["fire_released"] = true
			if win_open:
				_totals["cadence_hits"] = int(_totals["cadence_hits"]) + 1
			return
		if _window_hit:
			if win_open or win_spent or (win_range.y <= win_range.x and float(snap.get("hold", 0.0)) >= 0.30):
				_source.hold.erase("fire_held")
				_source.press["fire_released"] = true
				if win_open:
					_totals["cadence_hits"] = int(_totals["cadence_hits"]) + 1
			else:
				_source.hold["fire_held"] = true
		elif _lock_late:
			if win_spent or float(snap.get("hold", 0.0)) > maxf(win_range.y, 0.46) + 0.02:
				_source.hold.erase("fire_held")
				_source.press["fire_released"] = true
			else:
				_source.hold["fire_held"] = true
		else:
			_source.hold.erase("fire_held")
			_source.press["fire_released"] = true
