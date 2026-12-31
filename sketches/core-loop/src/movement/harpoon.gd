extends RefCounted

const Augments := preload("res://src/movement/augments.gd")
const AugmentKit := preload("res://src/movement/augment_kit.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AbilityState := preload("res://src/core/ability_state.gd")


# The held target keeps a wider cone, so the mark does not flicker at its edge.
const STICKY := 1.2
# The rope reaches the held target a little further, so the mark does not flip at its end.
const HELD_REACH := 1.05
# How old the last picture may be for the press to take the target it showed.
const SHOWN_S := 0.1
# The aim slips off the target the player saw: for so long, and while the look is still this near to it, in degrees, a press
# takes it all the same. The hook's key stands on it exactly as long (key_glyphs.gd).
const SLIP_S := 0.15
const SLIP_DEG := 12.0
# The press comes a step or two after the picture with the key, so it is taken this much longer and further off.
const PRESS_LATE_S := 0.05
const PRESS_LATE_DEG := 6.0
# An empty throw takes only what comes into reach this near to the line it was thrown along, in degrees, and a marked
# place only where it was marked.
const EMPTY_OFF_DEG := 8.0
const EMPTY_SAME_M := 1.5
# Ground cannot be hooked. A look onto ground this near sends the empty throw on over it, this much above it in degrees,
# or it would end behind the ball, where nobody sees it.
const EMPTY_GROUND_M := 12.0
const EMPTY_GROUND_UP_DEG := 4.0
# A near enemy beats a far one that is a little closer to the aim.
const NEAR_WEIGHT := 0.5
# A choice between a hook point and an enemy stays until the aim is this far off it, one between two
# enemies until the aim is this far past the middle between them.
const HOLD_DEG := 2.0
const ENEMY_HOLD_DEG := 0.5
# Who looks near a Warden means the Warden. Another machine takes the hook only with the aim on its body, or this much
# nearer to its edge than to the Warden's. The one that has the hook keeps it for WARDEN_HOLD_DEG more.
const WARDEN_LEAD_DEG := 3.0
const WARDEN_HOLD_DEG := 1.0
# A Warden that wears the hook's mark takes the hook from every machine, also a beaten one that serves as a hook point, with
# the aim this near to the edge of the marked place. Strangers who meant it pressed with the aim up to 6 degrees beside it.
const MARKED_DEG := 7.0
const MARKED_HOLD_DEG := 1.5
# A machine blocks the rope to that place once it lies across it. The rope that is on its mark already stays there until the
# machine covers this much to both sides of it as well.
const BLOCKED_HOLD_M := 0.5
# A hook point this near the aim counts as aimed at. An enemy within POINT_TIE_DEG of it still wins.
const POINT_DEG := 5.0
const POINT_TIE_DEG := 3.0
# Where to look for a hook point beside the aim, in degrees right and up, nearest first. Posts are
# tall and thin, so the looks lie side by side.
const POINT_LOOKS := [
	Vector2(1, 0), Vector2(-1, 0), Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2.5), Vector2(0, -2.5),
	Vector2(3, 0), Vector2(-3, 0), Vector2(4, 0), Vector2(-4, 0), Vector2(5, 0), Vector2(-5, 0),
	Vector2(0, 5), Vector2(0, -5),
]
const PARALLAX_MIN_CONE_DEG := 32.0
const LINE_CHECKS := 6
# Past this many enemies a look weighs one half of them, and the next look the other half.
const CROWD := 80
# A view that turned further than this since the last look sees another crowd, and weighs all of it.
const JUMP_DEG := 5.0
const BEYOND_CHECKS := 2
# How far past the rope a target is still named, as a share of the rope.
const BEYOND := 0.4
const CHAIN_GRACE_S := 0.8
const DEFAULT_SWING_GRAVITY := 26.0
const CHAIN_SNAP_RADIUS_M := 6.5
const HANDLE_CONE_DEG := 24.0
# A handle high on a machine is caught this far above the aim while the aim is on the machine.
const HANDLE_UP_DEG := 35.0
const WORN_CONE_DEG := 5.0
# Between a worn part and what else the hook could take, the last choice stays until the other is this
# much nearer to the aim.
const WORN_HOLD_DEG := 1.0
const CABLE_EYES := {
	"intake_headworks": {"centre": Vector3(0.0, 19.33, 0.0), "radius": 1.89, "barrel": 2.52, "hub": 2.98},
}


