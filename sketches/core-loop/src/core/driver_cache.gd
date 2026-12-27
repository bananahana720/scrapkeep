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


const GROWTH := "rendering/rendering_device/pipeline_cache/save_chunk_size_mb"
# More than any driver builds in one sitting.
const NEVER_MB := 65536.0

static var _growth_mb := -1.0


# The engine writes the file on a worker thread, but while the driver packs it (40 ms and more) nobody else may use the
# graphics device, and the picture stands. So it is not written while the ball rolls. What has gathered goes into the file
# with the first new pipeline after that, and in any case when the game closes. The engine asks for the size each time.
static func hold_writing(on: bool) -> void:
	if on == holds_writing():
		return
	if on:
		_growth_mb = float(ProjectSettings.get_setting(GROWTH))
		ProjectSettings.set_setting(GROWTH, NEVER_MB)
	else:
		ProjectSettings.set_setting(GROWTH, _growth_mb)
		_growth_mb = -1.0


static func holds_writing() -> bool:
	return _growth_mb >= 0.0


static func reset_for_tests() -> void:
	hold_writing(false)
	_growth_mb = -1.0
