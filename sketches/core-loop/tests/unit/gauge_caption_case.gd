extends RefCounted

const Gauge := preload("res://src/ui/gauge.gd")

# The armour caption and health fraction sit inside the tracks. A blind read of the amber
# bar alone failed to convey armour, so it keeps its word as well as the shield.


func run(t) -> void:
	var plain = Gauge.new("res_health", 150.0, true)
	var named = Gauge.new("res_health", 150.0, true, "HEALTH")
	t.check("the caption is no word until the bar has a reading", named.drawn_words().is_empty(), "words %s" % [named.drawn_words()])
	plain.set_reading(0.8, Color.WHITE)
	named.set_reading(0.8, Color.WHITE)
	t.check("a caption is one of the gauge's words", Array(named.drawn_words()) == ["HEALTH"] and plain.drawn_words().is_empty(),
		"named %s, plain %s" % [named.drawn_words(), plain.drawn_words()])
	t.check("a caption fits inside the same track", named.size == plain.size,
		"named %s, plain %s" % [named.size, plain.size])
	t.check("the bar stays on the same line", is_equal_approx(named.bar_mid(), plain.bar_mid()) and is_equal_approx(plain.bar_mid(), plain.size.y * 0.5),
		"named %.1f, plain %.1f of %.1f" % [named.bar_mid(), plain.bar_mid(), plain.size.y])
	named.set_reading(0.5, Color.WHITE, "12")
	t.check("a count beside the bar keeps the caption", Array(named.drawn_words()) == ["12", "HEALTH"], "words %s" % [named.drawn_words()])
	plain.free()
	named.free()
	var count = Gauge.new("res_scrap", 0.0, false, "SCRAP")
	count.set_reading(-1.0, Color.WHITE, "12")
	t.check("a gauge with no bar takes no caption", count.caption == "" and is_equal_approx(count.size.y, Gauge.PLATE_PAD_Y * 2.0 + Gauge.ICON), "caption '%s', height %.1f" % [count.caption, count.size.y])
	count.free()
	var health := Gauge.new("res_health", 240.0, true)
	var before := health.size
	health.set_health(100.0, 100.0, 0.0)
	t.eq("full health shows the actual amount", Array(health.drawn_words()), ["100/100"])
	health.set_health(125.0, 125.0, 0.0)
	t.eq("a bigger full tank changes the amount at the same fraction", Array(health.drawn_words()), ["125/125"])
	health.set_health(17.4, 80.0, 20.0)
	t.eq("the health denominator excludes the weld", Array(health.drawn_words()), ["18/80"])
	t.check("the fill and weld share the original hull scale", is_equal_approx(health.fraction, 0.174)
		and is_equal_approx(health.cap, 0.8) and health.warn)
	health.set_health(0.2, 80.0, 20.0)
	t.eq("a living hull never reads zero", Array(health.drawn_words()), ["1/80"])
	t.eq("changing digits never shifts the gauges", health.size, before)
	health.clear()
	t.check("a cleared gauge hides the last reading", health.drawn_words().is_empty())
	health.set_health(0.2, 80.0, 20.0)
	t.check("a new run with the same values restores the readout without a hit", Array(health.drawn_words()) == ["1/80"]
		and is_equal_approx(health.lost_edge(), health.fraction))
	health.fit_width(210.0)
	t.check("the narrow track keeps its reading and weld", health.size.x == 210.0 and is_equal_approx(health.cap, 0.8)
		and Array(health.drawn_words()) == ["1/80"])
	health.fit_width(500.0)
	t.eq("returning to the wide canvas restores the original gauge", health.size, before)
	for hz in [60, 90, 120]:
		health.clear()
		health.set_health(100.0, 100.0, 0.0)
		health.set_health(20.0, 100.0, 0.0)
		for frame in roundi(0.3 * hz):
			health._process(1.0 / hz)
		t.check("a hit still marks the old edge at 0.3 s at %d Hz" % hz, is_equal_approx(health.lost_edge(), 1.0))
		for frame in roundi(0.5 * hz):
			health._process(1.0 / hz)
		t.check("the hit drains to the warning at 0.8 s at %d Hz" % hz, health.warn and is_equal_approx(health.lost_edge(), 0.2))
	health.free()
