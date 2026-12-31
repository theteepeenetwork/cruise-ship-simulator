extends RefCounted
# Cruise Shipulator - the weather at sea, and what the captain does about it.
#
# Each time the ship comes home the harbour office posts a forecast for the next
# cruise: calm, choppy or a storm. Rough water only matters on sea days. It turns a
# share of the passengers queasy (they want the Toilets far more often, go off their
# food and lose heart), knocks the fun out of the Pool or shuts it, and shakes every
# room that wears a little nearer to breaking. The captain can sail straight through
# it for nothing, pay for the fuel to go round it (one step calmer), plan a route
# through kinder waters, or have had the foresight to fit stabilisers in Dry Dock.
# The game (game.gd) owns the passengers, the rooms and the money; the numbers, the
# sums and the words live here. The maiden voyage is always calm.

const Hulls = preload("res://scripts/hulls.gd")
const Ports = preload("res://scripts/ports.gd")
const Engineering = preload("res://scripts/engineering.gd")

const CALM := 0
const CHOPPY := 1
const STORM := 2
const NAMES := ["calm", "choppy", "storm"]
const TITLES := ["Calm", "Choppy", "Storm"]
# The week's number runs from 0 to 1. Half the time it is calm, about a third choppy, the rest a storm.
const CHOPPY_FROM := 0.50
const STORM_FROM := 0.82
# Some waters are kinder than others: this is added to the week's number for the roughest region on the route.
const REGION_ROUGH := {"tropics": 0.0, "ruins": 0.05, "fjords": 0.14}
# What rough water does, by sea state.
const QUEASY := [0.0, 0.12, 0.35]     # share of the passengers who wake up queasy on a sea day
const DRAIN := [0.0, 0.02, 0.04]      # mood a queasy passenger loses each second
const POOL_JOY := [1.0, 0.5, 0.0]     # how much fun the Pool is. In a storm it is shut
const SHAKE := [0.0, 2.0, 6.0]        # wear added to every room that wears, each rough sea day
const LOO := 2.0                      # a queasy passenger needs the Toilets this many times as often (the words say "twice")
const FOOD := 0.4                     # and is this hungry
const OUTDOOR := ["pool"]             # rooms the weather gets at
# What helps.
const STABILISED := [1.0, 0.6, 0.3]   # share of the queasiness left, by Stabilisers level (Dry Dock)
const BISCUITS := 0.8                 # and with a Sick Bay aboard: the nurse hands round ginger biscuits
const TOLL_AFTER := [0.0, 0.035, 0.10] # what a rough cruise costs the next one in bookings, as a share of the fares: see toll()
const TOLL_MOST := 0.10               # and the most it can: a name can only fall so far
const TOLL_WORN := 0.6                # less for a ship already handing money back, whose name has less far to fall
const TOLL_NOW := 0.35                # extra refunds on the cruise itself, for each $1 of forecast refunds over the floor
const TOLL_FLOOR := 0.08              # that floor, as a share of the fares: a contented ship pays nothing extra on the day
const TOLL_TALK := 1.7                # each $1 of those refunds is somebody telling their friends
const TOLL_SEA := 2.0 / 3.0           # the share of days at sea on the cruises it was measured on (two days out of three)
const BOARD_ALSO := "A storm is forecast, and the forecast offers a way round it."      # Board's warning when it has others to give
const ROUND_DAY := 30.0               # going round: extra fuel for each sea day
const ROUND_BED := 2.25               # and for each bed, each sea day
const FIRST_ROUGH := 2                # the first cruise that can be anything but calm
const THOUGHT := "Is the floor moving?"
const SHUT := "Closed: too rough for swimming"

