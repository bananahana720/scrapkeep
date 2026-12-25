extends Node3D

# A pack's leader never just vanishes. What it leaves goes away from the ball
# that broke it and hits the next machine in line: a rolling tank in the
# Spillway, a piece of roof in the Dig, a wreck out of the sky in Highdraft.
# Only a marked landing or tank burst can hit the ball.
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Roster := preload("res://src/combat/roster.gd")
const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Augments := preload("res://src/movement/augments.gd")

const LEAVES := {1: "tank", 2: "roof", 3: "wreck"}
const FALLS := {
	"roof": {"model": "res://assets/models/dig_stone/rubble_cluster.glb", "scale": 1.9, "from_m": 9.0,
		"warn_sound": "cave_in_rumble", "land_sound": "cave_in_debris"},
	"wreck": {"model": "res://assets/models/highdraft/prop_sail.glb", "scale": 1.6, "from_m": 14.0,
		"warn_sound": "", "land_sound": "cave_in_debris"},
}
const REACH_M := 14.0
const AIM_DOT := 0.35
const MISS_M := 7.0
const FALL_WARN_S := 0.9
const FALL_RADIUS := 3.8
const DAMAGE := 60.0

const TANK_RADIUS := 1.25
const TANK_LENGTH := 2.9
const TANK_SPEED := 16.0
const TANK_SLOWS := 3.5
const TANK_STOPS_AT := 6.0
const TANK_REACH := 0.7
const TANK_DROP := 24.0

static var _tank: ArrayMesh
# How many have been left so far: each gets a name of its own.
static var _left := 0

var heading := Vector3.FORWARD
var speed := TANK_SPEED
var struck: Array[int] = []
var damage := DAMAGE
var combat
var terrain
var _body: MeshInstance3D
var _fall_speed := 0.0
var _turned := 0.0


static func _reset() -> void:
	_tank = null
	_left = 0


static func of(kind: String) -> String:
	var row := Roster.row(kind)
	return String(row.get("leaves", LEAVES.get(int(row.get("world", 0)), "")))


static func leave(leader: Node3D, kind: String, away: Vector3, threat: float, combat_ref, terrain_ref) -> Node3D:
	var what := of(kind)
	var debris: Node3D
	if leader.has_method("leave_roof"):
		debris = leader.leave_roof()
	elif what == "tank":
		debris = _roll_tank(leader, away, combat_ref, terrain_ref, threat)
	elif FALLS.has(what):
		debris = _drop(leader, FALLS[what], away, combat_ref, terrain_ref, threat)
	if debris is RubbleFall:
		debris.mark_leaving(_marked_hit(combat_ref.ctx.run, what))
	if debris != null:
		debris.add_to_group("leader_debris")
	return debris


# Only the shared big-hit rule can arm a leaving.
static func _marked_hit(run, what: String) -> Callable:
	var hit := Callable(run, "big_hit")
	return hit.bind("leader_" + what) if hit.is_valid() else Callable()


static func _flat(dir: Vector3) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD


# Their paint in flight is a sort of its own. Made here, behind the loading cover, and not at the kill.
static func warm_views(holder: Node3D) -> void:
	for row: Dictionary in FALLS.values():
		if ResourceLoader.exists(row["model"]):
			var art := (load(row["model"]) as PackedScene).instantiate() as Node3D
			art.scale = Vector3.ONE * float(row["scale"])
			holder.add_child(art)
			LoosePaint.wear(art)
	var tank := MeshInstance3D.new()
	tank.mesh = _tank_mesh()
	holder.add_child(tank)
	LoosePaint.wear(tank)


# The nearest crew on the far side of the wreck from the ball.
static func next_in_line(from: Vector3, away: Vector3, enemies: Array) -> Node3D:
	var best: Node3D = null
	var best_m := REACH_M
	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy is Node3D or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var to: Vector3 = enemy.global_position - from
		to.y = 0.0
		var metres := to.length()
		if metres < best_m and (metres < 0.1 or to.normalized().dot(away) >= AIM_DOT):
			best = enemy
			best_m = metres
	return best


static func _drop(leader: Node3D, row: Dictionary, away: Vector3, combat_ref, terrain_ref, threat: float) -> Node3D:
	var root: Node = leader.get_parent()
	if root == null or not leader.is_inside_tree() or not ResourceLoader.exists(row["model"]):
		return null
	var from := leader.global_position
	var dir := _flat(away)
	var next := next_in_line(from, dir, leader.get_tree().get_nodes_in_group("enemy"))
	var at: Vector3 = next.global_position if next != null else from + dir * MISS_M
	at.y = float(terrain_ref.height(at.x, at.z)) if terrain_ref != null else at.y
	var slab := Node3D.new()
	slab.name = "Leaving"
	var art := (load(row["model"]) as PackedScene).instantiate() as Node3D
	art.scale = Vector3.ONE * float(row["scale"])
	slab.add_child(art)
	slab.position = at + Vector3.UP * float(row["from_m"])
	slab.rotation = Vector3(0.35, atan2(dir.x, dir.z), 0.2)
	LoosePaint.wear(slab)
	var fall := RubbleFall.new()
	_left += 1
	fall.configure("leaving_%d" % _left, at, FALL_RADIUS, FALL_WARN_S, terrain_ref, combat_ref.ctx.player, Callable(), DAMAGE * threat, slab)
	fall.voice = "clank"
	fall.warn_sound = String(row["warn_sound"])
	fall.land_sound = String(row["land_sound"])
	fall.spare_id = leader.get_instance_id()
	root.add_child(fall)
	return fall


