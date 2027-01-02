extends SceneTree
# guards: src/world/lens_watch.gd _process
# guards: src/presentation/ground_traces.gd
# guards: src/presentation/weapon_eject_fx.gd spawn_for_shot _step_pool
# guards: src/combat/near_lens.gd step
# guards: src/presentation/hero_assets.gd _heft_layers _forget_layers
# guards: src/presentation/world_fx/world_fx_anchor.gd _rest_or_wake
# smoke: fixed-fps=60
# What sleeps until something changes gives the same answers as what looks in every picture.
# PLANT --plant-ball-unheard -> [a watch that sleeps answers like one that looks at every row]
# PLANT --plant-line-oversleeps -> [far lines stand as if they were asked in every picture]
# PLANT --plant-shot-unheard -> [a shot wakes what it throws out]
# PLANT --plant-one-too-many -> [never more than the pool holds, and all of it is drawn]
# PLANT --plant-awake-for-nothing -> [with nothing in the air it sleeps]
# PLANT --plant-place-unheard -> [a place sounds again when the lens comes back]
# PLANT --plant-far-awake -> [a far place sleeps]
# PLANT --plant-not-big -> [a Warden off the line goes when its arm fills the middle of the picture]
# PLANT --plant-old-layers -> [a layer that came is seen]

const T := preload("res://tests/support/t.gd")
const LensWatch := preload("res://src/world/lens_watch.gd")
const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const WeaponEjectFx := preload("res://src/presentation/weapon_eject_fx.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")

const PICTURES := 590
const SEED := 11
const TILT := Vector3(0.3, 1.0, 0.1)

var _t := T.new("picture_asks_less_test")
var _lens := Camera3D.new()
var _rng := RandomNumberGenerator.new()


# Something that changes its look near the lens, and what it should have heard by now.
class Member extends Node:
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var reach := 0.0
	var hides := false
	var near := false
	var due := false

	func near_lens(now: bool) -> void:
		near = now

	# The watch's own rule, asked afresh.
	func ask(eye: Vector3, to_ball: float) -> void:
		var off := eye.distance_to(Geometry3D.get_closest_point_to_segment(eye, a, b))
		due = off < reach + (to_ball if hides else 0.0) + (LensWatch.SLACK_M if due else 0.0)


# A machine that stands far off and holds one long arm before the lens.
class Armed extends Enemy:
	var arm := MeshInstance3D.new()

	func _ready() -> void:
		set_physics_process(false)
		set_process(false)
		radius = 2.8
		half_height = 2.0
		var box := BoxMesh.new()
		box.size = Vector3(12.0, 0.7, 6.7)
		arm.mesh = box
		add_child(arm)

	func whole_body() -> Array[GeometryInstance3D]:
		return [arm]

	func drawn_parts() -> Array[GeometryInstance3D]:
		return [arm]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rng.seed = SEED
	root.add_child(_lens)
	_lens.make_current()
	await _watch()
	await _far_lines()
	await _thrown_out()
	await _far_place()
	_layers()
	_long_arm()
	_lens.free()
	quit(_t.verdict())


func _spot(wide: float, high: float) -> Vector3:
	return Vector3(_rng.randf_range(-wide, wide), _rng.randf_range(0.0, high), _rng.randf_range(-wide, wide))


# Mostly it creeps, at times it stands, and now and then it is somewhere else.
func _walk(from: Vector3, wide: float, high: float) -> Vector3:
	var luck := _rng.randf()
	if luck < 0.01:
		return _spot(wide, high)
	if luck < 0.2:
		return from
	var to := from + _spot(1.0, 1.0) - Vector3.UP * 0.5
	return to.clamp(Vector3(-wide, 0.0, -wide), Vector3(wide, high, wide))


func _member() -> Member:
	var member := Member.new()
	member.a = _spot(60.0, 10.0)
	member.b = member.a + _spot(15.0, 5.0)
	member.reach = _rng.randf_range(2.0, 15.0)
	member.hides = _rng.randf() < 0.5
	root.add_child(member)
	LensWatch.join(member, member.a, member.b, member.reach, member.hides)
	return member


