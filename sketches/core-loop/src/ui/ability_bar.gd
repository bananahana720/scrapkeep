extends Control

const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const Icons := preload("res://src/ui/icons.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")


const SLOT := UiTokens.TARGET
const GAP := float(UiTokens.GAP_M)
const KEY_GAP := float(UiTokens.GAP_XS)
const KEY_H := 28.0
const PIP := 3.0
const PIP_GAP := float(UiTokens.GAP_XS)
const PULSE_SECONDS := 0.18
const PULSE_SCALE := 0.12
const FIT_SECONDS := 0.48
const SWEEP_STEP := TAU / 64.0
const NUMBERED := 3
const CHIP_SCALE := 0.75
const CHIP_GAP := float(UiTokens.GAP_XL)
const GLYPH_SLIDE := 0.12
const GLYPH_H := 28.0
const GLYPH_GAP := float(UiTokens.GAP_S)
const UNDERLINE := 2.0
const SHAKE := 3.0
const SHAKE_TIME := 0.25
const SHAKE_HZ := 40.0
const BADGE := 18.0
const SET_PIECE_ALPHA := 0.4
const HAND := 2.0
const DASHES := 4
const POINT_W := 22.0
const POINT_H := 14.0
const POINT_GAP := float(UiTokens.GAP_S)
const POINT_BOB := 4.0
const POINT_HZ := 2.0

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
		self_modulate.a = SET_PIECE_ALPHA if value else 1.0
		_plates.visible = value
		_plates.queue_redraw()
var glyph_x := -1.0
var _glyph_from := 0.0
var _glyph_to := -1.0
var _glyph_t := GLYPH_SLIDE
var _refusals := {}
var _pointed := ""
var _clock := 0.0
var _hidden: Array[String] = []
var _pulses := {}
var _fitted := ""
var _fit_left := 0.0
var _fit_ink := Color.WHITE
var _last_state := {}
var _shown: Array = []
var _was_pulsing := false
var _refund_pending := {}
var _refund_flashes := {}
var _refund_count := 0
var _plates := Plates.new()
var _socket := UiDraw.instrument_plate()
var _key_face := UiDraw.instrument_plate()
var _sb_wash := StyleBoxFlat.new()
var _sb_frame := StyleBoxFlat.new()
var _sb_outer := StyleBoxFlat.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_face.set_border_width(SIDE_BOTTOM, 4)
	_plates.bar = self
	add_child(_plates)


class Plates:
	extends Control

	var bar
	var _plate := UiDraw.instrument_plate()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		visible = false

	func _draw() -> void:
		var rects: Dictionary = bar.slot_rects()
		for name in rects:
			draw_style_box(_plate, rects[name].grow(1.0))


func plates_shown() -> bool:
	return _plates.visible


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
			word = "dimmed-for-set-piece"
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
		_last_state[id] = entry["state"]
	if swelled:
		_ring_ready()
	slots = list
	if count_changed:
		custom_minimum_size = bar_size(list.size())
		size = custom_minimum_size
		_plates.size = size
	if changed:
		if _plates.visible:
			_plates.queue_redraw()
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


func key_hidden(entry: Dictionary) -> bool:
	if hidden_source.is_valid():
		return entry["key"] in hidden_source.call()
	return entry["key"] in _hidden


func pulse_left(id: String) -> float:
	return _pulses.get(id, 0.0)


func fitted_slot() -> String:
	return _fitted


func confirm_fit(slot: String, ink: Color) -> bool:
	if slot.is_empty() or not socket_on_screen(slot).has_area():
		return false
	_fitted = slot
	_fit_left = FIT_SECONDS
	_fit_ink = ink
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


func point_at(slot: String) -> void:
	if slot == _pointed:
		return
	_pointed = slot
	queue_redraw()


func pointer_rect() -> Rect2:
	if _pointed == "":
		return Rect2()
	var rects := slot_rects()
	if not rects.has(_pointed):
		return Rect2()
	var slot: Rect2 = rects[_pointed]
	return Rect2(Vector2(slot.get_center().x - POINT_W * 0.5, slot.position.y - POINT_GAP - POINT_H), Vector2(POINT_W, POINT_H))


