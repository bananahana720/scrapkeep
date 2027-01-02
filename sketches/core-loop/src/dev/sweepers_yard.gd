extends "res://src/dev/ground_yard.gd"
# The round with the brush crew in grey cubes: `agent-play.mjs start --ground sweepers`. Key 0 starts the lane again, 9 is the next
# lane, 7 the next seed. The cubes are presentation/sweeper_view.gd, what they do is world/sweepers.gd.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GreatView := preload("res://src/presentation/great_view.gd")
const SweeperView := preload("res://src/presentation/sweeper_view.gd")

# "from" metres behind the crew (below 0: in front of it), "speed" the ball starts with, "passes_s" when the great ball
# comes through, "face" which way they work, "aside" metres off the groove.
const SWEEP_LANES := [
	{"say": "behind them, 15", "at": 720.0, "face": 1, "from": 40.0, "speed": 15.0, "passes_s": 11.0},
	{"say": "behind them, 25", "at": 720.0, "face": 1, "from": 60.0, "speed": 25.0, "passes_s": 9.0},
	{"say": "behind them, 40", "at": 720.0, "face": 1, "from": 90.0, "speed": 40.0, "passes_s": 8.0},
	{"say": "head on, 15", "at": 900.0, "face": -1, "from": -70.0, "speed": 15.0, "passes_s": 11.0},
	{"say": "head on, 25", "at": 900.0, "face": -1, "from": -110.0, "speed": 25.0, "passes_s": 9.0},
	{"say": "head on, 40", "at": 900.0, "face": -1, "from": -150.0, "speed": 40.0, "passes_s": 8.0},
	{"say": "watching from 60 m", "at": 900.0, "face": 1, "from": 14.0, "speed": 0.0, "passes_s": 6.0, "aside": 24.0},
	{"say": "onto the brush, hands off", "at": 760.0, "face": 1, "from": 13.0, "speed": 16.0, "passes_s": 7.0},
]
# They leave the groove about so long before the great ball is there.
const OFF_S := 1.6
# Ground and cubes take the shadow of the great ball, the player's ball does not.
const SHADED := 1 << 11

var crew: Sweepers
var seed_value := 1
var _crew_view: SweeperView


func _lay() -> Array:
	name = "round"
	var rows := super()
	starts = SWEEP_LANES.map(func(_lane: Variant) -> Array: return [Vector3.ZERO, Vector3.FORWARD])
	_rides = SWEEP_LANES.map(func(_lane: Variant) -> Array: return [])
	stone.set_physics_process(false)
	crew = Sweepers.new()
	add_child(crew)
	var _hushed := crew.hushed.connect(func() -> void: _tell("the brush falls silent"))
	var _stepped_off := crew.stepped_off.connect(func() -> void: _tell("STEP OFF, the ball is here in %.2f s" % crew.walk.beat_in(stone.clock)))
	var _stepped_back := crew.stepped_back.connect(func() -> void: _tell("back on"))
	var _swept := crew.swept.connect(func(side: int, closing: float) -> void:
		var velocity: Vector3 = game.player.state.velocity
		_tell("SWEPT to their %s, closing %.0f, ball %.0f" % ["right" if side > 0 else "left", closing, velocity.length()]))
	var _bounced := crew.bounced.connect(func(who: int, closing: float) -> void: _tell("over the head of %d, closing %.0f" % [who, closing]))
	var _broke := crew.broke.connect(func(who: int, velocity: Vector3) -> void: _tell("BROKE %d at %.0f" % [who, velocity.length()]))
	var _tossed := crew.tossed.connect(func() -> void: _tell("tossed off with the brush"))
	var _landed := crew.landed.connect(func(off: float) -> void: _tell("down on the brush, %.1f m from its middle" % off))
	for view in get_children():
		if view is MeshInstance3D:
			PictureLayers.put((view as MeshInstance3D), (view as MeshInstance3D).layers | SHADED)
	GreatView.new().show_signs(stone, _show.hear, game.player.shown_position, height, SHADED)
	_new_crew()
	return rows


func _new_crew() -> void:
	crew.setup(game.player, stone.path, CrewDefs.SWEEPERS, height, CrewDefs.SWEEPERS.stretch[0], CrewDefs.SWEEPERS.stretch[1], seed_value)
	if not crew.walk.fits():
		push_error("the great ball is too slow for the sweepers' stretch")
	if _crew_view != null:
		_crew_view.queue_free()
	_crew_view = SweeperView.new()
	_crew_view.show_crew(crew, _show.hear, game.camera.shake, seed_value)
	for part: VisualInstance3D in _crew_view.find_children("*", "MeshInstance3D", true, false):
		PictureLayers.put(part, part.layers | SHADED)


func _next_ground() -> void:
	pass


func _tell(what: String) -> void:
	print("[crew] %.2f " % stone.clock, what)


func place() -> void:
	works.reset()
	_flight = {}
	var row: Dictionary = SWEEP_LANES[lane]
	crew.reset()
	crew.walk.setup(stone.path, crew.walk.row, CrewDefs.SWEEPERS.stretch[0], CrewDefs.SWEEPERS.stretch[1], row.at, row.face, crew.walk.side)
	# They walk on until it comes, so it is timed for the place where they are then.
	var there: float = row.at + row.face * CrewDefs.SWEEPERS.walk.speed * (row.passes_s - OFF_S)
	stone.clock = fposmod(stone.path.wait_for(stone.path.along(there).at, 0.0) - row.passes_s, stone.path.lap_s())
	stone.now = stone.path.where(stone.clock)
	var spot: Vector3 = stone.path.along(row.at - row.face * row.from).at
	var next: Vector3 = stone.path.along(row.at).at - spot
	var way := Vector3(next.x, 0.0, next.z).normalized()
	if row.has("aside"):
		# On the bank beside them, looking at the place where they will step off, 60 m away.
		spot += way.cross(Vector3.UP) * float(row.aside)
		next = stone.path.along(there).at - spot
		way = Vector3(next.x, 0.0, next.z).normalized()
	spot.y = height(spot.x, spot.z) + Tuning.RADIUS + 0.1
	var player: PlayerBall = game.player
	var speed: float = row.speed
	player.reset_to(to_global(spot), way * speed)
	game.camera.yaw = atan2(-way.x, -way.z)
	game.camera.pitch = -0.16
	_tell("lane %d, seed %d: %s. They work %s" % [lane, seed_value, row.say, crew.manner])


func _physics_process(delta: float) -> void:
	super(delta)
	if works == null or crew == null:
		return
	var down := Input.is_physical_key_pressed(KEY_7)
	if down and not _was.get(KEY_7, false):
		seed_value += 1
		_new_crew()
		place()
	_was[KEY_7] = down
	stone.step(delta)
	crew.step(delta, stone.clock)
