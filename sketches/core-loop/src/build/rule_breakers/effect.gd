extends Node3D

# An item that breaks one rule of the game. Its numbers are the `rule` row of its part, its behaviour is a script here.
# The three share one rule of their own: what one throws about, the others may throw on, and that goes for the boulder too.

const Palette := preload("res://src/core/palette.gd")
const Rules := preload("res://src/build/rule_breakers/rules.gd")

# From this weight on a machine is no harder to move: what is heavier gives way less.
const PUSHED_WEIGHT := 2.0

var ctx: Object
var rules: Rules
var part_id := ""
var row := {}


func _enter_tree() -> void:
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.stage_content_cleared.connect(_on_content_cleared)


func _exit_tree() -> void:
	forget()


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	forget()


func _on_content_cleared(_why: String) -> void:
	forget()


# A new stage, a new try or a new run starts with nothing of the old one.
func forget() -> void:
	pass


func p(key: String) -> float:
	return float(row[key])


func live() -> bool:
	return ctx.flow != null and ctx.flow.in_play() and ctx.player != null


# Machines it may throw about: alive, light enough, and no piece of a Warden.
static func throwable(enemy: Variant, most_weight: float) -> bool:
	return is_instance_valid(enemy) and "weight" in enemy and enemy.has_method("knock") and enemy.has_method("is_dead") and not enemy.is_dead() \
		and float(enemy.weight) <= most_weight and enemy.fight() != "posture"


# The force that sends a machine off at `speed`; the big ones go slower.
static func shove(enemy: Node3D, speed: float) -> float:
	return speed * minf(float(enemy.weight), PUSHED_WEIGHT)


static func flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)


func sound(id: String, db := 0.0, pitch := 1.0) -> void:
	var audio: Object = ctx.root.audio()
	if audio != null:
		audio.play("slammed", db, pitch, "SFX", id)


static func glow(color: Color, alpha := 0.85) -> StandardMaterial3D:
	var mat := Palette.unshaded(Color(color, alpha))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func hoop(outer: float, inner: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.outer_radius = outer
	mesh.inner_radius = inner
	return mesh


static func piece(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