func refuse(slot: String) -> void:
	_refusals[slot] = SHAKE_TIME
	queue_redraw()


func shake_offset(slot: String) -> Vector2:
	if reduced_motion or _refusals.get(slot, 0.0) <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(_clock * TAU * SHAKE_HZ) * SHAKE, 0.0)


func flash_color(slot: String) -> Color:
	return Color(Palette.SLATE, FlashGuard.info(clampf(_refusals.get(slot, 0.0) / SHAKE_TIME, 0.0, 1.0)))


func badge_shown() -> bool:
	return line_loaded and slot_rects().has("line")


func selected_entry() -> Dictionary:
	for entry in slots:
		if entry.get("selected", false):
			return entry
	return {}


func underline_share() -> float:
	return float(selected_entry().get("select_left", 0.0))


func glyph_target() -> float:
	var rects := slot_rects()
	var entry := selected_entry()
	var name := slot_name(entry) if not entry.is_empty() else (slot_name(slots[0]) if not slots.is_empty() else "")
	return (rects[name] as Rect2).get_center().x if rects.has(name) else 0.0


func slot_look(entry: Dictionary) -> Dictionary:
	var state: String = entry["state"]
	var selected: bool = entry.get("selected", false)
	var active := state == "active"
	var ink: Color = tint if active else Color(UiTokens.TEXT, 0.82 if state == "unavailable" else 0.98)
	return {"cap_fill": UiTokens.TEXT if selected else Color(UiTokens.INK, 0.96),
		"cap_ink": UiTokens.INK if selected else ink, "lift": 3.0 if active else 0.0, "doubled": active,
		"glyph": selected}


func step(delta: float) -> void:
	_step_refunds(delta)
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
	var target := glyph_target()
	var gliding := _glyph_t < GLYPH_SLIDE
	if glyph_x < 0.0:
		glyph_x = target
		_glyph_to = target
	elif not is_equal_approx(target, _glyph_to):
		_glyph_from = glyph_x
		_glyph_to = target
		_glyph_t = 0.0
		gliding = true
	if _glyph_t < GLYPH_SLIDE:
		_glyph_t = minf(GLYPH_SLIDE, _glyph_t + delta)
		glyph_x = lerpf(_glyph_from, _glyph_to, smoothstep(0.0, 1.0, _glyph_t / GLYPH_SLIDE))
	if not _pulses.is_empty() or _was_pulsing or refusing:
		_underline_accum = 0.0
		queue_redraw()
	elif gliding or (_pointed != "" and not reduced_motion) or underline_share() > 0.0:
		_underline_accum += delta
		if delta <= 0.0 or _underline_accum >= 0.032:
			_underline_accum = 0.0
			queue_redraw()
	_was_pulsing = not _pulses.is_empty()


var _underline_accum := 0.0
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


func _fire_key() -> String:
	return Glyphs.of("fire")


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	for entry in slots:
		if not key_hidden(entry):
			out.append_array(Keycap.words(entry["key"]))
	if not slots.is_empty():
		var fire_key := _fire_key()
		if fire_key != "":
			out.append_array(Keycap.words(fire_key))
	return out


func word_colors() -> Array[Color]:
	var out: Array[Color] = []
	var append_unique := func(c: Color) -> void:
		var solid := Color(c, 1.0)
		if not out.any(func(x: Color): return x.is_equal_approx(solid)):
			out.append(solid)
	for entry in slots:
		if key_hidden(entry) or Keycap.words(entry["key"]).is_empty():
			continue
		var look := slot_look(entry)
		var ink: Color = look["cap_ink"]
		if bool(look["glyph"]):
			append_unique.call(ink)
		else:
			append_unique.call(UiTokens.INK.lerp(ink, ink.a) if ink.a < 0.99 else ink)
	if not slots.is_empty():
		var fire_key := _fire_key()
		if fire_key != "" and not Keycap.words(fire_key).is_empty():
			append_unique.call(UiTokens.TEXT)
	return out


