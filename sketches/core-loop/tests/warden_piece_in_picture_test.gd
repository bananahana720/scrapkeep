extends SceneTree
# smoke: solo timeout=120s fixed-fps=90
# guards: src/presentation/hero_assets.gd _dress_warden_body _loose_arcs _at_ball _fly_piece
# guards: src/presentation/won_piece.gd cut _plate fly

# PLANT --plant-no-twins -> [the iron Warden too has a hidden twin of each piece in the stage before the blow]
# PLANT --plant-no-piece -> [iron, 60 Hz, view along the flight, 3 left: a sign of it is in the picture beside the ball]
# PLANT --plant-stays -> [iron, 60 Hz, view along the flight, 3 left: it is gone afterwards]
# PLANT --plant-from-afar -> [the iron Warden loses his four pieces far from the ball and none flies beside it]
# PLANT --plant-no-piece -> [the iron Warden's fourth piece flies when the ball is at him]
# PLANT --plant-iron-in-zinc -> [the plate of each of the iron Warden's pieces is of iron]
# PLANT --plant-zinc-in-iron -> [the plate of each of the Lamp Warden's pieces is of zinc]

# When a piece of a Warden breaks, the player gets a sign that is in the picture. In one fight the ball only brushes him in
# flight: it loses no speed, and he is mostly out of the picture. So whatever the game draws anew at the break is judged as
# the player gets it: in the picture, big enough and beside the ball, for a moment on end, with the view along the flight and
# turned the other way. The ball flies and the camera aims as they do with nothing drawn, and nothing is left behind.
# The ball, the camera, the Warden, his fight's rule for a brush and his dress are the game's. Only the floor is made up.
# The Lamp Warden of zinc makes every flight, the iron Warden of the headframe one at each step rate.
# Evidence limit: nobody drives the iron Warden here, so his hoist and his cage are not in the picture.
# Plants in every run: a Warden that wears no dress breaks without a sign, and a sign over the ball is no sign beside it.
const T := preload("res://tests/support/t.gd")
const Ball := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Events := preload("res://src/core/game_events.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Warden := preload("res://src/combat/warden.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")
const WonPieces := preload("res://src/presentation/won_piece.gd")

const RATES := [60, 90, 120]
const VIEWS := {"along the flight": Vector3.FORWARD, "turned round": Vector3.BACK}
const PICTURE := Vector2i(1600, 900)
const AWAY := Vector3(0.0, 200.0, 400.0)
# Out of a tube, up and over: he is brushed on the way down, about as high over the floor as in the fight.
const FROM := Vector3(0.0, 14.0, 0.0)
const THROWN := Vector3(0.0, 9.0, -24.0)
const MEETS_S := 0.7
# Of air between them when they pass: a brush, and no blow the ball could feel.
const AIR_M := 1.0
const SEEN_S := 0.4
const GONE_S := 2.0
# Smaller than this share of the picture's height nobody sees it beside a fast ball.
const LEAST_SHARE := 0.03
# Of his four: the last one is his end, and that has its own picture.
const PIECES := 3
# Of air between them when he loses a piece to something else than the ball.
const FAR_M := 30.0
const ZINC := {"family": "swarm", "variant": "brood", "stage": 4, "harpoon_anchor": true, "mount_driver": null}
const IRON := {"family": "swarm", "stage": 3, "mounting": "headframe", "harpoon_anchor": true, "mount_driver": null}

var t := T.new("warden_piece_in_picture_test")
var world := Node3D.new()
# He lights his body only in a fight. During the flights there is none, so that he strikes at nobody.
var fighting := false
var tuning := Tuning.new()
var player: Ball
var camera: ChaseCamera
var watch := Watch.new()


class Floor:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, over: float) -> Vector3:
		return Vector3(x, over, z)


# The game's dress, with the planted faults in it.
class Dress extends HeroAssets:
	func _at_ball(warden: Warden) -> bool:
		return T.plant_active("--plant-from-afar") or super(warden)

	func _fly_piece(warden: Warden, lost: Dictionary) -> void:
		if T.plant_active("--plant-no-piece") and WardenIron.worn_by(warden):
			return
		super(warden, lost)
		if T.plant_active("--plant-stays") and WardenIron.worn_by(warden):
			add_child(WonPieces.view_of(lost.mesh))


