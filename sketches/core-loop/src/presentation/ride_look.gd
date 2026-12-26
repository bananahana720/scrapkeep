extends Node
# What the ride home of a park looks like: riveted steel plates over the ground that rises for it, on rams that stand
# out at its sides, and yard lamps on laced poles. world/home_ride.gd and its parts say where, and what is solid.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Iron := preload("res://src/presentation/riveted_iron.gd")
const HomeRide := preload("res://src/world/home_ride.gd")
const Palette := preload("res://src/core/palette.gd")
const RideBank := preload("res://src/world/ride_bank.gd")
const RideLamp := preload("res://src/world/ride_lamp.gd")
const RideWind := preload("res://src/presentation/ride_wind.gd")
const RisenGround := preload("res://src/world/risen_ground.gd")
const HEAD := preload("res://assets/models/world_two/bc_run_lamp_tall.glb")

const HEAD_SCALE := 2.2
# A plate is about this long down the way, and this wide across it.
const PLATE_M := 4.2
const ACROSS_M := 3.4
const RAM_EVERY_M := 9.0
const RAM_OUT_M := 0.7
const RAM_MIN_M := 3.0
# A beam runs along a tall side at this share of its height, and a strut goes from the foot of one ram to it.
const BEAM_AT := 0.5
const BEAM_OUT_M := 0.22
const BEAM_M := 0.34
# The cream band over the edge of the bank, so that its bend can be read from the throw high above it: so far down the
# face, and so far down the back. It lies this close on the steel.
const BAND_FACE_M := 0.7
const BAND_BACK_M := 2.2
const BAND_PROUD_M := 0.04
# The bank carries the band from this height on.
const BAND_FROM_M := 1.0
# The trucks at the end. Their own paint is nearly black, and they turn their shady side to the ball.
const TRUCK := "ride_truck"
const TRUCK_SHADER := preload("res://src/presentation/ride_truck.gdshader")

var _dice := RandomNumberGenerator.new()


func dress(ride: HomeRide) -> void:
	ride.add_child(self)
	_dice.seed = 7
	for ground in ride.grounds():
		_plate(ground)
	for lamp in ride.all_lamps():
		_lamp(lamp)
	add_child(RideWind.new(ride))


static func truck_paint() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = TRUCK_SHADER
	return paint


func _plate(ground: RisenGround) -> void:
	var rows := _parted(ground.ground.rows)
	var iron := Iron.new(_dice)
	var from := 0
	var since := 0.0
	var ram := RAM_EVERY_M
	var solid: Array[PackedVector3Array] = ground.ground.rows
	var rammed := -1
	for i in range(1, rows.size()):
		var step := _middle(rows[i]).distance_to(_middle(rows[i - 1]))
		since += step
		ram += step
		if since >= PLATE_M or i == rows.size() - 1:
			_strip(iron, rows, from, i)
			from = i
			since = 0.0
		if ram >= RAM_EVERY_M and _rams(iron, solid[i]):
			if rammed >= 0:
				_struts(iron, solid[rammed], solid[i])
			rammed = i
			ram = 0.0
	if ground.ground is RideBank:
		_band(iron, solid)
	iron.show(ground.view)


# The outlines with every long side parted, so that no plate is wider than a plate is.
func _parted(rows: Array[PackedVector3Array]) -> Array[PackedVector3Array]:
	var count := rows[0].size()
	var parts := PackedInt32Array()
	for k in count:
		var wide := 0.0
		for row in rows:
			wide = maxf(wide, row[k].distance_to(row[(k + 1) % count]))
		parts.append(maxi(1, ceili(wide / ACROSS_M)))
	var out: Array[PackedVector3Array] = []
	for row in rows:
		var fine := PackedVector3Array()
		for k in count:
			for m in parts[k]:
				fine.append(row[k].lerp(row[(k + 1) % count], float(m) / parts[k]))
		out.append(fine)
	return out


