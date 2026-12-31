extends RefCounted
# Cruise Shipulator - the career ladder: goals that pay a bonus and earn "anchors", and
# the company rank those anchors add up to. Pure data and bookkeeping, no nodes.
# The game calls record_cruise(stats) once when a cruise ends and check(stats) whenever it
# likes (after building, hiring, a refit...). Both return the goals that have just been
# completed; each goal completes once. This module never touches the money: the caller
# pays the "reward" of each returned goal.

const Hulls = preload("res://scripts/hulls.gd")
const Ports = preload("res://scripts/ports.gd")

const TIERS := ["early", "mid", "late", "admiral", "captaincy"]
const TIER_NAMES := {"early": "Finding Your Sea Legs", "mid": "Going Concern", "late": "Floating Empire", "admiral": "Ruling the Waves", "captaincy": "The Next Ship"}

# The ladder: `at` is the total of anchors needed to hold the rank.
const RANKS := [
	{"name": "Pedalo Operator", "at": 0},
	{"name": "Deckchair Attendant", "at": 3},
	{"name": "Ferry Botherer", "at": 8},
	{"name": "Captain of Some Repute", "at": 16},
	{"name": "Commodore of Cocktails", "at": 28},
	{"name": "Admiral of the Buffet", "at": 42},
	{"name": "Neptune's Line Manager", "at": 60},      # past every goal a ship of 100 can meet: two of the Admiral's six at the least
]

# Numbers that only mean something at the end of a cruise. A goal that looks at any of
# these is only judged by record_cruise(), never by check().
const CRUISE_SRC := ["profit", "rating", "pax", "furious", "queue_walkouts", "days", "tours_sold", "casino_income", "shop_income", "ports_cruise"]
const MONEY_SRC := ["profit", "money", "casino_income", "shop_income", "t_profit"]
const GOLDEN_RATING := 75.0      # a "golden" cruise is profitable and rated at least this

