extends SceneTree

# Where the machines of a park's place to stay come down when the ball is near a rim or in the air. Every group of the
# stay row is brought in at once for each place of the ball; the ordinary waves are cleared first. For each machine:
# the spot it was given, where it came down, where it stands 3 s later, and what is under each.
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/stay_land_probe.gd -- --stage=5 --case=rest|roll|air
# WRONG marks a spot on the net, on other ground than the ball's own deck, or out of the park.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const HZ := 90
const STEP_M := 1.0
const DROP_M := 6.0
const SCAN_M := 160.0
const RIM_M := 3.0
const STAND_S := 3.0

var g
var deck := {}
var born: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := 5
	var case := "rest"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
		elif arg.begins_with("--case="):
			case = arg.trim_prefix("--case=")
	Engine.physics_ticks_per_second = HZ
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.events.enemy_spawned.connect(func(enemy, kind): born.append([enemy, kind, enemy.global_position]))
	await physics_frame
	await _enter(stage)
	var hit: Vector3 = _place().hit_at()
	_flood(hit)
	var spots := []
	match case:
		"rest":
			spots = [["at rest at the thing", hit, Vector3.ZERO]]
		"roll", "air":
			for way in [Vector3.RIGHT, Vector3.FORWARD, Vector3(1, 0, -1).normalized()]:
				var far := _rim(hit, way)
				if far < 0.0:
					print("no rim towards %s" % way)
				elif case == "roll":
					spots.append(["rolling %.0f m from the rim" % RIM_M, hit + way * (far - RIM_M), way.cross(Vector3.UP) * 14.0])
				else:
					for out in [5.0, 15.0]:
						spots.append(["in the air %.0f m past the rim" % out, hit + way * (far + out) + Vector3.UP * 12.0, way * 14.0])
	for spot in spots:
		await _enter(stage)
		await _bring(spot)
	g.free()
	quit(0)


func _enter(stage: int) -> void:
	g.ctx.calm = false
	g.flow.enter_stage(stage, Vector3.ZERO, false)
	g.ctx.calm = true
	for i in 10:
		await physics_frame


func _place() -> Node3D:
	for child in g.world.get_children():
		if child is StayPlace and not child.is_queued_for_deletion():
			return child
	return null


func _y(x: float, z: float) -> float:
	return g.ctx.terrain.height(x, z)


# The ground that hangs together with the thing you hit, in steps of a metre with no drop.
func _flood(hit: Vector3) -> void:
	var from := Vector2i(roundi(hit.x), roundi(hit.z))
	var open: Array[Vector2i] = [from]
	deck[from] = true
	while not open.is_empty():
		var at: Vector2i = open.pop_back()
		for way in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + way
			if deck.has(next) or Vector2(next - from).length() > SCAN_M:
				continue
			if absf(_y(next.x, next.y) - _y(at.x, at.y)) < DROP_M * 0.5:
				deck[next] = true
				open.append(next)
	print("own deck: %d m2 of ground hang together with the thing at %.1f, %.1f, height %.1f" % [deck.size(), hit.x, hit.z, hit.y])


func _rim(hit: Vector3, way: Vector3) -> float:
	var far := 0.0
	while far < SCAN_M:
		var at := hit + way * (far + STEP_M)
		if not deck.has(Vector2i(roundi(at.x), roundi(at.z))):
			return far
		far += STEP_M
	return -1.0


func _under(at: Vector3) -> String:
	var map = g.ctx.terrain.map()
	var floor_y := _y(at.x, at.z)
	var own := deck.has(Vector2i(roundi(at.x), roundi(at.z)))
	var air: Dictionary = map.air()
	var what := "own deck" if own else "NET" if air.has("net_y") and floor_y <= float(air.net_y) + 1.0 else "other ground"
	var names: Array = map.park.park_rows.filter(func(row): return ParkMap.footprint_contains(row, Vector2(at.x, at.z))).map(func(row): return row.id)
	return "%s%s, ground %.1f, %s" % ["" if own else "WRONG ", what, floor_y, str(names.slice(-3))]


func _hold(at: Vector3) -> void:
	g.player.reset_to(at, Vector3.ZERO)


func _bring(spot: Array) -> void:
	var place := _place()
	var ball: Vector3 = spot[1]
	if not spot[0].begins_with("in the air"):
		ball.y = _y(ball.x, ball.z) + 1.3
	g.player.reset_to(ball, spot[2])
	await physics_frame
	print("BALL %s at %.1f, %.1f, %.1f" % [spot[0], ball.x, ball.y, ball.z])
	var director = g.world.director
	var flat := Vector2(ball.x, ball.z)
	var asked: Array = []
	born.clear()
	for group in g.ctx.terrain.map().park.stay_rows[0].company:
		var before: int = director.arrivals.size()
		var came: int = director.request_arrivals(String(group.kind), int(group.count), flat, place.way(group, flat))
		for arrival in director.arrivals.slice(before):
			asked.append([group.kind, arrival.at])
		if came < int(group.count):
			print("  %s: only %d of %d found a spot" % [group.kind, came, group.count])
	g.ctx.calm = false
	var ticks := 0
	while born.size() < asked.size() and ticks < 4 * HZ:
		_hold(ball)
		await physics_frame
		ticks += 1
	g.ctx.calm = true
	for i in int(STAND_S * HZ):
		_hold(ball)
		await physics_frame
	for want in asked:
		var at := Vector3(want[1].x, 0, want[1].y)
		var best = null
		for row in born:
			if best == null or Vector2(row[2].x, row[2].z).distance_to(want[1]) < Vector2(best[2].x, best[2].z).distance_to(want[1]):
				best = row
		var line := "  %s given %.0f, %.0f, %.0f m from the ball: %s" % [want[0], at.x, at.z, want[1].distance_to(flat), _under(at)]
		if best == null:
			print(line + " | never came")
			continue
		born.erase(best)
		line += " | came down %.0f, %.1f, %.0f as %s" % [best[2].x, best[2].y, best[2].z, best[1]]
		if is_instance_valid(best[0]):
			var now: Vector3 = best[0].global_position
			line += " | after %.0f s %.0f, %.1f, %.0f: %s" % [STAND_S, now.x, now.y, now.z, _under(now)]
		else:
			line += " | gone after %.0f s" % STAND_S
		print(line)
