extends RefCounted
# Godot writes a StandardMaterial3D's shader when a set of its switches is first used, and frees it with
# the last material that has those switches. Writing it again stops the game for about 15 ms, and for
# over 100 ms the first time in a session. A machine's paint passes through several sets of switches
# while it is built, dressed and hit, so one copy of each stays here and later machines find it ready.

# Whole numbers that are values and not switches: they never ask for another shader.
const VALUES := ["render_priority", "stencil_reference", "resource_local_to_scene"]

static var _switches: Array[StringName] = []
static var _kept := {}


static func reset_for_tests() -> void:
	_switches.clear()
	_kept.clear()


static func hold(paint: StandardMaterial3D) -> void:
	if paint == null:
		return
	var set_now := _set_of(paint)
	if _kept.has(set_now):
		return
	var copy := paint.duplicate() as StandardMaterial3D
	copy.next_pass = null
	# Asking for its id makes the renderer write the shader now.
	copy.get_rid()
	_kept[set_now] = copy


## The same paint with its light on and with its light off.
static func hold_lit_and_unlit(paint: StandardMaterial3D) -> void:
	if paint == null:
		return
	hold(paint)
	var turned := _set_of(paint)
	turned[_switches.find(&"emission_enabled")] = not paint.emission_enabled
	if _kept.has(turned):
		return
	var other := paint.duplicate() as StandardMaterial3D
	other.emission_enabled = not paint.emission_enabled
	hold(other)


static func count() -> int:
	return _kept.size()


static func holds(paint: StandardMaterial3D) -> bool:
	return paint != null and _kept.has(_set_of(paint))


static func _set_of(paint: StandardMaterial3D) -> Array:
	if _switches.is_empty():
		# The class, not this paint: a paint hides the switches that do nothing for it.
		for property in ClassDB.class_get_property_list(&"StandardMaterial3D"):
			if property.type in [TYPE_BOOL, TYPE_INT] and property.usage & PROPERTY_USAGE_STORAGE and property.name not in VALUES:
				_switches.append(StringName(property.name))
	var out := []
	for switch in _switches:
		out.append(paint.get(switch))
	return out