# conds: every [source, op, target] must hold; the first one is the headline that the
# progress text counts towards. Sources are stats keys, or:
#   room:<type>   how many of that room are built        room_types   kinds of room built
#   staff         all four crew jobs                     ports_cruise distinct ports this cruise (home excluded)
#   cruises       cruises recorded                       t_pax / t_tours / t_profit   career totals
#   t_ports       distinct ports ever called at          s_profit     profitable cruises in a row
#   s_golden      cruises in a row both profitable and rated 75+
#   t_swells      Suite guests sent home happy, career total (stats key "suite_happy" for one cruise)
#   t_spa         Spa treatments given, career total (stats key "spa_visits" for one cruise)
#   t_covers      dinners served at the Captain's Table, career total (stats key "covers")
#   charters_won  commissions kept, career total (scripts/charters.gd keeps the tally)
#   ships_retired, hulls_sailed, here, odd_stars   the Hall of Ships (scripts/hall.gd): ships in it, kinds of the three commanded, cruises on this one, and its stars if it is one of the three
#   stars         what the Shipping Gazette gives the ship (scripts/stars.gd)      follies   how many of the five she owns (scripts/follies.gd)
const GOALS := [
	# ------------------------------------------------------------ early: 1 anchor each
	{"id": "maiden", "tier": "early", "title": "Maiden Voyage", "anchors": 1, "reward": 500.0,
		"desc": "Finish a cruise. Any cruise. Returning with the ship counts.",
		"conds": [["cruises", ">=", 1]]},
	{"id": "in_the_black", "tier": "early", "title": "In the Black", "anchors": 1, "reward": 500.0,
		"desc": "Make $1,000 profit on one cruise. The accountant may stop crying.",
		"conds": [["profit", ">=", 1000]]},
	{"id": "mustnt_grumble", "tier": "early", "title": "Mustn't Grumble", "anchors": 1, "reward": 600.0,
		"desc": "Finish a cruise rated 60 or better. Faint praise is still praise.",
		"conds": [["rating", ">=", 60]]},
	{"id": "two_score", "tier": "early", "title": "Two Score and Seasick", "anchors": 1, "reward": 750.0,
		"desc": "Carry 40 passengers in all. Returning them is assumed.",
		"conds": [["t_pax", ">=", 40]]},
	{"id": "nobody_stormed_off", "tier": "early", "title": "Nobody Stormed Off", "anchors": 1, "reward": 750.0,
		"desc": "A cruise of 10 or more passengers, and not one leaves furious.",
		"conds": [["pax", ">=", 10], ["furious", "<=", 0]]},
	{"id": "mod_cons", "tier": "early", "title": "All Mod Cons", "anchors": 1, "reward": 700.0,
		"desc": "Build six different kinds of room. Yes, the toilets count.",
		"conds": [["room_types", ">=", 6]]},
	{"id": "first_refit", "tier": "early", "title": "Spanner in the Works", "anchors": 1, "reward": 800.0,
		"desc": "Buy any upgrade in the dry dock. The welders need the money.",
		"conds": [["refit_levels", ">=", 1]]},
	{"id": "not_a_fluke", "tier": "early", "title": "Not a Fluke", "anchors": 1, "reward": 1000.0,
		"desc": "Two profitable cruises in a row. Once is luck. Twice is a business.",
		"conds": [["s_profit", ">=", 2]]},
	# ------------------------------------------------------------ mid: 2 anchors each
	{"id": "tidy_sum", "tier": "mid", "title": "A Tidy Sum", "anchors": 2, "reward": 2000.0,
		"desc": "Make $5,000 profit on one cruise. Do not tell the crew.",
		"conds": [["profit", ">=", 5000]]},
	{"id": "full_house", "tier": "mid", "title": "Full House", "anchors": 2, "reward": 1500.0,
		"desc": "Carry 50 passengers on one cruise. Mind the lifeboat count.",
		"conds": [["pax", ">=", 50]]},
	{"id": "hat_trick", "tier": "mid", "title": "Hat Trick", "anchors": 2, "reward": 2000.0,
		"desc": "Three profitable cruises in a row. Head office is suspicious.",
		"conds": [["s_profit", ">=", 3]]},
	{"id": "orderly_queue", "tier": "mid", "title": "An Orderly Queue", "anchors": 2, "reward": 2500.0,
		"desc": "40 or more passengers and nobody gives up in a queue. How British.",
		"conds": [["pax", ">=", 40], ["queue_walkouts", "<=", 0]]},
	{"id": "coach_party", "tier": "mid", "title": "Coach Party", "anchors": 2, "reward": 1500.0,
		"desc": "Sell 25 shore excursions on one cruise. Sunhats are extra.",
		"conds": [["tours_sold", ">=", 25]]},
	{"id": "house_wins", "tier": "mid", "title": "The House Always Wins", "anchors": 2, "reward": 2000.0,
		"desc": "Take $2,000 at the casino on one cruise. Do look sympathetic.",
		"conds": [["casino_income", ">=", 2000]]},
	{"id": "passport_stamps", "tier": "mid", "title": "Passport Stamps", "anchors": 2, "reward": 2500.0,
		"desc": "Call at six different ports over your career. Home does not count.",
		"conds": [["t_ports", ">=", 6]]},
	{"id": "grease_monkey", "tier": "mid", "title": "Grease Monkey", "anchors": 2, "reward": 3000.0,
		"desc": "Buy six upgrade levels in the dry dock. On first-name terms now.",
		"conds": [["refit_levels", ">=", 6]]},
	{"id": "carriage_trade", "tier": "mid", "title": "The Carriage Trade", "anchors": 2, "reward": 2500.0,
		"desc": "Send ten Suite guests home happy, in all. They will mention it at the club.",
		"conds": [["t_swells", ">=", 10]]},
	# ------------------------------------------------------------ late: a refitted 100+ ship
	{"id": "swimming_in_it", "tier": "late", "title": "Swimming in It", "anchors": 3, "reward": 6000.0,
		"desc": "Make $25,000 profit on one cruise. The pool is for passengers.",
		"conds": [["profit", ">=", 25000]]},
	{"id": "five_stars", "tier": "late", "title": "Five Stars, Would Sail", "anchors": 3, "reward": 5000.0,
		"desc": "100 or more passengers, and a rating of 90. Frame the reviews.",
		"conds": [["rating", ">=", 90], ["pax", ">=", 100]]},
	{"id": "small_town", "tier": "late", "title": "Small Town Afloat", "anchors": 3, "reward": 5000.0,
		"desc": "Carry 100 passengers on one cruise. It needs a mayor.",
		"conds": [["pax", ">=", 100]]},
	{"id": "thousand_served", "tier": "late", "title": "A Thousand Served", "anchors": 3, "reward": 6000.0,
		"desc": "Carry 1,000 passengers in all. Most of them even got off again.",
		"conds": [["t_pax", ">=", 1000]]},
	{"id": "serene", "tier": "late", "title": "Suspiciously Serene", "anchors": 3, "reward": 8000.0,
		"desc": "100 or more passengers, none furious and none lost to a queue.",
		"conds": [["pax", ">=", 100], ["furious", "<=", 0], ["queue_walkouts", "<=", 0]]},
	{"id": "gold_taps", "tier": "late", "title": "Gold Taps Throughout", "anchors": 3, "reward": 6000.0,
		"desc": "Take six upgrades to their top level. The shipyard owner retires.",
		"conds": [["refit_maxed", ">=", 6]]},
	{"id": "golden_run", "tier": "late", "title": "Golden Run", "anchors": 3, "reward": 7000.0,
		"desc": "Five cruises in a row, each one profitable and rated 75 or more.",
		"conds": [["s_golden", ">=", 5]]},
	{"id": "world_tour", "tier": "late", "title": "Round the World-ish", "anchors": 3, "reward": 8000.0,
		"desc": "Hold berthing rights at all twelve ports. Collect the full set.",
		"conds": [["unlocked_ports", ">=", 12]]},
	{"id": "floating_resort", "tier": "late", "title": "Floating Resort", "anchors": 2, "reward": 4000.0,
		"desc": "One of every kind of room, casino included, and 100 beds.",
		"conds": [["room_types", ">=", 12], ["beds", ">=", 100]]},
	# ------------------------------------------------------------ admiral: the biggest ship the yard builds, 4 anchors each
	{"id": "full_muster", "tier": "admiral", "title": "Two Hundred Souls", "anchors": 4, "reward": 12000.0,
		"desc": "Carry 200 on one cruise and bring them home rating it 75 or better.",
		"conds": [["pax", ">=", 200], ["rating", ">=", 75]]},
	{"id": "fifty_grand", "tier": "admiral", "title": "The Fifty-Thousand-Dollar Cruise", "anchors": 4, "reward": 15000.0,
		"desc": "Make $50,000 profit on one cruise. The accountant has fainted.",
		"conds": [["profit", ">=", 50000]]},
	{"id": "by_appointment", "tier": "admiral", "title": "By Appointment", "anchors": 4, "reward": 10000.0,
		"desc": "Keep three charters, in all. Peculiar people recommend you.",
		"conds": [["charters_won", ">=", 3]]},
	{"id": "coach_convoy", "tier": "admiral", "title": "Coach Convoy", "anchors": 4, "reward": 10000.0,
		"desc": "Sell 100 shore excursions on one cruise. Keith has hired a cousin.",
		"conds": [["tours_sold", ">=", 100]]},
	{"id": "top_table", "tier": "admiral", "title": "Top Table", "anchors": 4, "reward": 10000.0,
		"desc": "Serve 150 dinners at the Captain's Table, in all. Mind the anecdotes.",
		"conds": [["t_covers", ">=", 150]]},
	{"id": "cucumber_shortage", "tier": "admiral", "title": "Cucumber Shortage", "anchors": 4, "reward": 10000.0,
		"desc": "Give 300 Spa treatments, in all. The salad bar has noticed.",
		"conds": [["t_spa", ">=", 300]]},
	# three more for a ship with nothing left to buy: the Shipping Gazette's stars (scripts/stars.gd) and the follies (scripts/follies.gd)
	{"id": "four_star", "tier": "admiral", "title": "Four Stars", "anchors": 4, "reward": 10000.0,
		"desc": "Be given four stars by the Shipping Gazette. They have eaten here.",
		"conds": [["stars", ">=", 4]]},
	{"id": "five_star", "tier": "admiral", "title": "Five Stars", "anchors": 4, "reward": 15000.0,
		"desc": "Be given all five. The Gazette's man has asked to stay aboard.",
		"conds": [["stars", ">=", 5]]},
	{"id": "because_we_could", "tier": "admiral", "title": "Because We Could", "anchors": 4, "reward": 12000.0,
		"desc": "Own all five follies. Nobody asked why, which was wise.",
		"conds": [["follies", ">=", 5]]},
	# ------------------------------------------------------------ captaincy: a ship in the Hall and another under you (scripts/hall.gd). The first bonus is
	# small on purpose: it is paid to a ship that has just started again on $20,000
	{"id": "second_command", "tier": "captaincy", "title": "Second Command", "anchors": 4, "reward": 2500.0,
		"desc": "Retire a ship to the Hall, and bring the next one home once.",
		"conds": [["ships_retired", ">=", 1], ["here", ">=", 1]]},
	{"id": "three_hulls", "tier": "captaincy", "title": "All Three Hulls", "anchors": 4, "reward": 20000.0,
		"desc": "Command a paddle steamer, a ferry and an icebreaker. One at a time.",
		"conds": [["hulls_sailed", ">=", 3]]},
	{"id": "odd_five", "tier": "captaincy", "title": "Five Stars on a Hull That Did Not Want Them", "anchors": 4, "reward": 25000.0,
		"desc": "All five, on any of the three. The Gazette has asked to see it again.",
		"conds": [["odd_stars", ">=", 5]]},
]

