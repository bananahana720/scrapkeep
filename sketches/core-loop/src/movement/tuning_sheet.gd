extends Resource

# Feel values that a resource file ships and that can change while the game runs. The game reads one copy; the file and
# what is loaded from it stay as shipped.


# The names of the values.
func keys() -> PackedStringArray:
	var out := PackedStringArray()
	for row in get_property_list():
		if row["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and row["usage"] & PROPERTY_USAGE_EDITOR:
			out.append(row["name"])
	return out


# Back to the values that ship.
func restore() -> void:
	var shipped := load(get("SHIPPED"))
	for key in keys():
		set(key, shipped.get(key))
