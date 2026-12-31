extends Control

# The time the posters take to come down on their line, and the room over them where the lamp hangs.

const UiTokens := preload("res://src/ui/ui_tokens.gd")


const LIFT := 0.16
const SPLIT := 0.32
const SETTLE := 0.61

var elapsed := SETTLE
var origin := Vector2.ZERO
var _centre := Vector2.ZERO


func _init() -> void:
	accessibility_name = "Paused"
	custom_minimum_size = Vector2(320, 70)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1


func launch(player) -> void:
	var view := get_viewport()
	var screen := view.get_visible_rect()
	_centre = screen.get_center()
	origin = _centre + Vector2.DOWN * screen.size.y * 0.15
	var camera := view.get_camera_3d()
	if player != null and camera != null:
		var ball: Vector3 = player.shown_position()
		if not camera.is_position_behind(ball):
			var point := camera.unproject_position(ball)
			if screen.has_point(point):
				origin = point
	elapsed = SETTLE if UiTokens.reduced_motion else 0.0
	modulate.a = 1.0


func advance(delta: float) -> void:
	if elapsed < SETTLE:
		elapsed = SETTLE if UiTokens.reduced_motion else minf(SETTLE, elapsed + delta)
	

func opening() -> bool:
	return elapsed < SETTLE


func spread() -> float:
	return clampf(inverse_lerp(SPLIT, SETTLE, elapsed), 0.0, 1.0)