var done := {}                 # goal id -> true
var cruises := 0               # cruises recorded
var t_pax := 0
var t_tours := 0
var t_swells := 0              # Suite guests who went home happy
var t_spa := 0                 # Spa treatments given (scripts/luxury.gd)
var t_covers := 0              # dinners served at the Captain's Table
var t_profit := 0.0
var ports_seen := {}           # port id -> true (home excluded)
var s_profit := 0              # profitable cruises in a row
var s_golden := 0              # profitable and rated 75+, in a row
var best := {}                 # cruise source -> best value in any one cruise
var last := {}                 # cruise source -> value on the latest cruise
var _rank_up := false
var _seen := {}                # the latest stats handed in, for goals() without stats


# ---------------------------------------------------------------- the two entry points
# Call once at the end of every cruise. Returns the goals completed by it.
func record_cruise(stats: Dictionary) -> Array:
	_seen = stats
	cruises += 1
	var profit: float = _num(stats, "profit")
	var rating: float = _num(stats, "rating")
	t_pax += int(_num(stats, "pax"))
	t_tours += int(_num(stats, "tours_sold"))
	t_swells += int(_num(stats, "suite_happy"))
	t_spa += int(_num(stats, "spa_visits"))
	t_covers += int(_num(stats, "covers"))
	t_profit += profit
	for id in _cruise_ports(stats):
		ports_seen[id] = true
	s_profit = s_profit + 1 if profit > 0.0 else 0
	s_golden = s_golden + 1 if profit > 0.0 and rating >= GOLDEN_RATING else 0
	for src in CRUISE_SRC:
		var v: float = _val(src, stats)
		last[src] = v
		if not best.has(src) or v > float(best[src]):
			best[src] = v
	return _complete(stats, true)


