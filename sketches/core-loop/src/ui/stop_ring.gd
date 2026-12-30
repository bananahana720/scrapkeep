extends Control

# Red light round a slow ball, drawn over it: a solid wedge closes in from each attacker's side
# and touches the ball as its hit lands. Two cream arrowheads show the side nobody covers.
# A machine the player has not seen that calls out (enemy.gd) has a long spike instead, that points away from the ball at
# the machine and goes with it, and carries that machine's badge at its end, the one it has when it hits. While a hit already
# closes in from that side, its own or another's, the wedge of that hit alone speaks for the side. No spike stands on the way out.
# It lies on top of every other sign, and the lamp at the edge and the keys go out of its way (rooms).
# Both hold for the marks of a strike the ball rolls through as well (danger_mark.gd). What just hit from there (hurt_mark.gd) comes first too.
# Up is ahead of the camera, down is behind it.

const LandingBook := preload("res://src/combat/landing_book.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")

const BALL_RADIUS_M := 1.05
# Screen sizes at a 1080 line viewport.
const RING_PAD := 46.0
const RING_MIN := 92.0
const WEDGE_LENGTH := 44.0
const WEDGE_REACH := 120.0
const WEDGE_HALF := 17.0
const WEDGE_GROW := 9.0
# A circle on the ground seen from above reads a little flat.
const SQUASH := 0.82
const LINGER_S := 0.6
const CHEVRON_RUN := 1.1
const CALL_FACT := "machine_calls"
const CALL_S := 1.5
# The spike: how far off the ring it begins, beyond the two arrowheads of the way out, its length and half its width, with an ink rim so that it stands off rust.
const SPIKE_GAP := 64.0
const SPIKE_LENGTH := 80.0
const SPIKE_HALF := 15.0
const SPIKE_NOTCH := 18.0
const SPIKE_RIM := 7.0
const BADGE := 52.0
const BADGE_STROKE := 7.0
const BADGE_UNDER := 5.0
# It shoots out to its length in this time, and is gone in that.
const SPIKE_IN_S := 0.12
const SPIKE_OUT_S := 0.2
# Above the edge marks (1), as high as the other danger marks.
const ON_TOP := 2
# The machine that called stood no further than this from where the call came from.
const CALLER_M := 1.0

# A spike gives way to a hit or to the way out within the first angle, until that is further off than the second.
var same_side := Vector2(cos(deg_to_rad(25.0)), cos(deg_to_rad(35.0)))

var game
# Wedges as last drawn, for checks: attacker id, how far in (0 to 1), and the
# screen direction it comes from.
var wedges: Array = []
# The screen direction of the arrowheads, ZERO while there are none.
var way := Vector2.ZERO
# The other marks round the ball, each with sides().
var beside: Array = []
# A machine that called out: itself, where it was last, and how long its spike still shows.
var _calls: Array[Dictionary] = []
var _linger := 0.0
# The layer the spikes are drawn on.
var spikes: Control
var _run := 0.0


func setup(game_ref) -> void:
	game = game_ref
	name = "StopRing"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.events.world_fact.connect(_on_fact)
	spikes = Control.new()
	spikes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spikes.texture_filter = texture_filter
	spikes.z_index = ON_TOP
	var _drawn := spikes.draw.connect(_draw_spikes)
	add_child(spikes)


func _on_fact(kind: String, at: Vector3) -> void:
	if kind == CALL_FACT:
		var who := _caller(at)
		var heard := {"at": at, "left": CALL_S, "covered": false, "who": who, "id": who.get_instance_id() if who != null else 0,
			"foe": FoeShapes.id_of(String(who.get("kind"))) if who != null else FoeShapes.NEUTRAL}
		_calls.append(heard)
		if who != null and who.has_signal("died"):
			# In a big fight a dead machine is not freed but kept for the next one, so its node says nothing.
			var _told := Signal(who, "died").connect(func(_at: Vector3, _value: int) -> void: heard.left = 0.0, CONNECT_ONE_SHOT)


# The machine that stands where the call came from.
func _caller(at: Vector3) -> Node3D:
	var nearest: Node3D = null
	var apart := CALLER_M
	for machine: Node3D in get_tree().get_nodes_in_group("enemy"):
		var off := machine.global_position.distance_to(at)
		if off < apart:
			nearest = machine
			apart = off
	return nearest


func shown() -> bool:
	return _linger > 0.0


