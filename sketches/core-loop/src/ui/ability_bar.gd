extends Control

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const Bindings := preload("res://src/core/bindings.gd")
const AbilityState := preload("res://src/core/ability_state.gd")


# How long a press has to be able to slam, unbroken, before the row writes its key: a hop over a bump is shorter.
const SLAM_WRITE_S := 0.15
const SLOT := UiTokens.TARGET
const GAP := float(UiTokens.GAP_M)
const KEY_GAP := float(UiTokens.GAP_XS)
const KEY_H := 28.0
const PIP := 3.0
const PIP_GAP := float(UiTokens.GAP_XS)
const PULSE_SECONDS := 0.18
const PULSE_SCALE := 0.12
const FIT_SECONDS := 0.48
const NUMBERED := 3
const CHIP_SCALE := 0.86
const CHIP_GAP := float(UiTokens.GAP_XL)
const SHAKE := 3.0
const SHAKE_TIME := 0.25
const SHAKE_HZ := 40.0
# How long a tool stays after it had something to say, and how fast it comes and goes.
const STAY_S := 1.5
# A tool that has something to say stands a little larger than the row it belongs to.
const CALL_SCALE := 1.22
# While the ball rolls the row is lamps on a panel, counted from the corner of the eye: a large cream
# disc is ready. What refills is small and dark. Of more ready ones than can be counted, those used
# longest ago step back too, small but still cream.
const FRONT := 4
const FRONT_SCALE := 0.94
const BACK_SCALE := 0.5
const STEP_S := 0.18
const COME_S := 0.10
const LEAVE_S := 0.35

static var reduced_motion := false
var slots: Array = []
var tint := Color.WHITE
var motif := "ring"
var line_loaded := false:
	set(value):
		if value != line_loaded:
			line_loaded = value
			queue_redraw()
var set_piece := false:
	set(value):
		if value == set_piece:
			return
		set_piece = value
var _refusals := {}
var _clock := 0.0
var _hidden: Array[String] = []
var _pulses := {}
var _fitted := ""
var _fit_left := 0.0
var _last_state := {}
var _shown: Array = []
var _was_pulsing := false
# A ready tool needs no picture while the ball is rolling. Standing still, or before the first
# move, all of them are there with their keys.
var resting := true
var _keys := 1.0
# A key already stands on a thing out there: the row keeps its own to itself.
var key_elsewhere := false
# The one tool a thing out there asks for: it alone comes forward, and the row shows no key.
var asked := ""
var _was_asked := ""
# The tools whose key the player has not learned yet: while such a tool can be used, its key stands under it, also on the way.
var learning: Array[String] = []
var _taught := {}
var _key_of := ""
var _slam_for := 0.0
var _was_elsewhere := false
var _there := {}
var _stay := {}
# Where a calling tool stands while the row is away: next to the gauge, in the row's own order.
var _called_x := {}
var _was_picked := {}
# 1 while a tool stands at full size, 0 while it stands back; and when each was last used.
var _forward := {}
var _used_at := {}
var _was_charges := {}
var _refund_pending := {}
var _refund_flashes := {}
var _refund_count := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# 0 while a tool has nothing to say, 1 while it calls.
func presence(slot: String) -> float:
	return float(_there.get(slot, 0.0))


# How large a tool is drawn: by its rank in the row, larger when it calls, plain size beside its key.
func tool_scale(slot: String) -> float:
	return lerpf(lerpf(lerpf(BACK_SCALE, FRONT_SCALE, float(_forward.get(slot, 0.0))), CALL_SCALE, presence(slot)), 1.0, _keys)


static func usable(entry: Dictionary) -> bool:
	var state: String = entry["state"]
	return state in ["ready", "active"] or state == "cooling" and int(entry["charges"]) > 0 and slot_reason(entry) != "empty"


