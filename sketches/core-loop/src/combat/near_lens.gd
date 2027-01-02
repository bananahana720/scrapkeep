extends RefCounted
# Near the lens it is all or nothing. A machine this near is gone, with its flash, and of several that stand in line
# before the ball only the last one is drawn: half open they are one fog of dots. Its shadow from the sun
# stays, the dark patch under its feet shrinks away with it, and one line round all of it while the picture holds it, so the player knows that something stands there. The
# line of the two that strike first is red and wider, and their lamps stay lit; rings are drawn apart from the machine. Only the drawing changes: it moves, strikes and is hit as ever.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Roster := preload("res://src/combat/roster.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")
# It goes inside the first figure and comes back outside the second, in metres.
# The paint thins by itself from 4.5 m on (EnemyModelKit.LENS_FADE). It must be gone by then.
const NEAR := Vector2(4.5, 5.5)
# How far the line from the ball to the lens may pass from it:
const BESIDE := Vector2(1.6, 2.2)
# This near, the lens is as good as inside a Warden, wherever it looks.
const TOUCHES := 1.0
# How much nearer to the ball another one must be, to be the last in line instead:
const TURN := 0.6
const HOLD_S := 0.15
const FADE_S := 0.1
# The outline comes at once and goes slowly: danger wins.
const EDGE_IN_S := 0.05
const EDGE_OUT_S := 0.3
# More red lines than this are a tangle.
const EDGES := 2
const VALUE := &"near_kept"
const READS_IT := &"reads_near_lens"
# What stands in the park by itself, such as a post, a mast or a wagon: each host in this group goes as a whole.
const STANDS := &"lens_stand"
# A part with this mark set to true has a rule of its own near the lens, such as what the player has to hit on a Warden.
const OWN_RULE := &"own_lens_rule"
# See leave_to_itself().
const OPENS_ITSELF := &"opens_itself"
# What strikes the ball by itself, such as a strung net, is drawn whole at any distance: no part of it goes or opens.
const WHOLE := &"whole_at_lens"
# A cable to a mate far off is not its body.
const PART_LONGEST := 30.0
const LINE := preload("res://assets/shaders/lens_line.gdshader")
const LINE_MASK := preload("res://assets/shaders/lens_line_mask.gdshader")
const LINE_UNMASK := preload("res://assets/shaders/lens_line_unmask.gdshader")
# After all that is seen through. The quiet machines share one line; then comes each that is about to strike, by itself:
# where a machine stands is marked, the line goes round that, the mark is taken back. So no other machine hides a red line.
const LINE_PRIORITY := 118
const LINE_STEPS := [LINE_MASK, LINE, LINE_UNMASK]
# A line says where a machine stands only while the picture holds the machine. Of one that is nearer than its own size, or
# half beside the picture, loops are left that belong to nothing. So its line goes below the first figure and comes back
# above the second. The red one too: where the ball is in reach of the blow, the mark on the ground and the red wedge warn.
# How far its middle is from the lens, counted in half its own length:
const LINE_FITS := Vector2(1.3, 1.4)
# How much of it is in the picture:
const LINE_IN_VIEW := Vector2(0.5, 0.8)
const FITS := &"line_fits"
# Something longer than this is a building, and its ground may be the ball's.
const STAND_LONGEST := 14.0


class State:
	var hold := 0.0
	var edge := 0.0
	# Since when it is about to strike, counted in strikes. 0: it is not.
	var strikes := 0
	var shown := Vector2(1.0, 0.0)
	var given := Vector2(1.0, 0.0)
	# What it has laid down away from itself. That stays.
	var apart: Node3D
	# What the scene asked of each part when it was hidden, by its id.
	var hidden: Dictionary[int, Vector2i] = {}
	# The parts whose paint was told how much of it stays.
	var told: Dictionary[int, bool] = {}
	# The parts of a standing thing. A machine keeps its own list.
	var parts: Array = []
	# The line round it: what is drawn for each part, by its id.
	var lines: Dictionary[int, RID] = {}
	# Which paint its line has: 0 while it is quiet, one of its own from the warning until the red is gone.
	var paint := 0
	# Whether the picture holds enough of it for a line, and how much of the line is drawn.
	var held := false
	var fits := 0.0


