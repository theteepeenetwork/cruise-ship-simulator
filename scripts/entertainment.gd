extends RefCounted
# Cruise Shipulator - entertainment: the acts you can hire and the theatre's booking sheet.
# Static act data and maths, plus instance state for one cruise's bookings (the game holds
# one instance). No nodes, no randomness of its own: the game passes the dice rolls in.
# Use it with:  const Entertainment = preload("res://scripts/entertainment.gd")
#
# THE IDEA IN A MINUTE
#   Every cruise day has two show slots (SLOTS: matinee and evening). Book an act into a
#   slot and, during that window, a theatre visit gives that act's joy and ticket price
#   instead of the house band's. Acts suit some passengers more than others (TASTES), cost
#   a fee per performance, sometimes flop or fail to turn up, and go stale when repeated.
#   An empty slot, and all the time between shows, is the house band: cheap and joyless.
#
# DAYS ARE 1-BASED everywhere in this file, the same as game.gd's `day` (day 1 is the first
# day of the cruise). Slots are 0-based indexes into SLOTS. Times of day are fractions
# 0..1 of the day (game.gd: day_t / DAY_LEN).

# ---------------------------------------------------------------- taste tags
# What a passenger goes to the theatre for. Acts carry a weight for every tag (1.0 is
# "fine", 1.5 and up "loves it", 0.5 and under "would rather be in the lifeboat").
#   nostalgia  the old tunes and a nice sit down           (pensioners)
#   family     something the children will sit through     (families)
#   party      loud, daft and ideally with a bar nearby    (party animals)
#   glamour    sequins, big names and being seen there     (high rollers)
#   culture    improving, and they will tell you so        (culture vultures)
#   bargain    cheap and cheerful, heavy on the cheap      (penny-pinchers)
const TASTES := ["nostalgia", "family", "party", "glamour", "culture", "bargain"]
const TASTE_NAMES := {
	"nostalgia": "Nostalgia", "family": "Family", "party": "Party",
	"glamour": "Glamour", "culture": "Culture", "bargain": "Bargain",
}
# A suggested passenger-type -> taste tag map. The type ids are guesses: the lead should
# replace the keys with the real ids from passenger_types.gd (or keep its own map).
const TYPE_TASTES := {
	"pensioner": "nostalgia", "family": "family", "party_animal": "party",
	"high_roller": "glamour", "culture_vulture": "culture", "penny_pincher": "bargain",
}

# ---------------------------------------------------------------- show slots
# start/end are fractions of the day. On a port day most passengers are still ashore for
# the matinee; `port` is the share of the usual audience to expect then (planning only).
const SLOTS := [
	{"id": "matinee", "name": "Matinee", "start": 0.26, "end": 0.54, "port": 0.35},
	{"id": "evening", "name": "Evening", "start": 0.64, "end": 0.95, "port": 0.85},
]

# ---------------------------------------------------------------- balance
# The house band plays whenever no booked act is on. Today's theatre is joy 5, $18.
const HOUSE := {"id": "", "name": "The House Band", "short": "House band",
	"desc": "Three stewards and a keyboard with a samba button. Free, and priced accordingly.",
	"joy": 1.5, "gain": 0.8, "price": 9.0}
const BASE_VISITS := 10.0      # theatre visits in one show window for an act of appeal 1.0
const APPEAL_MIN := 0.25       # the audience multiplier is clamped to this range
const APPEAL_MAX := 1.8
const STALE_FLOOR := 0.4       # however often it is repeated, an act keeps this much pull
const FLOP_JOY := -1.0         # happiness from sitting through a flop, whatever your taste
const FLOP_GAIN := 0.5         # fun need gained from a flop, as a multiplier
const FLOP_VISITS := 0.6       # share of the audience that still wanders in to a flop
const ATTRACT := 10.0          # room-choice bonus points per unit of appeal (see visit())
const ATTRACT_PIVOT := 0.6     # appeal below this makes the theatre LESS attractive
const DRAW := 25.0             # extra fun-seek threshold per unit of appeal above DRAW_PIVOT
const DRAW_PIVOT := 0.8
const JOY_VALUE := 3.0         # what auto-book thinks one point of passenger happiness is worth, $
const AUTO_MAX_LOSS := 25.0    # auto-book will not book a show forecast to lose more money than this