# One row of plates across, from outline `a` to outline `b`.
func _strip(iron: Iron, rows: Array[PackedVector3Array], a: int, b: int) -> void:
	var count := rows[a].size()
	var ahead := (_middle(rows[b]) - _middle(rows[a])).normalized()
	var turn := 0.0
	for k in count:
		turn += (rows[a][k] - _middle(rows[a])).cross(rows[a][(k + 1) % count] - _middle(rows[a])).dot(ahead)
	var k := 0
	while k < count:
		var wide := 0.0
		var last := k
		var first := rows[a][(k + 1) % count] - rows[a][k]
		while last < count and (last == k or wide < ACROSS_M and first.angle_to(rows[a][(last + 1) % count] - rows[a][last]) < 0.5):
			wide += rows[a][last].distance_to(rows[a][(last + 1) % count])
			last += 1
		var look := iron.tone(Iron.Rivets.EDGE, Iron.Paint.IRON, 0.9)
		var long := 0.0
		for i in range(a, b):
			long += _middle(rows[i]).distance_to(_middle(rows[i + 1]))
		var s := 0.0
		for i in range(a, b):
			var step := _middle(rows[i]).distance_to(_middle(rows[i + 1]))
			# A side can grow along the plate. Its seams and rivets grow with it, or part of the plate would lie past its edge.
			var here := _across(rows[i], k, last, wide)
			var there := _across(rows[i + 1], k, last, wide)
			for m in range(k, last):
				var p := [rows[i][m], rows[i][(m + 1) % count], rows[i + 1][(m + 1) % count], rows[i + 1][m]]
				var side: Vector3 = p[1] - p[0]
				var along: Vector3 = (p[3] - p[0]).normalized()
				var out := side.cross(ahead).normalized() * signf(turn)
				if out != Vector3.ZERO:
					var across := side.normalized()
					iron.quad(iron.point(p[0], out, along, across, Vector2(s, here[m - k]), Vector2(long, wide), look),
						iron.point(p[1], out, along, across, Vector2(s, here[m - k + 1]), Vector2(long, wide), look),
						iron.point(p[2], out, along, across, Vector2(s + step, there[m - k + 1]), Vector2(long, wide), look),
						iron.point(p[3], out, along, across, Vector2(s + step, there[m - k]), Vector2(long, wide), look))
			s += step
		k = last