func _watch() -> void:
	LensWatch.reset_for_tests()
	var members: Array[Member] = []
	for i in 80:
		members.append(_member())
	await process_frame
	var watch: Node = (LensWatch as GDScript).get(&"_the_one")
	var eye := Vector3.ZERO
	var ball := Vector3(0.0, 1.0, 9.0)
	var wrong := 0
	var turns := 0
	for i in PICTURES:
		eye = _walk(eye, 60.0, 15.0)
		ball = _walk(ball, 60.0, 15.0) if _rng.randf() < 0.9 else eye + _spot(9.0, 3.0)
		var there := i % 150 > 15
		_lens.position = eye
		LensWatch.set_ball(ball if there else Vector3.INF)
		if i % 60 == 59:
			members.append(_member())
			var gone: Member = members.pop_front()
			LensWatch.leave(gone)
			gone.free()
		var to_ball := eye.distance_to(ball) if there else 0.0
		if T.plant_active("--plant-ball-unheard"):
			watch.set(&"_to_ball", to_ball)
		await process_frame
		for member in members:
			var was := member.due
			member.ask(eye, to_ball)
			turns += int(was != member.due)
			wrong += int(member.near != member.due)
		if wrong > 0:
			break
	var _r1: bool = _t.check("a watch that sleeps answers like one that looks at every row", wrong == 0 and turns > 200, "%d wrong, %d turns" % [wrong, turns])
	for member in members:
		LensWatch.leave(member)
		member.free()
	LensWatch.reset_for_tests()


func _far_lines() -> void:
	_rng.seed = SEED
	_lens.position = Vector3.ZERO
	var lines := GroundTraces.FarLines.new()
	var fresh := GroundTraces.FarLines.new()
	root.add_child(lines)
	root.add_child(fresh)
	fresh.set_process(false)
	var wrong := 0
	var seen := 0
	var hidden := 0
	for i in PICTURES:
		# The last of them comes while the lens is on its way.
		if i < 5 or i == PICTURES >> 1:
			var near := Decal.new()
			near.size = Vector3(GroundTraces.WIDE_M, 2.0, 4.0)
			near.position = _spot(12.0, 2.0)
			for each: GroundTraces.FarLines in [lines, fresh]:
				each.add(near, "run", Vector3.RIGHT)
			near.free()
		_lens.position = _walk(_lens.position, 35.0, 10.0)
		lines.visible = i % 150 > 15
		if T.plant_active("--plant-line-oversleeps"):
			var still: float = lines.get(&"_still_m")
			lines.set(&"_still_m", still + 3.0)
		await process_frame
		if not lines.visible:
			continue
		fresh.show_from(_lens.position)
		for k in fresh.get_child_count():
			var line: Decal = lines.get_child(k)
			var due: Decal = fresh.get_child(k)
			seen += int(due.visible)
			hidden += int(not due.visible)
			wrong += int(line.visible != due.visible or (due.visible and (line.modulate.a != due.modulate.a or line.size != due.size)))
		if wrong > 0:
			break
	var _r2: bool = _t.check("far lines stand as if they were asked in every picture", wrong == 0 and seen > 100 and hidden > 100,
		"%d wrong, %d shown, %d not" % [wrong, seen, hidden])
	lines.free()
	fresh.free()


func _thrown_out() -> void:
	var calm := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = false
	var fx := WeaponEjectFx.new()
	root.add_child(fx)
	fx.setup(null)
	await process_frame
	var slept := not fx.is_processing()
	var woke := true
	var most := 0
	var drawn := true
	for pool: String in [WeaponFeelProfile.EJECT_HARDWARE, WeaponFeelProfile.EJECT_FLAT_CARD]:
		var profile := WeaponFeelProfile.new()
		profile.eject_pool = pool
		profile.eject_count = 8
		for shot in 12:
			fx.spawn_for_shot(profile, Vector3.ZERO, Vector3.FORWARD)
			if T.plant_active("--plant-shot-unheard"):
				fx.set_process(false)
			if T.plant_active("--plant-one-too-many"):
				var items: Array[Dictionary] = fx.get(&"_hw_items")
				items.append(items[0].duplicate() if not items.is_empty() else {})
			woke = woke and fx.is_processing()
			most = maxi(most, fx.live_count())
			await process_frame
			drawn = drawn and _drawn(fx) == fx.live_count()
	var _r3: bool = _t.check("a shot wakes what it throws out", woke)
	var _r4: bool = _t.check("never more than the pool holds, and all of it is drawn", most > WeaponEjectFx.POOL_HW and most <= WeaponEjectFx.POOL_TOTAL and drawn,
		"%d at most, of %d" % [most, WeaponEjectFx.POOL_TOTAL])
	for i in 120:
		await process_frame
		drawn = drawn and _drawn(fx) == fx.live_count()
	if T.plant_active("--plant-awake-for-nothing"):
		fx.set_process(true)
	var _r5: bool = _t.check("with nothing in the air it sleeps", slept and drawn and not fx.is_processing() and fx.live_count() == 0 and _drawn(fx) == 0)
	fx.free()
	MotionPrefs.reduced_motion = calm