# ---------------------------------------------------------------- the acts
# Keys of an act dictionary:
#   id        String   stable id used in the booking sheet
#   name      String   full billing (30 characters at most)
#   short     String   short name for reports and tight spots
#   desc      String   one line for the roster
#   fee       float    charged per performance that actually goes on
#   quality   int      1..5 stars, for show (joy is the number that matters)
#   joy       float    happiness per visit for a passenger of taste weight 1.0
#   gain      float    multiplier on the theatre's fun-need gain (DEFS gain 85)
#   price     float    ticket price while this act is on
#   tastes    Dictionary  taste tag -> appeal weight, one entry for every tag in TASTES
#   noshow    float    chance per performance that nobody turns up (house band covers, no fee)
#   flop      float    chance per performance that it goes badly (fee still paid)
#   stale     float    each repeat within a cruise multiplies its pull and joy by this
#   rep       float    reputation needed before the act will take your calls (0 = any)
#   signing   float    one-off signing fee (0 = none); the game keeps the list of signed ids
#   on_line, flop_line, noshow_line   String   tannoy lines for the three outcomes
const ACTS := [
	{"id": "bingo", "name": "Big Barry's Bingo Bonanza", "short": "Bingo",
		"desc": "Two fat ladies, one thin excuse for a show. They queue for it anyway.",
		"fee": 30.0, "quality": 2, "joy": 3.5, "gain": 1.0, "price": 15.0,
		"tastes": {"nostalgia": 1.5, "family": 1.0, "party": 0.5, "glamour": 0.5, "culture": 0.5, "bargain": 1.5},
		"noshow": 0.0, "flop": 0.03, "stale": 0.95, "rep": 0.0, "signing": 0.0,
		"on_line": "Eyes down in the theatre for Big Barry's Bingo. Dabbers at the ready.",
		"flop_line": "Bingo abandoned. Barry dropped the balls and number 88 is still at large.",
		"noshow_line": "Barry is unwell. The house band will read out numbers instead."},
	{"id": "knots", "name": "Knots: A Life (Illustrated)", "short": "Knots Lecture",
		"desc": "Commodore Splice on the sheepshank, the bowline and his three marriages.",
		"fee": 30.0, "quality": 2, "joy": 3.0, "gain": 0.9, "price": 15.0,
		"tastes": {"nostalgia": 1.2, "family": 0.4, "party": 0.3, "glamour": 0.6, "culture": 1.6, "bargain": 1.1},
		"noshow": 0.0, "flop": 0.10, "stale": 0.5, "rep": 0.0, "signing": 0.0,
		"on_line": "In the theatre now: Knots, A Life. Bring your own string.",
		"flop_line": "The Commodore has tied himself to a volunteer. Scissors to the theatre, please.",
		"noshow_line": "The Commodore cannot be found. His cabin door is knotted shut from the inside."},
	{"id": "karaoke", "name": "Captain Kev's Karaoke Carnage", "short": "Karaoke",
		"desc": "The passengers are the act. Nobody has told them they are also the problem.",
		"fee": 35.0, "quality": 2, "joy": 4.0, "gain": 1.0, "price": 15.0,
		"tastes": {"nostalgia": 0.7, "family": 0.9, "party": 1.6, "glamour": 0.5, "culture": 0.3, "bargain": 1.3},
		"noshow": 0.0, "flop": 0.12, "stale": 0.85, "rep": 0.0, "signing": 0.0,
		"on_line": "Karaoke in the theatre. Earplugs are available from the gift shop.",
		"flop_line": "Karaoke update: one man has sung the same power ballad nine times. He will not yield.",
		"noshow_line": "The karaoke machine has resigned. The house band steps in."},
	{"id": "magic", "name": "The Great Fandango & Whiskers", "short": "Fandango",
		"desc": "A magician whose rabbit has an agent. The rabbit gets top billing next year.",
		"fee": 75.0, "quality": 3, "joy": 5.0, "gain": 1.0, "price": 20.0,
		"tastes": {"nostalgia": 1.0, "family": 1.6, "party": 0.7, "glamour": 0.6, "culture": 0.7, "bargain": 1.0},
		"noshow": 0.03, "flop": 0.10, "stale": 0.7, "rep": 0.0, "signing": 0.0,
		"on_line": "The Great Fandango is on in the theatre. Please do not feed Mr Whiskers.",
		"flop_line": "Mr Whiskers has walked off over billing. Fandango is doing card tricks to silence.",
		"noshow_line": "The rabbit's agent has pulled today's show. Something about hay."},
	{"id": "tribute", "name": "The Beat-Alls (Nearly In Tune)", "short": "Beat-Alls",
		"desc": "A tribute band so close to the real thing you can almost not tell. Almost.",
		"fee": 85.0, "quality": 3, "joy": 5.5, "gain": 1.0, "price": 22.0,
		"tastes": {"nostalgia": 1.3, "family": 1.1, "party": 1.5, "glamour": 0.7, "culture": 0.4, "bargain": 0.9},
		"noshow": 0.04, "flop": 0.10, "stale": 0.75, "rep": 0.0, "signing": 0.0,
		"on_line": "The Beat-Alls are on stage. All the hits, most of the notes.",
		"flop_line": "The Beat-Alls have split up mid-song over musical differences. And a sandwich.",
		"noshow_line": "The Beat-Alls missed the boat. They are waving from the quay. In tune, for once."},
	{"id": "quartet", "name": "Seasick Quartet (Now a Trio)", "short": "Quartet",
		"desc": "Chamber music played with great feeling, chiefly nausea.",
		"fee": 90.0, "quality": 3, "joy": 5.5, "gain": 0.95, "price": 24.0,
		"tastes": {"nostalgia": 1.2, "family": 0.5, "party": 0.3, "glamour": 1.3, "culture": 1.6, "bargain": 0.6},
		"noshow": 0.05, "flop": 0.06, "stale": 0.75, "rep": 0.0, "signing": 0.0,
		"on_line": "A string recital begins in the theatre. Clap between movements at your peril.",
		"flop_line": "The quartet is now a duo. The recital continues, quietly, near a bucket.",
		"noshow_line": "The entire quartet is lying down in a dark cabin. House band it is."},
	{"id": "hypno", "name": "Mesmo the Mildly Hypnotic", "short": "Mesmo",
		"desc": "You are feeling sleepy. That may just be the buffet. Volunteers at their own risk.",
		"fee": 100.0, "quality": 3, "joy": 6.0, "gain": 1.05, "price": 24.0,
		"tastes": {"nostalgia": 1.0, "family": 1.2, "party": 1.5, "glamour": 0.9, "culture": 0.5, "bargain": 0.8},
		"noshow": 0.03, "flop": 0.12, "stale": 0.6, "rep": 0.0, "signing": 0.0,
		"on_line": "Mesmo the Mildly Hypnotic is on. Look into his eyes. Not around the eyes.",
		"flop_line": "Mesmo has hypnotised himself. He believes he is a deckchair. Show over.",
		"noshow_line": "Mesmo is refusing to perform. He says you are all getting very annoying."},
	{"id": "comic", "name": "Dave Jessop: Mind The Gap", "short": "Dave Jessop",
		"desc": "A comedian with strong opinions about airline food. This is a boat.",
		"fee": 100.0, "quality": 4, "joy": 6.5, "gain": 1.05, "price": 26.0,
		"tastes": {"nostalgia": 0.9, "family": 0.6, "party": 1.5, "glamour": 1.0, "culture": 0.9, "bargain": 0.9},
		"noshow": 0.05, "flop": 0.14, "stale": 0.6, "rep": 65.0, "signing": 0.0,
		"on_line": "Comedian Dave Jessop is on stage. Front row, you have been warned.",
		"flop_line": "Dave Jessop has insulted the captain's hat. The silence can be heard from shore.",
		"noshow_line": "Dave Jessop is stuck in the lift, working on new material about lifts."},
	{"id": "ballroom", "name": "Sequins Ahoy! Ballroom Night", "short": "Sequins Ahoy",
		"desc": "Forty kilos of sequins, two dancers and a glitter ball with a safety notice.",
		"fee": 120.0, "quality": 4, "joy": 7.0, "gain": 1.1, "price": 30.0,
		"tastes": {"nostalgia": 1.6, "family": 0.8, "party": 0.8, "glamour": 1.4, "culture": 1.0, "bargain": 0.5},
		"noshow": 0.02, "flop": 0.08, "stale": 0.75, "rep": 70.0, "signing": 0.0,
		"on_line": "Sequins Ahoy! The ballroom spectacular is under way. Mind the glitter.",
		"flop_line": "A heavy swell has turned the foxtrot into a slow slide to starboard.",
		"noshow_line": "The sequins are in customs. No sequins, no show. They were very clear."},
	{"id": "hamlet", "name": "Hamlet In 40 Minutes", "short": "Hamlet",
		"desc": "All of the tragedy, a third of the cast. He still cannot make his mind up.",
		"fee": 105.0, "quality": 4, "joy": 7.0, "gain": 1.0, "price": 28.0,
		"tastes": {"nostalgia": 1.0, "family": 0.5, "party": 0.4, "glamour": 1.2, "culture": 1.7, "bargain": 0.6},
		"noshow": 0.03, "flop": 0.10, "stale": 0.5, "rep": 75.0, "signing": 0.0,
		"on_line": "Hamlet In 40 Minutes begins. To be, or not to be back in time for the buffet.",
		"flop_line": "Hamlet has gone on for two hours. The ghost has left. So has the audience.",
		"noshow_line": "Hamlet is not to be. The skull is missing and the prince will not go on without it."},
	{"id": "foam", "name": "DJ Bilge Pump's Foam Party", "short": "Foam Party",
		"desc": "Bass you can feel in the lifeboats. The foam is mostly washing-up liquid.",
		"fee": 125.0, "quality": 4, "joy": 7.5, "gain": 1.15, "price": 30.0,
		"tastes": {"nostalgia": 0.3, "family": 0.6, "party": 1.8, "glamour": 1.1, "culture": 0.3, "bargain": 0.9},
		"noshow": 0.06, "flop": 0.08, "stale": 0.8, "rep": 0.0, "signing": 800.0,
		"on_line": "DJ Bilge Pump is in the theatre. So is the foam. Bring a towel.",
		"flop_line": "The foam machine will not stop. The theatre is now a bath. A cold one.",
		"noshow_line": "DJ Bilge Pump slept through his set. It was a matinee, to be fair."},
	{"id": "crooner", "name": "Lance Velour: One Night Only", "short": "Lance Velour",
		"desc": "The legend himself, one night only, as he has been every night since 1987.",
		"fee": 155.0, "quality": 5, "joy": 8.0, "gain": 1.1, "price": 36.0,
		"tastes": {"nostalgia": 1.3, "family": 0.6, "party": 1.0, "glamour": 1.7, "culture": 0.9, "bargain": 0.3},
		"noshow": 0.08, "flop": 0.04, "stale": 0.7, "rep": 60.0, "signing": 1200.0,
		"on_line": "Ladies and gentlemen: Lance Velour. One night only. Again.",
		"flop_line": "Lance Velour forgot the words and blamed the ship. The ship is taking it well.",
		"noshow_line": "Lance Velour will not perform. His dressing room has the wrong kind of grapes."},
	{"id": "cirque", "name": "Cirque du Soggy", "short": "Cirque du Soggy",
		"desc": "World-class acrobats and a ceiling two metres high. Something has to give.",
		"fee": 210.0, "quality": 5, "joy": 9.5, "gain": 1.2, "price": 42.0,
		"tastes": {"nostalgia": 1.1, "family": 1.5, "party": 1.2, "glamour": 1.4, "culture": 1.2, "bargain": 0.4},
		"noshow": 0.02, "flop": 0.10, "stale": 0.65, "rep": 85.0, "signing": 2000.0,
		"on_line": "Cirque du Soggy takes to the air in the theatre. Please do not catch the performers.",
		"flop_line": "The trapeze met the swell. The acrobats are fine. The chandelier is not.",
		"noshow_line": "Cirque du Soggy cannot go on: the human cannonball is stuck in a porthole."},
]

