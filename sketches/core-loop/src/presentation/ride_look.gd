extends Node
# What the ride home of a park looks like: riveted steel plates over the ground that rises for it, on rams that stand
# out at its sides, and yard lamps on laced poles. world/home_ride.gd and its parts say where, and what is solid.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Iron := preload("res://src/presentation/riveted_iron.gd")
const HomeRide := preload("res://src/world/home_ride.gd")
const Palette := preload("res://src/core/palette.gd")
const RideLamp := preload("res://src/world/ride_lamp.gd")
const RisenGround := preload("res://src/world/risen_ground.gd")
const HEAD := preload("res://assets/models/world_two/bc_run_lamp_tall.glb")

const HEAD_SCALE := 2.2
# A plate is about this long down the way, and this wide across it.
const PLATE_M := 4.2
const ACROSS_M := 3.4
const RAM_EVERY_M := 9.0
const RAM_OUT_M := 0.7
const RAM_MIN_M := 3.0

var _dice := RandomNumberGenerator.new()


func dress(ride: HomeRide) -> void:
	ride.add_child(self)
	_dice.seed = 7
	for ground in ride.grounds():
		_plate(ground)
	for lamp in ride.all_lamps():
		_lamp(lamp)


func _plate(ground: RisenGround) -> void:
	var rows: Array[PackedVector3Array] = ground.ground.rows
	var iron := Iron.new(_dice)
	var from := 0
	var since := 0.0
	var ram := RAM_EVERY_M
	for i in range(1, rows.size()):
		var step := _middle(rows[i]).distance_to(_middle(rows[i - 1]))
		since += step
		ram += step
		if since >= PLATE_M or i == rows.size() - 1:
			_strip(iron, rows, from, i)
			from = i
			since = 0.0
		if ram >= RAM_EVERY_M and _rams(iron, rows[i]):
			ram = 0.0
	iron.show(ground.view)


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
			var t := 0.0
			for m in range(k, last):
				var p := [rows[i][m], rows[i][(m + 1) % count], rows[i + 1][(m + 1) % count], rows[i + 1][m]]
				var side: Vector3 = p[1] - p[0]
				var along: Vector3 = (p[3] - p[0]).normalized()
				var next := t + side.length()
				var out := side.cross(ahead).normalized() * signf(turn)
				if out != Vector3.ZERO:
					var across := side.normalized()
					iron.quad(iron.point(p[0], out, along, across, Vector2(s, t), Vector2(long, wide), look),
						iron.point(p[1], out, along, across, Vector2(s, next), Vector2(long, wide), look),
						iron.point(p[2], out, along, across, Vector2(s + step, next), Vector2(long, wide), look),
						iron.point(p[3], out, along, across, Vector2(s + step, t), Vector2(long, wide), look))
				t = next
			s += step
		k = last


# A ram on each steep side: a thick barrel below, a bright rod above, and a cap under the edge.
func _rams(iron: Iron, row: PackedVector3Array) -> bool:
	var any := false
	for k in row.size():
		var a := row[k]
		var b := row[(k + 1) % row.size()]
		var low := a if a.y < b.y else b
		var high := b if a.y < b.y else a
		if high.y - low.y < RAM_MIN_M or Vector2(high.x - low.x, high.z - low.z).length() > (high.y - low.y) * 0.8:
			continue
		var out := Vector3(low.x - high.x, 0.0, low.z - high.z).normalized() * RAM_OUT_M
		if out == Vector3.ZERO:
			continue
		var top := high + out - Vector3.UP * 0.6
		var foot := low + out
		var mid := foot.lerp(top, 0.55)
		iron.round_bar(PackedVector3Array([foot, mid]), PackedFloat32Array([0.5, 0.5]), 12, Iron.Paint.CREAM)
		iron.round_bar(PackedVector3Array([mid, mid.lerp(foot, 0.04)]), PackedFloat32Array([0.62, 0.62]), 12, Iron.Paint.IRON)
		iron.round_bar(PackedVector3Array([mid, top]), PackedFloat32Array([0.26, 0.26]), 10, Iron.Paint.IRON)
		any = true
	return any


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
