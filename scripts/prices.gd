extends RefCounted
# Cruise Shipulator - price setting ("how much salt on the chips").
# The player picks a price level 0..4 for the cruise fare and for each kind of outlet.
# Dearer prices earn more per sale but annoy passengers and make some walk away.
# Pure data and maths: no nodes, no money handling. The game asks this object what a price
# does (mult / joy / balks / attract / fare_mult / demand_mult / arrival_mood) and tells it
# what happened (record_sale / record_balk) so the end-of-cruise report can gloat or wince.

const CATS := ["fare", "buffet", "bar", "shop", "pool", "theatre", "casino"]
const CAT_NAMES := {
	"fare": "Cruise fare", "buffet": "Buffet", "bar": "Bar", "shop": "Shops",
	"pool": "Pool", "theatre": "Theatre", "casino": "Casino",
}
# How report lines refer to the outlet ("walked away from the bar").
const CAT_NOUNS := {
	"fare": "the fare", "buffet": "the buffet", "bar": "the bar", "shop": "the shops",
	"pool": "the pool", "theatre": "the theatre", "casino": "the casino",
}

const MIN_LEVEL := 0
const MAX_LEVEL := 4
const DEFAULT_LEVEL := 2
const LEVEL_NAMES := ["Giveaway", "Cheap", "Fair", "Steep", "Daylight Robbery"]

# ---- tunables, all indexed by level ----
const OUTLET_MULT := [0.6, 0.8, 1.0, 1.25, 1.6]          # outlet price multiplier
const JOY_PER_SALE := [1.5, 0.7, 0.0, -0.4, -1.5]        # happiness change per purchase
const BALK_CHANCE := [0.0, 0.0, 0.0, 0.08, 0.3]          # looks at the price and walks away
const ATTRACT := [6.0, 3.0, 0.0, -4.0, -10.0]            # room attraction bonus when choosing where to go
const FARE_MULT := [0.7, 0.85, 1.0, 1.15, 1.35]          # ticket price multiplier
const FARE_DEMAND := [1.3, 1.15, 1.0, 0.78, 0.5]         # bookings multiplier
const FARE_MOOD := [9.0, 5.0, 0.0, -3.0, -7.0]           # arrival mood: paid a lot, expect a lot

const MAX_BALK := 0.9            # nobody is so mean that they never buy anything
const MIN_SPEND_TRAIT := 0.1     # guard for silly spend traits
const REPORT_MIN_BALKS := 3      # fewer walk-aways than this are not worth a report line

const ROOM_CATS := {
	"buffet": "buffet", "bar": "bar", "shop": "shop", "boutique": "shop",
	"pool": "pool", "theatre": "theatre", "casino": "casino",
}

const DESCRIBE_GENERIC := [
	"Practically free. Passengers are thrilled. The accountant has gone for a lie-down.",
	"A bargain. People smile at the till, which is unsettling.",
	"A fair price. Nobody writes home about it, which is the idea.",
	"Steep. Wallets open slowly and some do not open at all.",
	"Daylight robbery. You should really be wearing a mask.",
]
# Category-specific lines; anything missing falls back to the generic one.
const DESCRIBE_CAT := {
	"fare": [
		"Tickets cost less than the taxi to the port. The gangway is heaving.",
		"A cheap getaway. They arrive delighted and expecting very little.",
		"The brochure price. Sensible, like a cardigan.",
		"Premium fares. Fewer bookings, and every one of them expects a towel swan.",
		"First-class prices. The few who pay will inspect the lifeboats for gold leaf.",
	],
	"buffet": [
		"All you can eat for loose change. They can eat a lot.",
		"",
		"",
		"",
		"Twelve dollars a prawn. Passengers are filling their pockets with bread rolls.",
	],
	"bar": [
		"Happy hour, all day. The deck is getting wobbly and it is not the sea.",
		"",
		"",
		"Tiny umbrella charged separately.",
		"A mortgage adviser is on hand for anyone ordering a second round.",
	],
	"shop": [
		"",
		"",
		"",
		"",
		"The fridge magnets now come with a certificate of authenticity. And a payment plan.",
	],
	"pool": [
		"",
		"",
		"",
		"Sun loungers by the hour. Towels extra.",
		"Coin-operated sun loungers. The splash zone is suspiciously empty.",
	],
	"theatre": [
		"",
		"",
		"",
		"",
		"West End prices for the conga line. The front row is three people and a coat.",
	],
	"casino": [
		"Low stakes, free peanuts. The house barely wins.",
		"",
		"",
		"",
		"The chips cost more than the jackpot. Technically the house cannot lose.",
	],
}

var levels := {}        # category -> int level
var _sales := {}        # category -> float takings since reset_stats()
var _balks := {}        # category -> int walk-aways since reset_stats()


func _init() -> void:
	for c in CATS:
		levels[c] = DEFAULT_LEVEL
	reset_stats()


# ---------------------------------------------------------------- levels
func has_cat(cat: String) -> bool:
	return levels.has(cat)


# Unknown categories read as Fair, so they change nothing.
func level(cat: String) -> int:
	if not levels.has(cat):
		return DEFAULT_LEVEL
	var n: int = levels[cat]
	return n


func set_level(cat: String, n: int) -> void:
	if not levels.has(cat):
		return
	levels[cat] = clampi(n, MIN_LEVEL, MAX_LEVEL)


static func level_name(n: int) -> String:
	var s: String = LEVEL_NAMES[clampi(n, MIN_LEVEL, MAX_LEVEL)]
	return s


