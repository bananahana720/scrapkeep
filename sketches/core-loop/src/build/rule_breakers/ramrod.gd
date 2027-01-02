extends "res://src/build/rule_breakers/effect.gd"

# The ball loads the gun. A hard ram, a wall, a slam or a high landing drives a heavy round home, and the next fresh
# pull fires it with whatever gun is in hand: a slug down the line of aim, harder the faster the ball hit. Fired at once
# it hits harder still and goes through one more. It waits two seconds, then it drops out again.
# The slug counts as a ram where it lands: it throws light machines, punts the boulder and turns a wall into down.

const WORLD := 1
const WORLD_AND_ENEMIES := 5
const SIDEWAYS := 0.4
const RAMS := ["ram", "slam", "stomp"]
const SEAT := Vector3(1.2, 0.5, 0.2)
const MUZZLE := 1.4
# The camera looks along the shot: from the middle of the ball the ball and the machine before it would hide the streak.
const MOUTH := Vector3(0.0, 0.0, -0.95)
const STREAK_S := 0.28
const SLUG_M := 0.42
const FLASH_M := 0.55
const FLASH_S := 0.09
const RING_OPEN := 2.3
const RING_SHUT := 1.3
const CASE_LIFE := 0.7
const CASE_FALL := 18.0
const RECOIL_M := 0.26
# As a real gun does: back in a flash, home like oil, the door open and the case out on the way.
const KICK_S := 0.06
const HOME_S := 0.8
const DOOR_OPEN := 1.9
const DOOR_HINGE := Vector3(0.21, 0.0, 0.13)

var _left := 0.0
var _force := 0.0
var _fresh := false
var _was_held := false
var _shown := 0.0
var _since_shot := 9.0
var _flown := CASE_LIFE
var _gun: Node3D
var _barrel: Node3D
var _door: Node3D
var _round: Node3D
var _case: MeshInstance3D
var _case_speed := Vector3.ZERO
var _streaks: Array[MeshInstance3D] = []
var _streak_left := 0.0
var _streak_end := Vector3.ZERO
var _flash: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D


func _ready() -> void:
	hear(ctx.events.enemy_struck, _on_struck)
	hear(ctx.events.bumped, _on_bumped)
	hear(ctx.events.slammed, _on_slammed)
	hear(ctx.events.landed, _on_landed)
	hear(ctx.events.shot_fired, _on_shot_fired)
	_build_gun()


