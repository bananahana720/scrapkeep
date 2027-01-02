extends RefCounted

# The one way to change which layers draw a thing that may already stand in the picture.
# quirk: when Godot 4.7 takes a mesh off a lamp, it skips one whose layers the lamp does not light. A mesh that lost its
# layers beside a lamp stays in the lamp's list, and the engine writes into freed memory once either of them is gone.
# So the mesh leaves its lamps first, with the layers it had, and comes back with the new ones before the next picture.


static func put(view: VisualInstance3D, layers: int) -> void:
	if view.layers == layers:
		return
	_leave_lamps(view)
	view.layers = layers
	_come_back(view)


# Only what the engine draws. The layers of `view` stay what the scene wants.
static func draw(view: VisualInstance3D, layers: int) -> void:
	_leave_lamps(view)
	RenderingServer.instance_set_layer_mask(view.get_instance(), layers)
	_come_back(view)


# Also one that the scene calls hidden: while a parent is being hidden, the engine hears of its children last.
static func _leave_lamps(view: VisualInstance3D) -> void:
	if view.is_inside_tree():
		RenderingServer.instance_set_visible(view.get_instance(), false)


static func _come_back(view: VisualInstance3D) -> void:
	if view.is_inside_tree() and view.is_visible_in_tree():
		RenderingServer.instance_set_visible(view.get_instance(), true)
