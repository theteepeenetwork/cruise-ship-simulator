extends RefCounted
# Cruise Shipulator - excursion planning: what the shore desk sells, for how much, and
# what sort of coach takes the passengers there (and, with luck, back).
# Instance state for the player's choices plus one cruise's sales stats (the game holds one
# instance). No nodes and no randomness: the game rolls the dice.
# Use it with:  const Excursions = preload("res://scripts/excursions.gd")
#
# THE IDEA IN A MINUTE
#   Every port in ports.gd has an "excursions" array. For each one the player chooses
#   whether to offer it, a price level (Bargain / Standard / Premium) and a coach (old
#   banger / standard / luxury). offer(port_id) hands back copies of the port's excursion
#   dictionaries with price, cost, risk and appeal already adjusted, so code that reads
#   name/price/cost/capacity/risk/duration/appeal carries on working, plus:
#     "base_price"  the list price from ports.gd
#     "level"       0..2, "coach" a COACHES key, "offered" bool
#     "uptake"      multiply the chance a passenger buys by this (cheap = keen)
#     "joy_adj"     add to the happiness a passenger gets from the trip

const Ports = preload("res://scripts/ports.gd")

# ---------------------------------------------------------------- balance
const LEVEL_BARGAIN := 0
const LEVEL_STANDARD := 1
const LEVEL_PREMIUM := 2
const LEVEL_NAMES := ["Bargain", "Standard", "Premium"]
const PRICE_MULT := [0.75, 1.0, 1.35]      # ticket price by level (rounded to a whole dollar)
const UPTAKE_MULT := [1.3, 1.0, 0.65]      # how keen passengers are to buy at that price
const PRICE_JOY := [3.0, 0.0, -3.0]        # happiness adjustment for what they paid

const DEFAULT_LEVEL := LEVEL_STANDARD
const DEFAULT_COACH := "standard"
const COACH_IDS := ["banger", "standard", "luxury"]
# cost and risk are multipliers; joy is added to joy_adj and to the excursion's appeal.
const COACHES := {
	"banger": {"name": "Old Banger", "cost": 0.7, "risk": 1.8, "joy": -1.0,
		"desc": "Three wheels on the wagon. The fourth is in the boot, for luck."},
	"standard": {"name": "Coach", "cost": 1.0, "risk": 1.0, "joy": 0.0,
		"desc": "A coach. It has seats and a driver called Keith."},
	"luxury": {"name": "Luxury", "cost": 1.4, "risk": 0.3, "joy": 2.0,
		"desc": "Air conditioning, a toilet, and a driver who has read the map."},
}
const RISK_MAX := 0.95        # however bad the coach, there is always a chance it makes it
const APPEAL_MIN := 1.0
const APPEAL_MAX := 10.0
const QUAY_UPTAKE := 0.25     # share of would-be customers who still buy on the quay (no desk)
const SEATS_FOR := 40         # the seats in ports.gd are what a ship carrying this many is offered: a bigger one gets more coaches

# ---------------------------------------------------------------- state
var plan := {}          # "port_id|name" -> {"offered": bool, "level": int, "coach": String}
var stats := {}         # "port_id|name" -> {"port", "name", "sales", "income", "cost", "late"}
var turned_away := {}   # port_id -> int
var tender := {}        # port_id -> true where the ship calls by tender: a quarter fewer seats on every trip (Ports.TENDER_SEATS). Set by the game
var carried := 0        # the people the ship carries: past SEATS_FOR of them every trip lays on more seats in proportion. Set by the game


# ---------------------------------------------------------------- lookups
static func _key(port_id: String, ex_name: String) -> String:
	return port_id + "|" + ex_name


# The port's raw excursion dictionary, or {} if the port or the name is unknown.
static func base(port_id: String, ex_name: String) -> Dictionary:
	var p: Dictionary = Ports.get_port(port_id)
	if p.is_empty():
		return {}
	var list: Array = p.get("excursions", [])
	for e in list:
		var ex: Dictionary = e
		if str(ex["name"]) == ex_name:
			return ex
	return {}


static func exists(port_id: String, ex_name: String) -> bool:
	return not base(port_id, ex_name).is_empty()