# Looks at every picture once all in it have taken their places.
class Watch extends Node:
	var lens: Camera3D
	var ball: Ball
	var drawn: Array[MeshInstance3D] = []
	var on := false
	var now_s := 0.0
	var best_s := 0.0
	var why := {}
	var _forms := {}

	func _init() -> void:
		process_priority = 1000

	func start() -> void:
		drawn.clear()
		_forms.clear()
		why.clear()
		now_s = 0.0
		best_s = 0.0
		on = true

	func added(node: Node) -> void:
		if on and node is MeshInstance3D and not ball.is_ancestor_of(node):
			drawn.append(node)

	func left() -> int:
		var count := 0
		for i in drawn.size():
			count += int(is_instance_valid(drawn[i]))
		return count

	func _process(delta: float) -> void:
		if not on:
			return
		var said := "nothing new is drawn"
		for i in drawn.size():
			if is_instance_valid(drawn[i]):
				said = judge(drawn[i], ball.shown_position())
				if said == "":
					break
		if said != "":
			why[said] = why.get(said, 0) + 1
		now_s = now_s + delta if said == "" else 0.0
		best_s = maxf(best_s, now_s)

	# Why the player does not see it beside the ball, or nothing when they do.
	func judge(view: MeshInstance3D, ball_at: Vector3) -> String:
		if view.mesh == null or not view.is_visible_in_tree() or view.mesh.get_surface_count() == 0:
			return "not shown"
		var middle := view.global_transform * view.mesh.get_aabb().get_center()
		if lens.is_position_behind(middle):
			return "behind the lens"
		var picture := lens.get_viewport().get_visible_rect()
		if not lens.is_position_in_frustum(middle):
			return "out of the picture"
		if not _forms.has(view.mesh):
			_forms[view.mesh] = view.mesh.create_convex_shape(true, true).points
		var seen := PackedVector2Array()
		for point: Vector3 in _forms[view.mesh]:
			var corner := view.global_transform * point
			if lens.is_position_behind(corner):
				return "at the lens"
			var _more := seen.append(lens.unproject_position(corner))
		var shape := Geometry2D.convex_hull(seen)
		var size := Rect2(shape[0], Vector2.ZERO)
		for point in shape:
			size = size.expand(point)
		if size.size[size.size.min_axis_index()] < picture.size.y * LEAST_SHARE:
			return "too small"
		var disc := lens.unproject_position(ball_at)
		var wide := lens.unproject_position(ball_at + lens.global_basis.x * Tuning.RADIUS).distance_to(disc)
		var apart := INF if not Geometry2D.is_point_in_polygon(disc, shape) else 0.0
		for i in shape.size() - 1:
			apart = minf(apart, Geometry2D.get_closest_point_to_segment(disc, shape[i], shape[i + 1]).distance_to(disc))
		return "over the ball" if apart < wide else ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	root.size = PICTURE
	root.add_child(world)
	_floor()
	var events := Events.new()
	world.add_child(events)
	player = Ball.new()
	world.add_child(player)
	player.setup(tuning, events, FROM)
	player.source = Intent.Scripted.new()
	camera = ChaseCamera.new()
	world.add_child(camera)
	camera.setup(player, tuning)
	watch.lens = camera.cam
	watch.ball = player
	world.add_child(watch)
	var _heard := node_added.connect(watch.added)
	# The dress is put on whoever comes after it.
	var bare: Array[Warden] = [_warden(), _warden()]
	var bare_iron := _warden(IRON)
	var hook := Dress.new()
	world.add_child(hook)
	var dressed: Array[Warden] = [_warden(), _warden()]
	var iron := _warden(IRON)
	var far_iron := _warden(IRON)
	var far_zinc := _warden()
	await process_frame
	await process_frame
	var _ok := t.check("one kind of Warden wears his dress and one does not", dressed.all(func(w: Warden) -> bool: return w.has_node("HeroWarden"))
		and not bare.any(func(w: Warden) -> bool: return w.has_node("HeroWarden")))
	var ready := 0
	var all := 0
	for one: Dictionary in hook.warden_of(dressed[0]).pieces:
		var mesh: Mesh = one.mesh
		for i in mesh.get_surface_count():
			all += 1
			ready += int(LoosePaint.of(mesh.surface_get_material(i)) == mesh.surface_get_material(i))
	var twins := _twins(hook, dressed[0])
	_ok = t.check("a hidden twin of each piece stands in the stage, so the driver has it ready before the blow", twins == 4, "%d of 4" % twins)
	_ok = t.check("every paint of all his pieces, the last one's too, is mixed before the blow", all > 0 and ready == all, "%d of %d" % [ready, all])
	_ok = t.check("the iron Warden wears his dress, and the one before the dress does not", WardenIron.worn_by(iron)
		and iron.has_node("HeroWarden") and not bare_iron.has_node("HeroWarden"))
	if T.plant_active("--plant-no-twins"):
		for twin: Node in iron.find_children("LooseTwin*", "MeshInstance3D", true, false):
			twin.free()
	twins = _twins(hook, iron)
	_ok = t.check("the iron Warden too has a hidden twin of each piece in the stage before the blow", twins == 4, "%d of 4" % twins)
	_plates("the plate of each of the iron Warden's pieces is of iron",
		_pieces(hook, dressed[0] if T.plant_active("--plant-iron-in-zinc") else iron), WardenIron.PLATE, WardenIron.STEEL)
	_plates("the plate of each of the Lamp Warden's pieces is of zinc",
		_pieces(hook, iron if T.plant_active("--plant-zinc-in-iron") else dressed[0]), WardenIron.ZINC_PLATE, WardenIron.ZINC_STEEL)
	var rate := Engine.physics_ticks_per_second
	var flight := 0
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for view: String in VIEWS:
			@warning_ignore("integer_division")
			var who := flight / PIECES
			var plain := await _throw(bare[who], VIEWS[view])
			var run := await _throw(dressed[who], VIEWS[view])
			_check("%d Hz, view %s, %d left" % [hz, view, run.left], run, plain)
			flight += 1
	for i in PIECES:
		Engine.physics_ticks_per_second = RATES[i]
		var view: String = VIEWS.keys()[i % VIEWS.size()]
		var plain := await _throw(bare_iron, VIEWS[view])
		var run := await _throw(iron, VIEWS[view])
		_check("iron, %d Hz, view %s, %d left" % [RATES[i], view, run.left], run, plain)
	Engine.physics_ticks_per_second = rate
	await _lamps(hook, dressed[1])
	await _loses("the iron Warden's fourth piece flies when the ball is at him", hook, iron, AIR_M, 1, 1)
	await _loses("the iron Warden loses his four pieces far from the ball and none flies beside it", hook, far_iron, FAR_M, 4, 0)
	await _loses("the Lamp Warden's four pieces fly from as far off too", hook, far_zinc, FAR_M, 4, 4)
	node_added.disconnect(watch.added)
	world.queue_free()
	await process_frame
	await process_frame
	quit(t.verdict())