# The paint of the quiet line, then one for each red line.
var line_paints: Array[ShaderMaterial] = []
var near_at := NEAR
var beside := BESIDE
var hold_s := HOLD_S
var line_fits := LINE_FITS
var line_in_view := LINE_IN_VIEW
# By instance id: a machine may be gone in the next picture.
var _states: Dictionary[int, State] = {}
var _last := 0
var _strikes := 0


# A post, a mast, a wagon: gone while it stands between the lens and the ball this near.
static func stand(host: Node3D) -> void:
	host.add_to_group(STANDS)


func step(bodies: Array, view: Camera3D, ball: Vector3, delta: float, stands: Array = []) -> void:
	var eye := view.global_position
	var ahead := -view.global_basis.z.normalized()
	var toward := eye - ball
	var far := toward.length()
	var close: Array[Enemy] = []
	var out := {}
	# Those in line: how far each is from the ball on the way to the lens.
	var line := {}
	for candidate: Variant in bodies:
		var body := candidate as Enemy if is_instance_valid(candidate) else null
		if body == null:
			continue
		if not _states.has(body.get_instance_id()):
			# Most of them are neither near the lens nor beside the line from it to the ball, whatever they hold out. A Warden or a
			# boss also goes for what stands in the middle of the picture, and that can be off this line.
			var at := body.global_position
			var reach := body.hull_reach()
			var along := clampf((at - ball).dot(toward) / maxf(far * far, 0.01), 0.0, 1.0)
			var off := at.distance_squared_to(ball + toward * along)
			if off > pow(reach + near_at.y, 2.0) or (off > pow(reach + beside.y, 2.0) and at.distance_squared_to(eye) > pow(reach + near_at.y, 2.0) and not _is_big(body)):
				continue
		if body.is_proxy_rendered() or body.is_dead():
			continue
		close.append(body)
		_look(body, eye, ahead, ball, far, out, line)
	_queue_up(line, out)
	var first := _first_to_strike(close, out)
	for body in close:
		_carry(body, view, out.has(body), first.has(body), delta)
	for host: Node3D in stands:
		_step_stand(host, eye, ahead, ball, far, delta)
	# One that died or went to the far crowd is let go: its body comes back for another machine.
	for id: int in _states.keys():
		var host: Object = instance_from_id(id) if is_instance_id_valid(id) else null
		if host == null or (host is Enemy and not close.has(host)):
			_let_go(id)


# A Warden whose own glass opens a part for the ball and for the lens asks for this. Then the part is neither hidden at the
# lens nor painted over: another paint would show what stands behind it. The asker must keep the ball in sight by itself,
# and can take the wish back at any time.
static func leave_to_itself(part: GeometryInstance3D, asked := true) -> void:
	part.set_meta(OPENS_ITSELF, asked)


static func left_to_itself(part: GeometryInstance3D) -> bool:
	return part.get_meta(OPENS_ITSELF, false)


# How much of it stays, and how much of its outline.
func kept(body: Node3D) -> Vector2:
	var state: State = _states.get(body.get_instance_id())
	return state.shown if state != null else Vector2(1.0, 0.0)


# While it goes, comes back or shows its outline, all of it wears the paint that can do that.
func thins(body: Enemy) -> bool:
	var state: State = _states.get(body.get_instance_id())
	return state != null and state.shown != Vector2.ZERO


# Whether this part is hidden just now, but for its shadow.
func hides(part: GeometryInstance3D) -> bool:
	return _states.values().any(func(state: State) -> bool: return state.hidden.has(part.get_instance_id()))


# Whether this part belongs to what the machine has laid down away from itself.
static func lies_apart(part: Node, apart: Node3D) -> bool:
	return apart != null and (part == apart or apart.is_ancestor_of(part))