# ---------------------------------------------------------------- instance state
var days := 0                  # days in the cruise being booked
var sheet: Array = []          # sheet[day - 1][slot] -> act id, "" for the house band
var kinds: Array = []          # kinds[day - 1] -> "sea" or "port" (planning only)
var shows := {}                # day * 10 + slot -> the begin_show() result for that show
var last_key := -1             # the show tick() announced most recently
# stats: act id ("" is the house band) -> Dictionary with keys
#   tickets int, income float, shows int (performances that went on), fees float,
#   flops int, noshows int
var stats := {}


# ================================================================ act data (static)
# Every act, in roster order (cheapest first, roughly). Do not modify the dictionaries.
static func acts() -> Array:
	return ACTS


static func act_ids() -> Array:
	var out: Array = []
	for a in ACTS:
		var d: Dictionary = a
		out.append(d["id"])
	return out


# The act dictionary for an id (keys above), or {} if there is no such act.
static func get_act(id: String) -> Dictionary:
	for a in ACTS:
		var d: Dictionary = a
		if d["id"] == id:
			return d
	return {}


# Why an act cannot be booked: "" (it can), "rep" (reputation too low) or "sign" (the
# reputation is there but the signing fee has not been paid). Unknown ids are "rep".
static func lock_reason(id: String, reputation: float, signed: Array) -> String:
	var a := get_act(id)
	if a.is_empty():
		return "rep"
	var need: float = a["rep"]
	if reputation < need:
		return "rep"
	var signing: float = a["signing"]
	if signing > 0.0 and not signed.has(id):
		return "sign"
	return ""


