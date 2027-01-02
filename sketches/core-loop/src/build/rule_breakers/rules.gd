extends RefCounted

# Which rule-breaking items are on the ball. Build tells it the held parts; each item lives from the moment it is held.

const Context := preload("res://src/core/context.gd")
const ExceptionHold := preload("res://src/movement/exception_hold.gd")

# The ball rolled through this machine before an item took it, such as one that is carried to be thrown: whoever holds it
# gives it back.
const OTHERS := "others"

const EFFECTS := {
	"wrong_way_down": "res://src/build/rule_breakers/wrong_way_down.gd",
	"the_pot": "res://src/build/rule_breakers/the_pot.gd",
	"ramrod": "res://src/build/rule_breakers/ramrod.gd",
	"no_floor": "res://src/build/rule_breakers/no_floor.gd",
}

var _ctx: Context
var _on: Dictionary[String, Node3D] = {}
# Machines the ball rolls through, by instance id, and the items that hold them. The last one gives them back.
var _holders: Dictionary[int, Array] = {}
# The boulder of a continued run, until the item that it belongs to is on the ball again.
var _left := {}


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
			_stand_boulder()
		elif not id in held and _on.has(id):
			var gone := _on[id]
			var _was := _on.erase(id)
			gone.queue_free()
			_ctx.root.remove_child(gone)


# A stage, a try or a run ends here: before the next one reads which parts it has.
func forget() -> void:
	_left = {}
	for id in _on:
		_on[id].call("forget")


func hold(enemy: Node3D, part_id: String) -> void:
	for id: int in _holders.keys():
		if not is_instance_id_valid(id):
			var _gone := _holders.erase(id)
	var by: Array = _holders.get_or_add(enemy.get_instance_id(), [])
	var through: ExceptionHold = _ctx.player.exceptions
	if by.is_empty() and through.holding(enemy) and not through.releasing(enemy) and not through.lent(enemy) \
			and not _ctx.player.rolls_past(enemy):
		by.append(OTHERS)
	if not part_id in by:
		by.append(part_id)
	_ctx.player.hold_ahead(enemy)
	through.not_ground(enemy)


# Asked in every step an item holds machines: whoever held one before may have given it back, as the ball's own ram does.
func keep_hold(list: Array[Node3D]) -> void:
	var through: ExceptionHold = _ctx.player.exceptions
	for enemy in list:
		if not through.holding(enemy) or through.releasing(enemy):
			var by: Array = _holders.get(enemy.get_instance_id(), [])
			by.erase(OTHERS)
			_ctx.player.hold_ahead(enemy)
			through.not_ground(enemy)


func let_go(enemy: Node3D, part_id: String) -> void:
	var by: Array = _holders.get(enemy.get_instance_id(), [])
	by.erase(part_id)
	if by.is_empty() or by == [OTHERS]:
		var _was := _holders.erase(enemy.get_instance_id())
		if by.is_empty():
			_ctx.player.put_down(enemy)


# What the boulder holds, for a run that is closed and goes on later.
func boulder_now() -> Dictionary:
	var pot := item("the_pot")
	return pot.call("as_it_stands") if pot != null else _left


# An item found in this park comes back after the park does, so its boulder may have to wait for it.
func boulder_as_left(left: Variant) -> void:
	if left is Dictionary:
		_left = left
		_stand_boulder()


func _stand_boulder() -> void:
	var pot := item("the_pot")
	if pot != null and not _left.is_empty():
		pot.call("stand_as_left", _left)
		_left = {}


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