# Whether the tool that `action` works is dark now, so that a press on its key would do nothing. The one rule for every line
# that names a tool's key (key_glyphs.gd). A key that works no tool is never dark.
static func dark(game, action: String) -> bool:
	var player = game.player
	if action == "harpoon":
		return not player.kit.hooked and not player.verb_ready("harpoon")
	if action == "active":
		var rack = game.combat.get("actives")
		return rack == null or not rack.ready()
	var number := Bindings.SELECT_ACTIONS.find(action)
	if number < 0 and action != "fire":
		return false
	var abilities = player.get("abilities")
	if abilities == null:
		return false
	var slot: String = abilities.selected if number < 0 else AbilityState.BAR[number]
	return abilities.slots().any(func(record): return record["slot"] == slot and not usable(record))


# The tools that stand at full size: ready, at most four, the picked one and the last used first.
func front() -> Array[String]:
	if asked != "":
		return [asked]
	var ready: Array = slots.filter(usable)
	var order := {}
	for i in ready.size():
		var name := slot_name(ready[i])
		order[name] = [1 if ready[i].get("selected", false) else 0, float(_used_at.get(name, -1.0)), -i]
	ready.sort_custom(func(a, b): return order[slot_name(a)] > order[slot_name(b)])
	var out: Array[String] = []
	for entry in ready.slice(0, FRONT):
		out.append(slot_name(entry))
	return out


# The key of a tool: with the whole row while the ball rests, else one, with the last tool to call.
func key_presence(slot: String) -> float:
	if asked != "":
		return 0.0
	return maxf(maxf(_keys, float(_taught.get(slot, 0.0))), presence(slot) if slot == _key_of and not key_elsewhere else 0.0)


func _any_key() -> bool:
	return _keys > 0.0 or slots.any(func(entry): return key_presence(slot_name(entry)) > 0.0)


func _speaks(entry: Dictionary) -> bool:
	var name := slot_name(entry)
	# The slam speaks while it can be pressed, so a ball in flight reads its key.
	return _is_slam(entry) and _slam_for >= SLAM_WRITE_S - 0.001 or entry["state"] == "active" or pulse_left(entry["id"]) > 0.0 or _refusals.has(name) \
		or _refund_flashes.has(name) or name == _fitted or float(entry.get("select_left", 0.0)) > 0.0


func _step_presence(delta: float) -> void:
	var moved := false
	if asked != _was_asked:
		_was_asked = asked
		_stay.clear()
		moved = true
		if asked != "":
			_keys = 0.0
	var lead := front()
	for entry in slots:
		var name := slot_name(entry)
		var goes := 1.0 if name in lead else 0.0
		var at := float(_forward.get(name, goes))
		_forward[name] = move_toward(at, goes, delta / STEP_S)
		moved = moved or _forward[name] != at or not _called_x.has(name)
		var taught := float(_taught.get(name, 0.0))
		var teach := name in learning and usable(entry)
		_taught[name] = move_toward(taught, 1.0 if teach else 0.0, delta / (COME_S if teach else LEAVE_S))
		moved = moved or _taught[name] != taught
		var picked: bool = entry.get("selected", false)
		if _speaks(entry) or picked != bool(_was_picked.get(name, picked)):
			_stay[name] = STAY_S
		_was_picked[name] = picked
		if asked != "":
			_stay[name] = STAY_S if name == asked else 0.0
		var left := float(_stay.get(name, 0.0))
		var was := presence(name)
		var now := move_toward(was, 1.0, delta / COME_S) if left > 0.0 else move_toward(was, 0.0, delta / LEAVE_S)
		_stay[name] = maxf(0.0, left - delta)
		_there[name] = now
		moved = moved or now != was
	var caller := _last_caller()
	moved = _step_places() or moved or caller != _key_of or key_elsewhere != _was_elsewhere
	_key_of = caller
	_was_elsewhere = key_elsewhere
	var keys := move_toward(_keys, 1.0 if resting and asked == "" else 0.0, delta / LEAVE_S)
	moved = moved or keys != _keys
	_keys = keys
	if moved:
		queue_redraw()


func _last_caller() -> String:
	var best := _key_of
	for entry in slots:
		var name := slot_name(entry)
		if float(_stay.get(name, 0.0)) > float(_stay.get(best, 0.0)):
			best = name
	return best


