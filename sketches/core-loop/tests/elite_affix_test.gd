# smoke: solo timeout=360s
extends SceneTree

# PLANT --plant-blow-up-walls -> [probe up a wall outside tele.contains]
# PLANT --plant-small-mark -> [stamp: a crown stands on its crest, large enough for 25 m]
# PLANT --plant-short-post -> [arc_fence: the crown's post stands on its crest]
# PLANT --plant-own-feet -> [cave_tremor of a hooker from 12 m lies on the ball]
# PLANT --plant-red-crest -> [stamp: neither its crest nor its ring wears the red of a warning]

const T := preload("res://tests/support/t.gd")
const Affixes := preload("res://src/combat/elite_affixes.gd")
const Director := preload("res://src/world/director.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const Roster := preload("res://src/combat/roster.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const Intent := preload("res://src/movement/intent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Brute := preload("res://src/combat/plated_brute.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Lit := preload("res://tests/support/lit.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const SPAWNS := 50
const TICK := 1.0 / 90.0
const EDGE_STEP := 0.05
# Hits on a standing ball are booked one after another, so the third machine
# of a trio strikes about three seconds after it arrives.
const TRIO_WAIT := 360
# A player needs a third of a second to see a mark. From its brakes a ball then rolls 0.14, 0.55, 1.16, 1.94, 2.84 and
# 3.85 m in each further tenth of a second (measured in the first park; from a free standstill it is much faster).
const SEEN_S := 0.35
const BRAKED_M := [0.0, 0.14, 0.55, 1.16, 1.94, 2.84, 3.85, 4.93]
const EXPECTED_GEOMETRY := {
	"stamp": {"shape": Telegraph.Shape.RING, "radius": 2.8, "lean": 0.5, "reach": 2.2},
	"rail": {"shape": Telegraph.Shape.LANE, "length": 14.0, "width": 2.4, "reach": 2.2},
	"rearblast": {"shape": Telegraph.Shape.RING, "radius": 4.0, "offset": 5.0, "reach": 2.2},
}
# Independent oracle for the stat changed by each affix.
const EXPECTED := {
	"stamp": ["walk_speed", [3.8, 4.4, 5.0], 5.0, "target_stamp", "Target-stamp Fast Plated Brute"],
	"rail": ["rest_seconds", [2.4, 2.1, 1.8], 2.4, "rail_strike", "Rail-strike Quick-rest Plated Brute"],
	"rearblast": ["slam_shove", [11.0, 13.0, 15.0], 15.0, "rear_blast", "Rear-blast Heavy-shove Plated Brute"],
}
var t := T.new("elite_affix_test")
var game
var ball_at := Vector3.ZERO
# A blow on the floor reaches this high up a wall and no higher; a wall is ground steeper than this from level.
const WALL_CLIMB_M := 2.0
const WALL_STEEP_DEG := 40.0
var _walled_probes := 0
var _hit_probes := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_records()
	_no_red_at_rest()
	_schedules()
	await _boot()
	_stats()
	await _rear_above()
	await _biome_affix_runtime()
	_one_name()
	await _non_brute_attacks()
	await _reaches_from_afar()
	if not OS.get_cmdline_user_args().has("--records-only"):
		for id in EXPECTED:
			for world in range(1, 4):
				await _solo(id, world)
		_both_kinds()
	game.free()
	quit(t.verdict())

# Without probes of both kinds the wall rule was never put to the test.
func _both_kinds() -> void:
	t.check("some inside probes stand up a wall", _walled_probes > 0, str(_walled_probes))
	t.check("some inside probes are hit", _hit_probes > 0, str(_hit_probes))

func _records() -> void:
	t.eq("all three original brute attacks", Affixes.IDS, EXPECTED.keys())
	t.eq("twelve pieces of elite equipment", Affixes.ROWS.size(), 12)
	t.check("tier-0 row unchanged", not RunTier.row(0).has("elite_stats"))
	t.eq("hard flat elite stat row", RunTier.row(1).get("elite_stats"), {"plating": 30.0})
	var tags := []
	var behaviours := []
	for id in EXPECTED:
		var row: Dictionary = Affixes.row(id)
		var want: Array = EXPECTED[id]
		t.eq("one-behaviour-one-stat " + id, row.stats.keys(), [want[0]])
		t.eq("behaviour " + id, row.behaviour, want[3])
		t.eq("stat id " + id, row.stat, want[0])
		t.eq("three published values " + id, row.stats[want[0]], want[1])
		t.eq("cap " + id, row.cap, want[2])
		var values: Array = row.stats[want[0]]
		t.check("monotone below cap " + id, values.size() == 3 and values.max() <= row.cap and
			((values[0] < values[1] and values[1] < values[2]) or (values[0] > values[1] and values[1] > values[2])))
		t.check("0.4 s lead " + id, float(row.warn_seconds) >= 0.4)
		t.eq("name lists behaviour and stat " + id, row.name, want[4])
		t.eq("registered tag " + id, Roster.AFFIX_TAGS.get(row.behaviour), row.mechanic_tag)
		t.check("baked tell recipe " + id, SfxBank.has_recipe(row.mechanic_tag))
		t.check("unique added behaviour " + id, not row.behaviour in behaviours and not Roster.mechanic_owners().has(row.behaviour))
		t.check("unique mechanic tag " + id, not row.mechanic_tag in tags and Roster.ROWS.values().all(
			func(r: Dictionary): return r.get("tag", "") != row.mechanic_tag))
		tags.append(row.mechanic_tag)
		behaviours.append(row.behaviour)
		print("AFFIX %s %s" % [id, JSON.stringify(row)])

# Red says that something can hurt right now, and an elite wears its crest and its ring all the time.
func _no_red_at_rest() -> void:
	var fallback := Affixes.cue_color("unknown_affix")
	t.check("unknown affix cue colour is not the red of a warning",
		not fallback.is_equal_approx(Palette.HAZARD) and Threat.stance(fallback) != Threat.STANCE_HOSTILE, str(fallback))
	for id: String in Affixes.ROWS:
		var body := Node3D.new()
		root.add_child(body)
		var rig := Affixes.attach_affix_rig(body, id)
		var crown := rig.get_node("AffixCrown") as MeshInstance3D
		var ring := (rig.get_node("AffixAura") as MeshInstance3D).material_override as StandardMaterial3D
		if id == "stamp" and T.plant_active("--plant-red-crest"):
			ring.emission = Palette.HAZARD
		var worn: Array[Color] = [Affixes.cue_color(id), Color(ring.albedo_color, 1.0), ring.emission]
		var surfaces := crown.mesh.get_surface_count()
		t.check("%s: crest has at least one surface" % id, surfaces > 0, str(surfaces))
		for s in surfaces:
			var mat := crown.get_surface_override_material(s)
			if mat == null:
				mat = crown.material_override
			if mat == null:
				mat = crown.mesh.surface_get_material(s)
			if mat is ShaderMaterial:
				var shader_mat := mat as ShaderMaterial
				if id == "stamp" and s == 0 and T.plant_active("--plant-red-crest"):
					shader_mat = shader_mat.duplicate() as ShaderMaterial
					shader_mat.set_shader_parameter("tint_color", Palette.HAZARD)
				var tint: Variant = shader_mat.get_shader_parameter("tint_color")
				if tint is Color:
					worn.append(tint as Color)
			elif mat is StandardMaterial3D:
				var std_mat := mat as StandardMaterial3D
				worn.append(std_mat.albedo_color)
				worn.append(std_mat.emission)
		_marked_from_afar(id, crown, ring)
		t.check("%s: neither its crest nor its ring wears the red of a warning" % id,
			worn.all(func(tone: Color) -> bool: return not tone.is_equal_approx(Palette.HAZARD) and Threat.stance(tone) != Threat.STANCE_HOSTILE), str(worn))
		body.free()

# At 25 m in a picture 1080 high and a view 75 degrees high a metre is 28 px: the crown is at least 40 px each way, more
# than the icon of a goal. It is the same for every affix, and its blue is not the colour of another meaning.
func _marked_from_afar(id: String, crown: MeshInstance3D, ring: StandardMaterial3D) -> void:
	var mark := crown.get_node("EliteMark") as MeshInstance3D
	var box := crown.transform * mark.transform * mark.mesh.get_aabb()
	if id == "stamp" and T.plant_active("--plant-small-mark"):
		box.size *= 0.5
	var crest := crown.transform * crown.mesh.get_aabb()
	var px_per_m := 1080.0 / (2.0 * 25.0 * tan(deg_to_rad(75.0) * 0.5))
	var above := box.end.y - crest.end.y
	t.check("%s: a crown stands on its crest, large enough for 25 m" % id, minf(minf(box.size.x, box.size.z), above) * px_per_m >= 40.0,
		"%.0f x %.0f px, %.2f m over the crest" % [minf(box.size.x, box.size.z) * px_per_m, above * px_per_m, above])
	# Straight down beside the post's middle: the post ends inside something of the crest, not in the air.
	var foot := (mark.transform * mark.mesh.get_aabb()).position.y + (0.45 if id == "arc_fence" and T.plant_active("--plant-short-post") else 0.0)
	var faces := (crown.mesh as ArrayMesh).get_faces()
	var held := INF
	for at in [Vector2(0.06, 0.0), Vector2(-0.06, 0.0), Vector2(0.0, 0.06), Vector2(0.0, -0.06)]:
		var top := -INF
		for i in range(0, faces.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(Vector3(at.x, 9.0, at.y), Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
			if hit != null:
				top = maxf(top, hit.y)
		held = minf(held, top)
	t.check("%s: the crown's post stands on its crest" % id, foot <= held + 0.001, "foot %.2f m, crest %.2f m" % [foot, held])
	var paint := (mark.mesh.surface_get_material(1) as ShaderMaterial).get_shader_parameter("tint_color") as Color
	t.check("%s: crown and ring are the same blue" % id, paint.is_equal_approx(Palette.COBALT) and Color(ring.albedo_color, 1.0).is_equal_approx(Palette.COBALT))
	t.check("%s: its crown is built like its crest, for the shaders" % id,
		mark.mesh.surface_get_format(1) == (crown.mesh as ArrayMesh).surface_get_format(0), "%d, %d" % [mark.mesh.surface_get_format(1), (crown.mesh as ArrayMesh).surface_get_format(0)])


func _schedules() -> void:
	for mode in ["interval", "credit"]:
		for tier_value in [0, 1]:
			_pack_affixes(mode, tier_value)
			var d := Director.new(71)
			d.mode = mode
			d.set_run_tier_reader(func(): return tier_value)
			d.authored = [{"id": "ordinary", "kinds": ["plated_brute", "winch_drone"]}]
			d.elite = {"id": "elite", "kinds": ["plated_brute", "winch_drone"]}
			d.elite_arrival = 3
			var seen := []
			var drones := 0
			for step in 1800:
				for arrival in d.advance(0.5, 0):
					if arrival.has("affix"):
						seen.append(arrival.affix)
					if Director.KIND_NAMES[arrival.kind] == "winch_drone":
						drones += 1
			if tier_value == 0:
				t.check("biome affixes unlock once time reaches 45 s even at tier 0 " + mode, seen.size() > 0 and seen.all(func(a): return a in Affixes.biome_ids(1)), str(seen))
			else:
				t.check("all three W1 biome affixes rotate in director " + mode, seen.size() >= 3 and seen.all(func(a): return a in Affixes.biome_ids(1)) and "slag_wake" in seen and "arc_fence" in seen and "pressure_surge" in seen, str(seen))
			t.check("scheduled partner drones exist " + mode, drones > 0)

func _pack_affixes(mode: String, tier_value: int) -> void:
	for world_num in [1, 2, 3]:
		var d := Director.new(71)
		d.world = world_num
		d.mode = mode
		d.set_run_tier_reader(func(): return tier_value)
		var expected_affixes: Array = Affixes.biome_ids(world_num)
		for serial in expected_affixes.size():
			for is_elite in [false, true]:
				var label := "%s world %d tier %d pack %d %s" % [mode, world_num, tier_value, serial, "elite" if is_elite else "ordinary"]
				var start := d.arrivals.size()
				t.eq("pack has both arrivals " + label,
					d._place_pack(Vector2(20.0, 0.0), ["plated_brute", "winch_drone"], Vector2.ZERO, is_elite), 2)
				var placed := d.arrivals.slice(start)
				for idx in placed.size():
					var arrival: Dictionary = placed[idx]
					if not is_elite:
						t.check("ordinary pack member remains unmarked " + label, not arrival.has("affix"))
					elif tier_value == 0 and world_num == 1:
						t.check("tier-0 world-1 elite remains unmarked before 45s " + label, not arrival.has("affix"))
					else:
						t.check("biome affix assigned across elite pack " + label, String(arrival.get("affix", "")) in expected_affixes, str(arrival))

func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.ctx.profile = Profile.new("user://elite_affix_test/unused.json")
	game.ctx.profile.can_save = false
	game.ctx.profile.earn("first_win", 1.0)
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_s: float): pass
	for node in [game.presentation, game.hud, game.screens, game.notes, game.panel, game.camera, game.world,
		game.build, game.boss, game.beacon, game.run_log, game.codex, game.progress]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	_clear()
	ball_at = game.ctx.terrain.drop_point(game.ctx.terrain.spawn_point(1).x, game.ctx.terrain.spawn_point(1).z, 1.05)
	Engine.physics_ticks_per_second = 720
	Engine.max_physics_steps_per_frame = 16
	Engine.time_scale = 8.0
	await physics_frame
	t.near("real physics tick 1/90 s", root.get_physics_process_delta_time(), TICK, 0.000001)

func _clear() -> void:
	for group in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			node.free()

func _spawn(id: String):
	game.player.reset_to(ball_at)
	return game.combat.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(ball_at.x + 3.0, ball_at.z, 1.8), id)

func _stats() -> void:
	var d = game.world.director
	for tier_value in [0, 1]:
		game.run.run_tier = tier_value
		for world in range(1, 4):
			d.world = world
			var base = _spawn("")
			for id in EXPECTED:
				var enemy = _spawn(id)
				var want: Array = EXPECTED[id]
				var changed := []
				for key in ["walk_speed", "rest_seconds", "slam_shove", "plates", "weight", "max_hp"]:
					if enemy.get(key) != base.get(key):
						changed.append(key)
				t.eq("one-behaviour-one-stat runtime %s tier %d world %d" % [id, tier_value, world], changed, [want[0]] if tier_value == 1 else [])
				t.eq("flat plating hard elite only", enemy.plating, 30.0 if tier_value == 1 else base.plating)
				t.eq("metadata gate", enemy.has_meta("elite_affix"), tier_value == 1)
				if tier_value == 1:
					t.eq("published value delivered", enemy.get(want[0]), want[1][world - 1])
					t.eq("name delivered", enemy.get_meta("enemy_name"), want[4])
				enemy.free()
			base.free()
		var drone = game.combat.spawn_enemy("winch_drone", ball_at, "stamp")
		t.check("partner never carries affix", not drone.has_meta("elite_affix"))
		drone.free()
	game.run.run_tier = 1

func _rear_above() -> void:
	var enemy = _spawn("rearblast")
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	enemy.rotation.y = PI * 0.5
	enemy._warn(Vector3.ZERO)
	var tele = enemy.telegraph()
	var delta := Vector2(tele.center.x - enemy.global_position.x, tele.center.z - enemy.global_position.z)
	t.near("rear blast stays 5 m behind with the ball directly above", delta.x, -5.0)
	t.near("rear blast follows the brute's facing", delta.y, 0.0)
	await process_frame
	await process_frame
	enemy.free()


# Two machines that warn at once: the nearer one says its name, and a small step does not swap them.
func _one_name() -> void:
	var rigs: Array[Node3D] = []
	for id in ["cave_tremor", "rubble_shell"]:
		var body := Node3D.new()
		root.add_child(body)
		rigs.append(Affixes.attach_affix_rig(body, id))
	rigs[0].global_position = Vector3(6.0, 500.0, 0.0)
	rigs[1].global_position = Vector3(-8.0, 500.0, 0.0)
	var said := func(ball_x: float, warns: Array) -> Array:
		for round in 2:
			for i in 2:
				Affixes.step_affix_rig(rigs[i], 0.0, warns[i], false, false, Vector3(ball_x, 500.0, 0.0))
		return rigs.map(func(rig: Node3D) -> bool: return rig.get_node("ShapeCarrier").visible)
	t.eq("the nearer of two says its name", said.call(0.0, [0.5, 0.5]), [true, false])
	t.eq("a small step keeps the name where it is", said.call(-2.0, [0.5, 0.5]), [true, false])
	t.eq("the other one speaks when it is clearly nearer", said.call(-5.0, [0.5, 0.5]), [false, true])
	t.eq("a machine that does not warn holds nobody back", said.call(-5.0, [0.5, 0.0]), [true, false])
	for rig in rigs:
		rig.get_parent().free()


func _biome_affix_runtime() -> void:
	game.run.run_tier = 1
	for world_num in [1, 2, 3]:
		game.world.director.world = world_num
		for affix_id in Affixes.biome_ids(world_num):
			var row: Dictionary = Affixes.row(affix_id)
			var brute = _spawn(affix_id)
			brute.process_mode = Node.PROCESS_MODE_DISABLED
			brute.trigger_affix_warn(Vector3.FORWARD * 4.0)
			var tele = brute.telegraph()
			t.check("biome affix %s commits telegraph" % affix_id, tele != null)
			if tele != null:
				brute.step_affix_rig(0.0)
				var badge := brute.elite_cue().get_node("ShapeCarrier") as Label3D
				t.check("biome affix %s announces its own attack" % affix_id, badge.visible and badge.text == row.caption)
				t.eq("biome affix %s telegraph type" % affix_id, tele.type, int(row.telegraph))
				t.eq("biome affix %s mechanic tag" % affix_id, tele.mechanic_tag, String(row.mechanic_tag))
				if tele.shape == Telegraph.Shape.RING:
					t.near("biome affix %s radius" % affix_id, tele.radius, float(row.radius))
				else:
					t.near("biome affix %s length" % affix_id, tele.length, float(row.length))
					t.near("biome affix %s width" % affix_id, tele.width, float(row.width))
				var inside: Vector3 = tele.center + (tele.dir * tele.length * 0.5 if tele.shape == Telegraph.Shape.LANE else Vector3.ZERO)
				inside.y = Telegraph.ground_under(game.combat.ground, inside) + 1.05
				game.player.reset_to(inside)
				var player_body: Node3D = game.player.body()
				if player_body != null:
					player_body.global_position = inside
				var dmg := []
				brute.hit_player.connect(func(amount: float, _shove: Vector3): dmg.append(amount))
				brute.trigger_live()
				t.eq("biome affix %s deals published damage" % affix_id, dmg, [float(row.damage)])
			brute.free()
	var hooker = game.combat.spawn_enemy("hooker", game.ctx.terrain.drop_point(ball_at.x + 5.0, ball_at.z, 1.8))
	var base_walk := float(hooker.get("walk_speed"))
	t.check("non-brute apply_to_enemy succeeds", Affixes.apply_to_enemy(hooker, "pressure_surge", 3))
	t.check("non-brute walk_speed updated", float(hooker.get("walk_speed")) > base_walk)
	var rig := hooker.elite_cue() as Node3D
	t.check("non-brute affix_rig attached under visual_root", is_instance_valid(rig) and rig.get_parent() == hooker.visual_root())
	var crown := rig.get_node_or_null("AffixCrown") as Node3D if is_instance_valid(rig) else null
	var aura := rig.get_node_or_null("AffixAura") as Node3D if is_instance_valid(rig) else null
	var rot_before := crown.rotation.y if crown != null else 0.0
	var aura_before := aura.rotation.y if aura != null else 0.0
	var prev_reduced: bool = load("res://src/core/motion_prefs.gd").reduced_motion
	load("res://src/core/motion_prefs.gd").reduced_motion = false
	hooker.step_affix_rig(0.1)
	load("res://src/core/motion_prefs.gd").reduced_motion = prev_reduced
	t.check("non-brute affix_rig steps in _lod_base_step (aura turns, bolted wheel stays fixed)",
		crown != null and aura != null and not is_equal_approx(aura.rotation.y, aura_before) and is_equal_approx(crown.rotation.y, rot_before))
	hooker.free()
	var chaser = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(ball_at.x + 7.0, ball_at.z, 1.8))
	var chaser_base := float(chaser.get("run_speed"))
	t.check("chaser apply_to_enemy wind_shear succeeds", Affixes.apply_to_enemy(chaser, "wind_shear", 3))
	t.check("chaser run_speed boosted", float(chaser.get("run_speed")) > chaser_base, "got %.2f base %.2f" % [float(chaser.get("run_speed")), chaser_base])
	chaser.free()