# He loses all he has left with so much air between him and the ball.
func _loses(label: String, hook: HeroAssets, warden: Warden, air_m: float, pieces: int, flying: int) -> void:
	var before := warden.chunks_left()
	var flew := 0
	var nearest := INF
	var furthest := 0.0
	for i in pieces:
		# Until the last piece is gone, so that none is counted twice.
		for step in roundi(GONE_S * Engine.physics_ticks_per_second):
			if _flying(hook) == 0:
				break
			await physics_frame
		player.reset_to(FROM, Vector3.ZERO)
		warden.global_position = FROM + Vector3.RIGHT * (air_m + 10.0)
		for step in 3:
			await physics_frame
			var ball := player.shown_position()
			warden.global_position.x -= warden.nearest_point(ball).distance_to(ball) - Tuning.RADIUS - air_m
		# A blow in the step that opens his guard takes nothing.
		warden.open_guard(Fight.WINDOW)
		await physics_frame
		var apart := warden.nearest_point(player.shown_position()).distance_to(player.shown_position())
		nearest = minf(nearest, apart)
		furthest = maxf(furthest, apart)
		warden.apply_posture_hit(warden.judge_hit("ram", THROWN.length(), false, 9))
		await process_frame
		await process_frame
		flew += _flying(hook)
	var placed := nearest > air_m - 1.0 and furthest < air_m + Tuning.RADIUS + 1.0
	var _ok := t.check(label, before == pieces and flew == flying and placed and warden.chunks_left() == 0,
		"%d pieces, %d left, %d flew, ball %.1f to %.1f m off" % [before, warden.chunks_left(), flew, nearest, furthest])


