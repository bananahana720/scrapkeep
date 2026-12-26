extends Node

const ImpactLook := preload("res://src/combat/impact_look.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const BallTuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const Density := preload("res://src/presentation/density.gd")
const Roster := preload("res://src/combat/roster.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const SpecialCues := preload("res://src/combat/special_cues.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const DullHit := preload("res://src/presentation/dull_hit.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")


const FAMILY := {Roster.FLEET: "fleet", Roster.REACTOR: "ancient", Roster.SWARM: "ancient", Roster.MIND: "ancient"}
const MOMENTS := {
	"fleet": {
		"arrive": {"steam_puff": 6, "brass_spark": 8},
		"arriving": {"steam_jet": 10},
		"windup": {"steam_jet": 10},
		"release": {"steam_puff": 4},
		"hit": {"brass_spark": 5},
		"heavy": {"brass_spark": 14, "steam_puff": 4},
		"chunk": {"plate_chunks": 12, "brass_spark": 16, "steam_puff": 6},
		"death": {"steam_puff": 5, "brass_spark": 10},
		"stagger": {"steam_jet": 10},
	},
	"ancient": {
		"arrive": {"seam_motes": 12, "arc_fizz": 6},
		"arriving": {"arc_crawl": 8},
		"windup": {"arc_crawl": 10},
		"release": {"arc_fizz": 8},
		"hit": {"arc_fizz": 5},
		"heavy": {"arc_fizz": 12, "shell_shards": 6},
		"chunk": {"shell_shards": 14, "arc_fizz": 14, "seam_motes": 10},
		"death": {"seam_motes": 10, "arc_fizz": 10},
		"stagger": {"arc_crawl": 10},
	},
}
# What an iron Warden loses instead of ceramic.
const IRON_MOMENTS := {
	"heavy": {"arc_fizz": 12, "plate_chunks": 6},
	"chunk": {"plate_chunks": 14, "arc_fizz": 14, "seam_motes": 10},
}
const WORDS := {"fleet_heavy": "KLANG", "ancient_heavy": "KRZZT", "stagger": "KRNK", "elite": "CLOCKED OUT"}
const WARM_GLYPHS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!?.,'+-%"
const ELITE_SIGH := {"steam_puff": 8}
const ANCIENT_ELITE_SIGH := {"seam_motes": 8, "arc_fizz": 6}
const WORD_TINT := {"fleet": Palette.BRASS, "ancient": Palette.ANCIENT}

const SPECIALS := {
	"foreman": {"family": "fleet", "presence": {"steam_jet": 3},
		"spawn": {"steam_puff": 8, "brass_spark": 8},
		"tell": {"steam_puff": 10, "phase_ring": 40}, "tell_tint": Palette.BRASS, "tell_word": "HOOONK",
		"break": {"steam_puff": 10, "brass_spark": 16}, "break_word": "SHIFT OVER"},
	"dispatcher": {"family": "fleet", "presence": {},
		"spawn": {"brass_spark": 8, "phase_ring": 24}, "spawn_tint": Palette.AMBER,
		"tell": {"steam_puff": 8, "phase_ring": 24}, "tell_tint": Palette.AMBER, "tell_word": "NEXT",
		"break": {"brass_spark": 16, "steam_puff": 4}, "break_word": "OUT OF ORDER"},
	"splitter": {"family": "fleet", "presence": {"fuse_sputter": 6},
		"spawn": {"brass_spark": 8},
		"tell": {"brass_spark": 16, "phase_ring": 30}, "tell_tint": Palette.SAND, "tell_word": "1+1+1",
		"break_split": {"brass_spark": 10, "steam_puff": 6}, "break_split_word": "UNION RULES",
		"break_clean": {"brass_spark": 16, "steam_puff": 3}, "break_clean_word": "CLEAN"},
	"linker": {"family": "fleet", "presence": {},
		"spawn": {"brass_spark": 8},
		"tell": {"brass_spark": 10}, "tell_word": "TWANG", "cable": true,
		"break": {"brass_spark": 16, "plate_chunks": 6}, "break_word": "CLANG"},
}

const BOSSES := {
	"brindle": {"family": "fleet", "tint": Palette.BRASS, "reach": 8.0,
		"phase": {"phase_ring": 64, "steam_puff": 10, "brass_spark": 16, "plate_chunks": 12}, "phase_word": ""},
	"waking": {"family": "ancient", "tint": Palette.ANCIENT, "reach": 5.0,
		"phase": {"phase_ring": 64, "arc_fizz": 14, "shell_shards": 14, "seam_motes": 12}, "phase_word": "KRAKK",
		"fall_word": "BACK TO SLEEP"},
	"mind": {"family": "ancient", "tint": Palette.ANCIENT, "reach": 5.0,
		"phase": {"phase_ring": 64, "arc_fizz": 14, "shell_shards": 14, "seam_motes": 12}, "phase_word": "RECALIBRATING",
		"fall_word": "SIGNAL LOST"},
}
const FALL_BLASTS := 5
const FALL_GAP := 0.22
const WINK_DELAY := 60.0 / 129.0

const WORD_POOL := 4
const WORD_LIFE := 0.9
const HIT_WORD_LIFE := 0.21
const WORD_SLAM := 0.06
const WORD_GAP := 0.4
const WORD_HEIGHT := 3.2
const WORD_FIT := 0.9
const CROWD_WORD_FIT := 0.19
const CROWD_WORD_POP := 1.22
const CROWD_BALL_MARGIN := 1.4
const HIT_GAP := 0.12
const HITS_PER_TENTH := 8
const DAZE_SPIN := 4.5
const DAZE_STUN_LIFT := 0.75
const SAMPLE_SECONDS := 0.1
const SPOT_STEPS := [Vector2(0, 0), Vector2(0, -1), Vector2(0, 1), Vector2(0, -2), Vector2(0, 2), Vector2(-1, 0), Vector2(1, 0),
		Vector2(0, -3), Vector2(0, 3), Vector2(-2, 0), Vector2(2, 0), Vector2(-3, 0), Vector2(3, 0), Vector2(0, -4), Vector2(0, 4)]

var ctx
var root: Node3D
var spawned := {}
var moments: Array = []
const LOG_KEEP := 64
var reduced_motion := false

var _fx := {}
var _fx_next := {}
var _busy := {}
var _follows: Array = []
var _windups := {}
var _dazes := {}
var _status_emitters := {}
var _arrivals := {}
var _chunks := {}
var _last_hit := {}
var _hits_window := 0
var _hits_clock := 0.0
var _words: Array = []
var _word_root: Node3D
var _word_guard: PlayerFx.PauseGuard
var _room = null
var _word_next := 0
var _last_word := -INF
var _cables: Array = []
var _cable_mesh: ImmediateMesh
var _cable_rng := RandomNumberGenerator.new()
var _queue: Array = []
var _clock := 0.0
var _sample := 0.0
var _boss_at := Vector3.ZERO
var director_ref = null
var kill_mark = null


func marked(enemy: Node3D) -> bool:
	return is_instance_valid(enemy) and _dazes.has(enemy.get_instance_id())


func setup(ctx_ref) -> void:
	add_to_group(PlayerFx.MARKS_GROUP)
	ctx = ctx_ref
	name = "MachineFx"
	_cable_rng.seed = 0x1C4
	root = Node3D.new()
	root.name = "MachineEffects"
	ctx.root.add_child(root)
	for id in FxLibrary.SPECS:
		if FxLibrary.SPECS[id].get("owner", "vfx") != "machine":
			continue
		var pool: Array = []
		for i in int(FxLibrary.SPECS[id]["pool"]):
			var p := FxLibrary.build(id)
			p.name = "%s_%d" % [p.name, i]
			root.add_child(p)
			pool.append(p)
		_fx[id] = pool
		_fx_next[id] = 0
	_word_root = Node3D.new()
	_word_root.name = "Words"
	root.add_child(_word_root)
	_word_guard = PlayerFx.PauseGuard.new()
	_word_guard.root = _word_root
	add_child(_word_guard)
	for i in WORD_POOL:
		_words.append(_make_word())
	var view := MeshInstance3D.new()
	view.name = "CableArcs"
	_cable_mesh = ImmediateMesh.new()
	view.mesh = _cable_mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.material_override = _cable_arc_material()
	root.add_child(view)
	var events = ctx.events
	SignalWire.listen(events, "enemy_spawned", _on_spawned)
	SignalWire.listen(events, "enemy_struck", _on_struck)
	SignalWire.listen(events, "posture_changed", _on_posture)
	SignalWire.listen(events, "boss_phase_changed", _on_boss_phase)
	SignalWire.listen(events, "boss_defeated", _on_boss_defeated)
	SignalWire.listen(events, "stage_entered", func(_stage: int, _retry: bool): clear())
	SignalWire.listen(events, "stage_content_cleared", func(_reason: String): clear())


static func _moment(enemy: Node3D, family: String, what: String) -> Dictionary:
	return IRON_MOMENTS[what] if IRON_MOMENTS.has(what) and WardenIron.worn_by(enemy) else MOMENTS[family][what]


static func family_of(faction: String) -> String:
	return FAMILY.get(faction, "fleet")


static func family_of_kind(kind: String) -> String:
	return family_of(String(Roster.row(kind).get("faction", Roster.FLEET)))


static func special_of(enemy: Node) -> String:
	return SpecialCues.special_of(enemy)


static func special_sound(special: String, moment: String) -> String:
	return SpecialCues.sound(special, moment)


func clear() -> void:
	for id in _fx:
		for p: GPUParticles3D in _fx[id]:
			p.emitting = false
			p.visible = false
	_busy.clear()
	_follows.clear()
	_windups.clear()
	_dazes.clear()
	_status_emitters.clear()
	_arrivals.clear()
	_chunks.clear()
	_last_hit.clear()
	_cables.clear()
	_queue.clear()
	for w in _words:
		w["node"].visible = false
		w["t"] = INF
	if _cable_mesh != null:
		_cable_mesh.clear_surfaces()


var _horde_fire_frame := -1
var _horde_fire_count := 0


# `near_left`: how strongly its motes stay to be seen, small, right before the lens.
func fire(effects: Dictionary, at: Vector3, tint := Color.TRANSPARENT, cls := "P5", near_left := 0.0) -> int:
	if root == null or not root.is_inside_tree():
		return 0
	var fired := 0
	var horde_on: bool = root != null and is_instance_valid(root) and bool(root.get_meta("horde_active", false))
	var phys_frame := Engine.get_physics_frames()
	if horde_on and phys_frame != _horde_fire_frame:
		_horde_fire_frame = phys_frame
		_horde_fire_count = 0
	for id in effects:
		if horde_on and _horde_fire_count >= 2:
			break
		var count := _thin(int(effects[id]), _class_of(id, cls))
		if count <= 0 or not _fx.has(id) or FxLibrary.SPECS[id]["attach"] != "world":
			continue
		var pool: Array = _fx[id]
		var p: GPUParticles3D = pool[_fx_next[id]]
		_fx_next[id] = (_fx_next[id] + 1) % pool.size()
		if horde_on and p.has_meta("_last_fire_frame") and int(p.get_meta("_last_fire_frame")) == phys_frame:
			spawned[id] = spawned.get(id, 0) + 1
			fired += 1
			continue
		if horde_on:
			p.set_meta("_last_fire_frame", phys_frame)
			_horde_fire_count += 1
		var fx_style := 2.0 if id == "phase_ring" and tint == Palette.ANCIENT else -1.0
		FxLibrary.fire(p, id, "enemy_struck", count, at, tint if FxLibrary.SPECS[id]["colour"] == "row" else Color.TRANSPARENT, Vector3.ZERO, fx_style, near_left)
		spawned[id] = spawned.get(id, 0) + 1
		fired += 1
	return fired


static func _class_of(id: String, cls: String) -> String:
	if cls == "P1":
		return cls
	return "P7" if id in ["steam_puff", "steam_jet", "seam_motes"] else cls


# The bursts of one kind, the longest ago first and the newest last.
func bursts(id: String) -> Array:
	var next: int = _fx_next[id]
	return _fx[id].slice(next) + _fx[id].slice(0, next)


func _thin(count: int, cls: String) -> int:
	if not cls in Density.GOVERNED_CLASSES:
		return count
	var band: Dictionary = Density.live().band()
	var keep := float(band["alpha"]) / 0.9
	if cls == "P7":
		keep *= keep
	return int(round(count * keep))


func follow(id: String, node: Node3D, count: int, lift: float, seconds := INF, tint := Color.TRANSPARENT, spin := 0.0) -> GPUParticles3D:
	if not _fx.has(id) or not is_instance_valid(node) or count <= 0:
		return null
	for p: GPUParticles3D in _fx[id]:
		if _busy.has(p):
			continue
		_busy[p] = true
		p.amount_ratio = clampf(float(count) / float(p.amount), 0.0, 1.0)
		p.global_transform = Transform3D(Basis.IDENTITY, node.global_position + Vector3.UP * lift)
		var pass_mat: Material = p.material_override if p.material_override != null else (p.draw_pass_1.surface_get_material(0) if p.draw_pass_1 != null and p.draw_pass_1.get_surface_count() > 0 else null)
		if pass_mat is ShaderMaterial:
			p.set_instance_shader_parameter("tint", tint if tint.a > 0.0 else FxLibrary.colour(id, "enemy_struck"))
		FxLibrary.set_heat(p, FxLibrary.look(id))
		p.visible = true
		p.emitting = true
		_follows.append({"emitter": p, "node": node, "lift": lift, "until": _clock + seconds, "spin": spin})
		spawned[id] = spawned.get(id, 0) + 1
		return p
	return null


func stop_follow(p: GPUParticles3D) -> void:
	if p == null:
		return
	p.emitting = false
	p.visible = false
	_busy.erase(p)
	var fi := _follows.size() - 1
	while fi >= 0:
		if _follows[fi]["emitter"] == p:
			_follows.remove_at(fi)
		fi -= 1


func _note(moment: String, who: String, at: Vector3) -> void:
	moments.append([_clock, moment, who, at])
	if moments.size() > LOG_KEEP:
		moments.pop_front()
	spawned[moment] = spawned.get(moment, 0) + 1


func _make_word() -> Dictionary:
	var label := word_label()
	label.visible = false
	_word_root.add_child(label)
	return {"node": label, "t": INF, "life": WORD_LIFE, "at": Vector3.ZERO, "scale": 1.0, "candy": false}


func hide_words() -> void:
	_word_guard.hide_root()


static func word_label() -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 112
	label.pixel_size = 0.01
	label.outline_size = 30
	label.outline_modulate = Palette.CHARCOAL
	label.uppercase = true
	label.double_sided = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.render_priority = 20
	label.outline_render_priority = 19
	label.name = "Word"
	return label


static func warm_views(glyphs: String) -> Array[Node3D]:
	var label := word_label()
	label.text = glyphs
	return [label]


func word(text: String, at: Vector3, tint: Color, force := false, life := WORD_LIFE, size := 1.0) -> bool:
	if not PlayerFx.COMIC_WORDS or root == null or not root.is_inside_tree() or text == "":
		return false
	if not force and _clock - _last_word < WORD_GAP:
		return false
	var probe: Label3D = _words[0]["node"]
	var font: Font = probe.font if probe.font != null else ThemeDB.get_project_theme().default_font
	var width_px := font.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, probe.font_size).x + probe.outline_size
	if not is_instance_valid(_room):
		_room = get_tree().get_first_node_in_group(PlayerFx.ROOM_GROUP)
	var room = _room
	var crowd_hit := bool(ctx.root.get_meta("horde_active", false)) and text in WORDS.values()
	if room != null:
		var gate_ok: bool = room.word_gate_open(force) if room.has_method("word_gate_open") else (force or (room.candy_room() and Density.live().band()["max"] <= 0.7))
		if not gate_ok:
			return false
		var spot = _free_spot(room, width_px, at, size, crowd_hit)
		if spot == null:
			if not force:
				return false
		else:
			at = spot
	elif not force and Density.live().band()["max"] > 0.7:
		return false
	_last_word = _clock
	var slot: Dictionary = _words[_word_next]
	_word_next = (_word_next + 1) % _words.size()
	var label: Label3D = slot["node"]
	label.text = text
	label.modulate = tint
	label.visible = true
	slot["t"] = 0.0
	slot["life"] = life
	slot["at"] = at
	slot["scale"] = size
	slot["candy"] = not force
	slot["crowd_hit"] = crowd_hit
	slot["width_px"] = width_px
	_draw_word(slot)
	if not label.visible:
		return false
	_note("word", text, at)
	return true


func word_rects(cam: Camera3D) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if cam == null:
		return out
	for slot in _words:
		if slot["t"] >= slot["life"] or not slot["node"].visible:
			continue
		var label: Label3D = slot["node"]
		var at := label.global_position
		if cam.is_position_behind(at):
			continue
		var r := _word_bounds(cam, slot, at, label.scale.x)
		if r.has_area():
			out.append(r.grow(PlayerFx.WORD_WARNING_GAP * 0.5))
	return out


func candy_alive() -> int:
	var n := 0
	for slot in _words:
		if slot["candy"] and slot["t"] < slot["life"]:
			n += 1
	return n


func _word_bounds(cam: Camera3D, slot: Dictionary, at: Vector3, size: float) -> Rect2:
	var label: Label3D = slot["node"]
	var centre := cam.unproject_position(at)
	var px := cam.unproject_position(at + cam.global_basis.y).distance_to(centre)
	var height := label.font_size + (label.outline_size if slot["crowd_hit"] else 0)
	var half := Vector2(slot["width_px"], height) * label.pixel_size * size * px * 0.5
	return Rect2(centre - half, half * 2.0)


func _ball_rect(cam: Camera3D) -> Rect2:
	var at: Vector3 = ctx.player.shown_position()
	var centre := cam.unproject_position(at)
	var rim := cam.unproject_position(at + cam.global_basis.x * BallTuning.RADIUS)
	return Rect2(centre, Vector2.ZERO).grow(centre.distance_to(rim) * CROWD_BALL_MARGIN)


func _free_spot(room, width_px: float, at: Vector3, size: float, crowd_hit := false):
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or cam.is_position_behind(at):
		return at
	var slot := {"width_px": width_px, "node": _words[0]["node"], "crowd_hit": crowd_hit}
	var fitted := _fit(slot, at, size)
	if crowd_hit and not reduced_motion:
		fitted *= CROWD_WORD_POP
	var shown := _below_top(slot, at, fitted)
	var depth := -(cam.global_transform.affine_inverse() * at).z
	var bounds := _word_bounds(cam, slot, shown, fitted)
	var half := bounds.size * 0.5
	var centre := bounds.get_center()
	var avoid: Array[Rect2] = room.fight_avoid_rects(cam) if room != null and room.has_method("fight_avoid_rects") else ([] as Array[Rect2])
	if crowd_hit:
		avoid.append(_ball_rect(cam))
	for step in SPOT_STEPS:
		var move: Vector2 = step * half * 2.0
		var rect := Rect2(centre + move - half, half * 2.0)
		if room.spot_free(rect) and not avoid.any(func(r: Rect2): return r.intersects(rect)):
			if move == Vector2.ZERO:
				return at
			return cam.project_position(cam.unproject_position(at) + move, maxf(depth, cam.near + 0.1))
	return null


func _draw_word(slot: Dictionary) -> void:
	var label: Label3D = slot["node"]
	var t: float = slot["t"]
	var life: float = slot["life"]
	var size: float = slot["scale"]
	var at: Vector3 = slot["at"]
	size = _fit(slot, at, size)
	var squash := Vector3.ONE
	if not reduced_motion and t < WORD_SLAM:
		var u := clampf(t / WORD_SLAM, 0.0, 1.0)
		size *= lerpf(CROWD_WORD_POP if slot["crowd_hit"] else 1.6, 1.0, u)
		var bounce := sin(u * PI)
		squash = Vector3(1.0 - 0.08 * bounce, 1.0 + 0.14 * bounce, 1.0)
	at = _below_top(slot, at, size)
	var fade := minf(0.25, life * 0.5)
	var leave := clampf((t - (life - fade)) / maxf(0.0001, fade), 0.0, 1.0)
	if leave > 0.0:
		var side := Vector3.RIGHT
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null:
			side = cam.global_basis.x
		if not reduced_motion:
			at += (side + Vector3.UP) * leave * 1.2
	if slot["crowd_hit"]:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			# A fast turn can carry the ball under an earlier impact.
			if cam.is_position_behind(at) or _ball_rect(cam).intersects(_word_bounds(cam, slot, at, size)):
				label.visible = false
				slot["t"] = life
				return
	label.global_position = at
	label.scale = squash * size
	label.modulate.a = FlashGuard.info(1.0 - leave)
	label.outline_modulate.a = 1.0 - leave


func _below_top(slot: Dictionary, at: Vector3, size: float) -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or cam.is_position_behind(at):
		return at
	var label: Label3D = slot["node"]
	var screen := cam.unproject_position(at)
	var px_per_m := cam.unproject_position(at + cam.global_basis.y).distance_to(screen)
	var half := label.font_size * label.pixel_size * size * px_per_m * 0.5
	var top := get_viewport().get_visible_rect().size.y * ScreenRegions.BANDS["top"].y
	var over := top - (screen.y - half)
	if over <= 0.0 or px_per_m <= 0.0:
		return at
	return at - cam.global_basis.y * (over / px_per_m)


func _fit(slot: Dictionary, at: Vector3, size: float) -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var width_m: float = float(slot.get("width_px", 0.0)) * (slot["node"] as Label3D).pixel_size * size
	if cam == null or width_m <= 0.0 or cam.is_position_behind(at):
		return size
	var px_per_m := cam.unproject_position(at + cam.global_basis.x).distance_to(cam.unproject_position(at))
	var room := get_viewport().get_visible_rect().size.y * (CROWD_WORD_FIT if slot["crowd_hit"] else WORD_FIT)
	return size if width_m * px_per_m <= room else size * room / (width_m * px_per_m)


func _on_spawned(enemy: Node3D, kind: String) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	var family := family_of(String(enemy.get("faction"))) if enemy.get("faction") != null else family_of_kind(kind)
	var at := enemy.global_position
	var special := special_of(enemy)
	if special != "":
		SpecialCues.attach(enemy)
		special_moment(special, "spawn", enemy)
		var presence: Dictionary = SPECIALS[special]["presence"]
		for id in presence:
			follow(id, enemy, int(presence[id]), _lift(enemy) + 0.6)
	else:
		# An ancient machine arrives without a sound or a sign at the edge, so its motes never go out altogether.
		fire(MOMENTS[family]["arrive"], at, Color.TRANSPARENT, "P5", 1.0 if family == "ancient" else 0.0)
		_note("arrive", family, at)
	if enemy.has_signal("attack_phase"):
		enemy.attack_phase.connect(_on_phase.bind(enemy, family))
	var machine = enemy.get("machine")
	if is_instance_valid(machine) and not machine.puffed.is_connected(_on_puffed):
		machine.puffed.connect(_on_puffed)
	if enemy.has_signal("special_tell"):
		enemy.connect("special_tell", _on_special_tell.bind(enemy))
	if enemy.has_signal("died"):
		enemy.died.connect(_on_died.bind(enemy, kind, family))
	enemy.tree_exiting.connect(_forget.bind(enemy))


# Beyond this a puff of a waiting machine is smaller than a mark on the picture.
const PUFF_SEEN_M := 60.0


func _on_puffed(pipe: Node3D) -> void:
	if reduced_motion or pipe == null or not pipe.is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(pipe.global_position) < PUFF_SEEN_M:
		# Small and dark, unlike the white steam of a machine that winds up.
		var pool: Array = _fx["steam_puff"]
		var puff: GPUParticles3D = pool[_fx_next["steam_puff"]]
		_fx_next["steam_puff"] = (_fx_next["steam_puff"] + 1) % pool.size()
		FxLibrary.fire(puff, "steam_puff", "enemy_struck", 2, pipe.global_position, Palette.CHARCOAL)


func _forget(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		_follows = _follows.filter(func(f: Dictionary): return is_instance_valid(f["node"]) and is_instance_valid(f["emitter"]))
		return
	if not _follows.is_empty():
		var fi := _follows.size() - 1
		while fi >= 0:
			var f: Dictionary = _follows[fi]
			if not is_instance_valid(f["node"]) or f["node"] == enemy:
				stop_follow(f["emitter"])
			fi -= 1
	var id := enemy.get_instance_id()
	if _windups.has(id):
		stop_follow(_windups[id]["emitter"])
		_windups.erase(id)
	if _dazes.has(id):
		for p in _dazes[id]["emitters"]:
			stop_follow(p)
		_dazes.erase(id)
	if _status_emitters.has(id):
		for key in (_status_emitters[id] as Dictionary):
			stop_follow(_status_emitters[id][key])
		_status_emitters.erase(id)
	_last_hit.erase(id)
	_chunks.erase(id)


static func _lift(enemy: Node3D) -> float:
	var h = enemy.get("half_height")
	return float(h) if h != null else 1.2


func _on_phase(facts: Dictionary, enemy: Node3D, family: String) -> void:
	if not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	var phase := String(facts.get("phase", ""))
	if phase == "windup":
		if _windups.has(id):
			return
		var spec: Dictionary = MOMENTS[family]["windup"]
		var key: String = spec.keys()[0]
		# An engine that works hard steams out of its own pipe, if it has one.
		var machine = enemy.get("machine")
		var pipe: Node3D = machine.exhaust() if is_instance_valid(machine) else null
		var p := follow(key, enemy, int(spec[key]), _lift(enemy) + 0.4) if pipe == null else follow(key, pipe, int(spec[key]), 0.0)
		if p != null:
			p.amount_ratio *= 0.3
			_windups[id] = {"emitter": p, "enemy": enemy, "full": int(spec[key])}
			_note("windup", family, enemy.global_position)
		return
	if _windups.has(id):
		stop_follow(_windups[id]["emitter"])
		_windups.erase(id)
	if phase == "strike" and enemy.is_inside_tree():
		fire(MOMENTS[family]["release"], enemy.global_position + Vector3.UP * _lift(enemy))
		_note("release", family, enemy.global_position)


func _on_struck(enemy: Node3D, kind: String, force: float) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or kind == "synergy" or DullHit.futile(ctx, enemy):
		return
	var horde_on: bool = root != null and is_instance_valid(root) and bool(root.get_meta("horde_active", false))
	if horde_on and (kind == "arc" or kind == "pin" or kind == "fusion" or kind == "item_proc"):
		return
	var id := enemy.get_instance_id()
	if _clock - float(_last_hit.get(id, -INF)) < HIT_GAP:
		return
	if _clock - _hits_clock >= 0.1:
		_hits_clock = _clock
		_hits_window = 0
	if _hits_window >= HITS_PER_TENTH:
		return
	_hits_window += 1
	_last_hit[id] = _clock
	var raw_fac = enemy.get("faction")
	var family := family_of(String(raw_fac)) if raw_fac != null else "fleet"
	var look := ImpactLook.current(enemy)
	var at: Vector3 = look.at if not look.is_empty() else enemy.global_position
	var heavy := force >= 30.0
	var crack: bool = not look.is_empty() and look.split and not look.weight.is_empty()
	fire(_moment(enemy, family, "heavy" if heavy or crack else "hit"), at)
	if heavy and not PlayerFx.rout_owns_hit(enemy) and not enemy.has_meta(BossRules.QUIET_HITS):
		var top := enemy.global_position + Vector3.UP * (_lift(enemy) + WORD_HEIGHT * 0.6)
		word(WORDS[family + "_heavy"], top, WORD_TINT[family], false, HIT_WORD_LIFE, 0.82)


var _death_fx_frame := -1
var _death_fx_count := 0


func _on_died(at: Vector3, _scrap: int, enemy: Node3D, kind: String, family: String) -> void:
	if not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	if _windups.has(id):
		stop_follow(_windups[id]["emitter"])
		_windups.erase(id)
	if _dazes.has(id):
		for p in _dazes[id]["emitters"]:
			stop_follow(p)
		_dazes.erase(id)
	if _status_emitters.has(id):
		for key in (_status_emitters[id] as Dictionary):
			stop_follow(_status_emitters[id][key])
		_status_emitters.erase(id)
	if not _follows.is_empty():
		var fi := _follows.size() - 1
		while fi >= 0:
			var f: Dictionary = _follows[fi]
			if not is_instance_valid(f["node"]) or f["node"] == enemy:
				stop_follow(f["emitter"])
			fi -= 1
	var special := special_of(enemy)
	if special != "":
		special_moment(special, SpecialCues.break_moment(enemy), enemy, at)
		return
	var lifted := at + Vector3.UP * 0.8
	var horde_on: bool = root != null and is_instance_valid(root) and bool(root.get_meta("horde_active", false))
	var pframe := Engine.get_physics_frames()
	if not horde_on:
		fire(MOMENTS[family]["death"], lifted)
		_note("death", family, at)
	else:
		if pframe != _death_fx_frame:
			_death_fx_frame = pframe
			_death_fx_count = 0
		if _death_fx_count < 2:
			_death_fx_count += 1
			fire(MOMENTS[family]["death"], lifted)
			_note("death", family, at)
	var elite := kind == "miniboss" or String(enemy.get_meta("elite_affix", "")) != ""
	if elite:
		fire(MOMENTS[family]["chunk"], lifted, Color.TRANSPARENT, "P1")
		if kill_mark != null:
			kill_mark.card(at + Vector3.UP * WORD_HEIGHT * 0.8)
			fire(ELITE_SIGH if family == "fleet" else ANCIENT_ELITE_SIGH, at + Vector3.UP * WORD_HEIGHT * 0.5, Color.TRANSPARENT, "P1")
			_note("clock_out", family, at)
		else:
			word(WORDS["elite"], at + Vector3.UP * WORD_HEIGHT, WORD_TINT[family], true)


func _on_posture(enemy: Node3D, _posture: float, staggered: bool) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	var id := enemy.get_instance_id()
	var source = enemy.get("family") if enemy.get("family") != null else enemy.get("faction")
	var family := family_of(String(source)) if source != null else "ancient"
	var at := enemy.global_position + Vector3.UP * _lift(enemy)
	var brindle := String(enemy.get("kind")).begins_with("brindle")
	if _boss_of(enemy) != "":
		_boss_at = enemy.global_position
	if enemy.has_method("chunks_left"):
		var left := int(enemy.chunks_left())
		var before := int(_chunks.get(id, BossPosture.CHUNKS))
		_chunks[id] = left
		if left < before and not brindle:
			var boss := _boss_of(enemy)
			if boss != "":
				boss_phase(boss, enemy.global_position)
			else:
				fire(_moment(enemy, family, "chunk"), at)
				_note("chunk", family, at)
	if staggered and not _dazes.has(id):
		var spec: Dictionary = MOMENTS[family]["stagger"]
		var key: String = spec.keys()[0]
		var seconds := BossPosture.STAGGER_SECONDS
		var vent := follow(key, enemy, int(spec[key]), _lift(enemy), seconds)
		# No stars here: a Warden or a boss says "dazed" with its own slumped body and open ring.
		_dazes[id] = {"until": _clock + seconds, "emitters": [vent]}
		if not enemy.has_meta(BossRules.QUIET_HITS):
			word(WORDS["stagger"], at + Vector3.UP * WORD_HEIGHT, WORD_TINT[family], true)
		_note("stagger", family, at)
	elif not staggered and _dazes.has(id):
		for p in _dazes[id]["emitters"]:
			stop_follow(p)
		_dazes.erase(id)


func _enemy_pool() -> Array:
	var sp = ctx.get("spawner") if ctx != null else null
	if sp != null and is_instance_valid(sp):
		var sh = sp.get("spatial_hash")
		if sh != null and sh.size() > 0:
			return sh.all()
	return get_tree().get_nodes_in_group("enemy")


func _sample_stuns() -> void:
	var pool: Array = _enemy_pool()
	var horde := pool.size() > 24
	for node in pool:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if node is EnemyBase:
			var eb := node as EnemyBase
			if eb.is_dead() or (horde and eb.is_proxy_rendered()) or not eb.is_inside_tree() or eb.is_queued_for_deletion():
				continue
		var enemy := node as Node3D
		if not (node is EnemyBase):
			if not enemy.is_inside_tree() or enemy.is_queued_for_deletion():
				continue
			if horde and enemy.has_method("is_proxy_rendered") and enemy.is_proxy_rendered():
				continue
			if enemy.has_method("is_dead") and enemy.is_dead():
				continue
		var stun = enemy.get("stun_left")
		if stun == null or float(stun) <= 0.0:
			continue
		var id: int = enemy.get_instance_id()
		if _dazes.has(id):
			continue
		var halo := follow("daze_halo", enemy, 6, _lift(enemy) * 2.0 + DAZE_STUN_LIFT, float(stun), Color.TRANSPARENT, DAZE_SPIN)
		if halo != null:
			_dazes[id] = {"until": _clock + float(stun), "emitters": [halo]}
			_note("daze", String(enemy.get("kind")), enemy.global_position)


func _sample_statuses() -> void:
	if Density.live().value >= 0.7 or reduced_motion:
		for id in _status_emitters.keys():
			for key in (_status_emitters[id] as Dictionary):
				stop_follow(_status_emitters[id][key])
		_status_emitters.clear()
		return
	var seen := {}
	var pool: Array = _enemy_pool()
	var horde := pool.size() > 24
	for node in pool:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if node is EnemyBase:
			var eb := node as EnemyBase
			if eb.is_dead() or (horde and eb.is_proxy_rendered()) or not eb.is_inside_tree() or eb.is_queued_for_deletion():
				continue
		elif not node.has_method("diegetic_status_active"):
			continue
		var enemy := node as Node3D
		if not (node is EnemyBase):
			if horde and enemy.has_method("is_proxy_rendered") and enemy.is_proxy_rendered():
				continue
			if not enemy.is_inside_tree() or enemy.is_queued_for_deletion():
				continue
			if enemy.has_method("is_dead") and enemy.is_dead():
				continue
		var id := enemy.get_instance_id()
		seen[id] = true
		var want := {}
		var status_family := family_of(String(enemy.get("faction"))) if enemy.get("faction") != null else "fleet"
		if bool(enemy.diegetic_status_active("slag")):
			want["slag"] = ["fuse_sputter" if status_family == "ancient" else "steam_jet", 4, _lift(enemy) + 0.5, Palette.AMBER]
		if bool(enemy.diegetic_status_active("arc")):
			want["arc"] = ["arc_crawl", 5, _lift(enemy) * 0.8, Palette.COBALT]
		var held: Dictionary = _status_emitters.get(id, {})
		for key in held.keys():
			if not want.has(key):
				stop_follow(held[key])
				held.erase(key)
		for key in want:
			if held.has(key):
				continue
			var spec: Array = want[key]
			var count := _thin(int(spec[1]), "P7")
			if count <= 0:
				continue
			var tint: Color = spec[3]
			if FlashGuard.on:
				tint = Color(tint.r, tint.g, tint.b, FlashGuard.info(tint.a))
			var emitter := follow(String(spec[0]), enemy, count, float(spec[2]), INF, tint)
			if emitter != null:
				held[key] = emitter
		if held.is_empty():
			_status_emitters.erase(id)
		else:
			_status_emitters[id] = held
	for id in _status_emitters.keys():
		if not seen.has(id):
			for key in (_status_emitters[id] as Dictionary):
				stop_follow(_status_emitters[id][key])
			_status_emitters.erase(id)


func _sample_arrivals() -> void:
	var director = _director()
	if director == null or ctx.get("calm"):
		return
	var seen := {}
	for a in director.get("arrivals"):
		var at2: Vector2 = a["at"]
		var key := "%s:%.2f:%.2f" % [a["kind"], at2.x, at2.y]
		seen[key] = true
		if _arrivals.has(key):
			continue
		var kind: String = _kind_name(a["kind"])
		var family := family_of_kind(kind)
		var ground := Vector3(at2.x, 0.0, at2.y)
		if ctx.terrain != null and ctx.terrain.has_method("drop_point"):
			ground = ctx.terrain.drop_point(at2.x, at2.y, 0.0)
		var spec: Dictionary = MOMENTS[family]["arriving"]
		var id: String = spec.keys()[0]
		var anchor := Node3D.new()
		root.add_child(anchor)
		anchor.global_position = ground
		var p := follow(id, anchor, int(spec[id]), 0.2, float(a.get("left", 1.0)))
		_arrivals[key] = {"anchor": anchor, "emitter": p}
		_note("arriving", family, ground)
	for key in _arrivals.keys():
		if not seen.has(key):
			stop_follow(_arrivals[key]["emitter"])
			_arrivals[key]["anchor"].queue_free()
			_arrivals.erase(key)


func _director():
	if director_ref != null:
		return director_ref
	var presentation := get_parent()
	var game = presentation.get_parent() if presentation != null else null
	var world = game.get("world") if game != null else null
	return world.get("director") if world != null else null


static func _kind_name(kind) -> String:
	if kind is String:
		return kind
	var names = load("res://src/world/director.gd").KIND_NAMES
	return String(names[kind]) if int(kind) >= 0 and int(kind) < names.size() else "chaser"


func _on_special_tell(moment: String, enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	var special := special_of(enemy)
	if special != "":
		special_moment(special, moment, enemy)


func special_moment(special: String, moment: String, enemy: Node3D, at := Vector3.INF) -> String:
	var row: Dictionary = SPECIALS.get(special, {})
	if row.is_empty() or not row.has(moment):
		return ""
	if at == Vector3.INF:
		at = enemy.global_position if is_instance_valid(enemy) and enemy.is_inside_tree() else Vector3.ZERO
	var top := at + Vector3.UP * (_lift(enemy) if is_instance_valid(enemy) else 1.2)
	var tint: Color = row.get(moment + "_tint", WORD_TINT[row["family"]])
	var cls := "P1" if moment == "tell" or moment.begins_with("break") else "P5"
	fire(row[moment], top, tint, cls)
	if moment == "tell" and row.get("cable", false) and is_instance_valid(enemy) and enemy.has_method("cable_ends"):
		var ends: Array = enemy.cable_ends()
		if ends.size() == 2:
			_cables.append({"from": ends[0], "to": ends[1], "life": 0.5, "full": 0.5})
			fire({"brass_spark": 8}, ends[1], Color.TRANSPARENT, "P1")
	var text := String(row.get(moment + "_word", ""))
	if text != "":
		word(text, top + Vector3.UP * WORD_HEIGHT, tint if moment == "tell" else WORD_TINT[row["family"]], true)
	_note(special + "_" + moment, special, at)
	return special_sound(special, moment)


var _cables_had := false


func _draw_cables(delta: float) -> void:
	if _cables.is_empty():
		if _cables_had:
			_cable_mesh.clear_surfaces()
			_cables_had = false
		return
	_cable_mesh.clear_surfaces()
	var kept: Array = []
	for c in _cables:
		c["life"] -= delta
		if c["life"] > 0.0:
			kept.append(c)
	_cables = kept
	if _cables.is_empty():
		_cables_had = false
		return
	_cables_had = true
	_cable_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for c in _cables:
		var from: Vector3 = c["from"]
		var to: Vector3 = c["to"]
		var color := Color(Palette.SAND, clampf(c["life"] / c["full"], 0.0, 1.0))
		var span := to - from
		var jitter := minf(0.6, span.length() * 0.06)
		var previous := from
		for i in range(1, 9):
			var point := from + span * (i / 8.0)
			if i < 8:
				point += Vector3(_cable_rng.randf_range(-1, 1), _cable_rng.randf_range(-1, 1), _cable_rng.randf_range(-1, 1)) * jitter
			_cable_mesh.surface_set_color(color)
			_cable_mesh.surface_add_vertex(previous)
			_cable_mesh.surface_set_color(color)
			_cable_mesh.surface_add_vertex(point)
			previous = point
	_cable_mesh.surface_end()


static func _boss_of(enemy: Node) -> String:
	var holder = enemy.get("fleet")
	if not is_instance_valid(holder) or not (holder is Object) or holder.get_script() == null:
		return ""
	return _boss_from_script(holder.get_script())


static func _boss_from_script(script: Script) -> String:
	var path := script.resource_path.get_file() if script != null else ""
	while path == "" and script != null and script.get_base_script() != null:
		script = script.get_base_script()
		path = script.resource_path.get_file()
	match path:
		"boss.gd":
			return "brindle"
		"waking.gd":
			return "waking"
		"mind.gd":
			return "mind"
	return ""


func _active_boss() -> String:
	var boss = ctx.get("boss")
	if boss == null or not is_instance_valid(boss) or boss.get_script() == null:
		return ""
	return _boss_from_script(boss.get_script())


func _brindle_at() -> Vector3:
	var boss = ctx.get("boss")
	for piece in ["scooter", "ship"]:
		var node = boss.get(piece) if boss != null else null
		if is_instance_valid(node) and node is Node3D and node.is_inside_tree() and (piece == "ship" or node.visible):
			return node.global_position
	return _boss_at


func _on_boss_phase(phase: int, phase_name := "") -> void:
	if _active_boss() != "brindle" or phase <= 1:
		return
	var at := _brindle_at()
	if phase_name == "chase":
		fire(MOMENTS["fleet"]["chunk"], at + Vector3.UP * 2.0, Color.TRANSPARENT, "P1")
		_note("boss_eject", "brindle", at)
		return
	boss_phase("brindle", at)


func boss_phase(boss: String, at: Vector3) -> void:
	var row: Dictionary = BOSSES.get(boss, {})
	if row.is_empty():
		return
	_boss_at = at
	var lift: Vector3 = Vector3.UP * (float(row["reach"]) * 0.4)
	fire(row["phase"], at + lift, row["tint"], "P1")
	if String(row["phase_word"]) != "":
		word(String(row["phase_word"]), at + lift + Vector3.UP * (WORD_HEIGHT + 2.0), row["tint"], true, 1.1, 1.6)
	_note("boss_phase", boss, at)


func _on_boss_defeated() -> void:
	var boss := _active_boss()
	if boss == "":
		return
	var at := _brindle_at() if boss == "brindle" else _boss_at
	var stub = ctx.get("boss")
	var warden = stub.get("warden") if stub != null and boss != "brindle" else null
	if is_instance_valid(warden) and warden is Node3D and warden.is_inside_tree():
		at = warden.global_position
	boss_fall(boss, at)


func boss_fall(boss: String, at: Vector3) -> void:
	var row: Dictionary = BOSSES.get(boss, {})
	if row.is_empty():
		return
	var family: String = row["family"]
	var reach: float = row["reach"]
	for i in FALL_BLASTS:
		var angle := TAU * float(i) / FALL_BLASTS + 0.7
		var spot := at + Vector3(cos(angle) * reach * 0.5, reach * (0.3 + 0.1 * i), sin(angle) * reach * 0.5)
		_queue.append({"at": _clock + FALL_GAP * i, "effects": MOMENTS[family]["chunk"], "where": spot, "tint": row["tint"]})
	var finale := FALL_GAP * FALL_BLASTS
	_queue.append({"at": _clock + finale, "effects": row["phase"], "where": at + Vector3.UP * reach * 0.4, "tint": row["tint"]})
	if row.has("fall_word"):
		_queue.append({"at": _clock + finale + WINK_DELAY, "word": String(row["fall_word"]), "where": at + Vector3.UP * (reach + WORD_HEIGHT), "tint": row["tint"]})
	_note("boss_fall", boss, at)


func _run_queue() -> void:
	if _queue.is_empty():
		return
	var later: Array = []
	for item in _queue:
		if _clock < float(item["at"]):
			later.append(item)
			continue
		if item.has("effects"):
			fire(item["effects"], item["where"], item["tint"], "P1")
		if item.has("word"):
			word(item["word"], item["where"], item["tint"], true, 1.6, 1.8)
	_queue = later


var _sample_phase := 0
var _mfx_horde_accum := 0.0
var _mfx_last_pframe := 0
var _fx_sweep_step := 0


func _process(delta: float) -> void:
	if root == null:
		return
	_clock += delta
	var horde_on: bool = is_instance_valid(root) and bool(root.get_meta("horde_active", false))
	var step_delta := delta
	if horde_on:
		_mfx_horde_accum += delta
		var pframe := Engine.get_physics_frames()
		var phys_ticks := pframe - _mfx_last_pframe
		var ran_phys := phys_ticks != 0
		_mfx_last_pframe = pframe
		if _mfx_horde_accum < ((0.140 if phys_ticks >= 2 else 0.088) if ran_phys else 0.032):
			return
		step_delta = _mfx_horde_accum
		_mfx_horde_accum = 0.0
	else:
		_mfx_horde_accum = 0.0
	reduced_motion = EnemyMotion.motion_scale <= 0.0
	_sample -= step_delta
	if _sample <= 0.0:
		_sample = SAMPLE_SECONDS * 0.5
		_sample_phase = (_sample_phase + 1) & 1
		if _sample_phase == 0:
			_sample_stuns()
		else:
			_sample_statuses()
			_sample_arrivals()
	var kept: Array = []
	for f in _follows:
		var node = f["node"]
		var p: GPUParticles3D = f["emitter"]
		if not is_instance_valid(p):
			_busy.erase(p)
			continue
		if not is_instance_valid(node) or not node.is_inside_tree() or _clock >= float(f["until"]):
			p.emitting = false
			p.visible = false
			_busy.erase(p)
			continue
		var spin := 0.0 if reduced_motion else float(f["spin"]) * _clock
		p.global_transform = Transform3D(Basis(Vector3.UP, spin), node.global_position + Vector3.UP * float(f["lift"]))
		kept.append(f)
	_follows = kept
	_fx_sweep_step = (_fx_sweep_step + 1) & 3
	if _fx_sweep_step == 0:
		for id in _fx:
			for p: GPUParticles3D in _fx[id]:
				if p.visible and not p.emitting and not _busy.has(p):
					p.visible = false
	for id in _windups.keys():
		var w: Dictionary = _windups[id]
		if not is_instance_valid(w["enemy"]) or not is_instance_valid(w["emitter"]):
			_windups.erase(id)
			continue
		var facts: Dictionary = w["enemy"].attack_facts() if w["enemy"].has_method("attack_facts") else {}
		var progress := clampf(float(facts.get("progress", 0.0)), 0.0, 1.0)
		var p: GPUParticles3D = w["emitter"]
		p.amount_ratio = clampf(float(w["full"]) * lerpf(0.3, 1.0, progress) / float(p.amount), 0.0, 1.0)
	for id in _dazes.keys():
		if _clock >= float(_dazes[id]["until"]):
			_dazes.erase(id)
	_run_queue()
	for slot in _words:
		if slot["t"] >= slot["life"]:
			if slot["node"].visible:
				slot["node"].visible = false
			continue
		slot["t"] += step_delta
		_draw_word(slot)
	_draw_cables(step_delta)


func alive_follows() -> int:
	return _follows.size()


func _cable_arc_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(1.12, 1.09, 1.0)
	return mat