# What a press hooks now. When nothing is in reach, "beyond" names the enemy or hook point that is
# too far: {"far": 0 at the end of the rope to 1, "point", "normal" and, for an enemy, "body"}.
static func target(kit, tuning, space: PhysicsDirectSpaceState3D, enemies: Array, from: Vector3,
		forward: Vector3, ball: Vector3) -> Dictionary:
	var reach: float = tuning.f("rope_range")
	var cone := deg_to_rad(tuning.f("harpoon_lock_deg"))
	forward = forward.normalized()
	kit.look = forward
	kit.look_from = from
	var tall := _tall_ones(enemies)
	var handle := _handle(tall, space, from, forward, ball, reach)
	if not handle.is_empty():
		kit.lock_body = null
		return handle
	var marked := _marked_first(kit, tall, space, from, forward, ball, reach)
	if marked.body != null and _post_before(kit, marked.body, space, from, forward, ball, reach):
		marked.body = null
	if marked.body != null:
		kit.lock_body = marked.body
		var place := _on_enemy(marked.body, ball)
		place["state"] = Augments.AIM_BODY
		return place
	if marked.blocked != null:
		enemies = enemies.duplicate()
		enemies.erase(marked.blocked)
		tall.erase(marked.blocked)
		kit.lock_body = null if kit.lock_body == marked.blocked else kit.lock_body
	var last: Dictionary = kit.aim if kit.aim is Dictionary else {}
	var locked := is_instance_valid(kit.lock_body)
	var held = kit.lock_body if locked else last.get("beyond", {}).get("body")
	held = held if is_instance_valid(held) else null
	var high := _on_tall(tall, held, locked, space, cone, from, forward, ball, reach)
	for one: Node3D in tall:
		if one.has_meta(Augments.BODY_FROM):
			enemies = enemies.duplicate()
			enemies.erase(one)
			held = null if held == one else held
	var found := _in_lock(_this_look(kit, enemies, forward), held, locked, cone, from, forward, ball, reach)
	kit.lock_best = found.near + found.far + found.wardens
	var pick := _nearer(high.near, _first_free(space, found.near, from, ball), from)
	if not found.wardens.is_empty() and (pick.is_empty() or pick.body != found.wardens[0].body):
		pick = _warden_first(pick, _first_free(space, found.wardens, from, ball))
	var points := _hook_points(space, from, forward, ball, reach, last.get("point") if last.has("hook_point") else null,
		INF if pick.is_empty() else rad_to_deg(pick.off) - _tie_deg(pick, false))
	var swing: Dictionary = points.near
	if not pick.is_empty() and (swing.is_empty() or not _swing_wins(swing, pick, from)):
		kit.lock_body = pick.body
		var aim := _on_enemy(pick.body, ball)
		aim["state"] = Augments.AIM_BODY if Augments.hookable_body(pick.body) else Augments.AIM_ASSIST
		var nearer := _worn(enemies, space, from, forward, ball, reach, forward.angle_to(aim.point - from), last, last.get("body") == pick.body)
		return aim if nearer.is_empty() else nearer
	kit.lock_body = null
	var worn := _worn(enemies, space, from, forward, ball, reach, INF if swing.is_empty() else swing.off + deg_to_rad(POINT_TIE_DEG),
		last, last.has("hook_point"))
	if not worn.is_empty():
		return worn
	var fresh := _fresh_pole(kit, space, forward, ball, reach)
	if not fresh.is_empty():
		return fresh
	if not swing.is_empty():
		return swing.aim
	var world := _world(tuning, space, from, forward, ball, reach)
	if int(world.state) == Augments.AIM_NONE:
		var far := _nearer(high.far, _first_free(space, found.far, from, ball), from)
		var beyond := {}
		if not far.is_empty():
			beyond = _on_enemy(far.body, ball)
		elif not points.far.is_empty():
			beyond = {"point": points.far.aim.point, "normal": points.far.aim.normal}
		if not beyond.is_empty():
			beyond["far"] = clampf((ball.distance_to(beyond.point) - reach) / (reach * BEYOND), 0.0, 1.0)
			world["beyond"] = beyond
	return world


# The target the last picture showed, if a press would take another one now and the shown one can still be hooked.
# Otherwise nothing. Of two places on plain ground the newer one is right.
static func shown(kit, tuning, space: PhysicsDirectSpaceState3D, ball: Vector3) -> Dictionary:
	var aim: Dictionary = kit.shown_aim
	if int(aim.get("state", Augments.AIM_NONE)) == Augments.AIM_NONE \
			or _old_picture(kit):
		return {}
	if int(kit.aim.get("state", Augments.AIM_NONE)) != Augments.AIM_NONE and kit.aim.get("body") == aim.get("body") \
			and kit.aim.has("hook_point") == aim.has("hook_point"):
		return {}
	return _still_taken(aim, kit, tuning, space, ball)


# The target the player saw just before the aim slipped off it, while a press still takes it. Otherwise nothing.
# `pressed`: this is that press, and not the question whether the key stands there.
static func slipped(kit: AugmentKit, tuning: Tuning, space: PhysicsDirectSpaceState3D, ball: Vector3, pressed: bool) -> Dictionary:
	var longest := SLIP_S + (PRESS_LATE_S if pressed else 0.0)
	var widest := deg_to_rad(SLIP_DEG + (PRESS_LATE_DEG if pressed else 0.0))
	if int(kit.aim.get("state", Augments.AIM_NONE)) != Augments.AIM_NONE or kit.seen_aim.is_empty() \
			or Engine.get_physics_frames() - kit.seen_tick > longest * Engine.physics_ticks_per_second:
		return {}
	var aim := _still_taken(kit.seen_aim, kit, tuning, space, ball)
	if aim.is_empty():
		return {}
	var at: Vector3 = aim["point"]
	if kit.look.angle_to(at - kit.look_from) > widest:
		return {}
	# A place on the world has to be there still, and not only the way to it be free.
	return aim if aim.has("body") or _stands(space, ball, at) else {}


static func _stands(space: PhysicsDirectSpaceState3D, ball: Vector3, at: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, at + ball.direction_to(at) * 0.65, Augments.WORLD_MASK)).is_empty()


# `aim` as it is now, or nothing if the hook could not take it any more.
static func _still_taken(aim: Dictionary, kit: AugmentKit, tuning: Tuning, space: PhysicsDirectSpaceState3D, ball: Vector3) -> Dictionary:
	aim = aim.duplicate()
	var reach: float = tuning.f("rope_range")
	if aim.has("body"):
		var body = aim.body
		if not is_instance_valid(body) or not body is CollisionObject3D or body.collision_layer == 0:
			return {}
		if body.is_in_group("enemy"):
			if not _takes_hook(body):
				return {}
			aim.merge(_on_enemy(body, ball), true)
		elif (body.collision_layer & Augments.GRAPPLE_HANDLE_MASK) != 0:
			aim.point = body.global_position
		if not (_line_free(space, body, ball, ball) if body.is_in_group("enemy") else _reaches(space, ball, aim.point)):
			return {}
		reach *= HELD_REACH
	elif not _reaches(space, ball, aim.point):
		return {}
	if ball.distance_to(aim.point) > reach or (aim.point - ball).slide(Vector3.UP).dot(kit.look) <= 0.0:
		return {}
	return aim