static func coach_name(coach: String) -> String:
	if not COACHES.has(coach):
		return ""
	var c: Dictionary = COACHES[coach]
	return str(c["name"])


func _entry(port_id: String, ex_name: String) -> Dictionary:
	var k: String = _key(port_id, ex_name)
	if plan.has(k):
		var e: Dictionary = plan[k]
		return e
	return {"offered": true, "level": DEFAULT_LEVEL, "coach": DEFAULT_COACH}


# The stored entry to write to, or {} for an unknown port or excursion.
func _edit(port_id: String, ex_name: String) -> Dictionary:
	if not exists(port_id, ex_name):
		return {}
	var k: String = _key(port_id, ex_name)
	if not plan.has(k):
		plan[k] = {"offered": true, "level": DEFAULT_LEVEL, "coach": DEFAULT_COACH}
	var e: Dictionary = plan[k]
	return e


# ---------------------------------------------------------------- getters / setters
func is_offered(port_id: String, ex_name: String) -> bool:
	if not exists(port_id, ex_name):
		return false
	var on: bool = _entry(port_id, ex_name)["offered"]
	return on


func level_of(port_id: String, ex_name: String) -> int:
	var lvl: int = _entry(port_id, ex_name)["level"]
	return lvl


func coach_of(port_id: String, ex_name: String) -> String:
	var c: String = _entry(port_id, ex_name)["coach"]
	return c


func set_offered(port_id: String, ex_name: String, on: bool) -> void:
	var e: Dictionary = _edit(port_id, ex_name)
	if not e.is_empty():
		e["offered"] = on


# Levels outside 0..2 are clamped.
func set_level(port_id: String, ex_name: String, level: int) -> void:
	var e: Dictionary = _edit(port_id, ex_name)
	if not e.is_empty():
		e["level"] = clampi(level, LEVEL_BARGAIN, LEVEL_PREMIUM)


# An unknown coach id is ignored.
func set_coach(port_id: String, ex_name: String, coach: String) -> void:
	if not COACHES.has(coach):
		return
	var e: Dictionary = _edit(port_id, ex_name)
	if not e.is_empty():
		e["coach"] = coach


# ---------------------------------------------------------------- what is on sale
func _effective(port_id: String, ex: Dictionary) -> Dictionary:
	var ex_name: String = str(ex["name"])
	var e: Dictionary = _entry(port_id, ex_name)
	var level: int = e["level"]
	var coach: String = e["coach"]
	var c: Dictionary = COACHES[coach]
	var base_price: float = float(ex["price"])
	var p_mult: float = PRICE_MULT[level]
	var p_joy: float = PRICE_JOY[level]
	var c_cost: float = c["cost"]
	var c_risk: float = c["risk"]
	var c_joy: float = c["joy"]
	var d: Dictionary = ex.duplicate(true)
	d["base_price"] = base_price
	d["price"] = maxf(1.0, roundf(base_price * p_mult))
	d["cost"] = snappedf(float(ex["cost"]) * c_cost, 0.01)
	d["risk"] = clampf(float(ex["risk"]) * c_risk, 0.0, RISK_MAX)
	d["appeal"] = clampf(float(ex["appeal"]) + c_joy, APPEAL_MIN, APPEAL_MAX)
	d["level"] = level
	d["coach"] = coach
	d["offered"] = e["offered"]
	d["uptake"] = UPTAKE_MULT[level]
	d["joy_adj"] = p_joy + c_joy
	var seats: int = seats_for(int(ex["capacity"]), carried)
	d["capacity"] = seats
	if tender.has(port_id):
		d["capacity"] = maxi(1, int(floor(float(seats) * Ports.TENDER_SEATS)))      # the boats ashore are small, and the coach will not wait
	return d


# The seats a trip has for a ship carrying this many: what ports.gd lists up to SEATS_FOR, and more in proportion past it,
# so that a ship of 200 is not offered the coach that suited a ship of 40.
static func seats_for(listed: int, people: int) -> int:
	if people <= SEATS_FOR:
		return listed
	return int(ceil(float(listed) * float(people) / float(SEATS_FOR)))


# What the game knows that the brochure needs: which ports are by tender, and how many the ship carries.
func fit(by_tender: Dictionary, people: int) -> void:
	tender = by_tender
	carried = people