# The act dictionaries that can be booked right now. `signed` is the Array of act ids
# whose signing fee has been paid (the game owns it).
static func available_acts(reputation: float, signed: Array) -> Array:
	var out: Array = []
	for a in ACTS:
		var d: Dictionary = a
		var id: String = d["id"]
		if lock_reason(id, reputation, signed) == "":
			out.append(d)
	return out


# A taste mix with every tag present and the shares adding up to 1. Unknown tags are
# dropped; an empty or all-zero mix becomes an even spread.
static func normalise_mix(mix: Dictionary) -> Dictionary:
	var out := {}
	var total := 0.0
	for t in TASTES:
		var v: float = maxf(0.0, float(mix.get(t, 0.0)))
		out[t] = v
		total += v
	for t in TASTES:
		out[t] = 1.0 / float(TASTES.size()) if total <= 0.0 else float(out[t]) / total
	return out


# Turn passenger-type counts ({type id: how many}) into a taste mix, using a type -> tag
# map (TYPE_TASTES by default). Types with no entry in the map are spread evenly.
static func mix_from_types(type_counts: Dictionary, type_map: Dictionary = TYPE_TASTES) -> Dictionary:
	var mix := {}
	for t in TASTES:
		mix[t] = 0.0
	for k in type_counts:
		var n: float = float(type_counts[k])
		var tag: String = str(type_map.get(k, ""))
		if TASTES.has(tag):
			mix[tag] = float(mix[tag]) + n
		else:
			for t in TASTES:
				mix[t] = float(mix[t]) + n / float(TASTES.size())
	return normalise_mix(mix)


# How much one passenger likes an act: 1.0 is neutral. `taste` is a taste tag (String) or
# a Dictionary of tag -> weight for a passenger of mixed tastes. The house band (""),
# unknown acts and unknown tastes are all 1.0.
static func taste_mult(act_id: String, taste) -> float:
	var a := get_act(act_id)
	if a.is_empty():
		return 1.0
	var w: Dictionary = a["tastes"]
	if taste is Dictionary:
		var d: Dictionary = taste
		var total := 0.0
		var sum := 0.0
		for t in TASTES:
			var share: float = maxf(0.0, float(d.get(t, 0.0)))
			total += share
			sum += share * float(w[t])
		return sum / total if total > 0.0 else 1.0
	return float(w.get(str(taste), 1.0))


# The audience-weighted appeal of an act for a whole taste mix ({tag: share}).
static func appeal(act_id: String, taste_mix: Dictionary) -> float:
	return taste_mult(act_id, normalise_mix(taste_mix))


# The staleness multiplier for an act that has already been on `repeats` times this cruise.
static func stale_mult(act_id: String, repeats: int) -> float:
	var a := get_act(act_id)
	if a.is_empty() or repeats <= 0:
		return 1.0
	var s: float = a["stale"]
	return maxf(STALE_FLOOR, pow(s, float(repeats)))


# The two (or three) tags an act suits best, best first: for roster labels.
static func best_tastes(act_id: String, count: int = 2) -> Array:
	var a := get_act(act_id)
	if a.is_empty():
		return []
	var w: Dictionary = a["tastes"]
	var tags: Array = TASTES.duplicate()
	tags.sort_custom(func(x, y): return float(w[x]) > float(w[y]))
	return tags.slice(0, count)


