extends SceneTree

const Bolts := preload("res://src/combat/bolts.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const Effects := preload("res://src/combat/effects.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const ShotChips := preload("res://src/combat/shot_chips.gd")
const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# What a hit throws off: it leaves the point of contact to the side and a little up, never further into the machine,
# from a fixed pool, for a moment. The bolt itself is drawn all the way to the plates it met.

class Dummy extends Node3D:
	var radius := 1.4
	var half_height := 1.6

	func armour_at(point: Vector3, dir: Vector3) -> Vector3:
		return point - dir * (point.z - global_position.z - 1.7) / dir.z

	func is_dead() -> bool:
		return false

	func weak_points() -> Array:
		return []


var _t := T.new("shot_chips_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var effects := Effects.new()
	root.add_child(effects)
	effects.setup()
	var chips := effects.get_node("ShotChips") as ShotChips
	_t.check("starts cold", not chips.visible and not chips.is_processing() and chips.live() == 0)
	_t.check("drawn under the danger marks",
		chips.get_children().all(func(v): return v.material_override.render_priority < Threat.LINE_UNDER_PRIORITY))
	_machine(chips, effects)
	_stronger(chips, effects)
	_wall(chips, effects)
	_charge(chips, effects)
	for hz in [60, 90, 120]:
		_spent(chips, effects, hz)
	_gentle(chips, effects)
	await _bolt_arrives()
	for stuff in Destructibles.STUFF.values():
		_t.check("%s has something to throw" % stuff, ShotChips.THROWN.has(stuff))
	var shares: Array = EventKinds.FORCE_CLASS.map(func(row): return row["chips"])
	_t.check("the heavier the machine, the more comes off", shares[0] < shares[1] and shares[1] < shares[2], str(shares))
	effects.free()
	quit(_t.verdict())


func _machine(chips: ShotChips, effects: Node3D) -> void:
	for shot in 6:
		effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
		_t.check("shot %d: every bit bounces back at the shooter and soon falls" % shot,
			chips.last.all(func(v): return v.y * 0.35 < 0.5 * ShotChips.FALL * 0.35 * 0.35 and v.z >= 2.0), str(chips.last))
		_t.check("shot %d: to both sides" % shot, chips.last.any(func(v): return v.x > 1.0) and chips.last.any(func(v): return v.x < -1.0), str(chips.last))
		chips._process(0.011)
	effects.clear()


# A gun with a sparks share throws more, and never as much as a charge.
func _stronger(chips: ShotChips, effects: Node3D) -> void:
	effects.clear()
	effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
	var plain := chips.live()
	var reach := func() -> float: return chips.last.reduce(func(far, v): return maxf(far, absf(v.x)), 0.0)
	var near: float = reach.call()
	effects.clear()
	effects.strike("metal", Vector3.ZERO, Vector3.FORWARD, Vector3.ZERO, 1.0, float(EventKinds.SHOT_FORCE["arc"]["sparks"]))
	_t.check("Sable's hit throws a step more", chips.live() >= plain * 1.4 and chips.live() < plain * 2, "%d against %d" % [chips.live(), plain])
	_t.check("and further out to the sides", reach.call() > near, "%.1f against %.1f m/s" % [reach.call(), near])
	effects.clear()
	effects.strike("metal", Vector3.ZERO, Vector3.FORWARD, Vector3.ZERO, 1.0, 1.0, Palette.ARC)
	_t.check("its bits have the pilot's colour", chips.last_tones.size() == chips.last.size()
		and chips.last_tones.all(func(tone): return absf(tone.h - Palette.ARC.srgb_to_linear().h) < 0.12), str(chips.last_tones))
	effects.clear()


func chips_tone(chips: ShotChips, stuff: String) -> Color:
	chips.clear()
	chips.strike(stuff, Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	return Color(chips.last_tones[0], 1.0)


func _wall(chips: ShotChips, effects: Node3D) -> void:
	effects.strike("rock", Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	# Many hits in one picture: the first ones whole, the next fewer bits, the last none. The next picture is new.
	chips.clear()
	var thrown := []
	for hit in ShotChips.MOST_HITS + 2:
		chips.strike("metal", Vector3.ZERO, Vector3.FORWARD)
		thrown.append(chips.last.size())
	var full: int = thrown[0]
	_t.check("a pack: only the first hits of a picture throw everything", thrown.slice(0, ShotChips.FULL_HITS).all(func(n): return n == full)
		and thrown.slice(ShotChips.FULL_HITS, ShotChips.MOST_HITS).all(func(n): return n >= 2 and n <= full / 2)
		and thrown.slice(ShotChips.MOST_HITS) == [0, 0], str(thrown))
	chips._process(0.011)
	chips.strike("metal", Vector3.ZERO, Vector3.FORWARD)
	_t.eq("a pack: the next picture throws everything again", chips.last.size(), full)
	chips.clear()
	chips.strike("rock", Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	_t.check("a wall throws its bits back out of itself", chips.last.all(func(v): return v.z > 0.0 and v.y > 0.0), str(chips.last))
	effects.strike("", Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	effects.clear()
	var orange := chips_tone(chips, "rock")
	@warning_ignore("unsafe_method_access")
	effects.watch_ground(func(_at: Vector3) -> Color: return Color("979286"))
	@warning_ignore("return_value_discarded")
	_t.check("rock and ground break in the colour of their place", chips_tone(chips, "rock").s < 0.5 * orange.s
		and chips_tone(chips, "sand").s < 0.5 * orange.s, "%s %s" % [chips_tone(chips, "rock"), orange])
	@warning_ignore("return_value_discarded")
	_t.check("wood keeps its own", chips_tone(chips, "wood").s > 0.5 * orange.s, str(chips_tone(chips, "wood")))
	@warning_ignore("unsafe_method_access")
	effects.watch_ground(func(_at: Vector3) -> Color: return Color.TRANSPARENT)
	@warning_ignore("return_value_discarded")
	_t.eq("ground nobody measured leaves them as they were", chips_tone(chips, "rock"), orange)
	@warning_ignore("unsafe_method_access")
	effects.clear()
	effects.strike("", Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	_t.eq("an unknown face throws nothing", chips.live(), 0)


func _charge(chips: ShotChips, effects: Node3D) -> void:
	effects.strike("water", Vector3.ZERO, Vector3.FORWARD)
	var one := chips.live()
	effects.clear()
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, "water")
	_t.check("a charge throws far more than a shot", chips.live() > one * 2, "%d against %d" % [chips.live(), one])
	for stuff in ShotChips.THROWN:
		effects.clear()
		effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, stuff)
		_t.check("a charge throws %s to both sides and none down the player's line" % stuff,
			chips.last.any(func(v): return v.x > 2.0) and chips.last.any(func(v): return v.x < -2.0)
			and chips.last.all(func(v): return absf(v.x) > absf(v.z)), str(chips.last))
	for stuff in ["sand", "rock"]:
		effects.clear()
		effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, stuff)
		_t.check("four clods of %s at most" % stuff, chips.last.size() <= 4, str(chips.last.size()))
	effects.clear()
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0)
	_t.eq("a charge on nothing known throws only its smoke", chips.live(), 0)
	effects.clear()


# Held fire for longer than the clock's turn, then silence.
func _spent(chips: ShotChips, effects: Node3D, hz: int) -> void:
	var most := 0
	for i in roundi((ShotChips.CLOCK + 2.0) * hz):
		if i % roundi(0.2 * hz) == 0:
			effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
		chips._process(1.0 / hz)
		most = maxi(most, chips.live())
	_t.check("held fire stays inside the pool at %d Hz" % hz, most > 9 and most < ShotChips.PIECES / 2, str(most))
	for i in ceili(0.75 * hz):
		chips._process(1.0 / hz)
	_t.check("and is gone soon after at %d Hz" % hz, chips.live() == 0 and not chips.visible and not chips.is_processing())


func _gentle(chips: ShotChips, effects: Node3D) -> void:
	effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
	var full := chips.live()
	effects.clear()
	FlashGuard.on = true
	effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
	_t.check("Reduce Flashes throws fewer sparks", chips.live() < full, "%d against %d" % [chips.live(), full])
	FlashGuard.on = false
	effects.clear()


# A bolt at a machine 13 m off: seen on its way, then for a moment with its head on the plates, not in the middle.
func _bolt_arrives() -> void:
	await physics_frame
	var dummy := Dummy.new()
	root.add_child(dummy)
	dummy.global_position = Vector3(0.0, 500.0, -13.0)
	for gun in ["arc_caster", "rapid_laser"]:
		var speed: float = {"arc_caster": 110.0, "rapid_laser": 190.0}[gun]
		for hz in [60, 90, 120]:
			var bolts := Bolts.new()
			root.add_child(bolts)
			bolts.setup()
			var drawn: MultiMesh = bolts.get_child(0).multimesh
			var landed := [0]
			bolts.on_hit = func(_bolt, _enemy, _point, _part): landed[0] += 1
			var bolt := {"weapon_id": gun, "origin": Vector3(0.3, 500.0, 0.0), "fired_from": Vector3(0.3, 500.0, 0.0), "dir": Vector3.FORWARD, "speed": speed, "max_dist": 60.0, "radius": 0.2,
				"damage": 1.0, "color": Color.WHITE, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0}
			bolts.fire(bolt)
			var flying := 0
			var arrived := 0
			var lined := 0
			var ribbon: MultiMesh = bolts.get_child(1).multimesh
			var ends := [Vector3.INF, Vector3.INF]
			var lamps: MultiMesh = bolts.get_child(2).multimesh
			var lit := [0, 0]
			var lamp_at := Vector3.INF
			for i in hz:
				bolts.step(1.0 / hz, root.world_3d.direct_space_state, [dummy])
				bolts._process(1.0 / hz)
				lined += ribbon.visible_instance_count
				lit[1 if landed[0] else 0] += lamps.visible_instance_count
				for lamp in bolts.lights():
					lamp_at = lamp["at"]
				for line in bolts.lines():
					ends = [line["from"], line["to"]]
				if drawn.visible_instance_count > 0:
					if landed[0] == 0:
						flying += 1
					else:
						arrived += 1
			var head: Vector3 = bolt["shown"]
			var gap := Vector2(head.x - dummy.global_position.x, head.z - dummy.global_position.z).length()
			var said := "%d frames on the way, %d on the plates, head %.2f m from the middle" % [flying, arrived, gap]
			_t.check("a %.0f m/s bolt is seen to its contact at %d Hz" % [speed, hz], landed[0] == 1 and flying + arrived >= 4 and arrived >= 2, said)
			_t.check("its head stops on the near side of the plates", head.z > dummy.global_position.z and gap >= dummy.radius and gap < dummy.radius + 0.5, said)
			_t.check("and it is gone after a moment", drawn.visible_instance_count == 0 and arrived <= ceili(Bolts.SPENT_S * hz) + 1, said)
			var mouth: Vector3 = Bolts.drawn_position(bolt.merged({"travelled": 0.0, "shown": bolt["origin"]}, true)) + Vector3.UP * float(Bolts.LOOKS[gun]["mouth"])
			_t.check("%s leaves a line from its mouth to the plates for its moment at %d Hz" % [gun, hz],
				lined == ceili(float(Bolts.LOOKS[gun].get("stay", Bolts.SPENT_S)) * hz - 0.05) and ends[0].distance_to(mouth) < 0.01 and ends[1].distance_to(head) < 0.01,
				"%d frames, %s" % [lined, ends])
			_t.check("a light stands at its mouth for a moment, and it draws none of its own off the plates, at %d Hz" % hz,
				lamp_at.distance_to(mouth) < 0.01 and lit[0] >= 1 and lit[0] <= ceili(Bolts.MOUTH_S * hz) + 1 and lamps.visible_instance_count == 0,
				"%s, %s frames" % [lamp_at, lit])
			bolts.free()
	_line_from_arms(dummy)
	dummy.free()
	_line_starts()
	_held_light()
	var look := {}
	for id in ["arc_caster", "rapid_laser"]:
		var bolt := {"weapon_id": id, "dir": Vector3.FORWARD, "shown": Vector3.FORWARD * 20.0, "travelled": 20.0,
			"speed": {"arc_caster": 110.0, "rapid_laser": 190.0}[id], "color": Color.CYAN}
		var size := Bolts.drawn_transform(bolt).basis.get_scale()
		look[id] = {"wide": size.x, "long": size.z, "tone": Bolts.drawn_color(bolt, 1.0)}
	_t.check("Rivet's shot is thicker and shorter than Sable's and has its own tone", look["rapid_laser"]["wide"] > look["arc_caster"]["wide"] * 1.5
		and look["rapid_laser"]["long"] < look["arc_caster"]["long"] * 0.7 and look["rapid_laser"]["tone"] != look["arc_caster"]["tone"], str(look))


# The line leaves the prongs the player sees, clear over the ball. What splits off a bolt starts where it split.
func _line_starts() -> void:
	var over := float(Bolts.LOOKS["arc_caster"]["mouth"])
	var shell: Node3D = load("res://assets/models/world_one/shell_sable.glb").instantiate()
	root.add_child(shell)
	var prong := shell.find_child("Emitter_L", true, false) as Node3D
	_t.check("Sable's line starts as high as her prongs", prong != null and absf(prong.global_position.y - over) < 0.1,
		"%.2f against %s" % [over, prong.global_position if prong != null else "no prong"])
	shell.free()
	var bolts := Bolts.new()
	root.add_child(bolts)
	bolts.setup()
	var bolt := {"weapon_id": "arc_caster", "origin": Vector3.ZERO, "fired_from": Vector3.ZERO, "dir": Vector3.FORWARD, "speed": 110.0,
		"max_dist": 60.0, "radius": 0.2, "damage": 1.0, "color": Color.WHITE, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0}
	bolts.fire(bolt)
	var kid := Bolts.child(bolt, {"origin": Vector3(0.0, 0.0, -9.0)})
	bolts.fire(kid)
	_t.check("a split bolt's line starts at the split", kid["line_from"] == kid["origin"] and bolt["line_from"] == Vector3.UP * over, str(kid["line_from"]))
	bolts.free()


# Sable's line leaves both prongs where they are now, not where they were at the shot, and stands whole for three frames.
func _line_from_arms(dummy: Node3D) -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	for gun in ["arc_caster", "rapid_laser"]:
		var bolts := Bolts.new()
		root.add_child(bolts)
		bolts.setup()
		var ball := [Vector3(0.3, 500.0, 0.0)]
		var arms := [Vector3(-0.25, 1.45, 0.0), Vector3(0.25, 1.45, 0.0)]
		bolts.gun_mouths = func(): return PackedVector3Array([ball[0] + arms[0], ball[0] + arms[1]])
		var bolt := {"weapon_id": gun, "origin": ball[0], "fired_from": ball[0], "dir": Vector3.FORWARD, "speed": 110.0,
			"max_dist": 60.0, "radius": 0.2, "damage": 1.0, "color": Color.WHITE, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0}
		bolts.fire(bolt)
		var whole := 0
		var stood := 0
		var astray := 0
		for i in Engine.physics_ticks_per_second:
			bolts.step(tick, root.world_3d.direct_space_state, [dummy])
			ball[0] += Vector3(0.1, 0.0, 0.0)
			var lines: Array = bolts.lines()
			stood += 1 if not lines.is_empty() else 0
			if lines.size() == 2 and lines.all(func(line): return line["left"] >= 1.0):
				whole += 1
			for n in lines.size():
				var want: Vector3 = ball[0] + arms[n] if gun == "arc_caster" else bolt["line_from"]
				astray += 0 if (lines[n]["from"] as Vector3).distance_to(want) < 0.001 else 1
			bolts.show_for(tick)
		if gun == "arc_caster":
			_t.check("Sable's line leaves both prongs where they stand now", stood > 0 and astray == 0, "%d of %d frames astray" % [astray, stood])
			_t.check("and stands whole for a twentieth of a second, three frames at 60, then goes", whole * tick >= 0.0499 and stood * tick <= 0.12,
				"%.3f s whole of %.3f" % [whole * tick, stood * tick])
		else:
			_t.check("Rivet's line keeps to the way its slug flew", stood > 0 and astray == 0 and whole == 0, "%d of %d frames astray" % [astray, stood])
		bolts.free()


# Held fire: at most three lights a second at the gun's mouth, whichever gun and rate.
func _held_light() -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	for every in [0.1, 0.2, 0.3]:
		var bolts := Bolts.new()
		root.add_child(bolts)
		bolts.setup()
		var lit := 0
		var all := 0
		var wait := 0.0
		for i in 2 * Engine.physics_ticks_per_second:
			wait -= tick
			if wait <= 0.0:
				wait += every
				var stood := bolts.lights().size()
				bolts.fire({"weapon_id": "rapid_laser", "origin": Vector3.ZERO, "fired_from": Vector3.ZERO, "dir": Vector3.FORWARD, "speed": 190.0,
					"max_dist": 60.0, "radius": 0.2, "damage": 1.0, "color": Color.WHITE, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0})
				all += 1
				lit += bolts.lights().size() - stood
			bolts._process(tick)
		_t.check("a shot every %.1f s lights up at most three times a second" % every, lit <= 6 and lit >= 3 and all > lit, "%d of %d in 2 s" % [lit, all])
		bolts.free()