static func cat_name(cat: String) -> String:
	var s: String = CAT_NAMES.get(cat, cat)
	return s


# ---------------------------------------------------------------- outlets
# Price multiplier. For "fare" this is the fare multiplier; unknown categories give 1.0.
func mult(cat: String) -> float:
	if not levels.has(cat):
		return 1.0
	if cat == "fare":
		return fare_mult()
	var m: float = OUTLET_MULT[level(cat)]
	return m


static func _trait(spend_trait: float) -> float:
	return maxf(spend_trait, MIN_SPEND_TRAIT)


# Happiness change for one purchase. Penny pinchers (trait ~0.6) feel both a bargain and
# a rip-off more keenly than high rollers (~1.45).
func joy(cat: String, spend_trait: float = 1.0) -> float:
	if not levels.has(cat):
		return 0.0
	var base: float = JOY_PER_SALE[level(cat)]
	return base / _trait(spend_trait)


func balk_chance(cat: String, spend_trait: float = 1.0) -> float:
	if not levels.has(cat):
		return 0.0
	var base: float = BALK_CHANCE[level(cat)]
	return clampf(base / _trait(spend_trait), 0.0, MAX_BALK)


# `roll` is a random number 0..1 (randf()); true means the passenger walks away.
func balks(cat: String, spend_trait: float, roll: float) -> bool:
	return roll < balk_chance(cat, spend_trait)


func attract(cat: String) -> float:
	if not levels.has(cat):
		return 0.0
	var a: float = ATTRACT[level(cat)]
	return a


# ---------------------------------------------------------------- fare
func fare_mult() -> float:
	var m: float = FARE_MULT[level("fare")]
	return m


func demand_mult() -> float:
	var m: float = FARE_DEMAND[level("fare")]
	return m


func arrival_mood() -> float:
	var m: float = FARE_MOOD[level("fare")]
	return m


# ---------------------------------------------------------------- rooms
static func cat_for_room(room_type: String) -> String:
	var s: String = ROOM_CATS.get(room_type, "")
	return s


# ---------------------------------------------------------------- stats
func record_sale(cat: String, amount: float) -> void:
	if _sales.has(cat):
		_sales[cat] = float(_sales[cat]) + amount


func record_balk(cat: String) -> void:
	if _balks.has(cat):
		_balks[cat] = int(_balks[cat]) + 1


func reset_stats() -> void:
	for c in CATS:
		_sales[c] = 0.0
		_balks[c] = 0


func sales(cat: String) -> float:
	var v: float = _sales.get(cat, 0.0)
	return v


func balks_count(cat: String) -> int:
	var v: int = _balks.get(cat, 0)
	return v


func total_sales() -> float:
	var t := 0.0
	for c in CATS:
		t += sales(c)
	return t


func total_balks() -> int:
	var t := 0
	for c in CATS:
		t += balks_count(c)
	return t


# Zero to two short lines for the end-of-cruise report, joined with a newline.
# Line one: the outlet most people walked away from. Line two: either the runner-up, or a
# pat on the head for the busiest bargain outlet. Empty when nothing notable happened.
func report_text() -> String:
	var lines: Array = []
	var worst := ""
	var second := ""
	for c in CATS:
		var n := balks_count(c)
		if n < REPORT_MIN_BALKS:
			continue
		if worst == "" or n > balks_count(worst):
			second = worst
			worst = c
		elif second == "" or n > balks_count(second):
			second = c
	if worst != "":
		lines.append("%d passengers looked at the prices at %s (%s) and walked away." % [
			balks_count(worst), str(CAT_NOUNS[worst]), level_name(level(worst))])
	if second != "":
		lines.append("Another %d turned their noses up at %s (%s)." % [
			balks_count(second), str(CAT_NOUNS[second]), level_name(level(second))])
	else:
		var bargain := ""
		for c in CATS:
			if c == "fare" or level(c) >= DEFAULT_LEVEL or sales(c) <= 0.0:
				continue
			if bargain == "" or sales(c) > sales(bargain):
				bargain = c
		if bargain != "":
			lines.append("Prices at %s (%s) went down a treat: $%d taken, mostly in smiles." % [
				str(CAT_NOUNS[bargain]), level_name(level(bargain)), int(round(sales(bargain)))])
	return "\n".join(PackedStringArray(lines))


# ---------------------------------------------------------------- flavour
# A short cheeky line for the category's current level.
func describe(cat: String) -> String:
	var n := level(cat)
	if DESCRIBE_CAT.has(cat):
		var per: Array = DESCRIBE_CAT[cat]
		var s: String = per[n]
		if s != "":
			return s
	var g: String = DESCRIBE_GENERIC[n]
	return g


# ---------------------------------------------------------------- save / load
func to_dict() -> Dictionary:
	return levels.duplicate()


func from_dict(d: Dictionary) -> void:
	for c in CATS:
		if d.has(c):
			set_level(c, int(d[c]))


# The same thing under the names the save game uses: {"levels": {category: int}}.
# The cruise's sales and walk-away stats are not saved.
func save_state() -> Dictionary:
	return {"levels": to_dict()}


# A missing "levels", a missing category or a junk value keeps what is set now.
func load_state(d: Dictionary) -> void:
	var saved = d.get("levels")
	if not (saved is Dictionary):
		return
	for c in CATS:
		var v = saved.get(c)
		if v is float or v is int:
			set_level(c, int(v))
