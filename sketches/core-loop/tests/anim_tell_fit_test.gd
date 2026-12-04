extends SceneTree

const T := preload("res://tests/support/t.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const BossModel := preload("res://src/combat/boss_model.gd")
const WakingBoss := preload("res://src/boss/waking.gd")
const WakingDress := preload("res://src/boss/waking_dress.gd")
const WardenCls := preload("res://src/combat/warden.gd")
const ForemanCls := preload("res://src/combat/foreman.gd")
const DispatcherCls := preload("res://src/combat/dispatcher.gd")
const SplitterCls := preload("res://src/combat/splitter.gd")
const WardenDress := preload("res://src/presentation/warden_dress.gd")

const M := "res://assets/models/"
const TELL_FLOOR := 0.6
const EPS := 0.001

const KNOWN := {
	"enemy_dispatcher tell covers": "A6 Dispatcher tell retime: clip 1.0 s < WARN 1.2 s; kill_first_motion.py header",
}

var t := T.new("anim_tell_fit_test")
var _seen := {}
var _held: Array = []
var _players := {}


func _initialize() -> void:
	_run.call_deferred()


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null


func _player(path: String) -> AnimationPlayer:
	if _players.has(path):
		return _players[path]
	var res := load(path)
	var player: AnimationPlayer = null
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		_held.append(inst)
		player = _find_player(inst)
	_players[path] = player
	return player


func _clip(path: String, clip: String) -> Animation:
	var p := _player(path)
	if p == null or not p.has_animation(clip):
		return null
	return p.get_animation(clip)


func _gate(id: String, ok: bool, detail: String) -> void:
	if KNOWN.has(id):
		_seen[id] = true
		t.check(id + " (KNOWN mismatch, remove the row once fixed)", not ok, "%s | %s" % [KNOWN[id], detail])
	else:
		t.check(id, ok, detail)


static func covers(length: float, window: float) -> bool:
	return length >= window - EPS


static func fits(length: float, window: float) -> bool:
	return length <= window + EPS


static func peak_readable(blend: float, window: float) -> bool:
	return blend <= window - TELL_FLOOR + EPS


func _tell(glb: String, clip: String, window: float, source: String, rules: Array) -> void:
	var stem := glb.get_file().get_basename()
	var anim := _clip(glb, clip)
	if not t.check("%s has clip %s" % [stem, clip], anim != null, glb):
		return
	print("TELLFIT %s %s clip=%.3f s window=%.3f s (%s)" % [stem, clip, anim.length, window, source])
	if "covers" in rules:
		_gate("%s %s covers" % [stem, clip], covers(anim.length, window), "clip %.3f vs window %.3f (%s)" % [anim.length, window, source])
	if "fits" in rules:
		_gate("%s %s fits" % [stem, clip], fits(anim.length, window), "clip %.3f vs window %.3f (%s)" % [anim.length, window, source])


func _peak(stem: String, clip: String, blend: float, window: float, source: String) -> void:
	print("TELLFIT %s %s blend=%.3f s window=%.3f s latest-blend=%.3f s (%s)" % [stem, clip, blend, window, window - TELL_FLOOR, source])
	_gate("%s %s peak" % [stem, clip], peak_readable(blend, window),
		"blend %.2f s leaves %.2f s of full-weight tell, floor %.1f s (%s)" % [blend, window - blend, TELL_FLOOR, source])


func _run() -> void:
	_controls()
	_brindle()
	_wardens()
	_waking()
	_kill_first()
	for id in KNOWN:
		t.check("KNOWN row was checked: " + id, _seen.has(id), "a KNOWN id no check visited is stale")
	for inst in _held:
		inst.free()
	quit(t.verdict())


func _controls() -> void:
	t.check("control: covers flags a clip shorter than its window", not covers(1.0, 1.2))
	t.check("control: covers passes a clip equal to its window (float32 length)", covers(1.39999997615814, 1.4))
	t.check("control: fits flags a clip longer than its window", not fits(2.4, 2.0))
	t.check("control: peak flags a blend as long as the window", not peak_readable(2.0, 2.0))
	t.check("control: peak passes a 0.1 s blend in a 2.0 s window", peak_readable(0.1, 2.0))
	t.check("control: peak passes a blend that leaves exactly the floor", peak_readable(1.4, 2.0))


func _brindle() -> void:
	var b := M + "bosses/boss_brindle.glb"
	_tell(b, "crane_warn", Rules.CRANE_WARN, "boss_rules.gd CRANE_WARN", ["covers", "fits"])
	_tell(b, "charge_warn", Rules.CHARGE_WARN, "boss_rules.gd CHARGE_WARN", ["covers", "fits"])
	_tell(b, "drone_deploy", Rules.DRONE_WARN, "boss_rules.gd DRONE_WARN", ["covers", "fits"])
	_tell(b, "slag_warn", Rules.SLAG_WARN, "boss_rules.gd SLAG_WARN, 9 s clip = warn + live", ["covers"])
	var slag := _clip(b, "slag_warn")
	if slag != null:
		var track := -1
		for i in slag.get_track_count():
			if String(slag.track_get_path(i)).ends_with("SlagThroat") and slag.track_get_type(i) == Animation.TYPE_POSITION_3D:
				track = i
		if t.check("slag_warn has a SlagThroat position track", track >= 0):
			var held: Vector3 = slag.position_track_interpolate(track, Rules.SLAG_WARN + Rules.SLAG_LIVE / 2.0)
			var at_warn: Vector3 = slag.position_track_interpolate(track, Rules.SLAG_WARN)
			var before: Vector3 = slag.position_track_interpolate(track, Rules.SLAG_WARN / 2.0)
			_gate("boss_brindle slag_warn key", at_warn.distance_to(held) <= EPS and before.distance_to(held) > 0.01,
				"throat %.4f m from its held pose at SLAG_WARN %.1f s, %.4f m at half" % [at_warn.distance_to(held), Rules.SLAG_WARN, before.distance_to(held)])
		_gate("boss_brindle slag_warn live", covers(slag.length, Rules.SLAG_WARN + Rules.SLAG_LIVE - EPS),
			"clip %.1f s holds warn + SLAG_LIVE %.1f s (boss_rules.gd)" % [slag.length, Rules.SLAG_WARN + Rules.SLAG_LIVE])
	_peak("boss_brindle", "crane_warn", BossModel.blend_for("crane_warn"), Rules.CRANE_WARN, "boss_model.gd BLENDS")
	_peak("boss_brindle", "charge_warn", BossModel.blend_for("charge_warn"), Rules.CHARGE_WARN, "boss_model.gd BLENDS")
	_peak("boss_brindle", "slag_warn", BossModel.blend_for("slag_warn"), Rules.SLAG_WARN, "boss_model.gd BLENDS")
	_peak("boss_brindle", "drone_deploy", BossModel.blend_for("drone_deploy"), Rules.DRONE_WARN, "boss_model.gd BLENDS")


func _wardens() -> void:
	var window: float = WardenCls.PULSE_TELEGRAPH
	for kind in WardenDress.BODY_CHARGE:
		var clip: String = WardenDress.BODY_CHARGE[kind]
		var glb: String = WardenDress.BODIES[kind]["body"] if WardenDress.BODIES.has(kind) else ""
		if not t.check("%s has a body GLB in WardenDress.BODIES" % kind, glb != "", kind):
			continue
		_tell(glb, clip, window, "warden.gd PULSE_TELEGRAPH", ["covers"] if kind == "swarm" else ["covers", "fits"])


func _waking() -> void:
	for glb in [M + "bosses/boss_waking_base.glb", M + "bosses/boss_waking_kit.glb"]:
		_tell(glb, "pulse_warn", WardenCls.PULSE_TELEGRAPH, "warden.gd PULSE_TELEGRAPH", ["covers", "fits"])
		for pair in WakingDress.FLOOR_CLIPS:
			_tell(glb, pair[0], WakingBoss.FLOOR_WARN, "waking.gd FLOOR_WARN", ["covers", "fits"])
	_peak("boss_waking", "pulse_warn", BossModel.blend_for("pulse_warn"), WardenCls.PULSE_TELEGRAPH, "boss_model.gd BLENDS")
	for pair in WakingDress.FLOOR_CLIPS:
		_peak("boss_waking", pair[0], BossModel.blend_for(pair[0]), WakingBoss.FLOOR_WARN, "boss_model.gd BLENDS")


func _kill_first() -> void:
	_tell(M + "world_one/enemy_foreman.glb", "tell", ForemanCls.HORN_LEAD, "foreman.gd HORN_LEAD", ["covers"])
	_tell(M + "world_one/enemy_dispatcher.glb", "tell", DispatcherCls.WARN, "dispatcher.gd WARN = SUCK + FLIGHT", ["covers"])
	_tell(M + "world_one/enemy_splitter.glb", "tell", SplitterCls.POP_DELAY, "splitter.gd POP_DELAY", ["covers"])