const MORNING := [
	[],
	[
		"The sea is a little lively this morning. Passengers are advised to hold the soup with both hands.",
		"It is choppy today. The horizon will be going up and down; please do not watch it.",
		"A moderate swell is running. The Pool has developed a tide.",
	],
	[
		"It is blowing a gale. The Pool is shut, on the grounds that it keeps leaving.",
		"Today's weather: all of it, at once. The Pool is closed and the Toilets are advised to brace.",
		"The captain describes conditions as bracing. The Pool is shut, and the deckchairs have gone on ahead.",
	],
]
# Read out on the quay after the crew's news, so each is kept to one row of the banner.
# The same mornings on a ship with no Pool to shut. Line for line, so the dice fall the same way.
const MORNING_DRY := [
	[],
	[
		"The sea is a little lively this morning. Passengers are advised to hold the soup with both hands.",
		"It is choppy today. The horizon will be going up and down; please do not watch it.",
		"A moderate swell is running. The soup of the day is on the move.",
	],
	[
		"It is blowing a gale. Passengers are asked to walk uphill in both directions.",
		"Today's weather: all of it, at once. The Toilets are advised to brace.",
		"The captain describes conditions as bracing. The deckchairs have gone on ahead.",
	],
]
const POSTED := [
	"The harbour office forecasts a flat calm. The brochure claimed as much all along.",
	"Next cruise looks choppy: one in eight will go green. The forecast has the details.",
	"The storm cone is up for the next cruise. The forecast offers the long way round.",
]

# The same, for a hull that does not notice (scripts/hulls.gd).
const POSTED_HARDY := [
	"The harbour office forecasts a flat calm. The brochure claimed as much all along.",
	"Next cruise looks choppy. Nobody aboard an icebreaker will be told, or need to be.",
	"The storm cone is up for the next cruise. The Reluctant has asked what all the fuss is about.",
]

var on := true                # off under --autotest unless --weather is given, so old runs still match
var roll := 0.0               # the week's number for the coming cruise (or the one in progress)
var prev := CALM              # what was forecast for the cruise before: storms do not come two running
var go_round := false         # the captain has paid for the long way round
var today := CALM             # the sea state right now: calm in port, whatever the forecast said
var sailing := CALM           # the sea state this cruise meets on its sea days, after any detour
var outlook_was := CALM       # what was forecast for the cruise in progress
var force := -1               # tests and screenshots: every forecast is this
var force_at := 0             # --outlook=storm@3: only that cruise is forced, and every other one is calm
var force_every := 0          # --outlook=storm/3: cruises 4, 7, 10 and so on are forced, and the rest are as the dice have it (with --charterevery=3)
var captain := ""             # the --autotest captain: "" sails through everything, "round" goes round storms, "roundall" round anything rough
var warned := false           # Board has already said its piece about the forecast
var under_way := false        # between Board and the next homecoming: g.voyage is this cruise, not the last one
var v_cost := 0.0             # fuel paid to go round, this cruise
var v_rough := 0              # rough sea days so far this cruise
var v_queasy := 0             # passengers who woke up queasy, added up over the cruise
var v_shut := 0               # days the Pool was shut
var week := RandomNumberGenerator.new()      # the forecast's own dice, so the same seed gets the same weather whatever the captain does
var dice := RandomNumberGenerator.new()      # and another set for who turns green


func setup(args: PackedStringArray, autotest: bool) -> void:
	on = not autotest
	week.randomize()
	dice.randomize()
	for a in args:
		if a == "--weather" or a.begins_with("--weather="):
			on = true
			captain = a.get_slice("=", 1) if a.contains("=") else ""
		elif a.begins_with("--outlook="):
			var want: String = a.get_slice("=", 1)
			force = NAMES.find(want.get_slice("@", 0).get_slice("/", 0))
			force_every = maxi(0, int(want.get_slice("/", 1))) if want.contains("/") else 0
			force_at = maxi(0, int(want.get_slice("@", 1))) if want.contains("@") else 0
		elif a == "--course=round":
			go_round = true
		elif a.begins_with("--seed="):
			week.seed = hash("weather %s" % a.get_slice("=", 1))
			dice.seed = hash("queasy %s" % a.get_slice("=", 1))
	roll = week.randf()


# ---------------------------------------------------------------- the forecast
static func state_for(number: float, was: int) -> int:
	if number >= STORM_FROM:
		return CHOPPY if was == STORM else STORM      # never two storms running: the second blows itself out to a chop
	return CHOPPY if number >= CHOPPY_FROM else CALM


static func roughness(stops: Array) -> float:
	# The roughest waters the route passes through.
	var most := 0.0
	for s in stops:
		most = maxf(most, float(REGION_ROUGH.get(str(Ports.get_port(str(s)).get("region", "")), 0.0)))
	return most


func cruise_no(g) -> int:
	# The cruise the forecast is for: the next one while in port, this one from the moment Board is pressed
	# (the game counts the cruise before it asks about the weather, and is still in port when it does).
	return g.voyage if (under_way or g.phase != g.PH_PORT) else g.voyage + 1


