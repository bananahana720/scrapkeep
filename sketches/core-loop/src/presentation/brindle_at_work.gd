extends Node3D

# Stands Brindle at his job in the park that has a row for him and lets him notice the ball.
# Everything here is only to look at. Nothing touches, holds or steers the ball.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Jobs := preload("res://src/core/brindle_jobs.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const BallSense := preload("res://src/combat/ball_sense.gd")
const Coal := preload("res://src/presentation/coal_bucket.gd")
const Figure := preload("res://src/presentation/brindle_figure.gd")
const Hut := preload("res://src/presentation/weigh_hut.gd")
const PaintedProp := preload("res://src/presentation/painted_prop.gd")
const Stand := preload("res://src/presentation/ticket_stand.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const VIEW_END_M := 220.0
const STAND_DEEP_M := 5.0
# The heap lies this far behind the place where his way begins.
const HEAP_M := 1.6
const FURNITURE := {"desk": Stand, "scales": Hut, "coal": Coal}
# His book: the last weight he wrote down, kept from run to run.
const BOOK := "brindle_last_weight"
const FOE_EVERY_S := 0.2
const FLAME := Color("ffc27a")

var ctx
var figure: Figure
var mind: Jobs.Mind
var hut: Hut
var _row := {}
var _stage := -1
var _wanted: Array[String] = []
var _hooked := true
var _met := false
var _walk: Jobs.Walk
var _fight: Jobs.Fight
var _foe := Vector3.INF
var _looks_in := 0.0
var _lamp: Node3D
# Some of his furniture did not load.
var _bare := false
# Never freed with a stage: a light that goes with one takes the renderer down.
var _lantern: OmniLight3D


func setup(context) -> void:
	ctx = context
	name = "BrindleAtWork"
	_lantern = _light()
	add_child(_lantern)
	ctx.events.stage_entered.connect(func(stage: int, _retry: bool): _enter(stage))
	ctx.events.stage_content_cleared.connect(func(_reason: String): _leave())
	if ctx.terrain.is_ready(ctx.terrain.stage):
		_enter(ctx.terrain.stage)


# He is singed only in a run that noted the player left him in his wreck. Without a note he counts as saved.
func _was_hooked() -> bool:
	return not RunFacts.happened(ctx.run, "brindle_hooked=false")


# Shows the other version of him on the spot: coat, moves and ticket.
func set_hooked(hooked: bool) -> void:
	_hooked = hooked
	if figure != null:
		_take_up_work()


func _enter(stage: int) -> void:
	_leave()
	_stage = stage
	_row = Jobs.row(String(ctx.stages.of(stage).map))
	_hooked = _was_hooked()
	_met = false
	if _row.is_empty() or AppShell.headless():
		return
	for path in files(_row):
		if ResourceLoader.exists(path):
			BackgroundLoads.request(path)
			_wanted.append(path)


# Everything he needs for the job of this row.
static func files(row: Dictionary) -> Array[String]:
	return Figure.files() + _furniture_files(row)


static func _furniture_files(row: Dictionary) -> Array[String]:
	return FURNITURE[row.job].files()


func _leave() -> void:
	for path in _wanted:
		BackgroundLoads.drop(path)
	_wanted.clear()
	for child in get_children():
		if child != _lantern:
			child.queue_free()
	if _lantern != null:
		_lantern.visible = false
	figure = null
	hut = null
	_walk = null
	_fight = null
	_lamp = null
	mind = null
	_row = {}


func _exit_tree() -> void:
	_leave()


func _process(delta: float) -> void:
	if not _wanted.is_empty():
		_poll()
	if mind == null:
		return
	visible = ctx.flow.in_play()
	var place := figure.global_position
	var at: Vector3 = ctx.player.shown_position()
	var near := BallSense.sense(at, ctx.player.planar_velocity(), 0.0, place, 0.0, mind.sees_s)
	var metres := Vector2(at.x - place.x, at.z - place.z).length()
	var move := mind.step(delta, near.seconds, near.gap, metres, _fights(delta, place))
	if hut != null and hut.step(delta, at - Vector3(0.0, Tuning.RADIUS, 0.0)):
		move = mind.weighed(_weigh())
	if move != "":
		figure.play(move)
	if move != "" and mind.state == "rise" and visible:
		_tell()
	if _walk != null:
		_go_on(delta)
	figure.gaze.target = _foe if mind.state == "guard" else at
	figure.gaze.attention = mind.attention()


# Whether somebody fights beside him, and where the nearest of them is.
func _fights(delta: float, place: Vector3) -> bool:
	if _fight == null:
		return false
	_looks_in -= delta
	if _looks_in <= 0.0:
		_looks_in = FOE_EVERY_S
		var near: Array[Node3D] = ctx.spawner.spatial_hash.query_nearest_k(place, Jobs.Fight.FAR, 1)
		_foe = near[0].global_position if not near.is_empty() else Vector3.INF
	var metres := Vector2(_foe.x - place.x, _foe.z - place.z).length() if _foe.is_finite() else INF
	return _fight.step(delta, metres)


# On his way with the bucket, the light of the coals with him.
func _go_on(delta: float) -> void:
	_walk.step(delta, mind.state)
	figure.global_transform = Transform3D(Basis(Vector3.UP, _walk.yaw), ctx.terrain.ground_callable(_stage).call(_walk.at.x, _walk.at.y, 0.0))
	_lantern.global_position = _lamp.global_position


# Whoever hands out the lines hears that you are coming by.
func _tell() -> void:
	for moment in Jobs.moments(not _met):
		ctx.events.moment_seen.emit(moment, {"by": "brindle", "place": String(ctx.stages.of(_stage).map)})
	_met = true


# He writes down what the ball really weighs.
func _weigh() -> String:
	var heft: float = ctx.run.heft()
	var entry := hut.weigh(heft, _last_weight())
	if ctx.profile != null:
		ctx.profile.camp_set(BOOK, heft)
	return entry.found


func _last_weight() -> float:
	return float(ctx.profile.camp_get(BOOK, 0.0)) if ctx.profile != null else 0.0


func _poll() -> void:
	for path in _wanted:
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	var got := {}
	for path in _wanted:
		got[path] = BackgroundLoads.take(path)
	_wanted.clear()
	put_to_work(_row, got)


# What did not load. A failed load is an empty object, which Array.has(null) passes over and == null does not.
static func _missing(got: Dictionary, wanted: Array[String]) -> Array[String]:
	return wanted.filter(func(path: String): return got.get(path) == null)


# got: what came of files(row), {path: resource}. Without some of his furniture he stands there with empty paws.
func put_to_work(row: Dictionary, got: Dictionary) -> void:
	_row = row
	var gone := _missing(got, Figure.files())
	if not gone.is_empty():
		push_warning("Brindle is not at work, these files did not load: %s" % ", ".join(gone))
		return
	gone = _missing(got, _furniture_files(_row))
	_bare = not gone.is_empty()
	if _bare:
		push_warning("Brindle stands there without his furniture, these files did not load: %s" % ", ".join(gone))
	var ground: Callable = ctx.terrain.ground_callable(_stage)
	var at: Vector2 = _row.at
	var ahead: Vector2 = (_row.looks_at - at).normalized()
	var place := Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.y)), ground.call(at.x, at.y, 0.0))
	var job: Dictionary = Jobs.JOBS[_row.job]
	figure = Figure.new()
	add_child(figure)
	figure.build(got[Figure.MODEL], _art(got, Figure.ART, Figure.ART_KINDS))
	var furniture
	if _row.job == "scales" and not _bare:
		hut = Hut.new()
		_fight = Jobs.Fight.new()
		add_child(hut)
		hut.global_transform = place
		hut.build(got[Hut.MODEL], _art(got, Hut.ART, PaintedProp.KINDS))
		hut.write(0.0, _last_weight())
		furniture = hut
		place = hut.stand().global_transform
	elif _row.job == "coal" and not _bare:
		var coal := Coal.new()
		coal.build(got[Coal.MODEL], _art(got, Coal.ART, PaintedProp.KINDS))
		figure.add_child(coal)
		_walk = Jobs.Walk.new(at, _row.walks_to, _row.looks_at)
		var behind: Vector2 = at - (_row.walks_to - at).normalized() * HEAP_M
		var heap := coal.heap()
		heap.reparent(self)
		heap.global_position = ground.call(behind.x, behind.y, 0.0)
		furniture = coal
	elif not _bare:
		var stand := Stand.new()
		stand.build(got[Stand.MODEL], _art(got, Stand.ART, PaintedProp.KINDS))
		stand.position = Vector3(0.0, 0.0, -float(job.ahead))
		figure.add_child(stand)
		furniture = stand
		place.basis = _along_ground(ground, place)
	figure.global_transform = place
	if furniture != null:
		_lamp = furniture.lamp()
		_light_up(_lamp.global_position, job.lamp)
		for thing in job.held:
			figure.hold(furniture.find_child(thing, true, false), job.held[thing])
	for view: GeometryInstance3D in figure.find_children("*", "GeometryInstance3D", true, false):
		view.visibility_range_end = VIEW_END_M
	_take_up_work()