func _draw() -> void:
	var rects := slot_rects()
	var items := []
	for entry in slots:
		var name := slot_name(entry)
		var rect := _slot_rect(entry, rects[name])
		_draw_socket(rect, entry)
		items.append([entry, rect, CHIP_SCALE if is_chip(entry) else 1.0])
	_draw_slot_bodies_batched(items)
	if _fitted != "":
		for item in items:
			if slot_name(item[0]) == _fitted:
				_draw_fit(item[1])
				break
	if not slots.is_empty():
		_draw_glyph()
	_draw_pointer()


func _draw_fit(rect: Rect2) -> void:
	var still := reduced_motion or UiTokens.reduced_motion
	var t := 1.0 - _fit_left / FIT_SECONDS
	var fade := 1.0 if still else 1.0 - smoothstep(0.32, 1.0, t)
	var pad := 3.0 if still else 2.5 + 8.0 * sin(t * PI)
	var ink := Color(_fit_ink.lerp(Palette.LEDGER_CREAM, FlashGuard.whiten(0.55)), fade)
	# Bright glowing halo pulse around the newly fitted socket so players spot the upgrade instantly.
	var glow_rect := rect.grow(10.0 + (0.0 if still else 12.0 * sin(t * PI)))
	draw_rect(glow_rect, Color(_fit_ink, FlashGuard.alpha(0.34 * fade)))
	draw_rect(rect.grow(2.0), Color(Palette.SODIUM, FlashGuard.info(0.92 * fade)), false, 3.0)
	for dir in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tip: Vector2 = rect.get_center() + dir * (rect.size * 0.5 + Vector2.ONE * pad)
		var cut := PackedVector2Array([tip - Vector2(dir.x * 15, 0), tip, tip - Vector2(0, dir.y * 15)])
		draw_polyline(cut, Color(UiDraw.OUTLINE, fade), 7.0, true)
		draw_polyline(cut, ink, 3.8, true)


func _draw_socket(rect: Rect2, entry: Dictionary) -> void:
	var selected: bool = entry.get("selected", false)
	var dim: bool = entry["state"] == "unavailable" or slot_reason(entry) == "empty"
	var edge := Palette.SODIUM if selected else Palette.COPPER.darkened(0.5 if dim else 0.25)
	_socket.border_color = edge
	_socket.set_border_width_all(2 if selected else 1)
	_socket.shadow_size = 1
	draw_style_box(_socket, rect.grow(1.0))
	if entry["state"] == "active":
		var top := rect.position + Vector2(UiDraw.CHAMFER, 1.0)
		draw_line(top, top + Vector2.RIGHT * (rect.size.x - 2.0 * UiDraw.CHAMFER), tint, 3.0)
	if selected:
		for side in [-1.0, 1.0]:
			var pin: Vector2 = rect.get_center() + Vector2.RIGHT * side * rect.size.x * 0.5
			var notch := PackedVector2Array([pin + Vector2(side * 5.0, -9.0), pin + Vector2(-side * 4.0, 0.0),
				pin + Vector2(side * 5.0, 9.0)])
			draw_polyline(notch, UiDraw.OUTLINE, 4.0, true)
			draw_colored_polygon(notch, edge)


