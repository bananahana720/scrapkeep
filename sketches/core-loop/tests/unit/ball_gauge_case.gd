extends RefCounted

const Gauge := preload("res://src/ui/ball_gauge.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

# The gauge in the corner: health is the arc, armour the plates round it. A quarter or less is
# told three ways besides the arc's length: another colour, a broken heart that beats, and steam.
# Every change says its cause: a gift swells, mending by itself breathes, a loss stays cut off.
# `-- --plant-mute-gift` hides the gifts from the gauge and must turn this red.


func run(t) -> void:
	var reduced: bool = UiTokens.reduced_motion
	UiTokens.reduced_motion = false
	var gauge = Gauge.new()
	t.check("nothing is drawn before the first reading", not gauge.drawn_marks())
	gauge.set_health(100.0, 100.0, 0.0)
	t.check("a whole ball is at peace", not gauge.low() and gauge.steam().is_empty() and gauge.beat() == 0.0 and gauge.arc_color() == Palette.LEDGER_CREAM)
	gauge.set_health(26.0, 100.0, 0.0)
	t.check("just over a quarter is not low", not gauge.low() and gauge.steam().is_empty())
	gauge.set_health(25.0, 100.0, 0.0)
	t.check("a quarter is low, and the arc changes colour", gauge.low() and gauge.arc_color() == Palette.BRICK)
	t.check("the red light that means danger stays out of it", gauge.arc_color() != Palette.HAZARD)
	t.check("steam blows", not gauge.steam().is_empty())
	var height := 0.0
	for i in 60:
		gauge._process(0.02)
		height = maxf(height, gauge.beat())
	t.check("the broken heart beats", height > 0.8, "%.2f" % height)
	UiTokens.reduced_motion = true
	var still: PackedVector3Array = gauge.steam()
	gauge._process(0.3)
	t.check("with little motion the heart rests and the steam hangs still", gauge.beat() == 0.0 and not still.is_empty() and gauge.steam() == still)
	UiTokens.reduced_motion = reduced

	gauge.set_armour(0.0)
	t.check("who never had armour sees no place for it", gauge.beds() == 0 and gauge.plates_on() == 0)
	gauge.set_armour(1.0)
	t.check("full armour is six plates", gauge.beds() == Gauge.PLATES and gauge.plates_on() == Gauge.PLATES)
	gauge.set_armour(0.5)
	t.eq("half of it is three", gauge.plates_on(), 3)
	gauge.set_armour(0.01)
	t.eq("the last plate stays while there is any", gauge.plates_on(), 1)
	gauge.set_armour(0.0)
	t.check("shot off, the empty places stay", gauge.beds() == Gauge.PLATES and gauge.plates_on() == 0)
	gauge.clear()
	gauge.set_health(100.0, 100.0, 0.0)
	gauge.set_armour(0.0)
	t.check("a new run forgets them", gauge.beds() == 0)
	gauge.free()
	_causes(t)
	UiTokens.reduced_motion = reduced


func _gauge_at(health: float):
	var gauge = Gauge.new()
	gauge.set_health(health, 100.0, 0.0)
	return gauge


func _give(gauge, from := Vector2.INF) -> void:
	if not "--plant-mute-gift" in OS.get_cmdline_user_args():
		gauge.gift(from)


func _causes(t) -> void:
	UiTokens.reduced_motion = false
	var gauge = _gauge_at(60.0)
	_give(gauge)
	gauge.set_health(75.0, 100.0, 0.0)
	t.check("a gift lights up at once", gauge.gift_glow() == 1.0 and gauge.filled() == 0.75 and gauge.breath() < 0.0)
	gauge._process(Gauge.GIFT_S * 0.5)
	t.near("and settles", gauge.gift_glow(), 0.5, 0.01)
	gauge._process(Gauge.GIFT_S * 0.5 + 0.001)
	t.check("in four tenths of a second", is_equal_approx(Gauge.GIFT_S, 0.4) and gauge.gift_glow() == 0.0)
	gauge.free()

	gauge = _gauge_at(60.0)
	_give(gauge, Vector2(800.0, 300.0))
	gauge.set_health(75.0, 100.0, 0.0)
	t.check("a gift from a broken piece sends a spark first", gauge.spark() == 0.0 and gauge.gift_glow() == 0.0 and gauge.filled() == 0.6)
	gauge._process(Gauge.SPARK_S + 0.001)
	t.check("and the arc fills as it arrives", gauge.spark() < 0.0 and gauge.gift_glow() > 0.9 and gauge.filled() == 0.75)
	gauge.free()

	gauge = _gauge_at(60.0)
	_give(gauge, Vector2(800.0, 300.0))
	gauge.set_health(75.0, 100.0, 0.0)
	gauge.set_health(70.0, 100.0, 0.0)
	t.check("a blow meanwhile shows the truth at once", gauge.spark() < 0.0 and gauge.filled() == 0.7 and gauge.lost().y == 0.75)
	gauge.free()

	gauge = _gauge_at(100.0)
	_give(gauge)
	gauge.set_health(100.0, 100.0, 0.0)
	gauge.set_health(90.0, 100.0, 0.0)
	gauge.set_health(90.1, 100.0, 0.0)
	t.check("a gift to a whole ball does not colour a later rise", gauge.gift_glow() == 0.0)
	gauge.free()

	for rate: int in [60, 90, 120]:
		gauge = _gauge_at(50.0)
		var low := 1.0
		var high := 0.0
		for i in rate * 3:
			gauge.set_health(50.0 + 3.0 * (i + 1) / rate, 100.0, 0.0)
			gauge._process(1.0 / rate)
			if i > rate:
				low = minf(low, gauge.breath())
				high = maxf(high, gauge.breath())
		t.check("mending by itself breathes, %d a second" % rate, low < 0.1 and low >= 0.0 and high > 0.9 and gauge.gift_glow() == 0.0, "%.2f to %.2f" % [low, high])
		for i in rate:
			gauge._process(1.0 / rate)
		t.check("and stops with it", gauge.breath() < 0.0)
		gauge.free()

	gauge = _gauge_at(100.0)
	gauge.set_health(99.0, 100.0, 0.0)
	t.check("a scratch is drawn long enough to be seen", gauge.lost().y == 1.0 and gauge.lost().y - gauge.lost().x >= Gauge.LOST_LEAST - 0.0001)
	gauge._process(0.49)
	t.check("the lost piece stays for half a second", gauge.lost().y == 1.0)
	gauge._process(0.02)
	gauge._process(0.2)
	t.check("then it goes", gauge.lost() == Vector2.ZERO)
	gauge.free()

	gauge = _gauge_at(100.0)
	gauge.set_health(100.0, 120.0, 0.0)
	t.check("a bigger hull takes nothing away", gauge.lost() == Vector2.ZERO and gauge.gift_glow() == 0.0)
	gauge.free()

	UiTokens.reduced_motion = true
	gauge = _gauge_at(60.0)
	_give(gauge, Vector2(800.0, 300.0))
	gauge.set_health(75.0, 100.0, 0.0)
	t.check("with little motion nothing flies, the arc lights at once", gauge.spark() < 0.0 and gauge.gift_glow() == 1.0)
	gauge.free()
