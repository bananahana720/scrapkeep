extends "res://src/dev/ground_yard.gd"
# The cart crew in grey cubes on a flat corner and on a slope of the round: `agent-play.mjs start --ground stokers`. Key 0
# starts the lane again, 9 is the next lane, 7 the next seed. What they do is world/stokers.gd, how they look presentation/stoker_view.gd.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const Stokers := preload("res://src/world/stokers.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")

const FLAT := Vector2(660, -660)
const SLOPE := Vector2(-200, 240)
# Where the crew works, which way the cart's line runs, and where the ball comes from: metres off, degrees round from the
# cart's line, speed. On the flat corner the line is as long as the top yard's, on the slope it runs straight down.
const LANES := [
	{"say": "flat, in front, 15", "at": FLAT, "far": 60.0, "round_deg": 0.0, "speed": 15.0},
	{"say": "flat, from the side, 25", "at": FLAT, "far": 80.0, "round_deg": 90.0, "speed": 25.0},
	{"say": "flat, in front, 40", "at": FLAT, "far": 95.0, "round_deg": 0.0, "speed": 40.0},
	{"say": "slope, the cart comes down at you, 15", "at": SLOPE, "far": 70.0, "round_deg": 0.0, "speed": 15.0},
	{"say": "slope, down onto them, 25", "at": SLOPE, "far": 70.0, "round_deg": 180.0, "speed": 25.0},
	{"say": "slope, down after the cart, 12", "at": SLOPE, "far": 45.0, "round_deg": 180.0, "speed": 12.0},
]
const SLOPE_LINE_M := 68.0

var crew: Stokers
var seed_value := 1
var _was_heat := 0.0


func _lay() -> Array:
	name = "round"
	var rows := super()
	starts = LANES.map(func(_lane): return [Vector3.ZERO, Vector3.FORWARD])
	_rides = LANES.map(func(_lane): return [])
	return rows


func _next_ground() -> void:
	pass


func _tell(what: String) -> void:
	print("[crew] ", what)


func _new_crew() -> void:
	if crew != null:
		crew.reset()
		crew.queue_free()
	var row: Dictionary = LANES[lane]
	var way := Vector3(0, 0, -1)
	var mid := Vector3(row.at.x, 0, row.at.y)
	crew = Stokers.new()
	add_child(crew)
	var yard: Dictionary = CrewDefs.PLACES.top_yard
	var half: float = 0.5 * (SLOPE_LINE_M if row.at == SLOPE else yard.from.distance_to(yard.to))
	crew.setup(game.player, works, yard.crew, height, _grounded(mid - way * half), _grounded(mid + way * half), seed_value)
	StokerView.new().show_crew(crew, _show.hear, seed_value)
	crew.braced.connect(func(): _tell("BEHIND THE CART"))
	crew.thrown.connect(func(who, _from, _to, _s): _tell("pot from %d" % who))
	crew.ran_away.connect(func(): _tell("THE CART GETS AWAY"))
	crew.shoved.connect(func(side): _tell("SHOVED %d" % side))
	crew.knocked_over.connect(func(who, velocity): _tell("%d goes over at %.0f" % [who, velocity.length()]))
	crew.tipped.connect(func(_at, _way, closing):
		_tell("TIPPED, closing %.0f, ball %.0f" % [closing, game.player.state.velocity.length()])
		if closing > 0.0:
			game.camera.shake(0.3, 0.3))


func _grounded(at: Vector3) -> Vector3:
	return Vector3(at.x, height(at.x, at.z), at.z)


func place() -> void:
	works.reset()
	_flight = {}
	_new_crew()
	var row: Dictionary = LANES[lane]
	var from := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(row.round_deg)) * float(row.far)
	# The cart starts at the middle of its line and heads for the ball or away from it, as the seed says.
	var spot := _grounded(crew.cart_at + from) + Vector3.UP * (Tuning.RADIUS + 0.1)
	var way := Vector3(-from.x, 0.0, -from.z).normalized()
	game.player.reset_to(to_global(spot), way * row.speed)
	game.camera.yaw = atan2(-way.x, -way.z)
	game.camera.pitch = -0.16
	_tell("lane %d, seed %d: %s" % [lane, seed_value, row.say])


func _physics_process(delta: float) -> void:
	super(delta)
	if works == null or crew == null:
		return
	var down := Input.is_physical_key_pressed(KEY_7)
	if down and not _was.get(KEY_7, false):
		seed_value += 1
		place()
	_was[KEY_7] = down
	crew.step(delta)
	if works.glow.value > 0.3 and _was_heat <= 0.3:
		_tell("GLOWING")
	_was_heat = works.glow.value