func _draw_slot_bodies_batched(items: Array) -> void:
	var fleet_fill := UiTokens.hand_fill(UiTokens.Hand.FLEET)
	var fleet_edge := UiTokens.hand_edge(UiTokens.Hand.FLEET)
	var dash_pts := PackedVector2Array()
	var dash_cols := PackedColorArray()
	var hand_out_pts := PackedVector2Array()
	var hand_in_pts := PackedVector2Array()
	var hand_centres: Array[Vector2] = []
	var unavail_out := PackedVector2Array()
	var unavail_in := PackedVector2Array()
	var unavail_in_cols := PackedColorArray()
	var tex_calls: Array = []
	var sb_calls: Array = []
	var cap_calls: Array = []
	var badge_centres: Array[Vector2] = []
	var unavail_rects: Array[Rect2] = []
	var sweep_calls: Array = []
	for it in items:
		var entry: Dictionary = it[0]
		var rect: Rect2 = it[1]
		var scale: float = float(it[2])
		var name := slot_name(entry)
		var state: String = entry["state"]
		var look := slot_look(entry)
		var color: Color = tint if state == "active" else EventKinds.UI_ROWS.get("ability_" + state, {}).get("color", UiTokens.TEXT)
		var key_centre := Vector2(rect.get_center().x, SLOT + KEY_GAP + KEY_H * 0.5)
		var left := pulse_left(entry["id"])
		var radius := int(UiTokens.RADIUS * scale)
		var reason := slot_reason(entry)
		var well := rect.grow(-4.0 * scale)
		if state == "unavailable":
			unavail_rects.append(well)
		if reason == "clock":
			var frac := float(entry["cooldown_frac"])
			sweep_calls.append([well, frac])
			if frac >= 1.0 / 360.0:
				var centre := well.get_center()
				var angle := -PI * 0.5 + (1.0 - frac) * TAU
				var tip := centre + Vector2(cos(angle), sin(angle)) * (well.size.x * 0.5 - HAND * 1.5)
				hand_out_pts.append(centre)
				hand_out_pts.append(tip)
				hand_in_pts.append(centre)
				hand_in_pts.append(tip)
				hand_centres.append(centre)
		var icon_alpha: float = {"ready": 1.0, "active": 1.0, "cooling": 0.65 if reason == "clock" else 0.34, "unavailable": 0.3}[state]
		var icon: String = entry["icon"]
		if entry.has("gear_mark"):
			var light := 0.58 if state == "cooling" else icon_alpha
			tex_calls.append([entry.gear_mark, rect.grow(-scale), Color(Color.WHITE, light), Rect2()])
		elif entry.has("kit_mark"):
			tex_calls.append([entry.kit_mark, rect.grow(-1.5 * scale), Color(Color.WHITE, icon_alpha), Rect2()])
		else:
			tex_calls.append([Icons.texture(icon), rect.grow(-1.5 * scale), Icons.tint(icon, Color(tint, icon_alpha)), Rect2()])
		if state == "unavailable":
			var inset := 11.0 * scale
			var p0 := rect.position + Vector2(inset, rect.size.y - inset)
			var p1 := rect.end - Vector2(inset, rect.size.y - inset)
			unavail_out.append(p0)
			unavail_out.append(p1)
			unavail_in.append(p0)
			unavail_in.append(p1)
			unavail_in_cols.append(Color(color, 0.95))
		var flash := flash_color(name)
		if flash.a > 0.0:
			sb_calls.append(["wash", well, Color(flash, flash.a * 0.55), radius])
		var frame_color: Color = tint if left > 0.0 else (Color(flash, 1.0) if flash.a > 0.0 else color)
		if reason == "empty":
			var fc := frame_color if flash.a > 0.0 or left > 0.0 else frame_color.lightened(0.28)
			var r_d := well.grow(-1.0)
			var corners := [r_d.position, Vector2(r_d.end.x, r_d.position.y), r_d.end, Vector2(r_d.position.x, r_d.end.y)]
			for ci in 4:
				var a: Vector2 = corners[ci]
				var b: Vector2 = corners[(ci + 1) % 4]
				for d in DASHES:
					dash_pts.append(a.lerp(b, (d + 0.2) / DASHES))
					dash_pts.append(a.lerp(b, (d + 0.8) / DASHES))
					dash_cols.append(fc)
		elif state == "active" or left > 0.0 or flash.a > 0.0:
			sb_calls.append(["frame", well, frame_color, maxi(1, radius - 2)])
		var refund_left := refund_flash_left(name)
		if refund_left > 0.0:
			var row: Dictionary = EventKinds.UI_ROWS["cooldown_refunded"]
			tex_calls.append([Icons.shape(row["shape"]), rect.grow(-rect.size.x * 0.2), Color(row["color"], refund_left / PULSE_SECONDS), Rect2()])
		if look["doubled"]:
			sb_calls.append(["outer", rect.grow(3.0), Color(color, 0.8), radius + 2])
		if left > 0.0:
			var t := 1.0 - left / PULSE_SECONDS
			var reach := rect.size.x * (0.7 + 0.5 * t)
			tex_calls.append([Icons.shape(motif), Rect2(rect.get_center() - Vector2(reach, reach) * 0.5, Vector2(reach, reach)), Color(tint, 0.6 * (1.0 - t)), Rect2()])
		if name == "line" and line_loaded:
			var badge := Rect2(Vector2(rect.end.x - BADGE * 0.6, rect.position.y - BADGE * 0.4), Vector2(BADGE, BADGE))
			badge_centres.append(badge.get_center())
			tex_calls.append([Icons.texture(Icons.REEL), badge.grow(-2.0), Icons.tint(Icons.REEL, tint), Rect2()])
		if not key_hidden(entry):
			# Keep secondary chip keycaps (Shift, Z, F) readable over bright terrain instead of shrinking to 75%.
			cap_calls.append([key_centre, entry["key"], look, KEY_H * lerpf(scale, 1.0, 0.45)])
		var sections := charge_sections(entry)
		if not sections.is_empty():
			_draw_reserve(key_centre.x, SLOT * scale, sections, state)
	# Emit batched passes by primitive/material family
	for ur in unavail_rects:
		draw_rect(ur, Color(Palette.VERDIGRIS, 0.45))
	for sc in sweep_calls:
		_draw_sweep(sc[0], sc[1])
	for bc in badge_centres:
		UiDraw.badge_circle(self, bc, BADGE * 0.55, fleet_fill, fleet_edge)
	for tc in tex_calls:
		var region: Rect2 = tc[3]
		if region.has_area():
			draw_texture_rect_region(tc[0], tc[1], region, tc[2])
		else:
			UiDraw.icon(self, tc[0], tc[1], tc[2])
	for sb in sb_calls:
		if sb[0] == "wash":
			_sb_wash.bg_color = sb[2]
			_sb_wash.set_corner_radius_all(int(sb[3]))
			draw_style_box(_sb_wash, sb[1])
		elif sb[0] == "frame":
			_sb_frame.draw_center = false
			_sb_frame.border_color = sb[2]
			_sb_frame.set_border_width_all(2)
			_sb_frame.set_corner_radius_all(int(sb[3]))
			draw_style_box(_sb_frame, sb[1])
		else:
			_sb_outer.draw_center = false
			_sb_outer.border_color = sb[2]
			_sb_outer.set_border_width_all(2)
			_sb_outer.set_corner_radius_all(int(sb[3]))
			draw_style_box(_sb_outer, sb[1])
	if not dash_pts.is_empty():
		draw_multiline_colors(dash_pts, dash_cols, 2.5, false)
	if not unavail_out.is_empty():
		draw_multiline(unavail_out, UiDraw.OUTLINE, 5.0)
		draw_multiline_colors(unavail_in, unavail_in_cols, 2.8)
	if not hand_out_pts.is_empty():
		draw_multiline(hand_out_pts, UiDraw.OUTLINE, HAND + 2.2)
		draw_multiline(hand_in_pts, UiTokens.TEXT, HAND)
		for hc in hand_centres:
			draw_circle(hc, HAND * 1.9, UiDraw.OUTLINE)
			draw_circle(hc, HAND * 1.3, fleet_edge)
	for cc in cap_calls:
		_draw_cap(cc[0], cc[1], cc[2], cc[3])


