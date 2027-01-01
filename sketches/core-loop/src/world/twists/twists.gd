extends Node3D
# Things that tempt the ball into a worse spot in the middle of a park. Each is self-contained and starts from call_up(),
# which lays it on open ground in front of the ball. In a normal run none appears unless the game was started with FLAG:
# then both stand beside the scrap trail of every park.

const AppShell := preload("res://src/core/app_shell.gd")
const ShortFuse := preload("res://src/world/twists/short_fuse.gd")
const WalkingShots := preload("res://src/world/twists/walking_shots.gd")
const ForkedShots := preload("res://src/world/twists/forked_shots.gd")
const OpenGround := preload("res://src/world/twists/open_ground.gd")
const FLAG := "--twists"
const NODE := "Twists"
# How far along the scrap trail each stands in a run started with FLAG.
const ALONG_M := {"short_fuse": 170.0, "walking_shots": 420.0}
const ALONG_STEP_M := 30.0
const APART_M := 40.0

var ctx
var fuse: ShortFuse
var shots: WalkingShots
# The second version of each, to be compared with the first.
var quick_fuse: ShortFuse
var forked: ForkedShots
# Seconds until each is tried again, for those that still have no place.
var _later := {}


static func wanted() -> bool:
	return AppShell.has_flag(FLAG)


# The one owner in this game, made when somebody first asks for it.
static func of(ctx_ref) -> Node3D:
	var there: Node3D = ctx_ref.root.get_node_or_null(NODE)
	if there == null:
		there = (load("res://src/world/twists/twists.gd") as GDScript).new()
		there.name = NODE
		ctx_ref.root.add_child(there)
		there.setup(ctx_ref)
	return there


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	fuse = ShortFuse.new()
	shots = WalkingShots.new()
	quick_fuse = ShortFuse.new()
	quick_fuse.gives_time = false
	forked = ForkedShots.new()
	for twist: Node3D in [fuse, shots, quick_fuse, forked]:
		add_child(twist)
		twist.setup(ctx)
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): clear())
	ctx.events.flow_changed.connect(func(_state: String):
		if not open():
			clear())
	ctx.events.warden_engaged.connect(func(_stage: int): clear())
	ctx.events.player_died.connect(clear)
	set_physics_process(false)
	if wanted():
		ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): lay_out.call_deferred())


func clear() -> void:
	fuse.clear()
	shots.clear()
	quick_fuse.clear()
	forked.clear()


func open() -> bool:
	return ctx.flow.in_stage() and ctx.flow.state != ctx.flow.LAUNCH and ctx.run.alive() and not ctx.flow.big_fight_on()


# Lays the twist in front of the ball. Returns why not, or "" when it stands.
func call_up(id: String) -> String:
	if not open():
		return "only while rolling through a park, outside a Warden's fight"
	var twist = _of(id)
	if twist == null:
		return "no twist '%s'" % id
	var way: Vector3 = ctx.player.planar_velocity()
	if way.length() < 4.0:
		way = ctx.player.held_heading()
	var found := OpenGround.ahead(self, ctx.terrain, ctx.player.shown_position(), way, twist.need())
	return "" if _lay(twist, found) else "no open ground here, roll on and try again"


func _of(id: String):
	return {"short_fuse": fuse, "walking_shots": shots, "quick_fuse": quick_fuse, "forked_shots": forked}.get(id)


func _lay(twist, way: Array[Dictionary]) -> bool:
	if way.is_empty():
		return false
	twist.lay(way)
	return true


# In a run started with FLAG. A park with a scrap trail has both beside it from the start; in one without, each comes up
# far in front of the ball once it has rolled for a while.
func lay_out() -> void:
	clear()
	_later.clear()
	set_physics_process(true)
	var trail: Dictionary = ctx.terrain.scrap_trail(ctx.flow.stage())
	for id: String in ALONG_M:
		if trail.is_empty() or not _lay_along(id, trail["points"]):
			_later[id] = float(ALONG_M[id]) / 14.0


func _lay_along(id: String, points: PackedVector2Array) -> bool:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	for i in ceili(length / ALONG_STEP_M):
		# Past the end of the trail it goes on from the start.
		var here := OpenGround.along(points, fposmod(ALONG_M[id] + i * ALONG_STEP_M, length))
		if here.is_empty():
			continue
		var way := Vector3(here.way.x, 0.0, here.way.y)
		var found := OpenGround.ahead(self, ctx.terrain, Vector3(here.at.x, 0.0, here.at.y), way, _of(id).need())
		if fuse.state != "" and found.any(func(point: Dictionary) -> bool: return point.at.distance_to(fuse.plan().at) < APART_M):
			continue
		if _lay(_of(id), found):
			return true
	return false


func _physics_process(delta: float) -> void:
	for id: String in _later.keys():
		_later[id] -= delta
		if _later[id] <= 0.0:
			_later[id] = 1.0
			if call_up(id) == "":
				_later.erase(id)
