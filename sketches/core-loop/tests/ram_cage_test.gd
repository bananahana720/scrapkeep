extends SceneTree
# guards: src/world/broken.gd fling _wall_time _pose

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RescueSites := preload("res://src/world/rescue_site.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")

# A hit opens what E opens. On the launch table, at 60, 90 and 120 Hz, a ball set coasting at the
# Dam's cage:
#   touch    under the hit speed it stays locked, sways, rattles its door and the ball comes back;
#   hit      it opens in the frame of the contact, the rescue fires once, and the ball keeps
#            its speed: what it loses across the cage is what it loses over open ground.
# The Dam's cage gives no sign until the launcher's machine is gone: hit open or opened with E
# before that, the runner is counted once and nothing calls for the empty cage afterwards.
# Then once: the Dam's broken cage is still broken when the stage is built again, a cage E
# opened bursts to a later hit without a second rescue, and the hanging cage in the Islands
# opens in the air and keeps its frame on the rope.
# Whoever is freed walks out to the ball, so nobody is left standing in the wreck; and a neighbour
# who sits in the cage once the pilot is free comes out by a hit the same way.
# Planted faults, each must fail: "plant_deaf" raises the cage's own hit speed out of reach,
# "plant_stop" leaves a second wall where the bars are, "plant_stays" leaves a body in the cage,
# "plant_lens" keeps the loose pieces out of the group the camera clears from the lens, "plant_under" sends
# the one freed over the drop to stand out over it.
# Every wait is counted in physics frames; none reads the wall clock.

const RATES := [60, 90, 120]
const HIT_MPS := 14.0
const TOUCH_MPS := 4.0
const BALL_Y := 1.05
# Speed the ball may lose across the cage beyond what the same coast loses a step earlier.
const LOSS_MPS := 0.35
const MOST_PIECES := 40
# Every piece of a burst cage is lower than this once it has landed.
const DOWN_M := 1.0

var _t := T.new("ram_cage_test")
var _game
var _rescued: Array = []
var _newcomers := 0
# A script error drops the rest of its part and nothing else: each part says it reached its end.
var _ran: Array = []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _planar() -> float:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z).length()


# Whoever is let out in one pass is at home in the next and sits in no cage, so every pass has a
# profile that has freed nobody.
func _newcomer() -> void:
	_newcomers += 1
	_game.ctx.profile = Profile.new(_game.storage_dir.path_join("newcomer_%d.json" % _newcomers))


# A fresh Dam with its cage locked, for a player who has `free` as a pilot already, if anyone.
func _fresh(free := ""):
	_newcomer()
	if free != "":
		_game.ctx.profile.unlock_pilot(free)
	_game.world.rescue.forget()
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(Engine.physics_ticks_per_second)
	return _game.world.rescue.cage("rivet")