static func _drawn(fx: Node3D) -> int:
	return fx.get_children().reduce(func(sum: int, view: MultiMeshInstance3D) -> int: return sum + view.multimesh.visible_instance_count, 0)


func _far_place() -> void:
	var fx := WorldFx.new()
	root.add_child(fx)
	var place := Anchor.make("still_lake")
	root.add_child(place)
	var voice: AudioStreamPlayer3D = place.get(&"sound")
	var near := Vector3(0.0, 0.0, 4.0)
	var far := Vector3(0.0, 0.0, 400.0)
	var sounds: Array[bool] = []
	var awake: Array[bool] = []
	for at: Vector3 in [far, near, far, near]:
		_lens.position = at
		fx.prepare_view()
		if T.plant_active("--plant-place-unheard"):
			place.set_process(false)
			voice.stop()
		if T.plant_active("--plant-far-awake"):
			place.set_process(true)
		for i in 3:
			await process_frame
		awake.append(place.is_processing())
		sounds.append(voice.playing)
	var _r6: bool = _t.check("a far place sleeps", not awake[0] and not awake[2] and not sounds[2], "%s" % [awake])
	var _r7: bool = _t.check("a place sounds again when the lens comes back", awake[1] and awake[3] and sounds[1] and sounds[3], "%s" % [sounds])
	place.free()
	fx.free()


static func _part(label: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = BoxMesh.new()
	return part


# Which layers the bank takes the shell to wear.
func _worn(pod: Node3D) -> String:
	var _bank := HeroAssets.update_carrier_bank(pod, TILT.normalized(), 0.1)
	if T.plant_active("--plant-old-layers"):
		for heard: Dictionary in pod.child_order_changed.get_connections():
			pod.child_order_changed.disconnect(heard["callable"])
	return pod.get_meta("bank_hull")["key"]


func _layers() -> void:
	var pod := Node3D.new()
	root.add_child(pod)
	var ring := _part("WeaponRing")
	pod.add_child(ring)
	var first := _part("HeftC2")
	pod.add_child(first)
	var _r8: bool = _t.eq("one layer is seen", _worn(pod), "1")
	var second := _part("HeftC3")
	second.visible = false
	pod.add_child(second)
	var _r9: bool = _t.eq("a layer that came is seen", _worn(pod), "10")
	second.visible = true
	var _r10: bool = _t.eq("and that it shows", _worn(pod), "11")
	ring.add_child(_part("HeftC3"))
	var _r11: bool = _t.eq("so is one on the ring", _worn(pod), "111")
	pod.remove_child(second)
	second.free()
	var _r12: bool = _t.eq("one that went is not", _worn(pod), "11")
	pod.remove_child(first)
	var other := _part("HeftC4")
	other.visible = false
	pod.add_child(other)
	var _r13: bool = _t.eq("one that took the place of another is seen", _worn(pod), "01")
	first.free()
	root.remove_child(pod)
	root.add_child(pod)
	pod.add_child(_part("HeftC5"))
	var _r14: bool = _t.eq("one that came after the shell moved is seen", _worn(pod), "011")
	pod.free()


# The line from the lens to the ball passes it by, the middle of the picture does not.
func _long_arm() -> void:
	var body := Armed.new()
	body.kind = "chaser" if T.plant_active("--plant-not-big") else "warden"
	root.add_child(body)
	body.global_position = Vector3(11.0, 3.0, -2.0)
	body.arm.global_position = Vector3(5.0, 3.65, 3.35)
	_lens.look_at_from_position(Vector3(0.0, 3.0, 7.0), Vector3(0.0, 5.0, 0.0))
	var near := NearLens.new()
	near.step([body], _lens, Vector3.UP, 1.0)
	var _r15: bool = _t.check("a Warden off the line goes when its arm fills the middle of the picture", near.gone(body), str(near.kept(body)))
	near.clear()
	body.free()
