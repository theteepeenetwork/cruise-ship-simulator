extends RefCounted
# Cruise Shipulator - provisioning: the food, drink and gift-shop stock in the hold.
# Stock is bought in port (home, or a port of call), used up one unit per sale at sea,
# and the food slowly goes off. One instance lives for the whole game so leftovers
# carry over between cruises.
# Use it with:  const Provisions = preload("res://scripts/provisions.gd")
#               var prov = Provisions.new(400)
# This script never touches the game's money: buy() returns the cost and the game pays.

const LINES := ["food", "drink", "gifts"]
const DEFAULT_CAPACITY := 360      # units the hold takes, all three lines together
const OUT_PENALTY := 6.0           # happiness lost when a passenger gets the substitute
const SAFETY := 1.1                # recommended() buys this much more than the average need
# The game may scale the per-passenger demand rates to suit the ship (a ship whose
# only fun is the bar drinks a lot more). 1.0 means the stock rates in LINE_INFO.
static var rate_scale := {"food": 1.0, "drink": 1.0, "gifts": 1.0}
const LOW := 0.1                   # a tenth short of the list or more is worth a word on arrival in port
const CHEAP_AT := 0.75             # port multiplier at or below this is flagged a bargain
const DEAR_AT := 1.5               # port multiplier at or above this is flagged a rip-off

# room: the DEFS key in game.gd that sells this line. rate: sales per passenger per day.
const LINE_INFO := {
	"food": {"name": "Food", "room": "buffet", "room_name": "Buffet", "unit": "meal", "rate": 1.0, "default_tier": "decent"},
	"drink": {"name": "Drink", "room": "bar", "room_name": "Bar", "unit": "drink", "rate": 1.0, "default_tier": "standard"},
	"gifts": {"name": "Gifts", "room": "shop", "room_name": "Gift Shop", "unit": "souvenir", "rate": 0.6, "default_tier": "standard"},
}

# Cheapest first. Food is served fanciest first (it goes off soonest).
const TIER_ORDER := {
	"food": ["slop", "decent", "fancy"],
	"drink": ["standard"],
	"gifts": ["standard"],
}

# cost: list price per unit. happy: added to the happiness the room normally gives.
# price_mult: what the room can charge, times its normal price. spoil: fraction lost per day.
const TIERS := {
	"food": {
		"slop": {"name": "Mystery Slop", "cost": 1.4, "happy": -2.5, "price_mult": 0.9, "spoil": 0.03,
			"desc": "Grey, warm and technically food. Keeps for ever because nothing will eat it, bacteria included."},
		"decent": {"name": "Decent Grub", "cost": 4.2, "happy": 0.0, "price_mult": 1.0, "spoil": 0.08,
			"desc": "Chips with everything. Nobody writes home about it, nobody writes to the papers either."},
		"fancy": {"name": "Posh Nosh", "cost": 7.5, "happy": 3.0, "price_mult": 1.35, "spoil": 0.16,
			"desc": "Things on a bed of other things, with a drizzle. Goes off if you look at it sternly."},
	},
	"drink": {
		"standard": {"name": "Booze & Fizz", "cost": 2.4, "happy": 0.0, "price_mult": 1.0, "spoil": 0.0,
			"desc": "Lager, wine from a box and something blue. Never goes off. Arguably never was on."},
	},
	"gifts": {
		"standard": {"name": "Tat & Trinkets", "cost": 6.5, "happy": 0.0, "price_mult": 1.0, "spoil": 0.0,
			"desc": "Fridge magnets, novelty tea towels and a snow globe of the car park. Keeps indefinitely, alas."},
	},
}