# Set the ball `run` metres before the cage on its face's line, rolling at `speed`. Returns the
# planar speed at each tick, the tick the ball came within reach of the bars, and what stood on the
# screen half a second later: the line stands 2 s of pictures, so its last moment is no place to look.
func _roll(cage, speed: float, run: float) -> Dictionary:
	var face: Vector3 = cage.global_basis.z
	var into := Vector3(-face.x, 0.0, -face.z).normalized()
	var start: Vector3 = cage.global_position - into * run
	start.y = _game.ctx.terrain.height(start.x, start.z) + BALL_Y
	_game.camera.snap(into)
	_game.player.reset_to(start, into * speed)
	_game.player.body().global_position = start
	var speeds: Array = []
	var contact := -1
	var least_away := INF
	var back := false
	var swayed := 0.0
	var gate := cage.find_child("CageGate", true, false) as Node3D
	var shut := gate.transform
	var rattled := 0.0
	var words := ""
	var lines: Array = []
	var ticks := int(Engine.physics_ticks_per_second * (run / speed + 0.8))
	for tick in ticks:
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var away: float = (ball - cage.global_position).dot(-into)
		least_away = minf(least_away, away)
		back = back or away > least_away + 0.15
		var shell := cage.find_child("Shell", true, false) as Node3D
		swayed = maxf(swayed, shell.transform.basis.y.angle_to(Vector3.UP))
		if is_instance_valid(gate):
			rattled = maxf(rattled, gate.transform.basis.x.angle_to(shut.basis.x))
		speeds.append(_planar())
		if contact < 0 and away <= 2.8:
			contact = tick
		if contact >= 0 and tick == contact + roundi(Engine.physics_ticks_per_second * 0.5):
			words = _card_words()
			@warning_ignore("unsafe_method_access")
			lines = _game.presentation.flourish.live_nodes().map(func(node): return node.get_global_rect())
	return {"speeds": speeds, "contact": contact, "least_away": least_away, "back": back, "swayed": swayed,
		"rattled": rattled, "gate": gate, "shut": shut, "words": words, "lines": lines}


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.events.rescue_completed.connect(func(quest: String): _rescued.append(quest))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true

	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		var cage = await _fresh()
		if cage == null:
			_t.check("the Dam stands Rivet's cage at %d Hz" % rate, false)
			continue
		if T.plant_active("plant_deaf"):
			cage.spec["hard"] = 1000.0
		if T.plant_active("plant_stop"):
			var wall := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = RescueSites.SOLID_HALF * 2.0
			shape.shape = box
			wall.add_child(shape)
			wall.position = Vector3.UP * RescueSites.SOLID_HALF.y
			cage.add_child(wall)
		_rescued.clear()

		var touch := await _roll(cage, TOUCH_MPS, 6.0)
		_t.check("a touch at %d Hz leaves the cage locked" % rate, not cage.spent and _rescued.is_empty(), "spent %s" % cage.spent)
		_t.check("a touch at %d Hz sways it" % rate, touch.swayed > 0.01, "%.3f rad" % touch.swayed)
		await _frames(int(RescueSites.SWAY_SECONDS * rate))
		var shut: bool = touch.gate.transform.is_equal_approx(touch.shut)
		_t.check("a touch at %d Hz rattles the door, which then shuts" % rate, touch.rattled > 0.03 and shut,
			"%.3f rad, shut %s" % [touch.rattled, shut])
		_t.check("a touch at %d Hz comes back off the bars" % rate, touch.back and touch.least_away > 2.3, "nearest %.2f m" % touch.least_away)

		var hit := await _roll(cage, HIT_MPS, 14.0)
		_t.check("a hit at %d Hz opens the cage" % rate, cage.spent and cage.find_child("Wreck", true, false) != null, "spent %s" % cage.spent)
		_t.eq("a hit at %d Hz frees the runner once" % rate, _rescued, ["rivet"])
		await _frames(rate)
		if rate == RATES[0]:
			_t.check("one line says the cage was opened from outside", hit.words == "Opened from outside.", hit.words)
			@warning_ignore("unsafe_method_access")
			_t.check("the line stands left of the ball, not over it", hit.lines.size() == 1
				and hit.lines[0].end.x < root.get_visible_rect().size.x * 0.4, str(hit.lines))
		_t.check("a hit at %d Hz brings every piece down" % rate, _highest(cage) < DOWN_M, "highest %.2f m" % _highest(cage))
		var c: int = hit.contact
		if c < 0:
			_t.check("the ball reaches the cage at %d Hz" % rate, false, "nearest %.2f m" % hit.least_away)
			continue
		var span := int(rate * 0.25)
		var before: float = hit.speeds[c - 2]
		var after: float = hit.speeds[c - 2 + span]
		var open_ground: float = maxf(0.0, hit.speeds[maxi(c - 2 - span, 0)] - before)
		_t.check("a hit at %d Hz costs the ball no speed" % rate, before - after <= open_ground + LOSS_MPS,
			"%.2f to %.2f m/s, open ground takes %.2f" % [before, after, open_ground])
		_ran.append("%d Hz" % rate)

	Engine.physics_ticks_per_second = 90
	await _after()
	await _before_the_machine(true)
	await _before_the_machine(false)
	await _guest()
	_t.eq("every part ran to its end", _ran,
		["60 Hz", "90 Hz", "120 Hz", "after", "a hit before the machine", "E before the machine", "a guest"])
	_game.free()
	quit(_t.verdict())


func _pieces(cage) -> int:
	var wreck := cage.find_child("Wreck", true, false) as Node
	return 0 if wreck == null else wreck.find_children("*", "MeshInstance3D", true, false).size()