func _tube(parent: Node3D, radius: float, length: float, mat: Material, at := Vector3.ZERO, front := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if front < 0.0 else front
	mesh.height = length
	mesh.radial_segments = 14
	var node := piece(parent, mesh, mat, at)
	node.rotation.x = -PI / 2.0
	return node


func _fix_tube(parent: Node3D, radius: float, length: float, mat: Material, at := Vector3.ZERO, front := -1.0) -> void:
	var _made := _tube(parent, radius, length, mat, at, front)


# A short gun at the ball's shoulder: a cradle that stays, and in it the barrel with its breech ring, the round door on
# its hinge and the round.
func _build_gun() -> void:
	_gun = Node3D.new()
	_gun.name = "Ramrod"
	ctx.player.pod_mount().add_child(_gun)
	var iron := Palette.solid(Palette.STEEL.darkened(0.45))
	var dark := Palette.solid(Palette.CHARCOAL)
	var copper := Palette.solid(Palette.COPPER)
	var brass := Palette.solid(Palette.BRASS)
	_fix_tube(_gun, 0.07, 0.62, dark, Vector3(0.0, -0.2, -0.3))
	_fix_tube(_gun, 0.09, 0.08, copper, Vector3(0.0, -0.2, -0.62))
	for z: float in [-0.12, -0.44]:
		piece(_gun, hoop(0.21, 0.13), dark, Vector3(0.0, 0.0, z)).rotation.x = PI / 2.0
	_barrel = Node3D.new()
	_gun.add_child(_barrel)
	_fix_tube(_barrel, 0.135, 0.5, iron, Vector3(0.0, 0.0, -0.3), 0.105)
	_fix_tube(_barrel, 0.1, 0.34, iron, Vector3(0.0, 0.0, -0.7), 0.085)
	_fix_tube(_barrel, 0.12, 0.07, copper, Vector3(0.0, 0.0, -0.88))
	piece(_barrel, hoop(0.25, 0.12), iron, Vector3(0.0, 0.0, 0.02)).basis = Basis(Vector3.RIGHT, PI / 2.0).scaled_local(Vector3(1.0, 2.2, 1.0))
	piece(_barrel, hoop(0.2, 0.16), copper, Vector3(0.0, 0.0, 0.12)).rotation.x = PI / 2.0
	_door = Node3D.new()
	_door.position = DOOR_HINGE
	_barrel.add_child(_door)
	_fix_tube(_door, 0.18, 0.07, copper, Vector3(-DOOR_HINGE.x, 0.0, 0.03))
	_fix_tube(_door, 0.07, 0.07, dark, Vector3(-DOOR_HINGE.x, 0.0, 0.08))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.24, 0.07, 0.05)
	fix(_door, arm, dark, Vector3(-0.1, 0.0, 0.07))
	_round = Node3D.new()
	_barrel.add_child(_round)
	_fix_tube(_round, 0.1, 0.3, brass)
	_fix_tube(_round, 0.1, 0.2, glow(Palette.ARC, 1.0), Vector3(0.0, 0.0, -0.25), 0.02)
	_case = _tube(self, 0.1, 0.3, brass)
	_case.top_level = true
	_case.visible = false
	_ring_mat = glow(Palette.ARC, 1.0)
	_ring = piece(self, hoop(1.0, 0.94), _ring_mat)
	_ring.top_level = true
	var streak := CylinderMesh.new()
	streak.top_radius = 0.6
	streak.bottom_radius = 1.0
	streak.height = 1.0
	streak.radial_segments = 8
	for color: Color in [Palette.ARC, Palette.LEDGER_CREAM]:
		var line := piece(self, streak, glow(color, 0.9))
		line.top_level = true
		line.visible = false
		_streaks.append(line)
	var burst := SphereMesh.new()
	burst.radius = FLASH_M
	burst.height = FLASH_M * 2.0
	burst.radial_segments = 8
	burst.rings = 4
	_flash = piece(_barrel, burst, glow(Palette.LEDGER_CREAM, 0.95), MOUTH)
	_flash.visible = false


func _exit_tree() -> void:
	super()
	if is_instance_valid(_gun):
		_gun.queue_free()


func forget() -> void:
	_left = 0.0
	_force = 0.0
	_fresh = false


func loaded() -> bool:
	return _left > 0.0


# True for the short time after the ram in which the shot hits hardest.
func hot() -> bool:
	return _left > p("seconds") - p("hot_seconds")


func _on_struck(_enemy: Node3D, kind: String, force: float) -> void:
	if kind in RAMS:
		load_round(force)


func _on_bumped(_at: Vector3, _normal: Vector3, speed: float) -> void:
	load_round(speed)


func _on_slammed(_at: Vector3, strength: float, _flatness: float) -> void:
	load_round(strength * p("most_speed"))


func _on_landed(impact: float) -> void:
	load_round(impact)


func load_round(speed: float) -> void:
	if not live() or speed < p("min_speed"):
		return
	_force = maxf(_force if loaded() else 0.0, minf(speed, p("most_speed")))
	_left = p("seconds")
	_fresh = false
	_was_held = ctx.player.intent.fire_held
	sound("drop_thud", 0.0, 1.5)
	sound("scrap_tick", 3.0, 0.6)


# Told by the gun in the step it fires: these are its shots.
func on_shots(shots: Array) -> void:
	_feel_trigger()
	if not loaded() or not _fresh or not live() or shots.all(func(shot: Dictionary) -> bool: return shot.get("kind", "") == "snap"):
		return
	# The gun's own shot counts as well timed.
	var first: Dictionary = shots[0]
	first["breech_primed"] = true
	fire()