# A stand is five metres deep: on a sloping deck it leans along with the ground, or its far end would hang in the air.
func _along_ground(ground: Callable, place: Transform3D) -> Basis:
	var way := -place.basis.z * STAND_DEEP_M * 0.5
	var front: Vector3 = ground.call(place.origin.x + way.x, place.origin.z + way.z, 0.0)
	var back: Vector3 = ground.call(place.origin.x - way.x, place.origin.z - way.z, 0.0)
	return Basis.looking_at(front - back)


func _light_up(at: Vector3, lamp: Dictionary) -> void:
	_lantern.global_position = at
	_lantern.light_energy = lamp.energy
	_lantern.omni_range = lamp.range_m
	_lantern.visible = true


# His one lantern: small, warm, and there to find his face from the road.
func _light() -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = FLAME
	light.light_specular = 0.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	light.distance_fade_length = 15.0
	light.visible = false
	return light


func _art(got: Dictionary, path: String, kinds: Array) -> Dictionary:
	var art := {}
	for kind in kinds:
		art[kind] = got[path % kind]
	return art


func _take_up_work() -> void:
	if _bare or Jobs.JOBS[_row.job].get("free_paws", false):
		figure.empty_handed(_hooked)
	else:
		figure.wear(_hooked)
	mind = Jobs.Mind.new(Jobs.BARE if _bare else Jobs.JOBS[_row.job]["hooked" if _hooked else "singed"], figure.lengths())
	figure.play(mind.moves.work)