func outlook(g, cruise: int = -1) -> int:
	# The forecast for the cruise as planned: the week's number, and the waters on the route.
	if not on:
		return CALM
	if cruise < 0:
		cruise = cruise_no(g)
	if force >= 0 and (force_every == 0 or (cruise > force_every and cruise % force_every == 1)):
		return force if (force_at <= 0 or cruise == force_at) else CALM
	if cruise < FIRST_ROUGH:
		return CALM
	return state_for(roll + roughness(g.stops), prev)


func posted(g) -> bool:
	# Is there a forecast to show? Not before the maiden voyage: the first cruise is calm, and has enough to say already.
	return on and ((force >= 0 and force_at <= 0) or cruise_no(g) >= FIRST_ROUGH)


func ahead(g) -> int:
	# What the ship will actually meet: going round takes it one step calmer.
	return maxi(CALM, outlook(g) - 1) if go_round else outlook(g)


func rough_now(g) -> int:
	# For anything shown while the ship is out: the sea today. In port, what is coming.
	return ahead(g) if g.phase == g.PH_PORT else today


static func sea_days(stops: Array) -> int:
	var n := 0
	for d in Ports.plan_days(stops):
		if d["type"] != "port":
			n += 1
	return n


func round_cost(g) -> float:
	# The long way round burns fuel for every sea day, and more for a bigger ship.
	return roundf(sea_days(g.stops) * (ROUND_DAY + ROUND_BED * g.total_beds()))      # to the dollar: the bunker barge has no change


func cost_ahead(g) -> float:
	# For the forecast: what going round will cost the coming cruise, or what it has cost this one.
	if g.phase != g.PH_PORT:
		return v_cost
	return round_cost(g) if go_round and outlook(g) > CALM else 0.0


func queasy_share(g, state: int) -> float:
	var share: float = float(QUEASY[state]) * float(STABILISED[clampi(g.refit.level("stabilisers"), 0, STABILISED.size() - 1)]) * Hulls.num(g, "queasy")
	return share * (BISCUITS if g.count_rooms("sickbay") > 0 else 1.0)


func loo_load(g) -> float:
	# For the forecast: how much harder the Toilets will be worked, over the whole cruise.
	var state: int = ahead(g) if g.phase == g.PH_PORT else sailing
	if state == CALM:
		return 1.0
	var days: float = maxf(1.0, Ports.plan_days(g.stops).size())
	return 1.0 + queasy_share(g, state) * (LOO - 1.0) * sea_days(g.stops) / days


func toll(g, state: int, fares: float, refunds: float) -> Dictionary:
	# For the forecast: what rough water costs besides the fuel, fitted to paired test cruises (the same ship and
	# passengers with and without one rough cruise: see the README). It comes in two parts. "now" is this cruise's
	# extra refunds, and it is nothing at all on a ship whose passengers are content: it is the ship already handing
	# back more than TOLL_FLOOR of its fares that the weather tips over. "after" is the next cruise's bookings: a
	# rough cruise is marked down ashore, a storm by about five points of reputation, and that is where most of
	# the money goes. Whatever spares the queasy (Stabilisers, the Sick Bay's biscuits) spares that in the same measure.
	if not on or state <= CALM or fares <= 0.0 or Hulls.sea_legs(g):
		return {"now": 0.0, "after": 0.0}
	var days: float = maxf(1.0, Ports.plan_days(g.stops).size())
	var spared: float = queasy_share(g, state) / float(QUEASY[state])
	var now: float = TOLL_NOW * maxf(0.0, refunds - TOLL_FLOOR * fares)
	var talk: float = float(TOLL_AFTER[state]) * spared * fares * (sea_days(g.stops) / days) / TOLL_SEA
	return {"now": now, "after": maxf(0.0, minf(TOLL_MOST * fares - TOLL_WORN * now, talk + TOLL_TALK * now))}


func toll_ahead(g, fares: float, refunds: float) -> Dictionary:
	# What the coming cruise is set to meet (after any detour), or what this one is meeting.
	return toll(g, ahead(g) if (g.phase == g.PH_PORT and not under_way) else sailing, fares, refunds)


func saving(g, fares: float, refunds: float) -> float:
	# What the long way round saves, now and after, to set beside its price: the same sum one step calmer.
	var out: int = outlook(g)
	if g.phase != g.PH_PORT or under_way or out <= CALM:
		return 0.0
	var rough: Dictionary = toll(g, out, fares, refunds)
	var calmer: Dictionary = toll(g, out - 1, fares, refunds)
	return float(rough["now"]) + float(rough["after"]) - float(calmer["now"]) - float(calmer["after"])