# The thrown charge and the cards leave the hand by a way of their own.
func _on_shot_fired(_weapon: String, _from: Vector3, _to: Vector3) -> void:
	_feel_trigger()
	if loaded() and _fresh and live():
		fire()


# A finger that has been down since before the ram does not fire the round: it has to pull, or let a charge go.
func _feel_trigger() -> void:
	var intent := ctx.player.intent
	if intent.fire_pressed or intent.fire_held != _was_held:
		_fresh = true
	_was_held = intent.fire_held


# The slug: a straight line from the ball to what is aimed at, and on through it.
func fire() -> void:
	var strong := hot()
	var blow := (p("blow") + p("blow_per_speed") * _force) * (p("hot_blow") if strong else 1.0)
	var through := int(p("through")) + (1 if strong else 0)
	forget()
	var ball: Vector3 = ctx.player.ball_position()
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var reach := p("range_m")
	var way := _sight(space, ball, reach) - ball
	way = way.normalized() if way.length() > MUZZLE else ctx.aim_forward()
	var end := ball + way * reach
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, end, WORLD))
	if not wall.is_empty():
		end = wall["position"]
	var boulder := rules.boulder()
	if boulder != null and _off_line(boulder.global_position, ball, end) <= float(boulder.call("radius")) + p("slug_radius"):
		end = ball + way * way.dot(boulder.global_position - ball)
		wall = {}
		boulder.call("fling", flat(way).normalized() * p("punt_speed") + Vector3.UP * p("punt_lift"))
		sound("slam_boom", 0.0, 1.2)
	for enemy: Node3D in _on_line(ball, end):
		if through <= 0:
			break
		through -= 1
		_strike(enemy, way, blow)
		if through <= 0:
			end = ball + way * way.dot(enemy.global_position - ball)
			wall = {}
	if not wall.is_empty():
		var face: Vector3 = wall["normal"]
		effects().call("ring", end, 1.6, Palette.ARC)
		var down := rules.item("wrong_way_down")
		if down != null and absf(face.y) <= SIDEWAYS:
			down.call("turn_down", end, flat(face).normalized())
	_draw_slug(end)
	sound("slam_boom", 3.0 if strong else 0.0, 1.7 if strong else 2.0)
	_throw_case()


# What the crosshair lies on, as the guns see it: nothing between the eye and the ball counts.
func _sight(space: PhysicsDirectSpaceState3D, ball: Vector3, reach: float) -> Vector3:
	var eye: Vector3 = ctx.aim_origin()
	var way: Vector3 = ctx.aim_forward()
	eye += way * maxf(0.0, (ball - eye).dot(way))
	var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + way * reach, WORLD_AND_ENEMIES))
	return seen["position"] if not seen.is_empty() else eye + way * reach


func _draw_slug(end: Vector3) -> void:
	_streak_left = STREAK_S
	_streak_end = end
	_lay_streak()


# It begins at the gun wherever the ball is by now, and its near end runs out after the slug.
func _lay_streak() -> void:
	var left := _streak_left / STREAK_S
	var from := _barrel.to_global(MOUTH).lerp(_streak_end, 1.0 - left)
	var way := _streak_end - from
	_flash.visible = _streak_left > STREAK_S - FLASH_S
	for i in _streaks.size():
		_streaks[i].visible = _streak_left > 0.0 and way.length() > 0.1
		if not _streaks[i].visible:
			continue
		var thick := maxf(0.01, SLUG_M * (1.0 - 0.55 * i) * left)
		var turn := Basis(Quaternion(Vector3.UP, way.normalized()))
		_streaks[i].global_transform = Transform3D(turn * Basis.from_scale(Vector3(thick, way.length(), thick)), from + way * 0.5)
		_streaks[i].reset_physics_interpolation()


# Where the near end of the trail is drawn now.
func streak_start() -> Vector3:
	return _streaks[0].global_position - _streaks[0].global_basis.y * 0.5