static func _old_picture(kit) -> bool:
	return Engine.get_physics_frames() - kit.shown_tick > SHOWN_S * Engine.physics_ticks_per_second


# Nothing in reach: the hook flies all the same, at the target marked as too far or else where the player looks, to the
# end of the rope or the first thing in the way.
static func throw_empty(kit, tuning, space: PhysicsDirectSpaceState3D, ball: Vector3, held: bool) -> void:
	var reach: float = tuning.f("rope_range")
	var seen: Dictionary = kit.aim if kit.shown_aim.is_empty() or _old_picture(kit) else kit.shown_aim
	kit.empty_mark = seen.get("beyond", {}) if int(seen.get("state", Augments.AIM_NONE)) == Augments.AIM_NONE else seen
	var goal: Vector3 = kit.empty_mark.get("point", kit.look_from + kit.look * (kit.look_from.distance_to(ball) + reach))
	kit.empty_way = ball.direction_to(goal)
	var hit := _first_in_way(space, ball, kit.empty_way, reach)
	if kit.empty_mark.is_empty() and not hit.is_empty() and hit.normal.y > Augments.WALKABLE_Y and ball.distance_to(hit.position) < EMPTY_GROUND_M:
		var along: Vector3 = kit.empty_way.slide(hit.normal)
		if along.length() > 0.1:
			kit.empty_way = along.normalized().slerp(hit.normal, EMPTY_GROUND_UP_DEG / 90.0)
			hit = _first_in_way(space, ball, kit.empty_way, reach)
	kit.empty_reach = reach if hit.is_empty() else ball.distance_to(hit.position)
	kit.empty_age = 0.0
	kit.empty_held = held


static func _first_in_way(space: PhysicsDirectSpaceState3D, ball: Vector3, way: Vector3, reach: float) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, ball + way * reach, Augments.WORLD_MASK | Augments.ENEMY_MASK))


# Whether what a press would hook now is what the empty throw was meant for.
static func empty_takes(kit, ball: Vector3) -> bool:
	if not kit.empty_held or int(kit.aim.get("state", Augments.AIM_NONE)) == Augments.AIM_NONE:
		return false
	if kit.empty_mark.has("body"):
		return is_instance_valid(kit.empty_mark.body) and kit.aim.get("body") == kit.empty_mark.body
	if kit.empty_mark.has("point"):
		return kit.empty_mark.point.distance_to(kit.aim.point) <= EMPTY_SAME_M
	return kit.empty_way.angle_to(kit.aim.point - ball) <= deg_to_rad(EMPTY_OFF_DEG)


static func _reaches(space: PhysicsDirectSpaceState3D, ball: Vector3, at: Vector3) -> bool:
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, at, Augments.WORLD_MASK))
	return wall.is_empty() or wall.position.distance_to(at) <= 0.65


# The Warden whose marked place the aim is near: "body" takes the hook now, or it is "blocked" by a machine in the rope's way.
static func _marked_first(kit, tall: Array, space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3, ball: Vector3,
		reach: float) -> Dictionary:
	var out := {"body": null, "blocked": null}
	for warden: Node3D in tall:
		if not warden.has_method(&"marks_hook") or not warden.marks_hook() or not _takes_hook(warden):
			continue
		var held := is_same(warden, kit.lock_body)
		var at := warden.global_position
		var off := forward.angle_to(at - from) - atan(_radius(warden) / maxf(from.distance_to(at), 0.1))
		if off > deg_to_rad(MARKED_DEG + (MARKED_HOLD_DEG if held else 0.0)) or ball.distance_to(at) > reach * (HELD_REACH if held else 1.0) \
				or (at - ball).slide(Vector3.UP).dot(forward) <= 0.0 or not _line_free(space, warden, from, ball):
			continue
		if _machine_between(space, warden, ball, held):
			out.blocked = warden
		else:
			out.body = warden
	return out


# A hook point of the park under the crosshair, nearer than the Warden: who looks right at it wants to swing.
static func _post_before(kit, warden: Node3D, space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3, ball: Vector3,
		reach: float) -> bool:
	var last: Dictionary = kit.aim if kit.aim is Dictionary else {}
	var post: Dictionary = _hook_points(space, from, forward, ball, reach, last.get("point") if last.has("hook_point") else null, 0.0).near
	if post.is_empty() or not post.under or from.distance_to(post.aim.point) >= from.distance_to(warden.global_position):
		return false
	var body = post.aim.get("body")
	return body == null or not body.is_in_group(Augments.BEATEN_GROUP)


static func _machine_between(space: PhysicsDirectSpaceState3D, warden: Node3D, ball: Vector3, held: bool) -> bool:
	var at := warden.global_position
	var side := ball.direction_to(at).cross(Vector3.UP).normalized() * BLOCKED_HOLD_M
	for beside: Vector3 in ([Vector3.ZERO, side, -side] if held else [Vector3.ZERO]):
		var ray := PhysicsRayQueryParameters3D.create(ball + beside, at + beside, Augments.ENEMY_MASK, [warden.get_rid()])
		if space.intersect_ray(ray).is_empty():
			return false
	return true