static func toll_text(now: String, after: String, has_now: bool) -> String:
	# Beside "Rough seas" on the forecast.
	return "%s set aside, about %s off later bookings" % [now, after] if has_now else "about %s off later bookings" % after


func toggle(g) -> void:
	# The button on the forecast: go round, or change your mind. Only in port, and only with something to go round.
	if g.phase != g.PH_PORT or outlook(g) == CALM:
		return
	go_round = not go_round
	g.sfx("spend" if go_round else "click")


# ---------------------------------------------------------------- the cruise
func sail(g) -> void:
	# Tickets are sold and the ship is leaving: fix the course, and pay for it.
	v_cost = 0.0
	v_rough = 0
	v_queasy = 0
	v_shut = 0
	today = CALM
	warned = false
	under_way = true
	outlook_was = outlook(g)      # this cruise, which Board has already counted: the maiden voyage is cruise 1 here, and calm
	if g.autotest and on:      # the test captain decides at the gangway
		go_round = ((captain == "round" and outlook_was == STORM) or (captain == "roundall" and outlook_was > CALM)) and not Hulls.sea_legs(g)
	if outlook_was == CALM:
		go_round = false
	sailing = maxi(CALM, outlook_was - 1) if go_round else outlook_was
	if go_round:
		v_cost = round_cost(g)
		g.money -= v_cost      # it is fuel: the game bills it with the rest of the running costs


func board_word(g, said: bool = false) -> String:
	# Said once on the first press of Board when a storm is forecast and nothing has been decided.
	if warned or not on or go_round or outlook(g) < STORM or g.autotest or g.shot_mode or Hulls.sea_legs(g):
		return ""
	warned = said
	return "A storm is forecast, and you are set to sail straight through it. The forecast offers the long way round for $%d." % int(round_cost(g))


func board_warns(g, warns: Array, fits: Callable) -> Array:
	# Board's other warnings with the storm's added, if there is one to give and room to give it.
	var word: String = board_word(g)
	if word == "":
		return warns
	if warns.is_empty():
		warned = true
		return [word]
	var both: Array = [BOARD_ALSO] + warns
	if fits.call(" ".join(PackedStringArray(both))):
		warned = true
		return both
	return warns


func day_begins(g) -> void:
	# Every morning at sea. In a port of call the ship is tied up and nobody minds the weather.
	var was: int = today
	today = sailing if (on and g.port_today.is_empty()) else CALM
	for p in g.pax:
		p.queasy = false
	if today == CALM:
		if was > CALM and not g.port_today.is_empty():
			g.announce_text("We are alongside, and the floor has stopped moving. Passengers may let go of the furniture.")
		return
	v_rough += 1
	var share: float = queasy_share(g, today)
	var green := 0
	for p in g.pax:
		if p.state != g.ST_GONE and dice.randf() < share:
			p.queasy = true
			green += 1
			if green <= 4:      # a few say so; the rest just look it
				p.thought = THOUGHT
				p.thought_t = 3.0 + green
	v_queasy += green
	if float(POOL_JOY[today]) <= 0.0:
		if has_outdoor(g):
			v_shut += 1
		for type in OUTDOOR:
			g.closed_until[type] = maxf(float(g.closed_until.get(type, 0.0)), g.DAY_LEN)
			for r in g.rooms:
				if r.type == type:      # whoever was waiting for a swim is sent away, dry
					for p in r.queue.duplicate():
						p.state = g.ST_IDLE
						p.timer = 0.5
					r.queue.clear()
			for p in g.pax:      # and whoever was on the way there with a towel thinks better of it
				if p.state == g.ST_WALK and p.room != null and p.room.type == type and not p.riding:
					p.state = g.ST_IDLE
					p.timer = 0.5
					p.path = []
					p.goal = ""
					p.room = null
					p.need = ""
					p.climb = 0.0
					p.lift_t = 0.0
	if g.wear_on:
		for r in g.rooms:
			if Engineering.wears(r.type) and r.wear < Engineering.BROKEN:
				r.wear = maxf(r.wear, minf(Engineering.BROKEN - 1.0, r.wear + float(SHAKE[today])))      # shaken, not broken: the next visitor does that. (And never mended: a room within a point of breaking stays there)
	var t: String = (MORNING if has_outdoor(g) else MORNING_DRY)[today][dice.randi() % MORNING[today].size()]
	if go_round and v_rough == 1:
		t += " This is the long way round. The short way was worse."
	elif Hulls.sea_legs(g) and v_rough == 1:
		t += " Nobody aboard has noticed. She is an icebreaker."
	elif g.refit.level("stabilisers") > 0 and v_rough == 1:
		t += " The stabilisers are earning their keep."
	g.announce_text(t)
	g.sfx("thunder" if today == STORM else "splash", 1.0 if today == STORM else 0.7)
	if g.autotest:
		print("   ROUGH: cruise %d day %d, %s, %d of %d queasy" % [g.voyage, g.day, NAMES[today], green, g.pax.size()])