# A ring round the ball that closes while the round waits, as the ring of No Floor closes on a jump: act before it shuts.
func _show_ring() -> void:
	var lens := get_viewport().get_camera_3d()
	_ring.visible = loaded() and lens != null
	if not _ring.visible:
		return
	var ball: Vector3 = ctx.player.ball_position()
	var size := lerpf(RING_SHUT, RING_OPEN, clampf(_left / p("seconds"), 0.0, 1.0))
	_ring.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (lens.global_position - ball).normalized())).scaled_local(Vector3(size, 1.0, size)), ball)


func _strike(enemy: Node3D, way: Vector3, blow: float) -> void:
	effects().call("ring", enemy.global_position, 1.2, Palette.ARC)
	if throwable(enemy, 99.0):
		enemy.call("break_attack")
		shove(enemy, flat(way).normalized() + Vector3.UP * 0.18, p("push"))
	hit(enemy, blow)


# The machines the slug meets, nearest first.
func _on_line(from: Vector3, to: Vector3) -> Array[Node3D]:
	var met: Array[Node3D] = []
	for enemy: Node3D in near((from + to) * 0.5, from.distance_to(to) * 0.5 + 2.0, 99):
		if is_instance_valid(enemy) and not dead(enemy) and _off_line(enemy.global_position, from, to) <= p("slug_radius") + float(enemy.get("radius")):
			met.append(enemy)
	met.sort_custom(func(a: Node3D, b: Node3D) -> bool: return from.distance_squared_to(a.global_position) < from.distance_squared_to(b.global_position))
	return met


static func _off_line(at: Vector3, from: Vector3, to: Vector3) -> float:
	return at.distance_to(Geometry3D.get_closest_point_to_segment(at, from, to))


func _physics_process(delta: float) -> void:
	_feel_trigger()
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			forget()
			sound("scrap_tick", 0.0, 0.45)
	_move_gun(delta)


func _throw_case() -> void:
	_since_shot = 0.0
	_flown = -KICK_S * 2.0


# Loading keeps the real order: the round goes home, then the door shuts behind it. The shot: back at once, slowly home,
# and the empty case out of the open door.
func _move_gun(delta: float) -> void:
	seat(_gun, SEAT)
	_shown = move_toward(_shown, 1.0 if loaded() else 0.0, delta / (0.16 if loaded() else 0.1))
	var home := clampf(_shown / 0.5, 0.0, 1.0)
	var shut := clampf((_shown - 0.5) / 0.5, 0.0, 1.0)
	_since_shot += delta
	var kick := _since_shot / KICK_S if _since_shot < KICK_S else pow(maxf(0.0, 1.0 - (_since_shot - KICK_S) / HOME_S), 2.0)
	_barrel.position = Vector3.BACK * RECOIL_M * kick
	_round.visible = loaded()
	_round.position = Vector3(0.0, 0.0, lerpf(0.6, -0.05, home * home))
	_door.rotation.y = DOOR_OPEN * (1.0 - shut * shut)
	_show_ring()
	_streak_left = maxf(0.0, _streak_left - delta)
	_lay_streak()
	_ring_mat.albedo_color = Palette.LEDGER_CREAM if hot() else Palette.ARC
	var out := _flown < 0.0
	_flown += delta
	if out and _flown >= 0.0:
		_case.global_transform = _barrel.global_transform * Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, 0.0, 0.3))
		_case.reset_physics_interpolation()
		_case_speed = ctx.player.state.velocity + _gun.global_basis.z.normalized() * 3.0 + _gun.global_basis.x.normalized() * 2.0 + Vector3.UP * 3.5
		sound("scrap_tick", 0.0, 1.8)
	_case.visible = _flown >= 0.0 and _flown < CASE_LIFE
	if _case.visible:
		_case_speed.y -= CASE_FALL * delta
		_case.global_position += _case_speed * delta
		_case.rotate_object_local(Vector3.RIGHT, 14.0 * delta)
