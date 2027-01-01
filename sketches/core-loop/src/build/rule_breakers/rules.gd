extends RefCounted

# Which rule-breaking items are on the ball. Build tells it the held parts; each item lives from the moment it is held.

const Context := preload("res://src/core/context.gd")

const EFFECTS := {
	"wrong_way_down": "res://src/build/rule_breakers/wrong_way_down.gd",
	"the_pot": "res://src/build/rule_breakers/the_pot.gd",
	"ramrod": "res://src/build/rule_breakers/ramrod.gd",
	"no_floor": "res://src/build/rule_breakers/no_floor.gd",
}

var _ctx: Context
var _on: Dictionary[String, Node3D] = {}


func _init(ctx: Context) -> void:
	_ctx = ctx


func sync(held: Array, row_of: Callable) -> void:
	for id: String in EFFECTS:
		if id in held and not _on.has(id):
			var node := Node3D.new()
			node.set_script(load(EFFECTS[id]))
			node.name = id.to_pascal_case()
			node.set("ctx", _ctx)
			node.set("rules", self)
			node.set("part_id", id)
			node.set("row", row_of.call(id))
			_on[id] = node
			_ctx.root.add_child(node)
		elif not id in held and _on.has(id):
			var gone := _on[id]
			var _was := _on.erase(id)
			gone.queue_free()
			_ctx.root.remove_child(gone)


func item(id: String) -> Node3D:
	return _on.get(id)


# The boulder, while there is one.
func boulder() -> Node3D:
	var pot := item("the_pot")
	return pot if pot != null and int(pot.get("worth")) > 0 else null


# How much of a beaten machine's scrap goes into the boulder and does not drop.
func take_scrap(at: Vector3, amount: int) -> int:
	var pot := item("the_pot")
	return pot.call("take", at, amount) if pot != null else 0


# What the gun in hand fires in this step, before it leaves the barrel.
func on_shots(shots: Array) -> void:
	var rod := item("ramrod")
	if rod != null and not shots.is_empty():
		rod.call("on_shots", shots)
