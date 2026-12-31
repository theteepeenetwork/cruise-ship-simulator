extends RefCounted
# Cruise Shipulator - the dry dock: permanent ship upgrades bought in port between cruises.
# Pure data and bookkeeping, no nodes. Each upgrade drives one effect key; the game reads
# the current number with value("fuel_mult") and so on. buy() never looks at the bank
# balance: the caller checks can_buy() and pays whatever buy() returns.

const BASE_TEXT := "Standard issue"

# Ordered as shown in the dry dock. `base` is the effect value before anything is bought;
# levels[n - 1] is level n: what it costs, the value it sets, and a short description.
const UPGRADES := [
	{
		"id": "lifeboats", "name": "Lifeboats", "key": "pax_limit", "base": 24.0,
		"blurb": "The law insists on one seat per passenger. Standing room, we asked. No.",
		"base_text": "Seats for 24 passengers",
		"levels": [
			{"cost": 2500.0, "value": 48.0, "text": "Seats for 48 passengers"},
			{"cost": 5000.0, "value": 80.0, "text": "Seats for 80 passengers"},
			{"cost": 9000.0, "value": 110.0, "text": "Seats for 110 passengers"},
			{"cost": 13000.0, "value": 150.0, "text": "Seats for 150 passengers"},
			{"cost": 18000.0, "value": 200.0, "text": "Seats for 200 passengers"},
		],
	},
	{
		"id": "hull", "name": "Hull Extension", "key": "hull_cols", "base": 28.0,
		"blurb": "Saw the ship in half, weld in a new middle. More deck to build on.",
		"base_text": "Deck 28 squares long",
		"levels": [
			{"cost": 5000.0, "value": 35.0, "text": "Deck 35 squares long"},
			{"cost": 12000.0, "value": 42.0, "text": "Deck 42 squares long"},
		],
	},
	{
		"id": "engines", "name": "Engine Overhaul", "key": "fuel_mult", "base": 1.0,
		"blurb": "Swap the furnace that eats money for one that merely nibbles it.",
		"base_text": "Full-price fuel bill",
		"levels": [
			{"cost": 1200.0, "value": 0.8, "text": "Fuel bill -20%"},
			{"cost": 1500.0, "value": 0.65, "text": "Fuel bill -35%"},
			{"cost": 2500.0, "value": 0.5, "text": "Fuel bill -50%"},
		],
	},
	{
		"id": "hold", "name": "Bigger Hold", "key": "hold_bonus", "base": 0.0,
		"blurb": "Evict the ballast and the stowaways. Room for more gin.",
		"base_text": "No extra hold space",
		"levels": [
			{"cost": 800.0, "value": 120.0, "text": "Hold +120 units"},
			{"cost": 1600.0, "value": 260.0, "text": "Hold +260 units"},
			{"cost": 3000.0, "value": 420.0, "text": "Hold +420 units"},
			{"cost": 6000.0, "value": 840.0, "text": "Hold +840 units"},
			{"cost": 11000.0, "value": 1640.0, "text": "Hold +1,640 units"},
		],
	},
	{
		"id": "livery", "name": "Livery & Brochure", "key": "demand_bonus", "base": 0.0,
		"blurb": "A fresh coat of paint, and a brochure shot from a flattering distance.",
		"base_text": "Rust and word of mouth",
		"levels": [
			{"cost": 1500.0, "value": 0.05, "text": "Demand +5%, fares +5%"},
			{"cost": 3500.0, "value": 0.10, "text": "Demand +10%, fares +10%"},
			{"cost": 7000.0, "value": 0.15, "text": "Demand +15%, fares +15%"},
		],
	},
	{
		"id": "quarters", "name": "Crew Quarters", "key": "crew_drain_mult", "base": 1.0,
		"blurb": "Bunks with actual mattresses. The crew may briefly stop plotting.",
		"base_text": "Crew tire at the usual rate",
		"levels": [
			{"cost": 2000.0, "value": 0.85, "text": "Crew tire 15% slower"},
			{"cost": 4500.0, "value": 0.7, "text": "Crew tire 30% slower"},
		],
	},
	{
		"id": "sanitation", "name": "Sanitation Plant", "key": "dirt_mult", "base": 1.0,
		"blurb": "Wipe-clean everything, and drains that go somewhere other than deck 2.",
		"base_text": "Rooms get dirty as usual",
		"levels": [
			{"cost": 900.0, "value": 0.6, "text": "Rooms dirty 40% slower"},
			{"cost": 2000.0, "value": 0.35, "text": "Rooms dirty 65% slower"},
		],
	},
	{
		"id": "gangway", "name": "Gangways", "key": "board_gap_mult", "base": 1.0,
		"blurb": "Past 40 aboard, each new one earns $10 a head in Speedy Boarding.",
		"base_text": "One gangway, one long queue",
		"levels": [
			{"cost": 1500.0, "value": 0.6, "text": "A second: Check-in 40% faster, a cheerier welcome"},
			{"cost": 6000.0, "value": 0.45, "text": "A third: 200 aboard in under 2 days"},
			{"cost": 14000.0, "value": 0.35, "text": "A fourth: 200 aboard in 1.5 days"},
		],
	},
	{
		"id": "stabilisers", "name": "Stabilisers", "key": "arrival_mood", "base": 0.0,
		"blurb": "Fins that stop the soup changing bowls. Fewer green faces in rough seas.",
		"base_text": "Passengers start as they come",
		"levels": [
			{"cost": 2000.0, "value": 4.0, "text": "Starting mood +4, 40% fewer queasy"},
			{"cost": 4500.0, "value": 8.0, "text": "Starting mood +8, 70% fewer queasy"},
		],
	},
	{
		"id": "pilot", "name": "Harbour Pilot", "key": "port_fee_mult", "base": 1.0,
		"blurb": "A pilot on retainer who knows every harbourmaster, and their price.",
		"base_text": "Full-price berths",
		"levels": [
			{"cost": 1000.0, "value": 0.7, "text": "Port fees -30%"},
			{"cost": 2200.0, "value": 0.45, "text": "Port fees -55%"},
		],
	},
	{
		# How much too big for a port the ship may be and still call there, at anchor: scripts/ports.gd has the rules.
		"id": "tenders", "name": "Tenders", "key": "tender_beds", "base": 0.0,
		"blurb": "Boats for ports the ship has outgrown. Slower, wetter, double the fee.",
		"base_text": "Alongside, or not at all",
		"levels": [
			{"cost": 9000.0, "value": 60.0, "text": "Anchor off ports up to 60 too small"},
			{"cost": 16000.0, "value": 150.0, "text": "Anchor off ports up to 150 too small"},
		],
	},
]

