extends SceneTree
# smoke: solo (three whole games at once, at 60, 90 and 120 Hz)
# guards: src/world/smash_show.gd _model

# The groups of things to smash on the Islands. On the middle deck eight warp frames take nothing off a fast ball, and
# once they are gone the net loom stands still and the floor in front of it opens for good. The net throws you back out
# of the hole, spilt dye is slick, and a retry finds everything whole. On the other decks the wind takes the screens,
# spools roll ahead of the ball, a veil falls after three cloths, and a deck without its weights rises into a ramp.
# At 60, 90 and 120 Hz.
# PLANT --hz=90 --part=decks --plant-kerb -> [and keeps its speed, but for the climb]: a kerb of half a metre lies across the ramp

const Destructibles := preload("res://src/world/destructibles.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const SmashGroups := preload("res://src/world/smash_groups.gd")
const SmashShow := preload("res://src/world/smash_show.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Shares := preload("res://tests/support/shares.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const RATES := [60, 90, 120]
const FRAMES := "loom_frames"
const DYE := "loom_dye"
const CURTAIN := "loom_curtain"
const SLOT := "loom_slot"
const NEST := "loom_nets"
const SCREENS := "lookout_screens"
const SPOOLS := "halt_spools"
const CLOTHS := "fin_cloths"
const BASKETS := "quay_baskets"
const KITES := "roost_deck_kites"
# Off the straight line through a thing.
const GRAZE_DEG := 65.0
# Each file plays one part, at every rate.
const SHARES := {"smash_groups_test": ["loom"], "smash_groups_decks_test": ["decks"], "smash_groups_light_test": ["light"], "smash_groups_lid_test": ["lid"]}
const PARTS := ["loom", "decks", "light", "lid"]

var _t := T.new(Shares.suite(self))
var _g
var _hz := 0
var _part := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
		if arg.begins_with("--part="):
			_part = arg.trim_prefix("--part=")
	if _hz == 0:
		_compare.call_deferred()
	else:
		_play.call_deferred()


func _compare() -> void:
	Shares.check_whole(_t, SHARES, PARTS)
	var known := SmashGroups.PIECES.keys()
	_t.check("the row rules and the groups know the same pieces", known == ParkSchema.SMASH_PIECES, str(known))
	var base := OS.get_user_data_dir().path_join("smash-groups-%d" % OS.get_process_id())
	var jobs := []
	for hz: int in RATES:
		for part: String in SHARES[Shares.suite(self)]:
			jobs.append({"script": "res://tests/smash_groups_test.gd", "home": base.path_join("%s-%d" % [part, hz]), "fps": 15, "args": ["--hz=%d" % hz, "--part=" + part]})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 240.0):
		var label: String = " ".join(jobs[i]["args"])
		for line in String(result["log"]).split("\n"):
			if "-> FAIL" in line or "SCRIPT ERROR" in line or line.begins_with("SMASH "):
				print(label, " ", line)
		_t.check(label, result["code"] == 0 and not result["timed_out"])
		i += 1
	ChildRuns.remove_tree(base)
	quit(_t.verdict())


func _play() -> void:
	seed(1)
	Engine.physics_ticks_per_second = _hz
	StageLocks.active = false
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	await _enter(false)
	if _part == "decks":
		await _decks()
	elif _part == "light":
		await _light()
	elif _part == "lid":
		await _lid()
	else:
		await _loom()
	quit(_t.verdict())


func _rows() -> Array:
	return SmashGroups.rows_of(_g.ctx.terrain.map())


func _nothing_refused() -> void:
	var missing: Array[String] = []
	var pieces: Destructibles = _g.ctx.destructibles
	for row: Dictionary in _rows():
		var spots: Array = row["at"]
		for i in spots.size():
			var id := SmashGroups.piece_id(String(row["id"]), i)
			if not pieces.has_piece(id):
				missing.append(id)
	_t.check("nothing was refused its place", missing.is_empty(), str(missing))


func _loom() -> void:
	var groups = _g.world.smash_groups
	_t.check("all eight frames stand", groups.left_in(FRAMES) == 8)
	_nothing_refused()
	_lies_flush()

	var over := await _roll(Vector2(6, 52), Vector2(1, 0), 40.0, 64.0)
	var solid := await _roll(Vector2(9, 24), Vector2(1, 0), 40.0, 64.0)
	_t.check("the lid carries a ball across without a step", over["reached"] and over["kept"] > solid["kept"] - 0.01 and over["high"] < 0.12, "%s against %s" % [over, solid])

	var beside := await _roll(Vector2(66, -74), Vector2(0, 1), 50.0, 122.0)
	var through := await _roll(Vector2(0, -74), Vector2(0, 1), 50.0, 122.0)
	print("SMASH beside the frames ", beside, " through them ", through)
	_t.check("a fast ball goes through all eight", groups.left_in(FRAMES) == 0, "%d left" % groups.left_in(FRAMES))
	_t.check("and keeps its speed", through["reached"] and through["kept"] > beside["kept"] - 0.03, "%s against %s" % [through, beside])
	_t.check("the curtain behind them parts for it and stays up", groups.left_in(CURTAIN) == 2)
	_t.check("the net loom stands still", not _g.world.director.home_live(NEST))
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	_t.check("the floor in front of it is open", groups.is_open(SLOT))

	var back := await _drop(Vector2(38, 52))
	print("SMASH out of the hole ", back)
	_t.check("the net throws a ball back out of the hole onto the deck", back["out"] and back["seconds"] < 12.0, str(back))

	var clear := await _roll(Vector2(20, 22), Vector2(0, 1), 30.0, 24.0)
	var post := await _roll(Vector2(4.65, 22), Vector2(0, 1), 30.0, 24.0)
	print("SMASH beside the curtain ", clear, " into its post ", post)
	_t.check("a post of the curtain gives way", groups.left_in(CURTAIN) == 1)
	_t.check("and takes nothing off the ball", post["reached"] and post["kept"] > clear["kept"] - 0.03, "%s against %s" % [post, clear])

	var dry := await _roll(Vector2(-40, 36), Vector2(0, 1), 18.0, 36.0)
	var wet := await _roll(Vector2(-7, 35), Vector2(0, 1), 18.0, 45.0)
	print("SMASH dry ", dry, " wet ", wet)
	_t.check("a vat gives way", groups.left_in(DYE) < 5)
	_t.check("the dye is slick", wet["speed"] > dry["speed"] + 3.0, "%.1f against %.1f m/s" % [wet["speed"], dry["speed"]])

	await _enter(true)
	groups = _g.world.smash_groups
	_t.check("a retry finds everything whole", groups.left_in(FRAMES) == 8 and groups.left_in(DYE) == 5 and groups.left_in(CURTAIN) == 2 and not groups.is_open(SLOT))
	_t.check("and dry", _g.world.contraptions[STAGE].glazes.all(func(g: Dictionary) -> bool: return not g.has("spilt")))


func _lid() -> void:
	var groups: SmashGroups = _g.world.smash_groups
	for i in 3:
		await _roll(Vector2(38, 30), Vector2(0, 1), 36.0, 44.0)
	_t.check("ramming the loom itself breaks it", _g.ctx.destructibles.state_of("camp_" + NEST) == "shattered")
	_t.check("and opens the floor too", groups.is_open(SLOT))

	await _enter(true)
	await _rides_the_lid()


# A ball that lies on the floor as it opens is still carried while the floor tips, and rolls off with it.
func _rides_the_lid() -> void:
	var groups = _g.world.smash_groups
	_g.player.source.hold = {}
	_g.player.reset_to(Vector3(38.0, _g.ctx.terrain.height(18.0, 52.0) + 1.5, 52.0), Vector3.ZERO)
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	var deck: float = _g.player.ball_position().y
	groups.nest_broken(NEST)
	var carried := 0.0
	var rolled := 0.0
	while not groups.is_open(SLOT) and carried < 3.0:
		await physics_frame
		carried += 1.0 / Engine.physics_ticks_per_second
		rolled = Vector2(_g.player.state.velocity.x, _g.player.state.velocity.z).length()
	_t.check("the floor carries for about 0.6 s as it opens", carried > 0.5 and carried < 0.8, "%.2f s" % carried)
	_t.check("the ball rolls off with it", rolled > 1.0 and _g.player.ball_position().y > deck - 5.0, "%.1f m/s, %.1f m down" % [rolled, deck - _g.player.ball_position().y])
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	_t.check("and then it falls", _g.player.ball_position().y < deck - 10.0, "%.1f m down" % (deck - _g.player.ball_position().y))


func _decks() -> void:
	var groups = _g.world.smash_groups
	_nothing_refused()
	_cloth_bounds()
	var screens := await _roll(Vector2(0, -694), Vector2(0, 1), 30.0, 44.0)
	_t.check("the wind takes all the screens once two are gone", groups.left_in(SCREENS) == 0, "%d left" % groups.left_in(SCREENS))
	_t.check("and the ball goes on", screens["reached"] and screens["kept"] > 0.8, str(screens))

	var spools := await _roll(Vector2(0, -478), Vector2(0, 1), 40.0, 60.0)
	var ball: Vector3 = _g.player.ball_position()
	var ahead := 0
	for at: Vector3 in groups.loads().places():
		ahead += int(at.z > ball.z)
	print("SMASH spools ", spools, " %d of %d ahead of the ball" % [ahead, groups.loads().rolling()])
	_t.check("the spools are knocked loose", groups.left_in(SPOOLS) <= 2, "%d left" % groups.left_in(SPOOLS))
	_t.check("and roll ahead of the ball", spools["reached"] and ahead >= 4 and ahead == groups.loads().rolling())
	await _fly(Vector3(0, _g.ctx.terrain.height(0, -730) + 1.1, -730), Vector3.ZERO, 0.1)
	var low := INF
	var back := -INF
	for i in 7 * _hz:
		await physics_frame
		for at: Vector3 in groups.loads().places():
			low = minf(low, at.y)
			if low < 40.0:
				back = maxf(back, at.y)
	_t.check("the net throws them back up", low < 40.0 and back > low + 25.0, "%.0f then %.0f" % [low, back])

	for row: Dictionary in _rows():
		if row["id"] == CLOTHS:
			for i in 3:
				_t.check("the veil hangs while %d cloths are gone" % i, groups.veil_up(CLOTHS))
				var spot: Array = row["at"][i]
				await _fly(Vector3(3.0, float(spot[3]) + 6.0, float(spot[1]) - 12.0), Vector3(0, 0, 34), 0.6)
			_t.check("three cloths are gone", groups.left_in(CLOTHS) == 2, "%d left" % groups.left_in(CLOTHS))
			_t.check("and the veil fell", not groups.veil_up(CLOTHS))

	await _ramp(groups)

	_wheel_opens_for_the_camera()
	_wash_flies()
	# Each ball rolls along its wire. One that rolls across is caught up to a tick's way beside it, keeps that distance on
	# the whole ride and may pass the first cover.
	for wheel: Array in [["east_wheel", Vector2(80, 650), Vector2(85, 18)], ["west_wheel", Vector2(-140, 492), Vector2(-0.98, -0.19)]]:
		var hook: Vector2 = wheel[1]
		var way: Vector2 = (wheel[2] as Vector2).normalized()
		await _roll(hook - way * 30.0, way, 28.0, 12.0)
		for i in int(3.0 * _hz):
			await physics_frame
		_t.check("the cable carries a ball through the covers of the " + wheel[0], groups.left_in(wheel[0]) <= 2, "%d left" % groups.left_in(wheel[0]))
		_t.check("and past its posts", _g.world.ride != null and _g.player.ball_position().y > 54.0, str(_g.player.ball_position()))

	await _cage()

	for piece: String in _g.ctx.destructibles.ids():
		if piece.begins_with(KITES):
			_g.ctx.destructibles.hit_piece(piece, "ram", 0.0, Vector3.ZERO, Vector3.FORWARD, 30.0)
	_t.check("without its kites the winch stands still", not _g.world.director.home_live("roost_kites"))
	await _enter(true)
	groups = _g.world.smash_groups
	_t.check("a retry finds everything whole", [SCREENS, SPOOLS, CLOTHS, BASKETS, KITES].map(func(id: String) -> int: return groups.left_in(id)) == [6, 6, 5, 6, 5])
	_t.check("with the veil up and the deck down", groups.veil_up(CLOTHS) and not groups.tipped(BASKETS))


func _light() -> void:
	var lines: SmashGroups = _g.world.smash_groups
	var bare := await _roll(Vector2(-30, 76), Vector2(0, 1), 30.0, 24.0)
	var wash := await _roll(Vector2(-12, 76), Vector2(0, 1), 30.0, 24.0)
	print("SMASH over open deck ", bare, " through a drying line ", wash)
	var _gave: bool = _t.check("a drying line gives way", lines.left_in("loom_wash") == 2, "%d left" % lines.left_in("loom_wash"))
	var _free: bool = _t.check("and takes nothing off the ball", wash["reached"] and wash["kept"] > bare["kept"] - 0.03, "%s against %s" % [wash, bare])
	var rope := await _roll(Vector2(16, 96), Vector2(0, 1), 30.0, 25.0)
	var _snapped: bool = _t.check("the rope over the lip snaps", lines.left_in("loom_line") == 0)
	var _kept: bool = _t.check("and takes nothing off the ball", rope["reached"] and rope["kept"] > 0.9, str(rope))
	await _grazed()


# What is light turns no ball: it gives way to one that comes in flat along it, and to a slow one.
func _grazed() -> void:
	await _enter(true)
	var groups: SmashGroups = _g.world.smash_groups
	var flat := deg_to_rad(GRAZE_DEG)
	for light: Array in [["loom_line", Vector2(0, 117), 0.0], ["loom_wash", Vector2(12, 84), 0.0], ["quay_winch_rails", Vector2(-300, 8), PI * 0.5]]:
		var id: String = light[0]
		var way := Vector2(0, 1).rotated(-float(light[2]) - flat)
		var whole := groups.left_in(id)
		var spot: Vector2 = light[1]
		var grazed := await _roll(spot - way * 12.0, way, 30.0, 24.0)
		print("SMASH along ", id, " ", grazed)
		var _broken: bool = _t.check("%s gives way at a flat angle" % id, groups.left_in(id) < whole)
		var _on: bool = _t.check("and turns no ball", grazed["reached"] and grazed["kept"] > 0.85, str(grazed))
	await _enter(true)
	groups = _g.world.smash_groups
	var slow := await _roll(Vector2(-12, 84), Vector2(0, 1), 5.0, 6.0)
	var _slow: bool = _t.check("a slow ball rolls through a drying line", slow["reached"] and groups.left_in("loom_wash") == 2, "%s, %d left" % [slow, groups.left_in("loom_wash")])


# One roll along the edge cuts both ropes. The cage falls to the net and lands open on the deck.
func _cage() -> void:
	var freed := []
	_g.events.rescue_completed.connect(func(quest: String) -> void: freed.append(quest))
	var cage = _g.world.rescue.cage("isles")
	var home: Vector3 = cage.global_position
	_t.check("the cage hangs out over the edge", cage.get_node("Sling").global_position.z < home.z - 10.0)
	await _roll(Vector2(home.x - 24.0, home.z + 1.5), Vector2(1, 0), 26.0, 40.0)
	_t.check("both ropes are cut", _g.world.smash_groups.left_in("cage_ropes") == 0)
	await _fly(home + Vector3(30.0, 1.0, 30.0), Vector3.ZERO, 0.1)
	var low := INF
	for i in 8 * _hz:
		await physics_frame
		low = minf(low, cage.get_node("Sling").global_position.y)
	_t.check("the cage falls into the net", low < 32.0 and low > 20.0, "%.1f" % low)
	_t.check("and comes back up open", freed == ["isles"] and cage.spent and cage.get_node("Sling").global_position.distance_to(home) < 0.1, "%s %s" % [freed, cage.get_node("Sling").global_position])


func _ramp(groups) -> void:
	var tip: Dictionary = {}
	for row: Dictionary in _rows():
		if row["id"] == BASKETS:
			tip = row["tips"]
	var way := Vector2.from_angle(PI * 0.5 - deg_to_rad(float(tip["yaw_deg"])))
	var hinge := Vector2(float(tip["at"][0]), float(tip["at"][1]))
	var flat := await _roll(hinge - way * 16.0, way, 36.0, 44.0)
	_t.check("one line through the middle knocks all the baskets off", groups.left_in(BASKETS) == 0, "%d left" % groups.left_in(BASKETS))
	await _fly(Vector3(hinge.x - way.x * 40.0, 90.0, hinge.y - way.y * 40.0), Vector3.ZERO, 1.2)
	_t.check("the deck is up", groups.tipped(BASKETS))
	if "--plant-kerb" in OS.get_cmdline_user_args():
		_kerb(hinge + way * 10.0, tip)
	var up := await _roll(hinge - way * 16.0, way, 36.0, 44.0)
	# As high as the end of the ramp is, with the ball on top of it.
	var high := float(tip["size"][1]) * sin(deg_to_rad(float(tip["rise_deg"]))) + 0.8
	print("SMASH flat ", flat, " up the ramp ", up)
	_t.check("the ramp lifts a ball off the deck", up["reached"] and up["over_ground"] > high, "%.1f m over the ground" % up["over_ground"])
	# The ball ends higher than on the flat deck, and gravity takes its share for that climb. The ramp may take no more than
	# a little on top.
	var climb: float = up["ends_y"] - flat["ends_y"]
	var kept := sqrt(maxf(0.0, pow(up["speed"], 2.0) + 2.0 * _g.player.tuning.f("gravity") * climb)) / 36.0
	_t.check("and keeps its speed, but for the climb", up["reached"] and kept > flat["kept"] - 0.08, "%.3f after %.1f m up, flat %.3f" % [kept, climb, flat["kept"]])
	var side := Vector2(way.y, -way.x)
	var across := await _roll(hinge + way * 16.0 - side * 26.0, side, 24.0, 50.0)
	print("SMASH across the ramp ", across)
	_t.check("a ball from the side rolls over it", across["reached"] and across["kept"] > 0.5, str(across))


# A solid edge across the ramp, half a metre high.
func _kerb(at: Vector2, tip: Dictionary) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 1.0, 0.4)
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.position = Vector3(at.x, _g.ctx.terrain.height(at.x, at.y) + 10.0 * sin(deg_to_rad(float(tip["rise_deg"]))), at.y)
	body.rotation.y = deg_to_rad(float(tip["yaw_deg"]))