# Call any time. Judges only the goals that do not depend on a cruise result.
func check(stats: Dictionary) -> Array:
	_seen = stats
	return _complete(stats, false)


# ---------------------------------------------------------------- rank
func anchors() -> int:
	var n := 0
	for g in GOALS:
		if done.has(g["id"]):
			n += int(g["anchors"])
	return n


func rank() -> int:
	return rank_for(anchors())


func rank_for(n: int) -> int:
	var r := 0
	for i in RANKS.size():
		if n >= int(RANKS[i]["at"]):
			r = i
	return r


func rank_name() -> String:
	return rank_name_at(rank())


func rank_name_at(i: int) -> String:
	return str(RANKS[clampi(i, 0, RANKS.size() - 1)]["name"])


func rank_at(i: int) -> int:
	return int(RANKS[clampi(i, 0, RANKS.size() - 1)]["at"])


func rank_count() -> int:
	return RANKS.size()


# Anchor total needed for the next rank, or -1 at the top of the ladder.
func next_rank_at() -> int:
	var r := rank()
	return -1 if r >= RANKS.size() - 1 else int(RANKS[r + 1]["at"])


# True once after each promotion: reading it clears it.
func took_rank_up() -> bool:
	var was := _rank_up
	_rank_up = false
	return was


# ---------------------------------------------------------------- goals
func is_done(id: String) -> bool:
	return done.has(id)


func done_count() -> int:
	return done.size()


func goal_count() -> int:
	return GOALS.size()


func total_rewards() -> float:
	var t := 0.0
	for g in GOALS:
		if done.has(g["id"]):
			t += float(g["reward"])
	return t