static func _warden_first(pick: Dictionary, warden: Dictionary) -> Dictionary:
	if warden.is_empty() or pick.is_empty():
		return warden if pick.is_empty() else pick
	if pick.off <= (deg_to_rad(ENEMY_HOLD_DEG) if pick.held else 0.0):
		return pick
	var lead := WARDEN_LEAD_DEG + (WARDEN_HOLD_DEG if warden.held else 0.0) - (WARDEN_HOLD_DEG if pick.held else 0.0)
	return pick if warden.off - pick.off >= deg_to_rad(lead) else warden


# All enemies, or in a crowd one half of them and the best of the look before, so none that matters drops out.
# Without such a look before, all of them.
static func _this_look(kit, enemies: Array, forward: Vector3) -> Array:
	var turned: float = forward.angle_to(kit.lock_look)
	kit.lock_look = forward
	if enemies.size() <= CROWD or kit.lock_best.is_empty() or turned > deg_to_rad(JUMP_DEG):
		return enemies
	kit.lock_half = not kit.lock_half
	var middle := enemies.size() >> 1
	var out := enemies.slice(middle) if kit.lock_half else enemies.slice(0, middle)
	for entry: Dictionary in kit.lock_best:
		if is_instance_valid(entry.body) and not out.has(entry.body):
			out.append(entry.body)
	return out


# Under the aim a hook point loses only to an enemy that covers the aim in front of it. Beside the
# aim the nearer of the two wins, and a near tie goes to the enemy.
static func _swing_wins(swing: Dictionary, pick: Dictionary, from: Vector3) -> bool:
	if swing.under:
		return not pick.under or from.distance_to(pick.body.global_position) >= from.distance_to(swing.aim.point)
	return pick.off > swing.off + deg_to_rad(_tie_deg(pick, swing.held))


static func _tie_deg(pick: Dictionary, swing_held: bool) -> float:
	return POINT_TIE_DEG + (HOLD_DEG if pick.held else 0.0) - (HOLD_DEG if swing_held else 0.0)


static func _on_enemy(enemy: Node3D, ball: Vector3) -> Dictionary:
	var away := ball - enemy.global_position
	return {"point": enemy.global_position, "normal": away.normalized() if away.length() > 0.01 else Vector3.UP, "body": enemy}


# The hook points nearest to the aim: "near" the rope reaches, "far" lies just past it. `held` is the
# point the last look chose. Nothing `within_deg` or more beside the aim could win, so it is not looked for.
static func _hook_points(space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3, ball: Vector3,
		reach: float, held, within_deg: float) -> Dictionary:
	var out := {"near": {}, "far": {}}
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward)
	var looks: Array[Vector3] = [forward]
	if held is Vector3 and forward.angle_to(held - from) <= deg_to_rad(POINT_DEG + HOLD_DEG):
		looks.append(from.direction_to(held))
	var first_beside := looks.size()
	for beside: Vector2 in POINT_LOOKS:
		if beside.length() < within_deg:
			looks.append((forward + right * tan(deg_to_rad(beside.x)) + up * tan(deg_to_rad(beside.y))).normalized())
	for i in looks.size():
		var aim := _hook_point(space, from, looks[i], ball, reach * (1.0 + BEYOND))
		if aim.is_empty():
			continue
		var reached: bool = ball.distance_to(aim.point) <= reach
		var kept := i > 0 and i < first_beside
		var off := 0.0 if i == 0 else forward.angle_to(looks[i])
		if out["near" if reached else "far"].is_empty():
			out["near" if reached else "far"] = {"aim": aim, "off": off, "held": kept,
				"under": i == 0 or (kept and off <= deg_to_rad(HOLD_DEG))}
		if reached:
			break
	return out


# The stake, handle, cable eye or post along one look, or nothing. A beam or a leg that nobody
# marked as a hook point never beats an enemy.
static func _hook_point(space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3, ball: Vector3,
		reach: float) -> Dictionary:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + forward * Augments.AIM_CAST,
		Augments.WORLD_MASK | Augments.GRAPPLE_HANDLE_MASK | Augments.STAKE_MASK))
	if hit.is_empty():
		return {}
	var body := hit.collider as Node3D
	if body == null:
		return {}
	var mount := body.get_parent()
	var stake := body.is_in_group(Augments.STAKE_GROUP)
	var whole := stake or body.is_in_group(Augments.WORLD_ANCHOR_GROUP)
	var posts := mount.has_meta("anchor_posts")
	if not whole and not posts and not mount.has_meta("park_recipe"):
		return {}
	var at: Vector3 = hit.position
	if ball.distance_to(at) > reach or (at - ball).dot(forward) <= 0.0 or (not stake and hit.normal.y > Augments.WALKABLE_Y):
		return {}
	var out := {"state": Augments.AIM_BODY if stake else Augments.AIM_REACH, "point": at, "normal": hit.normal,
		"hook_point": true}
	if whole:
		out["body"] = body
	else:
		_centre_on_eye(out, hit, space, ball, reach)
		if not posts and not out.has("socket"):
			return {}
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, at, Augments.WORLD_MASK))
	return out if wall.is_empty() or wall.position.distance_to(at) <= 0.65 else {}