# Nothing of it is drawn but its shadow.
func gone(body: Node3D) -> bool:
	return kept(body) == Vector2.ZERO


func _init() -> void:
	for nth in EDGES + 1:
		var next: ShaderMaterial = null
		for step in range(LINE_STEPS.size() - 1, -1, -1):
			var paint := ShaderMaterial.new()
			paint.shader = LINE_STEPS[step]
			paint.render_priority = LINE_PRIORITY + nth * LINE_STEPS.size() + step
			paint.next_pass = next
			next = paint
		line_paints.append(next)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for state: State in _states.values():
			_unline(state)


# How many parts of it the line goes round just now.
func lined(body: Node3D) -> int:
	var state: State = _states.get(body.get_instance_id())
	return state.lines.size() if state != null else 0


# How much of the line round it is drawn.
func line_drawn(body: Node3D) -> float:
	var state: State = _states.get(body.get_instance_id())
	return (1.0 - state.shown.x) * state.fits if state != null and not state.lines.is_empty() else 0.0


func clear() -> void:
	for id: int in _states.keys():
		_let_go(id)
	_last = 0


# Each part is given back by itself: the model of a dead Warden lives on as his wreck when the machine no longer lists it, or
# is no longer there.
func _let_go(id: int) -> void:
	var state := _states[id]
	_unline(state)
	for part_id: int in state.hidden:
		if is_instance_id_valid(part_id):
			_draw(instance_from_id(part_id) as GeometryInstance3D)
	for part_id: int in state.told:
		if is_instance_id_valid(part_id):
			(instance_from_id(part_id) as GeometryInstance3D).set_instance_shader_parameter(VALUE, Vector2(1.0, 0.0))
	var host := instance_from_id(id) as Enemy if is_instance_id_valid(id) else null
	if host != null:
		host.gone_at_lens = false
		host.left_at_lens = 1.0
	_states.erase(id)


# As the scene wants it.
static func _draw(part: GeometryInstance3D) -> void:
	RenderingServer.instance_geometry_set_cast_shadows_setting(part.get_instance(), part.cast_shadow as int)
	PictureLayers.draw(part, part.layers)


static func _is_big(body: Enemy) -> bool:
	return body.kind == "warden" or Roster.is_boss_piece(body.kind)


func _look(body: Enemy, eye: Vector3, ahead: Vector3, ball: Vector3, far: float, out: Dictionary, line: Dictionary) -> void:
	# One on its way home is no danger, and the player looks after it when the ball throws it aside. It goes only where its
	# solids are before the ball: the box round its drawing still holds the arm that it has folded away.
	if body.has_method("covers_line") and body.call("gives_way"):
		if body.call("covers_line", ball, eye):
			out[body] = true
		return
	var state: State = _states.get(body.get_instance_id())
	var was := state != null and state.hold > 0.0
	# A Warden or a boss goes only while it is in the way, and never because another one stands behind it.
	var big := _is_big(body)
	var seen := _measure(body.whole_body(), eye, ahead * far if big else Vector3.ZERO, ball, beside.y if was else beside.x, body.part_apart())
	var hides := seen.y > 0.0
	if seen.x < (near_at.y if was else near_at.x) and (hides or not big or seen.x < minf(TOUCHES, near_at.x)):
		out[body] = true
	var along := (body.global_position - ball).dot(eye - ball) / maxf(far, 0.01)
	if hides and not big and along > 0.0:
		line[body] = along