# Every goal, in catalogue order, with "done", "progress" and "fraction" filled in from
# the stats most recently handed to this module.
func goals() -> Array:
	return goals_view(_seen)


# The same, against the stats given (pass the live ones for up-to-date progress).
func goals_view(stats: Dictionary) -> Array:
	if not stats.is_empty():
		_seen = stats
	var out: Array = []
	for g in GOALS:
		out.append(_view(g, _seen))
	return out


# The n unfinished goals most worth a nudge: easier tiers first, nearly-there first.
func next_goals(stats: Dictionary, n: int) -> Array:
	var open: Array = []
	for g in goals_view(stats):
		if not bool(g["done"]) and not bool(g["barred"]):
			open.append(g)
	open.sort_custom(_more_relevant)
	return open.slice(0, maxi(n, 0))


# Lines for the end-of-cruise report, for the goals record_cruise()/check() just returned.
func report_text(new_goals: Array) -> String:
	if new_goals.is_empty():
		return ""
	var lines: PackedStringArray = PackedStringArray()
	var gained := 0
	for g in new_goals:
		var a: int = int(g["anchors"])
		gained += a
		lines.append("GOAL: %s (+%s, %d anchor%s)" % [str(g["title"]), money_text(float(g["reward"])), a, "" if a == 1 else "s"])
	var now := anchors()
	var r := rank()
	if r > rank_for(now - gained):
		lines.append("PROMOTED: you are now %s. Head office has sent a slightly larger hat." % rank_name())
	if next_rank_at() >= 0:
		lines.append("Anchors: %d of %d for %s" % [now, next_rank_at(), rank_name_at(r + 1)])
	else:
		lines.append("Anchors: %d. There is no rank above %s." % [now, rank_name()])
	return "\n".join(lines)


func test_line(new_goals: Array) -> String:
	# --autotest --goals: what the cruise just ended ticked off, and where that leaves the captain.
	var names: PackedStringArray = PackedStringArray()
	for g in new_goals:
		names.append("%s (%d)" % [str(g["title"]), int(g["anchors"])])
	return "   GOALS: cruise %d met %d: %s. Anchors %d, %s; %d of %d goals" % [cruises, new_goals.size(), "nothing" if names.is_empty() else ", ".join(names), anchors(), rank_name(), done_count(), goal_count()]


func reset() -> void:
	done = {}
	cruises = 0
	t_pax = 0
	t_tours = 0
	t_swells = 0
	t_spa = 0
	t_covers = 0
	t_profit = 0.0
	ports_seen = {}
	s_profit = 0
	s_golden = 0
	best = {}
	last = {}
	_rank_up = false
	_seen = {}


# ---------------------------------------------------------------- save / load
# Plain Strings, numbers, Arrays and Dictionaries with String keys: safe through JSON.
func save_state() -> Dictionary:
	var ids: Array = []
	for g in GOALS:
		if done.has(g["id"]):
			ids.append(g["id"])
	return {
		"version": 1, "done": ids, "cruises": cruises, "t_pax": t_pax, "t_tours": t_tours,
		"t_profit": t_profit, "t_swells": t_swells, "t_spa": t_spa, "t_covers": t_covers, "ports": ports_seen.keys(), "s_profit": s_profit, "s_golden": s_golden,
		"best": best.duplicate(), "last": last.duplicate(),
	}


# Tolerates missing keys, unknown keys, unknown goal ids and JSON's floats-for-ints.
func load_state(d: Dictionary) -> void:
	reset()
	var ids = d.get("done", [])
	if ids is Array:
		for id in ids:
			if not _goal(str(id)).is_empty():
				done[str(id)] = true
	cruises = int(_num(d, "cruises"))
	t_pax = int(_num(d, "t_pax"))
	t_tours = int(_num(d, "t_tours"))
	t_swells = int(_num(d, "t_swells"))      # a save from before Suites: none yet
	t_spa = maxi(0, int(_num(d, "t_spa")))      # and one from before the Spa and the Captain's Table: none of either
	t_covers = maxi(0, int(_num(d, "t_covers")))
	t_profit = _num(d, "t_profit")
	s_profit = int(_num(d, "s_profit"))
	s_golden = int(_num(d, "s_golden"))
	var ports = d.get("ports", [])
	if ports is Array:
		for id in ports:
			ports_seen[str(id)] = true
	for field in ["best", "last"]:
		var src = d.get(field, {})
		var into: Dictionary = best if field == "best" else last
		if src is Dictionary:
			for k in src:
				if CRUISE_SRC.has(str(k)) and (src[k] is float or src[k] is int):
					into[str(k)] = float(src[k])