# How far the highest piece hangs: above the cage's foot and with nothing solid close under it.
# The Dam's cage stands against a step, and a piece thrown onto higher ground lies there.
func _highest(cage) -> float:
	var wreck := cage.find_child("Wreck", true, false) as Node
	if wreck == null:
		return INF
	var space: PhysicsDirectSpaceState3D = cage.get_world_3d().direct_space_state
	var highest := -INF
	for piece: MeshInstance3D in wreck.find_children("*", "MeshInstance3D", true, false):
		var at := piece.global_position
		var lift: float = at.y - cage.global_position.y
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 30.0, 1))
		var over := 30.0 if hit.is_empty() else at.y - (hit["position"] as Vector3).y
		highest = maxf(highest, minf(lift, over))
	return highest


# The launcher's machine, while it still hangs.
func _guard() -> Node3D:
	for work in _game.world.get_children():
		if work.has_method("guard") and work.guard() != null and work.guard().hanging():
			return work.guard().body()
	return null


func _before_the_machine(by_hit: bool) -> void:
	var how := "a hit" if by_hit else "E"
	var cage = await _fresh()
	_rescued.clear()
	var ended: Array = []
	var hear := func(holder: String, _how: String, _at: Vector3): ended.append(holder)
	_game.events.hung_machine_ended.connect(hear)
	var listed := func() -> bool:
		return _game.world.rescue.waiting().any(func(entry): return entry["quest"] == "rivet")
	if by_hit:
		await _roll(cage, HIT_MPS, 14.0)
	else:
		_game.player.reset_to(cage.reach_point(), Vector3.ZERO)
		print("  before the machine is gone the cage is listed for a marker: %s" % listed.call())
		cage.fire()
		await _frames(int((RescueSites.BREAK_SECONDS + 0.5) * Engine.physics_ticks_per_second))
	var guard := _guard()
	_t.check("%s opens the cage while the launcher's machine still hangs" % how,
		cage.spent and guard != null and ended.is_empty(), "spent %s, machine %s, ended %s" % [cage.spent, guard, ended])
	if guard != null:
		guard.take_damage(100000.0)
	await _frames(Engine.physics_ticks_per_second)
	_t.eq("%s: the machine then goes" % how, ended, ["headrace_pigs"])
	_game.player.reset_to(cage.reach_point(), Vector3.ZERO)
	await _frames(Engine.physics_ticks_per_second)
	_t.eq("%s: the runner is counted once" % how, _rescued, ["rivet"])
	_t.check("%s: no marker for the empty cage" % how, not listed.call())
	_t.check("%s: nothing to press and no prompt beside it" % how,
		_game.world.interact.target != cage and cage.prompt.is_empty())
	_game.events.hung_machine_ended.disconnect(hear)
	_ran.append("%s before the machine" % how)


func _card_words() -> String:
	var words: PackedStringArray = []
	for node in _game.presentation.flourish.live_nodes():
		for label: Label in ([node] if node is Label else node.find_children("*", "Label", true, false)):
			words.append(label.text)
	return " | ".join(words)