# How near its nearest part is to the lens, then 1 when it is in the way. Further off than `near_at` it is as good as
# nowhere. `ahead`: the middle of the picture counts too.
func _measure(parts: Array, eye: Vector3, ahead: Vector3, ball: Vector3, margin: float,
		apart: Node3D = null) -> Vector2:
	var near := INF
	var hides := false
	for part: Variant in parts:
		if not is_instance_valid(part):
			continue
		# First where it is: most parts are not near and not in the way, and then it is all one what they are.
		var box: AABB = part.global_transform * part.get_aabb()
		var away := eye.clamp(box.position, box.end).distance_to(eye)
		var nearer := away < minf(near, near_at.y)
		var in_way := false
		if not hides:
			var wide := box.grow(margin)
			in_way = wide.intersects_segment(ball, eye) != null or (ahead != Vector3.ZERO and wide.intersects_segment(eye, eye + ahead) != null)
		if not nearer and not in_way:
			continue
		# What it laid down at the ball has a rule of its own.
		if part.top_level or box.size.length() > PART_LONGEST or lies_apart(part, apart) or _apart_from_rule(part) or left_to_itself(part) \
				or not part.is_visible_in_tree() or (part is MeshInstance3D and part.mesh == null):
			continue
		if nearer:
			near = away
		hides = hides or in_way
	return Vector2(near, float(hides))


# It has no paint that could fade, so it goes and comes in one picture.
func _step_stand(host: Node3D, eye: Vector3, ahead: Vector3, ball: Vector3, far: float, delta: float) -> void:
	var state: State = _states.get(host.get_instance_id())
	if state == null and host.global_position.distance_squared_to(eye) > STAND_LONGEST * STAND_LONGEST:
		return
	var was := state != null
	var parts: Array = state.parts if was else host.find_children("*", "GeometryInstance3D", true, false) + ([host] if host is GeometryInstance3D else [])
	var seen := _measure(parts, eye, ahead * far, ball, beside.y if was else beside.x)
	var goes := seen.y > 0.0 and seen.x < (near_at.y if was else near_at.x) and not _carries(parts, ball)
	if not was:
		if not goes:
			return
		state = State.new()
		state.parts = parts
		_states[host.get_instance_id()] = state
	state.hold = hold_s if goes else maxf(0.0, state.hold - delta)
	state.shown = Vector2.ZERO if state.hold > 0.0 else Vector2(1.0, 0.0)
	_show(host, state)
	if state.hold <= 0.0:
		_states.erase(host.get_instance_id())


# What the ball rides on is ground, and a building is no post.
static func _carries(parts: Array, ball: Vector3) -> bool:
	var box := AABB()
	for part: Variant in parts:
		if is_instance_valid(part) and part.is_visible_in_tree():
			var own: AABB = part.global_transform * part.get_aabb()
			box = own if not box.has_surface() else box.merge(own)
	var under := ball.y > box.get_center().y and ball.x > box.position.x and ball.x < box.end.x and ball.z > box.position.z and ball.z < box.end.z
	return under or box.size.length() > STAND_LONGEST


# All in line go but the last one before the ball. That one opens round the ball as before.
func _queue_up(line: Dictionary, out: Dictionary) -> void:
	var last: Enemy = null
	for body: Enemy in line:
		if last == null or _place(body, line) < _place(last, line):
			last = body
	_last = last.get_instance_id() if last != null else 0
	for body: Enemy in line:
		if body != last:
			out[body] = true


func _place(body: Enemy, line: Dictionary) -> float:
	return line[body] - (TURN if body.get_instance_id() == _last else 0.0)


# Of those that go, the ones that began to wind up first. One without a line leaves the red to one that has a line.
func _first_to_strike(close: Array[Enemy], out: Dictionary) -> Array[Enemy]:
	var warn: Array[Enemy] = []
	for body in close:
		var state: State = _states.get(body.get_instance_id())
		if state == null:
			continue
		if not (out.has(body) or state.hold > 0.0) or not body.winding_up():
			state.strikes = 0
			continue
		if state.strikes == 0:
			_strikes += 1
			state.strikes = _strikes
		warn.append(body)
	warn.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		var one := _states[a.get_instance_id()]
		var other := _states[b.get_instance_id()]
		return one.strikes < other.strikes if one.held == other.held else one.held)
	return warn.slice(0, EDGES)