# ---------------------------------------------------------------- text helpers
func money_text(v: float) -> String:
	return ("-$" if v < 0.0 else "$") + count_text(absf(v))


func count_text(v: float) -> String:
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0.0 and int(round(absf(v))) != 0 else "") + s + out


# ---------------------------------------------------------------- internals
func _num(d: Dictionary, key: String) -> float:
	var v = d.get(key, 0)
	if v is float or v is int:
		return float(v)
	return 0.0


func _goal(id: String) -> Dictionary:
	for g in GOALS:
		if g["id"] == id:
			return g
	return {}


func _cruise_ports(stats: Dictionary) -> Array:
	var out: Array = []
	var list = stats.get("ports_this_cruise", [])
	if list is Array:
		for p in list:
			var id := str(p)
			if id != Ports.HOME and not out.has(id):
				out.append(id)
	return out


# The live number behind a condition source.
func _val(src: String, stats: Dictionary) -> float:
	if src.begins_with("room:"):
		var rooms = stats.get("rooms", {})
		return _num(rooms, src.substr(5)) if rooms is Dictionary else 0.0
	match src:
		"room_types":
			var n := 0
			var rooms = stats.get("rooms", {})
			if rooms is Dictionary:
				for t in rooms:
					if _num(rooms, t) >= 1.0:
						n += 1
			return float(n)
		"staff":
			return _num(stats, "stewards") + _num(stats, "cleaners") + _num(stats, "engineers") + _num(stats, "officers")
		"ports_cruise":
			return float(_cruise_ports(stats).size())
		"cruises":
			return float(cruises)
		"t_pax":
			return float(t_pax)
		"t_tours":
			return float(t_tours)
		"t_swells":
			return float(t_swells)
		"t_spa":
			return float(t_spa)
		"t_covers":
			return float(t_covers)
		"t_profit":
			return t_profit
		"t_ports":
			return float(ports_seen.size())
		"s_profit":
			return float(s_profit)
		"s_golden":
			return float(s_golden)
	return _num(stats, src)


func _needs_cruise(g: Dictionary) -> bool:
	var conds: Array = g["conds"]
	for c in conds:
		if CRUISE_SRC.has(c[0]):
			return true
	return false


func _has_ceiling(g: Dictionary) -> bool:
	var conds: Array = g["conds"]
	for c in conds:
		if c[1] == "<=":
			return true
	return false


func _holds(c: Array, v: float) -> bool:
	var target: float = float(c[2])
	return v <= target if c[1] == "<=" else v >= target


func _met(g: Dictionary, stats: Dictionary) -> bool:
	var conds: Array = g["conds"]
	for c in conds:
		if not _holds(c, _val(str(c[0]), stats)):
			return false
	return true


func _complete(stats: Dictionary, cruise_end: bool) -> Array:
	var before := rank()
	var out: Array = []
	for g in GOALS:
		if done.has(g["id"]):
			continue
		if not cruise_end and _needs_cruise(g):
			continue
		if _met(g, stats):
			done[g["id"]] = true
			out.append(_view(g, stats))
	if rank() > before:
		_rank_up = true
	return out


# What to show for a source: cruise numbers come from the record (the best cruise so far,
# or the latest one for goals with a "none of that" clause), the rest from the live stats.
func _shown(src: String, stats: Dictionary, latest: bool) -> float:
	if CRUISE_SRC.has(src):
		var book: Dictionary = last if latest else best
		return _num(book, src)
	return _val(src, stats)


