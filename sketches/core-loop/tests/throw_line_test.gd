extends SceneTree
# The Pit's line of throwing machines as a park hosts it (throw_line.gd), on a flat floor.
# (a) the row has no faults, and a target that is not there is named;
# (b) a full line opens the bin and brings the deck up; a lone hit on the last machine does neither;
# (c) the bin pours again once it has refilled, and the deck stays up;
# (d) 60, 90 and 120 Hz pass the ball through the same machines and throw it the same way;
# (e) of two machines met in one tick the nearer one throws, whichever row comes first;
# (f) a ball at rest beside a machine, or leaving it, is let alone, and no machine throws slower than it was hit.
# PLANT --plant-shut -> (b) the bin asks for more hits than the line has

const T := preload("res://tests/support/t.gd")
const ThrowLine := preload("res://src/world/throw_line.gd")
const ThrowMachines := preload("res://src/world/throw_machines.gd")

const G := 26.0

var _t := T.new("throw_line_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var row: Dictionary = ThrowLine.rows_of("park_pit")[0]
	_t.check("the row can be built", ThrowLine.faults(row).is_empty(), str(ThrowLine.faults(row)))
	var bad := row.duplicate(true)
	bad["machines"][0]["next"] = ["nowhere"]
	_t.check("a missing target is named", str(ThrowLine.faults(bad)).contains("nowhere"))
	if T.plant_active("--plant-shut"):
		row["bin"]["needs"] = 9
	var line := _line(row)
	var hits := _fly(line, 90)
	_t.check("the cable's line runs all four", hits.size() >= 4, str(hits.map(func(h): return h[0])))
	_t.check("a full line pours the bin", line.poured == 1, "poured %d" % line.poured)
	for i in 180:
		line.step(1.0 / 90.0, Vector3.INF, Vector3.ZERO)
	_t.check("the deck is up", line.deck.is_up())
	for i in 92:
		line.step(1.0, Vector3.INF, Vector3.ZERO)
	_fly(line, 90)
	_t.check("a refilled bin pours again and the deck stays", line.poured == 2 and line.deck.is_up(), "poured %d" % line.poured)
	line.queue_free()
	var lone := _line(row)
	var tipple: Dictionary = row["machines"][3]
	var face := deg_to_rad(float(tipple["face_deg"]))
	var out := Vector3(sin(face), 0.0, cos(face))
	var foot := Vector3(tipple["at"][0], 1.0, tipple["at"][1])
	lone.step(1.0 / 90.0, foot + out * 2.1, -out * 20.0)
	_t.check("a lone last hit leaves the bin shut", lone.machines.chain == 1 and lone.poured == 0 and not lone.deck.is_up(), "chain %d" % lone.machines.chain)
	var rest := _line(row)
	_t.check("a ball at rest is let alone", rest.step(1.0 / 90.0, foot + out * 2.05, Vector3.ZERO) == Vector3.ZERO)
	_t.check("a ball leaving is let alone", rest.step(1.0 / 90.0, foot + out * 2.05, out * 5.0) == Vector3.ZERO)
	_rates(row)
	_order()
	_speeds()
	print("%s: %d checks, %d failures" % ["PASS" if _t.failures == 0 else "FAIL", _t.checks, _t.failures])
	quit(1 if _t.failures > 0 else 0)


func _line(row: Dictionary) -> ThrowLine:
	var line := ThrowLine.new()
	root.add_child(line)
	line.setup(null, row, func(_x: float, _z: float) -> float: return 0.0, G)
	line.set_physics_process(false)
	return line


# A ball without an engine: it flies, and rolls on where it lands.
func _fly(line: ThrowLine, rate: int) -> Array:
	var dt := 1.0 / rate
	var ball := Vector3(111.0, 1.0, 100.0)
	var velocity := Vector3(sin(deg_to_rad(-26.5)), 0.0, cos(deg_to_rad(-26.5))) * 26.0
	var out := []
	for i in 7 * rate:
		var push := line.step(dt, ball, velocity)
		if push != Vector3.ZERO:
			velocity += push
			out.append([line.machines.machines.filter(func(m): return m["rest"] == ThrowMachines.REST_S)[0]["row"]["id"], velocity])
		ball += velocity * dt
		velocity.y -= G * dt
		if ball.y < 1.0:
			ball.y = 1.0
			velocity.y = 0.0
	return out


func _rates(row: Dictionary) -> void:
	var want := []
	for rate in [60, 90, 120]:
		var line := _line(row)
		var got := _fly(line, rate)
		line.queue_free()
		if want.is_empty():
			want = got
			continue
		var worst := 0.0
		for i in mini(4, mini(got.size(), want.size())):
			worst = maxf(worst, rad_to_deg((got[i][1] as Vector3).angle_to(want[i][1])))
		_t.check("%d Hz runs the line 60 Hz runs" % rate, got.size() == want.size() and worst < 4.0
			and range(got.size()).all(func(i): return got[i][0] == want[i][0]), "worst turn %.1f deg" % worst)


func _order() -> void:
	var near := {"id": "near", "kind": "belt", "at": [0.0, 2.0], "face_deg": 180, "size": [6, 4, 1], "next": [[0, -50]]}
	var far := {"id": "far", "kind": "belt", "at": [0.0, 2.2], "face_deg": 180, "size": [6, 4, 1], "next": [[0, -50]]}
	for rows in [[near, far], [far, near]]:
		var m := ThrowMachines.new()
		root.add_child(m)
		m.setup(rows, func(_x: float, _z: float) -> float: return 0.0, G)
		var hit := m.step(1.0 / 60.0, Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 45.0))
		_t.eq("the nearer of two throws, %s first" % rows[0]["id"], hit.get("id", ""), "near")
		m.queue_free()


func _speeds() -> void:
	var least := INF
	for speed in range(1, 61):
		for level in 4:
			var out := ThrowMachines.throw_velocity(Vector3(0.3, 0.0, 1.0).normalized() * speed, Vector3.FORWARD, Vector3.ZERO, level, [Vector3(20.0, 1.0, -30.0)] as Array[Vector3], 0.5, G)
			least = minf(least, Vector2(out["velocity"].x, out["velocity"].z).length() - speed)
	_t.check("no throw is slower over the ground than the hit", least >= ThrowMachines.GAIN_FAST - 0.001, "least gain %.2f m/s" % least)
