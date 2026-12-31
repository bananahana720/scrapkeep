extends SceneTree
# The Pit's line of throwing machines as a park hosts it (throw_line.gd), on a flat floor.
# (a) the row has no faults, and a target that is not there is named;
# (b) a full line opens the bin and brings the deck up; a lone hit on the last machine does neither;
# (c) the bin pours again once it has refilled, and the deck stays up;
# (d) 60, 90 and 120 Hz pass the ball through the same machines and throw it the same way;
# (e) of two machines met in one tick the nearer one throws, whichever row comes first;
# (f) a ball at rest beside a machine, or leaving it, is let alone, and no machine throws slower than it was hit;
# (g) a boost from 0.15 s before the touch to 0.1 s after it throws farther and along the aim; one outside that,
#     or one of many in a row, changes nothing. Only the first machine of a line turns that aim toward the next one.
# (h) the first machine alone asks to be hit: its mouth opens and snaps shut with nobody near, at the same beat at 60, 90
#     and 120 Hz, a hit shuts it at once, its plate lies in the face, and it leaves the ball's way free.
# (i) one lamp burns at a time: on the first machine, after a hit on the one it throws to, and when the line is over
#     or has run out on the first again.
# (j) a machine between the lens and the ball is seen through, and only that one; from in front all of them are whole.
# (k) every solid of the line has the place and size it was tuned with, and nothing of the picture is solid.
# (l) a hit moves each machine and it comes back to where it stood; the arm on the first machine points at the one that is
#     called after it, hangs while the first is called, and moves alike at 60, 90 and 120 Hz.
# PLANT --plant-fat -> [the solids of the buffer are the tuned ones]: (k) one solid is a centimetre wider
# PLANT --plant-shut -> [a full line pours the bin]: (b) the bin asks for more hits than the line has
# PLANT --plant-deaf -> [a boost +0.03 s from the touch throws along the aim, and farther]: (g) the boost key never reaches the machine
# PLANT --plant-blind -> [a ball behind the tipple is seen through it]: (j) nobody looks what stands between the lens and a ball behind a machine
# PLANT --plant-still -> [the mouth beats with nobody near, alike at every rate]: (h) the mouth never gets its time

const T := preload("res://tests/support/t.gd")
const ThrowLine := preload("res://src/world/throw_line.gd")
const ThrowPlayer := preload("res://tests/support/throw_player.gd")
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
	_t.check("a well-timed line runs all four", hits.size() >= 4, str(hits.map(func(h): return h[0])))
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
	_timing(row)
	_mouth(row)
	_lamps(row)
	_lens(row)
	_solids(row)
	_moves(row)
	quit(_t.verdict())


func _line(row: Dictionary) -> ThrowLine:
	var line := ThrowLine.new()
	root.add_child(line)
	line.setup(null, row, func(_x: float, _z: float) -> float: return 0.0, G)
	line.set_physics_process(false)
	return line


# A ball without an engine: it flies, and rolls on where it lands. Its player boosts shortly before each touch,
# aiming at the machine after it.
func _fly(line: ThrowLine, rate: int) -> Array:
	var dt := 1.0 / rate
	var ball := Vector3(ThrowPlayer.ROAD.x, 1.0, ThrowPlayer.ROAD.y)
	var velocity := Vector3(sin(deg_to_rad(ThrowPlayer.ROAD_DEG)), 0.0, cos(deg_to_rad(ThrowPlayer.ROAD_DEG))) * 26.0
	var out := []
	var all: Array = line.machines.machines
	var pressed_for := -1
	for i in 7 * rate:
		var k := out.size()
		var to := line.machines.strike_point(k + 1) if k + 1 < all.size() else Vector3(0.0, 1.0, 255.0)
		var press := k < all.size() and pressed_for < k and not ThrowMachines.touch(all[k], ball, velocity, 0.08).is_empty()
		if press:
			pressed_for = k
		var push := line.step(dt, ball, velocity, to - ball, press)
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
	_t.check("no throw is slower over the ground than the hit", least > 1.0, "least gain %.2f m/s" % least)


