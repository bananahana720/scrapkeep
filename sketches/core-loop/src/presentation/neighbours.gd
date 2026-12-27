extends Node3D

# Everybody who never attacks and answers the ball: the tank floats (float_flock.gd), the wheelbarrow that races it
# (barrow_show.gd) and the workers who score it (pipe_crew_show.gd). Here they get to know the ball, the ground and what is dangerous, and are drawn and heard.

const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const AmbientLife := preload("res://src/presentation/ambient_life.gd")
const BarrowShow := preload("res://src/presentation/barrow_show.gd")
const FloatFlock := preload("res://src/presentation/float_flock.gd")
const Judges := preload("res://src/presentation/judges.gd")
const FreedShow := preload("res://src/presentation/freed_show.gd")
const PipeCrewShow := preload("res://src/presentation/pipe_crew_show.gd")
const PlainShapes := preload("res://src/presentation/plain_shapes.gd")

const LOOK_EVERY_S := 0.15
const SMASH_MPS := 15.0
const VOICES := 3
const SOUND_GAP_S := 0.07
const SOUNDS := {
	"knock": ["res://assets/audio/ambient/weir_keeper_react.wav", -9.0, 1.5],
	"scatter": ["res://assets/audio/ambient/prospector_react.wav", -13.0, 1.35],
	"land": ["res://assets/audio/ambient/weir_keeper_react.wav", -22.0, 2.1],
	"first_swim": ["res://assets/audio/ambient/puddle_toad_react.wav", -9.0, 1.2],
	"climb": ["res://assets/audio/ambient/weir_keeper_react.wav", -19.0, 1.9],
	"shout": ["res://assets/audio/ambient/net_weaver_react.wav", -14.0, 1.5],
	"barrow_start": ["res://assets/audio/ambient/weir_keeper_react.wav", -7.0, 0.7],
	"barrow_jumps": ["res://assets/audio/ambient/weir_keeper_react.wav", -12.0, 0.85],
	"barrow_knock": ["res://assets/audio/ambient/weir_keeper_react.wav", -7.0, 0.95],
	"crew_dive": ["res://assets/audio/ambient/prospector_react.wav", -7.0, 1.2],
	"crew_numbers": ["res://assets/audio/ambient/weir_keeper_react.wav", -9.0, 1.7],
	"crew_rammed": ["res://assets/audio/ambient/weir_keeper_react.wav", -4.0, 0.55],
	"crew_dizzy": ["res://assets/audio/ambient/prospector_react.wav", -10.0, 0.8],
	"crew_gift": ["res://assets/audio/ambient/prospector_call.wav", -8.0, 1.3],
	"judges_heave": ["res://assets/audio/ambient/weir_keeper_react.wav", -6.0, 0.8],
	"judges_up": ["res://assets/audio/ambient/weir_keeper_react.wav", -2.0, 0.6],
	"barrow_splash": ["res://assets/audio/ambient/puddle_toad_react.wav", -7.0, 0.6],
}
const FACTS := {"join": "floats_joined", "scatter": "floats_scattered", "lost": "float_lost", "knock": "float_knocked", "first_swim": "floats_swim",
	"barrow_start": "barrow_starts", "barrow_beaten": "barrow_beaten", "barrow_wins": "barrow_wins",
	"crew_numbers": "crew_scores", "crew_rammed": "crew_rammed", "crew_gift": "crew_pays"}
# What somebody may talk about later.
const MOMENTS := {"join": "floats_joined", "back": "floats_back", "left": "floats_left", "barrow_beaten": "barrow_beaten", "barrow_wins": "barrow_wins",
	"crew_numbers": "crew_scored", "crew_rammed": "crew_rammed", "judges_up": "judges_score"}
