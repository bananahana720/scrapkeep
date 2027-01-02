extends RefCounted

const AppShell := preload("res://src/core/app_shell.gd")

# Which renderer drew a picture. Where Vulkan does not start, the engine goes on with OpenGL after one
# warning. That gives another light and other colours and leaves marks out, so a picture tool stops instead.
const REFUSED := "No picture: the engine fell back to OpenGL, which is not how the game looks. It needs a Vulkan driver; without a graphics card the software driver does (apt-get install mesa-vulkan-drivers, or VK_DRIVER_FILES=<its json>)."


static func words() -> String:
	return "%s on %s, %s" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()]


# A processor takes seconds for one picture, so a tool draws none that nobody looks at.
static func by_processor() -> bool:
	return "llvmpipe" in RenderingServer.get_video_adapter_name().to_lower()


static func stands_in() -> bool:
	return not AppShell.headless() and RenderingServer.get_rendering_device() == null