var levels := {}               # upgrade id -> level bought (0 = none)
var paid := 0.0                # total handed over through buy()
var caps := {}                 # upgrade id -> the most levels of it this hull can take (scripts/hulls.gd). Everything that asks what is left to buy asks here
var caps_text := {}            # and what the yard says about it
var short_text: Array = []     # upgrades with a second half this hull has no use for: their texts stop at the comma


func _init() -> void:
	reset()


# ---------------------------------------------------------------- catalogue
func ids() -> Array:
	var out: Array = []
	for u in UPGRADES:
		out.append(u["id"])
	return out


func get_upgrade(id: String) -> Dictionary:
	for u in UPGRADES:
		if u["id"] == id:
			return u
	return {}


func _by_key(key: String) -> Dictionary:
	for u in UPGRADES:
		if u["key"] == key:
			return u
	return {}


# ---------------------------------------------------------------- levels
func level(id: String) -> int:
	return int(levels.get(id, 0))


func max_level(id: String) -> int:
	var u: Dictionary = get_upgrade(id)
	if u.is_empty():
		return 0
	var lv: Array = u["levels"]
	return mini(lv.size(), int(caps.get(id, lv.size())))


func capped(id: String) -> bool:
	# As far as this hull goes, and short of what the yard would sell another.
	return caps.has(id) and is_maxed(id) and max_level(id) < (get_upgrade(id).get("levels", []) as Array).size()


func is_maxed(id: String) -> bool:
	return level(id) >= max_level(id)


# Cost of the next level, or -1.0 when there is none (maxed, or no such upgrade).
func next_cost(id: String) -> float:
	var u: Dictionary = get_upgrade(id)
	if u.is_empty() or is_maxed(id):
		return -1.0
	var lv: Array = u["levels"]
	return float(lv[level(id)]["cost"])


func can_buy(id: String, money: float) -> bool:
	var c: float = next_cost(id)
	return c >= 0.0 and money >= c