# One ball square on the first machine at 26 m/s, the keys pressed at these moments before (+) or after (-) the touch.
# `after` hits went before it.
func _hit(row: Dictionary, presses: Array, aim: Vector3, after := 1) -> Dictionary:
	var line := _line(row)
	for k in after:
		var other := deg_to_rad(float(row["machines"][k + 1]["face_deg"]))
		line.step(1.0 / 90.0, line.machines.strike_point(k + 1), Vector3(sin(other), 0.0, cos(other)) * -20.0)
	var first: Dictionary = row["machines"][0]
	var face := deg_to_rad(float(first["face_deg"]))
	var out := Vector3(sin(face), 0.0, cos(face))
	var dt := 1.0 / 90.0
	var velocity := -out * 26.0
	var ball: Vector3 = line.machines.strike_point(0) + out * 26.0
	var got := {"came": 26.0, "late": false, "timed": false}
	line.thrown.connect(func(hit: Dictionary): got.merge(hit, true))
	for i in 126:
		var before := 1.0 - i * dt
		var press := presses.any(func(at): return before <= at and before + dt > at)
		velocity += line.step(dt, ball, velocity, aim, press and not T.plant_active("--plant-deaf"))
		ball += velocity * dt
		ball.y = 1.0
		velocity.y = 0.0
	line.queue_free()
	return got


func _timing(row: Dictionary) -> void:
	var face := deg_to_rad(float(row["machines"][0]["face_deg"]))
	var aim := Vector3(sin(face), 0.0, cos(face)).rotated(Vector3.UP, 0.6)
	var plain := _flat(_hit(row, [], aim))
	for at in [0.13, 0.03, -0.03, -0.08]:
		var hit := _flat(_hit(row, [at], aim))
		_t.check("a boost %+.2f s from the touch throws along the aim, and farther" % at,
			hit.angle_to(aim) < 0.01 and hit.length() > plain.length() + 3.0, "%.1f deg off, %.1f against %.1f m/s" % [rad_to_deg(hit.angle_to(aim)), hit.length(), plain.length()])
	var next := _line(row)
	var way: Vector3 = next.machines.strike_point(1) - next.machines.strike_point(0)
	next.queue_free()
	var keys := way.normalized().rotated(Vector3.UP, deg_to_rad(20.0))
	var first := _flat(_hit(row, [0.03], keys, 0))
	_t.check("the first machine helps the aim along", rad_to_deg(first.angle_to(way)) > 9.0 and rad_to_deg(first.angle_to(way)) < 13.0, "%.1f of 20 deg left" % rad_to_deg(first.angle_to(way)))
	for presses in [[0.25], [-0.15], range(12).map(func(i): return 0.9 - i * 0.1)]:
		var hit := _hit(row, presses, aim)
		_t.check("a boost at %s is no timing and costs nothing" % str(presses.slice(0, 2)), not hit["timed"] and absf(_flat(hit).length() - plain.length()) < 0.1)


