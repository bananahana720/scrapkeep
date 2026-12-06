class_name ModelVariants
extends RefCounted


const SUFFIX := ModelVariantPaths.SUFFIX
const FLAG := ModelVariantPaths.FLAG
const FLAG_ALL := ModelVariantPaths.FLAG_ALL
const REJECTED := ModelVariantPaths.REJECTED


static func reset_for_tests() -> void:
	ModelVariantPaths.reset_for_tests()


static func path(authored: String) -> String:
	return ModelVariantPaths.path(authored)


static func only(tripo_path: String) -> String:
	return ModelVariantPaths.only(tripo_path)


static func accepted(tripo_path: String) -> bool:
	return ModelVariantPaths.accepted(tripo_path)


static func enabled() -> bool:
	return ModelVariantPaths.enabled()


static func stamp() -> int:
	return ModelVariantPaths.stamp()


static func set_enabled(on: bool, all := false) -> void:
	ModelVariantPaths.set_enabled(on, all)


static func set_rejected(rejected: Dictionary = REJECTED) -> void:
	ModelVariantPaths.set_rejected(rejected)
