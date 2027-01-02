extends RefCounted

# A load that a boss lets down on a rope beside the way to him: it drops, jerks, swings there within a player's reach,
# and is let go. Shoot it while it hangs. All shares are of its warning, from 0 to 1.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const WARN := 2.2
const FROM_M := 34.0
const AT_M := 9.0
const HANGS := 0.2
const LETS_GO := 0.76
const JERK := 1.6
# It swings there and back in about a second, less far every time, and tips under its bail as it does.
const SWING := 1.7
const SWAY := 6.5
const CALMS := 1.1
const TILT := 0.3
const TIPS_LATE := 0.6
const TIP := 0.5
# It hangs half way to the boss, but no nearer to the ball and no farther from it than this.
const NEAR := 14.0
const FAR := 28.0
# A rope that lets go is up and out of the picture this soon.
const WHIP_S := 0.9
# How near to it a shot has to pass.
const SHOT_REACH := 3.0
# Everything with a cream target on it that a shot can reach now. Tally's cards find it here: they only fly at a surface.
const TARGETS := "cream_targets"
# These weapons end on the ground or reach no higher than the ball, so what passes under it tears it down as well.
const GROUND_WEAPONS := [Weapons.CANNON_LANE, Weapons.STICKY_CHARGE, Weapons.CLAW_SWEEP]
# How much farther along the way it may hang when its own place is taken.
const FARTHER := 8.0


# Beside the straight way from the ball to `him`, so it hangs in the picture and never between ball and lens.
static func beside(ball: Vector3, him: Vector3, aside: float) -> Vector3:
	var way := (him - ball).slide(Vector3.UP)
	var ahead := way.normalized() if way.length() > 0.01 else Vector3.FORWARD
	return ball + ahead * clampf(way.length() * 0.5, NEAR, FAR) + ahead.cross(Vector3.UP) * aside


# Every place it may hang, the best first: a little beside the way on either hand, then `wide` of it, then farther along.
static func places(ball: Vector3, him: Vector3, aside: float, wide: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var ahead := (him - ball).slide(Vector3.UP)
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	for farther: float in [0.0, FARTHER]:
		for off: float in [aside, -aside, wide, -wide]:
			out.append(beside(ball, him, off) + ahead * farther)
	return out


# How high over its landing it is.
static func height(share: float) -> float:
	if share < HANGS:
		var run := share / HANGS
		return lerpf(FROM_M, AT_M, run * run)
	var since := (share - HANGS) / (LETS_GO - HANGS)
	# The rope goes taut: down past its place, up over it, and still.
	var jerk := -JERK * sin(since * TAU) * exp(-3.0 * since) if since < 1.0 else 0.0
	var let_go := maxf(0.0, (share - LETS_GO) / (1.0 - LETS_GO))
	return AT_M * (1.0 - let_go * let_go) + jerk


# A load that is let go can come down right before the lens. All of it thins there, its targets too, by the size of the
# load without its rope, or by the `size` it is given.
static func dress(load_node: Node3D, size := 0.0) -> void:
	var wide := size if size > 0.0 else _size(load_node)
	for view: GeometryInstance3D in LoosePaint.views_of(load_node):
		LoosePaint.wear_view(view, wide)


# The paints of a load like this one, made ready while `parent` is built.
static func prepare(load_node: Node3D, parent: Node3D, size := 0.0) -> void:
	LoosePaint.prepare(load_node, parent, size if size > 0.0 else _size(load_node))


static func _size(load_node: Node3D) -> float:
	return LoosePaint.size_of(load_node, LoosePaint.views_of(load_node).filter(func(view: Node) -> bool: return view.name != &"Rope"))


# Puts it where it is at this share over `at`, the place of its middle once it is down. Its rope hangs from far above:
# the foot swings with the bail, `bail_up` over the middle, and the rope stays upright.
static func pose(load_node: Node3D, at: Vector3, share: float, bail_up := Look.BAIL_UP) -> void:
	var since := maxf(0.0, share - HANGS) * WARN
	var calm := exp(-CALMS * since)
	if share < LETS_GO:
		load_node.add_to_group(TARGETS)
	load_node.global_position = at + Vector3(SWING * calm * sin(since * SWAY), height(share), 0.0)
	var tips := TIP * maxf(0.0, share - LETS_GO) / (1.0 - LETS_GO)
	load_node.rotation = Vector3(0.0, 0.0, TILT * calm * sin(since * SWAY - TIPS_LATE) * minf(1.0, since * 4.0) + tips)
	var rope := load_node.get_node_or_null("Rope") as Node3D
	if rope != null:
		rope.global_transform = Transform3D(Basis.IDENTITY, load_node.to_global(Vector3.UP * bail_up) + Vector3.UP * Look.HANG_ROPE * 0.5)


# Lets the rope go: it whips up and out of the picture.
static func free_rope(rock: Node3D) -> void:
	if rock.is_in_group(TARGETS):
		rock.remove_from_group(TARGETS)
	var rope := rock.get_node_or_null("Rope") as Node3D
	if rope == null:
		return
	rope.reparent(rock.get_parent())
	var whip := rope.create_tween()
	var up := whip.tween_property(rope, "position:y", rope.position.y + Look.HANG_ROPE, WHIP_S)
	var _eased := up.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var _gone := whip.tween_callback(rope.queue_free)


# The place of the cream target that a view from `eye` along `way` rests on, no farther than `far` from the ball, or INF.
static func aimed_at(ball: Vector3, eye: Vector3, way: Vector3, far: float) -> Vector3:
	var tree := Engine.get_main_loop() as SceneTree
	for node in tree.get_nodes_in_group(TARGETS):
		var hung := node as Node3D
		var at := hung.global_position
		if hung.is_visible_in_tree() and ball.distance_to(at) <= far and (at - eye).dot(way) > 0.0 \
				and Geometry3D.get_closest_point_to_segment(at, eye, eye + way * (far + eye.distance_to(ball))).distance_to(at) <= SHOT_REACH:
			return at
	return Vector3.INF


# Whether a shot from one point to another passes it.
static func struck(load_at: Vector3, from: Vector3, to: Vector3, weapon := "") -> bool:
	var off := Geometry3D.get_closest_point_to_segment(load_at, from, to) - load_at
	if weapon in GROUND_WEAPONS or Weapons.CARDS.has(weapon):
		var flat := Vector3(load_at.x, 0.0, load_at.z)
		off = Geometry3D.get_closest_point_to_segment(flat, from.slide(Vector3.UP), to.slide(Vector3.UP)) - flat
	return off.length() <= SHOT_REACH
