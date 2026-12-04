extends RefCounted

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const SourceScan := preload("res://tests/support/source_scan.gd")

const SRC := "res://src/"
const SCAN_DIRS := ["res://src/combat/", "res://src/presentation/", "res://src/world/", "res://src/ui/"]
const TIME_VARYING := "sin\\(|cos\\(|_clock|\\b_t\\b|lerpf\\(|\\.lerp\\(|_flash|pulse|swing|delta|progress|blink|fraction|level|value|charge|\\bage\\b|TIME"
const ASSIGN := "^\\s*(.*?(?:emission_energy_multiplier|light_energy|flash_color))\\s*=[^=]"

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
	["ui/ability_bar.gd", "if Comfort.reduced_motion or _refusals.get(slot, 0.0) <= 0.0:"],
	["ui/aim_reticle.gd", "if Comfort.reduced_motion or _shake_left <= 0.0:"],
	["ui/heft_dial.gd", "FlashGuard.info(_flash / FLASH_SECONDS)"],
	["presentation/display.gd", "Comfort.reduced_motion = on"],
	["combat/gap_net.gd", "FlashGuard.rate(CRACKLE_RATE + CRACKLE_RATE_GAIN * t)"],
	["combat/gap_net.gd", "* CRACKLE_SHAKE * t * Comfort.motion_scale()"],
	["world/event_view.gd", "FlashGuard.spike(0.4, 0.4 + (pulse * 2.4 if armed else 0.0))"],
	["world/event_view.gd", "FlashGuard.spike(0.3 + model.progress() * 2.4, 0.3 + model.progress() * 4.0 * (0.6 + 0.4 * pulse))"],
	["world/event_view.gd", "FlashGuard.spike(1.2, 1.2 + pulse * 2.0)"],
	["world/radio_cache.gd", "_lamp.visible = FlashGuard.blink(fmod(_age, BLINK) < BLINK * 0.5)"],
	["ui/reward_view.gd", "var amp := (1.5 + 11.0 * p * p) * (0.0 if Comfort.reduced_motion else 1.0)"],
	["ui/reward_view.gd", "sin(t * w * 0.8) * 0.06 * p * (0.0 if Comfort.reduced_motion else 1.0)"],
	["ui/moss_bubble.gd", "if Comfort.reduced_motion:\n\t\tshake = Vector2.ZERO"],
	["ui/moss_bubble.gd", "var wag := 0.0 if Comfort.reduced_motion else"],
	["ui/class_card.gd", "rotation = 0.0 if Comfort.reduced_motion else sin(_shake * 70.0)"],
	["presentation/pilot_antics.gd", "* 0.035 * growl * (0.0 if Comfort.reduced_motion else 1.0)"],
	["ui/class_preview.gd", "(0.0 if Comfort.reduced_motion else 0.25 * sin(t * 40.0))"],
	["ui/class_preview.gd", "if thrown >= 1.0 and not Comfort.reduced_motion else 0.0"],
]