static func _world(tuning, space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3,
		ball: Vector3, reach: float) -> Dictionary:
	var world := Augments.grapple_target(space, from, forward, ball, reach, tuning.f("grapple_assist_deg"),
		Augments.WORLD_MASK | Augments.ENEMY_MASK | Augments.STAKE_MASK, false)
	if int(world.get("state", Augments.AIM_NONE)) != Augments.AIM_NONE:
		var pt: Vector3 = world.get("point", Vector3.ZERO)
		var through := pt if world.has("body") else pt + ball.direction_to(pt) * 0.04
		var los := space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, through, Augments.WORLD_MASK))
		if not los.is_empty():
			var hit_pt: Vector3 = los["position"]
			if hit_pt.distance_to(pt) > 0.65:
				if hit_pt.distance_to(ball) <= reach and (los["normal"] as Vector3).y <= Augments.WALKABLE_Y:
					world["point"] = hit_pt
					world["normal"] = los["normal"]
				else:
					return Augments.no_aim()
			if not world.has("body"):
				_centre_on_eye(world, los, space, ball, reach)
	return world


static func _fresh_pole(kit, space: PhysicsDirectSpaceState3D, forward: Vector3, ball: Vector3, reach: float) -> Dictionary:
	if kit.fresh_left <= 0.0 or not is_instance_valid(kit.fresh_pole) or kit.fresh_pole.is_queued_for_deletion():
		return {}
	var head: Vector3 = kit.fresh_pole.global_position
	if head.distance_to(ball) > reach or ball.direction_to(head).dot(forward) < Augments.FRESH_POLE_VIEW:
		return {}
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, head + ball.direction_to(head) * -0.1, Augments.WORLD_MASK)).is_empty():
		return {}
	return {"state": Augments.AIM_BODY, "point": head, "normal": Vector3.UP, "body": kit.fresh_pole}


static func _centre_on_eye(world: Dictionary, hit: Dictionary, space: PhysicsDirectSpaceState3D,
		ball: Vector3, reach: float) -> void:
	var surface := hit.get("collider") as StaticBody3D
	if surface == null:
		return
	var mount := surface.get_parent() as Node3D
	if mount == null or not mount.has_meta("park_recipe"):
		return
	var eye: Dictionary = CABLE_EYES.get(mount.get_meta("park_recipe"), {})
	if eye.is_empty():
		return
	var centre: Vector3 = eye.centre
	var offset := mount.to_local(world.point) - centre
	if absf(absf(offset.z) - eye.barrel) > 0.02 or Vector2(offset.x, offset.y).length() > eye.radius:
		return
	var face := Vector3.BACK * signf(offset.z)
	if (mount.global_basis * face).normalized().dot(hit.normal) < 0.99:
		return
	var socket := mount.to_global(centre + face * eye.hub)
	if ball.distance_to(socket) <= reach and space.intersect_ray(
			PhysicsRayQueryParameters3D.create(ball, socket, Augments.WORLD_MASK)).is_empty():
		world["socket"] = socket


# Enemies near the aim, best first: "near" the rope reaches, "far" lie just past it. Those that cover the
# aim come before every other, the first along the aim first, for that is the one the player sees there. This runs over every enemy on every tick, so it does the least first.
static func _in_lock(enemies: Array, held, locked: bool, cone: float, from: Vector3, forward: Vector3, ball: Vector3,
		reach: float) -> Dictionary:
	var near: Array[Dictionary] = []
	var far: Array[Dictionary] = []
	# The best Warden once more by itself, so a crowd before it never pushes it out of the few that are kept.
	var wardens: Array[Dictionary] = []
	var limit := reach * (1.0 + BEYOND)
	var limit_squared := limit * limit
	var ball_cone := cos(maxf(cone * 2.5, deg_to_rad(PARALLAX_MIN_CONE_DEG)))
	if held != null:
		_weigh_held(held, locked, near, far, cone, from, forward, ball, reach)
		if not near.is_empty() and held.has_method(&"draws_hook"):
			wardens.append(near[0])
	for enemy: Node3D in enemies:
		var at := enemy.global_position
		var from_ball := at - ball
		var gap := from_ball.length_squared()
		var ahead := from_ball.dot(forward)
		if gap > limit_squared or ahead <= 0.0 or enemy == held:
			continue
		gap = sqrt(gap)
		if ahead < gap * ball_cone:
			continue
		var from_eye := at - from
		var radius = enemy.get(&"radius")
		var deep := maxf(from_eye.length(), 0.1)
		var off := forward.angle_to(from_eye) - atan((maxf(radius, 0.8) if radius != null else 0.8) / deep)
		if off > cone:
			continue
		var score := deep / reach if off <= 0.0 else 10.0 + off / cone + gap / reach * NEAR_WEIGHT
		if gap <= reach:
			if near.size() < LINE_CHECKS or score < near[-1].score:
				_keep(near, LINE_CHECKS, enemy, off, off <= 0.0, false, score)
			if enemy.has_method(&"draws_hook"):
				_keep(wardens, 1, enemy, off, off <= 0.0, false, score)
		elif far.size() < BEYOND_CHECKS or score < far[-1].score:
			_keep(far, BEYOND_CHECKS, enemy, off, off <= 0.0, false, score)
	return {"near": near, "far": far, "wardens": wardens}