func _non_brute_attacks() -> void:
	for id in Affixes.ROWS:
		game.player.reset_to(ball_at)
		var actors := []
		for kind in ["chaser", "drill_crew", "lobber"]:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, actors.size() * TAU / 3.0) * 5.0
			var at: Vector3 = game.ctx.terrain.drop_point(ball_at.x + offset.x, ball_at.z + offset.z, 1.8)
			var enemy: Node3D = game.combat.spawn_enemy(kind, at)
			Affixes.apply_to_enemy(enemy, id, Affixes.ROWS[id].biome)
			actors.append(enemy)
		for tick in TRIO_WAIT:
			await physics_frame
			if actors.all(func(enemy): return enemy.affix_attacks > 0):
				break
		for enemy in actors:
			t.check("%s resolves %s before recycling" % [enemy.kind, id], enemy.affix_attacks > 0)
		_clear()


# The crews that carry the tricks fight from ten metres off and further. The mark has to lie on a ball that stands there,
# and one of the sixteen ways out of it has to be short enough for the warning. The armoured machine leads its pack and
# draws every mark bigger.
func _reaches_from_afar() -> void:
	for id: String in ["stamp", "rail"] + Affixes.BIOME_AFFIXES.values().reduce(func(all: Array, ids: Array) -> Array: return all + ids, []):
		var row: Dictionary = Affixes.row(id)
		var brute_only: bool = id in Affixes.IDS
		for kind: String in ["plated_brute"] if brute_only else ["hooker", "plated_brute"]:
			for away: float in [6.0, 12.0, 17.0].filter(func(m: float) -> bool: return m <= (6.0 if kind == "plated_brute" else Affixes.range_of(row))):
				await _reaches_from(id, row, kind, away)
	_clear()