# Raises the level by one and returns the cost to charge (0.0 and no change when maxed or
# unknown). Does NOT check money.
func buy(id: String) -> float:
	var c: float = next_cost(id)
	if c < 0.0:
		return 0.0
	levels[id] = level(id) + 1
	paid += c
	return c


func set_level(id: String, n: int) -> void:
	if get_upgrade(id).is_empty():
		return
	levels[id] = clampi(n, 0, max_level(id))


func max_all() -> void:
	for u in UPGRADES:
		var id: String = u["id"]
		levels[id] = max_level(id)


func fit_to(limits: Dictionary, words: Dictionary, short: Array) -> void:
	# A hull with limits of its own: scripts/hulls.gd.
	caps = limits
	caps_text = words
	short_text = short


func reset() -> void:
	levels = {}
	for u in UPGRADES:
		levels[u["id"]] = 0
	paid = 0.0


# ---------------------------------------------------------------- effects
# Current value of an effect key ("pax_limit", "fuel_mult", ...). Unknown key: 0.0.
func value(key: String) -> float:
	var u: Dictionary = _by_key(key)
	if u.is_empty():
		return 0.0
	var id: String = u["id"]
	return value_at(id, level(id))


# Value the upgrade gives at a level (clamped to 0..max). Unknown id: 0.0.
func value_at(id: String, lvl: int) -> float:
	var u: Dictionary = get_upgrade(id)
	if u.is_empty():
		return 0.0
	var lv: Array = u["levels"]
	var n: int = clampi(lvl, 0, lv.size())
	if n == 0:
		return float(u["base"])
	return float(lv[n - 1]["value"])


# Short description of a level's effect (clamped to 0..max). Unknown id: "".
func text_at(id: String, lvl: int) -> String:
	var u: Dictionary = get_upgrade(id)
	if u.is_empty():
		return ""
	var lv: Array = u["levels"]
	var n: int = clampi(lvl, 0, lv.size())
	if n == 0:
		return str(u.get("base_text", BASE_TEXT))
	return str(lv[n - 1]["text"]).get_slice(",", 0) if short_text.has(id) else str(lv[n - 1]["text"])


# ---------------------------------------------------------------- reporting
func spent() -> float:
	return paid


func summary() -> String:
	var parts: Array = []
	for u in UPGRADES:
		var id: String = u["id"]
		if level(id) > 0:
			parts.append("%s %d/%d" % [u["name"], level(id), max_level(id)])
	if parts.is_empty():
		return "Factory fresh: not so much as a new doormat."
	return "Refits: " + ", ".join(PackedStringArray(parts))


# The summary in few words, for when the full list would not fit on one line.
func tally() -> String:
	var have := 0
	var top := 0
	for u in UPGRADES:
		have += level(u["id"])
		top += max_level(u["id"])
	if have >= top:
		return "Refits: all %d fitted. The ship is as good as money can make it." % top
	return "Refits: %d of %d fitted." % [have, top]


# Total cost of raising the upgrade behind `key` from its current level until
# value(key) >= at_least. 0.0 if it is already there, -1.0 if no level gets there (or the
# key is unknown). Meant for "more is better" keys such as pax_limit and hold_bonus.
func cheapest_for(key: String, at_least: float) -> float:
	var u: Dictionary = _by_key(key)
	if u.is_empty():
		return -1.0
	var id: String = u["id"]
	if value_at(id, level(id)) >= at_least:
		return 0.0
	var lv: Array = u["levels"]
	var total := 0.0
	for n in range(level(id) + 1, max_level(id) + 1):
		total += float(lv[n - 1]["cost"])
		if float(lv[n - 1]["value"]) >= at_least:
			return total
	return -1.0


# ---------------------------------------------------------------- save / load
# Safe for JSON:  {"levels": {upgrade id: int}, "paid": float}
func save_state() -> Dictionary:
	var lv := {}
	for u in UPGRADES:
		var id: String = u["id"]
		lv[id] = level(id)
	return {"levels": lv, "paid": paid}


# Missing keys keep what is there now; unknown upgrades and junk values are ignored and
# levels are clamped. The caller re-applies the effects (hull length, hold size, ...).
func load_state(d: Dictionary) -> void:
	var saved = d.get("levels")
	if saved is Dictionary:
		for id in saved:
			var v = saved[id]
			if v is float or v is int:
				set_level(str(id), int(v))
	var p = d.get("paid")
	if p is float or p is int:
		paid = maxf(0.0, float(p))