# The paths a single hit does not reach.
func _after() -> void:
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(90)
	var cage = _game.world.rescue.cage("rivet")
	_t.check("a broken cage is still broken when the stage is built again", cage.spent and cage.find_child("Wreck", true, false) != null)
	_t.check("and its bars are not solid", cage.find_child("CageBars", true, false) == null)

	cage = await _fresh()
	_rescued.clear()
	cage.fire()
	await _frames(int((RescueSites.BREAK_SECONDS + 0.5) * Engine.physics_ticks_per_second))
	_t.check("E still opens the cage", cage.spent and cage.find_child("Wreck", true, false) == null)
	_t.eq("and its story stays the one told from inside", cage.story_way(), "")
	await _roll(cage, HIT_MPS, 14.0)
	_t.check("a hit bursts a cage E opened", cage.find_child("Wreck", true, false) != null)
	# Its frame, seat and four swung walls, each bar and rail a piece of its own.
	_t.check("throwing its open walls too", _pieces(cage) >= MOST_PIECES and _highest(cage) < DOWN_M,
		"%d pieces, the highest %.2f m up" % [_pieces(cage), _highest(cage)])
	var wreck := cage.find_child("Wreck", true, false) as Node
	_t.eq("and not the sparks of the rescue E just made", wreck.find_children("*", "MeshInstance3D", true, false).filter(
		# The keeper's scarf hangs on a post of the wreck; its cloth is as flat as a spark.
		func(piece: MeshInstance3D): return piece.mesh.get_aabb().get_shortest_axis_size() < 0.001 and piece.get_parent().name != &"KeeperScarf").size(), 0)
	_t.eq("without a second rescue", _rescued, ["rivet"])

	_rescued.clear()
	_newcomer()
	_game.world.rescue.forget()
	_game.flow.enter_stage(5, Vector3.ZERO, false)
	await _frames(180)
	cage = _game.world.rescue.cage("isles")
	if cage == null:
		_t.check("the Islands stand Tally's cage", false)
		return
	var bars := cage.find_child("CageBars", true, false) as Node3D
	var into: Vector3 = -cage.global_basis.z
	var at: Vector3 = bars.global_position - into * 6.0 + Vector3.UP * 0.4
	_game.player.reset_to(at, into * HIT_MPS)
	_game.player.body().global_position = at
	var under: bool = T.plant_active("plant_under")
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
		var out_now = _game.presentation.neighbours.freed()
		# Sent to stand out over the drop instead.
		if under and out_now != null:
			under = false
			out_now.run.stand_back(cage.global_position + into * 40.0)
	_t.check("a hit opens the hanging cage", cage.spent and cage.find_child("Wreck", true, false) != null)
	_t.eq("and frees the bookkeeper once", _rescued, ["isles"])
	var frame := cage.find_child("CageFrame", true, false) as MeshInstance3D
	_t.check("its frame stays on the rope", frame != null and frame.is_visible_in_tree())
	var loose: Array = [] if cage.find_child("Wreck", true, false) == null else cage.find_child("Wreck", true, false).get_children()
	if T.plant_active("plant_lens"):
		for part: Node in loose:
			part.remove_from_group(&"lens_stand")
	_t.check("what flew off and what still hangs leaves the picture close to the lens", not loose.is_empty()
		and loose.all(func(part: Node): return part.is_in_group(&"lens_stand")) and frame != null and frame.is_in_group(&"lens_stand"),
		"%d loose, %d of them in the group" % [loose.size(), loose.filter(func(part: Node): return part.is_in_group(&"lens_stand")).size()])
	_t.check("one line says this cage was opened from outside too", _card_words() == "Opened from outside.", _card_words())
	_t.check("and the bookkeeper walks out of it", _walked_out("tally") and _standing(cage) == 0,
		"%s out, %d still in the cage" % [_who_is_out(), _standing(cage)])
	await _frames(Engine.physics_ticks_per_second)
	var freed = _game.presentation.neighbours.freed()
	_t.check("and is back on the ground the cage hung from, not under the net", freed != null
		and absf(freed.run.pos.y - cage.global_position.y) < 3.0, "nobody out" if freed == null
		else "%.1f m from its height" % (freed.run.pos.y - cage.global_position.y))
	_ran.append("after")


# A pilot who is free already is not in their cage: a neighbour is, and a hit frees them too.
func _guest() -> void:
	_game.world.rescue.guests = func(_map: String) -> Dictionary: return {"kind": "weir_keeper", "who": "dam_judge"}
	var cage = await _fresh("runner_gunner")
	_rescued.clear()
	_t.check("a neighbour sits in the cage of a pilot who is free", _game.world.rescue.guest_in("rivet") == "weir_keeper"
		and cage.find_child("CageGuest", true, false) != null)
	if T.plant_active("plant_deaf"):
		cage.spec["hard"] = 1000.0
	if T.plant_active("plant_stays"):
		var stays := Node3D.new()
		stays.name = "CageGuest"
		cage.add_child(stays)
	await _roll(cage, HIT_MPS, 14.0)
	await _frames(10)
	_t.check("a hit frees a neighbour too, who walks out", cage.spent and _walked_out("dam_judge"), "spent %s, %s out" % [cage.spent, _who_is_out()])
	_t.eq("and it counts as the rescue", _rescued, ["rivet"])
	_t.eq("with nobody left standing in the wreck", _standing(cage), 0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(90)
	cage = _game.world.rescue.cage("rivet")
	_t.eq("nor when the broken cage is built again", _standing(cage), 0)
	_game.world.rescue.guests = AmbientKinds.cage_guest
	_ran.append("a guest")


func _who_is_out() -> String:
	var freed = _game.presentation.neighbours.freed()
	return "nobody" if freed == null else String(freed.who)


func _walked_out(who: String) -> bool:
	return _who_is_out() == who


# Bodies still drawn in this cage, the pilot's or a neighbour's.
func _standing(cage) -> int:
	return cage.find_children("RescuedPilot", "", true, false).size() + cage.find_children("CageGuest*", "", true, false).size()
