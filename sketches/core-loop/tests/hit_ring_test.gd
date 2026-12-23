extends SceneTree

# A hit on a machine draws one ring round it, open in the middle, so the machine stays in sight while
# it breaks or flies. Strength is width and thickness. While a ring lives only a harder hit takes it.
const T := preload("res://tests/support/t.gd")
const HitRing := preload("res://src/presentation/hit_ring.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const Palette := preload("res://src/core/palette.gd")

var t := T.new("hit_ring_test")


class Machine extends Node3D:
	var radius := 0.8
	var half_height := 0.9


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var machine := Machine.new()
	root.add_child(machine)
	machine.global_position = Vector3(3.0, 1.0, -4.0)
	var ring := HitRing.new()
	root.add_child(ring)
	var wide := HitRing.half_width(machine) * 2.0
	var beats := [ImpactLook.CONTACT.none, ImpactLook.CONTACT.hit, ImpactLook.CONTACT.heavy, ImpactLook.CONTACT.wreck]
	var outer := []
	var painted := []
	for beat: Dictionary in beats:
		ring.clear()
		ring.show_on(machine, beat, Palette.LEDGER_CREAM)
		outer.append(ring.outer_m())
		painted.append(ring.outer_m() * float(beat.band))
	t.check("no hit's ring is wider than one and a half machines, the hardest two",
		outer.slice(0, 3).all(func(m): return m <= wide * 1.5 + 0.001) and outer[3] <= wide * 2.0 + 0.001, str(outer))
	t.check("the machine fits inside every blow's open middle", range(1, 4).all(func(i):
		return outer[i] * (1.0 - float(beats[i].band)) >= wide), str(outer))
	t.check("a harder hit is wider and thicker, step by step", range(1, 4).all(func(i):
		return outer[i] > outer[i - 1] and painted[i] > painted[i - 1]), "%s %s" % [outer, painted])

	for hz in [60, 90, 120]:
		ring.clear()
		ring.show_on(machine, ImpactLook.CONTACT.heavy, Palette.LEDGER_CREAM)
		var full := ring.alpha()
		for i in roundi(0.1 * hz):
			ring.step(1.0 / hz)
		var held := ring.alpha()
		for i in roundi(0.1 * hz):
			ring.step(1.0 / hz)
		var fading := ring.alpha()
		for i in roundi(0.1 * hz) + 1:
			ring.step(1.0 / hz)
		t.check("the ring is bright for a tenth of a second and gone by 0.3 s at %d Hz" % hz,
			full > 0.0 and is_equal_approx(held, full) and fading > 0.0 and fading < full * 0.75 and not ring.live(),
			"%.2f %.2f %.2f live %s" % [full, held, fading, ring.live()])

	ring.clear()
	t.check("a heavy hit takes the ring", ring.show_on(machine, ImpactLook.CONTACT.heavy, Palette.LEDGER_CREAM))
	var heavy_m := ring.outer_m()
	ring.step(0.1)
	t.check("a lighter hit inside 0.3 s gets no ring of its own", not ring.show_on(machine, ImpactLook.CONTACT.hit, Palette.ARC)
		and is_equal_approx(ring.outer_m(), heavy_m))
	t.check("nor does an equal one", not ring.show_on(machine, ImpactLook.CONTACT.heavy, Palette.ARC))
	t.check("a harder one takes it over", ring.show_on(machine, ImpactLook.CONTACT.wreck, Palette.LEDGER_CREAM)
		and ring.outer_m() > heavy_m)
	for i in 31:
		ring.step(0.01)
	t.check("once it is gone a light hit shows again", ring.show_on(machine, ImpactLook.CONTACT.none, Palette.LEDGER_CREAM))

	ring.clear()
	var struck := machine.global_position + Vector3(-0.6, 0.2, 0.4)
	ring.show_on(machine, ImpactLook.CONTACT.none, Palette.LEDGER_CREAM, 1.0, struck)
	t.check("a gun round's ring is smaller than its machine and sits where it landed",
		ring.outer_m() < wide and ring.centre().is_equal_approx(struck), "%.2f of %.2f" % [ring.outer_m(), wide])
	machine.global_position += Vector3(1.0, 0.0, 0.0)
	ring.step(0.02)
	t.check("and rides the machine from there", ring.centre().is_equal_approx(struck + Vector3(1.0, 0.0, 0.0)))
	ring.clear()
	ring.show_on(machine, ImpactLook.CONTACT.hit, Palette.LEDGER_CREAM, 1.0, struck)
	t.check("a blow's ring is round the machine, not at the point struck", ring.centre().is_equal_approx(machine.global_position))

	var other := Machine.new()
	root.add_child(other)
	var cream := Palette.LEDGER_CREAM
	ring.clear()
	ring.show_on(machine, ImpactLook.CONTACT.heavy, Palette.ARC)
	var thick := ring.band()
	var blow_m := ring.outer_m()
	t.check("the beat keeps the blow's own ring and sends a thin one out just past it",
		ring.double(machine, ImpactLook.CONTACT.heavy, cream) and is_equal_approx(ring.outer_m(), blow_m)
		and is_equal_approx(ring.band(), thick) and is_equal_approx(ring.runner_m(), blow_m * HitRing.RUNNER_FROM)
		and ring.colour().is_equal_approx(Color(cream, 1.0)), "%.2f round %.2f" % [ring.runner_m(), blow_m])
	ring.step(0.1)
	var run_m := ring.runner_m()
	t.check("the thin one opens ahead, thinner than the blow's ring", run_m > blow_m * 1.3
		and run_m * ring.runner_band() < blow_m * thick, "%.2f, band %.2f" % [run_m, ring.runner_band()])
	ring.step(HitRing.RUNNER_GONE_S - 0.1 + 0.005)
	t.check("and is gone first", ring.live() and is_zero_approx(ring.runner_m()))
	ring.step(HitRing.GONE_S)
	t.check("then the blow's ring", not ring.live())
	var thinner := []
	for off_beat: Dictionary in beats:
		ring.clear()
		ring.show_on(machine, off_beat, cream, 1.0, struck)
		var off_m := ring.outer_m() * ring.band()
		ring.double(machine, ImpactLook.CONTACT.heavy, cream)
		var on_m := ring.outer_m() * ring.band()
		if on_m < off_m or ring.runner_m() <= ring.outer_m():
			thinner.append("rank %d: %.3f off, %.3f on" % [off_beat.rank, off_m, on_m])
	t.check("on the beat is never thinner than off the beat", thinner.is_empty(), str(thinner))
	ring.clear()
	ring.reduced_motion = true
	ring.double(machine, ImpactLook.CONTACT.heavy, cream)
	ring.step(0.1)
	t.check("with reduced motion the thin ring stands just past the other",
		is_equal_approx(ring.runner_m(), ring.outer_m() * HitRing.RUNNER_FROM))
	ring.reduced_motion = false
	ring.clear()
	ring.show_on(machine, ImpactLook.CONTACT.heavy, Palette.ARC)
	ring.step(0.02)
	t.check("the next ram off the beat has no thin ring", is_zero_approx(ring.runner_m()) and is_equal_approx(ring.band(), thick))
	t.check("two rings take over from an equal ring on another machine, which keeps a thin one",
		ring.double(other, ImpactLook.CONTACT.heavy, Palette.BRASS) and ring.centre().is_equal_approx(other.global_position)
		and ring.colour().is_equal_approx(Color(Palette.BRASS, 1.0)) and ring.beside_m(machine) > 0.0)
	ring.clear()
	ring.show_on(machine, ImpactLook.CONTACT.wreck, cream)
	t.check("but not from a harder one", not ring.double(other, ImpactLook.CONTACT.heavy, cream) and ring.centre().is_equal_approx(machine.global_position))
	t.check("its own harder ring turns double at its own width", ring.double(machine, ImpactLook.CONTACT.heavy, cream)
		and ring.outer_m() > wide * 1.5 + 0.1)
	ring.clear()
	ring.show_on(machine, ImpactLook.CONTACT.hit, cream)

	machine.global_position += Vector3(2.0, 0.5, 0.0)
	ring.step(0.02)
	t.check("the ring stays round the machine while it flies", ring.centre().is_equal_approx(machine.global_position))
	ring.release(ring.centre() + Vector3(10.0, 0.0, 0.0), 3.0)
	t.check("a kill elsewhere leaves it", ring.live())
	ring.release(ring.centre() + Vector3(1.0, 0.0, 0.0), 3.0)
	t.check("a kill stamp on the same spot takes it", not ring.live())

	var crowd: Array[Machine] = []
	for i in 4:
		var one := Machine.new()
		root.add_child(one)
		one.global_position = Vector3(i * 8.0, 0.0, 20.0)
		crowd.append(one)
	ring.clear()
	ring.show_on(crowd[0], ImpactLook.CONTACT.hit, Palette.AMBER)
	ring.show_on(crowd[1], ImpactLook.CONTACT.heavy, Palette.AMBER)
	ring.show_on(crowd[2], ImpactLook.CONTACT.hit, Palette.AMBER)
	var fourth := ring.show_on(crowd[3], ImpactLook.CONTACT.hit, cream)
	t.check("in a crowd at most three machines wear a ring, the hardest hit the full one", ring.count() == 3 and not fourth
		and ring.centre().is_equal_approx(crowd[1].global_position) and is_equal_approx(ring.band(), float(ImpactLook.CONTACT.heavy.band))
		and ring.beside_m(crowd[0]) > 0.0 and ring.beside_m(crowd[2]) > 0.0 and is_zero_approx(ring.beside_m(crowd[1])),
		"%d rings" % ring.count())
	t.check("the thin ones are cream whatever colour the blow has",
		[crowd[0], crowd[2]].all(func(m): return ring.beside_colour(m).is_equal_approx(Color(cream, 1.0)))
		and ring.colour().is_equal_approx(Color(Palette.AMBER, 1.0)))
	t.check("a harder hit takes a thin ring's place from a lighter one", ring.show_on(crowd[3], ImpactLook.CONTACT.heavy, cream)
		and ring.count() == 3 and ring.beside_m(crowd[3]) > 0.0)
	ring.release(crowd[3].global_position, 2.0)
	t.check("a kill stamp takes only the ring on its spot", ring.count() == 2 and ring.live())
	for i in 31:
		ring.step(0.01)
	t.check("and all are gone by 0.3 s", ring.count() == 0)
	quit(t.verdict())
