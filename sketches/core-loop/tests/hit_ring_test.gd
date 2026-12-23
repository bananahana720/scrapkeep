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
	t.check("the beat turns the blow's own ring double, one at first",
		ring.double(machine, ImpactLook.CONTACT.heavy, cream) and is_zero_approx(ring.inner_m()))
	ring.step(HitRing.ECHO_S + 0.01)
	t.check("then a second inside it, both thin and cream, the machine clear of both",
		ring.inner_m() > 0.0 and ring.inner_m() < ring.outer_m() * (1.0 - ring.band()) and ring.inner_m() * (1.0 - ring.band()) >= wide
		and ring.band() < thick * 0.5 and ring.colour().is_equal_approx(Color(cream, 1.0)),
		"%.2f in %.2f, band %.2f, machine %.2f" % [ring.inner_m(), ring.outer_m(), ring.band(), wide])
	ring.step(HitRing.GONE_S)
	t.check("both are gone together", not ring.live() and is_zero_approx(ring.inner_m()))
	ring.show_on(machine, ImpactLook.CONTACT.heavy, Palette.ARC)
	ring.step(HitRing.ECHO_S + 0.01)
	t.check("the next ram off the beat is one thick ring again", is_zero_approx(ring.inner_m()) and is_equal_approx(ring.band(), thick))
	t.check("two rings take over from an equal ring on another machine",
		ring.double(other, ImpactLook.CONTACT.heavy, Palette.BRASS) and ring.centre().is_equal_approx(other.global_position)
		and ring.colour().is_equal_approx(Color(Palette.BRASS, 1.0)))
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
	quit(t.verdict())
