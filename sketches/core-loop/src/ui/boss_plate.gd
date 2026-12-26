extends Control

const BossPosture := preload("res://src/combat/boss_posture.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Roster := preload("res://src/combat/roster.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Palette := preload("res://src/core/palette.gd")
const IconShapes := preload("res://src/core/icon_shapes.gd")
const Icons := preload("res://src/ui/icons.gd")


const SIZE := Vector2(236.0, 66.0)
# A rogue is met on the way and may be left standing: its plate is small and flat, says so, and shows what it pays.
const ROGUE_SIZE := Vector2(196.0, 44.0)
const ROGUE_FONT := UiTokens.CAPTION
const ROGUE_HEALTH_H := 6.0
const ROGUE_SAYS := "optional"
const GAVE_UP := "gave up"
const ROGUE_ALPHA := 0.75
const GEAR := 16.0
const GLANCE_SECONDS := 0.6
const FONT := UiTokens.LABEL
const HEALTH_H := 14.0
const SHARD_GAP := 4.0
const SHARD_LEAN := 3.0
const SHARD_DROP := 3.0
const MARGIN := float(UiTokens.GAP_L)
const CRACK_SECONDS := 0.9
const NO_HAND := -1
# How long the plate of a rogue, which has no fight to begin, outstays it once it left the picture.
const SEEN_SECONDS := 3.0
# How long the empty bar of a beaten Warden stands. He may take longer to fall.
const EMPTY_SECONDS := 0.9
# The name is said as the bar comes up. So long after that the plate is only its bar, this high.
const NAME_SECONDS := 3.0
const THIN_H := 26.0
const THIN_TOP := 6.0
const FOLD_SECONDS := 0.2
# It steps so far to one side, this fast, when the place to hit comes nearer to it than ROOM.x. The place it goes to, and
# the middle before it comes back, have to be clear by ROOM.y; the middle for so long.
const ASIDE := 260.0
const ASIDE_SPEED := 1800.0
const ROOM := Vector2(10.0, 40.0)
const BACK_SECONDS := 1.0
static var reduced_motion := false

var _gear := IconShapes.raster(Icons.glyph_of("res_scrap"))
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
var _sig_wear := -1.0
var _seen_left := 0.0
# How a begun fight's bar leaves (core/worlds.gd FIGHT_BAR). Empty: it goes with the machine.
var leaves := {}
var _begun := false
var _far := false
var _far_for := 0.0
var _empty_for := 0.0
var _named_for := 0.0
var _fold := 0.0
# Where it wants to stand: 0 in the middle, 1 to the right and -1 to the left. And how far from the middle it is.
var _side := 0
var _aside := 0.0
var _free_for := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	size = SIZE


func bind(warden: Node3D, phases = null) -> void:
	unbind()
	_warden = warden
	_glance_left = 0.0
	_seen_left = 0.0
	_begun = false
	_far = false
	_far_for = 0.0
	_empty_for = 0.0
	_named_for = 0.0
	_fold = 0.0
	_side = 0
	_aside = 0.0
	_free_for = 0.0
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
	return fights and not _warden.is_dead() and _warden.get("sent_home") != true


# `here`: the machine is in the picture this frame. `away_m`: how far the ball is from its home. A fight's
# bar comes with the first sight of the machine, and then stays until it is won or the ball has left.
func watch(here: bool, delta: float, away_m := 0.0) -> void:
	var was := in_mind()
	_seen_left = SEEN_SECONDS if here else maxf(0.0, _seen_left - delta)
	if not leaves.is_empty():
		_far = not leaves.closed and away_m > (leaves.back_m if _far else leaves.leave_m)
		_far_for = _far_for + delta if _far else 0.0
		if _far_for >= leaves.leave_s:
			_begun = false
		elif here and not _far:
			_begun = true
	_empty_for = _empty_for + delta if _beaten() else 0.0
	if was != in_mind():
		queue_redraw()


# Shown, and not beaten for longer than it takes to see the bar go empty.
func in_mind() -> bool:
	return (_seen_left > 0.0 if leaves.is_empty() else _begun) and _empty_for < EMPTY_SECONDS


# The plate as it is drawn now, in screen pixels.
func drawn_rect() -> Rect2:
	return Rect2(get_global_rect().position + Vector2(_aside, 0.0), _drawn_size())


func _drawn_size() -> Vector2:
	return Vector2(size.x, lerpf(size.y, THIN_H, _fold))


# `places`: what is to be hit, as rectangles on the screen. `taken`: what stands beside the plate already.
func give_way(places: Array[Rect2], taken: Array[Rect2], delta: float) -> void:
	if not active() or not in_mind():
		return
	var was := [_fold, _aside]
	_named_for += delta
	if _named_for >= NAME_SECONDS and not rogue():
		_fold = 1.0 if reduced_motion else minf(1.0, _fold + delta / FOLD_SECONDS)
	var clear := func(side: int, room: float) -> bool:
		var there := Rect2(get_global_rect().position + Vector2(side * ASIDE, 0.0), _drawn_size())
		return not places.any(func(place): return there.grow(room).intersects(place)) \
			and (side == 0 or not taken.any(func(other): return other.has_area() and there.intersects(other)))
	_free_for = _free_for + delta if clear.call(0, ROOM.y) else 0.0
	if _side != 0 and _free_for >= BACK_SECONDS:
		_side = 0
	elif not clear.call(_side, ROOM.x):
		for side: int in [1, -1, 0]:
			if clear.call(side, ROOM.y):
				_side = side
				break
	_aside = _side * ASIDE if reduced_motion else move_toward(_aside, _side * ASIDE, ASIDE_SPEED * delta)
	if was != [_fold, _aside]:
		queue_redraw()


# All its parts are broken. A boss with phases may stand so between two of them.
func _beaten() -> bool:
	return _phases == null and active() and not rogue() and _warden.chunks_left() <= 0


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
	return Array(plate_name().split(" ", false)) if _fold <= 0.0 else []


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
		if _warden.has_method("fight_left"):
			return _warden.fight_left()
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


func rogue_says() -> String:
	return GAVE_UP if _warden.has_method("gave_up") and _warden.gave_up() else ROGUE_SAYS


# What it leaves for whoever beats it, in scrap.
func pays() -> int:
	return int(_warden.pays()) if active() and _warden.has_method("pays") else 0


func name_width() -> float:
	return UiDraw.width(_label(), FONT) if is_instance_valid(_warden) else 0.0


func _label() -> String:
	return rogue_label() if rogue() else _name()


func shows_guard() -> bool:
	return not is_instance_valid(_warden) or not _warden.get_meta("guardless", false)


func rest_size() -> Vector2:
	if rogue():
		return ROGUE_SIZE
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
	var wr := wear()
	if anim_active or h != _sig_hand or b != _sig_bar or g != _sig_glyph or ph != _sig_phase or bk != _sig_bank or ch != _sig_chunks or wr != _sig_wear:
		_was_active = true
		_sig_hand = h
		_sig_bar = b
		_sig_glyph = g
		_sig_phase = ph
		_sig_bank = bk
		_sig_chunks = ch
		_sig_wear = wr
		queue_redraw()


func _exit_tree() -> void:
	unbind()


# The name, and one bar in as many parts as the boss has: what is left of it, and nothing else.
func _draw() -> void:
	if not active() or not in_mind():
		return
	draw_set_transform(Vector2(_aside, 0.0))
	if rogue():
		_draw_rogue()
		return
	UiDraw.steel_plate(self, Rect2(Vector2.ZERO, _drawn_size()))
	if _fold <= 0.0:
		var words := _label()
		UiDraw.text(self, (size.x - UiDraw.width(words, FONT)) * 0.5, 19.0, words, FONT, Palette.LEDGER_CREAM)
	var line := Rect2(MARGIN, lerpf(38.0, THIN_TOP, _fold), size.x - MARGIN * 2.0, HEALTH_H)
	draw_rect(line.grow(2.0), UiDraw.OUTLINE)
	var parts := _parts()
	var part := line.size.x / parts
	var whole := roundi(health() * parts) - (1 if wear() > 0.0 else 0)
	draw_rect(Rect2(line.position, Vector2(part * whole, line.size.y)), Palette.LEDGER_CREAM)
	var piece := Rect2(line.position + Vector2(part * whole, 0.0), Vector2(part, line.size.y))
	if worked() > 0.0:
		draw_colored_polygon(rest_of(piece, worked()), Palette.LEDGER_CREAM)
	elif wear() > 0.0:
		for shard in shards(piece, wear()):
			draw_colored_polygon(shard, Palette.LEDGER_CREAM)
	for i in range(1, parts):
		var x := line.position.x + line.size.x * i / parts
		draw_line(Vector2(x, line.position.y), Vector2(x, line.end.y), UiDraw.OUTLINE, 3.0)


# One line and a thin bar: which one it is, that it may be passed, and the scrap it pays.
func _draw_rogue() -> void:
	var pad := float(UiTokens.GAP_S)
	UiDraw.pill(self, Rect2(Vector2.ZERO, size), UiTokens.STEEL_FILL, UiTokens.STEEL_EDGE, ROGUE_ALPHA)
	var named := UiDraw.text(self, pad * 2.0, 16.0, rogue_label(), ROGUE_FONT, Palette.LEDGER_CREAM)
	UiDraw.text(self, pad * 3.0 + named, 16.0, rogue_says(), ROGUE_FONT, Palette.LEDGER_CREAM.darkened(0.2))
	if pays() > 0:
		var worth := str(pays())
		var at := size.x - pad * 2.0 - UiDraw.width(worth, ROGUE_FONT, true)
		UiDraw.text(self, at, 16.0, worth, ROGUE_FONT, Palette.LEDGER_CREAM, true)
		UiDraw.icon(self, _gear, Rect2(at - GEAR - 3.0, 8.0, GEAR, GEAR), Palette.LEDGER_CREAM)
	var line := Rect2(pad * 2.0, 29.0, size.x - pad * 4.0, ROGUE_HEALTH_H)
	draw_rect(line.grow(1.0), UiDraw.OUTLINE)
	draw_rect(Rect2(line.position, Vector2(line.size.x * health(), line.size.y)), Palette.LEDGER_CREAM)


# How far the fight itself says the piece in work is done, 0 where it does not count that.
func worked() -> float:
	return _warden.work() if active() and _warden.has_method("work") and guard_fields().is_empty() and _asks().is_empty() else 0.0


# What stands of a piece whose work is counted: shorter by exactly that share, with a broken end. A few
# shards would look the same for two different counts, and the player would see a blow do nothing.
static func rest_of(piece: Rect2, done: float) -> PackedVector2Array:
	var end := maxf(1.0, piece.size.x * (1.0 - clampf(done, 0.0, 1.0)))
	var lean := minf(SHARD_LEAN, end * 0.5)
	return PackedVector2Array([piece.position, piece.position + Vector2(end, 0.0), piece.position + Vector2(end - lean, piece.size.y), piece.position + Vector2(0.0, piece.size.y)])


# A damaged piece as it lies: broken across, its shards knocked out of line, as long as ever.
static func shards(piece: Rect2, worn: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var count := 2 + floori(clampf(worn, 0.0, 0.99) * 3.0)
	for i in count:
		var left := piece.position.x + piece.size.x * i / count + (SHARD_GAP * 0.5 if i > 0 else 0.0)
		var right := piece.position.x + piece.size.x * (i + 1) / count - (SHARD_GAP * 0.5 if i < count - 1 else 0.0)
		var lean_left := SHARD_LEAN if i > 0 else 0.0
		var lean_right := SHARD_LEAN if i < count - 1 else 0.0
		var top := piece.position.y + (SHARD_DROP if i % 2 == 1 else 0.0)
		var bottom := piece.end.y - (0.0 if i % 2 == 1 else SHARD_DROP)
		out.append(PackedVector2Array([Vector2(left + lean_left, top), Vector2(right + lean_right, top),
			Vector2(right - lean_right, bottom), Vector2(left - lean_left, bottom)]))
	return out


# How much of it is left, in whole pieces: a damaged one counts until it is gone.
func health() -> float:
	if not active():
		return 0.0
	if rogue():
		return bar_fraction()
	return clampf(float(_warden.chunks_left()) / _parts(), 0.0, 1.0)


# A machine that counts blows says how many this piece wants and has had: {"of", "done"}. Empty for any other.
func guard_fields() -> Dictionary:
	return _warden.guard_fields() if active() and _warden.has_method("guard_fields") else {}


# How far the piece now being worked on is broken.
func wear() -> float:
	if not active() or rogue() or _warden.chunks_left() <= 0:
		return 0.0
	var fields := guard_fields()
	if not fields.is_empty():
		return clampf(float(fields["done"]) / fields["of"], 0.0, 1.0)
	var asks := _asks()
	var done := 1.0 - float(asks.left) / maxf(asks.of, 1.0) if not asks.is_empty() else 0.0
	if _warden.has_method("work"):
		done = maxf(done, _warden.work())
	return maxf(done, 0.01 if _warden.chunk_cracked() else 0.0)


func _parts() -> int:
	return _warden.chunk_count() if _warden.has_method("chunk_count") else BossPosture.CHUNKS


# How far its guard is broken, 0 while it is open. And the share of its open time still to run.
# Where blows are counted they wear the piece, and the guard opens by itself: there is nothing to say about it.
func guard() -> float:
	return bar_fraction() if active() and not rogue() and shows_guard() and not _open() and guard_fields().is_empty() else 0.0


func open_left() -> float:
	if active() and not rogue() and _warden.has_method("shows_open") and _warden.shows_open() != _open():
		# Its fight opens and shuts it without a clock.
		return 1.0 if _warden.shows_open() else 0.0
	if not active() or not _open():
		return 0.0
	# A machine that times its own opening runs the ring by that clock.
	if not rogue() and _warden.has_method("open_share") and _warden.open_share() >= 0.0:
		return maxf(0.01, _warden.open_share())
	return 1.0 if rogue() else maxf(0.01, bar_fraction())


func body() -> Node3D:
	return _warden if active() else null


# What the edge of the picture points at: a rogue only while it fights.
func foe() -> Node3D:
	return null if rogue() and _warden.has_method("in_the_fight") and not _warden.in_the_fight() else body()


static func phase_color() -> Color:
	return EventKinds.color("boss_phase_changed")
