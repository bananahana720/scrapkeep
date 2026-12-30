extends VBoxContainer

# A full page of the menu: it fades in when shown, and its buttons sound through the game's audio.

const MenuSounds := preload("res://src/presentation/menu_sounds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const OPEN_FADE := 0.12

var back: Button
var audio: Variant = null
var last_audio_cue := ""

var _menu_sounds := MenuSounds.new()
var _open_tween: Tween
var _suppress_focus_audio := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		_play_open_transition()


func _play_open_transition() -> void:
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	if UiTokens.reduced_motion:
		modulate.a = 1.0
		return
	modulate.a = 0.78
	_open_tween = create_tween()
	_open_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(self, "modulate:a", 1.0, OPEN_FADE)


func _resolve_audio() -> Variant:
	if audio != null and audio.has_method("play"):
		return audio
	var node := get_parent()
	while node != null:
		var g: Variant = node.get("game")
		if g != null and g.has_method("audio"):
			var a: Variant = g.audio()
			if a != null and a.has_method("play"):
				audio = a
				return audio
		var direct: Variant = node.get("audio")
		if direct != null and direct.has_method("play"):
			audio = direct
			return audio
		node = node.get_parent()
	return null


func _play_ui(cue: String, sound := "") -> void:
	last_audio_cue = cue
	var target: Variant = _resolve_audio()
	if target == null:
		return
	var pitch := _menu_sounds.tactile_pitch(cue)
	target.play(cue, 0.0, pitch, "UI", sound if sound != "" else cue, 0 if cue == "menu_move" else 1)