func _flying(hook: HeroAssets) -> int:
	return hook.get_children().filter(func(node: Node) -> bool: return node is WonPieces).size()


# None for a Warden who loses his rings without a sign.
func _pieces(hook: HeroAssets, warden: Warden) -> Array:
	return hook.warden_of(warden).get("pieces", [])


func _twins(hook: HeroAssets, warden: Warden) -> int:
	var standing: Array[Node] = warden.find_children("*", "MeshInstance3D", true, false)
	var twins := 0
	for one: Dictionary in _pieces(hook, warden):
		twins += int(standing.any(func(view: MeshInstance3D) -> bool: return view.mesh == one.mesh and not view.visible))
	return twins


# The plate is the last surface of a piece. It wears its two paints and no other.
func _plates(label: String, pieces: Array, plate: Color, steel: Color) -> void:
	var right := 0
	var wrong := ""
	for one: Dictionary in pieces:
		var mesh: ArrayMesh = one.mesh
		var paints: PackedColorArray = mesh.surface_get_arrays(mesh.get_surface_count() - 1)[Mesh.ARRAY_COLOR]
		var flats := 0
		var edges := 0
		for paint in paints:
			if _near(paint, plate):
				flats += 1
			elif _near(paint, steel):
				edges += 1
			else:
				wrong = str(paint)
		right += int(flats > 0 and edges > 0 and flats + edges == paints.size())
	var _ok := t.check(label, pieces.size() == 4 and right == 4, "%d of %d, other paint: %s" % [right, pieces.size(), wrong])


# A mesh keeps a colour in eight bits.
func _near(one: Color, other: Color) -> bool:
	return maxf(maxf(absf(one.r - other.r), absf(one.g - other.g)), absf(one.b - other.b)) < 0.01


# Only his last piece has lamps on it. They shine as his own do in every picture while it flies.
func _lamps(hook: HeroAssets, warden: Warden) -> void:
	var pieces: Array = hook.warden_of(warden).pieces
	var last: Dictionary = pieces.back()
	var lamps: Dictionary = last.lamps
	watch.start()
	var own: StandardMaterial3D = hook.warden_of(warden).materials.ancient_enamel
	var rest := own.emission_energy_multiplier
	fighting = true
	warden.open_guard(Fight.WINDOW)
	for i in 20:
		await physics_frame
	fighting = false
	var _lit := t.check("his own body lights up when his guard opens, and not the hidden twins in its place", own.emission_energy_multiplier > rest + 1.0,
		"%.2f, and %.2f before" % [own.emission_energy_multiplier, rest])
	warden.apply_posture_hit(warden.judge_hit("ram", THROWN.length(), false, 9))
	var flew := 0
	var apart := 0
	for i in 30:
		await process_frame
		var out := hook.get_node_or_null("WonPiece")
		if out == null:
			continue
		flew += 1
		for lamp: StandardMaterial3D in lamps:
			var copy: StandardMaterial3D = lamps[lamp]
			apart += int(copy.emission != lamp.emission or absf(copy.emission_energy_multiplier - lamp.emission_energy_multiplier) > 0.3)
	watch.on = false
	var _ok := t.check("the lamps on his last piece shine as his own do while it flies", warden.chunks_left() == 0 and lamps.size() > 0 and flew > 5 and apart <= 1,
		"%d pieces left, %d lamps, %d pictures, %d apart" % [warden.chunks_left(), lamps.size(), flew, apart])