const EXEMPT := {
	"chaser.gd:_material.emission_energy_multiplier": ["PLATE_GLOW_LIVE * swing", "combat/enemy.gd", "const PULSE_HZ := 2.0",
		"plate pulse: 2 Hz at 14% depth, under the 3 Hz cap (check 03 pins both)"],
	"deflector.gd:_rim_material.emission_energy_multiplier": ["PLATE_GLOW_LIVE * swing", "combat/enemy.gd", "const PULSE_HZ := 2.0",
		"same plate pulse as the chaser's"],
	"enemy.gd:(mat as StandardMaterial3D).emission_energy_multiplier": ["PLATE_GLOW_LIVE * swing", "combat/enemy.gd", "const PULSE_DEPTH := 0.14",
		"same plate pulse, the will_break rim"],
	"warden_look.gd:_seam_material.emission_energy_multiplier": ["lerpf(POSTURE_SEAM_GLOW_MIN, POSTURE_SEAM_GLOW_MAX", "",
		"", "a slow meter of the guard (1.0 to 2.6), no clock term, so it cannot strobe"],
	"companion_body.gd:mat.emission_energy_multiplier": ["* (1.6 if blink else 1.0)", "presentation/companion_body.gd", "not FlashGuard.on and fill >= 1.0",
		"the halo's 2 Hz blink is switched off in the line above when the toggle is on"],
	"linker.gd:_cable_material.emission_energy_multiplier": ["PLATE_GLOW_LIVE if on else 0.0", "",
		"", "a steady cable glow; it changes only when the cable goes live or dark"],
	"requisition.gd:mat.emission_energy_multiplier": ["2.5 * glow", "boss/boss.gd", "FlashGuard.rate(4.0)",
		"glow comes from boss.gd's hazard warn pulse, whose rate is capped there"],
	"boss_model.gd:own.emission_energy_multiplier": ["emission_energy_multiplier = energy", "boss/boss.gd", "FlashGuard.rate(4.0)",
		"signal_glow's energy is the same guarded boss.gd warn pulse"],
	"jolt_layer.gd:flash()": ["flash()", "combat/enemy.gd", "FlashGuard.spike(0.0, _flash * 2.0)",
		"calls Enemy.flash, whose draw is guarded in _update_flash"],
	"combat.gd:exposure tint": ["set_shader_parameter(\"tint\", Palette.ANCIENT)", "",
		"", "the exposure mark's tint is set once; its alpha is a fade-out, not a flash"],
	"cutting_torch.gd:glow": ["FlashGuard.peak(GLOW_COLD.lerp(COLOR, hot))", "core/flash_guard.gd", "return Color(color, info(color.a))",
		"drawn through FlashGuard.peak, which scales by FlashGuard.info (active_flashes_test covers it)"],
	"warden_look.gd:_glow()": ["static func _glow(color: Color, energy: float) -> StandardMaterial3D:", "",
		"", "a material constructor; the seam, core and body glows it builds are guarded or exempt above"],
}


static func _unguarded(t, dirs: Array) -> Array:
	var out := []
	var assign := RegEx.create_from_string(ASSIGN)
	var varying := RegEx.create_from_string(TIME_VARYING)
	var texts := SourceScan.sources(t, dirs)
	for path in texts:
		for line in String(texts[path]).split("\n"):
			var m := assign.search(line)
			if m == null or line.contains("FlashGuard."):
				continue
			if varying.search(line.substr(line.find("=") + 1)) != null:
				out.append("%s:%s" % [path.get_file(), m.get_string(1).strip_edges()])
	return out


func run(t) -> void:
	var missing := []
	for site in SITES:
		if not SourceScan.text(t, SRC + site[0]).contains(site[1]):
			missing.append("%s: %s" % [site[0], site[1]])
	t.eq("01 every guarded site still holds its guard", missing, [])

	var flagged := _unguarded(t, SCAN_DIRS)
	var unlisted := flagged.filter(func(key): return not EXEMPT.has(key))
	t.eq("02 no time-varying brightness skips FlashGuard unless EXEMPT says why", unlisted, [])
	t.check("02b the scan sees the plate pulses and the posture seam", flagged.has("chaser.gd:_material.emission_energy_multiplier")
		and flagged.has("warden_look.gd:_seam_material.emission_energy_multiplier"), str(flagged))
	var sources := SourceScan.sources(t, [SRC])
	var stale := []
	for key in EXEMPT:
		var row: Array = EXEMPT[key]
		var file := String(key).split(":")[0]
		var found := false
		for path in sources:
			if path.get_file() == file and String(sources[path]).contains(row[0]):
				found = true
		if not found:
			stale.append("%s: line gone: %s" % [key, row[0]])
		if row[1] != "" and not SourceScan.text(t, SRC + row[1]).contains(row[2]):
			stale.append("%s: guard gone: %s in %s" % [key, row[2], row[1]])
		if String(row[3]).is_empty():
			stale.append("%s: no reason" % key)
	t.eq("02c every EXEMPT line and the guard it leans on still exist", stale, [])
	t.check("03 the plate pulse stays under the 3 Hz cap and gentle", Enemy.PULSE_HZ <= 1.0 / FlashGuard.MIN_PERIOD and Enemy.PULSE_DEPTH <= 0.2,
		"%s Hz %s deep" % [Enemy.PULSE_HZ, Enemy.PULSE_DEPTH])