func _reaches_from(id: String, row: Dictionary, kind: String, away: float) -> void:
	var said := "%s of a %s from %.0f m" % [id, kind, away]
	@warning_ignore("unsafe_method_access")
	game.player.reset_to(ball_at)
	@warning_ignore("unsafe_method_access")
	var carrier: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(ball_at.x + away, ball_at.z, 1.8))
	@warning_ignore("return_value_discarded")
	Affixes.apply_to_enemy(carrier, id, row.biome)
	@warning_ignore("unsafe_method_access")
	carrier.take_rank({"size": PackMuster.size_of(kind, true), "lead": true})
	@warning_ignore("unsafe_property_access")
	carrier.walk_speed = 0.0
	if kind == "plated_brute":
		@warning_ignore("unsafe_method_access")
		carrier.trigger_affix_warn(game.player.shown_position() - carrier.global_position)
	var tele: Variant = null
	for tick in TRIO_WAIT:
		@warning_ignore("unsafe_method_access")
		tele = carrier.telegraph() if kind == "plated_brute" else carrier.elite_mark()
		if tele != null:
			break
		await physics_frame
	if tele != null and T.plant_active("--plant-own-feet") and (row.has("lean") or row.has("aside")):
		tele.center = carrier.global_position
	@warning_ignore("unsafe_method_access")
	var at: Vector3 = game.player.shown_position()
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check("%s lies on the ball" % said, tele != null and tele.contains(at))
	var ways := range(16).map(func(n: int) -> float:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * n / 16.0)
		for step in 40:
			@warning_ignore("unsafe_method_access")
			if tele == null or not tele.contains(at + way * step * 0.25):
				return step * 0.25
		return INF)
	var tenths := clampf(((tele.warn_seconds if tele != null else 0.0) - SEEN_S) * 10.0, 0.0, BRAKED_M.size() - 1.01)
	var made := lerpf(BRAKED_M[int(tenths)], BRAKED_M[int(tenths) + 1], fmod(tenths, 1.0))
	@warning_ignore("return_value_discarded")
	t.check("%s can be left from the brakes" % said, ways.min() <= made, "%.2f m to go, %.2f m made" % [ways.min(), made])
	carrier.free()