# Further off nobody can tell it from the rest of the canal.
const BARROW_FAR_M := 150.0
const CREW_FAR_M := 150.0
const JUDGE_KIND := "weir_keeper"
const JUDGE_SIZE := 1.7
# Whoever comes to the foot of the water this slow or this fast gets their least and their best.
const JUDGE_MPS := Vector2(12.0, 28.0)
const CREW_KIND := "prospector"
# With a machine this near they stay in their pipe, and with the rival this near they only have eyes for it.
const CREW_FIGHT_M := 45.0
const CREW_FIGHT_M_SQ := CREW_FIGHT_M * CREW_FIGHT_M
const CREW_GUEST_M := 60.0
const LOOK_BALL_M_SQ := 45.0 * 45.0
const LOOK_CREW_M_SQ := 50.0 * 50.0
# Their gift is what one light machine leaves behind. It lands this long ahead of the ball, towards the pipe.
const CREW_GIFT := 3.0
const CREW_GIFT_S := 0.9
const CREW_GIFT_ASIDE_M := 3.0

const ROD_M := 0.62
const ROD_DOWN := 1.45
const COPPER := Color(0.36, 0.56, 0.45)
const BRASS := Color(0.74, 0.62, 0.34)
const BAND := Color(1.0, 0.86, 0.5)

var ctx
var flock := FloatFlock.new()

var _views: Array[Node3D] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _look_wait := 0.0
var _sound_wait := 0.0
var _pitch := RandomNumberGenerator.new()
var _enemies := PackedVector3Array()
var _marks: Array[Node] = []
var _freed: FreedShow
var _thanked := false
var _barrow: BarrowShow
var _crew: PipeCrewShow
var _judges: Judges
var _judged := false
var _judges_from := Vector2.ZERO
# How much of their gift the workers of a park have given in this run.
var _crew_gave := {}


func setup(context) -> void:
	ctx = context
	ctx.neighbours = self
	name = "Neighbours"
	ctx.events.run_started.connect(func(_who: String) -> void: _crew_gave.clear())
	ctx.events.stage_entered.connect(func(stage: int, _retry: bool) -> void: _people(stage))
	ctx.events.world_fact.connect(func(kind: String, at: Vector3) -> void:
		if kind == "piece_shattered":
			_smashed(at))
	ctx.events.slammed.connect(func(at: Vector3, _strength: float, _flatness: float) -> void: _smashed(at))
	ctx.events.bumped.connect(func(at: Vector3, _normal: Vector3, speed: float) -> void:
		if speed >= SMASH_MPS:
			_smashed(at))
	ctx.events.enemy_killed.connect(func(_kind: String, at: Vector3, _scrap: int) -> void: _smashed(at))
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
		voice.unit_size = 6.0
		voice.max_distance = 60.0
		add_child(voice)
		_voices.append(voice)
	if ctx.terrain.is_ready(ctx.terrain.stage):
		_people(ctx.terrain.stage)


# True while somebody holds up something the ball should read, until it is past them. Nothing else should cover the
# picture then. The judges on the lake are not in it: they are only there during a ride, which is quiet anyway.
func showing() -> bool:
	return visible and _crew != null and _crew.visible and _crew.crew.showing


# One of the park's own animals to stand somewhere, such as in a cage. Null when its model is not there.
func somebody(kind: String) -> Node3D:
	var path := String(AmbientKinds.row(kind).get("model", ""))
	if not ResourceLoader.exists(path):
		return null
	var body: Node3D = (load(path) as PackedScene).instantiate()
	body.set_meta("kind", kind)
	AmbientLife.prepare(body)
	return body


# A cage broke open. Its body comes out here, from where it sat, and shows itself to the ball. home: for a cage that was
# hanging over a drop, the ring on the ground it hangs from, where they are flung back to.
func let_out(body: Node3D, animator: AnimationPlayer, who: String, home := Vector3.INF) -> void:
	_drop_freed()
	_freed = FreedShow.new()
	_freed.name = "Freed"
	add_child(_freed)
	_thanked = false
	_freed.setup(body, animator, who, ctx.player.shown_position(), ctx.player.state.velocity, _ground(ctx.terrain.stage),
		-ctx.camera.yaw_basis().z)
	if home.is_finite():
		_freed.run.stand_back(home)


# The one who has just been freed, as long as they are about.
func freed() -> FreedShow:
	return _freed


func _drop_freed() -> void:
	if _freed != null:
		_freed.queue_free()
		_freed = null