func _step_places() -> bool:
	var moved := false
	var x := 0.0
	for entry in slots:
		var name := slot_name(entry)
		var side: float = SLOT * (CHIP_SCALE if is_chip(entry) else 1.0)
		var width := side * tool_scale(name)
		# The place follows the size at once: a disc that grew first would cover its neighbour.
		var now := x + (width - side) * 0.5
		moved = moved or now != _called_x.get(name, INF)
		_called_x[name] = now
		x += width + GAP * 0.6
	return moved


static func slot_reason(entry: Dictionary) -> String:
	if entry.get("state", "") != "cooling":
		return ""
	return "empty" if String(entry.get("refill", "time")) == "contact" else "clock"


func slot_words() -> Dictionary:
	var out := {}
	for entry in slots:
		var word := String(entry["state"])
		if slot_reason(entry) == "empty":
			word = "empty"
		if set_piece:
			word = "away-for-set-piece"
		out[slot_name(entry)] = word
	return out


func pool_pips(entry: Dictionary) -> int:
	var pool := String(entry.get("pool", slot_name(entry)))
	for other in slots:
		if slot_name(other) == pool:
			return int(other["max_charges"])
	return int(entry["max_charges"])


func pip_fills(entry: Dictionary) -> Array[float]:
	var reason := slot_reason(entry)
	var max_charges: int = pool_pips(entry) if reason == "empty" else int(entry["max_charges"])
	var full: int = 0 if reason == "empty" else int(entry["charges"])
	var partial: float = clampf(float(entry.get("charge_frac", 0.0)), 0.0, 1.0)
	if reason == "empty" and partial <= 0.0:
		var pool := String(entry.get("pool", slot_name(entry)))
		for other in slots:
			if slot_name(other) == pool:
				partial = clampf(float(other.get("charge_frac", 0.0)), 0.0, 1.0)
				break
	var fills: Array[float] = []
	for c in max_charges:
		if c < full:
			fills.append(1.0)
		elif c == full and partial > 0.001:
			fills.append(partial)
		else:
			fills.append(0.0)
	return fills


# A filled section is a use in reserve. A partial section shows progress toward the next one.
func charge_sections(entry: Dictionary) -> Array[float]:
	if entry.max_charges == 1 and entry.state != "cooling" and not entry.has("gear_mark"):
		return []
	var fills := pip_fills(entry)
	# A second charge keeps filling even while the first is ready to use.
	var next := int(entry.charges)
	if entry.get("refill", "time") == "time" and next < fills.size():
		fills[next] = clampf(1.0 - float(entry.cooldown_frac), 0.0, 1.0)
	return fills


static func bar_size(count := NUMBERED + 2) -> Vector2:
	var n := clampi(count, 1, NUMBERED)
	var chips := maxi(count - NUMBERED, 0)
	var width := n * SLOT + (n - 1) * GAP
	if chips > 0:
		width += CHIP_GAP + chips * SLOT * CHIP_SCALE + (chips - 1) * GAP * CHIP_SCALE
	return Vector2(width, SLOT + KEY_GAP + KEY_H + PIP_GAP + PIP * 2.0)


static func is_chip(entry: Dictionary) -> bool:
	return entry.get("group", "bar") == "chip"


static func slot_name(entry: Dictionary) -> String:
	return String(entry.get("slot", entry.get("id", "")))


func slot_rects() -> Dictionary:
	var out := {}
	var x := 0.0
	var prev := ""
	for entry in slots:
		var chip := is_chip(entry)
		if prev == "chip":
			x += GAP * CHIP_SCALE
		elif prev == "bar":
			x += CHIP_GAP if chip else GAP
		var side := SLOT * CHIP_SCALE if chip else SLOT
		out[slot_name(entry)] = Rect2(Vector2(x, (SLOT - side) * 0.5), Vector2(side, side))
		x += side
		prev = "chip" if chip else "bar"
	return out


func socket_on_screen(slot: String) -> Rect2:
	if not is_visible_in_tree():
		return Rect2()
	var rects := slot_rects()
	for entry in slots:
		if slot_name(entry) == slot:
			return get_global_transform_with_canvas() * _slot_rect(entry, rects[slot])
	return Rect2()


# What the row covers on the screen right now: empty places do not count.
func drawn_rect() -> Rect2:
	var out := Rect2()
	for entry in slots:
		var one := socket_on_screen(slot_name(entry))
		out = out.merge(one) if out.has_area() else one
	return out