# Paper forecast for ONE performance of an act in front of a taste mix. `repeats` is how
# often it has already been on this cruise; `attendance` scales the crowd (a port-day
# matinee is thin). Returns a Dictionary with keys:
#   appeal       float  audience multiplier after staleness, clamped
#   good_visits  float  seats sold if the show goes well
#   good_income  float  ticket money if it goes well
#   good_net     float  good_income - fee - house_income
#   visits       float  seats sold on average, allowing for flops and no-shows
#   income       float  ticket money on average
#   fee          float  fee on average (no-shows are not paid)
#   house_income float  what the house band would have taken in the same window
#   net          float  income - fee - house_income: the money case for booking it
#   joy          float  total passenger happiness on average, minus the house band's
#   value        float  net + JOY_VALUE x joy: what auto-book maximises
static func forecast(act_id: String, taste_mix: Dictionary, repeats: int = 0, attendance: float = 1.0) -> Dictionary:
	var house_visits: float = BASE_VISITS * attendance
	var house_price: float = HOUSE["price"]
	var house_joy: float = HOUSE["joy"]
	var house_income: float = house_visits * house_price
	var a := get_act(act_id)
	if a.is_empty():
		return {"appeal": 1.0, "good_visits": house_visits, "good_income": house_income, "good_net": 0.0,
			"visits": house_visits, "income": house_income, "fee": 0.0, "house_income": house_income,
			"net": 0.0, "joy": 0.0, "value": 0.0}
	var pull: float = clampf(appeal(act_id, taste_mix) * stale_mult(act_id, repeats), APPEAL_MIN, APPEAL_MAX)
	var price: float = a["price"]
	var fee: float = a["fee"]
	var act_joy: float = a["joy"]
	var p_no: float = a["noshow"]
	var p_flop: float = a["flop"]
	var p_ok: float = 1.0 - p_no - p_flop
	var good_visits: float = house_visits * pull
	var flop_visits: float = good_visits * FLOP_VISITS
	var visits: float = p_ok * good_visits + p_flop * flop_visits + p_no * house_visits
	var income: float = (p_ok * good_visits + p_flop * flop_visits) * price + p_no * house_income
	var fee_avg: float = (1.0 - p_no) * fee
	var joy_total: float = p_ok * good_visits * act_joy * pull + p_flop * flop_visits * FLOP_JOY + p_no * house_visits * house_joy
	var joy_up: float = joy_total - house_visits * house_joy
	var net: float = income - fee_avg - house_income
	return {"appeal": pull, "good_visits": good_visits, "good_income": good_visits * price,
		"good_net": good_visits * price - fee - house_income,
		"visits": visits, "income": income, "fee": fee_avg, "house_income": house_income,
		"net": net, "joy": joy_up, "value": net + JOY_VALUE * joy_up}


# Which show slot a time of day falls in: an index into SLOTS, or -1 between shows.
static func slot_at(day_fraction: float) -> int:
	for i in SLOTS.size():
		var s: Dictionary = SLOTS[i]
		var a: float = s["start"]
		var b: float = s["end"]
		if day_fraction >= a and day_fraction < b:
			return i
	return -1


# ================================================================ the booking sheet
# Set the length of the cruise being booked. Bookings on days that still exist are kept.
func set_days(n: int) -> void:
	days = maxi(0, n)
	while sheet.size() < days:
		var row: Array = []
		for i in SLOTS.size():
			row.append("")
		sheet.append(row)
	sheet.resize(days)
	while kinds.size() < days:
		kinds.append("sea")
	kinds.resize(days)


# Optional: tell the sheet which days are port days so forecasts and auto_book know the
# matinee crowd is ashore. `plan` is Ports.plan_days() output (or any Array of
# Dictionaries with a "type" key, or of plain "sea"/"port" Strings). Also sets the length.
func set_day_kinds(plan: Array) -> void:
	set_days(plan.size())
	for i in plan.size():
		var k := "sea"
		if plan[i] is Dictionary:
			var d: Dictionary = plan[i]
			k = str(d.get("type", "sea"))
		else:
			k = str(plan[i])
		kinds[i] = "port" if k == "port" else "sea"


func _valid(day: int, slot: int) -> bool:
	return day >= 1 and day <= days and slot >= 0 and slot < SLOTS.size()


# Put an act in a slot. An empty id (or an unknown one) clears the slot back to the house
# band. Out-of-range days and slots are ignored. Does not check locks or money: the panel
# and auto_book do that.
func book(day: int, slot: int, act_id: String) -> void:
	if not _valid(day, slot):
		return
	var row: Array = sheet[day - 1]
	row[slot] = act_id if not get_act(act_id).is_empty() else ""


# The act id booked for a slot, "" for the house band (or anything out of range).
func booked(day: int, slot: int) -> String:
	if not _valid(day, slot):
		return ""
	var row: Array = sheet[day - 1]
	return str(row[slot])


func clear_all() -> void:
	for d in range(1, days + 1):
		for s in SLOTS.size():
			book(d, s, "")


# How many slots have an act in them.
func booked_count() -> int:
	var n := 0
	for d in range(1, days + 1):
		for s in SLOTS.size():
			if booked(d, s) != "":
				n += 1
	return n


# The fees for everything on the sheet (what the cruise costs if every act turns up).
func total_fees() -> float:
	var total := 0.0
	for d in range(1, days + 1):
		for s in SLOTS.size():
			var a := get_act(booked(d, s))
			if not a.is_empty():
				total += float(a["fee"])
	return total


# Fees still to come from (day, slot) onwards, that slot included: for mid-cruise totals.
func fees_from(day: int, slot: int = 0) -> float:
	var total := 0.0
	for d in range(maxi(1, day), days + 1):
		for s in SLOTS.size():
			if d == day and s < slot:
				continue
			var a := get_act(booked(d, s))
			if not a.is_empty():
				total += float(a["fee"])
	return total


# How many times the act in this slot is on EARLIER in the cruise (0 for its first outing).
func repeats_before(day: int, slot: int) -> int:
	var id := booked(day, slot)
	if id == "":
		return 0
	var n := 0
	for d in range(1, day + 1):
		for s in SLOTS.size():
			if d == day and s >= slot:
				break
			if booked(d, s) == id:
				n += 1
	return n


# The staleness multiplier of the act in this slot (1.0 fresh, less for each repeat).
func staleness(day: int, slot: int) -> float:
	return stale_mult(booked(day, slot), repeats_before(day, slot))


# Share of the usual audience expected in this slot (1.0 at sea, less in port).
func attendance(day: int, slot: int) -> float:
	if not _valid(day, slot):
		return 1.0
	if str(kinds[day - 1]) == "port":
		var s: Dictionary = SLOTS[slot]
		return float(s["port"])
	return 1.0


# forecast() for whatever is booked in a slot, with its staleness and the day's crowd.
# Same keys as forecast(). An empty slot forecasts the house band (net and value 0).
func expected(day: int, slot: int, taste_mix: Dictionary) -> Dictionary:
	return forecast(booked(day, slot), taste_mix, repeats_before(day, slot), attendance(day, slot))