func _mouth(row: Dictionary) -> void:
	var two := row.duplicate(true)
	two["machines"][1]["invites"] = true
	_t.check("two first machines are a fault", str(ThrowLine.faults(two)).contains("hit first"))
	var beats := []
	var low := INF
	var least := INF
	var most := 0.0
	for rate in [60, 90, 120]:
		var line := _line(row)
		var mouth = line.mouth
		for i in 12 * rate:
			line.step(0.0 if T.plant_active("--plant-still") else 1.0 / rate, Vector3.INF, Vector3.ZERO)
			least = minf(least, mouth.open)
			most = maxf(most, mouth.open)
			if rate == 60:
				low = minf(low, _hangs(mouth, row["machines"][0]))
		beats.append(mouth.snaps)
		line.queue_free()
	_t.check("the mouth beats with nobody near, alike at every rate", beats == [5, 5, 5], str(beats))
	_t.check("it opens all the way and shuts all the way", least < 0.01 and most > 0.99, "%.2f to %.2f" % [least, most])
	_t.check("nothing of it hangs in the ball's way", low > ThrowMachines.Tuning.RADIUS * 3.0, "%.1f m over the floor" % low)
	var hit := _line(row)
	while hit.mouth.open < 0.9:
		hit.step(1.0 / 90.0, Vector3.INF, Vector3.ZERO)
	var out: Vector3 = hit.get_node("belt").global_basis.z
	var threw := hit.step(1.0 / 90.0, hit.machines.strike_point(0), -out * 20.0)
	for i in 20:
		hit.step(1.0 / 90.0, Vector3.INF, Vector3.ZERO)
	_t.check("a hit shuts it at once", threw != Vector3.ZERO and hit.mouth.open < 0.01, "%.2f open" % hit.mouth.open)
	_t.check("nothing of it is solid", hit.mouth.find_children("*", "CollisionObject3D", true, false).is_empty() and hit.mouth.find_children("*", "CollisionShape3D", true, false).is_empty())
	var front := -INF
	var plate: Node3D = hit.get_node("belt/Rig/Part/Plate")
	for view in plate.get_children():
		front = maxf(front, plate.position.z + view.mesh.get_aabb().end.z)
	hit.queue_free()
	_t.check("the round plate lies in the face the ball meets", front > 0.5 and front <= float(row["machines"][0]["size"][2]) * 0.5, "%.2f m before the middle" % front)


func _lamps(row: Dictionary) -> void:
	var line := _line(row)
	var seen := [line.called()]
	for k in 4:
		var out: Vector3 = line.get_node(String(row["machines"][k]["id"])).global_basis.z
		line.step(1.0 / 90.0, line.machines.strike_point(k), -out * 20.0)
		seen.append(line.called())
		var burning := line.find_children("Mark", "", true, false).filter(func(mark): return mark.lit)
		_t.check("one lamp burns after hit %d" % (k + 1), burning.size() == 1, str(burning.size()))
	_t.check("the lamp goes ahead of the ball and home at the end", seen == ["belt", "buffer", "stamp", "tipple", "belt"], str(seen))
	var out: Vector3 = line.get_node("belt").global_basis.z
	for i in 40:
		line.step(1.0 / 90.0, Vector3(0.0, 1.0, 0.0), Vector3.ZERO)
	line.step(1.0 / 90.0, line.machines.strike_point(0), -out * 20.0)
	var called := line.called()
	for i in 90 * 5 + 2:
		line.step(1.0 / 90.0, Vector3(0.0, 1.0, 0.0), Vector3.ZERO)
	_t.check("a line that runs out calls to the first again", called == "buffer" and line.called() == "belt", "%s, then %s" % [called, line.called()])
	line.queue_free()


