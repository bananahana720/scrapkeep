class_name ModelFile
extends RefCounted

const MISSING := "%s: model file %s is missing"
const NO_FINISH := "%s: surface has no material; using default finish"

static var _held := {}
static var _warned := {}


static func reset_for_tests() -> void:
	_held.clear()
	_warned.clear()


static func scene(path: String, tag := "") -> PackedScene:
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	if tag != "":
		warn(path, MISSING % [tag, path])
	return null


static func kept(path: String, tag := "") -> PackedScene:
	var key := "#" + path
	if not _held.has(key):
		_held[key] = scene(path, tag)
	return _held[key]


static func held(path: String, tag: String, build: Callable, empty: Variant = null) -> Variant:
	var key := tag + "#" + path
	if _held.has(key):
		return _held[key]
	var packed := scene(path)
	if packed == null:
		return empty
	var root := packed.instantiate()
	var made: Variant = build.call(root)
	root.free()
	if made != null and not ((made is Array or made is Dictionary) and made.is_empty()):
		_held[key] = made
	return made


static func slot(material: Material, tag: String) -> String:
	if material == null:
		warn(tag, NO_FINISH % tag)
		return ""
	return material.resource_name


static func warn(key: String, text: String) -> void:
	if not _warned.has(key):
		_warned[key] = true
		push_warning(text)


static func relative(node: Node3D, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != top:
		if walk is Node3D:
			xf = (walk as Node3D).transform * xf
		walk = walk.get_parent()
	return xf
