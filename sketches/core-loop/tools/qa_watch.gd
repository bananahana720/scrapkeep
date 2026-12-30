extends "res://src/core/play_watch.gd"

const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const DETAIL_M := 15.0
const TOLD := ["fell", "wedged"]
# A ball can also roll on and on inside a trap. This long in so small a circle, with somewhere to go and no fight that
# holds it there, is one.
const PEN_M := 25.0
const PEN_S := 25.0
const WARDEN_M := 90.0
const TOLD_PREFIX := "play-watch: "

# The longest a fight left a player without a word who found nothing to do in it.
var unhelped_max := 0.0

var _driver
var _pen := Vector3.INF
var _pen_s := 0.0
var _unhelped := 0.0
var _helped := false
var _file: FileAccess


func setup(game, driver, path: String) -> void:
	_driver = driver
	_file = FileAccess.open(path, FileAccess.WRITE)
	watch(game, _write)


func step(delta: float) -> void:
	super(delta)
	if _game == null or _game.player == null or _game.flow == null or _game.run == null:
		return
	var player: Object = _game.player
	var flow: Object = _game.flow
	var ball: Vector3 = player.call("ball_position")
	if _held(flow, ball) or not _pen.is_finite() or ball.distance_to(_pen) > PEN_M:
		_pen = ball
		_pen_s = 0.0
		return
	_pen_s += delta
	if _pen_s >= PEN_S:
		_emit("penned", _pen, str(flow.call("state_name")), {})


# Reasons to stay in one place: a menu, a yard that locks its gates, the Warden, a robot that only wanders.
func _held(flow: Object, ball: Vector3) -> bool:
	if str(flow.call("state_name")) != "stage" or _who().get("goal", "") == "wander":
		return true
	var gate: Object = flow.get("gate")
	if gate != null and gate.call("lock_active"):
		return true
	var warden: Variant = flow.get("warden")
	if not is_instance_valid(warden):
		return false
	var body: Node3D = warden
	return body.global_position.distance_to(ball) < WARDEN_M


func _write(row: Dictionary) -> void:
	_file.store_line(JSON.stringify(row))
	_file.flush()
	if String(row.get("kind", "")) in TOLD:
		print(TOLD_PREFIX + JSON.stringify(row))


func _who() -> Dictionary:
	return {"goal": String(_driver.get("_goal")) if _driver != null else ""}


func _detail(ball: Vector3) -> Dictionary:
	var out := super(ball)
	var boss = _driver._boss() if _game.flow.state_name() == "boss" and _driver.has_method("_boss") else null
	if boss != null and boss.has_method("pickups_left"):
		var near := []
		for p in boss.pickups_left():
			if ball.distance_to(p["at"]) < DETAIL_M:
				near.append({"at": _v(p["at"]), "source": p["source"], "d": snappedf(ball.distance_to(p["at"]), 0.1)})
		out["pickups"] = near
	return out


# A fight writes no line on purpose (417a255f7), but one for a player who is stuck in it. So an empty plate counts only
# outside a fight, and inside one the wait of a stuck player for that line.
func read_text(since := 1.0) -> void:
	if _game == null or _game.hud == null or _game.flow == null or not _game.flow.in_play() or not KeyGlyphs.fight_live(_game.flow):
		_unhelped = 0.0
		_helped = false
		super(since)
		return
	var outside := blank_max
	_blank = 0.0
	super(since)
	_blank = 0.0
	blank_max = outside
	if String(_game.hud.objective_reading().get("words", "")).strip_edges() != "":
		_helped = true
		_unhelped = 0.0
	elif not _helped and _lost() and not _marked():
		_unhelped += since
		unhelped_max = maxf(unhelped_max, _unhelped)


# Whether the fight itself says that the player has found nothing to do in it.
func _lost() -> bool:
	var boss = _game.ctx.boss
	if is_instance_valid(boss) and boss.has_method("plate_reading") and boss.plate_reading().get("stuck", false):
		return true
	var warden = _game.flow.warden
	var driver = warden.get("mount_driver") if is_instance_valid(warden) else null
	return driver != null and driver.has_method("plate_reading") and driver.plate_reading(warden).get("stuck", false)


# The line waits while a red mark lies on the ground.
func _marked() -> bool:
	return (Engine.get_main_loop() as SceneTree).get_node_count_in_group(Threat.GROUP) > 0
