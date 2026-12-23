extends RefCounted

const Gauge := preload("res://src/ui/ball_gauge.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

# The gauge in the corner: health is the arc, armour the plates round it. A quarter or less is
# told three ways besides the arc's length: another colour, a broken heart that beats, and steam.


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