func _draw_reserve(x: float, span: float, fills: Array[float], state: String) -> void:
	var centre := Vector2(x, SLOT + KEY_GAP + KEY_H + PIP_GAP + PIP)
	var gap := minf(3.0, span * 0.3 / fills.size())
	var width := (span - 2.0 - gap * (fills.size() - 1)) / fills.size()
	var rail := Rect2(centre - Vector2(span * 0.5, 4.5), Vector2(span, 9.0))
	draw_rect(rail, UiDraw.OUTLINE)
	var full := Palette.LEDGER_CREAM if state == "ready" else tint
	for i in fills.size():
		var slot := Rect2(rail.position + Vector2(1.0 + (width + gap) * i, 1.5), Vector2(width, 6.0))
		draw_rect(slot, Color("4b5263"))
		if fills[i] <= 0.0:
			continue
		slot.size.x *= fills[i]
		draw_rect(slot, full if fills[i] >= 0.999 else Palette.SODIUM)
		if fills[i] < 0.999:
			draw_rect(Rect2(slot.end - Vector2(1.0, 7), Vector2(2, 8)), Palette.LEDGER_CREAM)


func _slot_rect(entry: Dictionary, rect: Rect2) -> Rect2:
	var name := slot_name(entry)
	var look := slot_look(entry)
	rect.position += shake_offset(name)
	var left := pulse_left(entry["id"])
	if left > 0.0:
		rect = rect.grow(rect.size.x * PULSE_SCALE * 0.5 * sin(PI * (1.0 - left / PULSE_SECONDS)))
	if look["doubled"]:
		rect = rect.grow(2.0)
	rect.position.y -= look["lift"]
	return rect


