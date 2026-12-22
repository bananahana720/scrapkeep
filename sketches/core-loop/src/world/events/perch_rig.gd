extends Node3D

const ARC_S := 2.0
const SPANS := 18
const BOLT := Color(1.45, 2.0, 2.4)
const ION := Color("75e6ff")
const BRASS := Color("e29548")
const STEEL := Color("3b5265")

var _trail: Array[MeshInstance3D] = []
var _left := 0.0


func setup(posts: Array[Vector3], top: Vector3) -> void:
	for foot in posts:
		_cage(Vector3(foot.x, top.y - 6.0, foot.z))
	for i in SPANS:
		var link := _bar(self, Vector3.ONE, BOLT if i % 3 else ION)
		link.visible = false
		_trail.append(link)


func jump(a: Vector3, b: Vector3, rise: float) -> void:
	_left = ARC_S
	var last := a
	var side := (b - a).normalized().cross(Vector3.UP)
	for i in SPANS:
		var t := float(i + 1) / SPANS
		var point := a.lerp(b, t) + Vector3.UP * rise * 4.0 * t * (1.0 - t)
		if i < SPANS - 1:
			point += side * (1.6 if i % 2 else -1.6) + Vector3.UP * sin(i * 4.0) * 2.3
		var segment := point - last
		var axis := Basis.looking_at(segment, Vector3.UP)
		var link := _trail[i]
		link.global_transform = Transform3D(axis.scaled_local(Vector3(0.65, 0.65, segment.length() + 0.4)), (point + last) * 0.5)
		link.show()
		last = point


func step(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.000001:
			for link in _trail:
				link.hide()


func _cage(at: Vector3) -> void:
	var cage := Node3D.new()
	add_child(cage)
	cage.global_position = at
	for i in 8:
		var rib := Node3D.new()
		cage.add_child(rib)
		rib.rotation.y = i * TAU / 8
		_bar(rib, Vector3(4.5, 0.64, 0.75), BRASS, true).position = Vector3(0, 0.32, 5.0)
		var upright := _bar(rib, Vector3(0.66, 3.8, 0.66), STEEL, true)
		upright.position = Vector3(2.0, 2.0, 5.0)
		upright.rotation.x = 0.16
		_bar(rib, Vector3(4.85, 0.36, 0.42), ION).position = Vector3(0, 3.6, 5.5)


static func dress(half: StaticBody3D, side: int) -> void:
	# Raised seams stay off the -Z face that will carry the ball.
	for end in [-1, 1]:
		var band := _bar(half, Vector3(8.18, 1.4, 15.0), STEEL, true)
		band.position.y = end * 16.8
		var rim := _bar(half, Vector3(8.24, 0.32, 15.0), BRASS, true)
		rim.position.y = end * 15.8
	for i in 5:
		var strip := _bar(half, Vector3(0.16, 6.7, 0.45), ION)
		strip.position = Vector3(-4.05 * side, (i - 2) * 6, 0)
		strip.rotation.x = 0.41 if i % 2 else -0.41
		var tread := _bar(half, Vector3(1.0, 5.0, 0.04), BRASS)
		tread.position = Vector3(side * 3.3, (i - 2) * 7.0, -7.50)


static func _bar(parent: Node3D, size: Vector3, tint: Color, lit := false) -> MeshInstance3D:
	var link := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	link.mesh = box
	link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	link.material_override = paint(tint, lit)
	parent.add_child(link)
	return link


# A ground ring can pass directly through the chase view on a fast turn.
# Discard its near pixels rather than hiding an entire distant marker.
static func paint(tint: Color, lit := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	if not lit:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	paint.distance_fade_min_distance = 5.0
	paint.distance_fade_max_distance = 10.0
	return paint