# Per-port price multipliers. Anything not listed costs list price (1.0).
# The notes are shown in the buying panel next to a flagged bargain or rip-off.
const PORT_PRICES := {
	"port_sunburn": {"food": 1.0, "drink": 1.0, "gifts": 0.9,
		"notes": {}},
	"flipflop_cay": {"food": 1.3, "drink": 1.1, "gifts": 0.7,
		"notes": {"gifts": "Unclaimed flip-flops, sold by the sack. Mostly lefts."}},
	"sangria_sands": {"food": 1.0, "drink": 0.5, "gifts": 1.1,
		"notes": {"drink": "They sell it by the bucket. You may keep the bucket."}},
	"lilo_lagoon": {"food": 1.9, "drink": 1.3, "gifts": 1.2,
		"notes": {"food": "Unspoilt paradise. One shop. It sells a coconut."}},
	"scaffoldia": {"food": 1.1, "drink": 1.0, "gifts": 0.6,
		"notes": {"gifts": "Souvenir scaffold clamps. There is a great deal of stock."}},
	"crumblios": {"food": 0.7, "drink": 0.9, "gifts": 1.2,
		"notes": {"food": "Olives, bread, more olives. Cheap as rubble."}},
	"toga_major": {"food": 0.9, "drink": 0.7, "gifts": 1.3,
		"notes": {"drink": "Wine by the amphora. Philosophy thrown in free."}},
	"columnopolis": {"food": 1.3, "drink": 1.3, "gifts": 2.0,
		"notes": {"gifts": "A gift shop behind every pillar and a cartel behind every gift shop."}},
	"longjohn_inlet": {"food": 0.55, "drink": 1.5, "gifts": 1.0,
		"notes": {"food": "Herring. So much herring. Please take the herring.",
			"drink": "A pint here needs a co-signer."}},
	"nippy_haven": {"food": 1.2, "drink": 1.6, "gifts": 1.1,
		"notes": {"drink": "Taxed by the sip to keep everyone sensible. It has not worked."}},
	"shiverdal": {"food": 1.4, "drink": 1.9, "gifts": 1.2,
		"notes": {"drink": "Every bottle arrives by husky. The huskies have a union."}},
	"knitwear_sound": {"food": 1.3, "drink": 1.8, "gifts": 2.2,
		"notes": {"gifts": "Hand-knitted jumpers at glacier-melting prices.",
			"drink": "Chilled with genuine glacier. The glacier invoices separately."}},
}

# What a passenger thinks when a room has run out. Shown as a complaint by the game.
const COMPLAINTS := {
	"food": [
		"The buffet is serving crackers and regret",
		"Dinner was a photograph of a sandwich",
		"I queued for a single cold chip",
		"The chef handed me a napkin and said 'imagine'",
	],
	"drink": [
		"The bar is serving tap water with an umbrella in it",
		"My cocktail was squash. Warm squash.",
		"The barman mimed a gin and tonic at me",
		"Bar has run dry. I am now aware of the other passengers.",
	],
	"gifts": [
		"The gift shop sold me an empty carrier bag",
		"Nothing left in the shop but the shelves",
		"My souvenir is a receipt for no souvenir",
		"Gift shop offered me a pebble from the car park",
	],
}

# What gets handed over when the line has run out (for tooltips and reports).
const SUBSTITUTES := {
	"food": "Crackers & Regret",
	"drink": "Tap Water Surprise",
	"gifts": "An Empty Carrier Bag",
}

var capacity: int = DEFAULT_CAPACITY
var stock: Dictionary = {}       # stock[line][tier] -> int units
var stats: Dictionary = {}       # running totals since reset_stats(); see reset_stats()


# A commission has the Bar padlocked from gangway to gangway (scripts/charters.gd sets it): the shopping list leaves the
# drink ashore. Bought all the same, it sat in the Hold of the ship of 200 all week, 770 units of her 2,000, and was
# still there for the next cruise, which sailed with half its food and 165 to 358 customers at an empty Buffet.
var dry := false


func _init(p_capacity: int = DEFAULT_CAPACITY) -> void:
	capacity = maxi(0, p_capacity)
	for line in LINES:
		var tiers := {}
		var order: Array = TIER_ORDER[line]
		for t in order:
			tiers[t] = 0
		stock[line] = tiers
	reset_stats()


# ---------------------------------------------------------------- static data helpers
static func is_line(line: String) -> bool:
	return LINES.has(line)


# The tier ids for a line, cheapest first ([] for an unknown line).
static func tiers_of(line: String) -> Array:
	var order: Array = TIER_ORDER.get(line, [])
	return order.duplicate()


# A real tier id for the line: `tier` if it exists, otherwise the line's default.
static func resolve_tier(line: String, tier: String = "") -> String:
	if not LINES.has(line):
		return ""
	var tiers: Dictionary = TIERS[line]
	if tiers.has(tier):
		return tier
	var info: Dictionary = LINE_INFO[line]
	var def: String = info["default_tier"]
	return def


# The tier's data dictionary (name, cost, happy, price_mult, spoil, desc), or {}.
static func tier_info(line: String, tier: String = "") -> Dictionary:
	var t := resolve_tier(line, tier)
	if t == "":
		return {}
	var tiers: Dictionary = TIERS[line]
	var d: Dictionary = tiers[t]
	return d


# Which line a room type sells from: "buffet" -> "food", "bar" -> "drink", "shop" -> "gifts", else "".
static func line_for_room(room_type: String) -> String:
	for line in LINES:
		var info: Dictionary = LINE_INFO[line]
		if info["room"] == room_type:
			return line
	return ""