func _step_freed(delta: float) -> void:
	if _freed == null:
		return
	_freed.step(minf(delta, 0.1), ctx.player.shown_position(), ctx.player.state.velocity)
	if not _thanked and _freed.seen_by(get_viewport().get_camera_3d()):
		_thanked = true
		_thank()
	if _freed.over():
		_drop_freed()


# They say one line, and what they hold up belongs to it. Whoever chooses the lines picks it now and names it.
func _thank() -> void:
	var lines: Node = ctx.get("lines")
	if lines == null:
		ctx.events.moment_seen.emit("cage_thanks", {"by": _freed.who})
	else:
		_freed.says(lines.freed(_freed.who))


func _ground(stage: int) -> Callable:
	var ground: Callable = ctx.terrain.ground_callable(stage)
	return func(x: float, z: float) -> float: return (ground.call(x, z, 0.0) as Vector3).y


func _smashed(at: Vector3) -> void:
	flock.scare(at)


func _people(stage: int) -> void:
	for view in _views:
		view.queue_free()
	_views.clear()
	_drop_freed()
	if _barrow != null:
		_barrow.queue_free()
		_barrow = null
	var map_id := String(ctx.stages.of(stage).map)
	var water := func(at: Vector3) -> float:
		var under: Dictionary = ctx.terrain.material_at(at)
		return float(under["surface_y"]) if under.get("material", "") == "water" else -INF
	var barrow := AmbientKinds.barrow(map_id)
	if not barrow.is_empty():
		_barrow = BarrowShow.new()
		_barrow.name = "Barrow"
		add_child(_barrow)
		_barrow.setup(barrow, ctx.run.run_seed + stage, _ground(stage), water)
	_place_crew(map_id, stage)
	if _judges != null:
		_judges.queue_free()
		_judges = null
	_judged = false
	_judges_from = Vector2.ZERO
	flock.setup(AmbientKinds.floats_in(map_id), ctx.run.run_seed + stage,
		_ground(stage), water,
		AmbientKinds.floats_behind(map_id), AmbientKinds.floats_end(map_id), AmbientKinds.floats_ahead(map_id))
	flock.hurdles = AmbientKinds.floats_hurdles(map_id)
	for tin in flock.tins:
		var view := _block()
		add_child(view)
		_views.append(view)


func _process(delta: float) -> void:
	visible = ctx.flow.in_play() and not ctx.flow.boss_active
	if not visible:
		return
	_sound_wait -= delta
	_step_freed(delta)
	_step_judges(delta)
	_step_crew(delta)
	_step_barrow(delta)
	if _views.is_empty():
		return
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY_S
		_look_out()
	var state = ctx.player.state
	flock.step(minf(delta, 0.1), ctx.player.shown_position(), state.velocity, state.grounded, _enemies, Callable() if _marks.is_empty() else _marked, -ctx.camera.yaw_basis().z, _rival())
	for thing in flock.happened:
		_tell(thing[0], thing[1], thing[2])
	flock.happened.clear()
	for i in _views.size():
		_draw(_views[i], flock.tins[i])


func _step_barrow(delta: float) -> void:
	if _barrow == null:
		return
	var ball: Vector3 = ctx.player.shown_position()
	_barrow.visible = _barrow.race.pos.distance_to(ball) < BARROW_FAR_M
	if not _barrow.visible:
		return
	_barrow.step(minf(delta, 0.1), ball, ctx.player.state.velocity)
	for thing in _barrow.happened:
		_tell("barrow_" + thing[0], thing[1], thing[2])
	_barrow.happened.clear()


func _place_crew(map_id: String, stage: int) -> void:
	if _crew != null:
		_crew.queue_free()
		_crew = null
	var row := AmbientKinds.pipe_crew(map_id)
	var bodies := []
	for i in 0 if row.is_empty() else PipeCrewShow.PEOPLE:
		var body := somebody(CREW_KIND)
		if body == null:
			return
		bodies.append([body, body.find_child("AnimationPlayer", true, false)])
	if bodies.is_empty():
		return
	_crew = PipeCrewShow.new()
	_crew.name = "PipeCrew"
	add_child(_crew)
	_crew.setup(bodies, row, ctx.run.run_seed + stage, _ground(stage))
	_crew.crew.given = _crew_gave.get(map_id, 0.0)


