extends RefCounted

# The same enemies work the machine and defend it. Spawn on approach,
# outside the throw corridor. A released worker never returns to the post.
const Bodies := preload("res://src/world/enemy_camp_bodies.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const WorkStrokes := preload("res://src/world/work_strokes.gd")
const WAKE_M := 108.0
const NOTICE_M := 17.0
# So long after the landing nobody comes. Longer, and the ball crosses the whole first deck and its throw alone.
const SETTLE_S := 4.0

class Station:
	var home: Dictionary
	var at: Vector3
	var forward: Vector3
	var side: Vector3
	var hands := []
	var staffed := false
	var fighting := false
	var job: Node3D
	var moving: Node3D

var _posts := {}
var _world
var _time := 0.0
var _draw := false


func build(world, draw: bool, parent: Node3D) -> void:
	_world = world
	_draw = draw
	for home in world.terrain.map().park.home_rows:
		var s := Station.new()
		s.home = home
		var post: Dictionary = home.post
		s.at = world.terrain.drop_point(post.at[0], post.at[1], 0.0)
		s.forward = Bodies.door_forward(home.enemy, post.yaw_deg)
		s.side = s.forward.cross(Vector3.UP)
		_posts[home.id] = s
		if draw:
			_dress(s, parent)


func stop(id: String) -> void:
	var s: Station = _posts.get(id)
	if s == null:
		return
	if s.job != null:
		s.job.visible = false
	_posts.erase(id)


func quiet() -> bool:
	return _time < SETTLE_S or _world.launch.flying()


func step(delta: float) -> void:
	_time += delta
	var ctx = _world.ctx
	var ball: Vector3 = ctx.player.shown_position()
	for s: Station in _posts.values():
		var distance := ball.distance_to(s.at)
		if distance > WAKE_M:
			continue
		if _draw:
			_animate(s)
		if ctx.calm or not ctx.can_spawn() or s.fighting:
			continue
		if not s.staffed:
			_staff(s)
		if distance <= NOTICE_M and ctx.player.state.grounded and not quiet():
			s.fighting = true
			continue
		for i in s.hands.size():
			var enemy = s.hands[i].get_ref()
			if is_instance_valid(enemy) and not enemy.is_dead() and enemy.get_meta("home_id", "") == s.home.id:
				enemy.work_at(_place(s, i) + s.forward * sin(_time * 2.8 + PI * i) * 1.4, s.at)


func _place(s: Station, i: int) -> Vector3:
	var size := Bodies.size_for(s.home.enemy)
	var edge := (size.x * 0.5 + 2.8) * (-1 if i == 0 else 1)
	var p := s.at + s.side * edge + s.forward * 1.6
	return _world.terrain.drop_point(p.x, p.z, 1.6)


func _staff(s: Station) -> void:
	s.staffed = true
	for i in 2:
		var at := _place(s, i)
		if at.distance_to(_world.ctx.player.shown_position()) < 8.0:
			continue
		var enemy = _world.ctx.spawner.spawn_enemy(s.home.enemy, at)
		if enemy != null:
			_world.track_home_enemy(enemy, s.home.id)
			s.hands.append(weakref(enemy))


func _dress(s: Station, parent: Node3D) -> void:
	s.job = Node3D.new()
	parent.add_child(s.job)
	s.job.position = s.at
	s.job.rotation.y = deg_to_rad(s.home.post.yaw_deg)
	s.moving = Node3D.new()
	s.job.add_child(s.moving)
	match s.home.enemy:
		"gap_net":
			for i in range(-4, 5):
				_bar(s.job, Vector3(i * 0.95, 3.2, 2.1), Vector3(0.1, 5.8, 0.1))
			for y in 4:
				_bar(s.moving, Vector3(0, 1.0 + y, 2.15), Vector3(8, 0.09, 0.12))
		"ballast_heavy":
			for x in [-4.6, 4.6]:
				_bar(s.moving, Vector3(x, 6.0, 0), Vector3(0.15, 4.0, 0.15))
				_bar(s.moving, Vector3(x, 3.5, 0), Vector3(1.9, 1.7, 1.9), Color("785043"))
		"line_cutter", "kite_drone", "anchor_crew":
			var reach := Bodies.size_for(s.home.enemy).x * 0.5 + 2.0
			for sign_x in [-1, 1]:
				_bar(s.job, Vector3(sign_x * reach * 0.5, 2.2, 1.0), Vector3(reach, 0.12, 0.12))
				_bar(s.moving, Vector3(sign_x * (reach - 1.0), 2.2, 1.0), Vector3(0.55, 0.38, 0.38), Color("ffb037"))


func _animate(s: Station) -> void:
	var stroke := WorkStrokes.to_and_fro(_world.ctx.work_tick.work()) * 2.0 - 1.0
	if s.home.enemy in ["ballast_heavy", "gap_net"]:
		s.moving.position.y = stroke * 0.84
	else:
		s.moving.position.x = stroke


func _bar(parent: Node3D, at: Vector3, size: Vector3, color := Color("a9824f")) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color * 0.27
	mesh.material = ClearViewProps.material(mat)
	part.mesh = mesh
	parent.add_child(part)
	part.position = at