func has_outdoor(g) -> bool:
	# Is there a Pool (or anything else the weather gets at) aboard? The words leave it out when there is not.
	for type in OUTDOOR:
		if g.count_rooms(type) > 0:
			return true
	return false


func pax_tick(g, p, dt: float) -> void:
	# Queasy: the Toilets a good deal more often, the Buffet rather less, and no happier for either.
	if p.rowdy or p.ill:
		return      # they have troubles of their own
	var dec: Dictionary = p.T["decay"]
	p.needs["loo"] = maxf(0.0, float(p.needs["loo"]) - float(g.DECAY["loo"]) * float(dec["loo"]) * (LOO - 1.0) * dt)
	p.needs["food"] = minf(100.0, float(p.needs["food"]) + float(g.DECAY["food"]) * float(dec["food"]) * (1.0 - FOOD) * dt)
	g.minded.sum[g.minded.SICK] += minf(maxf(p.happy, 0.0), float(DRAIN[today]) * dt)
	p.happy -= float(DRAIN[today]) * dt


func event_skips() -> Array:
	# Events that may not turn up this cruise. "A Bit of Weather" (the random storm with its own way round) is
	# for cruises forecast calm: one storm at a time, and nobody pays twice to go round the same one.
	return ["storm"] if on and outlook_was > CALM else []


func joy(room_type: String) -> float:
	# A swim in a chop is half the fun.
	return float(POOL_JOY[today]) if OUTDOOR.has(room_type) else 1.0


func home(g) -> String:
	# Back in port: the weather moves on, and the harbour office posts the next forecast.
	# Returns what the tannoy should say about it, or "".
	prev = outlook_was
	today = CALM
	sailing = CALM
	go_round = false
	warned = false
	under_way = false
	roll = week.randf()
	if not on:
		return ""
	var next: int = outlook(g)
	if next == CALM and prev == CALM:
		return ""      # no news
	return POSTED_HARDY[next] if Hulls.sea_legs(g) else POSTED[next]


func dry_run(g, sum: Callable) -> float:
	# For marking the forecast (--fcdata): what a sum comes to with the weather left out of it.
	var was := [on, v_cost, sailing]
	on = false
	v_cost = 0.0
	sailing = CALM
	var got: float = float(sum.call())
	on = was[0]
	v_cost = was[1]
	sailing = was[2]
	return got


# ---------------------------------------------------------------- words
func title(g) -> String:
	return TITLES[rough_now(g)]


func forecast_text(g) -> String:
	# One line for the forecast panel and the weather glass: what is coming and what it will do.
	var out: int = outlook(g)
	var q: int = roundi(queasy_share(g, ahead(g)) * 100.0)
	if out == CALM:
		return "Calm"
	if Hulls.sea_legs(g) and not go_round:
		return "Storm: %snobody queasy" % ("the Pool shut, " if has_outdoor(g) else "") if out == STORM else "Choppy: nobody queasy%s" % (", the Pool worse than usual" if has_outdoor(g) else "")
	if go_round:
		return "Going round the %s: %s" % ["storm" if out == STORM else "chop", "calm instead" if ahead(g) == CALM else "a chop instead, %d%% queasy" % q]
	if out == STORM:
		return ("Storm: the Pool shut, %d%% queasy" if has_outdoor(g) else "Storm: %d%% queasy") % q
	return ("Choppy: %d%% queasy, the Pool half the fun" if has_outdoor(g) else "Choppy: %d%% queasy") % q


func button_text(g) -> String:
	if outlook(g) == CALM or g.phase != g.PH_PORT:
		return ""
	return "Sail straight through after all" if go_round else "Go round it: $%d of fuel" % int(round_cost(g))


