extends RefCounted

# The one way to change which layers draw a thing that may already stand in the picture.
# quirk: when Godot 4.7 takes a mesh off a lamp, it skips one whose layers the lamp does not light. A mesh that lost its
# layers beside a lamp stays in the lamp's list, and the engine writes into freed memory once either of them is gone.
# So the mesh leaves its lamps first, with the layers it had, and comes back with the new ones before the next picture.


static func put(view: VisualInstance3D, layers: int) -> void:
	if view.layers == layers:
		return
	var seen := view.is_inside_tree() and view.is_visible_in_tree()
	if seen:
		RenderingServer.instance_set_visible(view.get_instance(), false)
	view.layers = layers
	if seen:
		RenderingServer.instance_set_visible(view.get_instance(), true)


# Only what the engine draws. The layers of `view` stay what the scene wants.
static func draw(view: VisualInstance3D, layers: int) -> void:
	var seen := view.is_inside_tree() and view.is_visible_in_tree()
	if seen:
		RenderingServer.instance_set_visible(view.get_instance(), false)
	RenderingServer.instance_set_layer_mask(view.get_instance(), layers)
	if seen:
		RenderingServer.instance_set_visible(view.get_instance(), true)
