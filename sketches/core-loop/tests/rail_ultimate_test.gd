# smoke: solo fixed-fps=30 timeout=240s
# slow: one start of the park takes most of it, and ten flights are played in full
# guards: src/combat/ultimate.gd along_rail ridden_rail _pace_rail _runs_to_leap _begin_flight _carrier
# guards: src/combat/kest_kit.gd _fly start
extends SceneTree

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
# Ticks of flight that show a plan is under way.
const SHORT := 40

var t := T.new("rail_ultimate_test")
var game: Variant
var src := Intent.Scripted.new()
var peaks: Array[int] = []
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
	for rail: Dictionary in game.combat.get_node("RivetKit").map_rails():
		rails[rail["id"]] = rail
	for id: String in PILOTS:
		_wear(id)
		var who: String = PILOTS[id]
		# Sable's is a run of one or two beats, where whole beats cost the most.
		var ahead := 30.0 if who == "Sable" else 55.0
		_leapt("%s, cable, a spot %d m ahead" % [who, ahead], await _play("ledge_cable", Vector2(ahead, 6.0)))
		_hopped(who + ", no rail, nothing in the sights", await _play("", SKY))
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


# One press of the ultimate, from the catch to the landing, or to `ticks` of its flight. `look` is a spot on the ground, metres ahead and aside.
func _play(rail_id: String, look: Variant, ticks := 900) -> Dictionary:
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
	game.camera.yaw = atan2(-flat.x, -flat.z)
	game.camera.pitch = 0.9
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
	var said := {"cable": game.world.on_cable(), "spot": spot, "rail": rails.get(rail_id, {}), "caught": false, "legs": [] as Array[Array]}
	src.press = {"ultimate_pressed": true}
	for i in 3:
		said["from"] = player.ball_position()
		said["came"] = player.planar_velocity()
		await physics_frame
		if ult.active():
			break
	said["plan"] = ult.last_plan.duplicate(true) if ult.active() else {}
	var legs: Array[Array] = said["legs"]
	var flown := 0
	while flown < ticks:
		if ult.phase() == "flight":
			while legs.size() <= ult.flight_leg():
				legs.append([])
			legs[ult.flight_leg()].append(player.ball_position())
			flown += 1
			said["caught"] = said["caught"] or game.world.on_cable()
		elif ult.phase() != "windup":
			break
		await physics_frame
	said["end"] = player.ball_position()
	said["let_go"] = player.planar_velocity()
	said["peaks"] = peaks.duplicate()
	if ult.active():
		ult.bail()
	return said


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


func _run_checks(say: String, p: Dictionary) -> bool:
	if p["rail"]["kind"] == "zip":
		t.check(say + ": the cable had the ball", p["cable"])
	if not t.check(say + ": it runs along the rail first", _on_rail(p) and p["legs"].size() > 0, str(p["plan"].get("legs"))):
		return false
	var leg: Array = p["legs"][0]
	var came: float = p["came"].length()
	var speed := _speed(leg)
	t.check(say + ": the ball stays over the rail", _stray(leg, p["rail"]) < 1.5, "%.2f m off" % _stray(leg, p["rail"]))
	t.check(say + ": never slower than it came, and it does not race", speed >= came * 0.98 and speed <= came * FASTER, "came at %.1f, runs at %.1f m/s" % [came, speed])
	t.check(say + ": no cable catches it again", not p["caught"])
	return true


func _leapt(say: String, p: Dictionary) -> void:
	if not _run_checks(say, p):
		return
	var run: float = p["legs"][0][0].distance_to(p["legs"][0][-1])
	t.check(say + ": a run and then a leap", p["legs"].size() > 1 and run > 4.0, "%d legs, %.1f m of rail" % [p["legs"].size(), run])
	t.check(say + ": it comes down on the spot", p["end"].distance_to(p["spot"]) < 6.0, "%s, looked at %s" % [p["end"], p["spot"]])
	t.check(say + ": one peak, in the leap", p["peaks"].size() == 1 and p["peaks"][0] > 0, str(p["peaks"]))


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
