class_name EnemyCasting
extends RefCounted

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")


static func parts(authored: String, tag: String, bake_parents := false) -> Array:
	return EnemyModelKit.parts(ModelVariants.path(authored), tag, {"bake_parents": bake_parents, "cache": true})
