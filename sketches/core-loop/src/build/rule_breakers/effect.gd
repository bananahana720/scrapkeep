extends Node3D

# What every rule breaker needs: its numbers, and marks and sounds of its own.

const Palette := preload("res://src/core/palette.gd")

var ctx
var item


func p(key: String) -> float:
	return float(item.params[key])


func live() -> bool:
	return ctx.flow != null and ctx.flow.in_play() and ctx.player != null


# Machines it may throw about: alive, light enough, and no piece of a Warden.
static func throwable(enemy, most_weight: float) -> bool:
	return is_instance_valid(enemy) and enemy.has_method("knock") and enemy.has_method("is_dead") and not enemy.is_dead() \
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
