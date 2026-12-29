extends RefCounted
# Cruise Shipulator - rowdy passengers, and what the Master-at-Arms does about them.
#
# Every drink at the Bar (and, less so, every free one at the Casino) makes a passenger
# a little more tipsy. It wears off with time, quicker with a plate from the Buffet or
# a lie down. Past a certain point they turn ROWDY: they sing, roam the corridors
# instead of using the rooms, leave a mess behind them and get on the nerves of anyone
# within a couple of tiles. Left alone they sober up in about a sea day, with a
# headache. A Master-at-Arms walks them to their cabin instead, where they sleep it
# off in a fraction of the time. The game (game.gd) owns the passengers and the crew;
# the numbers, the sums and the words live here.

# How tipsy one visit makes somebody, by room type, before their thirst is counted.
const DRINK := {"bar": 30.0, "casino": 20.0}
# Some crowds hold it better than others. Anyone not listed counts as 1.
const THIRST := {"party": 1.3, "roller": 1.1, "culture": 0.9, "pincher": 0.8, "family": 0.7, "pensioner": 0.7}
const QUIET_UNDER := 20     # with fewer passengers than this aboard nobody turns rowdy: a small ship is a polite ship
const ONE_IN := 7.0           # no more than one passenger in this many turns rowdy in a cruise
const ROWDY_AT := 100.0       # tipsy enough to start singing
const FULL := 130.0           # nobody gets tipsier than this
const MERRY := 50.0           # from here it shows in their details, and no further
const FADE := 0.4             # tipsiness lost each second, left to itself
const BUFFET_SOAK := 30.0     # a plate of something soaks this much up
const REST_SOAK := 45.0       # and a lie down, more
const ALONE_DAYS := 1.0       # sea days for a rowdy passenger to sober up with nobody's help
const HANGOVER := 14.0        # mood lost when they do
const SLEEP := 14.0           # seconds in the cabin once somebody has walked them there
const BED_HIT := 3.0          # mood lost to being sent to bed like a child
const PULSE := 4.0            # seconds between verses
const REACH := 2.5            # tiles: how far the singing carries
const HIT := 4.5              # mood each verse knocks off everybody in reach
const MESS := 5.0             # dirt left in the nearest room each verse
const MESS_REACH := 2         # tiles from a room's walls that still count as its doorstep
const ROAM := 7               # tiles a rowdy passenger lurches at a time
const CROWD_PULL := 0.6      # how often the lurch is towards a door with a queue outside it: singing wants an audience
const AVOID := ["fun", "shop", "tour"]   # nothing a passenger with a headache will pay for
const UNBOTHERED := ["party"]            # crowds who take the singing for part of the entertainment
# The Master-at-Arms.
const NOTICE := 5.0           # seconds of singing before one notices
const CATCH := 1.2            # tiles: near enough to take somebody by the elbow
const MARCH := 0.85           # walking pace with a passenger in tow, against their own
const BEDS_EACH := 40         # one copes with a ship of about this many beds and one Bar
const RELIEF := 0.5           # the share of the mood a singer has cost each neighbour that comes back the moment a Master-at-Arms takes them in hand
const RELIEF_REACH := 4.0     # tiles: near enough to see it happen, and say so
const ABOUT_TIME := "And about time too"
const COMPLAINT := "Rowdy passengers"
const SONG := "Show me the way to go home!"
const HEADACHE := "Oh, my head"
const SENT_TO_BED := "I was only singing"
const STATE := {      # for the passenger's details
	"merry": "Pleasantly merry",
	"rowdy": "Three sheets to the wind",
	"wanted": "Three sheets to the wind. %s is on the way.",
	"held": "Three sheets to the wind, and being seen to bed by %s",
	"bed": "Sleeping it off",
	"headache": "Has a headache. No more spending today.",
}

# The first one of a cruise goes out on the tannoy, with what is being done about it.
const LINES := [
	"A passenger has begun to sing. It is not on the programme.",
	"Somebody is three sheets to the wind, and it is not even windy.",
	"We have a rowdy passenger. They know all the words and none of the tune.",
	"A passenger is conducting the corridor. The corridor is not following.",
	"One of our guests has mistaken the main corridor for the last night of the Proms.",
]
const WHAT := {
	"none": "There is no Master-at-Arms aboard, so we wait for the headache. The Purser's Office hires them.",
	"coming": "The Master-at-Arms is on the way, and will see them to bed.",
	"break": "The Master-at-Arms is on a tea break, and will see them to bed directly afterwards.",
}