# Remove bookings of acts that are not available (reputation fell, or never signed).
# Returns how many slots were cleared.
func drop_unavailable(reputation: float, signed: Array) -> int:
	var n := 0
	for d in range(1, days + 1):
		for s in SLOTS.size():
			var id := booked(d, s)
			if id != "" and lock_reason(id, reputation, signed) != "":
				book(d, s, "")
				n += 1
	return n


func _act_value(act_id: String, taste_mix: Dictionary, key: String = "value") -> float:
	var v := 0.0
	for d in range(1, days + 1):
		for s in SLOTS.size():
			if booked(d, s) == act_id:
				v += float(expected(d, s, taste_mix)[key])
	return v


# Fill the EMPTY slots of a `days`-day cruise sensibly. Existing bookings are kept and
# count towards the budget (call clear_all() first for a fresh sheet). Only acts that are
# available at this reputation / signed list are used, the total of all fees on the sheet
# never goes over `budget`, and a slot is only filled if the act is expected to be worth
# more than the house band for this taste mix ({tag: share}), counting happiness at
# JOY_VALUE, and is not forecast to lose more than AUTO_MAX_LOSS - so slots can stay empty.
# Greedy: keeps adding the single booking that improves the forecast most.
func auto_book(p_days: int, budget: float, reputation: float, signed: Array, taste_mix: Dictionary) -> void:
	set_days(p_days)
	var pool: Array = available_acts(reputation, signed)
	var spent := total_fees()
	while true:
		var best_gain := -INF      # (a booking must beat the house band by at least a dollar)
		var best_day := 0
		var best_slot := 0
		var best_id := ""
		for a in pool:
			var act: Dictionary = a
			var id: String = act["id"]
			var fee: float = act["fee"]
			if spent + fee > budget + 0.001:
				continue
			var before := _act_value(id, taste_mix)
			var net_before := _act_value(id, taste_mix, "net")
			for d in range(1, days + 1):
				for s in SLOTS.size():
					if booked(d, s) != "":
						continue
					book(d, s, id)
					var gain := _act_value(id, taste_mix) - before
					var net_gain := _act_value(id, taste_mix, "net") - net_before
					book(d, s, "")
					if gain <= 1.0 or net_gain < -AUTO_MAX_LOSS:
						continue
					# Tie-breaks (under a dollar): spread shows over the days, evenings first.
					var busy := 0
					for o in SLOTS.size():
						if booked(d, o) != "":
							busy += 1
					gain += 0.3 * float(s) - 0.6 * float(busy)
					if gain > best_gain:
						best_gain = gain
						best_day = d
						best_slot = s
						best_id = id
		if best_id == "":
			break
		book(best_day, best_slot, best_id)
		spent = total_fees()


# ================================================================ show time
# Resolve a show as its window opens. `roll` is a random number 0..1 from the game:
# below the act's noshow chance nobody turns up, below noshow + flop it flops, otherwise
# it goes on fine. The result is remembered, so calling again for the same show returns
# the same outcome (with "first" false and "fee" 0: charge the fee only once).
# Returns a Dictionary with keys:
#   day, slot   int     as passed in
#   slot_name   String  "Matinee" / "Evening"
#   act         String  the act that was booked ("" if the slot was empty)
#   name        String  the act's name, or the house band's
#   status      String  "ok", "flop", "noshow", or "house" (nothing was booked)
#   flopped     bool    status == "flop"
#   noshow      bool    status == "noshow"
#   fee         float   what the game should charge NOW (0 for house band and no-shows)
#   line        String  a tannoy line for the outcome ("" for an empty slot)
#   first       bool    true the first time this show is resolved
func begin_show(day: int, slot: int, roll: float) -> Dictionary:
	var key := day * 10 + slot
	if shows.has(key):
		var again: Dictionary = shows[key]
		var copy := again.duplicate()
		copy["first"] = false
		copy["fee"] = 0.0
		return copy
	var slot_name := ""
	if slot >= 0 and slot < SLOTS.size():
		var sd: Dictionary = SLOTS[slot]
		slot_name = sd["name"]
	var id := booked(day, slot)
	var a := get_act(id)
	var res := {"day": day, "slot": slot, "slot_name": slot_name, "act": id, "name": HOUSE["name"],
		"status": "house", "flopped": false, "noshow": false, "fee": 0.0, "line": "", "first": true}
	if not a.is_empty():
		var p_no: float = a["noshow"]
		var p_flop: float = a["flop"]
		var fee: float = a["fee"]
		res["name"] = a["name"]
		var st := _stat(id)
		if roll < p_no:
			res["status"] = "noshow"
			res["noshow"] = true
			res["line"] = a["noshow_line"]
			st["noshows"] = int(st["noshows"]) + 1
		else:
			res["fee"] = fee
			st["shows"] = int(st["shows"]) + 1
			st["fees"] = float(st["fees"]) + fee
			if roll < p_no + p_flop:
				res["status"] = "flop"
				res["flopped"] = true
				res["line"] = a["flop_line"]
				st["flops"] = int(st["flops"]) + 1
			else:
				res["status"] = "ok"
				res["line"] = a["on_line"]
	shows[key] = res
	return res


# The easy way to drive shows: call every sim step with the time and a fresh randf().
# Returns the begin_show() result once, at the moment a show window opens, and {} the
# rest of the time. Charge result["fee"] and announce result["line"] when it is not empty.
func tick(day: int, day_fraction: float, roll: float) -> Dictionary:
	var slot := slot_at(day_fraction)
	if slot < 0 or not _valid(day, slot):
		return {}
	var key := day * 10 + slot
	if shows.has(key):
		return {}
	last_key = key
	return begin_show(day, slot, roll)


