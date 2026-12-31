extends RefCounted

const T := preload("res://tests/support/t.gd")
const Gauge := preload("res://src/ui/ball_gauge.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

# How the ball is doing, as numbers over time: a gift lights up and settles, or waits for its spark, a loss
# stays for half a second, the plates come off one by one. What the dash makes of them: instrument_reading_test.
# `-- --plant-mute-gift` hides the gifts from the gauge and must turn this red.


func run(t) -> void:
	var reduced: bool = UiTokens.reduced_motion
	var gauge = Gauge.new()
	t.check("nothing is drawn before the first reading", not gauge.drawn_marks())
	gauge.set_health(100.0, 100.0, 0.0)
	t.check("a whole ball is at peace", not gauge.low())
	gauge.set_health(26.0, 100.0, 0.0)
	t.check("just over a quarter is not low", not gauge.low())
	gauge.set_health(25.0, 100.0, 0.0)
	t.check("a quarter is low", gauge.low())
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
	_open(t)
	UiTokens.reduced_motion = reduced


func _gauge_at(health: float):
	var gauge = Gauge.new()
	gauge.set_health(health, 100.0, 0.0)
	return gauge


func _give(gauge, from := Vector2.INF) -> void:
	if not "--plant-mute-gift" in OS.get_cmdline_user_args():
		gauge.gift(from)


func _open(t: T) -> void:
	var gauge: Gauge = _gauge_at(80.0)
	gauge.set_health(50.0, 100.0, 0.0, 18.0)
	for i in 180:
		gauge.set_health(50.0, 100.0, 0.0, 18.0)
		gauge._process(1.0 / 60.0)
	var _lit := t.near("what striking back would win stays lit", gauge.lost().y, 0.68, 0.001)
	for i in 60:
		gauge.set_health(50.0, 100.0, 0.0)
		gauge._process(1.0 / 60.0)
	var _out := t.check("and goes out when it is too late", gauge.lost() == Vector2.ZERO)
	gauge.free()

func _causes(t) -> void:
	UiTokens.reduced_motion = false
	var gauge = _gauge_at(60.0)
	_give(gauge)
	gauge.set_health(75.0, 100.0, 0.0)
	t.check("a gift lights up at once", gauge.gift_glow() == 1.0 and gauge.filled() == 0.75)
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
		var glowed := 0.0
		for i in rate:
			gauge.set_health(50.0 + 3.0 * (i + 1) / rate, 100.0, 0.0)
			gauge._process(1.0 / rate)
			glowed = maxf(glowed, gauge.gift_glow())
		t.check("mending by itself is no gift, %d a second" % rate, glowed == 0.0 and is_equal_approx(gauge.filled(), 0.53))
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