func _draw_pointer() -> void:
	var rect := pointer_rect()
	if not rect.has_area():
		return
	if not reduced_motion:
		rect.position.y -= POINT_BOB * 0.5 * (1.0 + sin(_clock * TAU * POINT_HZ))
	var tip := Vector2(rect.get_center().x, rect.end.y)
	var points := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), tip])
	draw_colored_polygon(points, tint)
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[0]]), UiDraw.OUTLINE, 2.5, false)


func _draw_cap(at: Vector2, key: String, look: Dictionary, height: float) -> void:
	var rim: Color = look["cap_fill"] if look["glyph"] else Color(Palette.COPPER.lightened(0.18), 0.9)
	Keycap.draw(self, at, key, look["cap_ink"], height, look["cap_fill"], rim, _key_face)


func _draw_glyph() -> void:
	var fire_key := _fire_key()
	if fire_key == "":
		return
	var x := glyph_x if glyph_x >= 0.0 else glyph_target()
	var top := -GLYPH_GAP - GLYPH_H - UNDERLINE - 2.0
	var at := Vector2(x, top + GLYPH_H * 0.5)
	if Keycap.is_mouse(fire_key):
		UiDraw.badge_circle(self, at, GLYPH_H * 0.48, UiDraw.TRACK, Palette.SODIUM)
	var rect := Keycap.draw(self, at, fire_key, UiTokens.TEXT, GLYPH_H)
	var share := underline_share()
	if share > 0.0:
		var y := rect.end.y + 2.0 + UNDERLINE * 0.5
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), UiTokens.TEXT, UNDERLINE)


func _draw_sweep(rect: Rect2, frac: float) -> void:
	if frac < 1.0 / 360.0:
		return
	if frac >= 1.0 - 1.0 / 360.0:
		draw_rect(rect, Color(Palette.VERDIGRIS, 0.8))
		return
	var centre := rect.get_center()
	var half := rect.size * 0.5
	var stop := -PI * 0.5 + TAU
	var points := PackedVector2Array([centre])
	var angle := -PI * 0.5 + (1.0 - frac) * TAU
	while angle < stop:
		points.append(_edge(centre, half, angle))
		angle += SWEEP_STEP
	var last := _edge(centre, half, stop)
	if points[points.size() - 1].distance_to(last) > 0.01:
		points.append(last)
	if points.size() >= 3:
		draw_colored_polygon(points, Color(Palette.VERDIGRIS, 0.8))


static func _edge(centre: Vector2, half: Vector2, angle: float) -> Vector2:
	var dir := Vector2(cos(angle), sin(angle))
	var reach := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
	return centre + dir * reach