func _view(g: Dictionary, stats: Dictionary) -> Dictionary:
	var v: Dictionary = g.duplicate(true)
	var finished: bool = done.has(g["id"])
	var conds: Array = g["conds"]
	var head: Array = conds[0]
	var src: String = str(head[0])
	var target: float = float(head[2])
	var latest := _has_ceiling(g)
	var cur: float = clampf(_shown(src, stats, latest), 0.0, target)
	var is_money: bool = MONEY_SRC.has(src)
	var text := "%s / %s" % [money_text(cur) if is_money else count_text(cur), money_text(target) if is_money else count_text(target)]
	if latest and cruises > 0:
		var upset := 0
		var word := ""
		for c in conds:
			if c[1] == "<=":
				upset += int(_shown(str(c[0]), stats, true))
				word = "upset" if word != "" else ("furious" if c[0] == "furious" else "walked off")
		text += ", %d %s" % [upset, word]
	# A goal that wants more people than this hull will ever have seats for (scripts/hulls.gd) says so, and waits for another ship.
	var most: float = float(stats.get("most_seats", INF))
	v["barred"] = not finished and conds.any(func(c): return str(c[0]) == "pax" and str(c[1]) == ">=" and float(c[2]) > most)
	if v["barred"]:
		text = "Not on this hull"
	v["done"] = finished
	v["fraction"] = 1.0 if finished else (cur / target if target > 0.0 else 0.0)
	v["progress"] = "Done" if finished else text
	v["tier_name"] = str(TIER_NAMES[g["tier"]])
	return v


func _more_relevant(a: Dictionary, b: Dictionary) -> bool:
	var sa: float = float(a["fraction"]) - 0.4 * float(TIERS.find(a["tier"]))
	var sb: float = float(b["fraction"]) - 0.4 * float(TIERS.find(b["tier"]))
	if not is_equal_approx(sa, sb):
		return sa > sb
	return _index_of(str(a["id"])) < _index_of(str(b["id"]))


func _index_of(id: String) -> int:
	for i in GOALS.size():
		if GOALS[i]["id"] == id:
			return i
	return -1


# ---------------------------------------------------------------- what the game hands in
const NOT_COUNTED := ["sickbay", "suite", "spa", "table"]      # the goals were written for the twelve rooms that came first

# The stats the goals (and the charters) are judged on, read from the game `g`. It was game.gd's career_stats(), which is now a door to this.
static func stats_of(g, at_end: bool) -> Dictionary:
	var counts := {}
	for t in g.BUILD_ORDER:
		if not NOT_COUNTED.has(t):
			counts[t] = g.count_rooms(t)
	var walkouts: int = int(g.v_gone["walkouts"])
	var casino: float = float(g.v_gone["casino"])
	var shop: float = float(g.v_gone["shop"])
	for r in g.rooms:
		walkouts += int(r.giveups)
		if r.type == "casino":
			casino += float(r.income)
		elif r.type == "shop" or r.type == "boutique":
			shop += float(r.income)
	var tours := 0
	for k in g.exc_sold.keys():
		tours += int(g.exc_sold[k])
	var called: Array = []
	for d in g.schedule:
		if str(d["type"]) == "port" and not called.has(str(d["port"])):
			called.append(str(d["port"]))
	var levels := 0
	var maxed := 0
	for id in ["lifeboats", "hull", "engines", "hold", "livery", "quarters", "sanitation", "gangway", "stabilisers", "pilot", "tenders"]:
		if g.refit.get_upgrade(id).is_empty():
			continue
		levels += int(g.refit.level(id))
		if g.refit.is_maxed(id):
			maxed += 1
	return {"voyage": g.voyage, "money": g.money, "profit": g.v_profit if at_end else 0.0, "rating": g.rating if at_end else -1.0,
		"reputation": g.reputation, "pax": g.v_n if at_end else 0, "furious": g.v_furious if at_end else 0,
		"queue_walkouts": walkouts if at_end else 0, "days": g.schedule.size() if at_end else 0,
		"ports_this_cruise": called if at_end else [], "unlocked_ports": g.unlocked.size(), "beds": g.total_beds(),
		"rooms": counts, "stewards": g.count_crew("steward"), "cleaners": g.count_crew("cleaner"), "engineers": g.count_crew("engineer"), "officers": g.count_crew("officer"),
		"refit_levels": levels, "refit_maxed": maxed, "tours_sold": tours if at_end else 0,
		"casino_income": casino if at_end else 0.0, "shop_income": shop if at_end else 0.0, "suite_happy": g.v_suite_happy if at_end else 0}.merged({"pennants": g.season.pennants.duplicate()} if g.season.on else {}).merged(g.charters.stats(g)).merged(g.lux.stats(at_end)).merged(g.gazette.stats()).merged(g.follies.stats()).merged(g.hall.stats(g))