static func offer_text(fuel: String, saved: String) -> String:
	# Beside "Long way round" (offered) or "Going round" (chosen) on the forecast: the price, and what the forecast thinks it buys.
	return "%s of fuel, saves about %s" % [fuel, saved]


func button_tip(g) -> String:
	if go_round:
		return "Back to the direct course, and the $%d stays in the till." % int(round_cost(g))
	return "The long way round is one step calmer: a storm becomes a chop, a chop becomes calm. Stabilisers from Dry Dock help either way."


func advice(g) -> String:
	# A sentence under the forecast when something rough is coming.
	var out: int = outlook(g)
	if out == CALM or g.phase != g.PH_PORT:
		return ""
	if Hulls.sea_legs(g):
		return "An icebreaker does not notice weather. Going round it would only burn the fuel."
	var t: String = "Queasy passengers tell their friends: a rough cruise costs most in the bookings after it."
	if roughness(g.stops) > 0.0 and force < 0 and state_for(roll, prev) < out:
		t += " The tropics are calmer this week."
	elif g.refit.level("stabilisers") == 0:
		t += " Stabilisers in Dry Dock help."
	return t


func glass_tip(g) -> String:
	# The weather glass in the top bar.
	if not on:
		return "The weather glass. Set fair."
	if g.phase == g.PH_PORT:
		var what: String = forecast_text(g)
		return "Forecast for the next cruise: %s. Click for the forecast." % (what.left(1).to_lower() + what.substr(1)) if outlook(g) > CALM else "Forecast for the next cruise: calm."
	if today > CALM:
		if not has_outdoor(g):
			return "%s today." % TITLES[today]
		return "%s today. %s" % [TITLES[today], "The Pool is shut." if today == STORM else "The Pool is half the fun."]
	return "Calm today." if sailing == CALM else "Calm for now. %s on the next sea day." % TITLES[sailing]


func status(g) -> String:
	# A word for the top bar, only when there is weather to speak of.
	if g.phase == g.PH_SEA and today > CALM:
		return ", %s" % NAMES[today]
	return ""


func report_line() -> String:
	# One line for the cruise report, or "" for a calm cruise nobody paid to arrange.
	if outlook_was == CALM:
		return ""
	var what: String = "a storm" if outlook_was == STORM else "a chop"
	var t: String
	if v_cost > 0.0:
		t = "Weather: went round %s for $%d of fuel%s." % [what, int(v_cost), "" if sailing == CALM else " and met a chop instead"]
	else:
		t = "Weather: sailed through %s." % what
	if v_rough > 0:
		t += " %d rough %s, %d queasy." % [v_rough, "day" if v_rough == 1 else "days", v_queasy]
	return t


func summary() -> String:
	return "WEATHER: forecast %s, %s, met %s, %d rough days, %d queasy, Pool shut %d days, fuel $%d" % [
		NAMES[outlook_was], "went round" if v_cost > 0.0 else "sailed through", NAMES[sailing], v_rough, v_queasy, v_shut, int(v_cost)]


static func tip() -> String:
	return "Shut in a storm, and half the fun in a chop."


static func refit_note() -> String:
	return "In rough seas: %d%% fewer queasy passengers, then %d%% fewer." % [roundi((1.0 - float(STABILISED[1])) * 100.0), roundi((1.0 - float(STABILISED[2])) * 100.0)]


# ---------------------------------------------------------------- saving
func save_state() -> Dictionary:
	return {"roll": roll, "prev": prev, "round": go_round}


func load_state(d: Dictionary, salt: int = 0) -> void:
	# A save from before there was weather has none of this: it gets a forecast of its own, and the
	# same one however often it is loaded (salt is made from the save), so nobody reloads for a calm.
	var r = d.get("roll")
	var fresh := RandomNumberGenerator.new()
	fresh.seed = hash("forecast %d" % salt)
	roll = clampf(float(r), 0.0, 1.0) if (r is float or r is int) else fresh.randf()
	var p = d.get("prev")
	prev = clampi(int(p), CALM, STORM) if (p is float or p is int) else CALM
	go_round = d.get("round") is bool and bool(d.get("round"))
	today = CALM
	sailing = CALM
	outlook_was = CALM
	warned = false
	under_way = false
	v_cost = 0.0
	v_rough = 0
	v_queasy = 0
	v_shut = 0
