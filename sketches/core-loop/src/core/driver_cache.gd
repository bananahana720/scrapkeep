extends RefCounted

# The file in which the engine keeps the pipelines this machine's driver has built. A running game writes it again
# only after the driver has built megabytes it did not know.


static func path() -> String:
	return "user://vulkan/pipelines.%s.%s.cache" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name().validate_filename().replace(" ", "_").to_lower()]


# In bytes, or -1 where this driver keeps no such file.
static func size(file_path: String) -> int:
	var file := FileAccess.open(file_path, FileAccess.READ)
	return file.get_length() if file != null else -1