func _lens(row: Dictionary) -> void:
	var line := _line(row)
	var buffer: Node3D = line.get_node("buffer")
	var ball := buffer.to_global(Vector3(0.0, 1.0, 4.0))
	for view in [[Vector3(2.0, 5.0, -5.0), true], [Vector3(2.0, 5.0, 12.0), false]]:
		line.see_through(buffer.to_global(view[0]), ball)
		var thin: Array = row["machines"].map(func(m): return m["id"]).filter(func(id):
			return line.get_node(String(id)).find_children("*", "GeometryInstance3D", true, false).all(func(part): return part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY))
		_t.check("from %s the buffer is %s" % ["behind" if view[1] else "in front", "seen through" if view[1] else "whole"],
			thin == (["buffer"] if view[1] else []), str(thin))
	# The ball rolls round the back: whole machines and the hanging arm must give way there too.
	var tipple: Node3D = line.get_node("tipple")
	var hidden := func(node: Node): return node.find_children("*", "GeometryInstance3D", true, false).all(func(part):
		return part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	if not T.plant_active("--plant-blind"):
		line.see_through(tipple.to_global(Vector3(1.0, 5.0, 1.8)), tipple.to_global(Vector3(0.0, 1.0, -7.0)))
	_t.check("a ball behind the tipple is seen through it", hidden.call(tipple))
	var arm: Node3D = line.get_node("belt/Pointer/Arm")
	var board: Node3D = arm.get_node("Board")
	var hub := board.to_global(Vector3(5.0, 0.0, 0.0))
	var side := board.global_basis.z.normalized() * 4.0
	line.see_through(hub + side + Vector3.UP * 2.0, hub - side)
	_t.check("the arm in the way is left out", hidden.call(arm))
	line.see_through(hub + side * 6.0, hub + side * 4.0)
	_t.check("the arm comes back", not hidden.call(arm))
	for rate: int in [60, 90, 120]:
		line.see_through(hub + side + Vector3.UP * 2.0, hub - side, 1.0 / rate)
		var ticks := 0
		while hidden.call(arm) and ticks < rate:
			line.see_through(hub + side * 6.0, hub + side * 4.0, 1.0 / rate)
			ticks += 1
		_t.check("the arm never blinks, at %d Hz" % rate, absf(float(ticks) / rate - 0.3) < 0.03, "%.2f s" % (float(ticks) / rate))
	var out_of_sight := func(): return line.find_children("*", "GeometryInstance3D", true, false).filter(func(part):
		return part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY).size()
	for rate: int in [60, 90, 120]:
		line.clear_view(tipple.to_global(Vector3(1.0, 5.0, 1.8)), tipple.to_global(Vector3(0.0, 1.0, -7.0)), 1.0 / rate)
		var before: int = out_of_sight.call()
		var away := hub + Vector3.UP * 1000.0
		@warning_ignore("integer_division")
		for i in rate / 2 if not T.plant_active("--plant-stuck") else 0:
			line.clear_view(away, away + Vector3.RIGHT * 8.0, 1.0 / rate)
		_t.check("a lens gone far away at once leaves nothing out, at %d Hz" % rate, before > 0 and out_of_sight.call() == 0, "%d, then %d" % [before, out_of_sight.call()])
	# Far away nothing is asked, so no piece may stand that far from every machine, with room for lens and ball.
	var stands: Array = row["machines"].map(func(m): return line.get_node(String(m["id"])).global_position)
	var furthest := 0.0
	for part: GeometryInstance3D in line.find_children("*", "GeometryInstance3D", true, false):
		if line.deck.is_ancestor_of(part) or part.get_path().get_concatenated_names().contains("/Bin"):
			continue
		var box := part.global_transform * part.get_aabb()
		furthest = maxf(furthest, stands.map(func(at): return at.distance_to(box.get_center()) + box.size.length() * 0.5).min())
	_t.check("every piece of a machine stands near one", furthest > 1.0 and furthest < line.VIEW_M - 50.0, "%.1f m at most" % furthest)
	line.see_through(line.mouth.to_global(Vector3(3.0, 4.0, 3.0)), line.mouth.to_global(Vector3(0.0, 1.0, 8.0)))
	_t.check("the mouth that asks stays in the picture", not line.mouth.find_children("*", "GeometryInstance3D", true, false).any(func(part):
		return part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY))
	line.queue_free()


# Size, then place in the body it belongs to.
const SOLIDS := {
	"belt": [[Vector3(35.06, 4.0, 1.16), Vector3(0.0, 2.0, 0.0)]],
	"buffer": [[Vector3(18.76, 4.0, 1.76), Vector3(0.0, 2.0, 0.0)]],
	"stamp": [[Vector3(11.76, 6.0, 4.76), Vector3(0.0, 3.0, 0.0)], [Vector3(0.9, 13.0, 0.9), Vector3(-5.35, 6.5, 0.0)], [Vector3(0.9, 13.0, 0.9), Vector3(5.35, 6.5, 0.0)]],
	"tipple": [[Vector3(12.76, 4.0, 1.76), Vector3(0.0, 2.0, 0.0)]],
	"Bin": [[Vector3(0.55, 9.6, 0.55), Vector3(0.0, 4.8, 4.5)], [Vector3(7.6, 3.2, 5.4), Vector3(0.0, 8.4, 0.0)]],
}


func _solids(row: Dictionary) -> void:
	var line := _line(row)
	if T.plant_active("--plant-fat"):
		line.get_node("buffer").find_children("*", "CollisionShape3D", true, false)[0].shape.size.x += 0.01
	var count := 1
	for id in SOLIDS:
		var got := line.get_node(String(id)).find_children("*", "CollisionShape3D", true, false).map(func(holder):
			var shape = holder.shape
			return [shape.size if shape is BoxShape3D else Vector3(shape.radius, shape.height, shape.radius), holder.position])
		count += got.size()
		var off := INF if got.size() != SOLIDS[id].size() else 0.0
		for i in mini(got.size(), SOLIDS[id].size()):
			off = maxf(off, maxf(got[i][0].distance_to(SOLIDS[id][i][0]), got[i][1].distance_to(SOLIDS[id][i][1])))
		_t.check("the solids of the %s are the tuned ones" % id, off < 0.0005, "%.4f m off" % off)
	_t.eq("and there is no other solid but the deck", line.find_children("*", "CollisionShape3D", true, false).size(), count)
	line.queue_free()


func _moves(row: Dictionary) -> void:
	var swings := []
	for rate in [60, 90, 120]:
		var line := _line(row)
		var arm: Node3D = line.get_node("belt/Pointer/Arm")
		var hung := arm.global_basis.x.y
		var places := []
		for k in 4:
			var id := String(row["machines"][k]["id"])
			var part: Node3D = line.get_node(id + "/Rig/Part")
			var out: Vector3 = line.get_node(id).global_basis.z
			var most := 0.0
			line.step(1.0 / rate, line.machines.strike_point(k), -out * 20.0)
			for i in roundi(rate * 1.5):
				line.step(1.0 / rate, Vector3(0.0, 1.0, 0.0), Vector3.ZERO)
				most = maxf(most, part.position.length() + part.rotation.length())
			places.append(most > 0.2 and part.transform.is_equal_approx(Transform3D.IDENTITY))
			if k == 0:
				var way: Vector3 = line.get_node("buffer").global_position - arm.global_position
				swings.append(rad_to_deg(Vector2(arm.global_basis.x.x, arm.global_basis.x.z).angle_to(Vector2(way.x, way.z))))
				_t.check("the arm hangs, then points at the next machine, at %d Hz" % rate, hung < -0.99 and absf(swings[-1]) < 2.0 and absf(arm.global_basis.x.y) < 0.2, "%.1f deg off" % swings[-1])
			elif k == 1:
				_t.check("and hangs again once that one is hit, at %d Hz" % rate, arm.global_basis.x.y < -0.99)
		_t.check("each machine moves on a hit and comes back, at %d Hz" % rate, places == [true, true, true, true], str(places))
		line.queue_free()


# How low the mouth reaches in front of the machine's face.
func _hangs(mouth: Node3D, row: Dictionary) -> float:
	var low := INF
	for view in mouth.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = view.mesh.get_aabb()
		for k in 8:
			var at: Vector3 = mouth.global_transform.affine_inverse() * (view.global_transform * box.get_endpoint(k))
			if at.z > float(row["size"][2]) * 0.5:
				low = minf(low, at.y)
	return low


func _flat(hit: Dictionary) -> Vector3:
	var v: Vector3 = hit.get("velocity", Vector3.ZERO)
	return Vector3(v.x, 0.0, v.z)
