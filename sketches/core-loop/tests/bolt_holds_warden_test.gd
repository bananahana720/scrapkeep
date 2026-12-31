extends SceneTree
# smoke: solo timeout=60s fixed-fps=90

# A bolt brought to its post tears the Warden down, and a second later, as he lands, a piece of him breaks. By then the ball
# is long past the post, so the player needs a sign in the picture that this is still the ball's doing: a bolt that runs from
# the ball towards him, whichever way the camera looks, as the piece breaks and for most of the fall before it. Half a second
# after the landing it is gone, and none hangs there when nobody delivered a bolt.
# Judged is what the strike ring has to draw in each picture, against where ball and Warden are in it. The ball, the camera,
# the Warden, the storm with its relay and the ring are the game's. Only the floor and the run around them are made up.
# Plant in every run: a bolt that leaves the ball away from him does not count.
const T := preload("res://tests/support/t.gd")
const Ball := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Events := preload("res://src/core/game_events.gd")
const Field := preload("res://src/world/events/strike_field.gd")
const Intent := preload("res://src/movement/intent.gd")
const StrikeRing := preload("res://src/ui/strike_ring.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Warden := preload("res://src/combat/warden.gd")

const PARK := "res://src/world/park/park_crown.json"
const STAGE := 6
const PICTURE := Vector2i(1600, 900)
# Physics ticks a second, and how fast the ball comes to the post, in metres per second.
const RIDES := {60: 12.0, 90: 22.0, 120: 32.0}
# The ball always rolls the same way. These are the ways the camera looks.
const VIEWS := {"along the ball's way": Vector3.BACK, "turned round": Vector3.FORWARD,
	"to the left": Vector3.RIGHT, "to the right": Vector3.LEFT}
const FLOOR_Y := 128.0
# The ball starts this long before it reaches the ring of the post, and passes the post this far beside its middle.
const COMES_S := 0.5
const RING_M := 14.0
const BESIDE_M := 5.0
# Shorter than this share of the picture's height, counted from the rim of the ball, a bolt is no sign.
const LEAST_SHARE := 0.1
# It begins at the ball: no further from its middle than this many of its radii.
const AT_BALL := 2.0
const ASTRAY_BEHIND_DEG := 45.0
const ASTRAY_DEG := 10.0
# Another bolt, away from all this, and how long it shows at least.
const OTHER := Vector3(900.0, 0.0, 900.0)
const OTHER_S := 0.3
# Radians a second.
const SWINGS := 7.5
const MOST_OF_FALL := 0.5
const GONE_S := 0.5
const AFTER_S := 1.2
const IDLE_S := 2.0
# A run whose bolt is never delivered, or whose Warden never lands, ends here.
const LIMIT_S := 4.0

var t := T.new("bolt_holds_warden_test")
var spec := {}


# The run, its flow and its ground, as far as the storm asks for them.
class Summit extends Node3D:
	var events := Events.new()
	var player := Ball.new()
	var beacon := Vector2(0, 470)
	var gate_slots: Array[Dictionary] = [{"at": Vector2(0, 574)}]
	var contraptions := {}
	var calm := false
	var destructibles: Node = null
	var warden: Warden
	var ctx := self
	var flow := self
	var run := self
	var terrain := self

	func height(_x: float, _z: float) -> float:
		return FLOOR_Y

	func drop_point(x: float, z: float, over: float) -> Vector3:
		return Vector3(x, FLOOR_Y + over, z)

	func map() -> Summit:
		return self

	func park_rows(_stage: int) -> Node3D:
		return null

	func stage() -> int:
		return STAGE

	func in_stage() -> bool:
		return true

	func alive() -> bool:
		return true

	func warden_chunk_loose() -> bool:
		return false


# The game's ring, which also tells where in the picture the bolts are that it draws next: two points each.
class Ring extends StrikeRing:
	func bolts() -> PackedVector2Array:
		var points := PackedVector2Array()
		if is_visible_in_tree():
			for point in _lines:
				var _more := points.append(point + position)
		return points


# Has the ring follow every picture, as the HUD does, once all in it have taken their places, and judges what it draws.
class Watch extends Node:
	var lens: Camera3D
	var world: Summit
	var field: Field
	var ring := Ring.new()
	# One row a picture: the seconds since the start, pieces left, whether a bolt is on the ball, how
	# many bolts are drawn, wherever they lead, and how long the one from the ball to him is.
	var rows: Array[Dictionary] = []
	var now_s := 0.0
	# Until when the ball had its bolt.
	var held_until := INF
	var _way := Vector2.ZERO

	func _init() -> void:
		process_priority = 1000

	func _process(delta: float) -> void:
		now_s += delta
		ring.track(lens, world.player.shown_position(), field)
		var drawn := ring.bolts()
		var away := PackedVector2Array()
		var disc := lens.unproject_position(world.player.shown_position())
		for point in drawn:
			var _more := away.append(disc * 2.0 - point)
		if field.carry.seconds_left() > 0.0:
			held_until = now_s
		rows.append({"s": now_s, "left": world.warden.chunks_left(), "held": field.carry.seconds_left() > 0.0,
			"bolts": drawn.size() >> 1, "long": to_warden(drawn), "away": to_warden(away),
			"turned": _turned(drawn, disc) / delta})

	# How far the bolt of a ball that holds a Warden behind the lens has turned since the last picture.
	func _turned(drawn: PackedVector2Array, disc: Vector2) -> float:
		var was := _way
		_way = Vector2.ZERO
		if held_until < now_s and not drawn.is_empty() and not lens.is_position_behind(world.player.shown_position()):
			_way = disc.direction_to(drawn[1])
		if was == Vector2.ZERO or _way == Vector2.ZERO or not lens.is_position_behind(world.warden.global_position):
			return 0.0
		return absf(was.angle_to(_way))

	# How much of a bolt from the ball towards the Warden is in the picture beyond the ball's rim, as a share of the picture's
	# height. 0 when there is none.
	func to_warden(lines: PackedVector2Array) -> float:
		var picture := lens.get_viewport().get_visible_rect()
		var frame := PackedVector2Array([picture.position, Vector2(picture.end.x, picture.position.y), picture.end,
			Vector2(picture.position.x, picture.end.y)])
		var ball := world.player.shown_position()
		if lens.is_position_behind(ball):
			return 0.0
		var disc := lens.unproject_position(ball)
		var wide := lens.unproject_position(ball + lens.global_basis.x * Tuning.RADIUS).distance_to(disc)
		var way := lens.unproject_position(world.warden.global_position) - disc
		var astray := ASTRAY_DEG
		if lens.is_position_behind(world.warden.global_position):
			# Behind the lens there is no place in the picture. The player reads the way as on a map: ahead is up, behind is down.
			var seen := world.warden.global_position - lens.global_position
			way = Vector2(seen.dot(lens.global_basis.x), seen.dot(lens.global_basis.z.slide(Vector3.UP).normalized()))
			astray = ASTRAY_BEHIND_DEG
		var most := 0.0
		for i in range(0, lines.size(), 2):
			for part: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(lines.slice(i, i + 2), frame):
				var from := part[0]
				var to := part[part.size() - 1]
				if to.distance_to(disc) < from.distance_to(disc):
					from = to
					to = part[0]
				if from.distance_to(disc) <= wide * AT_BALL and absf(way.angle_to(to - from)) <= deg_to_rad(astray):
					most = maxf(most, to.distance_to(disc) - wide)
		return most / picture.size.y


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	root.size = PICTURE
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var landmark: Dictionary = park.landmark
	var row: Dictionary = landmark.warden
	spec = row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": STAGE, "hp": 1400.0, "variant": "choir"})
	var ring := Ring.new()
	var lens := ChaseCamera.new()
	var _ok := t.check("the ring follows the ball after the lens has moved", ring.process_priority > lens.process_priority,
		"%d and %d" % [ring.process_priority, lens.process_priority])
	ring.free()
	lens.free()
	var rate := Engine.physics_ticks_per_second
	for hz: int in RIDES:
		Engine.physics_ticks_per_second = hz
		var pace: float = RIDES[hz]
		for view: String in VIEWS:
			var look: Vector3 = VIEWS[view]
			_delivered("%d Hz, %d m/s, view %s" % [hz, pace, view], await _ride(look, pace, true, false))
		_idle("%d Hz, no bolt on the ball" % hz, await _ride(Vector3.BACK, pace, false, false), false)
		_idle("%d Hz, a bolt on the ball that passes the post by" % hz, await _ride(Vector3.BACK, pace, true, true), true)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _delivered(id: String, rows: Array[Dictionary]) -> void:
	var torn := -1
	var broke := -1
	for i in range(1, rows.size()):
		if torn < 0 and rows[i - 1].held and not rows[i].held:
			torn = i
		if broke < 0 and rows[i].left < rows[i - 1].left:
			broke = i
	if not t.check(id + ": the bolt is delivered and a piece breaks later", torn > 0 and broke > torn, "pictures %d and %d" % [torn, broke]):
		return
	var seen := 0
	for i in range(torn, broke):
		seen += int(_shows(rows[i]))
	var share := float(seen) / (broke - torn)
	var broke_s: float = rows[broke].s
	var torn_s: float = rows[torn].s
	var _ok := t.check(id + ": the bolt runs from the ball to him as the piece breaks", _shows(rows[broke]),
		"%.2f of the picture's height, want %.1f" % [rows[broke].long, LEAST_SHARE])
	_ok = t.check(id + ": and for most of the fall", share > MOST_OF_FALL,
		"%.0f %% of %.2f s, want over %.0f %%" % [share * 100.0, broke_s - torn_s, MOST_OF_FALL * 100.0])
	if _shows(rows[broke]):
		_ok = t.check(id + ": plant: one that leaves him does not count", rows[broke].away == 0.0, "%.2f" % rows[broke].away)
	var most := 0.0
	for row: Dictionary in rows.slice(torn + 1, broke):
		most = maxf(most, row.turned)
	_ok = t.check(id + ": while he is behind the lens it swings round and never jumps", most <= SWINGS, "%.1f radians a second, want %.1f" % [most, SWINGS])
	var last_s := 0.0
	for row: Dictionary in rows.slice(broke):
		var row_s: float = row.s
		if row.bolts > 0:
			last_s = row_s - broke_s
	_ok = t.check(id + ": it is gone soon after he lies", last_s <= GONE_S, "last seen %.2f s after, want %.1f" % [last_s, GONE_S])


func _idle(id: String, rows: Array[Dictionary], held: bool) -> void:
	# The post calls a ball that carries a bolt with bolts of its own. Without one there is none at all so early.
	var seen := rows.filter(func(row: Dictionary) -> bool: return row.long > 0.0 or not held and row.bolts > 0).size()
	var last: Dictionary = rows.back()
	var _ok := t.check(id + ": nothing is delivered", last.held == held and last.left == rows[0].left, str(last))
	_ok = t.check(id + ": no bolt hangs between ball and Warden", seen == 0, "%d of %d pictures" % [seen, rows.size()])


func _shows(row: Dictionary) -> bool:
	return row.long >= LEAST_SHARE


# One ride past the post he sits on, with a bolt on the ball or without, through the ring of the post or outside it.
func _ride(look: Vector3, pace: float, bolt: bool, wide: bool) -> Array[Dictionary]:
	var world := Summit.new()
	root.add_child(world)
	world.add_child(world.events)
	_floor(world)
	var tuning := Tuning.new()
	var path: Array = spec.path
	var post: Array = path[0]
	var post_x: float = post[0]
	var post_z: float = post[2]
	var beside := BESIDE_M if not wide else RING_M + BESIDE_M
	var from := Vector3(post_x - beside, FLOOR_Y + Tuning.RADIUS, post_z - RING_M - pace * COMES_S)
	var player := world.player
	world.add_child(player)
	player.setup(tuning, world.events, from)
	player.source = Intent.Scripted.new()
	var camera := ChaseCamera.new()
	world.add_child(camera)
	camera.setup(player, tuning)
	var arena := Node3D.new()
	world.add_child(arena)
	world.warden = Warden.new()
	arena.add_child(world.warden)
	world.warden.setup(player, world, arena, func() -> bool: return true, 1.0, spec.duplicate(true))
	var field := Field.new()
	world.add_child(field)
	field.setup(world, [])
	var watch := Watch.new()
	watch.lens = camera.cam
	watch.world = world
	watch.field = field
	var layer := CanvasLayer.new()
	world.add_child(layer)
	layer.add_child(watch.ring)
	await physics_frame
	await physics_frame
	if bolt:
		var _took: Variant = field.carry.take()
	world.events.warden_engaged.emit(STAGE)
	player.reset_to(from, Vector3.BACK * pace)
	camera.snap(look)
	world.add_child(watch)
	var other_s := 0.0
	var ends_s := IDLE_S if wide or not bolt else LIMIT_S
	var whole := world.warden.chunks_left()
	var thrown := -1.0
	while watch.now_s < ends_s:
		await process_frame
		# Another bolt flashes in the middle of the fall, as the storm's own do.
		if bolt and not wide and thrown < 0.0 and watch.now_s - watch.held_until > 0.5:
			thrown = watch.now_s
			field.relay.bolt.emit(OTHER, OTHER + Vector3.UP)
		if thrown >= 0.0 and OTHER in field.arcs:
			other_s = watch.now_s - thrown
		if world.warden.chunks_left() < whole:
			whole = 0
			ends_s = watch.now_s + AFTER_S
	if thrown >= 0.0:
		var _ok := t.check("another bolt in the same second keeps its own time", other_s >= OTHER_S, "%.2f s, want %.2f" % [other_s, OTHER_S])
	var rows := watch.rows
	world.queue_free()
	await process_frame
	await process_frame
	return rows


func _floor(world: Node3D) -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	world.add_child(ground)
	ground.position.y = FLOOR_Y
