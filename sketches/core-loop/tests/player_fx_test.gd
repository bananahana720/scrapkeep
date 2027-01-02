# smoke: fixed-fps=90 (two frames must sample the 0.1 s charge collapse while it is visible)
extends SceneTree
# guards: src/presentation/player_fx.gd _grow_span

# Player effects (PLAYER-FX.md) through the real game: might grows with the build,
# overdrive switches at the soft cap with hysteresis, carve sparks need banked ground at speed, and the layer's per-frame
# script cost stays small. Headless runs simulate no particles (fx_library_test), so this
# pins configuration and switches, not pixels.
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Density := preload("res://src/presentation/density.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const DamageNumbers := preload("res://src/presentation/damage_numbers.gd")

var t := T.new("player_fx_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# Waits `seconds` of game time, however many frames that takes.
func _settle(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


func _run() -> void:
	await _frames(2)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	# The ball holds still: on a free-running clock a loaded machine drops physics ticks, so a rolling ball ends up
	# somewhere else on the slope each run, and the camera with it, and the word spots this test reads move off the
	# safe area. The checks set the ball's state (velocity, contact) where they need motion.
	_game.player.set_frozen(true)
	var fx = _game.presentation.player_fx
	t.check("player fx is built by presentation", fx != null and fx.root != null and fx.root.is_inside_tree())
	Density.live().reset()

	# Might: a fresh pilot is small; the inputs each move it; it saturates at 1.
	t.near("might 0 for a fresh pilot", PlayerFx.might_from(1, 0, 0, 0, 0), 0.0)
	t.near("might 1 for a full build", PlayerFx.might_from(5, 12, 4, 3, 4), 1.0)
	t.check("every input grows might", PlayerFx.might_from(2, 0, 0, 0) > 0.0 and PlayerFx.might_from(1, 1, 0, 0) > 0.0
		and PlayerFx.might_from(1, 0, 1, 0) > 0.0 and PlayerFx.might_from(1, 0, 0, 1) > 0.0 and PlayerFx.might_from(1, 0, 0, 0, 1) > 0.0)
	t.check("the power read's depth-4 build (heft IV, 4 parts, 4 picks) reads grown", PlayerFx.might_tier(PlayerFx.might_from(4, 4, 0, 0, 4)) >= 2,
		str(PlayerFx.might_from(4, 4, 0, 0, 4)))
	t.eq("tiers small to mighty", [PlayerFx.might_tier(0.0), PlayerFx.might_tier(0.3), PlayerFx.might_tier(0.6), PlayerFx.might_tier(1.0)], [0, 1, 2, 3])
	var parts: Array = ["frost_vane", "arc_coil", "frost_vane"]
	for id in parts:
		_game.run.parts.append(id)
		_game.events.part_gained.emit(id, "test")
	await _frames(2)
	t.eq("one mote per part", fx.motes_shown(), _game.run.parts.size())
	t.check("might rose with parts", fx.might > 0.0, str(fx.might))
	var before: float = fx.might
	_game.events.evolution_fired.emit("frost_vane")
	t.check("a fusion grows might and raises the column", fx.might > before and fx.spawned.get("column", 0) == 1)

	var ball: Vector3 = _game.player.shown_position()
	# The camera eases its arm and field of view toward the ball's speed (chase_camera.gd), so the placement
	# checks below wait until it has settled by game time, not by frame count: a loaded machine runs fewer, longer frames, and the view then sat a pixel or two elsewhere each run.
	await _settle(4.0)
	var wcam: Camera3D = fx.camera.cam
	# The box clip that the warnings' rectangles use: a box beside the camera that crosses the near plane, with nothing
	# of it on screen, covers no part of the view, and one partly on screen covers some of it.
	var origin := wcam.global_position
	var view_all := Rect2(Vector2.ZERO, wcam.get_viewport().get_visible_rect().size)
	for row: Array in [[AABB(Vector3(-40, -1, -5), Vector3(10, 2, 10)), false], [AABB(Vector3(-1, -1, -5), Vector3(40, 2, 10)), true]]:
		var points: PackedVector2Array = PlayerFx._box_points(Transform3D(wcam.global_basis, origin), row[0], wcam)
		var span := Rect2(points[0], Vector2.ZERO)
		for pt in points:
			span = span.expand(pt)
		t.eq("a box across the near plane, on screen %s, covers the view so" % row[1], span.intersects(view_all), row[1])
	# A rising damage number answers with its whole path.
	var spot_px := wcam.unproject_position(ball + Vector3(3, 2, 0))
	var layer = _game.hud.damage_numbers
	layer.clear()
	layer.add("pf26", 50.0, spot_px + Vector2(0, 40), "kinetic", "player")
	var path: Array[Rect2] = layer.path_rects()
	var figure := UiFonts.mono().get_string_size("50", HORIZONTAL_ALIGNMENT_LEFT, -1, DamageNumbers.font_size(50.0, false)).x
	t.check("PF-26: a damage number reports the path it rises along, as wide as the figure _draw measures", path.size() == 1 and path[0].has_area()
		and is_equal_approx(path[0].size.x, figure + 2.0 * DamageNumbers.outline_px(DamageNumbers.font_size(50.0, false))), "%s figure %s" % [path, figure])
	layer.clear()

	# Overdrive: on at the cap, held over the hysteresis band, off below it.
	fx.overdrive = false
	fx.heat = 0.0
	t.check("below the cap stays cold", not fx.overdrive_step(59.0, 0.016) and not fx.overdrive)
	t.check("the cap ignites once", fx.overdrive_step(60.5, 0.016) and fx.overdrive)
	t.check("no second ignite while burning", not fx.overdrive_step(61.0, 0.016))
	fx.overdrive_step(56.0, 0.016)
	t.check("holds between 54 and 60", fx.overdrive)
	for i in 10:
		fx.overdrive_step(62.0, 0.016)
	t.check("heat reaches full within its rise", fx.heat >= 0.99, str(fx.heat))
	fx.overdrive_step(50.0, 0.016)
	t.check("cools below 54", not fx.overdrive)

	# Carve: banked ground at speed only.
	var s = _game.player.state
	s.grounded = true
	s.contact_normal = Vector3(0.7, 0.71, 0).normalized()
	s.velocity = Vector3(0, 0, -40)
	t.check("bank at speed carves", fx.carving() == (_game.player.speed_tier() >= 2), "tier %d" % _game.player.speed_tier())
	s.contact_normal = Vector3.UP
	t.check("flat ground never carves", not fx.carving())

	# A grown slam keeps the centre clear; vfx's hit glyphs read the same might.
	fx.pose = {}
	s.contact_normal = Vector3.UP
	fx.might = 0.8
	fx._might_wait = 10.0
	var columns: int = fx.spawned.get("column", 0)
	_game.events.slammed.emit(ball, 1.0, 1.0)
	t.check("a grown slam keeps the centre clear: no column", fx.spawned.get("column", 0) == columns)
	# Colour heat, not size: the depth-4 build already runs mostly hot; a fresh pilot is cold.
	t.check("heat is cold for a fresh pilot and mostly hot at depth 4", PlayerFx.heat_k(0.0) == 0.0
		and PlayerFx.heat_k(PlayerFx.might_from(4, 4, 0, 0, 4)) >= 0.75, str(PlayerFx.heat_k(PlayerFx.might_from(4, 4, 0, 0, 4))))
	var hot: Color = fx.heat_tint(Color(0.2, 0.6, 1.0))
	t.check("a grown build's colours run toward heat orange", hot.r > 0.8 and hot.b < 0.4, str(hot))
	fx.refresh_might()
	t.near("vfx glyphs read the same might", _game.presentation.vfx.might, fx.might)
	t.near("vfx glyphs read the same heat", _game.presentation.vfx.heat, PlayerFx.HEAT_SHARE * PlayerFx.heat_k(fx.might))
	t.check("hit glyphs grow by a quarter at most", 1.0 + _game.presentation.vfx.MIGHT_GLYPH <= 1.25)
	t.check("particle ceiling pinned at 440", PlayerFx.ceiling() == 440, str(PlayerFx.ceiling()))
	t.check("no boon burst for a small pilot; a mighty one throws the full burst", PlayerFx.boon_count(0.0) == 0 and PlayerFx.boon_count(1.0) == PlayerFx.BOON)
	# Enemy warnings draw on top: every player-effect material sorts under the threat marks.
	var Threat := load("res://src/combat/threat_grammar.gd")
	var under := true
	for node in fx.root.find_children("*", "", true, false):
		if node is Label3D:
			under = under and node.render_priority < Threat.LINE_UNDER_PRIORITY and node.alpha_cut == Label3D.ALPHA_CUT_DISABLED
		elif node is GeometryInstance3D:
			var mat: Material = node.material_override
			if node is GPUParticles3D:
				mat = node.draw_pass_1.surface_get_material(0) if node.draw_pass_1.surface_get_material(0) != null else node.draw_pass_1.material
			if mat != null:
				under = under and mat.render_priority < Threat.LINE_UNDER_PRIORITY
	t.check("every player effect sorts under the threat marks", under)

	# A real telegraph whose ground footprint projects near the left edge of the screen.
	var cam: Camera3D = fx.camera.cam
	var vp: Vector2 = cam.get_viewport().get_visible_rect().size
	var ray_from := cam.project_ray_origin(Vector2(vp.x * 0.04, vp.y * 0.5))
	var ray_dir := cam.project_ray_normal(Vector2(vp.x * 0.04, vp.y * 0.5))
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(ray_from, ray_dir)
	t.check("the camera sees the ground at the left edge", hit != null)
	if hit != null:
		var ground := FlatGround.new()
		var warn = Telegraph.ring(_game, ground, Threat.Type.INSTANT, Vector3(hit.x, 0.0, hit.z), 2.0)
		await _frames(1)
		var rects := PlayerFx.warning_rects(root.get_tree(), cam, 0.0)
		t.check("a live telegraph has a screen rect", rects.size() >= 1, str(rects.size()))
		warn.queue_free()
		await _frames(1)
		t.eq("a spent telegraph leaves no rect", PlayerFx.warning_rects(root.get_tree(), cam, 0.0).filter(func(r): return r.has_point(Vector2(vp.x * 0.04, vp.y * 0.5))).size(), 0)
		# Boss and world-event hazards are not in group "telegraph" but are enemy warnings too;
		# a neutral mark (a Warden lift, a Silo ring) is not one.
		var rects_before := PlayerFx.warning_rects(root.get_tree(), cam, 0.0).size()
		var neutral = Telegraph.ring(_game, ground, Threat.Type.INSTANT, Vector3(hit.x, 0.0, hit.z), 2.0, 3.5, Palette.SAND)
		var amber = Telegraph.ring(_game, ground, Threat.Type.INSTANT, Vector3(hit.x, 0.0, hit.z), 2.0, 3.5, Palette.AMBER)
		await _frames(1)
		t.eq("neutral and owned marks add no rect", PlayerFx.warning_rects(root.get_tree(), cam, 0.0).size(), rects_before)
		neutral.queue_free()
		amber.queue_free()
		var hazard := Hazard.new()
		hazard.commit_annulus("edge_test", Threat.Type.INSTANT, Vector3(hit.x, 0.0, hit.z), Vector2(0.0, 2.0), 3.5, 2.0, 1.0)
		_game.add_child(hazard)
		await _frames(1)
		t.check("the hazard is not in group telegraph", not hazard.is_in_group("telegraph") and hazard.is_in_group(Threat.GROUP))
		var hz := PlayerFx.warning_rects(root.get_tree(), cam, 0.0)
		t.check("a hostile boss hazard has a screen rect", hz.size() == 1 and hz[0].position.x < vp.x * 0.2, str(hz))
		hazard.queue_free()
	# Dunk charge: the coil on the collar's rear arc shows the held record in the class colour,
	# its pips go dark as the window runs down, and it clears on spend and on expiry.
	var dunk = _game.player.dunk
	dunk.clear("reset")
	await _frames(1)
	t.check("no dunk coil without a charge", not fx.dunk_glow_shown())
	var cls: Color = _game.player.class_color()
	dunk.store(30.0, "test", "test", cls)
	await _frames(1)
	var shown: Color = fx.dunk_glow_color()
	t.check("a held charge shows the coil in the class colour's hue", fx.dunk_glow_shown() and absf(shown.h - cls.h) < 0.01 and shown.s > 0.2,
		"%s vs %s" % [shown, cls])
	t.eq("every pip lit at the store", fx.dunk_pips_lit(), PlayerFx.DUNK_PIPS)
	var rear: Vector3 = fx._dunk_glow.global_basis.z
	var travel: Vector3 = _game.player.state.velocity * Vector3(1, 0, 1)
	t.check("the arc sits level behind the line of travel", absf(rear.y) < 0.001 and (travel.length() < PlayerFx.DUNK_HOLD_SPEED or rear.dot(-travel.normalized()) > 0.9),
		"rear %s, travel %s" % [rear, travel])
	dunk.clock = float(dunk.charge["until"]) - dunk.WINDOW * 0.5
	await _frames(1)
	t.eq("half the window left lights two pips", fx.dunk_pips_lit(), 2)
	dunk.clock = float(dunk.charge["until"]) - dunk.WINDOW * 0.2
	await _frames(1)
	t.eq("a fifth of the window left lights one pip", fx.dunk_pips_lit(), 1)
	dunk.spend(null)
	await _frames(1)
	t.check("a spent charge clears the coil", not fx.dunk_glow_shown())
	dunk.store(30.0, "test", "test", cls)
	await _frames(1)
	dunk.tick(dunk.WINDOW + 0.1)
	await _frames(1)
	t.check("an expired charge clears the coil", not fx.dunk_glow_shown())
	await _sable_halo(fx)
	await _rivet_fire(fx)
	quit(t.verdict())


# Holds the weapon's public charge at `level` (the record the halo reads), or lets it go.
func _hold_charge(level: float) -> void:
	var driver = _game.combat.weapon_driver
	driver._charge_armed = false
	driver._charging = level > 0.0
	driver._charge = level


# Sable's charge halo (wave 46 3D blueprint section 3.2), through the real weapon record and events.
func _sable_halo(fx) -> void:
	var ChargeHalo := load("res://src/presentation/charge_halo.gd")
	var Weapons := load("res://src/combat/weapons.gd")
	var cadence: Dictionary = fx.weapon_cadence()
	t.check("Sable's weapon is a tap-charge weapon, so she wears the halo", PlayerFx.halo_pilot(cadence), str(cadence.get("trigger")))
	t.check("frost is ice blue, never the old works' green", PlayerFx.ELEMENT_COLORS["frost"] == Palette.ICE and PlayerFx.ELEMENT_COLORS["frost"] != Palette.ANCIENT)
	t.check("a frost part's mote is ice blue", PlayerFx.part_color("frost_vane") in [Palette.ICE, Palette.ICE.lerp(Color.WHITE, 0.25)], str(PlayerFx.part_color("frost_vane")))
	fx.reduced_motion = false
	_hold_charge(0.0)
	await _settle(0.15)
	t.check("no halo before a charge", fx.halo() == null or fx.halo().hoops_shown() == 0)
	var shown := []
	var radii := []
	for level in [0.35, 0.7, 1.0]:
		_hold_charge(level)
		await _settle(0.12)
		shown.append(fx.halo().hoops_shown())
		radii.append(fx.halo().hoop_radius())
	t.eq("the hoops track the charge: 2 at 0.35, 3 at 0.7, 4 at full", shown, [2, 3, 4])
	t.check("the hoops pull in as the charge grows, 0.16 m to 0.105 m", radii[0] < ChargeHalo.RADIUS_START and radii[0] > radii[1] and radii[1] > radii[2]
		and is_equal_approx(radii[2], ChargeHalo.RADIUS_FULL), str(radii))
	var halo = fx.halo()
	var marker: Node3D = _game.player.pod_mount().find_child("Emitter_L", true, false)
	if marker != null:
		t.check("the halo hangs on the shell's WeaponRing, beside the prong markers", halo.mounted_on() == marker.get_parent())
	else:
		t.check("without a shell the halo hangs under player_fx", halo.mounted_on() == halo and halo.is_inside_tree())
	t.check("the sparks are capped at 12", halo.sparks_cap() == ChargeHalo.SPARKS and ChargeHalo.SPARKS == 12, str(halo.sparks_cap()))
	t.check("the sparks emit at 24 a second at full: half the cap's rate", is_equal_approx(halo.spark_ratio(), 0.5), str(halo.spark_ratio()))
	t.check("full charge closes the hoops into one halo and pulses once", halo.closed() > 0.0 and halo.spawned.get("pulse", 0) == 1)
	# One swell, never a repeat: over a long hold at full the glow rises and falls once at most.
	var turns := [0]
	await _held_glow(halo, 1.2, turns)
	t.check("a held full charge never flickers: it turns from rise to fall once at most, then holds", turns[0] <= 1 and halo.spawned.get("pulse", 0) == 1, str(turns))
	var steady: float = halo.glow()

	# A charged release: the halo ends with one small arc at the prong tips, as a tap does.
	# Nothing that grows wider than the ball stays behind.
	var weapon := String(cadence.get("weapon", ""))
	var arcs: int = fx.spawned.get("sable_arc", 0)
	_hold_charge(0.0)
	_game.combat.weapon_driver._recover_s = 0.12
	var tip: Vector3 = halo.tip()
	_game.events.shot_fired.emit(weapon, tip, tip + Vector3(0, 0, -40))
	t.check("a charged bolt hides the halo and leaves one arc", halo.spawned.get("release", 0) == 1
		and not halo.halo_shown() and fx.spawned.get("sable_arc", 0) == arcs + 1)
	_game.combat.weapon_driver._recover_s = 0.0
	t.eq("the halo is all it draws", halo.find_children("*", "GeometryInstance3D", true, false).filter(
		func(node): return node.is_visible_in_tree() and not node is GPUParticles3D).size(), 0)

	# The arc comes from vfx's glyph pool.
	var vfx = _game.presentation.vfx
	_game.events.shot_fired.emit(weapon, tip, tip + Vector3(0, 0, -40))
	var arc_up := false
	for g in vfx._glyphs:
		arc_up = arc_up or (g["t"] < 1.0 and g["node"].mesh == vfx._meshes["arc"])
	t.check("a spark draws the arc from vfx's glyph pool", fx.spawned.get("sable_arc", 0) == arcs + 2 and arc_up)
	t.eq("the arc keeps vfx's pool size", vfx._glyphs.size(), vfx.POOL)
	await _frames(1)
	_hold_charge(0.5)
	await _frames(2)

	# A charge that drops with no bolt, and a cancelled gauge: the hoops collapse, no arc.
	await _settle(0.3)
	var releases: int = halo.spawned.get("release", 0)
	_hold_charge(0.0)
	await _frames(2)
	t.check("a dropped charge collapses the hoops", halo.state() == "collapsing" and halo.spawned.get("cancel", 0) == 1)
	await _settle(0.15)
	t.check("the collapse ends in 0.1 s with no release", halo.state() == "idle" and halo.spawned.get("release", 0) == releases)
	_hold_charge(0.6)
	await _frames(2)
	_game.events.gauge_cancelled.emit("test", "cancel")
	t.check("gauge_cancelled collapses it too", halo.state() == "collapsing" and halo.spawned.get("cancel", 0) == 2)
	_hold_charge(0.0)
	await _settle(0.15)

	_game.events.gauge_released.emit("test", 0.8)
	t.eq("a gauge release draws the arc", fx.spawned.get("sable_arc", 0), arcs + 3)
	await _settle(0.3)

	# Reduce motion: the hoops hold still and throw no sparks; Reduce flashes cuts the full-charge swell.
	fx.reduced_motion = true
	_hold_charge(0.5)
	await _frames(2)
	var spin: float = halo._spin
	await _settle(0.2)
	t.check("reduced motion: the hoops do not spin and no sparks fly", is_equal_approx(halo._spin, spin) and halo.spark_ratio() == 0.0 and halo.hoops_shown() == 3)
	fx.reduced_motion = false
	_hold_charge(0.0)
	await _settle(0.2)
	var FlashGuard := load("res://src/core/flash_guard.gd")
	FlashGuard.on = true
	_hold_charge(1.0)
	var peak := [0.0]
	await _held_glow(halo, 0.5, [0], peak)
	FlashGuard.on = false
	t.check("Reduce flashes keeps the full-charge swell at a third of its rise", peak[0] <= steady * (1.0 + ChargeHalo.PULSE_GAIN * FlashGuard.SPIKE_SHARE) + 0.001
		and peak[0] < steady * (1.0 + ChargeHalo.PULSE_GAIN) - 0.01, "%.3f of %.3f" % [peak[0], steady])
	_hold_charge(0.0)
	await _settle(0.2)
	t.eq("the halo sorts under the threat marks", halo._mesh.material_override.render_priority, PlayerFx.RENDER_PRIORITY)


# Samples the halo's glow every frame for `seconds`: counts the times it turns (rise to fall or back) in
# turns[0] and keeps the highest in peak[0].
func _held_glow(halo, seconds: float, turns: Array, peak := [0.0]) -> void:
	var last: float = halo.glow()
	var slope := 0.0
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()
		var g: float = halo.glow()
		peak[0] = maxf(peak[0], g)
		var d := g - last
		if absf(d) > 1e-5:
			if slope != 0.0 and signf(d) != signf(slope):
				turns[0] += 1
			slope = d
		last = g


# Rivet's muzzle flash and casings (section 3.3): through fake LaserMuzzle markers on a WeaponRing under
# the pod mount, so the effects stand where the shell's markers stand.
func _rivet_fire(fx) -> void:
	var ring := Node3D.new()
	ring.name = "WeaponRing"
	var markers := []
	for side in [["LaserMuzzle_L", -0.6], ["LaserMuzzle_R", 0.6]]:
		var m := Node3D.new()
		m.name = side[0]
		m.position = Vector3(side[1], 0.17, -1.15)
		ring.add_child(m)
		markers.append(m)
	_game.player.pod_mount().add_child(ring)
	fx._marker_wait.clear()
	fx._rivet_shots = 0
	fx.reduced_motion = false
	var from: Vector3 = _game.player.shown_position()
	var dir := Vector3(0, 0, -1)
	fx._rivet_shot(from, dir)
	t.check("shot 0 flashes at the left muzzle", fx.flashes_alive() == 1 and fx.flash_at(0).is_equal_approx(markers[0].global_position),
		"%s vs %s, %d alive" % [fx.flash_at(0), markers[0].global_position, fx.flashes_alive()])
	fx._rivet_shot(from, dir)
	t.check("shot 1 flashes at the right muzzle", fx.flashes_alive() == 2 and fx.flash_at(1).is_equal_approx(markers[1].global_position))
	t.eq("the first shot on each side throws a casing", fx.casings_alive(), 2)
	fx._rivet_shot(from, dir)
	fx._rivet_shot(from, dir)
	t.eq("the second shot on a side throws none", fx.casings_alive(), 2)
	for i in 40:
		fx._rivet_shot(from, dir)
	t.check("pools stay capped: 2 flashes and 8 casings", fx.flashes_alive() <= PlayerFx.FLASHES and fx.casings_alive() == PlayerFx.CASINGS
		and PlayerFx.FLASHES == 2 and PlayerFx.CASINGS == 8, "%d flashes, %d casings" % [fx.flashes_alive(), fx.casings_alive()])
	t.eq("the flash and casing pools are one MultiMesh each", [fx._flashes.multimesh.instance_count, fx._casings.multimesh.instance_count], [PlayerFx.FLASHES, PlayerFx.CASINGS])
	var views: Array = fx.root.find_children("*", "MultiMeshInstance3D", false, false).filter(func(n): return n.name in ["MuzzleFlashes", "SpentCasings"])
	t.eq("rivet fire is RIVET_DRAWS draws", views.size(), PlayerFx.RIVET_DRAWS)
	var metal: StandardMaterial3D = fx._casings.material_override
	t.check("a casing is brass leaning 45% to steel, roughness 0.5, metallic 0.35", metal.albedo_color.is_equal_approx(Palette.BRASS.lerp(Palette.STEEL, 0.45))
		and is_equal_approx(metal.roughness, 0.5) and is_equal_approx(metal.metallic, 0.35))
	var gap: Vector3 = ring.global_transform.affine_inverse() * fx._casing_at[0]
	t.check("a left casing leaves outboard of the left drum, behind the muzzle", gap.x < -0.6 and gap.z > -1.15 and gap.y < 0.17, str(gap))
	await _settle(0.08)
	t.eq("a flash lives 0.05 s", fx.flashes_alive(), 0)
	await _settle(0.35)
	t.eq("a casing lives 0.35 s", fx.casings_alive(), 0)
	t.check("a casing falls under gravity", fx._casing_v[0].y < 0.0, str(fx._casing_v[0]))
	fx.reduced_motion = true
	fx._rivet_shot(from, dir)
	t.check("reduced motion keeps the flash and throws no casing", fx.flashes_alive() == 1 and fx.casings_alive() == 0)
	fx.reduced_motion = false
	ring.free()
	fx._marker_wait.clear()


class FlatGround:
	extends RefCounted

	func height(_x: float, _z: float) -> float:
		return 0.0