# This port's price multiplier for a line (1.0 for unknown ports or lines).
static func port_multiplier(line: String, port_id: String) -> float:
	var p: Dictionary = PORT_PRICES.get(port_id, {})
	var m: float = float(p.get(line, 1.0))
	return m


# What one unit costs in this port, to the cent.
static func unit_price(line: String, tier: String, port_id: String) -> float:
	var info := tier_info(line, tier)
	if info.is_empty():
		return 0.0
	var cost: float = info["cost"]
	return snappedf(cost * port_multiplier(line, port_id), 0.01)


# Is this line a speciality here?  {"kind": "cheap" | "dear" | "", "mult": float, "note": String}
static func speciality(line: String, port_id: String) -> Dictionary:
	var m := port_multiplier(line, port_id)
	var kind := ""
	if m <= CHEAP_AT:
		kind = "cheap"
	elif m >= DEAR_AT:
		kind = "dear"
	var p: Dictionary = PORT_PRICES.get(port_id, {})
	var notes: Dictionary = p.get("notes", {})
	var note: String = str(notes.get(line, "")) if kind != "" else ""
	return {"kind": kind, "mult": m, "note": note}


# Units to load for `pax` passengers over `days` days, serving food of `food_tier`.
# Allows a safety margin on every line and, for food, what will go off on the way.
# Ignores what is already in the hold and how big the hold is - see shortfall() / autofill_plan().
#   {"food": int, "drink": int, "gifts": int, "total": int}
static func recommended(pax: int, days: int, food_tier: String = "decent") -> Dictionary:
	var out := {}
	var total := 0
	for line in LINES:
		var info: Dictionary = LINE_INFO[line]
		var rate: float = float(info["rate"]) * float(rate_scale.get(line, 1.0))
		var per_day: float = float(maxi(0, pax)) * rate * SAFETY
		var need := 0.0
		if line == "food":
			var spoil: float = tier_info("food", food_tier)["spoil"]
			# Work backwards from the last day: each earlier day must also carry
			# what the later days need, plus what will rot overnight.
			for i in maxi(0, days):
				need = per_day + need / (1.0 - spoil)
		else:
			need = per_day * float(maxi(0, days))
		var n := int(ceil(need - 0.0001))
		out[line] = n
		total += n
	out["total"] = total
	return out


# List-price cost (or this port's cost, if port_id is given) of a set of units,
# e.g. the dictionary recommended() returns.
static func cost_of(units: Dictionary, food_tier: String = "decent", port_id: String = "") -> float:
	var total := 0.0
	for line in LINES:
		var n: int = int(units.get(line, 0))
		total += unit_price(line, food_tier if line == "food" else "", port_id) * float(n)
	return snappedf(total, 0.01)


# ---------------------------------------------------------------- stock readouts
# Units of one line in the hold (all tiers), or of one tier if `tier` is given.
func units(line: String, tier: String = "") -> int:
	if not stock.has(line):
		return 0
	var tiers: Dictionary = stock[line]
	if tier != "":
		return int(tiers.get(tier, 0))
	var n := 0
	for t in tiers:
		n += int(tiers[t])
	return n


# Everything in the hold.
func total_units() -> int:
	var n := 0
	for line in LINES:
		n += units(line)
	return n


func free_space() -> int:
	return maxi(0, capacity - total_units())


# The tier the next sale on this line will be served from ("" if the line has run out).
func serving_tier(line: String) -> String:
	if not stock.has(line):
		return ""
	var order: Array = TIER_ORDER[line]
	for i in range(order.size() - 1, -1, -1):
		var t: String = order[i]
		if units(line, t) > 0:
			return t
	return ""


# Roughly how many days this line will last for `pax` passengers (ignores spoilage).
func days_cover(line: String, pax: int) -> float:
	if not LINES.has(line) or pax <= 0:
		return 0.0
	var info: Dictionary = LINE_INFO[line]
	var rate: float = info["rate"]
	return float(units(line)) / (float(pax) * rate)


# One line for a HUD label, e.g. "Hold 356/400   Food 144   Drink 132   Gifts 80".
# A line that has run out reads "OUT".
func summary() -> String:
	var s := "Hold %d/%d" % [total_units(), capacity]
	for line in LINES:
		var info: Dictionary = LINE_INFO[line]
		var n := units(line)
		s += "   %s %s" % [info["name"], str(n) if n > 0 else "OUT"]
	return s


# ---------------------------------------------------------------- buying
# How many of the requested units would actually be loaded (limited by free hold space).
func fit(wanted: int) -> int:
	return clampi(wanted, 0, free_space())