# Every excursion of the port with the player's choices applied, each with an "offered"
# bool. [] for an unknown port.
func all_for(port_id: String) -> Array:
	var out: Array = []
	var p: Dictionary = Ports.get_port(port_id)
	if p.is_empty():
		return out
	var list: Array = p.get("excursions", [])
	for e in list:
		var ex: Dictionary = e
		out.append(_effective(port_id, ex))
	return out


# Only the excursions the player is selling at that port.
func offer(port_id: String) -> Array:
	var out: Array = []
	for e in all_for(port_id):
		var d: Dictionary = e
		var on: bool = d["offered"]
		if on:
			out.append(d)
	return out


# Everything offered, standard price, standard coach, for the given stops (Array of port
# ids; unknown ids are skipped). Other ports are left alone.
func auto_plan(stops: Array) -> void:
	for s in stops:
		var port_id: String = str(s)
		var p: Dictionary = Ports.get_port(port_id)
		if p.is_empty():
			continue
		var list: Array = p.get("excursions", [])
		for e in list:
			var ex: Dictionary = e
			plan[_key(port_id, str(ex["name"]))] = {"offered": true, "level": DEFAULT_LEVEL, "coach": DEFAULT_COACH}


# Rough estimate for one visit if `takers` passengers fancy a trip at that port. They
# spread over the offered excursions by appeal, each excursion keeps its uptake share of
# its crowd, and nobody sells more seats than the coach has. Without an Excursion Desk
# only QUAY_UPTAKE of them find the man with the clipboard on the quay.
func forecast(port_id: String, takers: int, has_desk: bool) -> Dictionary:
	var out := {"sales": 0, "income": 0.0, "cost": 0.0, "margin": 0.0}
	var list: Array = offer(port_id)
	if list.is_empty() or takers <= 0:
		return out
	var want: float = float(takers)
	if not has_desk:
		want *= QUAY_UPTAKE
	var total_appeal := 0.0
	for e in list:
		var d: Dictionary = e
		total_appeal += float(d["appeal"])
	if total_appeal <= 0.0:
		return out
	var sales := 0
	var income := 0.0
	var cost := 0.0
	for e in list:
		var d: Dictionary = e
		var keen: float = want * float(d["appeal"]) / total_appeal * float(d["uptake"])
		var n: int = mini(int(d["capacity"]), int(roundf(keen)))
		sales += n
		income += float(n) * float(d["price"])
		cost += float(n) * float(d["cost"])
	out["sales"] = sales
	out["income"] = income
	out["cost"] = cost
	out["margin"] = income - cost
	return out


# ---------------------------------------------------------------- stats
func _stat(port_id: String, ex_name: String) -> Dictionary:
	var k: String = _key(port_id, ex_name)
	if not stats.has(k):
		stats[k] = {"port": port_id, "name": ex_name, "sales": 0, "income": 0.0, "cost": 0.0, "late": 0, "refunded": 0}
	var s: Dictionary = stats[k]
	return s


# One ticket sold: `price` is what the passenger paid, `cost` what the trip cost us.
func record_sale(port_id: String, ex_name: String, price: float, cost: float) -> void:
	var s: Dictionary = _stat(port_id, ex_name)
	s["sales"] = int(s["sales"]) + 1
	s["income"] = float(s["income"]) + price
	s["cost"] = float(s["cost"]) + cost


# A ticket handed back: they missed the coach. It was still sold, and still counts as sold; the money has gone back.
func record_refund(port_id: String, ex_name: String, price: float, cost: float) -> void:
	var s: Dictionary = _stat(port_id, ex_name)
	s["refunded"] = int(s["refunded"]) + 1
	s["income"] = float(s["income"]) - price
	s["cost"] = float(s["cost"]) - cost


# The coach broke down or came back late.
func record_late(port_id: String, ex_name: String) -> void:
	var s: Dictionary = _stat(port_id, ex_name)
	s["late"] = int(s["late"]) + 1


# A passenger wanted an excursion at this port and could not book one.
func record_turned_away(port_id: String) -> void:
	turned_away[port_id] = int(turned_away.get(port_id, 0)) + 1


func reset_stats() -> void:
	stats.clear()
	turned_away.clear()


