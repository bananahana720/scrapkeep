extends "res://tools/self_play.gd"

# The bot's play as always, with a line for every slow picture and every picture the driver had to compile for:
#   ... -- --self-play --self-play-script=res://tools/pipeline_spy.gd --self-play-spy=/abs/spy.ndjson [--self-play-spy-names=1]
# With names it also says what was new in the game since the last such picture. The search takes time itself, so a run
# with names is for names and one without is for times. Only a drawn game compiles anything.

const DrawKinds := preload("res://tools/draw_kinds.gd")
const SLOW_MS := 33.0
const COUNTS := {
	"canvas": Performance.PIPELINE_COMPILATIONS_CANVAS, "mesh": Performance.PIPELINE_COMPILATIONS_MESH,
	"surface": Performance.PIPELINE_COMPILATIONS_SURFACE, "draw": Performance.PIPELINE_COMPILATIONS_DRAW,
	"special": Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
}

var _spy_file: FileAccess
var _names := false
var _seen := {}
var _counts := {}
var _last_us := 0
var _picture := 0


func _ready() -> void:
	super()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--self-play-spy="):
			_spy_file = FileAccess.open(arg.trim_prefix("--self-play-spy="), FileAccess.WRITE)
		elif arg.begins_with("--self-play-spy-names="):
			_names = arg.trim_prefix("--self-play-spy-names=") == "1"
	if _spy_file == null:
		push_error("pipeline_spy: --self-play-spy wants a file that can be written")
		get_tree().quit.call_deferred(2)
		return
	RenderingServer.frame_post_draw.connect(_after_picture)


func _exit_tree() -> void:
	super()
	if _spy_file != null:
		_spy_file.close()


func _after_picture() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0 if _last_us > 0 else 0.0
	_picture += 1
	var grown := {}
	for key: String in COUNTS:
		var count := int(Performance.get_monitor(COUNTS[key]))
		if count != int(_counts.get(key, 0)):
			grown[key] = count - int(_counts.get(key, 0))
			_counts[key] = count
	if ms > SLOW_MS or grown.has("draw") or grown.has("surface") or grown.has("mesh"):
		var flow = game.flow
		var row := {"s": snappedf(now / 1.0e6, 0.001), "ms": snappedf(ms, 0.1), "picture": _picture, "asked": grown,
			"stage": game.run.stage if game.run != null else 0, "state": flow.state_name() if flow != null else "",
			"boss": flow != null and bool(flow.boss_active), "covered": game.get_viewport().disable_3d,
			"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1),
			"physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1)}
		if _names and not grown.is_empty():
			row["new"] = _news()
		_spy_file.store_line(JSON.stringify(row))
		_spy_file.flush()
	_last_us = Time.get_ticks_usec() if _names else now


func _news() -> Array:
	var out := []
	var found := DrawKinds.of_tree(game)
	for kind: String in found:
		if not _seen.has(kind):
			_seen[kind] = true
			var part: Node3D = found[kind]
			out.append("%s%s | %s" % ["" if part.is_visible_in_tree() else "(hidden) ", game.get_path_to(part), kind])
	return out