# What buy() would charge for the same arguments (units over capacity are not charged for).
func quote(line: String, tier: String, wanted: int, port_id: String) -> float:
	if not LINES.has(line):
		return 0.0
	return snappedf(unit_price(line, tier, port_id) * float(fit(wanted)), 0.01)


# The most units of this line the hold and the given money allow.
func max_affordable(line: String, tier: String, port_id: String, money: float) -> int:
	var price := unit_price(line, tier, port_id)
	if price <= 0.0 or money <= 0.0:
		return 0
	return mini(free_space(), int(floor(money / price + 0.0001)))


# Load up to `wanted` units and return the cost to charge (0.0 if nothing was loaded).
# Never touches money: the caller checks quote() against its funds and deducts the result.
func buy(line: String, tier: String, wanted: int, port_id: String) -> float:
	if not LINES.has(line):
		return 0.0
	var t := resolve_tier(line, tier)
	var n := fit(wanted)
	if n <= 0:
		return 0.0
	var cost := snappedf(unit_price(line, t, port_id) * float(n), 0.01)
	var tiers: Dictionary = stock[line]
	tiers[t] = int(tiers[t]) + n
	var bought: Dictionary = stats["bought"]
	bought[line] = int(bought[line]) + n
	stats["spent"] = float(stats["spent"]) + cost
	return cost


# recommended() minus what is already aboard, per line (never negative).
#   {"food": int, "drink": int, "gifts": int, "total": int}
func shortfall(pax: int, days: int, food_tier: String = "decent") -> Dictionary:
	var rec := recommended(pax, days, food_tier)
	var out := {}
	var total := 0
	for line in LINES:
		var want: int = int(rec[line])
		var n := maxi(0, want - units(line))
		if dry and line == "drink":
			n = 0      # nobody is to be served one, so none is wanted: what is aboard already stays where it is
		out[line] = n
		total += n
	out["total"] = total
	return out


# A few words for the arrival in a port of call when what is aboard will not see the cruise out: "" when it will.
static func low_note(prov, pax: int, days: int) -> String:
	var short: int = int(prov.shortfall(pax, days)["total"])
	if short < maxi(20, int(LOW * float(recommended(pax, days)["total"]))) or prov.free_space() == 0:
		return ""
	return " The hold is %d units short for the days left: the Provisions button works here too." % short


# What "auto-fill to recommended" should buy here with this much money.
# Tops every line up towards recommended(); if the hold or the money cannot stretch
# to all of it, every line is cut back in proportion (and "short" is true).
#   {"food": int, "drink": int, "gifts": int, "total": int, "cost": float, "short": bool}
func autofill_plan(pax: int, days: int, food_tier: String, port_id: String, money: float) -> Dictionary:
	var want := shortfall(pax, days, food_tier)
	var plan := {}
	var short := false
	var total: int = int(want["total"])
	var scale := 1.0
	if total > free_space():
		scale = float(free_space()) / float(total)
		short = true
	for line in LINES:
		plan[line] = int(floor(float(int(want[line])) * scale + 0.0001))
	var cost := cost_of(plan, food_tier, port_id)
	if cost > money:
		short = true
		var cut := maxf(0.0, money) / cost
		for line in LINES:
			plan[line] = int(floor(float(int(plan[line])) * cut))
		cost = cost_of(plan, food_tier, port_id)
	var sum := 0
	for line in LINES:
		sum += int(plan[line])
	plan["total"] = sum
	plan["cost"] = cost
	plan["short"] = short
	return plan