# The target of the last look gets a wider cone and a head start, and a longer rope if it was in reach. It
# covers the aim a little past its edge, so another one behind that edge does not flicker with it.
static func _weigh_held(held: Node3D, locked: bool, near: Array[Dictionary], far: Array[Dictionary], cone: float, from: Vector3,
		forward: Vector3, ball: Vector3, reach: float) -> void:
	var from_ball := held.global_position - ball
	var from_eye := held.global_position - from
	var gap := from_ball.length()
	var ball_cone := maxf(cone * 2.5, deg_to_rad(PARALLAX_MIN_CONE_DEG)) * STICKY
	var off := maxf(0.0, forward.angle_to(from_eye) - atan(_radius(held) / maxf(from_eye.length(), 0.1)))
	if gap > reach * (1.0 + BEYOND) or from_ball.dot(forward) <= 0.0 or off > cone * STICKY \
			or (gap > 0.05 and forward.angle_to(from_ball) > ball_cone):
		return
	var under := off <= deg_to_rad(HOLD_DEG)
	var score := from_eye.length() / reach if off <= deg_to_rad(ENEMY_HOLD_DEG) \
		else 10.0 + off / cone + gap / reach * NEAR_WEIGHT - 2.0 * deg_to_rad(ENEMY_HOLD_DEG) / cone
	if gap <= reach * (HELD_REACH if locked else 1.0):
		_keep(near, LINE_CHECKS, held, off, under, true, score)
	else:
		_keep(far, BEYOND_CHECKS, held, off, under, true, score)


# A Warden without a guard gives the line nothing to pull on.
static func _takes_hook(enemy: Node3D) -> bool:
	return enemy is CollisionObject3D and (enemy.collision_layer & Augments.ENEMY_MASK) != 0 and Augments.hookable_body(enemy) \
		and not enemy.get_meta("guardless", false) and not (enemy.has_method(&"draws_hook") and not enemy.draws_hook())


# Only the few whose line will be looked at are kept, so a crowd is never sorted.
static func _keep(best: Array[Dictionary], most: int, enemy: Node3D, off: float, under: bool, held: bool, score: float) -> void:
	if not _takes_hook(enemy):
		return
	var place := best.size()
	while place > 0 and score < best[place - 1].score:
		place -= 1
	best.insert(place, {"body": enemy, "off": maxf(0.0, off), "under": under, "held": held, "score": score})
	if best.size() > most:
		best.pop_back()


static func _first_free(space: PhysicsDirectSpaceState3D, found: Array[Dictionary], from: Vector3, ball: Vector3) -> Dictionary:
	for entry in found:
		if _line_free(space, entry.body, from, ball):
			return entry
	return {}


# A free line to the middle, or to two of the top and the sides: a thin pillar costs nothing, and the
# rope never pulls into the rock an enemy only peeks over.
static func _line_free(space: PhysicsDirectSpaceState3D, enemy: Node3D, from: Vector3, ball: Vector3) -> bool:
	var middle := enemy.global_position
	var radius := _radius(enemy)
	if _sees(space, middle, radius, from, ball):
		return true
	var side := ball.direction_to(middle).cross(Vector3.UP).normalized() * radius * 0.8
	var left := _sees(space, middle - side, radius, from, ball)
	var right := _sees(space, middle + side, radius, from, ball)
	return (left and right) or ((left or right) and _sees(space, middle + Vector3.UP * radius * 0.8, radius, from, ball))


# The ball's line must be free. The camera may look past what stands level with the ball or touches the enemy.
static func _sees(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float, from: Vector3, ball: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, at, Augments.WORLD_MASK)).is_empty() \
		and _in_view(space, at, radius, from, ball)


static func _in_view(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float, from: Vector3, ball: Vector3) -> bool:
	var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, at, Augments.WORLD_MASK))
	if seen.is_empty():
		return true
	var hit := from.distance_to(seen.position)
	return hit <= from.distance_to(ball) + 0.5 or hit >= from.distance_to(at) - radius


# Machines that are hooked at a handle, or that say where the body below their own hook place begins.
static func _tall_ones(enemies: Array) -> Array:
	var out := []
	for enemy: Node3D in enemies:
		if enemy.has_meta(Augments.HANDLES) or enemy.has_meta(Augments.BODY_FROM):
			out.append(enemy)
	return out


# Whoever looks at a tall machine means its handle, however high it sits: the angle from the ball never
# refuses it. The machine is as near to the aim as the nearest place of its body that the player sees.
static func _on_tall(tall: Array, held, locked: bool, space: PhysicsDirectSpaceState3D, cone: float, from: Vector3,
		forward: Vector3, ball: Vector3, reach: float) -> Dictionary:
	var out := {"near": {}, "far": {}}
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward)
	for enemy: Node3D in tall:
		var whole := Augments.hookable_body(enemy)
		var foot: Vector3 = enemy.get_meta(Augments.BODY_FROM, enemy.global_position)
		for hook: Node3D in ([enemy] if whole else Augments.handles_of(enemy)):
			if not is_instance_valid(hook) or (not whole and (hook.collision_layer & Augments.GRAPPLE_HANDLE_MASK) == 0):
				continue
			var kept: bool = hook == held
			var slack := deg_to_rad(HOLD_DEG) if kept else 0.0
			var to := hook.global_position - from
			var rise := atan2(to.dot(up), to.dot(forward))
			var above := up != Vector3.ZERO and rise >= 0.0 and rise <= deg_to_rad(HANDLE_UP_DEG) + slack \
				and absf(asin(clampf(to.normalized().dot(right), -1.0, 1.0))) <= deg_to_rad(HANDLE_CONE_DEG) + slack
			if not above and forward.angle_to(to) > deg_to_rad(HANDLE_CONE_DEG) + slack:
				continue
			var gap := ball.distance_to(hook.global_position)
			if gap > reach * (1.0 + BEYOND) or (hook.global_position - ball).slide(Vector3.UP).dot(forward) <= 0.0:
				continue
			var seen := _seen_at(space, foot, hook.global_position, _radius(enemy), from, forward, ball)
			if seen.x > cone * (STICKY if kept else 1.0) or not _line_free(space, hook, from, ball):
				continue
			var list := "near" if gap <= reach * (HELD_REACH if kept and locked else 1.0) else "far"
			out[list] = _nearer(out[list], {"body": hook, "off": seen.x, "deep": seen.y, "under": seen.x <= slack, "held": kept}, from)
	return out


