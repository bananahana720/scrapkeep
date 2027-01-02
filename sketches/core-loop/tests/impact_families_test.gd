extends SceneTree

const PictureLayers := preload("res://src/core/picture_layers.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Intent := preload("res://src/movement/intent.gd")
const Posture := preload("res://src/combat/boss_posture.gd")
const Impact := preload("res://src/combat/impact_look.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const Clips := preload("res://src/presentation/enemy_clips.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Glyph := preload("res://assets/shaders/fx_glyph.gdshader")
const Palette := preload("res://src/core/palette.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const Juice := preload("res://src/presentation/juice.gd")
const ImpactSpray := preload("res://src/presentation/impact_spray.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Combat := preload("res://src/combat/combat.gd")
const Density := preload("res://src/presentation/density.gd")

# How fast a ram throws a beaten machine here, and how far its parts may be from it when they come off.
const RAMMED_MPS := 14.0
const NEAR_M := 8.0

# PLANT --plant-no-housing -> [the Warden sheds the housing the player sees on a posture break]
# PLANT --plant-no-tools -> [struck: the falling roof keeps its warning while the crew sheds its jack]

class WeakPoint:
	extends Node3D
	var status := ""

	func weak_points() -> Array:
		return [{"id": "lens", "at": global_position + Vector3.UP * 2.0}]

	func diegetic_status_active(id: String) -> bool:
		return id == status

var _t := T.new("impact_families_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_read()
	_wrecks()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for i in 3:
		await physics_frame
	var active := Motion.headless_idle
	var seated := Clips.headless
	var before := Engine.physics_ticks_per_second
	Motion.headless_idle = true
	Clips.headless = true
	_own_paint("chaser", WornPaint.PAINTS[0])
	_own_paint("prop_crew", Color("c27a29"))
	_own_paint("netcaster", Palette.RUST)
	_bolt("frost")
	_bolt("heat")
	_called()
	await _elite()
	_nested()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _contact(hz)
		await _breakup(hz)
	Engine.physics_ticks_per_second = before
	await _warden_break()
	await _falling_roof(false)
	await _falling_roof(true)
	_trail_contact()
	Motion.headless_idle = active
	Clips.headless = seated
	quit(_t.verdict())


func _read() -> void:
	var target := WeakPoint.new()
	root.add_child(target)
	target.position = Vector3(3.0, 1.5, 0.0)
	var hit := {"kind": "cannon", "force": 30.0, "impact": "", "result": {"part": "", "full": true, "dealt": 30.0, "punch": 30.0}}
	var forms := {}
	var voices := {}
	for family in Impact.FINISH:
		var record: Dictionary = Impact.FINISH[family]
		forms[record.form] = true
		voices[record.sound] = true
	_t.check("families differ in outline and sound", forms.size() == Impact.FINISH.size() and voices.size() == forms.size())
	for kind: String in ["spark", "arc", "hoar", "frost", "heat", "slag", "slam", "stomp"]:
		hit.kind = kind
		var look := Impact.strike(target, hit, null, 10.0, false)
		var expected := "arc" if kind in ["spark", "arc"] else ("frost" if kind in ["hoar", "frost"] else ("heat" if kind in ["heat", "slag"] else "slam"))
		_t.check(kind + " resolves a distinct impact", look.finish == Impact.FINISH[expected] and look.through)
		if expected == "slam":
			var weight := EventKinds.weigh("enemy_struck", {"kind": kind, "damage": 30.0, "crit": false, "strength": 1.0})
			_t.eq("camera, sound and spray use one heavy record for " + kind, look.weight, weight)
	hit.kind = "cannon"
	target.status = "slag"
	_t.eq("a hot target sheds slag", Impact.strike(target, hit, null, 10.0, false).finish, Impact.FINISH.heat)
	hit.element = "frost"
	_t.eq("a direct freezing bolt outranks heat", Impact.strike(target, hit, null, 10.0, true).finish, Impact.FINISH.frost)
	target.status = ""
	hit.element = ""
	hit.result.part = "lens"
	var weak := Impact.strike(target, hit, null, 10.0, false)
	_t.check("a weak-point fracture sits on the open lens", weak.split and weak.finish == Impact.FINISH["break"]
		and weak.at == target.weak_points()[0].at)
	hit.contact = Vector3(0.5, 2.4, -1.2)
	_t.eq("a projectile supplies its exact surface point", Impact.strike(target, hit, null, 10.0, false).at, hit.contact)
	hit.result.absorbed = true
	var blocked := Impact.strike(target, hit, null, 10.0, true)
	_t.check("an absorbed hit cannot claim a fracture", not blocked.crit and not blocked.through
		and blocked.finish == Impact.FINISH.kinetic and blocked.beat.hold == 0.0)
	_t.check("the heavy contact covers more of the seam for longer than a stagger",
		weak.beat.hold > 0.0 and weak.beat.hold < Impact.CONTACT.heavy.hold
		and weak.beat.width < Impact.CONTACT.heavy.width and weak.beat.band < Impact.CONTACT.heavy.band)
	target.free()


func _wrecks() -> void:
	var normal := Impact.death("chaser", false)
	var elite := Impact.death("chaser", true)
	var boss := Impact.death("warden", false)
	var contact := {"weight": {}}
	var repeat := Impact.death("chaser", false, contact)
	_t.check("matching wrecks share one immutable record without sharing the strike",
		normal.is_read_only() and is_same(normal, repeat) and is_same(contact.wreck, repeat) and not normal.has("wreck"))
	_t.check("elite and boss wrecks retain their stronger reports",
		elite.fx_scale > normal.fx_scale and boss.fx_scale > elite.fx_scale
		and elite == EventKinds.weigh("enemy_killed", {"kind": "chaser", "elite": true}))
	Impact.reset_for_tests()
	var fresh := Impact.death("chaser", false)
	_t.check("a fresh run rebuilds the same record", not is_same(fresh, normal) and fresh == normal)


func _spawn(kind := "chaser"):
	var at: Vector3 = _game.ctx.terrain.drop_point(-100, -90, 1.6)
	var target = _game.combat.spawn_enemy(kind, at)
	target.hp = 200.0
	return target


func _bolt(element: String) -> void:
	var juice = _game.presentation.juice
	var spray := juice.vfx.root.get_node("ImpactSpray") as Node3D
	spray.clear()
	var sound: String = Impact.FINISH[element].sound
	var was_ready: bool = juice.audio.sound_ready
	juice.audio.sound_ready = true
	juice.audio.clear_sound_gap(sound)
	var mark: int = juice.audio.cue_log_total
	var target = _spawn()
	target.position.y += 12.0
	var from: Vector3 = target.global_position + Vector3.BACK * 4.0 + Vector3.UP * 0.35
	var bolts = _game.combat.bolts
	var points := []
	var receive: Callable = bolts.on_hit
	bolts.clear()
	bolts.on_hit = func(bolt: Dictionary, body: Node3D, point: Vector3, part: String):
		points.append(point)
		receive.call(bolt, body, point, part)
	bolts.fire({"origin": from, "dir": Vector3.FORWARD, "speed": 60.0, "max_dist": 8.0, "damage": 10.0,
		"kind": "runner", "weapon_id": "rapid_laser", "radius": 0.25, "knock": 0.0,
		"chain_jumps": 0, "chain_range": 0.0, "chain_falloff": 1.0, "color": Color.WHITE,
		"wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0, "pierce": 0, "source": "weapon",
		"bits": ShotBits.bit("heat") if element == "heat" else 0, "hoar": element == "frost"})
	for tick in 16:
		bolts.step(1.0 / 90.0, _game.get_world_3d().direct_space_state, [target])
		if not points.is_empty():
			break
	bolts.on_hit = receive
	bolts.clear()
	juice.flush()
	var views := spray.get_children().filter(func(c): return c.visible)
	var accents: Array = juice.audio.cues_since(mark).filter(func(c): return c[1] == sound and c[2] == "now")
	# The bolt meets a point inside the machine; what one sees of the hit stands on the plate in front of it.
	var plate: Vector3 = target.armour_at(points[0], Vector3.FORWARD) if not points.is_empty() else Vector3.INF
	_t.check(element + " cuts at the plate the bolt met and sounds in the same flush",
		points.size() == 1 and views.size() == 1 and views[0].global_position.is_equal_approx(plate)
		and views[0].get_instance_shader_parameter("form") == Impact.FINISH[element].form and accents.size() == 1,
		"contacts %s, plate %s, sprays %d, accents %s" % [points, plate, views.size(), accents])
	juice.audio.sound_ready = was_ready
	target.free()


# What the ball tears off a machine has the paint of that machine, not of the pilot.
func _own_paint(kind: String, like: Color) -> void:
	var juice: Juice = _game.presentation.juice
	var stage: Node = juice.vfx.root
	var spray: ImpactSpray = stage.get_node("ImpactSpray")
	spray.clear()
	var target: Enemy = _spawn(kind)
	var combat: Combat = _game.combat
	combat.strike(target, "ram", 60.0)
	juice.flush()
	var paint := Color.BLACK
	for slot: GeometryInstance3D in spray.get_children():
		if slot.visible:
			paint = slot.get_instance_shader_parameter("paint")
	@warning_ignore("return_value_discarded")
	_t.check("%s sheds its own paint" % kind, absf(paint.h - like.h) < 0.04 and paint.s > 0.3, "%s, like %s" % [paint, like])
	target.free()
	spray.clear()


func _called() -> void:
	var spray: Node3D = _game.presentation.juice.vfx.root.get_node("ImpactSpray")
	var at: Vector3 = _game.player.shown_position() + Vector3.FORWARD * 5.0
	spray.clear()
	_game.events.world_fact.emit("call_missed", at)
	_t.check("a missed call never claims the fracture", spray.get_children().all(func(c): return not c.visible))
	_game.events.world_fact.emit("call_met", at)
	_t.check("a met call fractures exactly at the stamp", spray.get_children().any(func(c):
		return c.visible and c.global_position.is_equal_approx(at) and c.get_instance_shader_parameter("form") == Impact.Form.BREAK))
	spray.clear()


func _elite() -> void:
	var at: Vector3 = _game.ctx.terrain.drop_point(-103, -90, 1.6)
	var brute = _game.combat.spawn_enemy("plated_brute", at, "rail")
	brute.apply_elite_affix("rail")
	var hp: float = brute.hp
	var parent: Node = brute.get_parent()
	_game.combat.strike(brute, "arc", 150.0, "", "weapon")
	_t.check("the first strike peels armour without a kill burst", brute.plates == 0 and brute.hp == hp and not parent.has_node("DeathScatter"))
	var juice = _game.presentation.juice
	juice.flush()
	var spray: Node3D = juice.vfx.root.get_node("ImpactSpray")
	spray.clear()
	var weights := []
	var shots := []
	_game.events.enemy_struck.connect(func(target, _kind, _force): shots.append(Impact.current(target)), CONNECT_ONE_SHOT)
	_game.events.enemy_killed.connect(func(_kind, _at, _value): weights.append(_game.run.kill_tags.get("wreck", {})), CONNECT_ONE_SHOT)
	var ordinary := EventKinds.weigh("enemy_killed", {"kind": "plated_brute"})
	var elite := EventKinds.weigh("enemy_killed", {"kind": "plated_brute", "elite": true})
	var was_ready: bool = juice.audio.sound_ready
	juice.audio.sound_ready = true
	juice.audio.clear_sound_gap(elite.body)
	var mark: int = juice.audio.cue_log_total
	var contact: Vector3 = brute.global_position + Vector3.LEFT * brute.radius
	_game.combat.strike(brute, "arc", hp + 500.0, "", "weapon", "", 0.2, contact)
	juice.flush()
	var views := spray.get_children().filter(func(c): return c.visible)
	_t.check("one spray carries the lethal upgrade", views.size() == 1
		and not views[0].get_instance_shader_parameter("brief") and views[0].global_position.is_equal_approx(contact))
	_t.check("the kill stamp lands at the fatal contact", juice.vfx.kill_mark.get_children().any(func(c):
		return c.visible and c.global_position.is_equal_approx(contact)))
	var accents: Array = juice.audio.cues_since(mark).filter(func(cue): return cue[1] == elite.body)
	_t.check("a lethal elite strike shares its deeper voice and weight with the reward", shots.size() == 1
		and weights.size() == 1 and is_same(weights[0], shots[0].weight) and weights[0] == elite
		and elite.fx_scale > ordinary.fx_scale and elite.shake > ordinary.shake and elite.stop_ms > ordinary.stop_ms
		and elite.body != ordinary.body and accents.size() == 1 and _game.run.kill_tags.is_empty(), str(accents))
	juice.audio.sound_ready = was_ready
	# It stands for a moment before it falls apart, and the armour that came off with the first strike lies there too.
	var wreck: Node
	var heaps := []
	for _tick in 30:
		heaps = parent.find_children("LooseParts*", "", false, false) + parent.find_children("DeathScatter*", "", false, false)
		for heap in heaps:
			if heap.find_child("AffixCrown", true, false) != null:
				wreck = heap
		if wreck != null:
			break
		await physics_frame
	var pop := wreck.find_child("ShellBurst", true, false) as MeshInstance3D if wreck != null else null
	_t.check("the fatal blow sheds the elite crest with an electrical burst", pop != null
		and pop.get_instance_shader_parameter("form") == Impact.Form.SPARK,
		"heaps %s, burst %s" % [heaps.map(func(heap): return heap.get_children().map(func(part): return part.name)), pop])
	for heap in heaps:
		heap.free()


func _nested() -> void:
	var target = _spawn()
	var seen := []
	var point: Vector3 = target.global_position + Vector3.RIGHT
	var listen := func(enemy, kind: String, _force: float):
		if enemy != target:
			return
		seen.append(enemy.impact_look())
		if kind == "cannon":
			_game.combat.strike(enemy, "arc", 7.0, "", "weapon")
			seen.append(enemy.impact_look())
	_game.ctx.events.enemy_struck.connect(listen)
	_game.combat.strike(target, "cannon", 8.0, "", "weapon", "", 0.2, point, "frost")
	_game.ctx.events.enemy_struck.disconnect(listen)
	_t.check("a nested strike restores the outer contact, then clears it", seen.size() == 3
		and seen[0].at == point and seen[0].finish == Impact.FINISH.frost and seen[1].finish == Impact.FINISH.arc
		and is_same(seen[0], seen[2]) and target.impact_look().is_empty())
	target.free()


func _contact(hz: int) -> void:
	var target = _spawn()
	await physics_frame
	await physics_frame
	var driver = target.seated_clips()
	var pivot: Node3D = target.reaction_pivot
	var start := pivot.global_position
	var origin: Vector3 = target.global_position
	var seam := origin + Vector3.FORWARD * 0.7
	var vfx = _game.presentation.juice.vfx
	var holder: Node = _game
	var horde: bool = holder.get_meta("horde_active", false)
	var paced: bool = holder.get_meta("crowd_paced", false)
	var governor := Density.live()
	var level := governor.value
	var forced := governor.hold
	governor.force(1.0)
	holder.set_meta("horde_active", true)
	holder.set_meta("crowd_paced", true)
	vfx.hit_light.clear()
	_game.combat.strike(target, "ram", 30.0, "", "weapon", "", 0.2, seam)
	holder.set_meta("horde_active", horde)
	holder.set_meta("crowd_paced", paced)
	governor.force(level)
	governor.hold = forced
	var weld: MeshInstance3D
	for node in vfx.root.get_children():
		if not node is MeshInstance3D or not node.visible or not node.global_position.is_equal_approx(seam):
			continue
		var ink := node.material_override as ShaderMaterial
		if ink != null and ink.shader == Glyph and ink.get_shader_parameter("mode") == 3:
			weld = node
	var dt := 1.0 / hz
	var held := true
	var ringed: bool = vfx.hit_light.live()
	for tick in ceili(0.15 * hz):
		var age := tick * dt
		# Advance the body underneath the seated art just as a knockback would.
		var at := origin + Vector3.RIGHT * (age * 20.0)
		target.global_position = at
		driver._physics_process(dt)
		if age >= 0.02 and age <= 0.067:
			held = held and target.global_position.is_equal_approx(at) and pivot.global_position.is_equal_approx(start)
		vfx._process(dt)
		vfx.hit_light.step(dt)
	_t.check("only the art holds against moving knockback at %d Hz" % hz, held
		and pivot.global_position.is_equal_approx(target.global_position) and target.global_position.x > origin.x + 2.5)
	for tick in ceili(0.16 * hz):
		vfx.hit_light.step(dt)
	_t.check("one horde contact wears the ring and no spark at the seam, gone in 0.3 s at %d Hz" % hz,
		ringed and weld == null and not vfx.hit_light.live())
	target.free()


func _breakup(hz: int) -> void:
	var target = _spawn()
	await physics_frame
	await physics_frame
	var parent: Node = target.get_parent()
	# A crew machine breaks into its own parts.
	var own: bool = target.machine != null
	var kills: int = _game.run.kills
	var velocity: Vector3 = _game.player.state.velocity
	var at: Vector3 = target.global_position + Vector3.FORWARD
	_game.combat.strike(target, "cannon", 900.0, "", "weapon", "", 0.2, at, "frost")
	var clip := parent.get_node_or_null("DeathClip")
	_t.check("credit lands on the kill tick without changing the ball at %d Hz" % hz, clip != null
		and _game.run.kills == kills + 1 and _game.player.state.velocity == velocity and target.impact_look().is_empty(),
		"clip %s, kills %d, dv %s" % [clip, _game.run.kills - kills, _game.player.state.velocity - velocity])
	var ticks := 0
	var wreck: Node
	while ticks < ceili(0.20 * hz):
		await physics_frame
		ticks += 1
		wreck = parent.get_node_or_null("LooseParts" if own else "DeathScatter")
		if wreck != null:
			break
	var burst := wreck.get_child(0).get_node_or_null("ShellBurst") as MeshInstance3D if wreck != null else null
	_t.check("the delayed casing retains the killing element at %d Hz" % hz, burst != null
		and burst.get_instance_shader_parameter("form") == Impact.Form.ICE
		and burst.visible and not burst.get_instance_shader_parameter("dust")
		and burst.get_instance_shader_parameter("phase") < 0.12
		and absf(float(ticks) / hz - Motion.split_time("chaser")) <= 2.1 / hz, "%d ticks" % ticks)
	if wreck != null:
		wreck.free()
	await physics_frame



func _warden_break() -> void:
	var at: Vector3 = _game.ctx.terrain.drop_point(-92, -90, 1.6)
	var body = _game.combat.spawn_enemy("warden", at)
	await physics_frame
	await physics_frame
	body.set_physics_process(false)
	var collar := body.find_child("WardenCollar", true, false) as MeshInstance3D
	var kit := body.find_child("WardenKit", true, false) as Node3D
	# The plain collar hides under his finished body. What comes off is what the player sees.
	var housing := body.find_child("Housing", true, false) as MeshInstance3D
	var model := housing.mesh
	if T.plant_active("--plant-no-housing"):
		PictureLayers.put(housing, 0)
	var parent: Node = body.get_parent()
	for i in Posture.CHUNKS:
		await physics_frame
		body.apply_posture_hit({"gain": Posture.FULL})
		await physics_frame
		_game.player.smash_landing = body
		_game.combat.strike(body, "slam", 2000.0, "", "special", "slam")
		_game.player.smash_landing = null
		if body.is_dead():
			break
	await physics_frame
	await physics_frame
	var holder := parent.get_node_or_null("DeathClip")
	_t.check("the collar and equipment stay with the death clip after the Warden body leaves",
		not is_instance_valid(body) and is_instance_valid(collar) and is_instance_valid(kit) and holder != null
		and holder.is_ancestor_of(collar) and holder.is_ancestor_of(kit))
	var wreck: Node
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		wreck = parent.get_node_or_null("DeathScatter")
		if wreck != null:
			break
	_t.check("the Warden sheds the housing the player sees on a posture break",
		wreck != null and wreck.get_children().any(func(part): return part.mesh == model))
	if wreck != null:
		wreck.free()


# A crew whose roof is coming down, struck where it stands and rammed away by the ball.
func _falling_roof(rammed: bool) -> void:
	var how := "rammed" if rammed else "struck"
	var at: Vector3 = _game.ctx.terrain.drop_point(-85, -90, 1.6)
	var crew = _game.combat.spawn_enemy("prop_crew", at)
	await physics_frame
	await physics_frame
	var parent: Node = crew.get_parent()
	var stood: Vector3 = crew.global_position
	if T.plant_active("--plant-no-tools"):
		crew.machine.take_off("Part_Jack").free()
	_game.combat.strike(crew, "slam", 1500.0, "", "special", "slam")
	if rammed:
		_game.combat.bowl_hulk(crew, Vector3.FORWARD, RAMMED_MPS)
	var fall = crew.last_fall
	var wreck: Node
	for i in ceili(0.25 * Engine.physics_ticks_per_second):
		await physics_frame
		wreck = parent.get_node_or_null("LooseParts")
		if wreck != null:
			break
	var jack := wreck.find_child("Part_Jack", true, false) as MeshInstance3D if wreck != null else null
	var pop := wreck.get_child(0).get_node_or_null("ShellBurst") as MeshInstance3D if wreck != null else null
	_t.check("%s: the falling roof keeps its warning while the crew sheds its jack" % how, is_instance_valid(fall)
		and fall.committed() and is_instance_valid(crew) and crew.is_dead() and not crew.visible
		and pop != null and jack != null and wreck.ground.is_valid()
		and pop.get_instance_shader_parameter("form") == Impact.Form.SLAM)
	var off := jack.global_position.distance_to(stood) if jack != null else INF
	_t.check("%s: the jack comes off where the crew stood" % how, off < NEAR_M, "%.1f m away" % off)
	if wreck != null:
		wreck.free()


func _trail_contact() -> void:
	var trail = _game.combat.wear_trail
	var player = _game.player
	var setting: String = _game.ctx.tuning.option("world_one_builds")
	_game.ctx.tuning.set_option("world_one_builds", "on")
	player.tree.reset("runner_gunner")
	player.tree.world_one = true
	player.tree.max_depth = 2
	for id in ["r_fan_hammer", "r_run_gun"]:
		player.tree.open_checkpoint()
		player.tree.pick(id)
	var juice = _game.presentation.juice
	var spray := juice.vfx.root.get_node("ImpactSpray") as Node3D
	spray.clear()
	var sound: String = Impact.FINISH.arc.sound
	var was_ready: bool = juice.audio.sound_ready
	juice.audio.sound_ready = true
	juice.audio.clear_sound_gap(sound)
	var mark: int = juice.audio.cue_log_total
	var target = _spawn()
	var hp: float = target.hp
	var edge: Vector3 = target.global_position + Vector3.RIGHT * target.radius
	var strikes := []
	var on_struck := func(_enemy, _kind, _force): strikes.append(true)
	_game.ctx.events.enemy_struck.connect(on_struck)
	# Even overlapping live patches can only damage the same foot once.
	for i in 2:
		trail.patches.append({"age": 0.0, "pulse": 0.0, "at": edge + Vector3.RIGHT * (0.35 + 0.1 * i)})
	trail.step(1.0 / 90.0, [target])
	_game.ctx.events.enemy_struck.disconnect(on_struck)
	var views := spray.get_children().filter(func(c): return c.visible)
	var accents: Array = juice.audio.cues_since(mark).filter(func(c): return c[1] == sound and c[2] == "now")
	_t.check("a wear spark lands once without raising a weapon strike", is_equal_approx(hp - target.hp, trail.DAMAGE)
		and strikes.is_empty() and accents.size() == 1 and views.size() == 1 and views[0].global_position.is_equal_approx(edge)
		and views[0].get_instance_shader_parameter("form") == Impact.Form.SPARK,
		"damage %s, strikes %s, accents %s, sprays %d" % [hp - target.hp, strikes, accents, views.size()])
	var blocked = _spawn()
	spray.clear()
	var deal: Callable = trail.deal
	trail.deal = func(_enemy, _amount): return 0.0
	trail.step(1.0 / 90.0, [blocked])
	trail.deal = deal
	_t.check("a patch that removes no health never adds a hit burst", trail.hits >= 2
		and spray.get_children().all(func(c): return not c.visible))
	blocked.free()
	juice.audio.sound_ready = was_ready
	_game.ctx.tuning.set_option("world_one_builds", setting)
	target.free()
