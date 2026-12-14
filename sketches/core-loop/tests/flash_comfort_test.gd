extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Pod := preload("res://src/combat/splitter_pod.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const WeakPart := preload("res://src/boss/weak_part.gd")
const WeakPoints := preload("res://src/boss/weak_points.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const WakingDress := preload("res://src/boss/waking_dress.gd")
const Beacon := preload("res://src/core/beacon.gd")
const RelayStake := preload("res://src/world/relay_stake.gd")
const BetCrate := preload("res://src/world/bet_crate.gd")
const TravelDevice := preload("res://src/world/travel_device.gd")
const AmbushAltar := preload("res://src/world/ambush_altar.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const GapNet := preload("res://src/combat/gap_net.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")

# Wave 20 FLASH-COMFORT: the new effects read the Reduce flashes and Reduced motion settings.
# Wave 18 widens it: the scan covers src/world and src/ui too, and the gap net's crackle beat,
# the event and radio-cache pulses and lamp, and the decorative shakes (reward crate, Moss
# bubble, locked class card, pilot growl, class-preview cap) are guarded and pinned below.
# Part 1 is a source scan. SITES lists every guarded line: the file must still hold the guard
# call, so removing one goes red. Then every `emission_energy_multiplier`, `light_energy` or
# `flash_color` assignment in src/combat and src/presentation whose value varies with time and
# skips FlashGuard must be named in EXEMPT with a reason; each EXEMPT line must still exist and,
# where it leans on a guard elsewhere, that guard must still exist. Part 2 runs a real splitter
# pod, gap net, Kest fuse and the two shaking UI nodes with the setting on and off. Evidence limit:
# source text and headless values, not a rendered capture or how it feels at Andrew's screen.

const SRC := "res://src/"
const SCAN_DIRS := [
	"res://src/combat/", "res://src/presentation/", "res://src/world/",
	"res://src/ui/", "res://src/boss/", "res://src/build/", "res://src/core/",
]
const TIME_VARYING := "sin\\(|cos\\(|_clock|\\b_t\\b|lerpf\\(|\\.lerp\\(|_flash|pulse|swing|delta|progress|blink|fraction|level|value|charge|\\bage\\b|\\bwave\\b|\\bbreathe\\b|TIME"
const ASSIGN := "^\\s*(.*?(?:emission_energy_multiplier|light_energy|flash_color))\\s*=[^=]"

# [file under src/, snippet that must stay]
const SITES := [
	["combat/splitter_pod.gd", "FlashGuard.rate(lerpf(3.0, 10.0, burn))"],
	["combat/splitter_pod.gd", "FlashGuard.spike(GLOW_IDLE, lerpf(GLOW_IDLE, GLOW_FUSE, burn * blink))"],
	["combat/splitter.gd", "FlashGuard.whiten(flare)"],
	["combat/splitter.gd", "FlashGuard.spike(SEAM_IDLE, lerpf(SEAM_IDLE, SEAM_FLARE, flare))"],
	["combat/kest_kit.gd", "FlashGuard.blink(posmod(int(_clock * 4.0), 2) == 0)"],
	["combat/warden_look.gd", "FlashGuard.spike(1.2, OPEN_CORE_GLOW)"],
	["combat/warden_look.gd", "FlashGuard.spike(1.2, 1.2 + 2.0 * warden.charge_fraction())"],
	["combat/foreman.gd", "FlashGuard.spike(0.0, 3.0 * level)"],
	["combat/dispatcher.gd", "FlashGuard.spike(0.6 * escalation, 2.5 * clampf(_t / SUCK, 0.0, 1.0))"],
	["combat/lobber.gd", "FlashGuard.spike(0.8, 0.8 + value * 5.0)"],
	["presentation/highdraft_fx.gd", "FlashGuard.spike(0.0, level)"],
	["presentation/highdraft_fx.gd", "FlashGuard.spike(0.0, 1.0 - first if first < 1.0 else 0.0)"],
	["presentation/highdraft_fx.gd", "FlashGuard.spike(0.0, 1.0 - second if second < 1.0 else 0.0)"],
	["ui/ability_bar.gd", "FlashGuard.info(clampf(_refusals.get(slot, 0.0) / SHAKE_TIME, 0.0, 1.0))"],
	["ui/ability_bar.gd", "if reduced_motion or _refusals.get(slot, 0.0) <= 0.0:"],
	["ui/aim_reticle.gd", "if reduced_motion or _shake_left <= 0.0:"],
	["ui/heft_dial.gd", "FlashGuard.info(_flash / FLASH_SECONDS)"],
	["game.gd", "AbilityBar.reduced_motion = on"],
	["game.gd", "AimReticle.reduced_motion = on"],
	["combat/gap_net.gd", "FlashGuard.rate(CRACKLE_RATE + CRACKLE_RATE_GAIN * t)"],
	["combat/gap_net.gd", "* CRACKLE_SHAKE * t * EnemyMotion.motion_scale"],
	["world/event_view.gd", "FlashGuard.spike(0.4, 0.4 + (pulse * 2.4 if armed else 0.0))"],
	["world/event_view.gd", "FlashGuard.spike(0.3 + model.progress() * 2.4, 0.3 + model.progress() * 4.0 * (0.6 + 0.4 * pulse))"],
	["world/event_view.gd", "FlashGuard.spike(1.2, 1.2 + pulse * 2.0)"],
	["world/radio_cache.gd", "_lamp.visible = FlashGuard.blink(fmod(_age, BLINK) < BLINK * 0.5)"],
	["ui/reward_view.gd", "var amp := (1.5 + 11.0 * p * p) * (0.0 if reduced_motion else 1.0)"],
	["ui/reward_view.gd", "sin(t * w * 0.8) * 0.06 * p * (0.0 if reduced_motion else 1.0)"],
	["ui/moss_bubble.gd", "if reduced_motion:\n\t\tshake = Vector2.ZERO"],
	["ui/moss_bubble.gd", "var wag := 0.0 if reduced_motion else"],
	["ui/class_card.gd", "rotation = 0.0 if reduced_motion else sin(_shake * 70.0)"],
	["presentation/pilot_antics.gd", "* 0.035 * growl * (0.0 if reduced_motion else 1.0)"],
	["ui/class_preview.gd", "(0.0 if reduced_motion else 0.25 * sin(t * 40.0))"],
	["ui/class_preview.gd", "if thrown >= 1.0 and not reduced_motion else 0.0"],
	["game.gd", "RewardView.reduced_motion = on"],
	["game.gd", "MossBubble.reduced_motion = on"],
	["game.gd", "ClassCard.reduced_motion = on"],
	["game.gd", "PilotAntics.reduced_motion = on"],
	["game.gd", "ClassPreview.reduced_motion = on"],
	["combat/sticky.gd", "FlashGuard.rate(lerpf(1.2, 2.5, urgency))"],
	["combat/sticky.gd", "FlashGuard.spike(rest_e, base_e * wave)"],
	["boss/weak_part.gd", "FlashGuard.rate(SHUTTER_PULSE_HZ)"],
	["boss/weak_part.gd", "FlashGuard.spike(NOTCH_ENERGY, energy)"],
	["build/reward_gates.gd", "FlashGuard.spike(rest_e, lerpf(rest_e, peak_e, hum))"],
	["boss/mind_dress.gd", "FlashGuard.spike(e, e * (1.0 + amp * wave))"],
	["boss/mind_dress.gd", "FlashGuard.spike(ie, ie * (1.0 + amp * wave))"],
	["boss/waking_dress.gd", "EnemyBossCraft.FlashGuard.spike(base_e, base_e * (1.0 + amp * wave))"],
	["boss/requisition.gd", "FlashGuard.spike(cap_energy, cap_energy * (1.0 + amp * pulse))"],
	["boss/requisition.gd", "FlashGuard.spike(f_energy, f_energy * (1.0 + amp * pulse))"],
	["boss/requisition.gd", "FlashGuard.spike(c_energy, c_energy * (1.0 + amp * pulse))"],
	["world/relay_stake.gd", "FlashGuard.spike(0.3 + 0.5 * float(relay.stakes), glow)"],
	["world/relay_stake.gd", "FlashGuard.rate(1.0)"],
	["world/relay_stake.gd", "FlashGuard.spike((1.5 + 1.1 * prog) * 0.7, peak)"],
	["core/beacon.gd", "FlashGuard.spike(0.5, 0.5 + f * 6.0)"],
	["world/bet_crate.gd", "FlashGuard.rate(2.0)"],
	["world/bet_crate.gd", "FlashGuard.spike(1.5, 1.5 + 0.9 * wave)"],
	["world/travel_device.gd", "FlashGuard.spike(1.1, 1.4 if calm else 1.1 + 0.4 * wave)"],
	["world/ambush_altar.gd", "FlashGuard.rate(1.2)"],
	["world/ambush_altar.gd", "FlashGuard.spike(1.3, 1.3 + 0.9 * wave)"],
	["world/rescue_site.gd", "FlashGuard.spike(0.6, 1.2 + fill * 2.0)"],
	["presentation/arena_bowl_dress.gd", "FlashGuard.spike(energy, energy * (1.0 + amp * wave))"],
]

# Scripts whose static `reduced_motion` Game.set_reduced_motion must reach (check 12b).
const MOTION_STATICS := ["ui/reward_view.gd", "ui/moss_bubble.gd", "ui/class_card.gd", "presentation/pilot_antics.gd", "ui/class_preview.gd"]

# "file:symbol" -> [line that must still exist, file holding the guard it leans on ("" if none),
# guard snippet that must still exist there, reason]. A changed line or a lost guard fails.
const EXEMPT := {
	"chaser.gd:_material.emission_energy_multiplier": ["PLATE_GLOW_LIVE * swing", "combat/enemy.gd", "const PULSE_HZ := 2.0",
		"plate pulse: 2 Hz at 14% depth, under the 3 Hz cap (check 03 pins both)"],
	"deflector.gd:_rim_material.emission_energy_multiplier": ["PLATE_GLOW_LIVE * swing", "combat/enemy.gd", "const PULSE_HZ := 2.0",
		"same plate pulse as the chaser's"],
	"enemy.gd:(mat as StandardMaterial3D).emission_energy_multiplier": ["PLATE_GLOW_LIVE * swing", "combat/enemy.gd", "const PULSE_DEPTH := 0.14",
		"same plate pulse, the will_break rim"],
	"warden_look.gd:_seam_material.emission_energy_multiplier": ["lerpf(POSTURE_SEAM_GLOW_MIN, POSTURE_SEAM_GLOW_MAX", "",
		"", "a slow meter of the guard (1.0 to 2.6), no clock term, so it cannot strobe"],
	"sluice_valves.gd:mat.emission_energy_multiplier": ["0.25 + 0.55 * clampf(", "",
		"", "a slow meter of valve refill (0.25 to 0.80), no clock term, so it cannot strobe"],
	"companion_body.gd:mat.emission_energy_multiplier": ["* (1.6 if blink else 1.0)", "presentation/companion_body.gd", "not FlashGuard.on and fill >= 1.0",
		"the halo's 2 Hz blink is switched off in the line above when the toggle is on"],
	"linker.gd:_cable_material.emission_energy_multiplier": ["PLATE_GLOW_LIVE if on else 0.0", "",
		"", "a steady cable glow; it changes only when the cable goes live or dark"],
	"requisition.gd:mat.emission_energy_multiplier": ["2.5 * glow", "boss/boss.gd", "glow *= FlashGuard.spike(0.5, 1.0)",
		"the crane warning ramps up once and boss.gd damps its peak before passing it to the magnet"],
	"boss_model.gd:own.emission_energy_multiplier": ["emission_energy_multiplier = energy", "boss/boss.gd", "glow *= FlashGuard.spike(0.5, 1.0)",
		"the model receives the same damped magnet energy through signal_glow"],
	"jolt_layer.gd:flash()": ["flash()", "combat/enemy.gd", "FlashGuard.spike(0.0, light * 2.0 * _hit_profile.y)",
		"calls Enemy.flash, whose emission peak is capped in _paint_flash"],
	"combat.gd:exposure tint": ["set_shader_parameter(\"tint\", Palette.ANCIENT)", "",
		"", "the exposure mark's tint is set once; its alpha is a fade-out, not a flash"],
	"cutting_torch.gd:glow": ["ActiveFx.peak(GLOW_COLD.lerp(COLOR, hot))", "combat/actives/active_fx.gd", "FlashGuard.info",
		"drawn through ActiveFx.peak, which scales by FlashGuard.info (active_flashes_test covers it)"],
	"warden_look.gd:_glow()": ["static func _glow(color: Color, energy: float) -> StandardMaterial3D:", "",
		"", "a material constructor; the seam, core and body glows it builds are guarded or exempt above"],
	"hero_assets.gd:tool.emission_energy_multiplier": ["lit * 2.0", "", "",
		"a slow meter of warden charge (0.0 to 2.0), no clock term, so it cannot strobe"],
	"crew_fitter.gd:_seam_material.emission_energy_multiplier": ["_seam_material.emission_energy_multiplier = energy", "combat/crew_fitter.gd",
		"lerpf(SEAM_LIT, SEAM_SEALING", "a slow meter of fitting progress, no clock term, so it cannot strobe"],
	"elite_affixes.gd:paint.emission_energy_multiplier": ["_spike(energy * 0.65, energy + rank_energy(tier)", "combat/elite_affixes.gd",
		"static func _spike(", "delegates to _spike(), which applies FLASH_SPIKE_SHARE when flash_guarded is passed from Enemy"],
}

var _t := T.new("flash_comfort_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


static func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


static func _scripts(dir: String) -> Array:
	var out := []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			out.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + sub + "/"))
	return out


static func _resolve_local(rhs: String, local_defs: Dictionary) -> String:
	var ident := RegEx.create_from_string("\\b([A-Za-z_]\\w*)\\b")
	var frontier := rhs
	var expanded := rhs
	var seen := {}
	for _hop in 3:
		var next_parts := []
		for m in ident.search_all(frontier):
			var name := m.get_string(1)
			if seen.has(name) or not local_defs.has(name):
				continue
			seen[name] = true
			var def := String(local_defs[name])
			expanded += " " + def
			next_parts.append(def)
		if next_parts.is_empty():
			break
		frontier = " ".join(next_parts)
	return expanded


# "file:lvalue" of every time-varying brightness assignment that skips FlashGuard.
static func _unguarded(dirs: Array) -> Array:
	var out := []
	var assign := RegEx.create_from_string(ASSIGN)
	var varying := RegEx.create_from_string(TIME_VARYING)
	var func_re := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+")
	var var_re := RegEx.create_from_string("^\\s*var\\s+([A-Za-z_]\\w*)\\s*(?::[^=]*)?=\\s*(.+)$")
	var set_re := RegEx.create_from_string("^\\s*([A-Za-z_]\\w*)\\s*(?:\\+|-|\\*|\\/)?=\\s*(.+)$")
	var pure_cmp := RegEx.create_from_string("^\\s*[\\w.]+\\s*(?:==|!=)\\s*[\\w.]+\\s*$")
	for dir in dirs:
		for path in _scripts(dir):
			var local_defs := {}
			for line in _text(path).split("\n"):
				if func_re.search(line) != null:
					local_defs.clear()
					continue
				var vm := var_re.search(line)
				if vm != null:
					var vname := vm.get_string(1)
					var vrhs := vm.get_string(2)
					if pure_cmp.search(vrhs) == null:
						local_defs[vname] = vrhs
				else:
					var sm := set_re.search(line)
					if sm != null and local_defs.has(sm.get_string(1)):
						var sname := sm.get_string(1)
						var srhs := sm.get_string(2)
						if pure_cmp.search(srhs) == null:
							local_defs[sname] = String(local_defs[sname]) + " " + srhs
				var m := assign.search(line)
				if m == null:
					continue
				var resolved := _resolve_local(line.substr(line.find("=") + 1), local_defs)
				if line.contains("FlashGuard.") or resolved.contains("FlashGuard."):
					continue
				if varying.search(resolved) != null:
					out.append("%s:%s" % [path.get_file(), m.get_string(1).strip_edges()])
	return out


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Upward crossings of the series through its midpoint.
static func _cycles(series: Array) -> int:
	var lo: float = series.min()
	var hi: float = series.max()
	var mid := (lo + hi) * 0.5
	var n := 0
	for i in range(1, series.size()):
		if series[i - 1] < mid and series[i] >= mid:
			n += 1
	return n


func _run() -> void:
	FlashGuard.on = false
	# --- The source scan ---------------------------------------------------------------
	var missing := []
	for site in SITES:
		if not _text(SRC + site[0]).contains(site[1]):
			missing.append("%s: %s" % [site[0], site[1]])
	_t.eq("01 every guarded site still holds its guard", missing, [])

	var flagged := _unguarded(SCAN_DIRS)
	var unlisted := flagged.filter(func(key): return not EXEMPT.has(key))
	_t.eq("02 no time-varying brightness skips FlashGuard unless EXEMPT says why", unlisted, [])
	_t.check("02b the scan sees the plate pulses and the posture seam", flagged.has("chaser.gd:_material.emission_energy_multiplier")
		and flagged.has("warden_look.gd:_seam_material.emission_energy_multiplier"), str(flagged))
	var stale := []
	for key in EXEMPT:
		var row: Array = EXEMPT[key]
		var file := String(key).split(":")[0]
		var found := false
		for path in _scripts(SRC):
			if path.get_file() == file and _text(path).contains(row[0]):
				found = true
		if not found:
			stale.append("%s: line gone: %s" % [key, row[0]])
		if row[1] != "" and not _text(SRC + row[1]).contains(row[2]):
			stale.append("%s: guard gone: %s in %s" % [key, row[2], row[1]])
		if String(row[3]).is_empty():
			stale.append("%s: no reason" % key)
	_t.eq("02c every EXEMPT line and the guard it leans on still exist", stale, [])
	_t.check("03 the plate pulse stays under the 3 Hz cap and gentle", Enemy.PULSE_HZ <= 1.0 / FlashGuard.MIN_PERIOD and Enemy.PULSE_DEPTH <= 0.2,
		"%s Hz %s deep" % [Enemy.PULSE_HZ, Enemy.PULSE_DEPTH])

	# --- The runtime part ---------------------------------------------------------------
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(2)
	await _sim(0.5)
	var combat = _game.combat

	# The splitter pod's seam blink: burn held at ~1 by a huge warn_seconds, a second of fuse sampled.
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	var pod = combat.spawn_enemy("splitter_pod", _game.ctx.terrain.drop_point(spawn.x + 6.0, spawn.z, 1.0))
	pod.set_physics_process(false)
	pod.warn_seconds = 1000.0
	pod.phase = Pod.Phase.WARN
	var rest: float = pod._glow.emission_energy_multiplier
	var off := []
	var on := []
	for state in [false, true]:
		FlashGuard.on = state
		var series := []
		for i in 480:
			pod._t = 999.0 + i / 480.0
			pod._pose()
			series.append(pod._glow.emission_energy_multiplier)
		(on if state else off).assign(series)
	FlashGuard.on = false
	_t.check("04 off: the pod blinks faster than 3 Hz (%d cycles in a second)" % _cycles(off), _cycles(off) >= 9)
	_t.check("05 on: the pod blinks at 3 Hz or slower (%d cycles)" % _cycles(on), _cycles(on) <= 3)
	_t.check("05b on: the pod's seam spike is smaller than off", (on.max() - on.min()) < (off.max() - off.min()) * 0.5 and on.max() < off.max(),
		"%s vs %s" % [on.max(), off.max()])
	_t.check("05c the pod rested at a real glow", rest > 0.0)

	# The gap net's crackle: a live net held mid wind-up, sampled over a second of clock.
	var gap = combat.spawn_enemy("gap_net", _game.ctx.terrain.drop_point(spawn.x + 10.0, spawn.z, 1.0))
	await _sim(0.2)
	gap.set_physics_process(false)
	gap.warn_seconds = 1000.0
	gap.phase = GapNet.Phase.WARN
	var gap_mats := {false: [], true: []}
	for state in [false, true]:
		FlashGuard.on = state
		for i in 480:
			gap._t = 900.0 + i / 480.0
			gap._pose()
			for net in gap.nets:
				if net["live"] and is_instance_valid(net["mesh"]) and net["mesh"].get_child_count() > 0:
					gap_mats[state].append(1.0 if (net["mesh"].get_child(0) as MeshInstance3D).material_override == gap._mat_live else 0.0)
					break
	FlashGuard.on = false
	_t.check("06b the gap net has a live net to sample", gap_mats[false].size() == 480, str(gap_mats[false].size()))
	_t.check("06c off: the crackle strobes faster than 3 Hz (%d cycles)" % _cycles(gap_mats[false]), _cycles(gap_mats[false]) >= 9)
	_t.check("06d on: the crackle beats at 3 Hz or slower (%d cycles)" % _cycles(gap_mats[true]), _cycles(gap_mats[true]) <= 3)
	EnemyMotion.motion_scale = 0.0
	var still := true
	for i in 20:
		gap._t = 999.0 + i * 0.013
		gap._pose()
		for net in gap.nets:
			if net["live"] and is_instance_valid(net["mesh"]) and not (net["mesh"].global_position as Vector3).is_equal_approx(net["origin"]):
				still = false
	EnemyMotion.motion_scale = 1.0
	_t.check("06e Reduced motion: the net holds still through the wind-up", still)

	# The Kest fuse: loaded and not ready, so it blinks; sampled over a second of clock.
	var ult = combat.ultimate
	ult.set_physics_process(false)
	_t.check("06 the ultimate is the Kest kit", ult.has_method("kest_cage_state"))
	combat._line_load = {"id": "probe", "left": 999.0}
	var fuse := {false: [], true: []}
	for state in [false, true]:
		FlashGuard.on = state
		for i in 16:
			ult._clock = i * 0.0625
			fuse[state].append(float(ult.kest_cage_state()["fuse_glow"]))
	FlashGuard.on = false
	_t.check("07 off: the fuse blinks between 0 and 1", fuse[false].has(0.0) and fuse[false].has(1.0), str(fuse[false]))
	_t.check("08 on: the fuse holds steady at 1", fuse[true].all(func(v): return v == 1.0), str(fuse[true]))

	# The two UI shakes follow Reduced motion, and the refusal flash follows Reduce flashes.
	var bar := AbilityBar.new()
	bar.refuse("line")
	bar._clock = 0.01
	var reticle := AimReticle.new()
	reticle._shake_left = 0.2
	reticle._shake_clock = 0.01
	AbilityBar.reduced_motion = false
	AimReticle.reduced_motion = false
	_t.check("09 off: a refusal and a dry fire shake", bar.shake_offset("line") != Vector2.ZERO and reticle.shake_offset() != Vector2.ZERO)
	AbilityBar.reduced_motion = true
	AimReticle.reduced_motion = true
	_t.check("10 Reduced motion: neither shakes", bar.shake_offset("line") == Vector2.ZERO and reticle.shake_offset() == Vector2.ZERO)
	AbilityBar.reduced_motion = false
	AimReticle.reduced_motion = false
	var full_alpha := bar.flash_color("line").a
	FlashGuard.on = true
	var dim_alpha := bar.flash_color("line").a
	FlashGuard.on = false
	_t.check("11 Reduce flashes: the refusal wash keeps INFO_SHARE of its alpha", full_alpha > 0.0 and is_equal_approx(dim_alpha, full_alpha * FlashGuard.INFO_SHARE),
		"%s -> %s" % [full_alpha, dim_alpha])
	_t.check("12 Game.set_reduced_motion reaches both", _set_reaches_ui())
	_t.check("12b Game.set_reduced_motion reaches every new reduced_motion static", _set_reaches_statics())
	bar.free()
	reticle.free()
	_probe_sticky_and_world_comfort()
	await process_frame
	quit(_t.verdict())


func _probe_sticky_and_world_comfort() -> void:
	# Sticky off-tree safety, collar mesh caching, chirp <= 3.0 Hz, FlashGuard & MotionPrefs.
	Sticky.reset_for_tests()
	var m_a := Sticky.build_led_collar_mesh(false)
	var m_b := Sticky.build_led_collar_mesh(false)
	_t.check("13 Sticky caches build_led_collar_mesh(false)", m_a != null and m_a == m_b)
	Sticky.reset_for_tests()
	var m_c := Sticky.build_led_collar_mesh(false)
	_t.check("13b Sticky.reset_for_tests clears collar cache", m_c != null and m_c != m_a)

	var off_tree := Sticky.new()
	var c_drop := off_tree.drop(Vector3(1.0, 0.5, 2.0), 10.0, 2.0, 1.2, 0.1)
	var c_throw := off_tree.throw(Vector3.ZERO, Vector3(3.0, 0.0, 0.0), 10.0, 2.0, 1.2, false)
	off_tree.step(0.01, null, [])
	_t.check("14 Sticky drop/throw/step off-tree places nodes safely",
		(c_drop["node"] as Node3D).position.is_equal_approx(c_drop["pos"])
		and c_throw.has("led_mat"))
	off_tree.clear()
	off_tree.free()

	# Chirp check: sample full 1.2s fuse at 240 Hz; instantaneous freq must stay <= 2.5 Hz (<= 3 cycles/s).
	var chirp := Sticky.new()
	root.add_child(chirp)
	var sample_dt := 1.0 / 240.0
	var tail_off := []
	var tail_on := []
	for state in [false, true]:
		FlashGuard.on = state
		var sc := chirp.drop(Vector3.ZERO, 10.0, 2.0, 1.25, 0.0)
		for step_i in 300:
			chirp.step(sample_dt, null, [])
			if step_i >= 60:
				var mat := sc["led_mat"] as StandardMaterial3D
				(tail_on if state else tail_off).append(mat.emission_energy_multiplier)
		chirp.clear()
	FlashGuard.on = false
	_t.check("15 Sticky LED pulse stays <= 3 Hz through detonation (%d cycles in final 1.0s)" % _cycles(tail_off),
		_cycles(tail_off) <= 3, str(_cycles(tail_off)))
	_t.check("15b FlashGuard damps Sticky LED spike swing",
		(tail_on.max() - tail_on.min()) < (tail_off.max() - tail_off.min()) * 0.5)

	MotionPrefs.reduced_motion = true
	var calm_c := chirp.drop(Vector3.ZERO, 10.0, 2.0, 1.2, 0.0)
	var calm_ok := true
	for _i in 30:
		chirp.step(0.02, null, [])
		var u := clampf(1.0 - float(calm_c["fuse"]) / float(calm_c["fuse_max"]), 0.0, 1.0)
		var want_e := lerpf(1.4, 2.6, u) * 0.62
		var got_e := (calm_c["led_mat"] as StandardMaterial3D).emission_energy_multiplier
		if not is_zero_approx(float(calm_c.get("led_phase", 0.0))) or not is_equal_approx(got_e, want_e):
			calm_ok = false
	MotionPrefs.reduced_motion = false
	chirp.clear()
	chirp.free()
	_t.check("15c MotionPrefs.reduced_motion freezes Sticky LED phase", calm_ok)

	# WeakPart OPEN pulse under FlashGuard and reduced_motion.
	var wp := WeakPart.new()
	root.add_child(wp)
	wp.setup("probe", Vector3.BACK)
	wp.set_state(WeakPoints.OPEN)
	wp._clock = 0.25 / WeakPart.SHUTTER_PULSE_HZ
	FlashGuard.on = false
	wp._process(0.0)
	var wp_off := wp._notch_material.emission_energy_multiplier
	FlashGuard.on = true
	wp._process(0.0)
	var wp_on := wp._notch_material.emission_energy_multiplier
	FlashGuard.on = false
	MotionPrefs.reduced_motion = true
	wp._process(0.05)
	var wp_calm := wp._notch_material.emission_energy_multiplier
	MotionPrefs.reduced_motion = false
	wp.free()
	_t.check("16 WeakPart OPEN pulse damped by FlashGuard and frozen by reduced_motion",
		wp_on < wp_off and is_equal_approx(wp_calm, WeakPart.NOTCH_ENERGY),
		"off=%s on=%s calm=%s" % [wp_off, wp_on, wp_calm])

	# RewardGates strip_mat under FlashGuard and reduced_motion.
	var terrain := _ComfortFlatTerrain.new()
	var gates := RewardGates.new()
	root.add_child(gates)
	gates.setup(terrain)
	gates.open(["impact_driver"], Vector3(0.0, 0.0, 20.0), Vector3.FORWARD)
	gates._gates[0].set_meta("phase", 0.0)
	gates._spin = (PI * 0.5) / 2.4
	var strip_mat := gates._gates[0].get_meta("strip_mat") as StandardMaterial3D
	FlashGuard.on = false
	gates._process(0.0)
	var rg_off := strip_mat.emission_energy_multiplier
	FlashGuard.on = true
	gates._process(0.0)
	var rg_on := strip_mat.emission_energy_multiplier
	FlashGuard.on = false
	MotionPrefs.reduced_motion = true
	gates._process(0.0)
	var rg_calm := strip_mat.emission_energy_multiplier
	MotionPrefs.reduced_motion = false
	gates.queue_free()
	_t.check("17 RewardGates strip pulse damped by FlashGuard and steady under reduced_motion",
		rg_on < rg_off and is_equal_approx(rg_calm, 1.7),
		"off=%s on=%s calm=%s" % [rg_off, rg_on, rg_calm])

	# Beacon progress glow under FlashGuard.
	var beacon := Beacon.new()
	root.add_child(beacon)
	beacon.setup()
	beacon.place(Vector3.ZERO, 10.0, 5.0)
	FlashGuard.on = false
	beacon.show_progress(10.0)
	var b_off := beacon._core_material.emission_energy_multiplier
	beacon.show_progress(0.0)
	FlashGuard.on = true
	beacon.show_progress(10.0)
	var b_on := beacon._core_material.emission_energy_multiplier
	FlashGuard.on = false
	beacon.free()
	_t.check("18 Beacon progress peak damped by FlashGuard", b_on < b_off, "off=%s on=%s" % [b_off, b_on])

	# World devices: RelayStake, BetCrate, TravelDevice, AmbushAltar.
	var ctx := _ComfortFakeCtx.new()
	var relay := RelayStake.new()
	relay.ctx = ctx
	var fake_relay := _ComfortFakeRelay.new()
	fake_relay._charging = true
	fake_relay._progress = 1.0
	relay.relay = fake_relay
	root.add_child(relay)
	relay.build()
	relay._clock = 0.25
	FlashGuard.on = false
	relay.tick(0.0)
	var rs_off := relay._beacon_mat.emission_energy_multiplier
	FlashGuard.on = true
	relay.tick(0.0)
	var rs_on := relay._beacon_mat.emission_energy_multiplier
	FlashGuard.on = false
	relay.free()
	_t.check("19 RelayStake beacon pulse damped by FlashGuard", rs_on < rs_off, "off=%s on=%s" % [rs_off, rs_on])

	var bet := BetCrate.new()
	bet.ctx = ctx
	root.add_child(bet)
	bet.build()
	bet.rolling = true
	bet._clock = 0.125
	FlashGuard.on = false
	bet._sync_state_visuals()
	var bc_off := bet._beacon_mat.emission_energy_multiplier
	FlashGuard.on = true
	bet._sync_state_visuals()
	var bc_on := bet._beacon_mat.emission_energy_multiplier
	FlashGuard.on = false
	bet.free()
	_t.check("20 BetCrate active pulse damped by FlashGuard", bc_on < bc_off, "off=%s on=%s" % [bc_off, bc_on])

	var travel := TravelDevice.new()
	travel.ctx = ctx
	travel.roll = _ComfortFakeRoll.new()
	root.add_child(travel)
	travel.build()
	travel._clock = 0.25 / 0.65
	FlashGuard.on = false
	travel._sync_state_visuals()
	var td_off := travel._beacon_mat.emission_energy_multiplier
	FlashGuard.on = true
	travel._sync_state_visuals()
	var td_on := travel._beacon_mat.emission_energy_multiplier
	FlashGuard.on = false
	travel.free()
	_t.check("21 TravelDevice armed beacon damped by FlashGuard", td_on < td_off, "off=%s on=%s" % [td_off, td_on])

	var altar := AmbushAltar.new()
	altar.ctx = ctx
	root.add_child(altar)
	altar.build()
	altar.running = true
	altar._clock = 0.25 / 1.2
	FlashGuard.on = false
	altar._sync_state_visuals()
	var aa_off := altar._beacon_mat.emission_energy_multiplier
	FlashGuard.on = true
	altar._sync_state_visuals()
	var aa_on := altar._beacon_mat.emission_energy_multiplier
	FlashGuard.on = false
	altar.free()
	_t.check("22 AmbushAltar active ring damped by FlashGuard", aa_on < aa_off, "off=%s on=%s" % [aa_off, aa_on])

	# MindDress & WakingDress phase energy under FlashGuard.
	var md := MindDress.new()
	md._open = true
	md._phase = 3
	md._clock = 0.25 / 1.35
	md._crown_conduit_mat = StandardMaterial3D.new()
	FlashGuard.on = false
	md._step_phase_visuals(0.0)
	var md_off := md._crown_conduit_mat.emission_energy_multiplier
	FlashGuard.on = true
	md._step_phase_visuals(0.0)
	var md_on := md._crown_conduit_mat.emission_energy_multiplier
	FlashGuard.on = false
	md.free()
	_t.check("23 MindDress crown conduit damped by FlashGuard", md_on < md_off, "off=%s on=%s" % [md_off, md_on])

	var wd := WakingDress.new()
	wd._open = true
	wd._phase = 3
	wd._clock = 0.25 / 1.4
	wd._shroud_core_mat = StandardMaterial3D.new()
	wd.module = _ComfortFakeMod.new()
	FlashGuard.on = false
	wd._step_phase_visuals(_ComfortFakeWarden.new(), 0.0)
	var wd_off := wd._shroud_core_mat.emission_energy_multiplier
	FlashGuard.on = true
	wd._step_phase_visuals(_ComfortFakeWarden.new(), 0.0)
	var wd_on := wd._shroud_core_mat.emission_energy_multiplier
	FlashGuard.on = false
	wd.free()
	_t.check("24 WakingDress shroud core damped by FlashGuard", wd_on < wd_off, "off=%s on=%s" % [wd_off, wd_on])


class _ComfortFlatTerrain extends RefCounted:
	var stage := 1
	func height(_x: float, _z: float) -> float:
		return 0.0
	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, lift, z)


class _ComfortFakeRelay extends RefCounted:
	var stakes := 0
	var _charging := false
	var _progress := 0.0
	func charging() -> bool:
		return _charging
	func progress() -> float:
		return _progress


class _ComfortFakeRoll extends RefCounted:
	var heading := Vector3.FORWARD
	var length := 14.0
	var half_width := 2.4
	var mouth_radius := 2.6
	var mouth := Vector3.ZERO


class _ComfortFakeRun extends RefCounted:
	var bonus_cores := 2


class _ComfortFakeCtx extends RefCounted:
	var run := _ComfortFakeRun.new()
	var terrain := _ComfortFlatTerrain.new()
	var spawner = null
	var calm := false


class _ComfortFakeMod extends RefCounted:
	var phase := 3


class _ComfortFakeWarden extends RefCounted:
	func chunks_left() -> int:
		return 1


func _set_reaches_ui() -> bool:
	var saved: bool = AbilityBar.reduced_motion
	_game.set_reduced_motion(true)
	var ok: bool = AbilityBar.reduced_motion and AimReticle.reduced_motion
	_game.set_reduced_motion(saved)
	return ok and not AbilityBar.reduced_motion and not AimReticle.reduced_motion


func _set_reaches_statics() -> bool:
	var scripts := []
	for file in MOTION_STATICS:
		scripts.append(load(SRC + file))
	_game.set_reduced_motion(true)
	var on_all: bool = scripts.all(func(sc): return sc.reduced_motion)
	_game.set_reduced_motion(false)
	return on_all and scripts.all(func(sc): return not sc.reduced_motion)
