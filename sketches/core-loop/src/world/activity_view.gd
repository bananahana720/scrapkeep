extends Node3D

const Shower := preload("res://src/world/salvage_shower.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const PresentationRows := preload("res://src/presentation/rows.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")


const RING_DASHES := 20
const RING_VIEW_END_M := 420.0
const RING_VIEW_MARGIN_M := 30.0
const WORD_REACH := 30.0
const WORD_RELEASE_M := 4.0
# A ball can brush the post from this near.
const POST_NEAR_M := 3.0
# A target or a pickup is marked by the same sign at hip height.
const STAKE_WIDTH_M := 0.9
const STAKE_CENTRE_M := 1.5

var id := ""
var sign_post: Node3D
# The world's row, set before build(): it says how this world's crews make a sign.
var world_row := {}
var ring: Ring
# What the site has to say. Nothing is written in the world: the HUD shows it while `speaking`.
var text := ""
var speaking := false
var shown := true
var cue_record := {}
var _tell_audio
var word_reach := WORD_REACH
var _spill_at := Vector3.ZERO
var _spill_size := 0.0
var _tell_heard := false

static var _shared := {}


func build(activity_id: String, ring_radius: float, tell := {}, tell_audio = null) -> void:
	id = activity_id
	name = "View_" + id
	var row := EventKinds.activity_row(String(tell.get("record", id))).duplicate(true)
	if not tell.is_empty():
		row["word"] = tell.word
	cue_record = row
	_tell_audio = tell_audio
	var color := EventKinds.role_color(String(row.color))
	sign_post = CrewSign.make(String(row.get("shape", "none")), Palette.LEDGER_CREAM, CrewSign.WIDTH_M, CrewSign.CENTRE_M, world_row)
	sign_post.name = "CrewSign"
	add_child(sign_post)
	ring = make_ring(ring_radius, color)
	ring.name = "Ring"
	add_child(ring)
	text = String(row.get("word", ""))


func set_sight(scale: float) -> void:
	if sign_post == null:
		return
	sign_post.set_height(CrewSign.CENTRE_M * scale)
	word_reach = WORD_REACH * scale


# The sign answers a ball that runs into it, also after the job is done. What the world hears of that, or "".
func knocked(ball: Vector3, velocity: Vector3) -> String:
	if sign_post == null or not sign_post.visible or not sign_post.brush(ball, velocity):
		return ""
	return sign_post.knock_fact()


func near(ball: Vector3, steps := 1) -> void:
	if sign_post == null or not shown:
		return
	sign_post.turn_to(ball, steps)
	var reach := word_reach + (WORD_RELEASE_M if speaking else 0.0)
	speaking = Vector2(ball.x - global_position.x, ball.z - global_position.z).length_squared() <= reach * reach
	if speaking and _tell_audio != null and not _tell_heard:
		_tell_heard = _tell_audio.play("interaction_found", 0.0, 1.0, "SFX", PresentationRows.heard(cue_record, _tell_audio.cue_context()))


# What near() does for the eye alone, for a ball too far off for the word. `steps`: how many steps this one stands for.
func turn_sign(ball: Vector3, steps: int) -> void:
	if sign_post != null and shown:
		sign_post.turn_to(ball, steps)


# How far from its middle the ball can still be heard or felt.
func watched_m() -> float:
	var post := 0.0 if sign_post == null else Vector2(sign_post.global_position.x - global_position.x, sign_post.global_position.z - global_position.z).length()
	return maxf(word_reach + WORD_RELEASE_M, post + POST_NEAR_M)


func running(on: bool) -> void:
	if shown and sign_post != null:
		sign_post.set_state(CrewSign.RUNNING if on else CrewSign.WAITING)


# A site that starts once the ball has stayed, and then fills while it stays: its post and its ring show how far it
# has woken and how full it is. Neither takes back what the other has shown.
func wake(share: float, full := 0.0) -> void:
	if shown and sign_post != null:
		sign_post.climb(share, full)
		ring.wake(share, full)


# The shape of the phase a site has reached, on a second plate under its own.
func cue(shape: String, color: Color) -> void:
	sign_post.flag(shape, color)


# A win showers parts from `at`, where the site keeps its takings.
func spill_on_win(at: Vector3, size: float) -> void:
	_spill_at = at
	_spill_size = size


# The site is over: the lamp goes out and the sign drops to hang by one bolt.
func finish(won := false) -> void:
	shown = false
	speaking = false
	if won and _spill_size > 0.0:
		Shower.spill(self, _spill_at, 0.0, 0.38 * _spill_size)
		_spill_size = 0.0
	if ring != null:
		ring.visible = false
	if sign_post != null:
		sign_post.set_state(CrewSign.DONE)
		sign_post.climb(0.0)


# A place that was never a job to be done, such as a find, carries no sign at all.
func clear_mark() -> void:
	finish()
	if sign_post != null:
		sign_post.visible = false


# Moves the sign's post to another place, in this view's own measures.
func stand_sign(at: Vector3) -> void:
	sign_post.position = at


func say(line: String) -> void:
	text = line


# The line the HUD shows: what has changed at a site the ball is near, never just its name.
func status() -> String:
	return text if speaking and text != String(cue_record.get("word", "")) else ""


func ring_role(role: String) -> void:
	if ring == null:
		return
	var paint := _paint(EventKinds.role_color(role))
	if ring.material_override != paint:
		ring.material_override = paint


func lit() -> bool:
	return shown and sign_post.visible and sign_post.lamp_lit() and ring.visible


# Paint on the ground: it is lit by the sun like anything else and glows on its own nowhere.
static func _paint(color: Color) -> StandardMaterial3D:
	var key := "paint:%s" % color.to_html()
	if not _shared.has(key):
		_shared[key] = Palette.solid(color)
	return _shared[key]


class Ring extends MultiMeshInstance3D:
	const WOKEN_WIDE := 4.0
	# A dash is as long as the gap behind it: twice as long, it meets the next one.
	const CLOSED_LONG := 2.0

	var radius: float
	# How many of its dashes are broad now, and how many meet the next one.
	var woken := 0
	var closed := 0
	var _ground := Callable()

	func dash(index: int, ground: Callable) -> Transform3D:
		var angle := TAU * index / RING_DASHES
		var axes := Basis(Vector3.UP, -angle)
		var at := axes.x * radius
		at.y = 0.06
		if ground.is_valid() and is_inside_tree():
			var centre := to_global(at)
			var y := float(ground.call(centre.x, centre.z))
			at.y += y - global_position.y
			var next := to_global(at + axes.z)
			var rise := float(ground.call(next.x, next.z)) - y
			axes = axes.rotated(axes.x, -atan(rise))
		return Transform3D(axes, at)

	func seat(ground := Callable()) -> void:
		_ground = ground
		for index in multimesh.instance_count:
			multimesh.set_instance_transform(index, _pose(index))

	# Dash after dash grows broad, as far round as `share` goes: something in the ring wakes. Then the gaps close as
	# far round as it is `full`, and a closed ring is a full one.
	func wake(share: float, full := 0.0) -> void:
		var count := multimesh.instance_count
		var broad := ceili(clampf(share, 0.0, 1.0) * count)
		var long := floori(clampf(full, 0.0, 1.0) * count)
		if broad == woken and long == closed:
			return
		var changed := range(mini(broad, woken), maxi(broad, woken)) + range(mini(long, closed), maxi(long, closed))
		woken = broad
		closed = long
		for index in changed:
			multimesh.set_instance_transform(index, _pose(index))

	func _pose(index: int) -> Transform3D:
		return dash(index, _ground).scaled_local(Vector3(WOKEN_WIDE if index < woken else 1.0, 1.0,
			CLOSED_LONG if index < closed else 1.0))


static func make_ring(radius: float, color: Color) -> Ring:
	var mat := _paint(color)
	var dash_mesh := PropMeshes.activity_ring_dash(radius * TAU / float(RING_DASHES * 2))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dash_mesh
	mm.instance_count = RING_DASHES
	var mmi := Ring.new()
	mmi.radius = radius
	mmi.multimesh = mm
	mmi.seat()
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = RING_VIEW_END_M
	mmi.visibility_range_end_margin = RING_VIEW_MARGIN_M
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return mmi


static func gem(id_ref: String) -> Node3D:
	var color := EventKinds.activity_color(id_ref)
	var stake := CrewSign.make(String(EventKinds.activity_row(id_ref).get("shape", "none")), color, STAKE_WIDTH_M, STAKE_CENTRE_M)
	stake.name = "Pay"
	return stake
