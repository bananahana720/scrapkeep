extends VBoxContainer

# A full page of the menu: it fades in when shown, and its buttons sound through the game's audio.

const MenuSounds := preload("res://src/presentation/menu_sounds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const OPEN_FADE := 0.12
const OPEN_FROM := 0.78

var back: Button
var audio: Variant = null
var last_audio_cue := ""

var _menu_sounds := MenuSounds.new()
var _open_tween: Tween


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
	modulate.a = OPEN_FROM
	_open_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _fade := _open_tween.tween_property(self, "modulate:a", 1.0, OPEN_FADE)


static func _plays(who: Variant) -> bool:
	if not is_instance_valid(who):
		return false
	var player: Object = who
	return player.has_method("play")


func _resolve_audio() -> Object:
	if _plays(audio):
		return audio
	var node := get_parent()
	while node != null:
		var game: Object = node.get("game")
		if game != null and game.has_method("audio"):
			var made: Variant = game.call("audio")
			if _plays(made):
				audio = made
				return audio
		var direct: Variant = node.get("audio")
		if _plays(direct):
			audio = direct
			return audio
		node = node.get_parent()
	return null


func _play_ui(cue: String, sound := "") -> void:
	last_audio_cue = cue
	var target := _resolve_audio()
	if target == null:
		return
	var pitch := _menu_sounds.tactile_pitch(cue)
	target.call("play", cue, 0.0, pitch, "UI", sound if sound != "" else cue, 0 if cue == "menu_move" else 1)