func _solo(id: String, world: int) -> void:
	game.world.director.world = world
	var shortest := INF
	var misses := 0
	var hits := 0
	var unchanged := 0
	var boundary_misses := 0
	var nearby_hits := 0
	var walled := 0
	for spawn_index in SPAWNS:
		_clear()
		var enemy = _spawn(id)
		enemy.rotation.y = float(spawn_index % 4) * PI * 0.5
		enemy._rest = 0.0
		var sample := {}
		enemy.attack_phase.connect(func(fact: Dictionary):
			if fact.phase == "windup" and enemy._affix_attack:
				sample["target"] = enemy.target.ball_position()
				@warning_ignore("unsafe_method_access")
				sample["roll"] = enemy.target.planar_velocity()
				sample["origin"] = enemy.global_position
				sample["facing"] = enemy.global_basis.z
				# The lane is laid toward the ball's roll SEEK_LEAD_S ahead, scaled by the stage's crew lead: world 1
				# crews lead at half since wave 37 (ChallengeDials.LEAD_W1, ruling cu); a lead of 0 aims at the ball.
				var lead := PackPressure.lead_now(enemy.spec.get("pressure", {}), enemy.target)
				var aim: Vector3 = (PackPressure.predict(enemy.target, Brute.SEEK_LEAD_S * lead) if lead > 0.0 else enemy.target.ball_position()) - sample.was
				aim.y = 0.0
				sample["aim"] = aim.normalized())
		var damage := []
		enemy.hit_player.connect(func(amount: float, shove: Vector3): damage.append([amount, shove]))
		var start := -1
		var tele = null
		var descriptor := {}
		var onset := false
		for frame in 360:
			# It aims before it takes its last step.
			sample["was"] = enemy.global_position
			await physics_frame
			if start < 0 and enemy.phase == enemy.Phase.WARN:
				start = Engine.get_physics_frames()
				tele = enemy.telegraph()
				if T.plant_active("--plant-blow-up-walls"):
					tele.tall = true
				descriptor = tele.descriptor()
				t.eq("added tell tag", tele.mechanic_tag, Affixes.row(id).mechanic_tag)
				t.eq("added tell type", tele.type, Affixes.row(id).telegraph)
				_geometry(id, tele, sample)
				# Leave the original target while the committed warning runs.
				game.player.reset_to(ball_at + Vector3.RIGHT * 60.0)
			if start >= 0 and enemy.phase == enemy.Phase.LIVE:
				enemy.process_mode = Node.PROCESS_MODE_DISABLED
				onset = true
				shortest = minf(shortest, float(Engine.get_physics_frames() - start) * TICK)
				var current: Dictionary = tele.descriptor()
				current.progress = descriptor.progress
				current.live = descriptor.live
				if current == descriptor and enemy.telegraph() == tele:
					unchanged += 1
				if damage.is_empty():
					misses += 1
				var inside: Vector3 = tele.center
				if tele.shape == Telegraph.Shape.LANE:
					inside += tele.dir * tele.length * 0.5
				inside.y = Telegraph.ground_under(game.combat.ground, inside) + 1.05
				game.player.reset_to(inside)
				game.player._rigid.global_position = inside
				enemy._go_live()
				if damage.size() == 1 and damage[0][0] == Affixes.row(id).damage and tele.contains(inside):
					hits += 1
				var probes := _boundaries(id, world, spawn_index, enemy, tele, damage)
				boundary_misses += probes[0]
				nearby_hits += probes[1]
				walled += probes[2]
				break
		t.check("solo attack happened " + id, onset)
		# The next attack remains the original slam.
		enemy._end()
		enemy._warn(Vector3.LEFT * 3.0)
		enemy.step_affix_rig(0.0)
		t.check("ordinary slam has no affix caption", not enemy.elite_cue().get_node("ShapeCarrier").visible)
		t.check("original slam retained", not enemy._affix_attack and enemy.telegraph().radius == Brute.SLAM_RADIUS)
		await process_frame
		await process_frame
		enemy.free()
	t.check("0.4 s lead measured %s world %d" % [id, world], shortest >= 0.4 and is_finite(shortest), str(shortest))
	t.eq("outside committed shape cannot hit", misses, SPAWNS)
	t.eq("inside committed shape delivers damage", hits, SPAWNS)
	t.eq("committed shape never retargets", unchanged, SPAWNS)
	var probes_per_spawn := 6 if id == "stamp" else 5
	t.eq("all boundary misses %s world %d" % [id, world], boundary_misses, SPAWNS * probes_per_spawn)
	t.eq("all nearby positive hits %s world %d" % [id, world], nearby_hits, SPAWNS * probes_per_spawn - walled)
	_walled_probes += walled
	_hit_probes += nearby_hits
	print("SOLO affix=%s world=%d spawns=%d min_lead=%.6f outside_misses=%d inside_hits=%d same_geometry=%d boundary_misses=%d nearby_hits=%d" % [id, world, SPAWNS, shortest, misses, hits, unchanged, boundary_misses, nearby_hits])