func _check(id: String, run: Dictionary, plain: Dictionary) -> void:
	var _ok := t.check(id + ": the brush takes one piece", run.took == 1 and plain.took == 1, "%d and %d" % [run.took, plain.took])
	_ok = t.check(id + ": a sign of it is in the picture beside the ball", run.seen >= SEEN_S,
		"%.2f s on end, want %.1f; else %s" % [run.seen, SEEN_S, run.why])
	_ok = t.check(id + ": plant: with no dress there is none", plain.seen == 0.0, "%.2f s" % plain.seen)
	if run.seen > 0.0:
		_ok = t.check(id + ": plant: over the ball it does not count", run.over == "over the ball", run.over)
	_ok = t.check(id + ": it is gone afterwards", run.left_over == 0, str(run.left_over))
	_ok = t.check(id + ": the ball flies as with nothing drawn", _apart(run.speeds, plain.speeds) < 0.001,
		"%.4f m/s apart" % _apart(run.speeds, plain.speeds))
	_ok = t.check(id + ": the camera aims as with nothing drawn", _apart(run.aims, plain.aims) < 0.0001,
		"%.6f apart" % _apart(run.aims, plain.aims))


func _apart(one: PackedVector3Array, other: PackedVector3Array) -> float:
	if one.is_empty() or one.size() != other.size():
		return INF
	var most := 0.0
	for i in one.size():
		most = maxf(most, one[i].distance_to(other[i]))
	return most


# One flight past him. The fight's own rule says when the ball has brushed him, his own guard what the blow takes.
func _throw(warden: Warden, view: Vector3) -> Dictionary:
	var hz := Engine.physics_ticks_per_second
	var delta := 1.0 / hz
	var fight := Fight.new()
	var spot := await _beside(warden)
	player.reset_to(FROM, THROWN)
	camera.snap(view)
	warden.open_guard(Fight.WINDOW)
	var before := warden.chunks_left()
	var run := {"took": 0, "over": ""}
	var speeds := PackedVector3Array()
	var aims := PackedVector3Array()
	var last := Vector3.INF
	var struck := false
	for tick in roundi((MEETS_S + GONE_S) * hz):
		await physics_frame
		var ball := player.shown_position()
		if not struck:
			warden.global_position = spot
			struck = fight.touched(warden, last, ball, spot, delta)
			if struck:
				watch.start()
				warden.apply_posture_hit(warden.judge_hit("ram", player.body().linear_velocity.length(), false, 9))
				run.took = before - warden.chunks_left()
		last = ball
		var _more := speeds.append(player.body().linear_velocity)
		_more = aims.append(camera.aim_forward())
		if run.over == "" and watch.on and watch.now_s > 0.0:
			for i in watch.drawn.size():
				if run.over != "" or not is_instance_valid(watch.drawn[i]):
					continue
				var one := watch.drawn[i]
				if watch.judge(one, ball) == "":
					run.over = watch.judge(one, one.global_transform * one.mesh.get_aabb().get_center())
	watch.on = false
	run.speeds = speeds
	run.aims = aims
	run.left = before - run.took
	run.seen = watch.best_s
	run.why = watch.why.duplicate()
	run.left_over = watch.left()
	warden.global_position = AWAY
	return run


# He hangs where the flight comes down, so far aside that AIR_M of air stays between them.
func _beside(warden: Warden) -> Vector3:
	var pull: float = tuning.f("gravity")
	var meet := FROM + THROWN * MEETS_S + Vector3.DOWN * pull * 0.5 * MEETS_S * MEETS_S
	player.reset_to(FROM, Vector3.ZERO)
	var spot := meet + Vector3.RIGHT * 8.0
	for i in 3:
		warden.global_position = spot
		await physics_frame
		await physics_frame
		spot.x -= warden.nearest_point(meet).distance_to(meet) - Tuning.RADIUS - AIR_M
	return spot


# He strikes at nobody here, so what is drawn anew at the break is the break's.
func _warden(spec := ZINC) -> Warden:
	var warden := Warden.new()
	world.add_child(warden)
	warden.setup(player, Floor.new(), world, func() -> bool: return fighting, 1.0,
		spec.duplicate())
	warden.global_position = AWAY
	return warden


func _floor() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	world.add_child(ground)