static func _roll_tank(leader: Node3D, away: Vector3, combat_ref, terrain_ref, threat: float) -> Node3D:
	var root: Node = leader.get_parent()
	if root == null or not leader.is_inside_tree():
		return null
	var tank = new()
	tank.name = "RollingTank"
	tank.combat = combat_ref
	tank.terrain = terrain_ref
	tank.damage = DAMAGE * threat
	var dir := _flat(away)
	var next := next_in_line(leader.global_position, dir, leader.get_tree().get_nodes_in_group("enemy"))
	if next != null:
		var to: Vector3 = next.global_position - leader.global_position
		dir = _flat(to) if Vector2(to.x, to.z).length() > 0.5 else dir
	tank.heading = dir
	root.add_child(tank)
	tank.global_position = leader.global_position
	return tank


func _ready() -> void:
	_body = MeshInstance3D.new()
	_body.name = "Tank"
	_body.mesh = _tank_mesh()
	LoosePaint.wear(_body)
	add_child(_body)
	_pose()


func _physics_process(delta: float) -> void:
	speed -= TANK_SLOWS * delta
	if speed <= TANK_STOPS_AT or _blocked(delta):
		_burst()
		return
	global_position += heading * speed * delta
	_turned += speed * delta / TANK_RADIUS
	var seat := float(terrain.height(global_position.x, global_position.z)) + TANK_RADIUS if terrain != null else global_position.y
	if global_position.y > seat:
		_fall_speed += TANK_DROP * delta
		global_position.y = maxf(seat, global_position.y - _fall_speed * delta)
	else:
		global_position.y = seat
	if global_position.y <= seat + 0.01:
		_fall_speed = 0.0
	_pose()
	for enemy in get_tree().get_nodes_in_group("enemy"):
		_hit(enemy)


func _hit(enemy: Node) -> void:
	if not is_instance_valid(enemy) or not enemy is Node3D or enemy.get_instance_id() in struck or (enemy.has_method("is_dead") and enemy.is_dead()):
		return
	var to: Vector3 = (enemy as Node3D).global_position - global_position
	var hull = enemy.get("radius")
	var reach := TANK_RADIUS + (float(hull) if hull != null else 1.0) + TANK_REACH
	if absf(to.y) > reach or Vector2(to.x, to.z).length() > reach or Vector3(to.x, 0.0, to.z).dot(heading) < 0.0:
		return
	struck.append(enemy.get_instance_id())
	combat.wreck_hit(enemy, to, speed, damage)


func _blocked(delta: float) -> bool:
	var ahead := global_position + heading * (TANK_RADIUS + speed * delta)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, ahead, Augments.WORLD_MASK))
	return not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.5


func _burst() -> void:
	set_physics_process(false)
	# The tank stops before it bursts. A rider crossing its path gets the
	# same full floor warning as for a roof, with no body blocking the road.
	var fuse := RubbleFall.new()
	fuse.top_level = true
	_left += 1
	fuse.configure("tank_%d" % _left, global_position, FALL_RADIUS, FALL_WARN_S, terrain, combat.ctx.player, Callable())
	fuse.mark_leaving(_marked_hit(combat.ctx.run, "tank"))
	fuse.voice = "clank"
	fuse.landed.connect(func(_crushed: Array, _hit_ball: bool):
		combat.ctx.events.world_fact.emit("tank_burst", global_position)
		queue_free())
	add_child(fuse)


func _pose() -> void:
	var across := heading.cross(Vector3.UP).normalized()
	var lie := Basis(across.cross(heading), across, heading)
	_body.basis = Basis(across, -_turned if not MotionPrefs.reduced_motion else 0.0) * lie


static func _tank_mesh() -> ArrayMesh:
	if _tank != null:
		return _tank
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, TANK_RADIUS * 0.92, TANK_RADIUS * 0.92, TANK_LENGTH, 16, 0.22, 0.6)
	st.generate_tangents()
	_tank = st.commit()
	_tank.surface_set_material(0, _paint(Palette.RUST))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in [-0.34, 0.34]:
		PropMeshes.bevel_cyl(st, Vector3.UP * TANK_LENGTH * band, TANK_RADIUS, TANK_RADIUS, 0.26, 16, 0.04, 0.6)
	# One proud hatch, off the axis, so the roll can be seen.
	PropMeshes.bevel_cyl(st, Vector3(TANK_RADIUS * 0.62, 0.0, 0.0), 0.42, 0.42, 0.7, 10, 0.05, 0.6, Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3.ZERO))
	st.generate_tangents()
	st.commit(_tank)
	_tank.surface_set_material(1, _paint(Palette.live()))
	return _tank


static func _paint(color: Color) -> StandardMaterial3D:
	var mat := Palette.solid(color)
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / 1.4
	return mat
