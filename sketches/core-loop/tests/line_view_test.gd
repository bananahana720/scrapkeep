extends SceneTree

const T := preload("res://tests/support/t.gd")
const LineView := preload("res://src/presentation/line_view.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const AimStyle := preload("res://src/movement/aim_style.gd")
const AugmentKit := preload("res://src/movement/augment_kit.gd")
const Augments := preload("res://src/movement/augments.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# The harpoon line's sights (HLv): the cable's width on screen, lock against latch, the dry
# fire and the reticle's readiness ring. It steps the view with fixed deltas; no wall clock.

const FRAME := 1.0 / 60.0
const DEPTH := 45.0
# The chase camera's widest lens (FOV_CAP), where a cable is thinnest on screen.
const WIDEST_FOV := 88.0
const SOURCES := ["res://src/presentation/line_view.gd", "res://src/movement/aim_style.gd"]
const BLACK_BACKING := "Color(0.0, 0.0, 0.0, 0.55)"

var _t


class FakePlayer extends Node3D:
	var kit := AugmentKit.new()
	var state := {"velocity": Vector3.ZERO}
	var events := GameEvents.new()
	var tuning := Tuning.new()

	func shown_position() -> Vector3:
		return global_position

	func ball_position() -> Vector3:
		return global_position

	func grapple_range() -> float:
		return 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_t = T.new("line_view_test")
	var camera := Camera3D.new()
	camera.fov = WIDEST_FOV
	root.add_child(camera)
	camera.position = Vector3(0.0, 0.0, DEPTH)
	camera.current = true
	var player := FakePlayer.new()
	root.add_child(player)
	player.position = Vector3(-4.0, 0.0, 0.0)
	var view := LineView.new()
	root.add_child(view)
	view.setup(player, camera, player.events)
	_cable(view, player, camera)
	_take_up(view, player)
	_bridle(view, player)
	_fairlead(view, player)
	_carriage()
	_empty_throw(view, player)
	_toward_lens(view, player, camera)
	_latch(view, player, camera)
	_lock(view, player)
	_lock_at_rim(view, player, camera)
	_transients(view, player)
	_star(view, player, camera)
	_reticle(player)
	_colours()
	view.free()
	player.events.free()
	player.free()
	camera.free()
	quit(_t.verdict())


# MOTION-SPEC swing row: the drawn rope leaves the collar fairlead, 1.06 m from the centre on the
# anchor's planar side, never inside the 1.0 collider; overhead it holds the last yaw.
# The hero's Fairlead carriage turns RopeExit to the anchor's side, through a yawed pod.
func _carriage() -> void:
	var hook := HeroAssets.new()
	var pod := Node3D.new()
	pod.position = Vector3(2.0, 1.0, 3.0)
	pod.rotation.y = 0.7
	var exit := Node3D.new()
	exit.name = "RopeExit"
	pod.add_child(exit)
	root.add_child(pod)
	HeroAssets.add_fairlead(pod)
	var anchor := pod.position + Vector3(-9.0, 5.0, 4.0)
	for i in 40:
		hook.steer_fairlead(pod, anchor, FRAME)
	var off := exit.global_position - pod.position
	var flat := Vector3(-9.0, 0.0, 4.0).normalized()
	_t.check("FL-5 RopeExit rides the carriage to the anchor's side", exit.get_parent().name == "Fairlead" and absf(off.length() - 1.06) <= 0.001 and absf(off.y) <= 0.001 and off.normalized().distance_to(flat) <= 0.001,
		"RopeExit %s from the pod, want 1.06 m toward %s" % [off, flat])
	pod.free()
	hook.free()


# The rope to something behind the lens never shows a cut end and never hides the ball; one to something ahead keeps its width.
func _toward_lens(view, player, camera) -> void:
	var was: Transform3D = camera.global_transform
	var ball: Vector3 = player.shown_position()
	camera.global_position = ball + Vector3(0.0, 2.5, 9.0)
	camera.look_at(ball)
	var ahead: Vector3 = -camera.global_basis.z
	var depth: float = (ball - camera.global_position).dot(ahead)
	for case in [["behind, to the left", Vector3(-9.0, 6.0, 24.0)], ["straight behind", Vector3(0.0, 5.0, 24.0)], ["just before the lens", Vector3(-1.5, 2.0, 5.5)], ["ahead", Vector3(-9.0, 6.0, -24.0)]]:
		player.kit.hooked = true
		player.kit.anchor = ball + case[1]
		player.kit.rope = case[1].length()
		for i in 30:
			view.step(FRAME)
		var strip: PackedVector3Array = view.cable.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var over := 0.0
		var near := 0.0
		var widest := 0.0
		for i in range(0, strip.size(), 2):
			var at := strip[i].lerp(strip[i + 1], 0.5)
			var wide: float = strip[i].distance_to(strip[i + 1]) / view.metres_per_px(at)
			var deep: float = (at - camera.global_position).dot(ahead)
			widest = maxf(widest, wide)
			if deep < depth * 0.3:
				near = maxf(near, wide)
			if deep < depth - 1.0 and (ball - camera.global_position).cross(camera.global_position.direction_to(at)).length() < 0.9:
				over = maxf(over, wide)
		var end: float = strip[-1].distance_to(strip[-2]) / view.metres_per_px(strip[-1])
		if case[0] == "ahead":
			_t.check("a rope to something ahead keeps its width to the end", end > 15.0, "%.1f px" % end)
		else:
			_t.check("a rope towards the lens is gone before it is cut", near < 0.5 and end < 0.5, "%s: %.1f px near the lens, %.1f px at the end" % [case[0], near, end])
			_t.check("it is a wire over the ball and still shows the way", over < 7.0 and widest > 3.0, "%s: %.1f px over the ball, %.1f px at most" % [case[0], over, widest])
		player.kit.hooked = false
		view.step(FRAME)
	camera.global_transform = was
	player.kit.empty_way = Vector3.UP
	player.kit.empty_reach = 2.5
	player.kit.empty_age = 0.0
	var stands := 0.0
	while player.kit.empty_age < FeelTuning.live().empty_throw_s:
		view.step(FRAME)
		stands += FRAME if view.cable.visible else 0.0
		player.kit.empty_age += FRAME
	player.kit.empty_age = -1.0
	view.step(FRAME)
	_t.check("a hook stopped close by leaves no stub on the arm", stands > 0.05 and stands < 0.2, "%.2f s" % stands)


# A hook thrown at nothing: the arm on the ball turns to the rope it starts from, and pale barbs mark the hook's end.
func _star(view, player, camera) -> void:
	var was: Transform3D = camera.global_transform
	var ball: Vector3 = player.shown_position()
	camera.global_position = ball + Vector3(0.0, 2.5, 9.0)
	camera.look_at(ball)
	for metres: float in [3.0, 7.0, 25.0]:
		player.kit.hooked = false
		_settle(view)
		player.kit.hooked = true
		player.kit.on_body = false
		player.kit.anchor = camera.global_position - camera.global_basis.z * metres
		var most := 0.0
		for i in 60:
			view.step(FRAME)
			if view.bite_spark_active():
				most = maxf(most, view.bite_spark.global_basis.x.length() * 0.48 / metres)
		_t.check("the bite's star is seen and never fills the picture", most > (0.03 if metres > 20.0 else 0.1) and most < 0.18,
			"%.0f m before the lens: a ray is %.2f of the way to it" % [metres, most])
	player.kit.hooked = false
	_settle(view)
	camera.global_transform = was


func _empty_throw(view, player) -> void:
	var hero := HeroAssets.new()
	var pod := Node3D.new()
	pod.position = player.shown_position()
	pod.rotation.y = 0.7
	var exit := Node3D.new()
	exit.name = "RopeExit"
	pod.add_child(exit)
	var craft := CraftBall.new()
	craft.name = CraftBall.NODE_NAME
	craft.set_process(false)
	pod.add_child(craft)
	root.add_child(pod)
	HeroAssets.add_fairlead(pod)
	var barbs: MeshInstance3D = view.get_node("HarpoonWake")
	player.kit.empty_reach = 40.0
	for way: Vector3 in [Vector3.RIGHT, Vector3(-0.8, 0.0, 0.2), Vector3(0.0, 0.6, -0.8)]:
		player.kit.empty_way = way
		player.kit.empty_age = 0.0
		var off := 0.0
		var follows := true
		var narrowest := INF
		while player.kit.empty_age < FeelTuning.live().empty_throw_s:
			view.step(FRAME)
			hero.steer_hook(pod, player.kit, view, FRAME)
			player.kit.empty_age += FRAME
			off = maxf(off, exit.global_position.distance_to(view.cable_origin))
			follows = follows and craft.held_at == view.cable_tip
			var mark: AABB = barbs.mesh.get_aabb()
			var wide: float = mark.size.length() / view.metres_per_px(view.cable_tip)
			if view.cable_tip.distance_to(player.shown_position()) > 3.0:
				narrowest = minf(narrowest, wide if barbs.visible and mark.grow(0.05).has_point(view.cable_tip) else 0.0)
		player.kit.empty_age = -1.0
		view.step(FRAME)
		hero.steer_hook(pod, player.kit, view, FRAME)
		_t.check("an empty throw starts at the ball's arm", off < 0.05, "%s: %.3f m beside it" % [way, off])
		_t.check("the arm points at the hook that is out and has it back when it is home", follows and craft.held_at == Vector3.INF, str(way))
		_t.check("pale barbs mark the end of an empty throw", narrowest > 24.0 and not barbs.visible, "%s: %.0f px" % [way, narrowest])
	pod.free()
	hero.free()


func _settle(view, frames := 30) -> void:
	for i in frames:
		view.step(FRAME)


func _fairlead(view, player) -> void:
	var kit = player.kit
	kit.hooked = true
	kit.on_body = false
	kit.rope = 30.0
	var centre: Vector3 = player.global_position
	kit.anchor = centre + Vector3(6.0, 8.0, -8.0)
	_settle(view)
	var flat := Vector3(6.0, 0.0, -8.0).normalized()
	var off: Vector3 = view.cable_origin - centre
	_t.check("FL-1 starts 1.06 m out on the anchor's side", absf(off.length() - 1.06) <= 0.001 and off.normalized().distance_to(flat) <= 0.001 and absf(off.y) <= 0.001,
		"first point %s from the centre, want 1.06 m toward %s" % [off, flat])
	_t.check("FL-1 never inside the collider", off.length() > 1.0, "%.3f m from the centre, collider 1.0" % off.length())
	kit.anchor = centre + Vector3(0.0, 12.0, 0.0)
	_settle(view, 10)
	var held: Vector3 = view.cable_origin - centre
	_t.check("FL-2 overhead holds the last yaw", held.distance_to(off) <= 0.001 and absf(held.length() - 1.06) <= 0.001,
		"overhead first point %s, last %s" % [held, off])
	kit.anchor = centre + Vector3(-5.0, -3.0, 0.0)
	_settle(view)
	var west: Vector3 = view.cable_origin - centre
	_t.check("FL-3 turns with the anchor", west.distance_to(Vector3(-1.06, 0.0, 0.0)) <= 0.001, "first point %s, want (-1.06, 0, 0)" % west)
	# FL-4: a swing's bottom at 30 m/s under an anchor 8 m up: the anchor's planar side flips from
	# west to east as the ball passes under it, and the origin turns at a finite rate by the shorter
	# arc instead of jumping across the collar.
	var worst := 0.0
	var prev: Vector3 = view.cable_origin - centre
	var steps := 0
	for i in 40:
		kit.anchor = centre + Vector3(clampf(-3.0 + 0.5 * i, -3.0, 3.0), 8.0, 0.0)
		view.step(FRAME)
		var now: Vector3 = view.cable_origin - centre
		worst = maxf(worst, prev.angle_to(now))
		prev = now
		steps += 1
	# Independent of the constant: a half turn must take at least 0.15 s, so under 0.35 rad a step.
	var limit := PI / (0.15 * 60.0)
	_t.check("FL-4 turn rate is limited", worst <= limit + 0.0001,
		"largest per-step arc %.4f rad, limit %.4f rad (jump would be %.2f rad)" % [worst, limit, PI])
	_t.check("FL-4 arrives", prev.distance_to(Vector3(1.06, 0.0, 0.0)) <= 0.001, "settled at %s after %d steps" % [prev, steps])
	# FL-6: a new hook on the far side leaves from the anchor's side on its first frame; the rate limit
	# is for a live rope only, or the fresh line would cross the ball while the collar turned.
	kit.hooked = false
	_settle(view, 120)
	kit.hooked = true
	kit.anchor = centre + Vector3(-5.0, 2.0, 0.0)
	view.step(FRAME)
	var fresh: Vector3 = view.cable_origin - centre
	_t.check("FL-6 a new hook starts on the anchor's side", fresh.distance_to(Vector3(-1.06, 0.0, 0.0)) <= 0.001, "first frame %s, want (-1.06, 0, 0)" % fresh)
	# FL-7: the hook jumps to an anchor on the far side between two frames (a hand-off): the rope
	# is drawn throughout, so only the jump marks it fresh.
	kit.anchor = centre + Vector3(5.0, 2.0, 0.0)
	view.step(FRAME)
	var jumped: Vector3 = view.cable_origin - centre
	_t.check("FL-7 a jump to another anchor starts on its side", jumped.distance_to(Vector3(1.06, 0.0, 0.0)) <= 0.001, "first frame %s, want (1.06, 0, 0)" % jumped)
	# FL-8: a re-hook during the let-go fade (the cable is still drawn) snaps by the new-hook rule.
	kit.hooked = false
	view._on_line_state("let_go", null, centre + Vector3(5.0, 2.0, 0.0), "")
	view.step(FRAME)
	kit.hooked = true
	kit.anchor = centre + Vector3(0.0, 2.0, 5.0)
	view.step(FRAME)
	var rehook: Vector3 = view.cable_origin - centre
	_t.check("FL-8 a re-hook during the let-go fade starts on the anchor's side", rehook.distance_to(Vector3(0.0, 0.0, 1.06)) <= 0.001, "first frame %s, want (0, 0, 1.06)" % rehook)
	kit.hooked = false


func _cable(view, player, camera) -> void:
	var kit = player.kit
	kit.hooked = true
	kit.on_body = false
	kit.anchor = Vector3(4.0, 0.0, 0.0)
	kit.rope = 12.0
	view.step(FRAME)
	var slack_colour: Color = view._cable_material.albedo_color
	var slack_radius: float = view.cable_radius
	var slack_px := _measured_px(view, camera)
	var slack_ink := _measured_px(view, camera, true)
	kit.rope = 8.0
	view.step(FRAME)
	var taut_colour: Color = view._cable_material.albedo_color
	var taut_px := _measured_px(view, camera)
	var taut_ink := _measured_px(view, camera, true)
	_t.check("braid and outline stay distinct at long range", slack_px >= 8.9 and taut_px >= 13.9
		and slack_ink - slack_px > 4.0 and taut_ink - taut_px > 4.0,
		"slack %.1f / %.1f, taut %.1f / %.1f px" % [slack_px, slack_ink, taut_px, taut_ink])
	_t.check("HL-1 5 px at 45 m", slack_px >= 5.0 - 0.01 and taut_px >= 5.0 - 0.01,
		"slack %.2f px and taut %.2f px wide at %.0f m at %.0f p" % [slack_px, taut_px, DEPTH, LineView.REF_HEIGHT])
	_t.check("HL-1 slack differs from taut", view.cable_taut and not is_equal_approx(slack_radius, view.cable_radius)
		and taut_colour.get_luminance() > slack_colour.get_luminance(),
		"radius %.2f m slack, %.2f m taut; luminance %.2f slack, %.2f taut" % [slack_radius, view.cable_radius, slack_colour.get_luminance(), taut_colour.get_luminance()])
	_t.check("HL-1 radii", is_equal_approx(slack_radius, 0.115) and is_equal_approx(view.cable_radius, 0.2), "0.115 and 0.2 m")
	camera.position = Vector3(0.0, 0.0, 10.0)
	kit.rope = 12.0
	view.step(FRAME)
	var near_slack := _measured_px(view, camera)
	kit.rope = 8.0
	view.step(FRAME)
	var near_taut := _measured_px(view, camera)
	_t.check("HL-1 radius shows near", near_taut > near_slack, "at 10 m %.1f px slack, %.1f px taut" % [near_slack, near_taut])
	camera.position = Vector3(0.0, 0.0, DEPTH)
	kit.line_state = Augments.LINE_SMASH
	view.step(FRAME)
	var flash: Color = view._cable_material.albedo_color
	for i in 12:
		view.step(FRAME)
	_t.check("smash flashes white", flash.get_luminance() > taut_colour.get_luminance() and view._cable_material.albedo_color.get_luminance() <= flash.get_luminance(),
		"luminance %.2f at the commit, %.2f after" % [flash.get_luminance(), view._cable_material.albedo_color.get_luminance()])
	kit.line_state = Augments.LINE_LATCHED
	kit.hooked = false
	view.step(FRAME)


func _mid_sag(view) -> float:
	var vertices: PackedVector3Array = view.cable.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	return -0.5 * (vertices[LineView.SEGMENTS].y + vertices[LineView.SEGMENTS + 1].y)


func _take_up(view, player) -> void:
	var kit = player.kit
	for rate in [60, 90, 120]:
		var delta: float = 1.0 / rate
		kit.hooked = true
		kit.on_body = false
		kit.anchor = player.shown_position() + Vector3.RIGHT * 12.0
		kit.rope = 15.0
		for frame in rate / 2:
			view.step(delta)
		var loose := _mid_sag(view)
		kit.winching = true
		for frame in rate / 30:
			view.step(delta)
		var taking_up := _mid_sag(view)
		for frame in rate / 5:
			view.step(delta)
		var tight := _mid_sag(view)
		_t.check("winch draws out the belly at %d Hz" % rate,
			loose > 2.3 and taking_up > 1.5 and taking_up < 2.2 and absf(tight) < 0.2,
			"sag %.2f m loose, %.2f after 1/30 s, %.2f tight" % [loose, taking_up, tight])
		var before: PackedVector2Array = view.cable.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		kit.anchor -= Vector3.RIGHT * LineView.SERVING_SPACING
		for frame in rate / 2:
			view.step(delta)
		var after: PackedVector2Array = view.cable.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		_t.check("brass bands feed into the fairlead at %d Hz" % rate,
			absf(before[-1].y) < 0.001 and absf(after[-1].y) < 0.001
			and absf(before[0].y - after[0].y - 1.0) < 0.02
			and absf(after[LineView.SEGMENTS].y - after[0].y * 0.5) < 0.02,
			"one band reeled in, tip pinned: %s to %s" % [before[0], after[0]])
		var preview: PackedVector3Array = view.swing_arc.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_t.check("swing guide is separate tapered marks at %d Hz" % rate,
			preview.size() == 30 and preview[0].distance_to(preview[2]) > preview[-3].distance_to(preview[-1]),
			"%d preview vertices" % preview.size())
		kit.winching = false
		kit.hooked = false
		view.step(delta)


func _measured_px(view, camera, ink := false) -> float:
	var part: MeshInstance3D = view.cable.get_node("CableInk") if ink else view.cable
	var arrays: Array = part.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var thinnest := INF
	for i in range(0, verts.size() - 1, 2):
		var mid := (verts[i] + verts[i + 1]) * 0.5
		var depth := absf(camera.global_position.z - mid.z)
		var focal: float = LineView.REF_HEIGHT * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
		thinnest = minf(thinnest, verts[i].distance_to(verts[i + 1]) * focal / depth)
	return thinnest


func _bridle(view, player) -> void:
	var kit = player.kit
	var rest: Vector3 = player.shown_position()
	var bank := Basis(Vector3.FORWARD, 0.34)
	var swage := view.get_node("BridleSwage") as MeshInstance3D
	player.set_meta("carrier_bank", bank)
	kit.rope = 18.0
	kit.anchor = rest + Vector3(0.0, 12.0, -7.0)
	for rate in [60, 90, 120]:
		kit.hooked = true
		var error := 0.0
		var first_reach := 0.0
		for frame in rate:
			player.position = rest + Vector3.RIGHT * (float(frame) / rate - 0.5) * 8.0
			kit.winching = frame >= rate / 2
			view.step(1.0 / rate)
			if not swage.visible or view.cable.mesh.get_surface_count() != 3:
				error = INF
				break
			var braid: PackedVector3Array = view.cable.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var joint := swage.global_position
			if frame == 0:
				first_reach = joint.distance_to(view.cable_origin)
			var nearest := INF
			for index in range(2, braid.size(), 2):
				var start := (braid[index - 2] + braid[index - 1]) * 0.5
				var end := (braid[index] + braid[index + 1]) * 0.5
				nearest = minf(nearest, joint.distance_to(LineView.clamp_on_cable(start, end, joint)))
			error = maxf(error, nearest)
			error = maxf(error, kit.anchor.distance_to((braid[-1] + braid[-2]) * 0.5))
			var offset: Vector3 = bank.inverse() * (view.cable_origin - player.shown_position())
			for side in [1, 2]:
				var stay: PackedVector3Array = view.cable.mesh.surface_get_arrays(side)[Mesh.ARRAY_VERTEX]
				var angle := -LineView.BRIDLE_ANGLE if side == 1 else LineView.BRIDLE_ANGLE
				var mount: Vector3 = player.shown_position() + bank * offset.rotated(Vector3.UP, angle)
				error = maxf(error, mount.distance_to((stay[0] + stay[1]) * 0.5))
				error = maxf(error, joint.distance_to((stay[-1] + stay[-2]) * 0.5))
		_t.check("%d Hz banked stays meet the moving cable at the swage" % rate, error < 0.001, "error %.5f m" % error)
		var full_reach := swage.global_position.distance_to(view.cable_origin)
		kit.hooked = false
		player.events.line_state_changed.emit("let_go", null, kit.anchor, "")
		for frame in rate / 30:
			view.step(1.0 / rate)
		var retracting := swage.global_position.distance_to(view.cable_origin)
		_t.check("%d Hz sling pays out and folds on release" % rate, swage.visible and first_reach < 0.5
			and full_reach > 2.6 and retracting > 1.6 and retracting < 2.0)
		for frame in rate / 5:
			view.step(1.0 / rate)
		_t.check("%d Hz empty fairlead stows the sling" % rate, not swage.visible and not view.cable.visible)
	kit.hooked = true
	view.step(FRAME)
	player.position.x += 0.1
	view.step(FRAME)
	var saved := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	view.step(FRAME)
	MotionPrefs.reduced_motion = saved
	_t.check("reduced motion clears sway but keeps the sling", swage.visible and view.cable_solver.sway_offset == Vector3.ZERO
		and swage.global_position.distance_to(view.cable_origin) > 2.6)
	kit.hooked = false
	kit.winching = false
	player.position = rest
	player.remove_meta("carrier_bank")
	view.step(FRAME)


func _latch(view, player, camera) -> void:
	var kit = player.kit
	kit.hooked = true
	kit.on_body = true
	kit.line_state = Augments.LINE_LATCHED
	kit.anchor = Vector3(4.0, 0.0, 0.0)
	var seen_barb := true
	var seen_collar := true
	var radii: Array[float] = []
	var scales: Array[float] = []
	for i in 40:
		player.position.x = -4.0 + float(i) * 0.15
		view.step(FRAME)
		seen_barb = seen_barb and view.barb != null and view.barb.visible
		seen_collar = seen_collar and view.collar != null and view.collar.visible
		radii.append(view.collar_radius)
		scales.append(view.collar_scale)
	_t.check("HL-2 barb and collar stand", seen_barb and seen_collar, "both present on all 40 ticks of a body latch")
	_t.check("HL-2 collar tightens", radii[-1] < radii[0], "radius %.2f m at the bite, %.2f m with the gap closed" % [radii[0], radii[-1]])
	_t.check("HL-2 collar steady", scales.min() == scales.max(), "scale %.3f to %.3f over 40 ticks" % [scales.min(), scales.max()])
	_t.eq("HL-2 row motions", [EventKinds.line_row("latched_body")["motion"], EventKinds.line_row("locked")["motion"]], ["steady", "pulse"])
	var barb = view.barb
	var collar = view.collar
	kit.hooked = false
	kit.on_body = false
	view.step(FRAME)
	_t.check("HL-2 freed within one tick", view.barb == null and view.collar == null and not is_instance_valid(barb) and not is_instance_valid(collar),
		"barb and collar freed on the first step after the line ended")
	kit.hooked = true
	kit.anchor = Vector3(4.0, 0.0, 0.0)
	player.position = Vector3(-4.0, 0.0, 0.0)
	view.step(FRAME)
	_t.check("anchor ring on a world latch", view.post_ring.visible and view.barb == null, "ring up, no barb")
	var ring: AABB = view.post_ring.mesh.get_aabb()
	_t.check("side-on socket stays round and centred", ring.size.x > ring.size.y * 0.95 and ring.size.y > 2.0
		and ring.get_center().distance_to(kit.anchor) < 0.001)
	kit.hooked = false
	view.step(FRAME)
	_t.check("anchor ring gone", not view.post_ring.visible, "ring down with the line")


func _lock(view, player) -> void:
	player.kit.aim = {"state": Augments.AIM_REACH, "point": Vector3(4.0, 0.0, 0.0), "normal": Vector3.UP}
	player.events.line_state_changed.emit("locked", null, Vector3(4.0, 0.0, 0.0), "")
	view.step(FRAME)
	_t.check("a bare wall wears its ring, not the cage", not view.brackets.visible, "no cage on a plain surface")
	player.kit.aim["state"] = Augments.AIM_BODY
	view.step(FRAME)
	_t.check("nor does a machine", not view.brackets.visible, "no cage round a ringed machine")
	player.kit.aim["state"] = Augments.AIM_REACH
	player.events.line_state_changed.emit("searching", null, Vector3.ZERO, "")
	view.step(FRAME)
	player.kit.aim["socket"] = Vector3(4.0, 0.0, 0.0)
	player.events.line_state_changed.emit("locked", null, Vector3(4.0, 0.0, 0.0), "")
	var scales: Array[float] = []
	for i in 60:
		view.step(FRAME)
		if i >= 10:
			scales.append(view.lock_scale)
	_t.check("HL-2 brackets pulse", view.brackets.visible and scales.max() - scales.min() > 0.1,
		"scale %.3f to %.3f over a second after closing" % [scales.min(), scales.max()])
	player.events.line_state_changed.emit("searching", null, Vector3.ZERO, "")
	view.step(FRAME)
	_t.check("brackets gone with the lock", not view.brackets.visible, "hidden once searching")


func _lock_at_rim(view, player, camera: Camera3D) -> void:
	var at := camera.global_position
	var previous: Dictionary = player.kit.aim
	var ball: Vector3 = player.shown_position()
	camera.global_position = ball + Vector3.BACK * 7.0
	var socket := ball + Vector3.UP * 1.9 + Vector3.FORWARD * 1.0
	player.kit.aim = {"state": Augments.AIM_REACH, "point": socket, "socket": socket, "normal": Vector3.UP}
	player.events.line_state_changed.emit("locked", null, socket, "")
	view.step(FRAME)
	var bounds: AABB = view.brackets.mesh.get_aabb()
	var bottom := camera.unproject_position(bounds.position)
	var centre := camera.unproject_position(ball)
	var radius := centre.distance_to(camera.unproject_position(ball + Vector3.UP * Tuning.RADIUS))
	_t.check("the closing corners clear the rolling rim and stay on the socket",
		bounds.get_center().is_equal_approx(socket) and centre.y - bottom.y > 1.25 * radius)
	player.kit.aim.socket = ball + Vector3(-0.85, 1.17, -1.0)
	view.step(FRAME)
	var corners: PackedColorArray = view.brackets.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var bright := 0
	var faded := 0
	for colour in corners:
		bright += int(colour.a > 0.92)
		faded += int(colour.a < 0.08)
	_t.check("the crossing corner softens and the outer corners still mark the lock", faded >= 12 and bright >= 12)
	player.kit.aim.socket = ball + Vector3.FORWARD * 2.0
	view.step(FRAME)
	var direct: AABB = view.brackets.mesh.get_aabb()
	corners = view.brackets.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_t.check("a direct lock retains a visible corner on the true target", direct.get_center().is_equal_approx(player.kit.aim.socket)
		and direct.size.x > 0.40 and direct.size.y > 0.40 and corners[0].a > 0.99)
	player.events.line_state_changed.emit("searching", null, Vector3.ZERO, "")
	player.kit.aim = previous
	camera.global_position = at


func _transients(view, player) -> void:
	player.events.line_state_changed.emit("dry_fire", null, player.global_position, "")
	var visible_at := -1.0
	var gone_at := -1.0
	var clock := 0.0
	for i in 30:
		view.step(FRAME)
		clock += FRAME
		if view.cable.visible and visible_at < 0.0:
			visible_at = clock
		if visible_at >= 0.0 and not view.cable.visible and gone_at < 0.0:
			gone_at = clock
	_t.check("HL-5 dry fire gone in 0.35 s", visible_at > 0.0 and gone_at > 0.0 and gone_at <= 0.35,
		"a slack line appeared at %.3f s and was gone at %.3f s" % [visible_at, gone_at])
	player.events.line_state_changed.emit("dry_fire", null, player.global_position, "")
	view.throw_to(player.shown_position() + Vector3.FORWARD * 40.0, 0.36)
	var farthest := 0.0
	var full_at := 0.0
	clock = 0.0
	while clock < 1.0:
		view.step(FRAME)
		clock += FRAME
		if view.cable.visible:
			gone_at = clock
			var out: float = view.cable_tip.distance_to(player.shown_position())
			full_at = clock if out > farthest + 0.01 else full_at
			farthest = maxf(farthest, out)
	_t.check("a throw at something out of reach flies there and drops", absf(farthest - 40.0) < 1.5 and absf(full_at - 0.36) < 0.03
		and gone_at > 0.5 and gone_at < 0.8, "%.1f m at %.2f s, gone at %.2f s" % [farthest, full_at, gone_at])
	player.events.line_state_changed.emit("dry_fire", null, player.global_position, "")
	for i in 30:
		view.step(FRAME)
	_t.check("the next empty throw is the short one again", not view.cable.visible)
	player.kit.empty_way = Vector3.RIGHT
	player.kit.empty_reach = 20.0
	var there: Vector3 = player.shown_position() + Vector3.FORWARD * 40.0
	for case in [[true, false], [false, false], [true, true], [false, true]]:
		var sent: bool = case[0]
		# Pressed again while a throw of the other kind is still out.
		if case[1]:
			player.kit.empty_age = 0.0
			if not sent:
				view.throw_to(there, 0.36)
			while player.kit.empty_age < 0.1:
				view.step(FRAME)
				player.kit.empty_age += FRAME
		player.kit.empty_age = 0.0
		if sent:
			view.throw_to(there, 0.36)
		var end := Vector3.ZERO
		while player.kit.empty_age < FeelTuning.live().empty_throw_s:
			view.step(FRAME)
			player.kit.empty_age += FRAME
			var out: Vector3 = view.cable_tip - player.shown_position()
			end = out if out.length() > end.length() else end
		player.kit.empty_age = FeelTuning.live().empty_throw_s - 0.0001
		view.step(FRAME)
		var home: float = view.cable_tip.distance_to(player.shown_position())
		player.kit.empty_age = -1.0
		view.step(FRAME)
		var way := Vector3.FORWARD * 40.0 if sent else Vector3.RIGHT * 20.0
		_t.check("a hook that is out flies where it is sent and comes home, the next one where it was thrown",
			end.distance_to(way) < 2.5 and home < 1.5 and not view.cable.visible, "sent %s, one still out %s: out to %s, home to %.1f m" % [sent, case[1], end, home])
	player.events.line_state_changed.emit("broke", null, Vector3(4.0, 0.0, 0.0), "out_of_reach")
	view.step(FRAME)
	var pieces: int = view.cable.mesh.get_surface_count()
	var rust: Color = view._cable_material.albedo_color
	for i in 24:
		view.step(FRAME)
	_t.check("broke: two pieces in rust, then gone", pieces == 2 and is_equal_approx(rust.r, EventKinds.line_color("broke").r) and not view.cable.visible,
		"%d pieces, red %.2f (rust %.2f), cable hidden after the beat" % [pieces, rust.r, EventKinds.line_color("broke").r])
	player.events.line_state_changed.emit("let_go", null, Vector3(4.0, 0.0, 0.0), "")
	view.step(FRAME)
	var shown: bool = view.cable.visible
	for i in 12:
		view.step(FRAME)
	_t.check("let go retracts in 0.15 s", shown and not view.cable.visible, "cable shown on the let-go, gone 0.2 s later")


func _reticle(player) -> void:
	var reticle := AimReticle.new()
	root.add_child(reticle)
	reticle.setup(player, null)
	player.kit.rewind_left = 0.4
	var fill: float = reticle.harpoon_readiness()
	_t.near("HL-5 harpoon ring fill", fill, 1.0 - 0.4 / player.tuning.f("harpoon_rewind"))
	player.kit.rewind_left = 0.0
	_t.near("HL-5 a refund fills at once", reticle.harpoon_readiness(), 1.0)
	_t.check("HL-5 own variable", reticle.gauge == 0.0 and reticle.get("harpoon_fill") != null and AimReticle.HARPOON_RING != AimReticle.GAUGE_RING,
		"gauge untouched at %.1f; harpoon ring radius %.0f against the special's %.0f" % [reticle.gauge, AimReticle.HARPOON_RING, AimReticle.GAUGE_RING])
	player.events.line_state_changed.emit("dry_fire", null, Vector3.ZERO, "")
	var widest := 0.0
	for i in 15:
		reticle.step(FRAME)
		widest = maxf(widest, reticle.shake_offset().length())
	for i in 5:
		reticle.step(FRAME)
	_t.check("dry fire shakes 3 px", widest > 1.0 and widest <= 3.0 + 0.001 and reticle.shake_offset() == Vector2.ZERO,
		"widest offset %.2f px, still after 0.33 s" % widest)
	reticle.free()


func _colours() -> void:
	for path in SOURCES + ["res://src/ui/aim_reticle.gd"]:
		var text := FileAccess.get_file_as_string(path)
		var literal := RegEx.create_from_string("Color\\(\\s*[0-9.]+\\s*,|Color\\(\"|Color\\(0x")
		var offenders := 0
		for line in text.split("\n"):
			if literal.search(line) != null and line.find(BLACK_BACKING) < 0:
				offenders += 1
		_t.check("HL-3 no colour literal in " + path.get_file(), offenders == 0 and text.find("Palette.") < 0 and text.find("Palette\"") < 0,
			"%d colour literals, no Palette reads" % offenders)
	_t.check("HL-3 searching is a neutral cross", AimStyle.of({"state": Augments.AIM_NONE})["color"] == EventKinds.line_color("searching")
		and AimStyle.of({"state": Augments.AIM_NONE})["shape"] == "cross", "cross in the searching row's colour")
	_t.check("HL-3 locked colour", AimStyle.of({"state": Augments.AIM_BODY})["color"] == EventKinds.line_color("locked"), "the dot in the locked row's colour")