func update_slots(list: Array, class_tint: Color, class_shape := "ring") -> void:
	var shape := class_shape if class_shape != "" else "ring"
	var count_changed := list.size() != _shown.size()
	var changed := class_tint != tint or shape != motif or count_changed
	if count_changed:
		_shown.resize(list.size())
	tint = class_tint
	motif = shape
	var swelled := false
	for i in list.size():
		var entry: Dictionary = list[i]
		if entry != _shown[i]:
			var face := entry.duplicate()
			# Contact refills only move the short rail, never the clock hand.
			# Compare its pixel, keeping the exact charge in slots for play.
			if entry.get("refill") == "contact":
				face.erase("cooldown_frac")
				face["charge_frac"] = floori(float(entry.get("charge_frac", 0.0)) * SLOT)
			if face != _shown[i]:
				_shown[i] = face
				changed = true
		var id: String = entry["id"]
		if entry["state"] == "ready" and _last_state.get(id, "ready") == "cooling":
			_pulses[id] = PULSE_SECONDS
			swelled = true
		var name := slot_name(entry)
		if _last_state.get(id, "") == "ready" and entry["state"] in ["cooling", "active"] or int(entry["charges"]) < int(_was_charges.get(name, 0)):
			_used_at[name] = _clock
		_was_charges[name] = int(entry["charges"])
		_last_state[id] = entry["state"]
	if swelled:
		_ring_ready()
	slots = list
	if count_changed:
		custom_minimum_size = bar_size(list.size())
		size = custom_minimum_size
	if changed:
		queue_redraw()


func _hud_game():
	var node := get_parent()
	while node != null:
		var g = node.get("game")
		if g != null:
			return g
		node = node.get_parent()
	return null


func _ring_ready() -> void:
	var game = _hud_game()
	var presentation = game.get("presentation") if game != null else null
	var audio = presentation.get("audio") if presentation != null else null
	if audio != null and audio.has_method("play"):
		audio.play("ability_ready", 0.0, 1.0, "UI")


func hide_keys(glyphs: Array[String]) -> void:
	if glyphs == _hidden:
		return
	_hidden = glyphs.duplicate()
	queue_redraw()


var hidden_source := Callable()


static func _is_slam(entry: Dictionary) -> bool:
	return slot_name(entry) == AbilityState.SMASH and entry.get("shape", "") != "reel"


# Whether the row writes the slam's key now. A row with no game around it has nothing to wait for.
func slam_written() -> bool:
	return _hud_game() == null or _slam_for >= SLAM_WRITE_S - 0.001


# On the physics clock, so that a touch of the ground between two looks is not missed.
func _physics_process(delta: float) -> void:
	var game = _hud_game()
	if game == null or game.get("player") == null:
		return
	var was := slam_written()
	_slam_for = _slam_for + delta if AbilitySlots.slam_key(game) != "" else 0.0
	if was != slam_written():
		queue_redraw()


# A tool that no key would work right now has none written under it.
func key_hidden(entry: Dictionary) -> bool:
	if entry["key"] == "" or _is_slam(entry) and not slam_written():
		return true
	if hidden_source.is_valid():
		return entry["key"] in hidden_source.call()
	return entry["key"] in _hidden


func pulse_left(id: String) -> float:
	return _pulses.get(id, 0.0)


func fitted_slot() -> String:
	return _fitted


func confirm_fit(slot: String) -> bool:
	if slot.is_empty() or not socket_on_screen(slot).has_area():
		return false
	_fitted = slot
	_fit_left = FIT_SECONDS
	queue_redraw()
	return true


func clear_fit() -> void:
	if _fitted != "":
		_fitted = ""
		_fit_left = 0.0
		queue_redraw()


func cooldown_refunded(record: Dictionary) -> void:
	if record.get("kind", "") != "cooldown_refunded":
		return
	var slot := String(record.get("slot", ""))
	if not slots.any(func(entry): return slot_name(entry) == slot):
		return
	_refund_pending[slot] = int(_refund_pending.get(slot, 0)) + 1


func refund_flash_count() -> int:
	return _refund_count


func refund_flash_left(slot: String) -> float:
	return _refund_flashes.get(slot, 0.0)