func _carry(body: Enemy, view: Camera3D, goes: bool, warns: bool, delta: float) -> void:
	var id := body.get_instance_id()
	var state: State = _states.get(id)
	if state == null:
		if not goes:
			return
		state = State.new()
		_states[id] = state
	state.hold = hold_s if goes else maxf(0.0, state.hold - delta)
	state.shown.x = move_toward(state.shown.x, 0.0 if state.hold > 0.0 else 1.0, delta / FADE_S)
	state.edge = move_toward(state.edge, 1.0 if warns else 0.0, delta / (EDGE_IN_S if warns else EDGE_OUT_S))
	state.shown.y = state.edge
	_show(body, state)
	_line(body, state, view, delta)
	body.gone_at_lens = state.shown == Vector2.ZERO
	body.left_at_lens = state.shown.x
	if state.hold <= 0.0 and state.shown == Vector2(1.0, 0.0):
		_states.erase(id)


func _show(host: Node3D, state: State) -> void:
	var body := host as Enemy
	var apart := body.part_apart() if body != null else null
	var gives := state.shown != state.given or apart != state.apart
	var goes := state.shown.x <= 0.0
	if not gives and not goes and state.hidden.is_empty():
		return
	state.given = state.shown
	state.apart = apart
	var mark := body.telegraph() if goes and body != null else null
	for part: Variant in (body.drawn_parts() if body != null else state.parts):
		if not is_instance_valid(part) or _apart_from_rule(part):
			continue
		var id: int = part.get_instance_id()
		var left := left_to_itself(part)
		if body != null and (gives or left and state.hidden.has(id)):
			part.set_instance_shader_parameter(VALUE, Vector2(1.0, 0.0) if left or lies_apart(part, apart) else state.shown)
			state.told[id] = true
		var hide: bool = goes and not left and not part.top_level and not lies_apart(part, apart) and not (mark != null and (part == mark or mark.is_ancestor_of(part)))
		# Its paint leaves nothing but the lamps. A part whose paint does not know the ball would be a loose lump.
		if hide and state.shown.y > 0.0 and _knows(part):
			hide = false
		if not hide:
			if state.hidden.erase(id):
				_draw(part)
			continue
		# The scene may write its own wish again while the part is hidden.
		var wish := Vector2i(part.cast_shadow, part.layers)
		if state.hidden.get(id) == wish:
			continue
		state.hidden[id] = wish
		if wish.x == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			PictureLayers.draw(part, 0)
		else:
			RenderingServer.instance_geometry_set_cast_shadows_setting(part.get_instance(), RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


# One line round all of it. It is drawn apart from the parts, which are hidden or have a paint of their own.
func _line(body: Enemy, state: State, view: Camera3D, delta: float) -> void:
	var parts: Array[GeometryInstance3D] = []
	var box := AABB()
	if state.shown.x < 1.0:
		for part: GeometryInstance3D in body.whole_body():
			if is_instance_valid(part) and _has_line(part, state.apart):
				var own: AABB = part.global_transform * part.get_aabb()
				box = own if parts.is_empty() else box.merge(own)
				parts.append(part)
	if not parts.is_empty():
		var far := box.get_center().distance_to(view.global_position) / maxf(box.size.length() * 0.5, 0.01)
		state.held = far > (line_fits.x if state.held else line_fits.y) and share_in_view(box, view) > (line_in_view.x if state.held else line_in_view.y)
	state.fits = move_toward(state.fits, float(state.held), delta / FADE_S)
	if parts.is_empty() or state.fits <= 0.0:
		_unline(state)
		return
	var paint := _paint_for(state)
	if paint != state.paint:
		state.paint = paint
		for line: RID in state.lines.values():
			RenderingServer.instance_geometry_set_material_override(line, line_paints[paint].get_rid())
	var seen: Dictionary[int, bool] = {}
	for part in parts:
		var id := part.get_instance_id()
		seen[id] = true
		if not state.lines.has(id):
			state.lines[id] = _new_line(part, line_paints[state.paint])
		var line: RID = state.lines[id]
		RenderingServer.instance_set_transform(line, part.get_global_transform_interpolated())
		RenderingServer.instance_geometry_set_shader_parameter(line, VALUE, state.shown)
		RenderingServer.instance_geometry_set_shader_parameter(line, FITS, state.fits)
	for id: int in state.lines.keys():
		if not seen.has(id):
			RenderingServer.free_rid(state.lines[id])
			state.lines.erase(id)


# How much of the picture's piece that this box takes lies inside the picture. None, when it reaches behind the lens.
static func share_in_view(box: AABB, view: Camera3D) -> float:
	var piece := Rect2()
	for i in 8:
		var corner := box.get_endpoint(i)
		if view.is_position_behind(corner):
			return 0.0
		var at := view.unproject_position(corner)
		piece = Rect2(at, Vector2.ZERO) if i == 0 else piece.expand(at)
	return piece.intersection(view.get_viewport().get_visible_rect()).get_area() / maxf(piece.get_area(), 1.0)


# One that begins to warn takes a free paint, or shares that of the red line which is paling most.
func _paint_for(state: State) -> int:
	if state.edge <= 0.0:
		return 0
	if state.paint > 0:
		return state.paint
	var going := {}
	for other: State in _states.values():
		if other.paint > 0:
			going[other.paint] = maxf(going.get(other.paint, 0.0), other.edge)
	var best := 1
	for paint in range(1, line_paints.size()):
		if going.get(paint, 0.0) < going.get(best, 0.0):
			best = paint
	return best


static func _has_line(part: GeometryInstance3D, apart: Node3D) -> bool:
	if part.top_level or lies_apart(part, apart) or _apart_from_rule(part) or left_to_itself(part) or not part.is_visible_in_tree():
		return false
	if part is MeshInstance3D and (part.mesh == null or part.mesh is ImmediateMesh) or part is MultiMeshInstance3D and part.multimesh == null:
		return false
	return part.get_base().is_valid() and (part.global_transform * part.get_aabb()).size.length() <= PART_LONGEST


func _new_line(part: GeometryInstance3D, paint: ShaderMaterial) -> RID:
	var drawn := RenderingServer.instance_create2(part.get_base(), part.get_world_3d().scenario)
	RenderingServer.instance_geometry_set_material_override(drawn, paint.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(drawn, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	RenderingServer.instance_set_layer_mask(drawn, part.layers)
	var skin: SkinReference = part.get_skin_reference() if part is MeshInstance3D else null
	if skin != null:
		RenderingServer.instance_attach_skeleton(drawn, skin.get_skeleton())
	return drawn


static func _unline(state: State) -> void:
	for id: int in state.lines:
		RenderingServer.free_rid(state.lines[id])
	state.lines.clear()
	state.paint = 0


static func _apart_from_rule(part: GeometryInstance3D) -> bool:
	return part.get_meta(OWN_RULE, false) or part.get_meta(WHOLE, false)


static func _knows(part: GeometryInstance3D) -> bool:
	var paint := part.material_override
	if paint == null and part is MeshInstance3D and part.mesh != null and part.mesh.get_surface_count() > 0:
		paint = (part as MeshInstance3D).get_active_material(0)
	elif paint == null and part is MultiMeshInstance3D and part.multimesh != null and part.multimesh.mesh != null:
		paint = part.multimesh.mesh.surface_get_material(0)
	var own := paint as ShaderMaterial
	if own != null and own.shader != null:
		return _asks_for_it(own.shader)
	return paint is BaseMaterial3D


# Whether its code reads how much of the machine stays. Its code never changes, so it is read once.
static func _asks_for_it(shader: Shader) -> bool:
	if not shader.has_meta(READS_IT):
		shader.set_meta(READS_IT, BodyPixels.is_weathered(shader) or shader.code.contains(VALUE))
	return shader.get_meta(READS_IT)
