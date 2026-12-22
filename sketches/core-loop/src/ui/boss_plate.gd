extends Control

const BossPosture := preload("res://src/combat/boss_posture.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Roster := preload("res://src/combat/roster.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Palette := preload("res://src/core/palette.gd")


const SIZE := Vector2(236.0, 66.0)
const GLANCE_SECONDS := 0.6
const FONT := UiTokens.LABEL
const HEALTH_H := 14.0
const MARGIN := float(UiTokens.GAP_L)
const CRACK_SECONDS := 0.9
const NO_HAND := -1
static var reduced_motion := false

var _warden: Node3D
var _events
var _glance_left := 0.0
var _phases
var _seen_phase := 0
var _turn_age := -1.0
var _was_active := false
var _poll_accum := 0.0
var _sig_hand := -1
var _sig_bar := -1.0
var _sig_glyph := ""
var _sig_phase := -1
var _sig_bank := -1.0
var _sig_chunks := -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	size = SIZE


func bind(warden: Node3D, phases = null) -> void:
	unbind()
	_warden = warden
	_glance_left = 0.0
	_phases = phases
	_seen_phase = phase()
	_turn_age = -1.0
	_fit()
	var fleet = warden.get("fleet") if is_instance_valid(warden) else null
	if fleet != null:
		_events = fleet.events()
		_events.strike_deflected.connect(_on_deflected)
	queue_redraw()


func unbind() -> void:
	if _events != null and is_instance_valid(_events) and _events.strike_deflected.is_connected(_on_deflected):
		_events.strike_deflected.disconnect(_on_deflected)
	_events = null
	_warden = null
	_glance_left = 0.0
	_phases = null
	_seen_phase = 0
	_turn_age = -1.0
	_was_active = false
	_poll_accum = 0.0
	_sig_hand = -1
	_fit()
	queue_redraw()


func active() -> bool:
	if (_warden != null or _events != null) and not is_instance_valid(_warden):
		unbind()
	if not is_instance_valid(_warden):
		return false
	var fights: bool = rogue() or (_warden.has_method("fight") and _warden.fight() == "posture")
	return fights and not _warden.is_dead()


func hand() -> int:
	if not is_instance_valid(_warden):
		return NO_HAND
	if rogue():
		return UiTokens.Hand.ROGUE
	return UiTokens.Hand.FLEET if _fleet_body() else UiTokens.Hand.OLD_WORKS


func rogue() -> bool:
	return crew() != ""


func crew() -> String:
	if not is_instance_valid(_warden):
		return ""
	var row = _warden.get("row")
	return String(row.get("crew", "")) if row is Dictionary else ""


func drawn_words() -> Array:
	return Array(plate_name().split(" ", false))


func word_colors() -> Array[Color]:
	if not active():
		return []
	return [Palette.LEDGER_CREAM]


func drawn_number() -> String:
	return crew() if active() else ""


func name_held() -> bool:
	var node := get_parent()
	while node != null:
		var game = node.get("game")
		if game != null:
			var presentation = game.get("presentation")
			return presentation != null and presentation.names_boss()
		node = node.get_parent()
	return false


func plate_name() -> String:
	return _name() if active() else ""


func _name() -> String:
	if rogue():
		return ""
	if _warden.has_meta("plate_name"):
		var tagged := String(_warden.get_meta("plate_name"))
		if not tagged.is_empty():
			return tagged
	if _fleet_body():
		return String(EventKinds.hud("boss_arena_entered"))
	var variant = _warden.get("variant")
	return Roster.warden_name(String(_warden.family), String(variant) if variant != null else "")


func _fleet_body() -> bool:
	return not rogue() and not _warden.has_meta("plate_name") and _warden.get("family") == null


func pips() -> Array:
	var list: Array = []
	if not active() or rogue():
		return list
	var own := _asks()
	var count: Dictionary = own if not own.is_empty() else {"of": _parts(), "left": int(_warden.chunks_left())}
	var left: int = count.left
	for i in count.of:
		list.append({"filled": i < left, "cracked": i == left - 1 and _warden.chunk_cracked()})
	return list


# A fight may count something nearer than its phases, like the crashes left in this one.
func _asks() -> Dictionary:
	return _warden.tally() if _warden.has_method("tally") else {}


func bar_fraction() -> float:
	if not active():
		return 0.0
	if rogue():
		return clampf(float(_warden.hp) / maxf(float(_warden.max_hp), 1.0), 0.0, 1.0)
	if _warden.staggered():
		return clampf(_warden.stagger_left() / BossPosture.STAGGER_SECONDS, 0.0, 1.0)
	return clampf(_warden.posture() / BossPosture.FULL, 0.0, 1.0)


func crack_color() -> Color:
	return crack_color_for(active() and _open())


func bar_color() -> Color:
	if banking():
		return phase_color()
	return bar_color_for(active() and _open())


func _open() -> bool:
	return _warden.is_weak() if rogue() else _warden.staggered()


func banking() -> bool:
	return active() and _warden.has_method("banking") and _warden.banking()


func bank_cap() -> float:
	return clampf(_warden.bank_cap(), 0.0, 1.0) if banking() and _warden.has_method("bank_cap") else 0.0


static func crack_color_for(open: bool) -> Color:
	return EventKinds.state_color("chunk_shatter") if open else EventKinds.role_color("neutral")


static func bar_color_for(open: bool) -> Color:
	return EventKinds.state_color("open") if open else EventKinds.role_color("neutral")


static func crack_backing() -> Color:
	return UiDraw.OUTLINE


func glyph_id() -> String:
	if not active():
		return ""
	if _open():
		return "open"
	if rogue():
		return ""
	return "glancing" if _glance_left > 0.0 else "posture_step"


func glyph_color() -> Color:
	return EventKinds.state_color(glyph_id()) if glyph_id() != "" else EventKinds.role_color("neutral")


func phase_count() -> int:
	return int(_phases.phases) if _phases != null else 1


func phase() -> int:
	return int(_phases.phase) if _phases != null else 0


func phased() -> bool:
	return active() and phase_count() > 1


func phase_pips() -> Array:
	var list: Array = []
	if not phased():
		return list
	var now := phase()
	for i in phase_count():
		list.append("spent" if i + 1 < now else ("live" if i + 1 == now else "ahead"))
	return list


func turn_age() -> float:
	return _turn_age


func advance(delta: float) -> void:
	_glance_left = maxf(0.0, _glance_left - delta)
	if _turn_age >= 0.0:
		_turn_age += delta
		if _turn_age >= CRACK_SECONDS:
			_turn_age = -1.0
	var now := phase()
	if now > _seen_phase and now >= 2:
		_turn_age = 0.0
	_seen_phase = now


func rogue_label() -> String:
	var num := crew()
	return "Unit %s" % num if num != "" else "Rogue"


func name_width() -> float:
	return UiDraw.width(_label(), FONT) if is_instance_valid(_warden) else 0.0


func _label() -> String:
	return rogue_label() if rogue() else _name()


func shows_guard() -> bool:
	return not is_instance_valid(_warden) or not _warden.get_meta("guardless", false)


func rest_size() -> Vector2:
	return Vector2(maxf(SIZE.x, name_width() + MARGIN * 2.0), SIZE.y)


func _fit() -> void:
	var want := rest_size()
	custom_minimum_size = want
	size = want


func _on_deflected(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
	if enemy == _warden:
		_glance_left = GLANCE_SECONDS


func _process(delta: float) -> void:
	if not _was_active and not active():
		return
	var had_glance := _glance_left > 0.0
	var had_turn := _turn_age >= 0.0
	advance(delta)
	var live := active()
	if not live:
		if _was_active:
			_was_active = false
			_poll_accum = 0.0
			queue_redraw()
		return
	var anim_active := not _was_active or had_turn or _turn_age >= 0.0
	var glance_edge := had_glance != (_glance_left > 0.0) or (had_glance and _sig_glyph == "posture_step")
	if not anim_active and not glance_edge and delta > 0.0:
		_poll_accum += delta
		if _poll_accum < 0.032:
			return
		_poll_accum = 0.0
	else:
		_poll_accum = 0.0
	var h := hand()
	var b := snappedf(bar_fraction(), 0.001)
	var g := glyph_id()
	var ph := phase()
	var bk := snappedf(bank_cap(), 0.01)
	var ch := -1.0 if rogue() else health()
	if anim_active or h != _sig_hand or b != _sig_bar or g != _sig_glyph or ph != _sig_phase or bk != _sig_bank or ch != _sig_chunks:
		_was_active = true
		_sig_hand = h
		_sig_bar = b
		_sig_glyph = g
		_sig_phase = ph
		_sig_bank = bk
		_sig_chunks = ch
		queue_redraw()


func _exit_tree() -> void:
	unbind()


# The name, and one bar in as many parts as the boss has: what is left of it, and nothing else.
func _draw() -> void:
	if not active():
		return
	UiDraw.steel_plate(self, Rect2(Vector2.ZERO, size))
	var mid := size.x * 0.5
	var words := _label()
	UiDraw.text(self, mid - UiDraw.width(words, FONT) * 0.5, 19.0, words, FONT, Palette.LEDGER_CREAM)
	var line := Rect2(MARGIN, 38.0, size.x - MARGIN * 2.0, HEALTH_H)
	draw_rect(line.grow(2.0), UiDraw.OUTLINE)
	draw_rect(Rect2(line.position, Vector2(line.size.x * health(), line.size.y)), Palette.LEDGER_CREAM)
	if rogue():
		return
	var parts := _parts()
	for i in range(1, parts):
		var x := line.position.x + line.size.x * i / parts
		draw_line(Vector2(x, line.position.y), Vector2(x, line.end.y), UiDraw.OUTLINE, 3.0)
	if _warden.chunk_cracked():
		var at := Vector2(line.position.x + line.size.x * health() - line.size.x * 0.5 / parts, line.get_center().y)
		draw_polyline(PackedVector2Array([at + Vector2(-3.0, -HEALTH_H * 0.5), at + Vector2(3.0, -2.0), at + Vector2(-3.0, 2.0), at + Vector2(3.0, HEALTH_H * 0.5)]), UiDraw.OUTLINE, 3.0, true)


# How much of it is left.
func health() -> float:
	if not active():
		return 0.0
	if rogue():
		return bar_fraction()
	var left := float(_warden.chunks_left())
	# A phase that counts its own asks eats its part of the bar one ask at a time.
	var asks := _asks()
	if not asks.is_empty() and left > 0.0:
		left += float(asks.left) / maxf(asks.of, 1.0) - 1.0
	return clampf(left / _parts(), 0.0, 1.0)


func _parts() -> int:
	return _warden.chunk_count() if _warden.has_method("chunk_count") else BossPosture.CHUNKS


# How far its guard is broken, 0 while it is open. And the share of its open time still to run.
func guard() -> float:
	return bar_fraction() if active() and not rogue() and shows_guard() and not _open() else 0.0


func open_left() -> float:
	if not active() or not _open():
		return 0.0
	return 1.0 if rogue() else maxf(0.01, bar_fraction())


func body() -> Node3D:
	return _warden if active() else null


static func phase_color() -> Color:
	return EventKinds.color("boss_phase_changed")
