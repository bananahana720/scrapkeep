extends SceneTree

# A blow that counts lights the metal round the place it landed and draws nothing round the machine. A harder blow's
# light reaches further and is stronger, the beat makes it the strongest, and no more than three go up a second.
const T := preload("res://tests/support/t.gd")
const HitLight := preload("res://src/presentation/hit_light.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const Palette := preload("res://src/core/palette.gd")

const GONE_AFTER := HitLight.GONE_S - 0.1 + 0.005

var t := T.new("hit_light_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var machine := Node3D.new()
	root.add_child(machine)
	machine.global_position = Vector3(3.0, 1.0, -4.0)
	var light := HitLight.new()
	root.add_child(light)
	var cream := Palette.LEDGER_CREAM
	var struck := machine.global_position + Vector3(-0.6, 0.2, 0.4)
	var lift := Vector3.UP * HitLight.LIFT_M

	var beats := [ImpactLook.CONTACT.none, ImpactLook.CONTACT.hit, ImpactLook.CONTACT.heavy, ImpactLook.CONTACT.wreck]
	var strengths := []
	for beat: Dictionary in beats:
		light.clear()
		light.show_on(machine, beat, cream, 1.0, struck)
		strengths.append(light.energy())
	t.check("a harder hit's light is stronger, step by step",
		range(1, 4).all(func(i): return strengths[i] > strengths[i - 1] and strengths[i - 1] > 0.0), str(strengths))
	t.check("it stands over the place struck", light.centre().is_equal_approx(struck + lift), str(light.centre()))
	t.check("with no ball to keep clear of, no hard mark", not light.marked())
	for off: float in [HitLight.MARK_FAR_M - 1.0, 20.0]:
		light.ball_at = func() -> Vector3: return struck + Vector3(0.0, 0.0, off)
		light.clear()
		light.show_on(machine, ImpactLook.CONTACT.none, cream, 1.0, struck)
		t.check("a shot from %.0f m %s the hard mark on the place struck" % [off, "gets" if off > HitLight.MARK_FAR_M else "needs not"],
			light.marked() == (off > HitLight.MARK_FAR_M) and (not light.marked() or light.mark_centre().is_equal_approx(struck)),
			"%s %s" % [light.marked(), light.mark_centre()])
	light.step(HitLight.GONE_S)
	t.check("and the mark goes out with the light", not light.marked())
	light.ball_at = Callable()
	light.clear()
	light.show_on(machine, ImpactLook.CONTACT.wreck, cream, 1.0, struck)
	machine.global_position += Vector3(1.0, 0.0, 0.0)
	light.step(0.02)
	t.check("and rides the machine from there", light.centre().is_equal_approx(struck + lift + Vector3(1.0, 0.0, 0.0)))

	for hz in [60, 90, 120]:
		light.clear()
		light.show_on(machine, ImpactLook.CONTACT.heavy, cream)
		var full := light.energy()
		for i in roundi(0.05 * hz):
			light.step(1.0 / hz)
		var held := light.energy()
		for i in roundi(0.1 * hz):
			light.step(1.0 / hz)
		var fading := light.energy()
		for i in roundi(0.12 * hz) + 1:
			light.step(1.0 / hz)
		t.check("the light holds, fades and is out by 0.3 s at %d Hz" % hz,
			full > 0.0 and is_equal_approx(held, full) and fading > 0.0 and fading < full * 0.75 and not light.live(),
			"%.2f %.2f %.2f live %s" % [full, held, fading, light.live()])

		# Sustained fire on one machine: a blow every twentieth of a second for two seconds.
		light.clear()
		var lit := 0
		for i in hz * 2:
			if i % int(hz / 20.0) == 0:
				lit += int(light.show_on(machine, ImpactLook.CONTACT.none, cream))
			light.step(1.0 / hz)
		t.check("never more than three lights a second at %d Hz" % hz, lit >= 3 and lit <= 6, "%d in 2 s" % lit)

	light.clear()
	light.show_on(machine, ImpactLook.CONTACT.heavy, cream)
	light.step(0.1)
	var heavy := light.energy()
	t.check("as hard a hit adds nothing to the light burning", not light.show_on(machine, ImpactLook.CONTACT.heavy, cream))
	t.check("a harder one takes it over", light.show_on(machine, ImpactLook.CONTACT.wreck, cream)
		and light.energy() > heavy and light.rank() == 3)
	light.step(GONE_AFTER)
	t.check("and it goes out when the first one would have", not light.live())
	t.check("no new light inside a third of a second of the last",
		not light.show_on(machine, ImpactLook.CONTACT.wreck, cream))

	light.clear()
	light.show_on(machine, ImpactLook.CONTACT.hit, cream)
	var off_beat := light.energy()
	t.check("on the beat the light already burning turns the strongest one",
		light.flare(machine, Palette.BRASS) and light.energy() > off_beat
		and light.rank() == 3 and light.colour().is_equal_approx(Palette.BRASS))
	light.step(0.5)
	t.check("a beat with no light burning raises its own", light.flare(machine, cream) and light.rank() == 3)
	light.step(0.5)
	t.check("and it goes out", not light.live() and is_zero_approx(light.energy()))
	quit(t.verdict())