# What a theatre visit gives right now. If begin_show() has not been called for the
# current window the booked act is assumed to be going fine. Returns a Dictionary:
#   day         int
#   slot        int     index into SLOTS, -1 between shows
#   act         String  the act on stage, "" when it is the house band (empty slot,
#                       between shows, or a no-show)
#   name        String  who is on stage
#   status      String  "ok", "flop", "noshow" or "house"
#   flopped     bool
#   stale       float   staleness multiplier already folded into the numbers below
#   joy         float   happiness for a visitor of taste weight 1.0
#   gain_mult   float   multiply the theatre's fun-need gain by this
#   price       float   ticket price
#   attraction  float   room-choice bonus for a taste weight of 1.0 (see visit())
#   draw        float   fun-seek threshold bonus for a taste weight of 1.0 (see visit())
#   tastes      Dictionary  taste tag -> multiplier for every tag in TASTES. A passenger's
#                       joy is joy x tastes[tag]. All 1.0 for the house band and for flops
#                       (a flop is equally bad for everyone).
# For per-passenger numbers call visit(): it applies the taste for you.
func current(day: int, day_fraction: float) -> Dictionary:
	var slot := slot_at(day_fraction)
	var even := {}
	for t in TASTES:
		even[t] = 1.0
	var out := {"day": day, "slot": slot, "act": "", "name": HOUSE["name"], "status": "house",
		"flopped": false, "stale": 1.0, "joy": float(HOUSE["joy"]), "gain_mult": float(HOUSE["gain"]),
		"price": float(HOUSE["price"]), "attraction": 0.0, "draw": 0.0, "tastes": even}
	var id := booked(day, slot)
	var a := get_act(id)
	if a.is_empty():
		return out
	var status := "ok"
	var key := day * 10 + slot
	if shows.has(key):
		var res: Dictionary = shows[key]
		status = res["status"]
	out["status"] = status
	if status == "noshow":
		return out      # the house band is covering
	var stale := staleness(day, slot)
	out["act"] = id
	out["name"] = a["name"]
	out["stale"] = stale
	out["price"] = float(a["price"])
	if status == "flop":
		out["flopped"] = true
		out["joy"] = FLOP_JOY
		out["gain_mult"] = FLOP_GAIN
		out["attraction"] = ATTRACT * (0.0 - ATTRACT_PIVOT)
		return out
	out["joy"] = float(a["joy"]) * stale
	out["gain_mult"] = float(a["gain"])
	out["attraction"] = ATTRACT * (stale - ATTRACT_PIVOT)
	out["draw"] = maxf(0.0, DRAW * (stale - DRAW_PIVOT))
	var w: Dictionary = a["tastes"]
	var tastes := {}
	for t in TASTES:
		tastes[t] = float(w[t])
	out["tastes"] = tastes
	return out


# What a theatre visit gives ONE passenger right now. `taste` is a taste tag or a
# Dictionary of tag -> weight ("" or unknown counts as a neutral 1.0). Returns:
#   act         String  act on stage ("" = house band)
#   slot        int     -1 between shows
#   status      String  "ok", "flop", "noshow" or "house"
#   mult        float   this passenger's taste multiplier for the act
#   joy         float   add to the passenger's happiness (replaces JOY["theatre"])
#   gain_mult   float   multiply DEFS["theatre"]["gain"] by this
#   price       float   ticket price (replaces DEFS["theatre"]["price"])
#   attraction  float   SUBTRACT from the theatre's score in pick_room: positive means
#                       worth a longer walk, negative means they would rather go elsewhere
#   draw        float   ADD to SEEK for the fun need while this show is on: fans come
#                       even when they are not bored yet (0 for the house band)
func visit(day: int, day_fraction: float, taste) -> Dictionary:
	var c := current(day, day_fraction)
	var id: String = c["act"]
	var m := 1.0
	if id != "" and not c["flopped"]:
		m = taste_mult(id, taste)
	var stale: float = c["stale"]
	var out := {"act": id, "slot": c["slot"], "status": c["status"], "mult": m,
		"joy": float(c["joy"]) * m, "gain_mult": c["gain_mult"], "price": c["price"],
		"attraction": c["attraction"], "draw": c["draw"]}
	if id != "" and not c["flopped"]:
		out["attraction"] = ATTRACT * (m * stale - ATTRACT_PIVOT)
		out["draw"] = maxf(0.0, DRAW * (m * stale - DRAW_PIVOT))
	return out


# ================================================================ the books
func _stat(act_id: String) -> Dictionary:
	if not stats.has(act_id):
		stats[act_id] = {"tickets": 0, "income": 0.0, "shows": 0, "fees": 0.0, "flops": 0, "noshows": 0}
	return stats[act_id]


# Count a ticket sold. Pass the day and the slot the visit ENDED in (slot_at(), so -1
# between shows) and the price charged. The sale is credited to the act that was on, or to
# the house band for empty slots, no-shows and the time between shows.
func record_sale(day: int, slot: int, price: float) -> void:
	var id := booked(day, slot)
	var key := day * 10 + slot
	if id != "" and shows.has(key):
		var res: Dictionary = shows[key]
		if res["status"] == "noshow":
			id = ""
	var st := _stat(id)
	st["tickets"] = int(st["tickets"]) + 1
	st["income"] = float(st["income"]) + price


# Forget the cruise's results (show outcomes and sales). The booking sheet is kept: call
# this when a cruise starts.
func reset_stats() -> void:
	stats.clear()
	shows.clear()
	last_key = -1


