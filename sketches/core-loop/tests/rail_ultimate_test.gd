# smoke: solo fixed-fps=30 timeout=240s
# slow: one start of the park takes most of it, and eleven flights are played in full
# guards: src/combat/ultimate.gd along_rail ridden_rail _pace_rail _runs_to_leap _begin_flight _carrier _land is_peak_beat _runs_before _sable_landing _cannon_tech remaining_leg_seconds
# guards: src/combat/kest_kit.gd _fly start
extends SceneTree

@warning_ignore_start("unsafe_method_access", "return_value_discarded")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

# The ultimate pressed on a cable and on a rail on the ground. The ball runs along it first and then leaps onto what the
# player looks at. With nothing in the sights it runs on and comes down at the end. Every ball here is caught by the
# park's own cable, and every press and every look goes the way the player's do.

const PILOTS := {"runner_gunner": "Rivet", "demolitions_caster": "Kest", "pylon_engineer": "Sable"}
const SKY := Vector3.INF
const SPEED := 25.0
const LONGEST_S := 3.2
# A run is as fast as the ball came. This much is for what the windup adds.
const FASTER := 1.08
# How far the player can steer off the line of a flight, and how near the landing its shells come down.
const STEERED := 3.5
const TOGETHER_S := 0.3
# Ticks of flight that show a plan is under way.
const SHORT := 40
const FULL := 900

var t := T.new("rail_ultimate_test")
var game: Variant
var src := Intent.Scripted.new()
var peaks: Array[int] = []
var landings: Array[Dictionary] = []
var rails := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = src
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 90:
		await physics_frame
	game.test_mode = false
	game.events.ultimate_peak.connect(func(_id: String, _at: Vector3) -> void: peaks.append(game.combat.ultimate.flight_leg()))
	game.events.ultimate_landed.connect(func(_id: String, _at: Vector3, hits: int, damage: float) -> void:
		landings.append({"hits": hits, "damage": damage, "clock": game.combat.sim_clock()}))
	for rail: Dictionary in game.combat.get_node("RivetKit").map_rails():
		rails[rail["id"]] = rail
	for id: String in PILOTS:
		_wear(id)
		var who: String = PILOTS[id]
		# Sable's is a run of one or two beats, where whole beats cost the most.
		var ahead := 30.0 if who == "Sable" else 55.0
		var say := "%s, cable, a spot %d m ahead" % [who, ahead]
		# Rivet's player steers all through the run, and Sable's finds a machine at each landing.
		var leap := await _play("ledge_cable", Vector2(ahead, 6.0), FULL, who == "Rivet", who == "Sable")
		_leapt(say, leap, STEERED if who == "Rivet" else 1.5)
		var hop := await _play("", SKY, FULL, false, who == "Sable")
		_hopped(who + ", no rail, nothing in the sights", hop)
		if who == "Rivet":
			t.check(say + ": the player steered", _stray(leap["legs"][0], leap["rail"]) > 2.0)
			_cut_all_along(say, leap)
		if who == "Sable":
			_hit_in_full(say, leap, hop)
	_wear("remembered_cannon")
	# On the ground rail, because the cable hangs too high for a shell to find the floor.
	var shelled := await _play("crest_rail", Vector2(50.0, 3.0))
	t.check("Cannon, ground rail, a spot 50 m ahead: it runs along the rail first, then leaps", _on_rail(shelled) and shelled["legs"].size() == 2, str(shelled["plan"].get("legs")))
	_shells_together("Cannon, ground rail, a spot 50 m ahead", shelled)
	_wear("demolitions_caster")
	_ran_out("Kest, cable, nothing in the sights", await _play("ledge_cable", SKY))
	_wear("pylon_engineer")
	_ran_out("Sable, ground rail, nothing in the sights", await _play("crest_rail", SKY))
	_wear("runner_gunner")
	_left("Rivet, cable, a spot close by", await _play("ledge_cable", Vector2(14.0, 3.0), SHORT))
	# In between, because a cable just left does not catch the same ball at once.
	_plain("Rivet, no rail, a spot ahead", await _play("", Vector2(24.0, 4.0), SHORT))
	_left("Rivet, cable, a spot off to the side", await _play("ledge_cable", Vector2(12.0, 28.0), SHORT))
	game.free()
	quit(t.verdict())