func _step_crew(delta: float) -> void:
	if _crew == null:
		return
	var ball: Vector3 = ctx.player.shown_position()
	var at: Vector3 = _crew.crew.pos
	_crew.visible = at.distance_to(ball) < CREW_FAR_M
	if not _crew.visible:
		return
	_look_wait -= delta if _views.is_empty() else 0.0
	if _views.is_empty() and _look_wait <= 0.0:
		_look_wait = LOOK_EVERY_S
		_look_out()
	var fight := false
	for enemy in _enemies:
		if enemy.distance_squared_to(at) < CREW_FIGHT_M_SQ:
			fight = true
			break
	var rival := _rival()
	var velocity: Vector3 = ctx.player.state.velocity
	_crew.step(minf(delta, 0.1), ball, velocity, not fight, rival if rival.is_finite() and rival.distance_to(at) < CREW_GUEST_M else Vector3.INF)
	for thing in _crew.happened:
		_tell("crew_" + thing[0], thing[1], 1.0)
		if thing[0] == "gift":
			_crew_gave[String(ctx.stages.of(ctx.terrain.stage).map)] = _crew.crew.given
			var aside := (at - ball).slide(velocity.normalized()) * Vector3(1.0, 0.0, 1.0)
			ctx.build.give_cogs(ball + velocity * CREW_GIFT_S + aside.limit_length(CREW_GIFT_ASIDE_M), CREW_GIFT * _crew.crew.gift)
	_crew.happened.clear()


# Three hands on a raft beyond the crest, on the side of the stream the ball is on. They are there from the moment the water has it.
func _step_judges(delta: float) -> void:
	if _judges == null and (_judged or not ctx.flow.ride_carrying()):
		return
	var out: Vector3 = ctx.flow.ride_out()
	var ball: Vector3 = ctx.player.shown_position()
	if _judges == null:
		_judged = true
		var row := AmbientKinds.judges(String(ctx.stages.of(ctx.terrain.stage).map))
		if not row.is_empty():
			_seat_judges(row, out, ball)
	elif out.is_finite():
		_judges.step(minf(delta, 0.1), Judges.way_up(Vector2(out.y - ball.y, out.z - ball.z), _judges_from))
		for thing in _judges.happened:
			_tell("judges_" + thing[0], thing[1], 1.0)
		_judges.happened.clear()


func _seat_judges(row: Dictionary, out: Vector3, ball: Vector3) -> void:
	var bodies := []
	for i in Judges.SPANS.size():
		var body := somebody(JUDGE_KIND)
		if body == null:
			return
		body.scale = Vector3.ONE * JUDGE_SIZE
		bodies.append([body, body.find_child("AnimationPlayer", true, false)])
	var pace: float = ctx.player.state.velocity.length()
	_judges = Judges.new()
	_judges.name = "Judges"
	add_child(_judges)
	_judges.setup(bodies, Judges.verdict(inverse_lerp(JUDGE_MPS.x, JUDGE_MPS.y, pace), ctx.run.run_seed))
	var side := 1.0 if ball.x >= out.x else -1.0
	var deck: float = row["deck_m"]
	var size: float = row["size"]
	_judges_from = Vector2(row["from_m"][0], row["from_m"][1])
	_judges.raft(deck)
	_judges.scale = Vector3.ONE * size
	_judges.position = out + Vector3(side * float(row["at"][0]), deck * size - float(row["water_m"]), float(row["at"][1]))


func _rival() -> Vector3:
	var world = ctx.root.get("world") if ctx.root != null else null
	var rogue = world.get("rogue") if world != null else null
	return rogue.global_position if is_instance_valid(rogue) else Vector3.INF