# The cruise so far in numbers. Returns a Dictionary with keys:
#   fees          float  fees paid to acts that went on
#   shows         int    performances that went on
#   flops         int
#   noshows       int
#   tickets       int    all theatre tickets, house band included
#   income        float  all theatre ticket money
#   house_tickets int
#   house_income  float
#   acts          Array  one Dictionary per act that was booked to go on, best net first:
#                        {id, name, short, tickets, income, shows, fees, flops, noshows, net}
#                        (net = income - fees)
#   hit           String act id with the best net, "" if no act played
#   flop          String act id with the worst net, "" unless two or more acts played
func summary() -> Dictionary:
	var out := {"fees": 0.0, "shows": 0, "flops": 0, "noshows": 0, "tickets": 0, "income": 0.0,
		"house_tickets": 0, "house_income": 0.0, "acts": [], "hit": "", "flop": ""}
	var rows: Array = []
	for id in stats:
		var st: Dictionary = stats[id]
		out["tickets"] = int(out["tickets"]) + int(st["tickets"])
		out["income"] = float(out["income"]) + float(st["income"])
		if str(id) == "":
			out["house_tickets"] = int(st["tickets"])
			out["house_income"] = float(st["income"])
			continue
		var a := get_act(str(id))
		out["fees"] = float(out["fees"]) + float(st["fees"])
		out["shows"] = int(out["shows"]) + int(st["shows"])
		out["flops"] = int(out["flops"]) + int(st["flops"])
		out["noshows"] = int(out["noshows"]) + int(st["noshows"])
		rows.append({"id": id, "name": a.get("name", id), "short": a.get("short", id),
			"tickets": int(st["tickets"]), "income": float(st["income"]), "shows": int(st["shows"]),
			"fees": float(st["fees"]), "flops": int(st["flops"]), "noshows": int(st["noshows"]),
			"net": float(st["income"]) - float(st["fees"])})
	rows.sort_custom(func(x, y): return float(x["net"]) > float(y["net"]))
	out["acts"] = rows
	var played: Array = []
	for r in rows:
		var row: Dictionary = r
		if int(row["shows"]) > 0:
			played.append(row)
	if played.size() >= 1:
		var top: Dictionary = played[0]
		out["hit"] = top["id"]
	if played.size() >= 2:
		var bottom: Dictionary = played[played.size() - 1]
		out["flop"] = bottom["id"]
	return out


static func _money(v: float) -> String:
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0.0 else "$") + s + out


# Up to four short lines for the cruise report (each ends with a newline; every line is
# under 64 characters). "" if the theatre sold nothing and no act was booked.
func report_text() -> String:
	var s := summary()
	var rows: Array = s["acts"]
	if int(s["tickets"]) == 0 and rows.is_empty():
		return ""
	var t := ""
	if int(s["shows"]) == 0 and int(s["noshows"]) == 0:
		t += "Theatre: house band all cruise. %d tickets, %s.\n" % [int(s["tickets"]), _money(float(s["income"]))]
		return t
	t += "Theatre: %d %s, fees %s. %d tickets, %s.\n" % [
		int(s["shows"]), "show" if int(s["shows"]) == 1 else "shows", _money(float(s["fees"])), int(s["tickets"]), _money(float(s["income"]))]
	for r in rows:
		var row: Dictionary = r
		if row["id"] == s["hit"]:
			t += "  Hit: %s, %d tickets, %s for a %s fee\n" % [row["short"], int(row["tickets"]), _money(float(row["income"])), _money(float(row["fees"]))]
	for r in rows:
		var row: Dictionary = r
		if row["id"] == s["flop"]:
			t += "  Flop: %s, %d tickets, %s for a %s fee\n" % [row["short"], int(row["tickets"]), _money(float(row["income"])), _money(float(row["fees"]))]
	var mishaps := PackedStringArray()
	for r in rows:
		var row: Dictionary = r
		if int(row["noshows"]) > 0:
			mishaps.append("%s did not turn up" % row["short"])
		elif int(row["flops"]) > 0:
			mishaps.append("%s died on stage" % row["short"])
	if mishaps.size() > 2:
		t += "  Mishaps: %d shows went wrong. It happens.\n" % (int(s["flops"]) + int(s["noshows"]))
	elif mishaps.size() > 0:
		t += "  %s.\n" % ", ".join(mishaps)
	return t


# ================================================================ save / load
# The booking sheet, safe for JSON. The cruise's results (show outcomes, ticket sales) are
# not saved, and nor is the list of signed acts: the game owns that.
#   {"days": int, "sheet": [[act id, act id], ...], "kinds": ["sea" | "port", ...]}
func save_state() -> Dictionary:
	var rows: Array = []
	var ks: Array = []
	for d in range(1, days + 1):
		var row: Array = []
		for s in SLOTS.size():
			row.append(booked(d, s))
		rows.append(row)
		ks.append(str(kinds[d - 1]))
	return {"days": days, "sheet": rows, "kinds": ks}


# Missing keys keep what is there now ("days" alone resizes the sheet, as set_days()
# does). Acts that no longer exist become the house band; junk is ignored.
func load_state(d: Dictionary) -> void:
	var saved = d.get("sheet")
	var n = d.get("days")
	if n is float or n is int:
		set_days(int(n))
	elif saved is Array:
		set_days(saved.size())
	if saved is Array:
		for i in mini(days, saved.size()):
			var row = saved[i]
			if not (row is Array):
				continue
			for s in mini(SLOTS.size(), row.size()):
				book(i + 1, s, str(row[s]))
	var ks = d.get("kinds")
	if ks is Array:
		for i in mini(days, ks.size()):
			kinds[i] = "port" if str(ks[i]) == "port" else "sea"
