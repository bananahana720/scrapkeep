class_name EnemyCasting
extends RefCounted

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")


static func parts(authored: String, tag: String, bake_parents := false) -> Array:
	return EnemyModelKit.parts(ModelVariants.path(authored), tag, {"bake_parents": bake_parents, "cache": true})


static func dress_painted(mat: StandardMaterial3D, tile := 1.6, triplanar := true) -> StandardMaterial3D:
	return EnemyModelKit.dress_painted(mat, tile, triplanar)