# ---------------------------------------------------------------- using it up
# One sale on this line. Takes a unit (fanciest tier first) and says what was served:
#   {"line", "ok": bool, "tier": String, "tier_name": String, "happy": float,
#    "price_mult": float, "complaint": String, "left": int}
# In stock:  ok = true, happy is the tier's modifier (add it to the room's usual joy),
#            price_mult scales the room's price, complaint is "".
# Run out:   ok = false, tier "", tier_name is the miserable substitute, happy is
#            -OUT_PENALTY, price_mult 0.0 (charge nothing) and complaint is a line to show.
# Complaints rotate in order; pass an rng to pick one at random instead.
func consume(line: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if not LINES.has(line):
		return {"line": line, "ok": true, "tier": "", "tier_name": "", "happy": 0.0,
			"price_mult": 1.0, "complaint": "", "left": 0}
	var t := serving_tier(line)
	if t == "":
		var missed: Dictionary = stats["missed"]
		var lines: Array = COMPLAINTS[line]
		var idx: int = int(missed[line]) % lines.size()
		if rng != null:
			idx = rng.randi_range(0, lines.size() - 1)
		missed[line] = int(missed[line]) + 1
		return {"line": line, "ok": false, "tier": "", "tier_name": SUBSTITUTES[line],
			"happy": -OUT_PENALTY, "price_mult": 0.0, "complaint": lines[idx], "left": 0}
	var tiers: Dictionary = stock[line]
	tiers[t] = int(tiers[t]) - 1
	var served: Dictionary = stats["served"]
	served[line] = int(served[line]) + 1
	var info := tier_info(line, t)
	var happy: float = info["happy"]
	var mult: float = info["price_mult"]
	return {"line": line, "ok": true, "tier": t, "tier_name": info["name"], "happy": happy,
		"price_mult": mult, "complaint": "", "left": units(line)}


# Day rollover: some of the food goes off (fancier food faster). Drink and gifts keep.
#   {"lost": {"slop": int, "decent": int, "fancy": int}, "total": int, "text": String}
# "text" is a ready-made announcement, "" if nothing was lost.
# Fractions round to the nearest unit; pass an rng to round them by chance instead.
func end_of_day(rng: RandomNumberGenerator = null) -> Dictionary:
	var lost := {}
	var total := 0
	var tiers: Dictionary = stock["food"]
	var order: Array = TIER_ORDER["food"]
	for tv in order:
		var t: String = tv
		var have: int = int(tiers[t])
		var rate: float = tier_info("food", t)["spoil"]
		var exact := float(have) * rate
		var n := int(floor(exact))
		var frac := exact - float(n)
		if rng != null:
			if rng.randf() < frac:
				n += 1
		elif frac >= 0.5:
			n += 1
		n = clampi(n, 0, have)
		tiers[t] = have - n
		lost[t] = n
		total += n
	stats["spoiled"] = int(stats["spoiled"]) + total
	var text := ""
	if total > 0:
		text = "%d %s of food went off overnight. The seagulls are delighted." % [total, "unit" if total == 1 else "units"]
	return {"lost": lost, "total": total, "text": text}


# ---------------------------------------------------------------- cruise report
# Zero the running totals (call at the start of each cruise).
#   stats = {"spent": float, "spoiled": int,
#            "bought": {line: int}, "served": {line: int}, "missed": {line: int}}
func reset_stats() -> void:
	stats = {"spent": 0.0, "spoiled": 0, "bought": {}, "served": {}, "missed": {}}
	for line in LINES:
		stats["bought"][line] = 0
		stats["served"][line] = 0
		stats["missed"][line] = 0


# Customers sent away with the substitute since reset_stats(), all lines.
func total_missed() -> int:
	var n := 0
	var missed: Dictionary = stats["missed"]
	for line in LINES:
		n += int(missed[line])
	return n


# A few lines for the end-of-cruise report (ends with a newline).
func report_text() -> String:
	var spent: float = stats["spent"]
	var t := "Provisions:    -$%d  (%d units of food went off)\n" % [int(round(spent)), int(stats["spoiled"])]
	var missed: Dictionary = stats["missed"]
	for line in LINES:
		var n: int = int(missed[line])
		if n > 0:
			var info: Dictionary = LINE_INFO[line]
			t += "  %s ran out of stock: %d customers got %s\n" % [info["room_name"], n, SUBSTITUTES[line]]
	return t


# ---------------------------------------------------------------- save / load
# What is in the hold, safe for JSON. The cruise's running totals are not saved, and nor
# is the static rate_scale (the game works that out again).
#   {"capacity": int, "stock": {line: {tier: int}}}
func save_state() -> Dictionary:
	var out := {}
	for line in LINES:
		var tiers: Dictionary = stock[line]
		var row := {}
		for t in tiers:
			row[str(t)] = int(tiers[t])
		out[line] = row
	return {"capacity": capacity, "stock": out}


# Missing keys keep what is there now; unknown lines and tiers and junk values are ignored.
# Stock is not trimmed to the capacity: nothing is thrown overboard on loading.
func load_state(d: Dictionary) -> void:
	var cap = d.get("capacity")
	if cap is float or cap is int:
		capacity = maxi(0, int(cap))
	var saved = d.get("stock")
	if not (saved is Dictionary):
		return
	for line in LINES:
		var row = saved.get(line)
		if not (row is Dictionary):
			continue
		var tiers: Dictionary = stock[line]
		for t in tiers:
			var n = row.get(t)
			if n is float or n is int:
				tiers[t] = maxi(0, int(n))