func total_sales() -> int:
	var n := 0
	for k in stats:
		var s: Dictionary = stats[k]
		n += int(s["sales"])
	return n


func total_income() -> float:
	var v := 0.0
	for k in stats:
		var s: Dictionary = stats[k]
		v += float(s["income"])
	return v


func total_margin() -> float:
	var v := 0.0
	for k in stats:
		var s: Dictionary = stats[k]
		v += float(s["income"]) - float(s["cost"])
	return v


func total_refunded() -> int:
	var n := 0
	for k in stats:
		var s: Dictionary = stats[k]
		n += int(s["refunded"])
	return n


func total_late() -> int:
	var n := 0
	for k in stats:
		var s: Dictionary = stats[k]
		n += int(s["late"])
	return n


func total_turned_away() -> int:
	var n := 0
	for k in turned_away:
		n += int(turned_away[k])
	return n


static func _dollars(v: float) -> String:
	# Whole dollars, and the odd cents dropped, as in the report's own column: the two are read side by side.
	var n: int = int(absf(v))
	return ("-$%d" % n) if v <= -1.0 else ("$%d" % n)


# One to three short lines for the end-of-cruise report, "" if nothing happened.
func report_text() -> String:
	var lines: Array = []
	var sold: int = total_sales()
	if sold > 0:
		var best: Dictionary = {}
		for k in stats:
			var s: Dictionary = stats[k]
			if best.is_empty() or int(s["sales"]) > int(best["sales"]):
				best = s
		var margin: float = total_margin()
		var verdict: String = "profit" if margin >= 0.0 else "loss (well done)"
		var back: int = total_refunded()      # people who missed the coach and had their money returned
		lines.append("Excursions: %d sold%s, %s %s. Best seller: %s (%d)." % [
			sold, "" if back == 0 else " (%d refunded)" % back, _dollars(absf(margin)), verdict, str(best["name"]), int(best["sales"])])
	var late: int = total_late()
	if late > 0:
		var worst: Dictionary = {}
		for k in stats:
			var s: Dictionary = stats[k]
			if int(s["late"]) > 0 and (worst.is_empty() or int(s["late"]) > int(worst["late"])):
				worst = s
		if late == 1:
			lines.append("One passenger came back late from %s. The ship very nearly left without them." % str(worst["name"]))
		else:
			lines.append("%d passengers came back late on broken-down coaches. Worst: %s (%d)." % [late, str(worst["name"]), int(worst["late"])])
	var turned: int = total_turned_away()
	if turned == 1:
		lines.append("One passenger wanted a trip and could not get one. They waved the coach off.")
	elif turned > 1:
		lines.append("%d passengers wanted a trip and could not get one. They waved the coach off." % turned)
	return "\n".join(PackedStringArray(lines))


# ---------------------------------------------------------------- save / load
# The player's plan, safe for JSON. The cruise's sales stats are not saved.
#   {"plan": {"port_id|name": {"offered": bool, "level": int, "coach": String}}}
func save_state() -> Dictionary:
	var out := {}
	for k in plan:
		var e: Dictionary = plan[k]
		out[str(k)] = {"offered": bool(e["offered"]), "level": int(e["level"]), "coach": str(e["coach"])}
	return {"plan": out}


# Replaces the plan with the saved one. A missing "plan" leaves everything as it is;
# entries for excursions that no longer exist, and junk values, are skipped.
func load_state(d: Dictionary) -> void:
	var saved = d.get("plan")
	if not (saved is Dictionary):
		return
	plan = {}
	for k in saved:
		var e = saved[k]
		var key: String = str(k)
		var cut: int = key.find("|")
		if cut < 0 or not (e is Dictionary):
			continue
		var port_id: String = key.substr(0, cut)
		var ex_name: String = key.substr(cut + 1)
		if not exists(port_id, ex_name):
			continue
		var on = e.get("offered", true)
		var lvl = e.get("level", DEFAULT_LEVEL)
		if on is bool:
			set_offered(port_id, ex_name, on)
		if lvl is float or lvl is int:
			set_level(port_id, ex_name, int(lvl))
		set_coach(port_id, ex_name, str(e.get("coach", DEFAULT_COACH)))
		_edit(port_id, ex_name)      # keep the entry even if every value was junk
