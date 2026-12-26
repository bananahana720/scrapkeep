extends Resource

# An item that breaks one rule of the game. The numbers live in the .tres, the behaviour in the script it names.
# Prototypes: not in the catalogue, so no run offers them. The test room fits them (src/dev/sandbox/).

@export var id := ""
@export var display_name := ""
# The rule it breaks, in the player's words.
@export var breaks := ""
@export var text := ""
@export var effect: Script
@export var params: Dictionary = {}


# Puts it on the ball. Free the node it returns to take it off again.
func fit(ctx) -> Node:
	var node: Node = effect.new()
	node.name = id.to_pascal_case()
	node.ctx = ctx
	node.item = self
	ctx.root.add_child(node)
	return node