static func drink(room_type: String, pax_type: String) -> float:
	# How much tipsier one visit to this room makes this sort of passenger. 0 for a dry room.
	return float(DRINK.get(room_type, 0.0)) * float(THIRST.get(pax_type, 1.0))


static func serves(room_type: String) -> bool:
	return DRINK.has(room_type)


static func add(tipsy: float, more: float) -> float:
	return clampf(tipsy + more, 0.0, FULL)


static func most(aboard: int) -> int:
	# The most that turn rowdy in one cruise: one passenger in seven, rounded down, and always room for one.
	# After that the rest stop at merry, so a small ship with nothing but a Bar is not all singers.
	return maxi(1, int(float(aboard) / ONE_IN))


static func soak(room_type: String) -> float:
	# What a visit takes off again: the Buffet's stodge, or forty winks in the cabin.
	if room_type == "buffet":
		return BUFFET_SOAK
	return REST_SOAK if room_type == "cabins" else 0.0


static func fade(tipsy: float, dt: float) -> float:
	return maxf(0.0, tipsy - FADE * dt)


static func rowdy(tipsy: float) -> bool:
	return tipsy >= ROWDY_AT


static func alone_time(day_len: float) -> float:
	return ALONE_DAYS * day_len


static func minds(pax_type: String) -> bool:
	return not UNBOTHERED.has(pax_type)


static func avoids(need: String) -> bool:
	return AVOID.has(need)


static func relief(singer, pax: Array, tile: float) -> int:
	# Order restored. Everybody this singer had been annoying gets half of what it cost them back,
	# once, and the ones near enough to watch have something to say. Never more than was lost:
	# a ship with a Master-at-Arms is still a little worse off than a ship with no singing.
	# Returns how many were cheered.
	var id: int = singer.get_instance_id()
	var n := 0
	for q in pax:
		var lost: float = float(q.rowdy_by.get(id, 0.0))
		if q != singer and lost > 0.0:
			q.rowdy_by[id] = 0.0      # still on their list of singers met, but thanked for only once
			q.happy = clampf(q.happy + RELIEF * lost, 0.0, 100.0)
			n += 1
			if q.pos.distance_to(singer.pos) <= RELIEF_REACH * tile and q.thought_t <= 0.5:
				q.thought = ABOUT_TIME
				q.thought_t = 2.0
	return n


static func notice_time(mult: float = 1.0) -> float:
	return NOTICE * mult


static func count_bars(rooms: Array) -> int:
	var n := 0
	for r in rooms:
		if DRINK.has(r.type):
			n += 1
	return n


static func how(officers: int, resting: int) -> String:
	if officers <= 0:
		return "none"
	return "break" if resting >= officers else "coming"


static func line(pick: int, state: String) -> String:
	return "%s %s" % [LINES[posmod(pick, LINES.size())], WHAT[state]]


static func report_line(rowdies: int, escorted: int) -> String:
	# One line for the cruise report, or "" when nobody turned rowdy.
	if rowdies <= 0:
		return ""
	return "Rowdy passengers: %d. Escorted to bed: %d." % [rowdies, escorted]


static func summary(rowdies: int, escorted: int, alone: int, gripes: int, mood: float, officers: int) -> String:
	return "ORDER: %d turned rowdy, %d escorted to bed, %d sobered up alone, %d complaints, %d mood knocked off the neighbours, %d %s aboard" % [
		rowdies, escorted, alone, gripes, int(mood), officers, "Master-at-Arms" if officers == 1 else "Masters-at-Arms"]


static func hint(last_rowdy: int, officers: int) -> String:
	# For the Crew button, the forecast and the Purser's Office: what last cruise was like with nobody to keep order.
	if officers > 0 or last_rowdy <= 0:
		return ""
	return "%s turned rowdy last cruise and there is no Master-at-Arms aboard to see %s to bed." % [
		"One passenger" if last_rowdy == 1 else "%d passengers" % last_rowdy, "them"]


static func tip() -> String:
	return "Enough visits and somebody starts singing. A Master-at-Arms sees them to bed."