func _process(delta: float) -> void:
	var was := shown() or not wedges.is_empty()
	wedges = []
	way = Vector2.ZERO
	var closing := {}
	if game != null and game.flow.in_play() and LandingBook.slow():
		for hit in LandingBook.incoming():
			if hit.left <= hit.warn:
				closing[hit.by] = true
				wedges.append({"id": hit.id, "near": 1.0 - clampf(hit.left / maxf(hit.warn, 0.001), 0.0, 1.0),
					"dir": _screen_dir(hit.from)})
		_linger = LINGER_S if not wedges.is_empty() else maxf(0.0, _linger - delta)
	else:
		_linger = 0.0
	if shown():
		var out: Vector3 = game.combat.open_way()
		if out != Vector3.ZERO:
			way = _screen_dir(game.player.shown_position() + out)
	for one in _calls:
		one.left -= delta
		if is_instance_valid(one.who):
			one.at = one.who.global_position
		elif one.id != 0:
			one.left = 0.0
	_calls = _calls.filter(func(one): return one.left > 0.0 and game != null and game.flow.in_play())
	var taken := _taken_sides() if not _calls.is_empty() else []
	for one in _calls:
		var dir := _screen_dir(one.at)
		var limit := same_side.y if one.covered else same_side.x
		# The other mark flattens the ground more than this ring does: near on the screen counts, and near on the ground.
		one.covered = taken.any(func(side: Dictionary) -> bool: return _drawn_dir(dir).dot(side.drawn) > limit or dir.dot(side.ground) > limit)
		if not closing.has(one.id) and not one.covered:
			wedges.append({"id": 0, "near": 0.0, "dir": dir, "left": one.left, "foe": one.foe})
	_run = fmod(_run + delta / CHEVRON_RUN, 1.0)
	if was or not wedges.is_empty() or shown():
		queue_redraw()
		spikes.queue_redraw()


# Every side round the ball where another mark stands.
func _taken_sides() -> Array:
	var taken: Array = wedges.map(func(hit: Dictionary) -> Dictionary: return {"drawn": _drawn_dir(hit.dir), "ground": hit.dir})
	if way != Vector2.ZERO:
		taken.append({"drawn": _drawn_dir(way), "ground": way})
	for mark: Variant in beside:
		@warning_ignore("unsafe_method_access")
		for side: Dictionary in mark.sides():
			taken.append({"drawn": side.drawn, "ground": _screen_dir(side.at) if side.has("at") else side.drawn})
	return taken


func _screen_dir(point: Vector3) -> Vector2:
	return ground_dir(game.camera.cam, game.player.shown_position(), point)


# Where a world point lies from the ball, as a direction on the screen: up is ahead, down is behind.
static func ground_dir(cam: Camera3D, ball: Vector3, point: Vector3) -> Vector2:
	var forward := -cam.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.05:
		forward = cam.global_basis.y
		forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var to := point - ball
	var out := Vector2(to.dot(right), -to.dot(forward))
	return out.normalized() if out.length() > 0.05 else Vector2.DOWN


func _drawn_dir(dir: Vector2) -> Vector2:
	return Vector2(dir.x, dir.y * SQUASH).normalized()


func on_ring(centre: Vector2, dir: Vector2, radius: float) -> Vector2:
	return centre + Vector2(dir.x, dir.y * SQUASH) * radius


## {centre, ball_px, scale_px, radius} on the screen, empty while there is nothing to draw or no ball to draw it round.
func screen_place() -> Dictionary:
	if game == null or not shown() and wedges.is_empty():
		return {}
	var cam: Camera3D = game.camera.cam
	var ball: Vector3 = game.player.shown_position()
	if cam.is_position_behind(ball):
		return {}
	var scale_px := get_viewport_rect().size.y / 1080.0
	var centre := cam.unproject_position(ball)
	var ball_px := centre.distance_to(cam.unproject_position(ball + cam.global_basis.x * BALL_RADIUS_M))
	return {"centre": centre, "ball_px": ball_px, "scale_px": scale_px, "radius": maxf(ball_px + RING_PAD * scale_px, RING_MIN * scale_px)}


## What the spikes cover on the screen at their whole length, the blade and the badge apart: no other sign belongs there.
func rooms() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var ring := screen_place() if is_visible_in_tree() else {}
	if ring.is_empty():
		return out
	var scale_px: float = ring.scale_px
	var centre: Vector2 = ring.centre
	var reach: float = ring.radius + SPIKE_GAP * scale_px
	for wedge: Dictionary in wedges:
		if not wedge.has("left"):
			continue
		var foot := on_ring(centre, wedge.dir, reach)
		var dir := centre.direction_to(foot)
		var blade := Rect2(foot, Vector2.ZERO).expand(foot + dir * SPIKE_LENGTH * scale_px)
		out.append(blade.grow((SPIKE_HALF * maxf(absf(dir.x), absf(dir.y)) + SPIKE_RIM) * scale_px))
		out.append(Rect2(foot + dir * badge_ahead() * scale_px, Vector2.ZERO).grow((FoeShapes.badge_radius(BADGE, BADGE_STROKE) + (BADGE_STROKE + BADGE_UNDER) * 0.5) * scale_px))
	return out