func _look_out() -> void:
	_enemies.clear()
	var tree := get_tree()
	var enemy_count := tree.get_node_count_in_group("enemy")
	if enemy_count > 0:
		var want_ball := not _views.is_empty()
		var ball: Vector3 = ctx.player.shown_position() if want_ball else Vector3.ZERO
		var want_crew := _crew != null and _crew.visible
		var crew_pos: Vector3 = _crew.crew.pos if want_crew else Vector3.ZERO
		if want_ball or want_crew:
			var spawner = ctx.get("spawner") if ctx != null else null
			var sh = spawner.get("spatial_hash") if spawner != null else null
			var source: Array = sh.all() if (sh != null and sh.size() == enemy_count) else tree.get_nodes_in_group("enemy")
			for node in source:
				if is_instance_valid(node) and node is Node3D and node.is_visible_in_tree() and not (node.has_method("is_dead") and node.is_dead()):
					var p: Vector3 = (node as Node3D).global_position
					if (want_ball and p.distance_squared_to(ball) <= LOOK_BALL_M_SQ) or (want_crew and p.distance_squared_to(crew_pos) <= LOOK_CREW_M_SQ):
						_enemies.append(p)
	_marks.clear()
	if tree.get_node_count_in_group("telegraph") > 0:
		for mark in tree.get_nodes_in_group("telegraph"):
			if mark.has_method("contains"):
				_marks.append(mark)


func _marked(at: Vector3) -> bool:
	for mark in _marks:
		if is_instance_valid(mark) and mark.contains(at):
			return true
	return false


func _tell(what: String, at: Vector3, force: float) -> void:
	if FACTS.has(what):
		ctx.events.world_fact.emit(FACTS[what], at)
	if MOMENTS.has(what):
		ctx.events.moment_seen.emit(MOMENTS[what], {"by": "barrow"} if what.begins_with("barrow_") else {"by": "pipe_crew", "best": _crew.crew.best()} if what.begins_with("crew_") else {"by": "dam_judge", "best": _judges.marks.max()} if what.begins_with("judges_") else {"by": "float", "count": flock.following()})
	if not SOUNDS.has(what) or _sound_wait > 0.0:
		return
	for voice in _voices:
		if voice.playing:
			continue
		var row: Array = SOUNDS[what]
		voice.stream = load(row[0])
		voice.volume_db = row[1] + linear_to_db(clampf(force, 0.1, 1.0))
		voice.pitch_scale = row[2] * _pitch.randf_range(0.9, 1.12)
		voice.position = at
		voice.play()
		_sound_wait = SOUND_GAP_S
		return


func _draw(view: Node3D, tin: FloatFlock.Tin) -> void:
	view.visible = tin.fade > 0.01
	if not view.visible:
		return
	var turned := Basis(tin.spin) * Basis(Vector3.UP, tin.yaw) * Basis(Vector3.BACK, tin.rock)
	var fat := 1.0 - tin.squash * 0.5
	view.transform = Transform3D(turned.scaled_local(Vector3(fat, 1.0 + tin.squash, fat) * maxf(tin.fade, 0.01)), tin.pos)
	(view.get_child(1) as Node3D).basis = Basis.from_euler(Vector3((1.0 - tin.gauge) * -ROD_DOWN + tin.swing.y, 0.0, tin.swing.x))


# A stand-in of plain blocks: ball, seam, rod, valve.
func _block() -> Node3D:
	var root := Node3D.new()
	var ball := SphereMesh.new()
	ball.radius = FloatFlock.RADIUS
	ball.height = FloatFlock.RADIUS * 2.0
	var shell := PlainShapes.piece(ball, COPPER, Vector3.ZERO)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(shell)
	var arm := Node3D.new()
	arm.position = Vector3.UP * FloatFlock.RADIUS * 0.6
	root.add_child(arm)
	var rod := CylinderMesh.new()
	rod.top_radius = 0.022
	rod.bottom_radius = 0.022
	rod.height = ROD_M
	arm.add_child(PlainShapes.piece(rod, BRASS, Vector3.UP * ROD_M * 0.5))
	var valve := BoxMesh.new()
	valve.size = Vector3(0.2, 0.09, 0.09)
	arm.add_child(PlainShapes.piece(valve, BRASS, Vector3.UP * (ROD_M + 0.03)))
	var seam := CylinderMesh.new()
	seam.top_radius = FloatFlock.RADIUS + 0.012
	seam.bottom_radius = FloatFlock.RADIUS + 0.012
	seam.height = 0.1
	root.add_child(PlainShapes.piece(seam, BAND, Vector3.ZERO))
	return root
