extends SceneTree
# guards: tools/clip_look.gd seam _pose _gap

const ClipLook := preload("res://tools/clip_look.gd")
const T := preload("res://tests/support/t.gd")

const FRAME := 1.0 / 30.0
const FRAMES := 30


func _initialize() -> void:
	var t := T.new("clip_look_test")
	var turn := func(i: int) -> float: return 10.0 * sin(TAU * i / FRAMES)
	var _ok := t.eq("the last key on the first pose, at the clip's end, runs through", ClipLook.seam(_clip(turn, FRAMES, FRAMES)).verdict, "smooth")
	_ok = t.eq("a clip that ends one picture before its first pose runs through", ClipLook.seam(_clip(turn, FRAMES - 1, FRAMES)).verdict, "smooth")
	_ok = t.eq("the first pose again and then a picture of waiting holds", ClipLook.seam(_clip(turn, FRAMES, FRAMES + 1)).verdict, "holds")
	_ok = t.eq("a last pose far from the first jumps", ClipLook.seam(_clip(func(i: int) -> float: return i, FRAMES, FRAMES)).verdict, "jumps")
	_ok = t.eq("a clip that stands still at its ends rests", ClipLook.seam(_clip(func(_i: int) -> float: return 5.0, FRAMES, FRAMES)).verdict, "rests")
	quit(t.verdict())


# Turns one bone; `last` is the last picture with a key, `length` the clip's length, both counted in pictures.
func _clip(degrees: Callable, last: int, length: int) -> Animation:
	var clip := Animation.new()
	clip.length = length * FRAME
	clip.loop_mode = Animation.LOOP_LINEAR
	var track := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(track, "Rig:arm")
	for i in last + 1:
		var _key := clip.rotation_track_insert_key(track, i * FRAME, Quaternion(Vector3.UP, deg_to_rad(degrees.call(i))))
	return clip
