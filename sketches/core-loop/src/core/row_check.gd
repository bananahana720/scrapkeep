extends RefCounted


const BANNED_KEY_WORDS := ["price", "cost", "stat", "discount", "cogs", "currency", "hp_bonus", "damage_bonus"]


static func words(s: String) -> int:
	return s.split(" ", false).size()


static func keys(value: Variant, out: Array = []) -> Array:
	if value is Dictionary:
		for key in value:
			out.append(String(key).to_lower())
			keys(value[key], out)
	elif value is Array:
		for item in value:
			keys(item, out)
	return out


static func banned_key_errors(owner: String, value: Variant, pattern := "%s: key %s names banned word %s") -> Array[String]:
	var out: Array[String] = []
	for key in keys(value, []):
		for word in BANNED_KEY_WORDS:
			if key.contains(word):
				out.append(pattern % ([owner, key] if pattern.count("%s") == 2 else [owner, key, word]))
	return out


static func unknown_field_errors(id: String, row: Dictionary, allowed: Array) -> Array[String]:
	var out: Array[String] = []
	for key in row:
		if not allowed.has(key):
			out.append("%s: unknown field %s" % [id, key])
	return out


static func word_limit_errors(id: String, row: Dictionary, field: String, max_words: int) -> Array[String]:
	var out: Array[String] = []
	var text := str(row.get(field, ""))
	if text == "" or words(text) > max_words:
		out.append("%s: %s must be 1 to %d words" % [id, field, max_words])
	return out


static func matches_facts(clause: Dictionary, fact: Dictionary, stringify_where := false) -> bool:
	var where: Dictionary = clause.get("where", {})
	for key in where:
		if not fact.has(key):
			return false
		if (str(fact[key]) != str(where[key])) if stringify_where else (fact[key] != where[key]):
			return false
	var at_least: Dictionary = clause.get("at_least", {})
	for key in at_least:
		var value = fact.get(key)
		if not (value is int or value is float) or float(value) < float(at_least[key]):
			return false
	return true