func _fly(from: Vector3, velocity: Vector3, seconds: float) -> void:
	_g.world.ride = null
	_g.player.reset_to(from, velocity)
	if velocity.length() > 1.0:
		_g.camera.snap(velocity.normalized())
	for i in int(seconds * _hz):
		await physics_frame


func _enter(retry: bool) -> void:
	_g.flow.enter_stage(STAGE, Vector3.ZERO, retry)
	for i in 240:
		await physics_frame
	_g.run.set_max_hp(99999.0)


# Every visible cloth on every fin_cloths line must stay within 1.5 m below its break box and intersect it.
func _cloth_bounds() -> void:
	var size: Vector3 = SmashGroups.PIECES["cloth_line"]["size"]
	var half := size * 0.5
	var box := AABB(-half, size)
	var floor_y := -half.y - 1.5
	var show := SmashShow.new()
	show.setup(Color.WHITE, Callable(_g.ctx.terrain, "height"))
	var row_count := 0
	for row: Dictionary in _rows():
		if row["id"] == CLOTHS:
			row_count = (row["at"] as Array).size()
	var worst_y := INF
	var outside := []
	var too_low := []
	var checked := 0
	for i in row_count:
		var dressed := show.dress("cloth_line", half.y, "%s_check_%d" % [CLOTHS, i], i)
		var visual: Node3D = dressed["visual"]
		for child in visual.get_children():
			if not (child is MeshInstance3D) or not String(child.name).begins_with("Cloth") or not child.visible:
				continue
			checked += 1
			var verts: PackedVector3Array = (child.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var cloth_box := AABB()
			for k in verts.size():
				var p: Vector3 = child.transform * verts[k]
				cloth_box = AABB(p, Vector3.ZERO) if k == 0 else cloth_box.expand(p)
			worst_y = minf(worst_y, cloth_box.position.y)
			if cloth_box.position.y < floor_y:
				too_low.append("line%d/%s=%.2f" % [i, child.name, cloth_box.position.y])
			if not box.intersects(cloth_box):
				outside.append("line%d/%s=%s" % [i, child.name, cloth_box])
		(dressed["visual"] as Node).free()
		if dressed.has("remains"):
			(dressed["remains"] as Node).free()
	show.free()
	_t.check("every visible cloth stays within 1.5 m below the break box (%d checked)" % checked,
		checked > 0 and too_low.is_empty(), "worst=%.2f floor=%.2f bad=%s" % [worst_y, floor_y, str(too_low)])
	_t.check("no visible cloth lies wholly outside the break box",
		checked > 0 and outside.is_empty(), "outside=%s" % str(outside))


# Out where the lid ends it lies under the deck, and two metres out from the hole it is level with it.
func _lies_flush() -> void:
	for row: Dictionary in _g.ctx.terrain.map().park["park_rows"]:
		if row["id"] != SLOT:
			continue
		var f := ParkStamps.frame(row)
		var faces := SmashGroups.lid_faces(f, Callable(_g.ctx.terrain, "height"))
		var under := -INF
		var level := 0.0
		for p in faces:
			var out: float = maxf(absf(p.x - f["at"].x) - f["width"] * 0.5, absf(p.z - f["at"].y) - f["length"] * 0.5)
			var gap: float = p.y - _g.ctx.terrain.height(p.x, p.z)
			if out > 6.0:
				under = maxf(under, gap)
			elif out > 1.99:
				level = maxf(level, absf(gap))
		_t.check("the lid ends under the deck", under < -0.03, "%.2f m" % under)
		_t.check("and is level with it at the edge", level < 0.1, "%.2f m" % level)


func _roll(from: Vector2, way2: Vector2, v: float, metres: float) -> Dictionary:
	var way := Vector3(way2.x, 0.0, way2.y)
	_g.world.ride = null
	_g.player.source.hold = {}
	_g.player.reset_to(Vector3(from.x, _g.ctx.terrain.height(from.x, from.y) + 1.05, from.y), way * v)
	_g.camera.snap(way)
	var clock := 0.0
	var high := 0.0
	var start: float = _g.player.ball_position().y
	var over := 0.0
	while clock < metres / v * 1.8:
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		var velocity: Vector3 = _g.player.state.velocity
		high = maxf(high, ball.y - start)
		over = maxf(over, ball.y - _g.ctx.terrain.height(ball.x, ball.z))
		if (Vector2(ball.x, ball.z) - from).dot(way2) >= metres:
			var speed := Vector2(velocity.x, velocity.z).dot(way2)
			return {"reached": true, "kept": speed / v, "speed": speed, "high": high, "over_ground": over, "ends_y": ball.y}
	return {"reached": false, "kept": 0.0, "speed": 0.0, "high": high, "over_ground": over, "ends_y": start}


func _drop(at: Vector2) -> Dictionary:
	var deck: float = _g.ctx.terrain.height(at.x - 20.0, at.y)
	_g.player.reset_to(Vector3(at.x, deck + 1.0, at.y), Vector3.ZERO)
	_g.camera.snap(Vector3(-1, 0, 0))
	var clock := 0.0
	var low := deck
	while clock < 14.0:
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		low = minf(low, ball.y)
		if low < deck - 30.0 and _g.player.state.grounded and ball.y > deck - 4.0:
			return {"out": true, "seconds": clock, "low": low}
	return {"out": false, "seconds": clock, "low": low, "at": _g.player.ball_position()}


# The cable passes a covered wheel so close that the chase camera can end up between its spokes.
func _wheel_opens_for_the_camera() -> void:
	var show := SmashShow.new()
	root.add_child(show)
	show.stand_wheel(Transform3D.IDENTITY)
	var cover: Dictionary = show.dress("wheel_cover", 1.2, "cover", 0)
	for part: Array in [["wheel", show.get_child(0)], ["cover", cover["visual"]], ["blown cover", cover["remains"]]]:
		_t.check("the %s opens where the camera is" % part[0], _closed_paints(part[1]) == 0, "%d paints stay shut" % _closed_paints(part[1]))
	var plain := MeshInstance3D.new()
	plain.mesh = BoxMesh.new()
	plain.material_override = StandardMaterial3D.new()
	_t.check("planted: a plain paint counts as shut", _closed_paints(plain) == 1)
	plain.free()
	cover["visual"].free()
	cover["remains"].free()
	show.free()


# Every cloth of a drying line leaves its rope, not only the first.
func _wash_flies() -> void:
	var show := SmashShow.new()
	root.add_child(show)
	var line: Dictionary = show.dress("drying_line", 2.0, "wash", 0)
	var rest: Node3D = line["remains"]
	show.add_child(rest)
	show.broke("wash", "wash", 0, Vector3.ZERO, Vector3.BACK * 20.0)
	for i in 90:
		show.step(0.05)
	var hang := rest.find_children("Cloth_*", "Node3D", true, false).filter(func(cloth: Node3D) -> bool: return cloth.visible and cloth.scale.x > 0.01)
	var _calm: bool = _t.check("the wind takes every cloth of a drying line", hang.is_empty(), "%d still hang" % hang.size())
	var whole: Node3D = line["visual"]
	whole.free()
	show.free()


func _closed_paints(at: Node3D) -> int:
	var shut := 0
	for view: MeshInstance3D in ([at] if at is MeshInstance3D else []) + at.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var paint := view.get_active_material(i)
			if not (paint is ShaderMaterial and "chase_cut(" in paint.shader.code):
				shut += 1
	return shut