func _wear(id: String) -> void:
	var def: Resource = ClassDef.by_id(id)
	game.run.class_def = def
	game.player.fit_class(def)


# One press of the ultimate, from the catch to the landing, or to `ticks` of its flight. `look` is a spot on the ground,
# metres ahead and aside. `steer` holds a key aside through the first leg, `machine` puts one beside the landing.
func _play(rail_id: String, look: Variant, ticks := FULL, steer := false, machine := false) -> Dictionary:
	var ult: Variant = game.combat.ultimate
	var player: Variant = game.player
	while ult.active():
		await physics_frame
	var flat := Vector3(0.0, 0.0, 1.0)
	var start: Vector3 = game.ctx.terrain.drop_point(0.0, 560.0, 1.0)
	if rail_id != "":
		var row: Dictionary = rails[rail_id]
		var way: Vector3 = (row["to"] - row["from"]).normalized()
		flat = Vector3(way.x, 0.0, way.z).normalized()
		start = row["from"] - flat * 0.5
		if row["kind"] != "zip":
			start = row["from"] + way * 2.0 + Vector3.UP * (1.0 + row["half"].y)
	player.reset_to(start, flat * SPEED)
	# The ball was put there, so the camera goes along at once. Who wants a spot ahead looks ahead: with a look at the sky
	# the camera hangs low behind the ball, under the crest, and sees that spot from below.
	game.camera.snap(flat, 0.9 if look is Vector3 else -0.3)
	# On a cable the keys rest: a push would rub the ball off on the ledge that the cable starts from.
	src.hold = {} if rail_id == "ledge_cable" else {"move": Vector2(0.0, -1.0)}
	# Far enough along to look past that ledge.
	for i in 50 if rail_id == "ledge_cable" else 12:
		await physics_frame
	var spot := SKY
	if look is Vector2:
		# The camera swings after the look, and the ball rolls on, so the player corrects.
		for i in 8:
			var ball: Vector3 = player.ball_position()
			spot = ball + flat * look.x + Vector3(flat.z, 0.0, -flat.x) * look.y
			spot.y = game.ctx.terrain.height(spot.x, spot.z)
			var to: Vector3 = (spot - game.ctx.aim_origin()).normalized()
			game.camera.yaw = atan2(-to.x, -to.z)
			game.camera.pitch = asin(to.y)
			await process_frame
	ult.meter.value = 100.0
	peaks.clear()
	landings.clear()
	var zones := {}
	_see_zones(zones, -1)
	var beams := {}
	var said := {"cable": game.world.on_cable(), "spot": spot, "rail": rails.get(rail_id, {}), "caught": false, "legs": [] as Array[Array]}
	src.press = {"ultimate_pressed": true}
	for i in 3:
		said["from"] = player.ball_position()
		said["came"] = player.planar_velocity()
		await physics_frame
		if ult.active():
			break
	said["plan"] = ult.last_plan.duplicate(true) if ult.active() else {}
	var target: Node3D = null
	if machine and ult.active():
		var spot_to: Vector3 = said["plan"]["to"]
		# A hop comes down where the ball has rolled to by the end of the wind-up.
		if spot == SKY:
			spot_to += said["came"] * 0.25
		target = _machine(spot_to + Vector3(flat.z, 0.0, -flat.x) * 3.0)
	var legs: Array[Array] = said["legs"]
	var flown := 0
	while flown < ticks:
		if ult.phase() == "flight":
			while legs.size() <= ult.flight_leg():
				legs.append([])
			legs[ult.flight_leg()].append(player.ball_position())
			flown += 1
			_see_zones(zones, ult.flight_leg())
			if steer:
				src.hold = {"move": Vector2(1.0, 0.0)} if ult.flight_leg() == 0 else {}
			if ult.flight_leg() == 0 and not game.combat.get_node("RivetKit").beam_shapes.is_empty():
				beams[ult.current_beat()] = true
			said["caught"] = said["caught"] or game.world.on_cable()
		elif ult.phase() != "windup":
			break
		await physics_frame
	said["end"] = player.ball_position()
	said["let_go"] = player.planar_velocity()
	said["peaks"] = peaks.duplicate()
	said["landings"] = landings.duplicate()
	said["beams"] = beams
	said["zones"] = zones.values().filter(func(zone: Dictionary) -> bool: return zone["leg"] >= 0)
	if target != null and is_instance_valid(target):
		target.queue_free()
	if ult.active():
		ult.bail()
	return said


