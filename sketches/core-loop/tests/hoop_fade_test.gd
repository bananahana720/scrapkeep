# smoke: fixed-fps=60
# guards: src/world/contraptions.gd step _drop_ball begin
extends SceneTree

# Checks HoopFade's lazy child DepthPre lifecycle:
#   - resting/whole hoop has zero _DepthPre nodes and keeps original opaque materials
#   - fading creates exactly one _DepthPre beside each view with identical global transform
#   - hiding the ring while fading hides the _DepthPre copy in tree
#   - returning whole frees every _DepthPre copy and restores the original materials
#   - a hoop whose copy has left the world before it gets its own paint back without an error
#   - planted fault: a detached _DepthPre left visible on a hidden ring is caught red
#   - a mast fades as one piece in its own paint: at the lens, and where it stands before the ball
#   - a hoop that starts to thin looks as it did a moment ago, live and dead, in sun and in shade, and the ball's glass
#     behind it stays whole. From there it thins from picture to picture, also at a ride's speed. Drawn, this is measured on the picture; headless, on the paints.
#   - of two parks' machines in the tree, neither one that was never stepped nor one that was left after its steps makes a thing
#     before the ball of the park in play whole
# PLANT --plant-unlit -> [metal, live: a hoop that starts to thin keeps its paint, part 0], [ash, dead: a hoop that starts to thin keeps its paint, part 1]
# PLANT --plant-no-shade -> [metal: a hoop that is gone at the lens still has its shadow], [ash: a hoop that is gone at the lens still has its shadow]
# PLANT --plant-uneven -> [metal: it thins evenly before a bright sky], [ash: it thins evenly before a bright sky]
# PLANT --plant-dead-lives -> [metal, dead: a dead hoop is as dark while it thins], [ash, dead: a dead hoop is as dark while it thins]
# PLANT --plant-at-once -> [a ball flies through: it thins from picture to picture]
# PLANT --plant-no-calm -> [a ball flies through: it does not flicker]
# PLANT --plant-depth-first -> [a mast before the ball thins as one piece: the ball's glass comes first, then its depth, then its colour]
# PLANT --plant-post-left-out -> [a mast before the ball thins as one piece]
# PLANT --plant-other-wipes -> [the park with the ball first: the mast stays thin], [the park with the ball last: the mast stays thin]