func _draw_spikes() -> void:
	var ring := screen_place()
	if ring.is_empty():
		return
	for wedge: Dictionary in wedges:
		if wedge.has("left"):
			_draw_spike(spikes, ring.centre, ring.radius, ring.scale_px, wedge)


func _draw() -> void:
	var ring := screen_place()
	if ring.is_empty():
		return
	var centre: Vector2 = ring.centre
	var ball_px: float = ring.ball_px
	var scale_px: float = ring.scale_px
	var radius: float = ring.radius
	if shown():
		_draw_way_out(centre, radius, scale_px)
	for wedge: Dictionary in wedges:
		if wedge.has("left"):
			continue
		var near: float = wedge.near
		var tip_at := lerpf(radius + WEDGE_REACH * scale_px, ball_px * 0.92, near)
		var half := (WEDGE_HALF + WEDGE_GROW * near) * scale_px
		var dir: Vector2 = wedge.dir
		var tip := on_ring(centre, dir, tip_at)
		var base := on_ring(centre, dir, tip_at + WEDGE_LENGTH * scale_px)
		var side := (base - tip).orthogonal().normalized() * half
		var glow := (tip - base) * 0.5 * near
		draw_colored_polygon(PackedVector2Array([tip, base + side * 1.5 - glow, base - side * 1.5 - glow]), Color(Palette.HAZARD, 0.25))
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), Color(Palette.HAZARD, lerpf(0.55, 1.0, near)))


# The corners of a spike that points along `dir`: tip, one barb, the notch in its back, the other barb.
static func spike(foot: Vector2, dir: Vector2, length: float, half: float, notch: float) -> PackedVector2Array:
	var side := dir.orthogonal() * half
	return PackedVector2Array([foot + dir * length, foot + side, foot + dir * notch, foot - side])


# How far beyond a spike's foot the middle of its badge lies, at a 1080 line viewport.
static func badge_ahead() -> float:
	return SPIKE_LENGTH + FoeShapes.badge_radius(BADGE, BADGE_STROKE) + (BADGE_STROKE + BADGE_UNDER) * 0.5


func _draw_spike(canvas: CanvasItem, centre: Vector2, radius: float, scale_px: float, heard: Dictionary) -> void:
	var foot := on_ring(centre, heard.dir, radius + SPIKE_GAP * scale_px)
	var dir := (foot - centre).normalized()
	var out := smoothstep(0.0, SPIKE_IN_S, CALL_S - float(heard.left))
	var shows := clampf(float(heard.left) / SPIKE_OUT_S, 0.0, 1.0)
	var points := spike(foot, dir, lerpf(SPIKE_NOTCH * 2.0, SPIKE_LENGTH, out) * scale_px, SPIKE_HALF * scale_px, SPIKE_NOTCH * scale_px)
	var rim := points + PackedVector2Array([points[0]])
	canvas.draw_polyline(rim, Color(UiTokens.INK, 0.85 * shows), SPIKE_RIM * 2.0 * scale_px, true)
	canvas.draw_colored_polygon(PackedVector2Array([points[0], points[1], points[2]]), Color(Palette.HAZARD, shows))
	canvas.draw_colored_polygon(PackedVector2Array([points[0], points[2], points[3]]), Color(Palette.HAZARD, shows))
	var ahead := points[0].distance_to(foot) + (badge_ahead() - SPIKE_LENGTH) * scale_px
	FoeShapes.draw_badge(canvas, heard.foe, foot + dir * ahead, BADGE * scale_px, BADGE_STROKE * scale_px, BADGE_UNDER * scale_px, shows)


func _draw_way_out(centre: Vector2, radius: float, scale_px: float) -> void:
	if way == Vector2.ZERO:
		return
	for i in 2:
		var at := radius + (float(i) + _run) * DangerMark.ARROW * 1.5 * scale_px
		var base := on_ring(centre, way, at)
		var dir := (on_ring(centre, way, at + 1.0) - base).normalized()
		DangerMark.draw_arrowhead(self, DangerMark.arrowhead(base, dir, DangerMark.ARROW * scale_px), scale_px)
