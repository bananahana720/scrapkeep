extends RefCounted

# Every model a set piece builds itself from is loaded here. A model that is not on one of its park's warm lists
# (assets/park/<map>/warm_*.json) is read off the disk while the player is riding in, so a test holds what was asked
# for to those lists.

const DIR := "res://assets/models/world_one/"

static var _asked := {}


static func scene(model: String) -> PackedScene:
	var path := DIR + model + ".glb"
	_asked[path] = true
	return load(path) as PackedScene


static func asked() -> Array:
	return _asked.keys()


static func reset_for_tests() -> void:
	_asked.clear()