func _step_refunds(delta: float) -> void:
	var was_flashing := not _refund_flashes.is_empty()
	var game = _hud_game()
	var player = game.get("player") if game != null else null
	var abilities = player.get("abilities") if player != null else null
	if abilities != null:
		for record in abilities.drain_refunds():
			cooldown_refunded(record)
	for slot in _refund_flashes.keys():
		_refund_flashes[slot] = maxf(0.0, float(_refund_flashes[slot]) - delta)
		if _refund_flashes[slot] <= 0.0:
			_refund_flashes.erase(slot)
	for slot in _refund_pending.keys():
		if refund_flash_left(slot) > 0.0:
			continue
		_refund_flashes[slot] = PULSE_SECONDS
		_refund_count += 1
		_refund_pending[slot] -= 1
		if _refund_pending[slot] <= 0:
			_refund_pending.erase(slot)
	if not _refund_flashes.is_empty() or was_flashing:
		queue_redraw()


func refuse(slot: String) -> void:
	_refusals[slot] = SHAKE_TIME
	queue_redraw()


func shake_offset(slot: String) -> Vector2:
	if reduced_motion or _refusals.get(slot, 0.0) <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(_clock * TAU * SHAKE_HZ) * SHAKE, 0.0)


# A refusal or a pulse is on its way in some slot.
func stirring() -> bool:
	return not _refusals.is_empty() or not _pulses.is_empty()


func flash_color(slot: String) -> Color:
	return Color(Palette.SLATE, FlashGuard.info(clampf(_refusals.get(slot, 0.0) / SHAKE_TIME, 0.0, 1.0)))


func badge_shown() -> bool:
	return line_loaded and slot_rects().has("line")


func selected_entry() -> Dictionary:
	for entry in slots:
		if entry.get("selected", false):
			return entry
	return {}



func step(delta: float) -> void:
	_step_refunds(delta)
	_step_presence(delta)
	if _fit_left > 0.0:
		_fit_left -= delta
		if _fit_left <= 0.0:
			clear_fit()
		elif not reduced_motion and not UiTokens.reduced_motion:
			queue_redraw()
	_clock += delta
	for id in _pulses.keys():
		_pulses[id] = maxf(0.0, _pulses[id] - delta)
		if _pulses[id] <= 0.0:
			_pulses.erase(id)
	var refusing := not _refusals.is_empty()
	for slot in _refusals.keys():
		_refusals[slot] = _refusals[slot] - delta
		if _refusals[slot] <= 0.0:
			_refusals.erase(slot)
	if not _pulses.is_empty() or _was_pulsing or refusing:
		queue_redraw()
	_was_pulsing = not _pulses.is_empty()


var _bar_horde_accum := 0.0


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("horde_active", false)) and delta > 0.0:
		_bar_horde_accum += delta
		if _bar_horde_accum < 0.020:
			return
		delta = _bar_horde_accum
		_bar_horde_accum = 0.0
	else:
		_bar_horde_accum = 0.0
	step(delta)



func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if not _any_key():
		return out
	for entry in slots:
		if not key_hidden(entry) and key_presence(slot_name(entry)) > 0.0:
			out.append_array(Keycap.words(entry["key"]))
	return out


# Every key is one brass cap with dark print.
func word_colors() -> Array[Color]:
	return [] if drawn_words().is_empty() else [InstrumentKit.PRINT_DARK]


func _slot_rect(entry: Dictionary, rect: Rect2) -> Rect2:
	rect.position += shake_offset(slot_name(entry))
	# Grown upward from its foot, so the key under it stays where it is.
	rect.position.x = lerpf(float(_called_x.get(slot_name(entry), rect.position.x)), rect.position.x, _keys)
	var by := rect.size * (tool_scale(slot_name(entry)) - 1.0)
	rect = Rect2(rect.position - Vector2(by.x * 0.5, by.y), rect.size + by)
	var left := pulse_left(entry["id"])
	if left > 0.0 and not reduced_motion:
		rect = rect.grow(rect.size.x * PULSE_SCALE * 0.5 * sin(PI * (1.0 - left / PULSE_SECONDS)))
	return rect