func _geometry(id: String, tele, sample: Dictionary) -> void:
	var row: Dictionary = Affixes.row(id)
	var want: Dictionary = EXPECTED_GEOMETRY[id]
	t.eq("committed shape " + id, tele.shape, want.shape)
	for key in ["radius", "length", "width", "reach", "offset"]:
		if not want.has(key):
			continue
		t.near("published geometry %s %s" % [id, key], row[key], want[key])
		if key != "offset":
			t.near("committed geometry %s %s" % [id, key], tele.get("reach_up" if key == "reach" else key), want[key])
	var centre: Vector3 = sample.target if id == "stamp" else sample.origin
	if id == "stamp":
		# The open way lies ahead of a ball that rolls, and away from the machine for one that stands.
		@warning_ignore("unsafe_method_access")
		var way: Vector3 = sample.roll if sample.roll.length() >= Affixes.ROLLS_MPS else sample.target - sample.origin
		centre -= way.slide(Vector3.UP).normalized() * want.radius * want.lean
	if id == "rearblast":
		centre -= sample.facing * want.offset
	centre.y = game.combat.ground.height_at(centre)
	t.near("committed centre x " + id, tele.center.x, centre.x)
	t.near("committed centre y " + id, tele.center.y, centre.y)
	t.near("committed centre z " + id, tele.center.z, centre.z)
	if id == "rail":
		t.near("sampled lane heading x", tele.dir.x, sample.aim.x)
		t.near("sampled lane heading z", tele.dir.z, sample.aim.z)