const T := preload("res://tests/support/t.gd")
const EvenFade := preload("res://src/core/even_fade.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const MAST_MODEL := "res://assets/models/grapple/zip_anchor_mast.glb"
const IRON := "res://assets/materials/highdraft/iron_mast.tres"
const IRON_THIN := preload("res://assets/materials/highdraft/iron_mast_fade.gdshader")
const AppShell := preload("res://src/core/app_shell.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ASH := "res://assets/materials/highdraft/ash_hoop.tres"
const TICKS := 90.0
const RINGS_R := 5.5
# So many times brighter than white is the sky round the sun.
const SKY := 3.0
# From here a hoop of that size has just begun to thin.
const JUST_THINS := Vector3(RINGS_R, 0.5, 4.05)
const ZIP_RING_MODEL := "res://assets/models/grapple/zip_shackle_ring.glb"

var _t := T.new("hoop_fade_test")


# Planted: takes the ball's place away after the parks have had their say.
class Wiper:
	extends Node

	func _process(_delta: float) -> void:
		HoopFade.set_ball(Vector3.ZERO, 0.0)


func _initialize() -> void:
	_run.call_deferred()


static func _depth_copies(ring: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n in ring.find_children("*_DepthPre", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out


static func _check_fading_state(ring: Node3D, view: MeshInstance3D) -> bool:
	var copies := _depth_copies(ring)
	return copies.size() == 1 and copies[0].get_parent() == view.get_parent() \
		and copies[0].global_transform.is_equal_approx(view.global_transform)


static func _check_hidden_state(copies: Array[MeshInstance3D]) -> bool:
	return copies.all(func(dp: MeshInstance3D) -> bool: return not dp.is_visible_in_tree())


func _run() -> void:
	HoopFade.reset_for_tests()
	var holder := Node3D.new()
	root.add_child(holder)
	var cam := Camera3D.new()
	cam.current = true
	holder.add_child(cam)
	cam.look_at_from_position(Vector3(4.9, 0.5, 2.9), Vector3(5.1, 0.2, -3.5), Vector3.UP)

	var ring := (load(ZIP_RING_MODEL) as PackedScene).instantiate() as Node3D
	ring.position = Vector3(0.0, 0.0, 0.0)
	ring.scale = Vector3.ONE * (5.5 / 3.9)
	holder.add_child(ring)
	var view := ring.find_child("ShackleRing", true, false) as MeshInstance3D
	var orig_0 := view.get_active_material(0)
	var orig_1 := view.get_active_material(1)
	HoopFade.attach(ring, 5.5)

	# 1. Resting/whole: no DepthPre nodes, original opaque materials intact.
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	cam.look_at_from_position(Vector3(0.0, 2.0, 24.0), Vector3.ZERO, Vector3.UP)
	await process_frame
	_t.eq("resting hoop has zero _DepthPre copies", _depth_copies(ring).size(), 0)
	_t.check("resting hoop keeps original opaque materials",
		view.get_active_material(0) == orig_0 and view.get_active_material(1) == orig_1)

	# 2. Fading: one _DepthPre beside view with identical global_transform.
	cam.look_at_from_position(Vector3(4.9, 0.5, 2.9), Vector3(5.1, 0.2, -3.5), Vector3.UP)
	HoopFade.set_ball(Vector3(5.1, 0.2, -3.5), 1.0)
	await process_frame
	var copies := _depth_copies(ring)
	_t.check("fading hoop spawns one _DepthPre beside view with matching global_transform",
		_check_fading_state(ring, view), "copies=%d" % copies.size())
	_t.check("fading hoop swaps surfaces off original opaque materials",
		view.get_active_material(0) != orig_0 and view.get_active_material(1) != orig_1)

	# 3. Ring hidden while fading: DepthPre is not visible in tree.
	ring.visible = false
	await process_frame
	_t.check("hiding a fading ring hides its _DepthPre in tree", _check_hidden_state(copies))
	ring.visible = true

	# Planted fault: detaching _DepthPre to holder leaves it visible even when ring is hidden.
	var rogue := MeshInstance3D.new()
	holder.add_child(rogue)
	ring.visible = false
	_t.check("planted: a detached _DepthPre stays visible when ring hides", not _check_hidden_state([rogue]))
	ring.visible = true
	rogue.queue_free()

	# 4. Whole again: DepthPre freed, original materials restored.
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	cam.look_at_from_position(Vector3(0.0, 2.0, 24.0), Vector3.ZERO, Vector3.UP)
	await process_frame
	await process_frame
	_t.eq("whole hoop frees all _DepthPre copies", _depth_copies(ring).size(), 0)
	_t.check("whole hoop restores original opaque materials",
		view.get_active_material(0) == orig_0 and view.get_active_material(1) == orig_1)

	# The ball touches the rim from the front and lies half behind it. Farther before it, it hides behind nothing.
	for row: Array in [["a rim that the ball touches from the front is thin", 0.6, 0.0, 0.6], ["a rim well behind the ball is whole", 4.0, 1.0, 1.0]]:
		cam.look_at_from_position(Vector3(5.5, 1.0, 12.0), Vector3(5.5, 0.0, row[1]), Vector3.UP)
		HoopFade.set_ball(Vector3(5.5, 0.0, row[1]), 0.9)
		ring.get_node("HoopFade").near_lens(true)
		_t.check(row[0], _seen(view) >= row[2] and _seen(view) <= row[3], "%.2f seen" % _seen(view))

	# As a park goes, a copy can leave the world before the hoop is whole again.
	await process_frame
	cam.look_at_from_position(Vector3(4.9, 0.5, 2.9), Vector3(5.1, 0.2, -3.5), Vector3.UP)
	HoopFade.set_ball(Vector3(5.1, 0.2, -3.5), 1.0)
	var fade: HoopFade = ring.get_node("HoopFade")
	fade.near_lens(true)
	copies = _depth_copies(ring)
	_expect("the hoop is thin before one of its copies goes", copies.size() == 1 and view.get_active_material(0) != orig_0)
	(copies[0] as Node).free()
	fade.near_lens(false)
	_expect("a hoop whose copy has gone wears its own paint again", view.get_active_material(0) == orig_0)

	ring.free()
	await _check_mast(holder, cam)
	await _check_ride(holder, cam)
	await _check_two_parks(holder, cam)
	for paint: String in ["", ASH]:
		await _check_paint(holder, cam, paint)

	holder.queue_free()
	await process_frame
	HoopFade.reset_for_tests()
	quit(_t.verdict())


func _expect(label: String, ok: bool) -> void:
	var _passed := _t.check(label, ok)


# The ball goes through the lower rim's hoop and past a mast as fast as a ride, the lens behind and above it.
func _check_ride(holder: Node3D, cam: Camera3D) -> void:
	var ring := _ring_of(holder, ASH)
	HoopFade.attach(ring, RINGS_R)
	var mast := (load(MAST_MODEL) as PackedScene).instantiate() as Node3D
	mast.scale = Vector3(1.5, 2.0, 1.5)
	mast.position = Vector3(0.0, -10.0, -60.0)
	holder.add_child(mast)
	HoopFade.attach_post(mast, 1.2, 10.0)
	var a_picture := root.get_process_delta_time()
	for row: Array in [["a ball flies through", ring, -5.5, 0.0], ["a ball flies past a mast", mast, 2.0, -60.0]]:
		var view := (row[1] as Node3D).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var last := 1.0
		var step := 0.0
		var behind := 1.0
		var way := 0.0
		var turns := 0
		var k := 0
		while true:
			# The ball is known by the tick, the lens moves by the picture.
			var ball := Vector3(0.0, row[2], row[3] + 30.0 - 48.0 * floorf(a_picture * k * TICKS) / TICKS)
			var lens := Vector3(0.0, row[2] + 3.0, row[3] + 38.0 - 48.0 * a_picture * k)
			if ball.z < row[3] - 30.0:
				break
			HoopFade.set_ball(ball, 0.9)
			if T.plant_active("--plant-no-calm"):
				ring.get_node("HoopFade").set(&"_calm_s", 9.0)
			cam.look_at_from_position(lens, ball, Vector3.UP)
			await process_frame
			var seen := _seen(view)
			if T.plant_active("--plant-at-once"):
				seen = roundf(seen)
			if k > 1:
				step = maxf(step, absf(EvenFade.gone(seen) - EvenFade.gone(last)))
				if not is_equal_approx(seen, last) and signf(seen - last) != way:
					way = signf(seen - last)
					turns += 1
			last = seen
			if ball.z < row[3] - 2.0 and ball.z > row[3] - 4.0:
				behind = minf(behind, seen)
			k += 1
		# One even step, and what is gone unseen before it changes its paint.
		_t.check("%s: it thins from picture to picture" % row[0], step <= 1.01 * (a_picture / HoopFade.FADE_S + EvenFade.gone(HoopFade.ENTER_FADE)), "at most %.2f in one" % step)
		_t.check("%s: it does not flicker" % row[0], turns == 2, "%d turns" % turns)
		_t.check("%s: it is thin when the ball is behind it" % row[0], behind < 0.4, "%.2f seen" % behind)
	ring.free()
	mast.free()


func _ask(what: String, ok: bool, detail := "") -> void:
	var _ok := _t.check(what, ok, detail)


# Another park stands ready, or was left, while this one is played: only the one in play is stepped.
func _check_two_parks(holder: Node3D, cam: Camera3D) -> void:
	var map := ParkMap.new("res://src/world/park/park_pit.json")
	map.contraptions = []
	var mast := (load(MAST_MODEL) as PackedScene).instantiate() as Node3D
	mast.position = Vector3(0.0, -4.0, 0.0)
	holder.add_child(mast)
	HoopFade.attach_post(mast, 1.2, 10.0)
	var view := mast.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var ball := Vector3(0.0, 1.0, -6.0)
	cam.look_at_from_position(Vector3(0.0, 1.0, 12.0), ball, Vector3.UP)
	for first: bool in [true, false]:
		var order := "the park with the ball %s" % ("first" if first else "last")
		var played := _park_of(holder, map)
		var ready := _park_of(holder, map)
		if not first:
			holder.move_child(ready, played.get_index())
		var wiper: Wiper = null
		if T.plant_active("--plant-other-wipes"):
			wiper = Wiper.new()
			holder.add_child(wiper)
		var most := await _most_seen(view, 20, 30, played, ball)
		_ask("%s: the mast stays thin" % order, most < 0.4, "at most %.2f seen" % most)
		# Another park comes to stand ready, and goes again.
		var fresh := _park_of(holder, map)
		most = await _most_seen(view, 0, 20, played, ball)
		fresh.free()
		most = maxf(most, await _most_seen(view, 0, 20, played, ball))
		_ask("%s: a park that comes and goes leaves the mast thin" % order, most < 0.4, "at most %.2f seen" % most)
		var _facts := played.step(1.0 / 60.0, Vector3.INF, Vector3.ZERO, null, false)
		await _most_seen(view, 0, 40)
		_ask("%s: the ball is lost, the mast is whole" % order, _seen(view) >= HoopFade.EXIT_FADE, "%.2f seen" % _seen(view))
		await _most_seen(view, 0, 30, played, ball)
		var thinned := _seen(view)
		played.free()
		await _most_seen(view, 0, 40)
		_ask("%s: that park is freed, the mast is whole" % order, thinned < 0.4 and _seen(view) >= HoopFade.EXIT_FADE, "%.2f seen, then %.2f" % [thinned, _seen(view)])
		ready.free()
		if wiper != null:
			wiper.free()
		await _check_left_park(holder, map, view, ball, first)
	mast.free()


# A park that was played is left in the tree with its last ball, far from where the ball now is.
func _check_left_park(holder: Node3D, map: ParkMap, view: MeshInstance3D, ball: Vector3, first: bool) -> void:
	var order := "a left park, the one in play %s" % ("first" if first else "last")
	var left := _park_of(holder, map)
	var played := _park_of(holder, map)
	if first:
		holder.move_child(played, left.get_index())
	var _facts := left.step(1.0 / 60.0, Vector3(40.0, 1.0, -6.0), Vector3.ZERO, null, false)
	await _most_seen(view, 0, 3)
	var most := await _most_seen(view, 20, 30, played, ball)
	_ask("%s: the mast thins and stays thin" % order, most < 0.4, "at most %.2f seen" % most)
	left.free()
	var whole := 0
	for k in 30:
		if await _most_seen(view, 0, 1, played, ball) >= 0.4:
			whole += 1
	_ask("%s: freeing it costs one picture at most" % order, whole <= 1, "%d pictures not thin" % whole)
	played.free()
	await _most_seen(view, 0, 40)


func _park_of(holder: Node3D, map: ParkMap) -> Contraptions:
	var park := Contraptions.new()
	holder.add_child(park)
	park.setup(map, func(x: float, z: float, _lift := 0.0) -> Vector3: return Vector3(x, -20.0, z), 14.0, 26.0)
	return park


# The most that is seen in any of `pictures`, after `first` more. `played` is stepped with `ball` before each.
func _most_seen(view: MeshInstance3D, first: int, pictures: int, played: Contraptions = null, ball := Vector3.INF) -> float:
	var most := 0.0
	for k in first + pictures:
		if played != null:
			var _facts := played.step(1.0 / 60.0, ball, Vector3.ZERO, null, false)
		await process_frame
		if k >= first:
			most = maxf(most, _seen(view))
	return most


func _ring_of(holder: Node3D, paint: String) -> Node3D:
	var ring := (load(ZIP_RING_MODEL) as PackedScene).instantiate() as Node3D
	ring.scale = Vector3.ONE * (RINGS_R / 3.9)
	if paint != "":
		for view: MeshInstance3D in ring.find_children("*", "MeshInstance3D", true, false):
			for i in view.mesh.get_surface_count():
				if view.mesh.surface_get_material(i).resource_name == "zip_metal":
					view.set_surface_override_material(i, load(paint))
	holder.add_child(ring)
	return ring


# A hoop that thins beside one that never does, at the same place and before the same lens.
func _check_paint(holder: Node3D, cam: Camera3D, paint: String) -> void:
	var kind := "ash" if paint != "" else "metal"
	var whole := _ring_of(holder, paint)
	var thin := _ring_of(holder, paint)
	HoopFade.attach(thin, RINGS_R)
	var view := thin.find_child("ShackleRing", true, false) as MeshInstance3D
	var like := whole.find_child("ShackleRing", true, false) as MeshInstance3D
	var glass := _glass(holder)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	holder.add_child(sun)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.45, 0.55, 0.65)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.5, 0.6, 0.7)
	sky.environment.ambient_light_energy = 0.4
	holder.add_child(sky)
	for dead: bool in [false, true]:
		for ring: Node3D in [whole, thin]:
			HoopFade.darken(ring, dead)
		var state := "%s, %s" % [kind, "dead" if dead else "live"]
		HoopFade.set_ball(Vector3.ZERO, 0.0)
		cam.look_at_from_position(JUST_THINS, Vector3(RINGS_R - 2.0, 0.0, 0.0), Vector3.UP)
		await _two_frames()
		var alpha := _seen(view)
		_t.check("%s: a hoop has just started to thin" % state, alpha > 0.93 and alpha < 0.985, "%.3f" % alpha)
		if T.plant_active("--plant-unlit"):
			for i in view.mesh.get_surface_count():
				var flat := StandardMaterial3D.new()
				flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				view.set_surface_override_material(i, flat)
		if T.plant_active("--plant-dead-lives"):
			view.material_overlay = null
		for i in view.mesh.get_surface_count():
			_t.check("%s: a hoop that starts to thin keeps its paint, part %d" % [state, i], _same_paint(like.get_active_material(i), view.get_active_material(i)))
			_t.check("%s: the ball's glass comes before it, part %d" % [state, i], 0 < _depth_copies(thin)[0].material_override.render_priority
					and _depth_copies(thin)[0].material_override.render_priority < view.get_active_material(i).render_priority)
		var over := view.material_overlay as ShaderMaterial
		_t.check("%s: a dead hoop is as dark while it thins" % state, over == null if not dead else over != null and over.shader == (like.material_overlay as ShaderMaterial).shader
				and over.render_priority > view.get_active_material(0).render_priority)
		if AppShell.headless():
			continue
		for light: Array in [["sun", Vector3(-0.6, 0.5, 0.0)], ["shade", Vector3(-0.5, PI + 0.4, 0.0)]]:
			sun.rotation = light[1]
			glass.visible = false
			whole.visible = false
			thin.visible = false
			var bare := await _shot()
			whole.visible = true
			var was := await _shot()
			whole.visible = false
			thin.visible = true
			if T.plant_active("--plant-unlit") or T.plant_active("--plant-dead-lives"):
				thin.get_node("HoopFade").set_process(false)
			var now := await _shot()
			_save("%s_%s_%s_was" % [kind, dead, light[0]], was)
			_save("%s_%s_%s_now" % [kind, dead, light[0]], now)
			_compare("%s, %s" % [state, light[0]], bare, was, now)
	thin.get_node("HoopFade").set_process(true)
	await _check_glass(cam, thin, view, glass, kind)
	glass.visible = false
	await _check_shadow(cam, whole, thin, view, sun, kind)
	if AppShell.headless():
		await _check_even_paint(cam, whole, thin, kind)
	else:
		await _check_even(cam, whole, thin, sky.environment, kind)
	for node: Node in [whole, thin, glass, sun, sky]:
		node.free()


func _two_frames() -> void:
	for k in 2:
		await process_frame


static func _same_paint(was: Material, now: Material) -> bool:
	if was is ShaderMaterial and now is ShaderMaterial:
		return not now.shader.code.contains("unshaded") and was.shader.get_shader_uniform_list().all(func(field: Dictionary) -> bool:
				return was.get_shader_parameter(field.name) == null or was.get_shader_parameter(field.name) == now.get_shader_parameter(field.name))
	if not (was is StandardMaterial3D and now is StandardMaterial3D):
		return false
	for field in was.get_property_list():
		if field.usage & PROPERTY_USAGE_STORAGE and field.name not in ["transparency", "render_priority", "resource_name", "resource_path", "resource_local_to_scene"] \
				and not field.name.contains("alpha") and not field.name.begins_with("depth_draw") and not _alike(was.get(field.name), now.get(field.name)):
			return false
	return true


# How much of a colour is seen is not its look.
static func _alike(a: Variant, b: Variant) -> bool:
	return Color(a, 1.0) == Color(b, 1.0) if a is Color else a == b


# Of the places the hoop covers: how far their brightness and their hue have moved, on the whole and at the worst places.
func _compare(what: String, bare: Image, was: Image, now: Image) -> void:
	var moved: Array[float] = []
	var sums := [Vector3.ZERO, Vector3.ZERO]
	for y in range(0, was.get_height(), 2):
		for x in range(0, was.get_width(), 2):
			var a := was.get_pixel(x, y)
			var b := now.get_pixel(x, y)
			if a.is_equal_approx(bare.get_pixel(x, y)):
				continue
			moved.append(maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
			sums[0] += Vector3(a.r, a.g, a.b)
			sums[1] += Vector3(b.r, b.g, b.b)
	moved.sort()
	var lit: float = (sums[1].length() - sums[0].length()) / (sqrt(3.0) * moved.size())
	var hue: float = rad_to_deg(sums[0].angle_to(sums[1]))
	var worst: float = moved[int(moved.size() * 0.98)]
	_t.check("%s: the thinning hoop looks like the whole one" % what, moved.size() > 2000 and absf(lit) < 0.03 and hue < 2.0 and worst < 0.08,
			"%d places, brightness %+.4f, hue %.2f degrees, worst %.3f" % [moved.size(), lit, hue, worst])


func _glass(holder: Node3D) -> MeshInstance3D:
	var glass := MeshInstance3D.new()
	glass.mesh = SphereMesh.new()
	glass.mesh.radius = 1.0
	glass.mesh.height = 2.0
	var pane := StandardMaterial3D.new()
	pane.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.albedo_color = Color(1.0, 0.0, 0.0, 0.6)
	glass.material_override = pane
	glass.visible = false
	holder.add_child(glass)
	return glass


# The rim right before a ball of red glass: the red is still there behind the thinned rim.
func _check_glass(cam: Camera3D, thin: Node3D, view: MeshInstance3D, glass: MeshInstance3D, kind: String) -> void:
	HoopFade.darken(thin, false)
	glass.position = Vector3(RINGS_R, 0.0, -4.0)
	cam.look_at_from_position(Vector3(RINGS_R, 0.0, 6.5), glass.position, Vector3.UP)
	HoopFade.set_ball(glass.position, 1.0)
	await _two_frames()
	_t.check("%s: a rim before the ball is thin" % kind, _seen(view) < 0.3, "%.2f" % _seen(view))
	if AppShell.headless():
		return
	if T.plant_active("--plant-depth-first"):
		_depth_copies(thin)[0].material_override.render_priority = -1
	glass.visible = false
	var without := await _shot()
	glass.visible = true
	var behind := await _shot()
	thin.visible = false
	var alone := await _shot()
	thin.visible = true
	_save("%s_glass" % kind, behind)
	var all := 0
	var red := 0
	for y in range(0, alone.get_height(), 2):
		for x in range(0, alone.get_width(), 2):
			var dot := alone.get_pixel(x, y)
			if dot.r > 0.6 and dot.g < 0.45:
				all += 1
				red += int(behind.get_pixel(x, y).r - without.get_pixel(x, y).r > 0.06 or without.get_pixel(x, y).g - behind.get_pixel(x, y).g > 0.06)
	_t.check("%s: the ball's glass is whole behind a thin rim" % kind, all > 500 and red > all * 0.97, "%d of %d" % [red, all])


# The lens is at the rim, so the hoop is gone, and looks down on the ground. Its shadow lies there as ever.
func _check_shadow(cam: Camera3D, whole: Node3D, thin: Node3D, view: MeshInstance3D, sun: DirectionalLight3D, kind: String) -> void:
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2.ONE * 60.0
	ground.position.y = -8.0
	cam.get_parent().add_child(ground)
	sun.rotation = Vector3(-0.8, 0.0, 0.0)
	HoopFade.darken(whole, false)
	whole.visible = false
	thin.visible = true
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	cam.look_at_from_position(Vector3(RINGS_R, 0.0, -0.9), Vector3(1.0, -8.0, -8.0), Vector3.UP)
	# Until it is quite gone.
	for k in ceili(0.5 / root.get_process_delta_time()):
		await process_frame
	var shades := thin.find_children("*_Shade", "MeshInstance3D", true, false)
	if T.plant_active("--plant-no-shade"):
		for shade in shades:
			shade.get_parent().remove_child(shade)
		shades.clear()
	_t.check("%s: a hoop that is gone at the lens still has its shadow" % kind, _seen(view) < 0.02 and shades.size() == 1
			and shades[0].is_visible_in_tree() and shades[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "%.2f seen, %d shades" % [_seen(view), shades.size()])
	if not AppShell.headless():
		var now := await _shot()
		thin.visible = false
		whole.visible = true
		var was := await _shot()
		_save("%s_shadow_now" % kind, now)
		_save("%s_shadow_was" % kind, was)
		sun.shadow_enabled = false
		var rim := await _shot()
		whole.visible = false
		var bare := await _shot()
		sun.shadow_enabled = true
		whole.visible = true
		var dark := 0
		var kept := 0
		for y in range(0, was.get_height(), 2):
			for x in range(0, was.get_width(), 2):
				var fall := bare.get_pixel(x, y).get_luminance() - was.get_pixel(x, y).get_luminance()
				# The rim of the whole hoop is in the picture too.
				if fall > 0.05 and rim.get_pixel(x, y).is_equal_approx(bare.get_pixel(x, y)):
					dark += 1
					kept += int(absf(now.get_pixel(x, y).get_luminance() - was.get_pixel(x, y).get_luminance()) < 0.04)
		_t.check("%s: its shadow on the ground is as dark" % kind, dark > 1000 and kept > dark * 0.95, "%d of %d places" % [kept, dark])
	ground.free()


# The rim before a sky that is many times brighter: how the picture brightens from one frame to the next when the ball comes
# to lie behind it.
func _check_even(cam: Camera3D, whole: Node3D, thin: Node3D, sky: Environment, kind: String) -> void:
	HoopFade.darken(whole, false)
	sky.background_color = Color.WHITE
	sky.background_energy_multiplier = SKY
	sky.tonemap_mode = Environment.TONE_MAPPER_AGX
	cam.look_at_from_position(Vector3(RINGS_R, 0.0, 7.0), Vector3(RINGS_R, 0.0, 0.0), Vector3.UP)
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	whole.visible = true
	thin.visible = false
	var was := await _shot()
	whole.visible = false
	var bare := await _shot()
	thin.visible = true
	var places: Array[Vector2i] = []
	for y in range(0, was.get_height(), 4):
		for x in range(0, was.get_width(), 4):
			if bare.get_pixel(x, y).get_luminance() - was.get_pixel(x, y).get_luminance() > 0.4:
				places.append(Vector2i(x, y))
	var a_picture := root.get_process_delta_time()
	for k in ceili(0.5 / a_picture):
		await process_frame
	HoopFade.set_ball(Vector3(RINGS_R, 0.0, -4.0), 0.9)
	var levels: Array[float] = [_level(was, places)]
	for k in ceili(0.4 / a_picture):
		if T.plant_active("--plant-uneven"):
			_thin_unevenly(thin, k)
		await RenderingServer.frame_post_draw
		levels.append(_level(root.get_texture().get_image(), places))
	_save("%s_even" % kind, root.get_texture().get_image())
	var most := 0.0
	for k in levels.size() - 1:
		most = maxf(most, (levels[k + 1] - levels[k]) / (levels[-1] - levels[0]))
	_t.check("%s: it thins evenly before a bright sky" % kind, places.size() > 500 and levels[-1] - levels[0] > 0.3 and most < 18.0 * a_picture,
			"%d places, %.2f of the change in one picture: %s" % [places.size(), most, levels.slice(0, 16).map(func(v: float) -> float: return snappedf(v, 0.01))])


# The same without a picture: how far its paint is on the way, as the eye sees it. What comes before the ball at once is late.
func _check_even_paint(cam: Camera3D, whole: Node3D, thin: Node3D, kind: String) -> void:
	cam.look_at_from_position(Vector3(RINGS_R, 0.0, 7.0), Vector3(RINGS_R, 0.0, 0.0), Vector3.UP)
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	whole.visible = false
	thin.visible = true
	var a_picture := root.get_process_delta_time()
	for k in ceili(0.5 / a_picture):
		await process_frame
	HoopFade.set_ball(Vector3(RINGS_R, 0.0, -4.0), 0.9)
	var view := thin.find_child("ShackleRing", true, false) as MeshInstance3D
	var levels: Array[float] = [EvenFade.gone(_seen(view))]
	for k in ceili(0.4 / a_picture):
		await process_frame
		if T.plant_active("--plant-uneven"):
			_thin_unevenly(thin, k)
		levels.append(EvenFade.gone(_seen(view)))
	var most := 0.0
	for k in levels.size() - 1:
		most = maxf(most, levels[k + 1] - levels[k])
	_ask("%s: it thins evenly before a bright sky" % kind, levels[-1] - levels[0] > 0.8 and most < 1.1 * a_picture / HoopFade.LATE_S,
			"%.2f of the way in one picture: %s" % [most, levels.slice(0, 16).map(func(v: float) -> float: return snappedf(v, 0.01))])


# As much less in every picture, which the eye sees as one jump at the start.
func _thin_unevenly(thin: Node3D, k: int) -> void:
	var linear := maxf(0.25, 1.0 - (k + 1) * root.get_process_delta_time() / 0.12)
	var view := thin.find_child("ShackleRing", true, false) as MeshInstance3D
	if k > 0:
		thin.get_node(^"HoopFade").set_process(false)
	view.set_instance_shader_parameter("hoop_alpha", linear)
	for i in view.mesh.get_surface_count():
		var paint := view.get_active_material(i) as BaseMaterial3D
		if paint != null:
			paint.albedo_color.a = linear


static func _level(shot: Image, places: Array[Vector2i]) -> float:
	var sum := 0.0
	for at in places:
		sum += shot.get_pixelv(at).get_luminance()
	return sum / maxf(places.size(), 1.0)


func _shot() -> Image:
	for k in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


static func _save(tag: String, shot: Image) -> void:
	var out := OS.get_environment("OUT_DIR")
	if out != "":
		shot.save_jpg(out.path_join(tag + ".jpg"), 0.93)


func _check_mast(holder: Node3D, cam: Camera3D) -> void:
	var mast := (load(MAST_MODEL) as PackedScene).instantiate() as Node3D
	mast.scale = Vector3(1.5, 2.0, 1.5)
	holder.add_child(mast)
	var view := mast.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var iron: Material = load(IRON)
	for i in view.mesh.get_surface_count():
		view.set_surface_override_material(i, iron)
	var shader := (iron as ShaderMaterial).shader
	var paint := FileAccess.get_file_as_string("res://assets/materials/highdraft/iron_mast.gdshaderinc")
	_t.check("the mast's paint cuts no dots into itself", paint.contains("void fragment") and not paint.contains("discard") and not paint.contains("chase_"))
	if not T.plant_active("--plant-post-left-out"):
		HoopFade.attach_post(mast, 1.2, 10.0)
	# [what stands where, the lens, the ball, the least and the most of it that is seen]
	var rows := [
		["a mast far from the way is whole", Vector3(30, 8, 12), Vector3(30, 6, 0), 1.0, 1.0],
		["a mast before the ball thins as one piece", Vector3(0, 9, 12), Vector3(0, 7, -8), 0.24, 0.26],
		["a mast beside the line to the ball thins less", Vector3(2.6, 9, 12), Vector3(2.6, 7, -8), 0.5, 0.95],
		["a mast behind the ball is whole", Vector3(0, 9, 20), Vector3(0, 7, 3), 1.0, 1.0],
		["a mast at the lens is gone", Vector3(1.9, 9, 0), Vector3(9, 7, 0), 0.0, 0.01],
		["over the mast's top the ball is seen past it", Vector3(0, 33, 9), Vector3(0, 28, -4), 1.0, 1.0],
		["a mast left behind is whole again", Vector3(30, 8, 12), Vector3(30, 6, 0), 1.0, 1.0],
	]
	for row: Array in rows:
		cam.look_at_from_position(row[1], row[2], Vector3.UP)
		HoopFade.set_ball(row[2], 0.9)
		await process_frame
		await process_frame
		var seen := _seen(view)
		_t.check(row[0], seen >= row[3] - 0.001 and seen <= row[4] + 0.001, "%.2f seen" % seen)
		var whole := is_equal_approx(seen, 1.0)
		_t.eq("%s: a depth copy only while it is thinned" % row[0], _depth_copies(mast).size(), 0 if whole else 1)
		var worn := view.get_active_material(0) as ShaderMaterial
		_t.check("%s: it keeps the look of its own paint" % row[0], worn == iron if whole else worn.shader == IRON_THIN
				and shader.get_shader_uniform_list().all(func(field: Dictionary) -> bool: return worn.get_shader_parameter(field.name) == iron.get_shader_parameter(field.name)))
		if not whole:
			var copy := _depth_copies(mast)[0]
			if T.plant_active("--plant-depth-first"):
				copy.material_override = copy.material_override.duplicate()
				copy.material_override.render_priority = -1
			_t.check("%s: the ball's glass comes first, then its depth, then its colour" % row[0], 0 < copy.material_override.render_priority
					and copy.material_override.render_priority < worn.render_priority)
	# No step from picture to picture as the ball rolls past behind it.
	var last := -1.0
	var jump := 0.0
	for k in 121:
		var x := -6.0 + 0.1 * k
		HoopFade.set_ball(Vector3(x, 7, -8), 0.9)
		cam.look_at_from_position(Vector3(x, 9, 12), Vector3(x, 7, -8), Vector3.UP)
		await process_frame
		var seen := _seen(view)
		jump = maxf(jump, absf(seen - last)) if last >= 0.0 else 0.0
		last = seen
	_t.check("it thins without a jump", jump < 0.1, "%.3f" % jump)
	mast.free()


static func _seen(view: MeshInstance3D) -> float:
	var alpha: Variant = view.get_instance_shader_parameter("hoop_alpha")
	return alpha if alpha != null else 1.0
