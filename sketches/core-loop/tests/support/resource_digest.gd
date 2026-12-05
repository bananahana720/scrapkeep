extends RefCounted

const PlatformPin := preload("res://tests/support/platform_pin.gd")


static func check(t, cases: Dictionary, pins: Dictionary) -> void:
	var names := cases.keys()
	names.sort()
	var want := pins.keys()
	want.sort()
	t.check("the cases built equal exactly the pinned list", not names.is_empty() and names == want, "got %s, want %s" % [var_to_str(names), var_to_str(want)])
	var platform := PlatformPin.platform()
	var exact := platform == PlatformPin.RECORDED_ON
	if not exact:
		t.skip("pixel digests", "pinned on %s and this is %s" % [PlatformPin.RECORDED_ON, platform])
	var nothing: String = digest(null)[0]
	for name in names:
		var got: Array = cases[name]
		var pin: Array = pins.get(name, ["", ""])
		t.check("%s shape" % name, got[0] == pin[0] and got[0] != nothing, "got %s, want %s" % [got[0], pin[0]])
		if exact:
			t.check("%s pixels" % name, got[1] == pin[1], "got %s, want %s" % [got[1], pin[1]])


static func digest(resource: Resource) -> Array:
	var shape := PackedStringArray()
	var pixels := PackedStringArray()
	_walk(resource, shape, pixels, 0)
	return [hash_text("\n".join(shape)), hash_text("\n".join(pixels))]


static func _walk(value: Variant, shape: PackedStringArray, pixels: PackedStringArray, depth: int) -> void:
	if value == null:
		shape.append("null")
		return
	if not (value is Object):
		shape.append(var_to_str(value))
		return
	var resource := value as Resource
	shape.append("%s path=%s name=%s" % [resource.get_class(), resource.resource_path, resource.resource_name])
	if depth > 3:
		return
	if resource is Texture2D:
		var texture := resource as Texture2D
		shape.append("size=%dx%d" % [texture.get_width(), texture.get_height()])
		if resource is ImageTexture or resource is PlaceholderTexture2D:
			var image := texture.get_image()
			if image != null:
				shape.append("format=%d mipmaps=%s" % [image.get_format(), image.has_mipmaps()])
				pixels.append(_hash_bytes(image.get_data()))
		return
	if resource is Shader:
		shape.append(hash_text((resource as Shader).code))
		return
	if resource is ShaderMaterial:
		var shader_mat := resource as ShaderMaterial
		_walk(shader_mat.shader, shape, pixels, depth + 1)
		if shader_mat.shader != null:
			for uniform in shader_mat.shader.get_shader_uniform_list():
				shape.append("param " + uniform.name)
				_walk(shader_mat.get_shader_parameter(uniform.name), shape, pixels, depth + 1)
	for property in resource.get_property_list():
		if not (property.usage & PROPERTY_USAGE_STORAGE):
			continue
		if String(property.name).begins_with("shader_parameter/"):
			continue
		shape.append("prop " + property.name)
		_walk(resource.get(property.name), shape, pixels, depth + 1)
	for key in resource.get_meta_list():
		shape.append("meta %s=%s" % [key, var_to_str(resource.get_meta(key))])


static func hash_text(text: String) -> String:
	return text.sha256_text().substr(0, 16)


static func _hash_bytes(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode().substr(0, 16)