# A machine that stands still and outlives a landing.
func _machine(at: Vector3) -> Node3D:
	var one: Node3D = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(at.x, at.z, 1.0))
	one.set("live", func() -> bool: return false)
	one.set("max_hp", 5000.0)
	one.set("hp", 5000.0)
	return one


# Every warned zone in the world, with the leg it was called in and when it falls due.
func _see_zones(zones: Dictionary, leg: int) -> void:
	if game.run.class_def.id != "remembered_cannon":
		return
	for node: Node in game.ctx.root.get_children():
		if "warn_seconds" in node and "age" in node and not zones.has(node.get_instance_id()):
			zones[node.get_instance_id()] = {"leg": leg, "due": game.combat.sim_clock() + node.get("warn_seconds") - node.get("age")}


func _on_rail(p: Dictionary) -> bool:
	return p["plan"].get("legs", [{}])[0].has("rail")


# Metres a second of a leg, without its first and last tick.
func _speed(leg: Array) -> float:
	return leg[1].distance_to(leg[-2]) * Engine.physics_ticks_per_second / (leg.size() - 3) if leg.size() > 5 else 0.0


# How far a leg strays from the line of the rail, seen from above.
func _stray(leg: Array, rail: Dictionary) -> float:
	var most := 0.0
	var a := Vector2(rail["from"].x, rail["from"].z)
	var b := Vector2(rail["to"].x, rail["to"].z)
	for at: Vector3 in leg:
		var here := Vector2(at.x, at.z)
		most = maxf(most, here.distance_to(Geometry2D.get_closest_point_to_segment(here, a, b)))
	return most


func _run_checks(say: String, p: Dictionary, aside := 1.5) -> bool:
	if p["rail"]["kind"] == "zip":
		t.check(say + ": the cable had the ball", p["cable"])
	if not t.check(say + ": it runs along the rail first", _on_rail(p) and p["legs"].size() > 0, str(p["plan"].get("legs"))):
		return false
	var leg: Array = p["legs"][0]
	var came: float = p["came"].length()
	var speed := _speed(leg)
	t.check(say + ": the ball stays over the rail", _stray(leg, p["rail"]) < aside, "%.2f m off" % _stray(leg, p["rail"]))
	t.check(say + ": never slower than it came, and it does not race", speed >= came * 0.98 and speed <= came * FASTER, "came at %.1f, runs at %.1f m/s" % [came, speed])
	t.check(say + ": no cable catches it again", not p["caught"])
	return true


func _leapt(say: String, p: Dictionary, aside := 1.5) -> void:
	if not _run_checks(say, p, aside):
		return
	var run: float = p["legs"][0][0].distance_to(p["legs"][0][-1])
	t.check(say + ": a run and then a leap", p["legs"].size() > 1 and run > 4.0, "%d legs, %.1f m of rail" % [p["legs"].size(), run])
	t.check(say + ": it comes down on the spot", p["end"].distance_to(p["spot"]) < 6.0, "%s, looked at %s" % [p["end"], p["spot"]])
	var planned := 0.0
	var flown := 0.0
	for i in range(1, p["plan"]["legs"].size()):
		planned += p["plan"]["legs"][i]["seconds"]
		flown += p["legs"][i].size() / float(Engine.physics_ticks_per_second) if p["legs"].size() > i else 0.0
	t.check(say + ": the leap is not cut short", flown > planned * 0.85, "%.2f s, planned %.2f" % [flown, planned])
	t.check(say + ": one peak, in the leap", p["peaks"].size() == 1 and p["peaks"][0] > 0, str(p["peaks"]))