# How far beside the aim (x) and how far away (y) the visible place between foot and top is that lies nearest to the aim.
static func _seen_at(space: PhysicsDirectSpaceState3D, foot: Vector3, top: Vector3, radius: float, from: Vector3,
		forward: Vector3, ball: Vector3) -> Vector2:
	var ahead := from + forward * maxf(from.distance_to(foot), from.distance_to(top))
	var best := Vector2(INF, INF)
	for at: Vector3 in [Geometry3D.get_closest_points_between_segments(from, ahead, foot, top)[1], foot,
			foot.lerp(top, 0.25), foot.lerp(top, 0.5), foot.lerp(top, 0.75), top]:
		var off := maxf(0.0, forward.angle_to(at - from) - atan(radius / maxf(from.distance_to(at), 0.1)))
		if off < best.x and _in_view(space, at, radius, from, ball):
			best = Vector2(off, from.distance_to(at))
	return best


# The one nearer to the aim. With the aim on both, the one the player sees there: the first along the aim.
static func _nearer(a: Dictionary, b: Dictionary, from: Vector3) -> Dictionary:
	if a.is_empty() or b.is_empty():
		return b if a.is_empty() else a
	var hold := deg_to_rad(ENEMY_HOLD_DEG)
	var on_a: bool = a.off <= (hold if a.held else 0.0)
	var on_b: bool = b.off <= (hold if b.held else 0.0)
	if on_a and on_b:
		return a if _deep(a, from) <= _deep(b, from) else b
	if on_a != on_b:
		return a if on_a else b
	return a if a.off - (2.0 * hold if a.held else 0.0) <= b.off - (2.0 * hold if b.held else 0.0) else b


static func _deep(pick: Dictionary, from: Vector3) -> float:
	return pick.get("deep", from.distance_to(pick.body.global_position))


static func _radius(enemy: Node3D) -> float:
	var radius = enemy.get("radius")
	return maxf(float(radius), 0.8) if radius != null else 0.8


# The nearest handle to the crosshair wins over every other target in a wide cone.
static func _handle(enemies: Array, space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3,
		ball: Vector3, reach: float) -> Dictionary:
	var best := {}
	var limit := deg_to_rad(HANDLE_CONE_DEG)
	for enemy in enemies:
		for handle in Augments.handles_of(enemy):
			if not is_instance_valid(handle) or (handle.collision_layer & Augments.GRAPPLE_HANDLE_MASK) == 0:
				continue
			var point: Vector3 = handle.global_position
			var angle := forward.angle_to(point - from)
			if angle > limit or ball.distance_to(point) > reach or forward.dot(point - ball) <= 0.0:
				continue
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, point, Augments.WORLD_MASK)).is_empty():
				continue
			var cover := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, point, Augments.WORLD_MASK))
			if not cover.is_empty() and from.distance_to(cover["position"]) > from.distance_to(ball) + 0.5:
				continue
			limit = angle
			best = {"state": Augments.AIM_ASSIST, "point": point, "normal": point.direction_to(ball), "body": handle}
	return best


# A part an enemy wears, in a narrow cone. It must be in sight past every body, its wearer's too, and
# less than `within` beside the aim: nearer than the middle of the enemy the hook would take, or no
# further from the aim than an enemy that beats a hook point. The part of the last look gets a head
# start, or what the hook would take instead if that was `last`: so a resting aim never flickers.
static func _worn(enemies: Array, space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3,
		ball: Vector3, reach: float, within: float, last: Dictionary, other_held: bool) -> Dictionary:
	var best := {}
	var hold := deg_to_rad(WORN_HOLD_DEG)
	var held = last.get("body")
	var limit := minf(deg_to_rad(WORN_CONE_DEG), within - (hold if other_held else 0.0))
	for enemy in enemies:
		if not enemy.has_meta(Augments.WORN):
			continue
		for part in Augments.worn_by(enemy):
			var point: Vector3 = part.global_position
			var again := is_same(part, held)
			var angle := forward.angle_to(point - from) - (hold if again else 0.0)
			if angle >= limit or ball.distance_to(point) > reach * (HELD_REACH if again else 1.0) or forward.dot(point - ball) <= 0.0:
				continue
			# The camera's own look begins level with the ball: what stands behind that hides nothing.
			var eye := from.move_toward(point, from.distance_to(ball) + 0.5)
			if _covered(space, ball, point) or _covered(space, eye, point):
				continue
			limit = angle
			best = {"state": Augments.AIM_BODY, "point": point, "normal": point.direction_to(ball), "body": part}
	return best


static func _covered(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Augments.WORLD_MASK | Augments.ENEMY_MASK)).is_empty()


# Whether the aim is at a surface the hook can bite, which the forged ring marks. A cable
# eye wears its own jaws.
static func marks_surface(aim: Dictionary) -> bool:
	var state := int(aim.get("state", Augments.AIM_NONE))
	return not aim.has("socket") and (state in [Augments.AIM_REACH, Augments.AIM_ASSIST] or Augments.anchor_line(aim.get("body")))


static func warden_guarded(aim: Dictionary) -> bool:
	var body = aim.get("body")
	return is_instance_valid(body) and body.get("kind") == "warden" and not body.get_meta("guardless", false) \
		and body.has_method("staggered") and not body.staggered() \
		and not (body.has_method("just_struck") and body.just_struck()) \
		and not (body.has_method("laid_open") and body.laid_open())