# How far across a plate `wide` metres wide the points `from` to `to` of an outline lie.
func _across(row: PackedVector3Array, from: int, to: int, wide: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for m in range(from, to):
		out.append(out[-1] + row[m].distance_to(row[(m + 1) % row.size()]))
	var all := maxf(out[-1], 0.001)
	for m in out.size():
		out[m] *= wide / all
	return out


# A steep side of an outline between its points k and k + 1: its low end, its high end and the way out. Empty if it is
# low or flat.
func _side(row: PackedVector3Array, k: int) -> PackedVector3Array:
	var a := row[k]
	var b := row[(k + 1) % row.size()]
	var low := a if a.y < b.y else b
	var high := b if a.y < b.y else a
	var out := Vector3(low.x - high.x, 0.0, low.z - high.z)
	if high.y - low.y < RAM_MIN_M or out.length() > (high.y - low.y) * 0.8 or out == Vector3.ZERO:
		return PackedVector3Array()
	return PackedVector3Array([low, high, out.normalized()])


# A ram on each steep side: a thick barrel below, a bright rod above, and a cap under the edge.
func _rams(iron: Iron, row: PackedVector3Array) -> bool:
	var any := false
	for k in row.size():
		var side := _side(row, k)
		if side.is_empty():
			continue
		var out := side[2] * RAM_OUT_M
		var top := side[1] + out - Vector3.UP * 0.6
		var foot := side[0] + out
		var mid := foot.lerp(top, 0.55)
		iron.round_bar(PackedVector3Array([foot, mid]), PackedFloat32Array([0.5, 0.5]), 12, Iron.Paint.CREAM)
		iron.round_bar(PackedVector3Array([mid, mid.lerp(foot, 0.04)]), PackedFloat32Array([0.62, 0.62]), 12, Iron.Paint.IRON)
		iron.round_bar(PackedVector3Array([mid, top]), PackedFloat32Array([0.26, 0.26]), 10, Iron.Paint.IRON)
		any = true
	return any


# From the top of the face over the lip to the top of the back.
func _band(iron: Iron, rows: Array[PackedVector3Array]) -> void:
	var look := iron.tone(Iron.Rivets.NONE, Iron.Paint.CREAM, 1.0)
	var last := PackedVector3Array()
	for row in rows:
		var n := row.size()
		var face := row[n - 4]
		var lip := row[n - 3]
		if lip.y - row[1].y < BAND_FROM_M:
			last = PackedVector3Array()
			continue
		var edge := PackedVector3Array([face.move_toward(row[n - 5], BAND_FACE_M), face, lip, lip.move_toward(row[n - 2], BAND_BACK_M)])
		if not last.is_empty():
			var along := (edge[1] - last[1]).normalized()
			for k in 3:
				var across := (edge[k + 1] - edge[k]).normalized()
				var out := across.cross(along).normalized()
				out *= signf(out.dot((Vector3.UP if k > 0 else face - lip)))
				var up := out * BAND_PROUD_M
				var of := Vector2(last[k].distance_to(edge[k]), edge[k].distance_to(edge[k + 1]))
				iron.quad(iron.point(last[k] + up, out, along, across, Vector2.ZERO, of, look), iron.point(last[k + 1] + up, out, along, across, Vector2(0.0, of.y), of, look),
					iron.point(edge[k + 1] + up, out, along, across, of, of, look), iron.point(edge[k] + up, out, along, across, Vector2(of.x, 0.0), of, look))
		last = edge


# Between two rams of a side: the beam along its middle, and a strut from it down to the next foot.
func _struts(iron: Iron, a: PackedVector3Array, b: PackedVector3Array) -> void:
	for k in a.size():
		var from := _side(a, k)
		var to := _side(b, k)
		if from.is_empty() or to.is_empty():
			continue
		var near := from[0].lerp(from[1], BEAM_AT) + from[2] * BEAM_OUT_M
		var far := to[0].lerp(to[1], BEAM_AT) + to[2] * BEAM_OUT_M
		iron.bar(near, far, from[2], BEAM_M, BEAM_M, Iron.Paint.IRON)
		iron.bar(near, to[0].lerp(to[1], 0.06) + to[2] * BEAM_OUT_M, from[2], BEAM_M, BEAM_M, Iron.Paint.IRON)
		iron.bar(from[1] - Vector3.UP * 0.5 + from[2] * BEAM_OUT_M, far, from[2], BEAM_M, BEAM_M, Iron.Paint.IRON)


func _middle(row: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in row:
		sum += p
	return sum / row.size()


func _lamp(lamp: RideLamp) -> void:
	var glass: Array[StandardMaterial3D] = []
	var show := func() -> void:
		if glass.is_empty():
			for pole in lamp.poles:
				_pole(pole, lamp.way, glass)
			for at in lamp.singles:
				_head(lamp, at, lamp.way, glass)
		for pane in glass:
			_light(pane, lamp.state)
	lamp.changed.connect(show)
	show.call()


func _light(pane: StandardMaterial3D, state: int) -> void:
	var paint: Color = [Palette.SAND.darkened(0.6), Palette.SAND, Palette.AMBER][state]
	pane.albedo_color = paint
	pane.emission_enabled = state != RideLamp.OUT
	pane.emission = paint
	FlashGuard.set_emission(pane, minf(state, 1.0) * 0.7, [0.0, 0.7, 2.4][state])


func _pole(pole: Dictionary, way: Vector2, glass: Array[StandardMaterial3D]) -> void:
	var inward: Vector3 = pole.inward
	var iron := Iron.new(_dice)
	var foot: Vector3 = Vector3.DOWN * pole.tall * 0.5
	var head := -foot
	var arm := RideLamp.ARM_M
	iron.laced(foot, head, inward, inward.cross(Vector3.UP), RideLamp.THICK_M, Iron.Paint.CREAM)
	iron.bar(head - Vector3.UP * 0.3, head - Vector3.UP * 0.3 + inward * arm, Vector3.UP, 0.3, 0.3, Iron.Paint.CREAM)
	iron.bar(head - Vector3.UP * 2.2, head - Vector3.UP * 0.4 + inward * arm * 0.6, Vector3.UP, 0.18, 0.18, Iron.Paint.IRON)
	iron.show(pole.view)
	_head(pole.view, head + inward * arm + Vector3.DOWN * RideLamp.DROP_M, way, glass)


func _head(parent: Node3D, at: Vector3, way: Vector2, glass: Array[StandardMaterial3D]) -> void:
	var head: Node3D = HEAD.instantiate()
	parent.add_child(head)
	head.position = at
	head.scale = Vector3.ONE * HEAD_SCALE
	# Its glass looks at whoever comes.
	head.rotation.y = atan2(-way.x, -way.y)
	for mesh: MeshInstance3D in head.find_children("Lamp*", "MeshInstance3D", true, false):
		var pane := mesh.get_active_material(0).duplicate() as StandardMaterial3D
		mesh.material_override = pane
		glass.append(pane)