func _cut_all_along(say: String, p: Dictionary) -> void:
	var beats: int = p["plan"]["legs"][0]["beats"]
	# The last beat may fall on the tick that ends the run.
	t.check(say + ": the cutter fires on every beat of the run", beats > 2 and range(1, beats).all(func(beat: int) -> bool: return p["beams"].has(beat)), "%s of %d beats" % [p["beams"].keys(), beats])


func _hit_in_full(say: String, leap: Dictionary, hop: Dictionary) -> void:
	var after_run: Dictionary = leap["landings"][-1] if not leap["landings"].is_empty() else {}
	var plain: Dictionary = hop["landings"][-1] if not hop["landings"].is_empty() else {}
	t.check(say + ": the landing hits as hard as one without a run", plain.get("damage", 0.0) > 0.0 and absf(after_run.get("damage", 0.0) / plain["damage"] - 1.0) < 0.1, "%s, without a run %s" % [after_run, plain])


func _shells_together(say: String, p: Dictionary) -> void:
	var zones: Array = p["zones"]
	t.check(say + ": shells are called in the run and in the leap", [0, 1].all(func(leg: int) -> bool: return zones.any(func(zone: Dictionary) -> bool: return zone["leg"] == leg)), str(zones))
	var down: float = p["landings"][-1]["clock"] if not p["landings"].is_empty() else INF
	t.check(say + ": they all fall due when the ball lands", zones.all(func(zone: Dictionary) -> bool: return absf(zone["due"] - down) < TOGETHER_S), "the ball lands at %.2f, %s" % [down, zones])


func _ran_out(say: String, p: Dictionary) -> void:
	if not _run_checks(say, p):
		return
	var rail: Dictionary = p["rail"]
	var way: Vector3 = (rail["to"] - rail["from"]).normalized()
	var left: float = (rail["to"] - p["from"]).dot(way)
	# The ball rolls on through the wind-up, and the run is counted from its end.
	var far: float = minf(left, p["came"].length() * (LONGEST_S + game.combat.ultimate.windup_seconds()))
	var went: float = (p["end"] - p["from"]).dot(way)
	t.check(say + ": it comes down at the end or as far as 3.2 s goes", absf(went - far) < 5.0 and p["legs"].size() == 1, "%.1f m, want %.1f" % [went, far])
	t.eq(say + ": one peak", p["peaks"].size(), 1)


# From a cable, straight off it.
func _left(say: String, p: Dictionary) -> void:
	t.check(say + ": the cable had the ball", p["cable"])
	_plain(say, p)
	t.check(say + ": no cable catches it again", not p["caught"])


func _plain(say: String, p: Dictionary) -> void:
	t.check(say + ": the plain plan, with no run", not p["plan"].is_empty() and p["plan"]["path"] in ["arc", "line"] and not _on_rail(p), str(p["plan"]))
	t.check(say + ": the plan goes to the spot", not p["plan"].is_empty() and p["plan"]["to"].distance_to(p["spot"]) < 6.0, "%s, looked at %s" % [p["plan"].get("to"), p["spot"]])


func _hopped(say: String, p: Dictionary) -> void:
	t.eq(say + ": the plain hop", p["plan"].get("path"), "hop")
	var came: Vector3 = p["came"]
	t.check(say + ": the ball goes on the way it was rolling", p["let_go"].dot(came.normalized()) > came.length() * 0.3, "came %s, let go %s" % [came, p["let_go"]])
	t.check(say + ": and is not taken back", (p["end"] - p["from"]).dot(came.normalized()) > 3.0, "%s to %s" % [p["from"], p["end"]])
