extends "res://src/dev/heat_yard.gd"
# Drives a park's ground before it is a park: `agent-play.mjs start --ground <name>` lays the heights (801 x 801, 2 m apart)
# and what stands on them (<name>.json) in the sky above the first park. "climb" is the last fight as the game has it and
# "round" the great track; others may lie as plain floats in artifacts/local/grounds. Key 8 goes on to the next ground, key 7
# to the next phase of a fight, key 5 to the end of the climb.

const GreatBall := preload("res://src/world/great_ball.gd")
const FightHand := preload("res://src/dev/fight_hand.gd")
const GreatFight := preload("res://src/presentation/great_fight.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GreatShow := preload("res://src/presentation/great_show.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const KEPT := "res://src/dev/grounds/"
const PLACES: Array[String] = ["res://assets/grounds/", KEPT, "res://../../artifacts/local/grounds/"]
const EVERYWHERE := Rect2(-GreatGround.HALF, -GreatGround.HALF, 2.0 * GreatGround.HALF, 2.0 * GreatGround.HALF)
const GRIND_EVERY_S := 1.1
const UNDER_M := 3.0
# From the start of the way in to the crossing, less a moment, so that it is seen coming.
const CROSS_S := 8.1

var ground: GreatGround
var stone: GreatBall
var fight: GreatFight
var _show: GreatShow
var _hand: FightHand
var _grind_in := 0.0
var _rides := []


func height(x: float, z: float) -> float:
	return ground.height(x, z)


func _build() -> void:
	var plan := _open_ground()
	if not plan.has("bout"):
		super()
		return
	fight = GreatFight.new()
	add_child(fight)
	fight.setup(game.player, game.camera, game.audio(), ground, plan)
	works = fight.works
	game.events.heat_laid.emit(works)
	_hand = FightHand.new(game, fight)


func _open_ground() -> Dictionary:
	global_position = Vector3(0, UP_M + 260.0, 0)
	print("[heat] ground ", name)
	var file: String = _all_grounds()[String(name)]
	ground = GreatGround.new()
	ground.land = GreatGround.read(file)
	add_child(ground)
	for corner in GreatGround.tiles(EVERYWHERE):
		ground.lay(GreatGround.make(ground.land, corner))
	return _plan_of(file.get_basename() + ".json")


static func _plan_of(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(file))


func _lay() -> Array:
	return _stand(_plan_of(_all_grounds()[String(name)].get_basename() + ".json"))


# What stands and rolls on the ground, from its plan.
func _stand(plan: Dictionary) -> Array:
	starts = []
	_rides = []
	for id in plan.lines:
		_rides.append(plan.lines[id].get("ride", []))
		var a: Array = plan.lines[id].pts[0]
		var b: Array = plan.lines[id].pts[1]
		var way := Vector3(b[0] - a[0], 0, b[1] - a[1]).normalized()
		starts.append([Vector3(a[0], height(a[0], a[1]) + 1.3, a[1]), way])
	if plan.has("round"):
		_roll(plan.round)
	return HeatWorks.rows_of(plan)


# Every ground by its name, and where its heights are.
static func _all_grounds() -> Dictionary:
	var out := {}
	for place in PLACES:
		for file in DirAccess.get_files_at(ProjectSettings.globalize_path(place)):
			if file.get_extension() in ["heights", "f32"] and not out.has(file.get_basename()):
				out[file.get_basename()] = place + file
	return out


func _next_ground() -> void:
	var all := _all_grounds().keys()
	for child in get_children():
		if child != _sky:
			child.queue_free()
	works = null
	stone = null
	fight = null
	lane = 0
	name = all[(all.find(String(name)) + 1) % all.size()]
	await get_tree().process_frame
	_build()
	place()


func _roll(rows: Array) -> void:
	stone = GreatBall.new()
	add_child(stone)
	stone.setup(game.player, rows.map(func(q): return [q[0], q[2], q[1], q[3]]))
	stone.struck.connect(func(v):
		print("[heat] STRUCK at ", to_local(game.player.shown_position()).round())
		_throw(v))
	_show = GreatShow.new()
	add_child(_show)
	_show.setup(game.player, game.camera, game.audio())
	_show.dress(stone.body())
	stone.knocked.connect(_show.knock)
	stone.body().let_go.connect(func(v):
		print("[heat] LET GO %.0f on, %.0f up" % [Vector2(v.x, v.z).length(), v.y])
		_throw(v))


func place() -> void:
	if fight != null:
		_hand.put(fight.start(fight.phase), 14.0)
		return
	super()
	if stone == null:
		return
	var here: Vector3 = starts[lane][0]
	var ride: Array = _rides[lane]
	if ride.is_empty():
		# It passes the crossing just before a ball that comes straight down the way in.
		stone.clock = fposmod(stone.path.wait_for(Vector3(0, 0, -345), 0.0) - CROSS_S, stone.path.lap_s())
		return
	# Beside it or behind it, already as fast as it is.
	stone.clock = stone.path.wait_for(here, 0.0)
	stone.now = stone.path.where(stone.clock)
	var way: Vector3 = stone.now.way
	var at: Vector3 = stone.path.where(maxf(0.0, stone.clock - ride[0] / stone.now.speed)).at + Vector3.UP.cross(way).normalized() * ride[1]
	at.y = height(at.x, at.z) + Tuning.RADIUS + 0.1
	_put([to_global(at), way], stone.now.speed)


func _put(at: Array, speed: float) -> void:
	var way: Vector3 = at[1]
	game.player.reset_to(at[0], way * speed)
	game.camera.yaw = atan2(-way.x, -way.z)


func _physics_process(delta: float) -> void:
	super(delta)
	if fight != null:
		_hand.step()
	elif stone != null:
		_keep_up()


# Whoever is pressed through the ground comes up again on the spot, as fast as they were.
func _keep_up() -> void:
	var at: Vector3 = to_local(game.player.shown_position())
	var top := height(at.x, at.z)
	if absf(at.x) > GreatGround.HALF or absf(at.z) > GreatGround.HALF or at.y > top - UNDER_M:
		return
	print("[heat] UNDER THE GROUND at ", at.round())
	var v: Vector3 = game.player.state.velocity
	game.player.reset_to(to_global(Vector3(at.x, top + Tuning.RADIUS + 0.3, at.z)), Vector3(v.x, 0.0, v.z))


func _process(delta: float) -> void:
	super(delta)
	if stone == null or works == null:
		return
	var gap := clampf(stone.now.speed * 1.3, 11.0, 60.0)
	_show.mate.global_position = to_global(stone.path.where(maxf(0.0, stone.clock - gap / maxf(stone.now.speed, 1.0))).at + Vector3.UP * 1.2)
	_grind_in -= delta
	if _grind_in <= 0.0 and stone.centre().distance_to(game.player.shown_position()) < 90.0:
		_grind_in = GRIND_EVERY_S
		_show.hear(stone.centre(), -4.0, clampf(0.5 + stone.now.speed / 80.0, 0.5, 1.1), "rock_grind_dust_hiss")
