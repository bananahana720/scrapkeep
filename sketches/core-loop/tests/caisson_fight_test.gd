extends SceneTree
# smoke: solo fixed-fps=90

const T := preload("res://tests/support/t.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const BotFairness := preload("res://tools/bot_fairness.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

# At the open Warden through the air: speeds, how far beside his middle and how high over it the ball starts.
const BLOW_SPEEDS := [16.0, 25.0, 35.0, 45.0]
const BLOW_LANES := [0.0, 2.5, 4.0]
const BLOW_RISES := [0.0, 5.0]
const BLOW_FROM := 14.0
const BLOW_SECONDS := 2.0
# A ball rams every machine from up to this much air away (player_ball.gd BOW_REACH), him too. The fight's own look at the
# way counts only nearer than that, so a piece that falls with more air than this fell too early.
const AT_HIM := 1.0
# Past the open Warden: metres of air at the nearest point, and whether that is a blow.
const PASSES := [[-0.5, true], [0.3, true], [0.8, true], [1.4, true], [1.7, false], [3.0, false]]
const PASS_SPEED := 45.0

var t := T.new("caisson_fight_test")
var game
var player
var warden
var fight
var knocks := []
# The blow on its way along the floor, apart from the knocks at either end.
var steps := []
var clock := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(4):
			break
	warden = game.flow.warden
	# The machine is built at the Warden's first step, which can come after the ground is ready.
	for i in 900:
		if warden.mount_driver.caisson != null:
			break
		await physics_frame
	fight = warden.mount_driver.caisson
	var heard: Array = Fight.STEPS.map(func(step): return step[1])
	game.events.caisson_knock.connect(func(at: Vector3, speed: float): (steps if speed in heard else knocks).append([clock, at, speed]))
	var rate := Engine.physics_ticks_per_second
	t.check("beaten, he lies there until the stage goes", is_inf(warden.lies_seconds()))
	if t.check("the park uses the caisson", fight != null):
		var drawn: Dictionary = game.ctx.terrain.map().park["park_rows"].filter(func(row): return row["id"] == "caisson_pit")[0]
		t.eq("the machine's bowl is the one the layout draws", fight.bowl, Vector2(drawn["size"][0] * 0.5, drawn["size"][1]))
		t.eq("plant: the Warden's own ground knows no layout", Fight.dish(warden.terrain, fight.centre), Vector2.ZERO)
		_deck(0, 0)
		t.eq("three strings of twelve light pairs", fight.rig.find_children("RunLamp*", "Node3D", false, false).size(), 72)
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _knock(hz)
			await _counter(hz)
		Engine.physics_ticks_per_second = rate
		var roof := Vector3(-43.36, -80.9, 357.64)
		t.check("a missed launch points off the roof", fight.approach(0, roof).distance_to(fight.centre) < fight.mouth(0).distance_to(fight.centre))
		t.eq("from the bowl the marker stays at the entrance", fight.approach(0, fight.centre), fight.mouth(0))
		await _wrong_tube()
		await _fast_ram()
		await _fall(false)
		await _fall(true)
		await _still_hit()
		await _blows()
		_passes()
		await _relay()
		await _quiet_ride(false)
		await _quiet_ride(true)
		_roof_limits()
		_deck(2, 1)
		_lens()
		_seen()
		_told()
		await _over()
		await _folds()
	StageLocks.active = locks
	quit(t.verdict())


func _knock(hz: int) -> void:
	fight.rig.drain(0)
	fight.lose(4)
	knocks.clear()
	var centre: Vector3 = fight.centre
	player.reset_to(centre + Vector3(0, 4, -30), Vector3.ZERO)
	await physics_frame
	t.check("%d Hz: the plate's lamps ask for the knock" % hz, fight.rig.beckons.all(func(b): return b.visible))
	steps.clear()
	player.reset_to(centre + Vector3(0, 4, -13), Vector3.BACK * 16)
	for tick in 2 * hz:
		clock = float(tick) / hz
		await physics_frame
		if knocks.size() == 3:
			break
	if not t.check("%d Hz: one knock, two answers" % hz, knocks.size() == 3, str(knocks)):
		return
	t.check("%d Hz: they are dark once the answer has come" % hz,
		fight.rig.beckons.all(func(b): return not b.visible))
	var mouth: Vector3 = fight.mouth(fight.lit)
	t.check("%d Hz: the echo comes from the lit mouth" % hz,
		knocks[0][1] == centre and knocks[1][1] == mouth and knocks[2][1] == mouth)
	t.check("%d Hz: the blow is heard on its way, each step nearer the mouth" % hz, steps.size() == 3
		and steps[0][1].distance_to(mouth) > steps[1][1].distance_to(mouth) and steps[1][1].distance_to(mouth) > steps[2][1].distance_to(mouth)
		and knocks[0][0] <= steps[0][0] and steps[2][0] <= knocks[1][0], str(steps))
	t.near("%d Hz: it is at the mouth when the mouth lights" % hz, fight.rig.travelled(fight.lit), 1.0, 0.01)
	t.eq("%d Hz: no other seam runs" % hz, fight.rig.travelled(1 - fight.lit), -1.0)
	var flat := Vector3(1, 0, 1)
	t.check("%d Hz: the Warden hangs by that mouth" % hz, (warden.global_position * flat).distance_to(mouth * flat) < 24.0)
	t.near("time from the blow to the answer", knocks[1][0] - knocks[0][0], Fight.ANSWER, 2.0 / hz)
	t.near("one extra knock", knocks[2][0] - knocks[1][0], Fight.ECHO, 2.0 / hz)
	t.check("the dust lasts until the slab lands", not fight.rig.falls.is_empty())
	for tick in hz / 2:
		await physics_frame
	t.check("a jet warns on the first climb", fight.rig.falls.any(func(mark): return mark.stone == null))
	fight.rig.drain(0)
	player.reset_to(centre + Vector3(0, 13, 26), Vector3.FORWARD * 4)
	for tick in hz / 2:
		await physics_frame


func _counter(hz: int) -> void:
	for left in [3, 2, 1]:
		fight.rig.drain(0)
		fight.lose(left)
		knocks.clear()
		var start: Vector3 = fight.centre + (Vector3(0, 5.5, 16) if left == 1 else Vector3.UP * 2.0)
		var velocity: Vector3 = fight.ways[0].first.z * 16.0
		player.reset_to(start, velocity)
		for tick in hz:
			clock = float(tick) / hz
			await physics_frame
		var marks: Array = fight.rig.falls
		t.eq("%d Hz, %d left: marks in the first second" % [hz, left], marks.size(), 2 if left == 1 else 1)
		if not marks.is_empty():
			var reach: Vector3 = marks[0].ring.center - start
			t.check("the first mark leads a rolling ball", reach.dot(velocity.normalized()) > Rig.DANGER, str(reach))
		if t.check("two replies inside 1.5 seconds", knocks.size() == 2, str(knocks)):
			t.check("separate places", knocks[0][1].distance_to(knocks[1][1]) > Rig.DANGER * 2.0)
	fight.rig.drain(0)
	fight.lose(3)
	for i in hz:
		await physics_frame


func _fast_ram() -> void:
	fight.rig.drain(0)
	fight.lose(1)
	var combat = warden.fleet.combat
	var bank = combat.spawn_enemy("drill_crew", fight.centre + Vector3(-26, 14, 2))
	var tube = combat.spawn_enemy("drill_crew", fight.ways[1].frame(8.0).origin)
	var gallery = combat.spawn_enemy("drill_crew", fight.centre + Vector3.RIGHT * 70.0)
	knocks.clear()
	player.reset_to(fight.centre + Vector3(0, 3, -14), Vector3.BACK * 20)
	await physics_frame
	await physics_frame
	t.check("fixed drills leave the bank and bore", not is_instance_valid(bank) and not is_instance_valid(tube))
	t.check("a dry drill keeps its post", is_instance_valid(gallery))
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
	var pair := knocks.filter(func(k): return k[2] == 22.0)
	t.check("a fast ram still gets two warning knocks", pair.size() == 2 and knocks.size() == 4 and fight.lit == Fight.LONG, str(knocks))
	fight.rig.drain(0)
	fight.lose(3)


func _wrong_tube() -> void:
	var way = fight.ways[1 - fight.lit]
	var lip: Transform3D = way.frame(way.total - 3.0)
	player.reset_to(lip.origin + lip.basis.y * way.lift(way.total - 3.0), lip.basis.z * 30.0)
	var seen := false
	for i in 30:
		await physics_frame
		seen = seen or fight.riding >= 0
	t.check("another tube still launches without opening the core", seen and fight.lit >= 0 and fight.flying == -1 and not warden.staggered())


# Plant a stop on the actual hit signal. Sample before the next tick can cover it up.
func _fall(plant: bool) -> void:
	var rig: Rig = fight.rig
	var p: Vector3 = fight.centre + Vector3.UP * 1.2
	var speeds := []
	warden.hit_player.connect(func(_damage: float, _shove: Vector3):
		if plant:
			player.set_velocity_now(Vector3.ZERO)
		speeds.append(player.state.velocity.length()), CONNECT_ONE_SHOT)
	rig.loosen(warden.terrain, p)
	player.reset_to(p, Vector3.RIGHT * 14.0)
	await physics_frame
	rig.drop(Rig.WARN, warden, null)
	if t.check("the falling slab hit once", speeds.size() == 1, str(speeds)):
		t.eq("planted stop detected" if plant else "slab preserves the roll", speeds[0] < 6.0, plant)
	t.check("cruise carries a ball beyond the mark", 14.0 * Rig.WARN > Rig.DANGER + 1.0)


# The plate stands 1.4 m over the floor, between a low lens and the ball.
func _lens() -> void:
	for plate in fight.rig.deck.find_children("KnockPlate", "MeshInstance3D", true, false):
		t.check("the plate is on the see-through list", plate.is_in_group(HordeCover.HULL_GROUP))
		for i in plate.mesh.get_surface_count():
			t.check("the plate fades at the lens", plate.get_active_material(i).distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED)


# What stops the ball is there to see: his hull opens round a ball it hides and is never taken away whole, except while
# the lens is inside it. Parts that cannot open are cleared out of the view.
func _seen() -> void:
	var rig: Rig = fight.rig
	var hull: MeshInstance3D = null
	for part: MeshInstance3D in warden.get_node("HeroWarden").find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree() and (hull == null or part.get_aabb().get_volume() > hull.get_aabb().get_volume()):
			hull = part
	HordeCover.register_hull(warden)
	var camera := root.get_camera_3d()
	var middle: Vector3 = (hull.global_transform * hull.get_aabb()).get_center()
	var ball := middle + Vector3.RIGHT * 4.3
	var far := middle + Vector3.RIGHT * 50.0
	var lost := []
	for k in 12:
		camera.global_position = ball + Vector3(0.0, 3.0, 8.5).rotated(Vector3.UP, k * TAU / 12.0)
		if (hull.global_transform * hull.get_aabb()).grow(Rig.LINE_SLACK_M).has_point(camera.global_position):
			continue
		rig.clear_view(warden, ball)
		if hull.layers == 0:
			lost.append(k * 30)
	t.eq("the hull a ball touches stays in the picture from every side", lost, [])
	camera.global_position = middle
	rig.clear_view(warden, ball)
	t.eq("with the lens inside it the hull does not fill the picture", hull.layers, 0)
	camera.global_position = far
	rig.clear_view(warden, ball)
	t.check("and it comes back once the lens is out", hull.layers != 0)
	var loose := MeshInstance3D.new()
	loose.mesh = BoxMesh.new()
	warden.add_child(loose)
	loose.global_position = ball.lerp(far, 0.5)
	rig.clear_view(warden, ball)
	t.eq("a loose part between lens and ball is still cleared away", loose.layers, 0)
	loose.add_to_group(HordeCover.HULL_GROUP)
	rig.clear_view(warden, ball)
	t.check("cleared, then put on the see-through list, it comes back", loose.layers != 0)
	loose.free()
	camera.global_position = middle
	rig.clear_view(warden, ball)
	rig.drain(0)
	t.check("a last hit while he was hidden leaves him to be seen", hull.layers != 0)


# The bots' record reads a marked jet as told, one it cannot see and a fresh one as untold.
func _told() -> void:
	var rig: Rig = fight.rig
	rig.drain(0)
	for vent in [true, false]:
		var source := "caisson_jet" if vent else "warden"
		var at: Vector3 = fight.centre + Vector3.UP
		rig.loosen(warden.terrain, at, vent)
		var rows := rig.telegraphs(at).map(func(row): return {"id": row.id, "owner": "world", "attack": row.cause, "covers": row.covers, "age_s": Rig.WARN})
		t.eq("a marked %s reads as told" % source, BotFairness.classify(source, rows, [], {}), "telegraphed")
		t.eq("plant: unseen, %s reads as untold" % source, BotFairness.classify(source, [], [], {}), "untelegraphed")
		t.check("a ball off the mark is not covered", not rig.telegraphs(at + Vector3.RIGHT * 20.0)[0].covers)
		rig.drain(0)


# With the last break every mark of his fight goes out: the falling beam, and the dive of the rack he called.
func _over() -> void:
	var at: Vector3 = fight.centre + Vector3.UP
	fight.lose(2)
	player.reset_to(at + Vector3.RIGHT * 14.0, Vector3.ZERO)
	var rack := []
	for tick in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		rack = _rack()
		if not rack.is_empty():
			break
	if not t.check("a break calls a rack", not rack.is_empty()):
		return
	var lane = rack[0].commit_formation_lane(rack[0].global_position, Vector3.FORWARD, 20.0, 4.0)
	if fight.rig.falls.is_empty():
		fight.rig.loosen(warden.terrain, at)
	var beam = fight.rig.falls[0].ring
	t.check("before the win both threaten", lane.is_visible_in_tree() and beam.is_visible_in_tree())
	var kills := []
	for drone in rack:
		drone.died.connect(func(_at, _scrap): kills.append(1))
	fight.lose(0)
	t.eq("the win calls the rack off", _rack().size(), 0)
	t.eq("nothing is left to fall", fight.rig.falls.size(), 0)
	t.eq("a rack called off gives no kills", kills.size(), 0)
	await process_frame
	await process_frame
	t.check("both marks are gone from the ground", not is_instance_valid(lane) and not is_instance_valid(beam))
	fight.lose(1)
	t.check("the last lamp's cage is lit for the last blow", fight.rig.cage_lit())
	fight.lose(0)
	t.check("with the win it is dark at once", not fight.rig.cage_lit())
	for tick in Engine.physics_ticks_per_second / 2:
		await physics_frame
	t.check("half a second after the win the cage is gone", not fight.rig.cage_shown())


func _rack() -> Array:
	return get_nodes_in_group("enemy").filter(func(foe): return foe.kind == "swarm_remnant" and not foe.is_dead())


# The torn lid lies flat from the moment it is there: standing up it read as a way up and hid the ball.
func _folds() -> void:
	var rig: Rig = fight.rig
	rig.drain(1)
	var lid: MeshInstance3D = rig.deck.find_children("KnockPlate", "MeshInstance3D", true, false)[2]
	t.check("the torn lid lies flat at the bottom", lid.is_visible_in_tree() and lid.get_aabb().size.y > 6.0 and (lid.global_transform * lid.get_aabb()).size.y < 1.0)
	rig.drain(0)
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
	t.check("and still after the win", (lid.global_transform * lid.get_aabb()).size.y < 1.0)


# The ball comes flying as if out of the lit tube, and he steps into its way and stands open. What took a piece off the old drum must take one off his drawn
# body, and leave the ball nine tenths of the speed it had there.
func _blows() -> void:
	var skeleton: Skeleton3D = warden.get_node("HeroWarden").find_child("Skeleton3D", true, false)
	var plain := {}
	var lost := []
	var slowed := []
	var early := []
	for body in ["drum", "drawn"]:
		warden.wear_solid(skeleton if body == "drawn" else null)
		for rise: float in BLOW_RISES:
			for speed: float in BLOW_SPEEDS:
				for lane: float in BLOW_LANES:
					var run := await _blow(speed, lane, rise)
					var id := "%.0f m/s, %.1f m beside him, from %.0f m over him" % [speed, lane, rise]
					print("blow, %s, %s: %s, hits %s, %.2f m of air at the blow, touched for %.2f s, slowest %.1f, after it %.1f" % [body, id,
						"a piece after %.2f s" % run.took if run.took < INF else "no piece", run.hits, run.gap, run.touched, run.slowest, run.after])
					if body == "drum":
						plain[id] = run
						continue
					if run.took < INF and run.gap > AT_HIM:
						early.append("%s: %.2f m" % [id, run.gap])
					if plain[id].took < INF and run.took == INF:
						lost.append("%s: hits %s, %.1f m of air" % [id, run.hits, run.air])
					if run.after < plain[id].after * 0.9:
						slowed.append("%s: %.1f, with the drum %.1f" % [id, run.after, plain[id].after])
	t.check("the open Warden loses a piece to the old drum's blows", plain.values().any(func(run): return run.took < INF))
	t.eq("a blow that took a piece off the drum takes one off his drawn body", lost, [])
	t.eq("and the ball keeps its speed as it did", slowed, [])
	t.eq("no piece falls before the ball is at his drawn body", early, [])
	fight.lose(3)


func _blow(speed: float, lane: float, rise: float) -> Dictionary:
	var hz := float(Engine.physics_ticks_per_second)
	var spot: Vector3 = fight.centre + Vector3.UP * 14.0
	var out := Vector3.BACK
	player.source.hold.move = Vector2.ZERO
	player.reset_to(fight.centre + Vector3(0, 2, -30), Vector3.ZERO)
	warden.posture_model().step(99.0)
	warden.posture_model().chunks = 4
	fight.lose(4)
	# He goes first: a ball put down where he still stands would be struck by his jump.
	warden.global_position = spot
	for i in 3:
		await physics_frame
	warden.global_position = spot
	fight.flying = 0
	warden.open_guard(BLOW_SECONDS + 1.0)
	player.source.hold.move = Vector2(0, 1)
	player.reset_to(spot + out * BLOW_FROM + Vector3.RIGHT * lane + Vector3.UP * rise, -out * speed)
	game.camera.snap(-out)
	var run := {"took": INF, "gap": INF, "air": INF, "touched": 0.0, "slowest": INF, "after": 0.0, "hits": []}
	var tell := func(enemy: Node3D, kind: String, _force: float) -> void:
		if enemy == warden:
			run.hits.append(kind)
	player.struck.connect(tell)
	for i in roundi(BLOW_SECONDS * hz):
		await physics_frame
		var at: Vector3 = player.shown_position()
		var now: float = player.body().linear_velocity.length()
		var air: float = warden.nearest_point(at).distance_to(at) - 1.0
		run.air = minf(run.air, air)
		run.slowest = minf(run.slowest, now)
		run.touched += float(player.body().touching(warden)) / hz
		if warden.chunks_left() < 4 and run.took == INF:
			run.took = (i + 1) / hz
			run.gap = air
		run.after = now
		if (at - spot).dot(out) < -BLOW_FROM:
			break
	player.struck.disconnect(tell)
	player.source.hold.move = Vector2.ZERO
	return run


# A fast ball goes by him in a straight line and is seen once a tick. It counts by the least air on its way, wherever the
# ticks fall, and never before it is as near as it will come or at him.
func _passes() -> void:
	warden.wear_solid(warden.get_node("HeroWarden").find_child("Skeleton3D", true, false))
	var he: Vector3 = warden.global_position
	var skin := he
	for h in 16:
		var spot: Vector3 = warden.nearest_point(he + Vector3(20.0, h * 0.5, 0.0))
		if spot.x > skin.x:
			skin = spot
	var wrong := []
	for hz: float in [60.0, 90.0, 120.0]:
		for row in PASSES:
			for part in 4:
				fight.lose(4)
				var stride := PASS_SPEED / hz
				var from: Vector3 = skin + Vector3.RIGHT * (1.0 + row[0]) + Vector3.BACK * (12.0 + stride * part / 4.0)
				var counted := INF
				for i in ceili(24.0 / stride):
					var at := from + Vector3.FORWARD * stride * i
					if fight.touched(warden, at + Vector3.BACK * stride, at, he, 1.0 / hz):
						counted = (at - skin).z
						break
				# At him the blow may come on the way in. A brush counts right after its nearest point.
				var late: bool = row[0] > Fight.TOUCH and counted < INF and (counted > 0.0 or counted < -3.0 * stride)
				if (counted < INF) != row[1] or late:
					wrong.append("%d Hz, %.1f m of air, part %d: %s" % [hz, row[0], part, "counted %.2f m before him" % counted if counted < INF else "no blow"])
	t.eq("a ball at 45 m/s counts by the least air on its way", wrong, [])
	fight.lose(3)


func _still_hit() -> void:
	var rig: Rig = fight.rig
	var pushes := []
	warden.hit_player.connect(func(_amount, shove): pushes.append(shove), CONNECT_ONE_SHOT)
	player.reset_to(fight.centre + Vector3.UP, Vector3.ZERO)
	await physics_frame
	rig.loosen(warden.terrain, fight.centre - Vector3.RIGHT * 2.0)
	rig.drop(Rig.WARN, warden, null)
	t.check("a stopped ball is thrown away from the impact", pushes.size() == 1 and pushes[0].x > 0, str(pushes))


func _deck(plate: int, boards: int) -> void:
	var deck := fight.rig.deck as Node3D
	var models := deck.find_children("KnockPlate", "MeshInstance3D", true, false)
	var wedges := deck.find_children("FloorWedge", "MeshInstance3D", true, false)
	t.check("one plate shows at a time", models.size() == 3 and models[plate].visible
		and models.filter(func(node): return node.visible).size() == 1)
	t.check("sixteen wedges cover the lift", wedges.size() == 32 and wedges[16 * boards].is_visible_in_tree()
		and wedges.filter(func(node): return node.is_visible_in_tree()).size() == 16)
	if plate == 2:
		var torn := preload("res://assets/models/world_two/bc_knock_plate_torn.glb").instantiate()
		CraftPropMeshes.apply_paint(torn)
		t.check("the torn model is on the lift", models[plate].mesh == torn.find_child("KnockPlate", true, false).mesh)
		torn.free()
	var peak := 0.0
	for wedge in wedges:
		var bounds: AABB = wedge.global_transform * wedge.mesh.get_aabb()
		peak = maxf(peak, bounds.end.y - deck.global_position.y)
	t.check("even the raised nail heads stay within 10 cm of the lift", peak > 0.0 and peak <= 0.10, str(peak))
	t.eq("the deck adds no collision", deck.find_children("*", "CollisionObject3D", true, false).size(), 0)


func _relay() -> void:
	for left in [3, 2]:
		fight.lose(left)
		_deck(1, 3 - left)
		knocks.clear()
		var i: int = left - 2
		var way = fight.ways[i]
		var speed: Vector3 = way.first.z * 16.0
		var start: Vector3 = fight.centre + Vector3.UP * 2.0
		player.reset_to(start, speed)
		t.eq("no return to the plate", fight.job(), "hear_tube")
		for tick in Engine.physics_ticks_per_second:
			await physics_frame
		t.eq("the light ahead follows the roll", fight.lit, i)
		t.eq("two tubes are lit and one is pointed out", fight.targets(warden).size(), 1)
		t.eq("the high way stays lit", fight.alternate, Fight.LONG)
		t.eq("two knocks within a second", knocks.size(), 2)
		var line: Vector3 = fight.mouth(i) - start
		t.check("entry inside four seconds and sixty degrees", line.length() <= 64.0 and line.angle_to(speed) <= PI / 3.0)
	fight.rig.drain(2)
	await _last_guards()
	knocks.clear()
	player.reset_to(fight.centre + Vector3.UP * 13.0 + Vector3.BACK * 27.0, Vector3.ZERO)
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
	t.check("the last tube waits for a ram", fight.lit == -1)
	knocks.clear()
	player.reset_to(fight.centre + Vector3(0, 4, -13), Vector3.BACK * 16)
	for tick in Engine.physics_ticks_per_second * 2:
		await physics_frame
	t.check("one final answer from below", knocks.size() == 2 and knocks[1][1].y < fight.centre.y and fight.lit == Fight.LONG, str(knocks))


# One ride up the lit tube, hands off: what line is up and where the arrow points at every step.
# Planted, the Warden is asked for from the mouth on, as it once was.
func _quiet_ride(plant: bool) -> void:
	fight.rig.drain(0)
	fight.lose(4)
	player.source = Intent.Scripted.new()
	player.reset_to(fight.centre + Vector3(0, 4, -13), Vector3.BACK * 16)
	var hz := Engine.physics_ticks_per_second
	for tick in 2 * hz:
		await physics_frame
		if fight.lit >= 0:
			break
	var way = fight.ways[fight.lit]
	var at: Vector3 = way.frame(-way.mouth_m + 1.0).origin
	at.y = way.bed(at) + 1.2
	player.reset_to(at, way.first.z * 16.0)
	var markers = game.hud.edge_markers
	var lines := []
	var behind := 0
	var written := ""
	var first_ask := -1
	var out := -1
	for tick in 24 * hz:
		await physics_frame
		if fight.flying >= 0:
			out = tick
			break
		if fight.riding < 0:
			continue
		if plant:
			fight.way_out = true
		var said: Dictionary = game.hud.objective_reading()
		markers.objective_id = said["id"]
		var ball: Vector3 = player.shown_position()
		var travel: Vector3 = player.body().linear_velocity
		for mark in markers.targets():
			if mark["kind"] != "warden_engaged":
				continue
			if travel.dot(mark["at"] - ball) < 0.0:
				behind += 1
		if said["id"] == "ram_warden" and first_ask < 0:
			first_ask = tick
		if lines.is_empty() or lines.back() != said["id"]:
			lines.append(said["id"])
		written += String(said["words"])
	if plant:
		t.check("plant: asked for from the mouth on, the arrow points back", behind > 0, str(behind))
		fight.lose(4)
		return
	t.check("the ride comes out", out >= 0)
	t.eq("in the tube no line, then the Warden", lines, ["in_tube", "ram_warden"])
	# A fight writes no goal line: the lamp and the mark on the machine say it.
	t.eq("and the ride writes no words", written, "")
	t.eq("the arrow never points back along the ride", behind, 0)
	var lead := float(out - first_ask) / hz
	t.check("the Warden is asked for just before the way out", first_ask >= 0 and lead >= 0.15 and lead <= 0.45, str(lead))
	# Miss it: the line and the arrow go, and the same mouth calls again.
	# Held in the open air over the rim, clear of the Warden and of every mouth.
	var away: Vector3 = fight.centre + Vector3(0, 40, -40)
	knocks.clear()
	for tick in int((Fight.WINDOW + 1.0) * hz):
		player.reset_to(away, Vector3.ZERO)
		await physics_frame
	t.check("a miss is called again from the mouth", fight.flying == -1 and knocks.size() == 2 and knocks[0][1] == fight.mouth(fight.lit), str(knocks))
	t.eq("and asks for the tube again", game.hud.objective_reading()["id"], "ride_tube")


func _last_guards() -> void:
	var outside = warden.fleet.combat.spawn_enemy("chaser", fight.centre + Vector3.RIGHT * 68.0)
	var deaths := []
	var splitter = warden.fleet.combat.spawn_enemy("splitter", fight.centre + Vector3.LEFT * 5.0)
	for i in 5:
		var guard = warden.fleet.combat.spawn_enemy("chaser", fight.centre + Vector3.RIGHT * (i + 1))
		guard.died.connect(func(at, _scrap): deaths.append(at))
	t.check("the last cage waits below the water", not fight.rig.lantern.visible)
	fight.lose(1)
	_deck(2, 1)
	t.check("a splitter cannot bud between checks", splitter.is_dead())
	t.eq("only two guards remain by the last lamp", _guard_count(), 2)
	t.check("the gallery stays manned", not outside.is_dead())
	warden.fleet.combat.spawn_enemy("chaser", fight.centre + Vector3.RIGHT * 3.0)
	var before: Basis = fight.rig.lantern.basis
	await physics_frame
	await physics_frame
	t.eq("late arrivals also withdraw", _guard_count(), 2)
	t.check("calling off the brood gives no kills", deaths.is_empty())
	t.check("the last cage turns", fight.rig.lantern.visible and not before.is_equal_approx(fight.rig.lantern.basis))
	t.eq("one lamp burns", fight.rig.lamps.filter(func(lamp): return lamp.visible).size(), 1)


func _guard_count() -> int:
	var count := 0
	for enemy in get_nodes_in_group("enemy"):
		if enemy != warden and enemy.global_position.distance_to(fight.centre) < 54.0:
			count += 1
	return count


func _roof_limits() -> void:
	var rig: Rig = fight.rig
	var c: Vector3 = fight.centre
	rig.drain(0)
	t.check("first slab gets a ring", rig.loosen(warden.terrain, c))
	t.check("a planted overlap is refused", not rig.loosen(warden.terrain, c + Vector3.LEFT))
	t.check("two separate marks fit", rig.loosen(warden.terrain, c + Vector3.RIGHT * 20.0))
	t.check("a third mark has to wait", not rig.loosen(warden.terrain, c + Vector3.LEFT * 20.0))
