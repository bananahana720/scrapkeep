extends Node3D

# What every rule breaker needs: its numbers, and marks and sounds of its own.

const Palette := preload("res://src/core/palette.gd")

# From this weight on a machine is no harder to move: what is heavier gives way less.
const PUSHED_WEIGHT := 2.0

var ctx
var item


func _enter_tree() -> void:
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.stage_content_cleared.connect(_on_content_cleared)


func _exit_tree() -> void:
	forget()


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	forget()


func _on_content_cleared(_why: String) -> void:
	forget()


# A new stage, a new try or a new run starts with nothing of the old one. Nothing is paid out here.
func forget() -> void:
	pass


# The force that sends a machine off at `speed`; the big ones go slower.
static func shove(enemy: Node3D, speed: float) -> float:
	return speed * minf(float(enemy.weight), PUSHED_WEIGHT)


func p(key: String) -> float:
	return float(item.params[key])


func live() -> bool:
	return ctx.flow != null and ctx.flow.in_play() and ctx.player != null


# Machines it may throw about: alive, light enough, and no piece of a Warden.
static func throwable(enemy, most_weight: float) -> bool:
	return is_instance_valid(enemy) and "weight" in enemy and enemy.has_method("knock") and enemy.has_method("is_dead") and not enemy.is_dead() \
		and float(enemy.weight) <= most_weight and enemy.fight() != "posture"


func sound(id: String, db := 0.0, pitch := 1.0) -> void:
	var audio = ctx.root.audio()
	if audio != null:
		audio.play("slammed", db, pitch, "SFX", id)


static func glow(color: Color, alpha := 0.85) -> StandardMaterial3D:
	var mat := Palette.unshaded(Color(color, alpha))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func piece(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
