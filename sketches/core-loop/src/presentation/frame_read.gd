extends RefCounted

const METRIC_SIZE := Vector2i(480, 270)
const BLACK_LEVEL := 24
const DEAD_BLACK_SHARE := 0.80
const DEAD_TOP_SHARE := 0.70
const SKY_WASH_TOP_SHARE := 0.40
const SKY_ABSOLUTE_TOP_SHARE := 0.985
const SKY_ALIVE_UNIQUE := 24
const SKY_ALIVE_CONTRAST_SHARE := 0.015
const SKY_CONTRAST_BIN_DIST := 3
const CENTER_MARGIN := 0.20
const DEAD_LUMA_FLOOR := 6.0
const BINS := 16


static func metrics(img: Image) -> Dictionary:
	if img == null or img.is_empty() or img.get_width() <= 0 or img.get_height() <= 0:
		return {"width": 0, "height": 0, "mean_luma": 0.0, "black_share": 1.0, "top_share": 1.0,
			"unique_colours": 0, "contrast_share": 0.0, "center_unique_colours": 0,
			"center_contrast_share": 0.0, "dead": true, "reason": "empty"}
	var width := img.get_width()
	var height := img.get_height()
	var probe := img.duplicate() as Image
	if probe.is_compressed():
		probe.decompress()
	probe.convert(Image.FORMAT_RGB8)
	if width > METRIC_SIZE.x or height > METRIC_SIZE.y:
		probe.resize(mini(width, METRIC_SIZE.x), mini(height, METRIC_SIZE.y), Image.INTERPOLATE_BILINEAR)
	var pw := probe.get_width()
	var ph := probe.get_height()
	var data := probe.get_data()
	var count := pw * ph
	var bins := PackedInt32Array()
	bins.resize(BINS * BINS * BINS)
	var center_bins := PackedInt32Array()
	center_bins.resize(BINS * BINS * BINS)
	var cx0 := int(pw * CENTER_MARGIN)
	var cx1 := maxi(cx0 + 1, int(pw * (1.0 - CENTER_MARGIN)))
	var cy0 := int(ph * CENTER_MARGIN)
	var cy1 := maxi(cy0 + 1, int(ph * (1.0 - CENTER_MARGIN)))
	var center_count := 0
	var luma_sum := 0.0
	var black := 0
	var step := 256 / BINS
	for y in ph:
		var in_cy := y >= cy0 and y < cy1
		var row_base := y * pw
		for x in pw:
			var i := (row_base + x) * 3
			var r := data[i]
			var g := data[i + 1]
			var b := data[i + 2]
			var luma := 0.2126 * r + 0.7152 * g + 0.0722 * b
			luma_sum += luma
			if luma <= BLACK_LEVEL:
				black += 1
			var bin_idx := (r / step) * BINS * BINS + (g / step) * BINS + b / step
			bins[bin_idx] += 1
			if in_cy and x >= cx0 and x < cx1:
				center_bins[bin_idx] += 1
				center_count += 1
	var top := 0
	var top_idx := 0
	var unique := 0
	for idx in bins.size():
		var n := bins[idx]
		if n > 0:
			unique += 1
			if n > top:
				top = n
				top_idx = idx
	var tr := top_idx / (BINS * BINS)
	var tg := (top_idx / BINS) % BINS
	var tb := top_idx % BINS
	var contrast := 0
	var center_unique := 0
	var center_contrast := 0
	for idx in bins.size():
		var n := bins[idx]
		var cn := center_bins[idx]
		if n == 0 and cn == 0:
			continue
		if cn > 0:
			center_unique += 1
		var br := idx / (BINS * BINS)
		var bg := (idx / BINS) % BINS
		var bb := idx % BINS
		if absi(br - tr) + absi(bg - tg) + absi(bb - tb) >= SKY_CONTRAST_BIN_DIST:
			contrast += n
			center_contrast += cn
	var m := {"width": width, "height": height, "mean_luma": luma_sum / maxf(count, 1.0),
		"black_share": float(black) / maxf(count, 1.0), "top_share": float(top) / maxf(count, 1.0),
		"unique_colours": unique, "contrast_share": float(contrast) / maxf(count, 1.0),
		"center_unique_colours": center_unique,
		"center_contrast_share": float(center_contrast) / maxf(center_count, 1.0)}
	m["reason"] = _reason(m)
	m["dead"] = m.reason != ""
	return m


static func is_dead(m: Dictionary) -> bool:
	if m.is_empty():
		return true
	return bool(m.get("dead", _reason(m) != ""))


static func note(m: Dictionary) -> String:
	match String(m.get("reason", "")):
		"black":
			return "black %s" % _share(float(m.black_share))
		"sky":
			return "sky %s" % _share(float(m.top_share))
		"dark":
			return "dark %.1f" % float(m.mean_luma)
		"empty":
			return "empty"
	return ""


static func _reason(m: Dictionary) -> String:
	if int(m.get("width", 0)) <= 0:
		return "empty"
	if float(m.get("black_share", 0.0)) >= DEAD_BLACK_SHARE:
		return "black"
	if float(m.get("mean_luma", 255.0)) < DEAD_LUMA_FLOOR:
		return "dark"
	var top_share := float(m.get("top_share", 0.0))
	var has_center := m.has("center_contrast_share")
	var unique := int(m.get("center_unique_colours", 0)) if has_center else int(m.get("unique_colours", 0))
	var contrast := float(m.get("center_contrast_share", 0.0)) if has_center else float(m.get("contrast_share", 0.0))
	if top_share >= DEAD_TOP_SHARE:
		if top_share >= SKY_ABSOLUTE_TOP_SHARE or unique < SKY_ALIVE_UNIQUE or contrast < SKY_ALIVE_CONTRAST_SHARE:
			return "sky"
	if (has_center or m.has("contrast_share")) and top_share >= SKY_WASH_TOP_SHARE and unique < SKY_ALIVE_UNIQUE and contrast < SKY_ALIVE_CONTRAST_SHARE:
		return "sky"
	return ""


static func _share(value: float) -> String:
	return ("%.2f" % clampf(value, 0.0, 1.0)).trim_prefix("0")
