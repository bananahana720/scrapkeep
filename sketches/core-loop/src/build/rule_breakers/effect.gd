extends Node3D

# An item that breaks one rule of the game. Its numbers are the `rule` row of its part, its behaviour is a script here.
# The three share one rule of their own: what one throws about, the others may throw on, and that goes for the boulder too.

const Context := preload("res://src/core/context.gd")
const Palette := preload("res://src/core/palette.gd")
const Rules := preload("res://src/build/rule_breakers/rules.gd")

# From this weight on a machine is no harder to move: what is heavier gives way less.
const PUSHED_WEIGHT := 2.0

var ctx: Context
var rules: Rules
var part_id := ""
var row := {}


func _enter_tree() -> void:
	hear(ctx.events.stage_content_cleared, _on_content_cleared)


func _exit_tree() -> void:
	forget()


func _on_content_cleared(_why: String) -> void:
	forget()


# A new stage, a new try or a new run starts with nothing of the old one: rules.gd says when.
func forget() -> void:
	pass


func p(key: String) -> float:
	return float(row[key])


func live() -> bool:
	return ctx.flow != null and bool(ctx.flow.call("in_play")) and ctx.player != null


# Machines it may throw about: alive, light enough, and no piece of a Warden.
static func throwable(enemy: Node3D, most_weight: float) -> bool:
	return is_instance_valid(enemy) and "weight" in enemy and enemy.has_method("knock") and enemy.has_method("is_dead") and not dead(enemy) \
		and weight(enemy) <= most_weight and String(enemy.call("fight")) != "posture"


# Machines held in the air leave the list when they are beaten. One that is gone for good would end whatever reads the
# list, and a beaten one may come back as another machine.
func drop_beaten(list: Array[Node3D]) -> void:
	for i in range(list.size() - 1, -1, -1):
		if not is_instance_valid(list[i]):
			list.remove_at(i)
		elif dead(list[i]):
			rules.let_go(list[i], part_id)
			list.remove_at(i)


func drop_all(list: Array[Node3D]) -> void:
	drop_beaten(list)
	for enemy in list:
		rules.let_go(enemy, part_id)
	list.clear()


static func dead(enemy: Node3D) -> bool:
	return bool(enemy.call("is_dead"))


static func weight(enemy: Node3D) -> float:
	var heavy: float = enemy.get("weight")
	return heavy


# Sends a machine off at `speed`; the big ones go slower.
static func shove(enemy: Node3D, way: Vector3, speed: float) -> void:
	enemy.call("knock", way, speed * minf(weight(enemy), PUSHED_WEIGHT))


func near(at: Vector3, radius: float, count: int) -> Array[Node3D]:
	return ctx.build.call("enemies_near", at, radius, count)


func hit(enemy: Node3D, damage: float) -> void:
	ctx.build.call("item_hit", enemy, damage, "", part_id)


func ground_below(at: Vector3) -> float:
	return ctx.terrain.call("ground_below", at)


func flash(at: Vector3, radius: float) -> void:
	var field: Node = ctx.build.get("field")
	field.call("flash_ring", at, radius, Palette.ARC)


func effects() -> Node:
	return ctx.spawner.get("effects")


static func flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)


func sound(id: String, db := 0.0, pitch := 1.0) -> void:
	var audio: Object = ctx.root.call("audio")
	if audio != null:
		audio.call("play", "slammed", db, pitch, "SFX", id)


# The ball's own mounts do not turn, so a piece on it is set beside the ball as the player looks: `at` is right, up, back.
func seat(node: Node3D, at: Vector3) -> void:
	var look := flat(ctx.aim_forward())
	var turn := Basis.looking_at(look) if look.length() > 0.05 else Basis.IDENTITY
	node.transform = Transform3D(turn, turn * at)


static func glow(color: Color, alpha := 0.85) -> StandardMaterial3D:
	var mat := Palette.unshaded(Color(color, alpha))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func hoop(outer: float, inner: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.outer_radius = outer
	mesh.inner_radius = inner
	return mesh


static func hear(event: Signal, answer: Callable) -> void:
	var _done := event.connect(answer)


# A piece nobody asks for again.
static func fix(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> void:
	var _made := piece(parent, mesh, mat, at)


static func piece(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
