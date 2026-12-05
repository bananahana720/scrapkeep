class_name ModelFile
extends RefCounted

const MISSING := "%s: model file %s is missing"
const NO_FINISH := "%s: surface has no material; using default finish"
const META_FADE := "recipe_fade"

static var _held := {}
static var _warned := {}
static var _lock := Mutex.new()


static func reset_for_tests() -> void:
	_lock.lock()
	_held.clear()
	_warned.clear()
	_lock.unlock()


static func scene(path: String, tag := "") -> PackedScene:
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	if tag != "":
		warn(path, MISSING % [tag, path])
	return null


static func kept(path: String, tag := "") -> PackedScene:
	var key := "#" + path
	if _has(key):
		return _find(key)
	var packed := scene(path, tag)
	_keep(key, packed)
	return packed


static func held(path: String, tag: String, build: Callable, empty: Variant = null) -> Variant:
	var key := tag + "#" + path
	if _has(key):
		return _find(key)
	var packed := scene(path)
	if packed == null:
		return empty
	var root := packed.instantiate()
	var made: Variant = build.call(root)
	if root != null:
		root.free()
	if made != null and not ((made is Array or made is Dictionary) and made.is_empty()):
		_keep(key, made)
	return made


static func _has(key: String) -> bool:
	_lock.lock()
	var has := _held.has(key)
	_lock.unlock()
	return has


static func _find(key: String) -> Variant:
	_lock.lock()
	var found: Variant = _held.get(key)
	_lock.unlock()
	return found


static func _keep(key: String, made: Variant) -> void:
	_lock.lock()
	_held[key] = made
	_lock.unlock()


static func slot(material: Material, tag: String) -> String:
	if material == null:
		warn(tag, NO_FINISH % tag)
		return ""
	return material.resource_name


static func warn(key: String, text: String) -> void:
	_lock.lock()
	var fresh := not _warned.has(key)
	_warned[key] = true
	_lock.unlock()
	if fresh:
		push_warning(text)


static func relative(node: Node3D, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != top:
		if walk is Node3D:
			xf = (walk as Node3D).transform * xf
		walk = walk.get_parent()
	return xf