func _up_a_wall(tele, point: Vector3) -> bool:
	var ground = game.combat.ground
	if ground.height_at(point) - tele.center.y <= WALL_CLIMB_M:
		return false
	var east := Vector3(0.5, 0.0, 0.0)
	var south := Vector3(0.0, 0.0, 0.5)
	var grade := Vector2(ground.height_at(point + east) - ground.height_at(point - east),
		ground.height_at(point + south) - ground.height_at(point - south))
	return grade.length() > tan(deg_to_rad(WALL_STEEP_DEG))


func _boundaries(id: String, world: int, spawn_index: int, enemy, tele, damage: Array) -> Array:
	var pairs := []
	var inside: Vector3 = tele.center
	if tele.shape == Telegraph.Shape.RING:
		for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			pairs.append(["ring " + str(dir), tele.center + dir * (tele.radius + EDGE_STEP),
				tele.center + dir * (tele.radius - EDGE_STEP)])
		if id == "stamp":
			var toward: Vector3 = enemy.global_position - tele.center
			toward.y = 0.0
			toward = toward.normalized()
			var beyond: Vector3 = tele.center + toward * (tele.radius + EDGE_STEP)
			var from_brute := Vector2(beyond.x - enemy.global_position.x, beyond.z - enemy.global_position.z)
			t.check("stamp boundary probe inside original slam", from_brute.length() < Brute.SLAM_RADIUS)
			pairs.append(["stamp outside ring inside original slam", beyond,
				tele.center + toward * (tele.radius - EDGE_STEP)])
	else:
		var side: Vector3 = tele.dir.cross(Vector3.UP)
		inside += tele.dir * tele.length * 0.5
		for sign_value in [-1.0, 1.0]:
			pairs.append(["lane side " + str(sign_value), inside + side * sign_value * (tele.width * 0.5 + EDGE_STEP),
				inside + side * sign_value * (tele.width * 0.5 - EDGE_STEP)])
		pairs.append(["lane back end", tele.center - tele.dir * EDGE_STEP, tele.center + tele.dir * EDGE_STEP])
		pairs.append(["lane front end", tele.center + tele.dir * (tele.length + EDGE_STEP),
			tele.center + tele.dir * (tele.length - EDGE_STEP)])
	for pair in pairs:
		for index in [1, 2]:
			var point: Vector3 = pair[index]
			point.y = game.combat.ground.height_at(point) + 1.05
			pair[index] = point
	var ground: float = game.combat.ground.height_at(inside)
	pairs.append(["above reach_up", Vector3(inside.x, ground + tele.reach_up + EDGE_STEP, inside.z),
		Vector3(inside.x, ground + tele.reach_up - EDGE_STEP, inside.z)])
	var misses := 0
	var hits := 0
	var walled := 0
	for pair in pairs:
		var label := "%s world %d spawn %d %s" % [id, world, spawn_index, pair[0]]
		var outside: Vector3 = pair[1]
		var nearby: Vector3 = pair[2]
		t.check("negative probe outside tele.contains " + label, not tele.contains(outside))
		game.player.reset_to(outside)
		game.player._rigid.global_position = outside
		var before := damage.size()
		enemy._go_live()
		if t.eq("boundary no damage " + label, damage.size(), before):
			misses += 1
		var up_a_wall: bool = tele.shape == Telegraph.Shape.RING and _up_a_wall(tele, nearby)
		var floor_at := func(at: Vector3) -> float: return Telegraph.ground_under(game.combat.ground, at)
		t.check("light falls where the blow does " + label,
			(Lit.covers(tele.light(), nearby) and Lit.takes(tele.light(), floor_at, nearby)) != up_a_wall)
		if up_a_wall:
			walled += 1
			t.check("probe up a wall outside tele.contains " + label, not tele.contains(nearby))
		else:
			t.check("nearby positive inside tele.contains " + label, tele.contains(nearby))
		game.player.reset_to(nearby)
		game.player._rigid.global_position = nearby
		before = damage.size()
		enemy._go_live()
		if up_a_wall:
			t.eq("no damage up a wall " + label, damage.size(), before)
		elif t.check("nearby positive damage " + label, damage.size() == before + 1 and damage[before][0] == 10.0):
			hits += 1
	return [misses, hits, walled]