static func line_snapshot(player) -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {}
	if player.has_method("grapple_rig_state"):
		return player.grapple_rig_state()
	var kit = player.get("kit")
	var pos: Vector3 = player.shown_position() if player.has_method("shown_position") else Vector3.ZERO
	var st = player.get("state")
	var ch = player.get("chain")
	var pole_t := float(kit.get("pole_time")) if kit != null and kit.get("pole_time") != null else 0.0
	var grip_s := String(kit.get("grip")) if kit != null and kit.get("grip") != null else ""
	return {
		"hooked": kit != null and kit.get("hooked") != null and bool(kit.get("hooked")),
		"on_body": kit != null and kit.get("on_body") != null and bool(kit.get("on_body")),
		"winching": kit != null and kit.get("winching") != null and bool(kit.get("winching")),
		"rope": float(kit.get("rope")) if kit != null and kit.get("rope") != null else 0.0,
		"anchor": kit.get("anchor") if kit != null and kit.get("anchor") != null else Vector3.ZERO,
		"anchor_body": kit.get("anchor_body") if kit != null else null,
		"anchor_normal": kit.get("anchor_normal") if kit != null and kit.get("anchor_normal") != null else Vector3.ZERO,
		"aim": kit.get("aim") if kit != null and kit.get("aim") != null else Augments.no_aim(),
		"line_state": int(kit.get("line_state")) if kit != null and kit.get("line_state") != null else Augments.LINE_IDLE,
		"pole_time": pole_t,
		"pole_brace": Augments.POLE_BRACE,
		"pole_snap": Augments.POLE_SNAP,
		"pole_bracing": Augments.pole_line(kit) and pole_t >= Augments.POLE_BRACE if kit != null and kit.get("on_body") != null else false,
		"grip": grip_s,
		"shown_position": pos,
		"velocity": st.get("velocity") if st != null and st.get("velocity") != null else Vector3.ZERO,
		"chain": ch.snapshot() if ch != null and ch.has_method("snapshot") else {},
	}


static func pole_countdown_fraction(snap: Dictionary) -> float:
	if String(snap.get("grip", "")) != "pole" or not bool(snap.get("hooked", false)):
		return 0.0
	var brace := float(snap.get("pole_brace", Augments.POLE_BRACE))
	var snap_w := float(snap.get("pole_snap", Augments.POLE_SNAP))
	var total := maxf(0.01, brace + snap_w)
	var left := clampf(total - float(snap.get("pole_time", 0.0)), 0.0, total)
	return left / total


static func chain_grace_fraction(snap: Dictionary) -> float:
	var chain: Dictionary = snap.get("chain", {})
	return clampf(float(chain.get("grace_left", 0.0)) / CHAIN_GRACE_S, 0.0, 1.0)


static func swing_arc_points(origin: Vector3, velocity: Vector3, anchor: Vector3, rope: float, steps := 10,
		gravity := DEFAULT_SWING_GRAVITY) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var pos := origin
	var vel := velocity
	var dist := origin.distance_to(anchor)
	var tether := maxf(2.0, minf(rope, dist) if rope > 0.1 else dist)
	var dt := 0.045
	pts.append(pos)
	for _i in steps:
		vel += Vector3.DOWN * gravity * dt
		var to_a := anchor - pos
		var d := to_a.length()
		if d >= tether and d > 0.01:
			var dir := to_a / d
			var out_v := -vel.dot(dir)
			if out_v > 0.0:
				vel += dir * out_v
		pos += vel * dt
		var next_to_a := anchor - pos
		var nd := next_to_a.length()
		if nd > tether and nd > 0.01:
			pos = anchor - (next_to_a / nd) * tether
		pts.append(pos)
	return pts


static func chain_snap_hint(origin: Vector3, velocity: Vector3, anchor: Vector3, rope: float,
		targets: Array, radius := CHAIN_SNAP_RADIUS_M, gravity := DEFAULT_SWING_GRAVITY) -> Dictionary:
	var arc := swing_arc_points(origin, velocity, anchor, rope, 12, gravity)
	var best := {}
	var best_d := radius
	for target_row in targets:
		if not (target_row is Dictionary):
			continue
		var pt: Vector3 = target_row.get("point", Vector3.INF)
		if not pt.is_finite():
			continue
		for i in range(1, arc.size()):
			var d := arc[i].distance_to(pt)
			if d < best_d:
				best_d = d
				best = {
					"id": String(target_row.get("id", "")),
					"kind": String(target_row.get("kind", "")),
					"point": pt,
					"arc_index": i,
					"dist": d,
				}
	return best


static func burst_wait(kit) -> float:
	if kit.mounted:
		return INF
	if kit.on(Augments.SPRINT):
		if kit.sprinting:
			return INF
		return _slot_wait(kit.abilities, AbilityState.MOVEMENT)
	if kit.on(Augments.BLINK):
		if kit.cloaked and kit.knob("cloak_free_blink"):
			return 0.0
		return _slot_wait(kit.abilities, AbilityState.MOVEMENT)
	if kit.on(Augments.CLAW_PULL) or kit.on(Augments.SURGE) or kit.on(Augments.RECOIL):
		return _slot_wait(kit.abilities, AbilityState.MOVEMENT)
	return INF


static func _slot_wait(abilities, name: String) -> float:
	if abilities.ready(name):
		return 0.0
	var s = abilities.slot(name)
	if not s.available or abilities.silenced(name):
		return INF
	var cd: float = abilities.cooldown_of(name)
	if cd <= 0.0:
		return INF
	return maxf(0.0, cd - s.recharge)


static func burst_ready(kit) -> bool:
	return burst_wait(kit) <= 0.0
