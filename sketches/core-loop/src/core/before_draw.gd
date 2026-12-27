extends Node
# The moment just before a picture is drawn, on the main thread. With drawing on a thread of its own the engine's
# frame_pre_draw comes on that thread, where no node may be touched. Then this node tells it, after every script and
# everything they put off.

const _Self := preload("res://src/core/before_draw.gd")


class Bell:
	extends RefCounted
	signal rings


static var _bell: Bell


static func _reset() -> void:
	_bell = null


# The signal to join. Asked from the main thread.
static func moment() -> Signal:
	if RenderingServer.is_on_render_thread():
		return RenderingServer.frame_pre_draw
	if _bell == null:
		_bell = Bell.new()
		var ringer := _Self.new()
		ringer.name = "BeforeDraw"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(ringer)
	return _bell.rings


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1 << 30


func _process(_delta: float) -> void:
	_ring.call_deferred()


func _ring() -> void:
	if _bell != null:
		_bell.rings.emit()
