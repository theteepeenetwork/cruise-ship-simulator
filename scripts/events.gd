extends RefCounted
# Cruise Shipulator - random events at sea.
# Pure data and static functions: no nodes, no randomness of its own, no game state.
# The game supplies a context dictionary and random floats; this module answers with
# an event, and (once the player has chosen) a list of generic EFFECTS for the game to apply.
#
# ============================================================== THE CONTEXT (ctx)
# A Dictionary built by the game at the moment of the check:
#   "day_type"    String  "sea" or "port" (today's entry in the schedule)
#   "region"      String  "tropics", "ruins" or "fjords" (today's port, or the waters we are in)
#   "day"         int     1-based day of the cruise
#   "total_days"  int     length of the cruise in days (schedule.size())
#   "avg_dirt"    float   mean room dirt, 0-100
#   "avg_happy"   float   mean passenger happiness, 0-100
#   "pax"         int     passengers on the cruise (not yet gone home)
#   "reputation"  float   0-100
#   "money"       float   current bank balance
#   "fired"       Array   ids of events that have already fired this cruise
#   "rooms"       Array   room type strings built on the ship, e.g. ["buffet", "pool"]
#
# ============================================================== THE EFFECTS
# resolve() returns concrete effects, each a Dictionary with a "type" and exactly the
# parameters listed. All numbers are floats. "Every passenger" means every passenger
# of this cruise who has not gone home (aboard or ashore) unless stated otherwise.
#
#   {"type": "money", "amount": A}
#       money += A. Negative is a cost. The up-front price of a choice arrives as one of these.
#   {"type": "happy", "amount": A}
#       Every passenger: happy = clamp(happy + A, 0, 100).
#   {"type": "need_cap", "need": N, "value": V}
#       N is "food", "loo", "fun", "rest" or "shop".
#       Every passenger: needs[N] = min(needs[N], V). (Low means urgent, so this creates demand.)
#   {"type": "need_add", "need": N, "amount": A}
#       Every passenger: needs[N] = clamp(needs[N] + A, 0, 100). (Positive satisfies the need.)
#   {"type": "close_room", "room": R, "seconds": S}
#       R is a room type ("buffet", "toilet", "bar", "theatre", "shop", "pool").
#       Every room of that type counts as closed (as if unstaffed) for the next S seconds
#       of sim time. People already inside finish normally. No rooms of that type: no-op.
#   {"type": "dirt", "amount": A}
#       Every room: dirt = clamp(dirt + A, 0, 100). Negative cleans.
#   {"type": "reputation", "amount": A}
#       reputation = clamp(reputation + A, 0, 100), applied immediately.
#   {"type": "crew_energy", "amount": A}
#       Every crew member: energy = clamp(energy + A, 0, 100).
#   {"type": "delay", "seconds": S}
#       Today lasts S seconds longer (the day ends at DAY_LEN + all delays so far today).
#   {"type": "ill", "fraction": F}
#       F is 0-1. Pick ceil(F x passengers aboard) passengers at random from those aboard
#       (not ashore, not gone). Each one, once, immediately:
#           happy = max(0, happy - ILL_HAPPY)
#           needs["loo"]  = min(needs["loo"], ILL_LOO)
#           needs["rest"] = min(needs["rest"], ILL_REST)
#           needs["food"] = 100          (off their food)
#       That is all the event does by itself. When the lurgy is switched on (game.gd, sick_on)
#       each of them also catches it properly and stays ill: see scripts/sickbay.gd.
#   {"type": "tannoy", "text": T}
#       announce_text(T).
#
# In the event TABLE below a money effect may say "per_pax": X instead of "amount";
# resolve() turns it into a plain amount (X x ctx.pax, capped at +/- PER_PAX_CAP).
# The game only ever sees the eleven concrete forms above.
#
# ============================================================== MONEY SCALES WITH THE SHIP
# The dollar figures in the TABLE (every choice "cost" and every fixed money "amount", fines
# and windfalls alike) are what a ship carrying SCALE_REF_PAX passengers pays. For any other
# ship they are multiplied by money_scale(ctx):
#     clamp((ctx.pax / SCALE_REF_PAX) ^ SCALE_POWER, SCALE_MIN, SCALE_MAX)
# (16 passengers x0.52, 40 x1.00, 80 x1.65; floor x0.45 below 14, ceiling x2.00 above 104)
# and rounded to the nearest MONEY_STEP dollars. A ctx with no "pax" key is not scaled.
# "per_pax" amounts already follow the passenger count and are left alone.
# choice_cost(), can_afford(), choice_summary() and resolve() all quote the scaled figure
# when they are given the ctx.

const ILL_HAPPY := 12.0
const ILL_LOO := 5.0
const ILL_REST := 25.0
const PER_PAX_CAP := 3000.0

const SCALE_REF_PAX := 40.0
const SCALE_POWER := 0.72
const SCALE_MIN := 0.45
const SCALE_MAX := 2.0
const MONEY_STEP := 10.0

const NEEDS := ["food", "loo", "fun", "rest", "shop"]
const ROOMS := ["buffet", "toilet", "bar", "theatre", "shop", "pool"]
const REGIONS := ["tropics", "ruins", "fjords"]

# Parameters of each concrete effect type: name -> "float" or "string".
const EFFECT_SPEC := {
	"money": {"amount": "float"},
	"happy": {"amount": "float"},
	"need_cap": {"need": "string", "value": "float"},
	"need_add": {"need": "string", "amount": "float"},
	"close_room": {"room": "string", "seconds": "float"},
	"dirt": {"amount": "float"},
	"reputation": {"amount": "float"},
	"crew_energy": {"amount": "float"},
	"delay": {"seconds": "float"},
	"ill": {"fraction": "float"},
	"tannoy": {"text": "string"},
}

# ---- how often things happen. The game checks about twice a day.
# The chance at a check depends on how far "behind schedule" the cruise is: we aim for
# one event per EVENT_EVERY_DAYS days, so a quiet cruise gets likelier to have one and a
# cruise that has just had one calms down.
const EVENT_EVERY_DAYS := 3.0
const MAX_TARGET := 4.0
const BASE_CHANCE := 0.10
const DUE_CHANCE := 0.22
const MIN_CHANCE := 0.03
const MAX_CHANCE := 0.50

const ROOM_WORD := {"buffet": "buffet", "toilet": "toilets", "bar": "bar", "theatre": "theatre",
	"shop": "gift shop", "pool": "pool"}
const NEED_CAP_WORD := {"food": "everyone gets peckish", "loo": "a rush on the toilets", "fun": "everyone gets bored",
	"rest": "everyone needs a lie down", "shop": "everyone wants the shops"}
const NEED_ADD_WORD := {"food": "appetites", "loo": "bladders", "fun": "boredom", "rest": "tiredness", "shop": "shopping urges"}

# ============================================================== THE EVENTS
# Event fields:
#   id, name, text      what it is
#   tannoy              a line for the tannoy when it fires (the game may announce it)
#   day_type            "sea", "port" or "" for either
#   regions             [] for anywhere, else the regions it can happen in
#   needs_room          "" or a room type that must be on the ship
#   weight              base weight in the draw
#   weight_per          {ctx key: weight added per unit of that value}
#   region_mult         {region: multiplier on the weight}
#   choices             2 or 3 of:
#       label, cost (up-front dollars, 0 for free) and EITHER
#       effects + text                                   (a sure thing)
#       OR chance (0-1) or chance_by {key, at0, at100}   (a gamble: chance of the "win" branch,
#          win {effects, text}, lose {effects, text}      fixed, or linear in a 0-100 ctx value)
const EVENTS := [
	{"id": "storm", "name": "A Bit of Weather",
		"text": "The barometer has fallen off the wall. A storm sits squarely across our course and the horizon has started going up and down in a manner several passengers describe as 'personal'.",
		"tannoy": "Passengers may notice some slight movement. This is the sea. It was in the brochure.",
		"day_type": "sea", "regions": [], "needs_room": "", "weight": 1.2, "weight_per": {}, "region_mult": {"fjords": 1.6},
		"choices": [
			{"label": "Ride it out", "cost": 0,
				"effects": [{"type": "happy", "amount": -8.0}, {"type": "need_cap", "need": "loo", "value": 25.0},
					{"type": "close_room", "room": "pool", "seconds": 40.0}, {"type": "ill", "fraction": 0.15},
					{"type": "tannoy", "text": "The pool is closed, as most of it is now in the bar."}],
				"text": "We went straight through the middle. The pool emptied itself, the toilets filled up, and the pianist finished his set from underneath the piano."},
			{"label": "Sail round it", "cost": 900,
				"effects": [{"type": "delay", "seconds": 15.0}, {"type": "happy", "amount": -2.0}],
				"text": "We took the scenic route around the edge. It cost a tank of fuel and we are running late, but nobody's dinner made a second appearance."},
			{"label": "Free brandy for the nerves", "cost": 450,
				"effects": [{"type": "happy", "amount": -3.0}, {"type": "need_cap", "need": "loo", "value": 30.0},
					{"type": "need_add", "need": "fun", "amount": 25.0}, {"type": "close_room", "room": "pool", "seconds": 40.0},
					{"type": "dirt", "amount": 6.0}],
				"text": "The storm was just as bad, but by the second glass most passengers believed the ship was holding still and it was they who were swaying."},
		]},
	{"id": "tummy_bug", "name": "The Buffet's Revenge",
		"text": "The ship's doctor reports a queue outside the medical bay and a smell he describes only as 'diagnostic'. Something is going round, and the prawns are the main suspect. The dirtier the ship, the faster it travels.",
		"tannoy": "Would passengers kindly wash their hands. Yes, again. Yes, you.",
		"day_type": "", "regions": [], "needs_room": "", "weight": 0.25, "weight_per": {"avg_dirt": 0.05}, "region_mult": {},
		"choices": [
			{"label": "Deep clean and quarantine", "cost": 1200,
				"effects": [{"type": "ill", "fraction": 0.10}, {"type": "dirt", "amount": -40.0},
					{"type": "close_room", "room": "buffet", "seconds": 20.0}, {"type": "crew_energy", "amount": -15.0}],
				"text": "Men in paper suits bleached everything that stood still, including a passenger asleep on a lounger. The outbreak stopped at a handful of cabins."},
			{"label": "Blame the sea air", "cost": 0,
				"effects": [{"type": "ill", "fraction": 0.35}, {"type": "reputation", "amount": -3.0},
					{"type": "tannoy", "text": "The queue for the toilets now has its own queue."}],
				"text": "You issued a statement about bracing ocean breezes. A third of the ship spent the afternoon somewhere small with a lock on the door, composing reviews."},
			{"label": "Ginger biscuits and optimism", "cost": 200, "chance": 0.5,
				"win": {"effects": [{"type": "ill", "fraction": 0.10}, {"type": "happy", "amount": 2.0}],
					"text": "Remarkably, it worked. Either ginger is medicine or it was only ever the one dodgy prawn. A few casualties, and everyone else got a biscuit."},
				"lose": {"effects": [{"type": "ill", "fraction": 0.45}, {"type": "happy", "amount": -4.0}],
					"text": "The biscuits did nothing except give the bug something to travel on. Nearly half the ship has gone a delicate shade of green."}},
		]},
	{"id": "engine", "name": "A Worrying Clunk",
		"text": "There has been a clunk from below, followed by a silence, followed by the chief engineer asking whether anyone has seen a bolt 'about so big'. We are down to one engine and a good deal of hope.",
		"tannoy": "The noise you may have heard was normal. The silence afterwards is being looked into.",
		"day_type": "sea", "regions": [], "needs_room": "", "weight": 1.0, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Radio for a tug", "cost": 1500,
				"effects": [{"type": "tannoy", "text": "The small boat pulling us is a planned excursion. Please wave."}],
				"text": "A tug named Brenda towed us along at a very respectable speed. We are on time, and the invoice was delivered by rope."},
			{"label": "Limp along on one engine", "cost": 0,
				"effects": [{"type": "delay", "seconds": 25.0}, {"type": "happy", "amount": -6.0}],
				"text": "We proceeded at the pace of a determined swan. Passengers have begun asking the crew whether we are there yet. We are not, and will not be for a while."},
			{"label": "Let the chief hit it with a spanner", "cost": 0, "chance": 0.6,
				"win": {"effects": [{"type": "crew_energy", "amount": -15.0}],
					"text": "One good whack and the engine coughed back into life. The chief is exhausted, insufferable and now wants the spanner mentioned in the newsletter."},
				"lose": {"effects": [{"type": "delay", "seconds": 35.0}, {"type": "happy", "amount": -9.0}, {"type": "money", "amount": -600.0}],
					"text": "There was a second clunk, then a third, then the spanner went in as well. We are drifting, parts are on order and so, apparently, is a new spanner."}},
		]},
	{"id": "celebrity", "name": "Somebody Off The Telly",
		"text": "A man in sunglasses and a very large hat has been recognised by the bar staff as that bloke from that thing. He has asked for 'no fuss', in the voice of a man who would like some fuss.",
		"tannoy": "Passengers are asked not to stare at the gentleman in the hat. He is staring at you to check.",
		"day_type": "", "regions": [], "needs_room": "", "weight": 1.0, "weight_per": {"reputation": 0.006}, "region_mult": {},
		"choices": [
			{"label": "Roll out the red carpet", "cost": 800,
				"effects": [{"type": "reputation", "amount": 4.0}, {"type": "happy", "amount": 5.0}, {"type": "crew_energy", "amount": -15.0}],
				"text": "Champagne, the captain's table and a steward assigned purely to laugh at his anecdotes. He has posted a photo of himself on our deck with the word 'blessed'."},
			{"label": "Treat him like everyone else", "cost": 0, "chance": 0.5,
				"win": {"effects": [{"type": "reputation", "amount": 3.0}],
					"text": "He queued for the buffet like a normal person and found it 'wonderfully grounding'. He has told his followers we are the real deal."},
				"lose": {"effects": [{"type": "reputation", "amount": -3.0}, {"type": "happy", "amount": -1.0}],
					"text": "He queued for the buffet like a normal person and hated every second of it. His followers have been told, at length and in capitals."}},
			{"label": "Charge for selfies", "cost": 0,
				"effects": [{"type": "money", "per_pax": 9.0}, {"type": "happy", "amount": -3.0}, {"type": "reputation", "amount": -2.0}],
				"text": "A velvet rope, a card machine and a steward shouting 'next'. It made a tidy sum. He has left by the tradesman's gangway and his agent would like a word."},
		]},
	{"id": "overboard", "name": "Man Overboard (Allegedly)",
		"text": "A passenger reports seeing 'a figure in a white dinner jacket' go over the rail by the sun deck. Nobody has been reported missing, although to be fair nobody has been counted either.",
		"tannoy": "Would all passengers please check that they are still aboard.",
		"day_type": "sea", "regions": [], "needs_room": "", "weight": 1.0, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Turn back and search", "cost": 400,
				"effects": [{"type": "delay", "seconds": 20.0}, {"type": "crew_energy", "amount": -20.0}, {"type": "happy", "amount": 3.0},
					{"type": "reputation", "amount": 1.0}],
				"text": "After a full search pattern we recovered the casualty: one sun lounger and the jacket that had been drying on it. The passengers rather enjoyed the drama."},
			{"label": "Do a headcount first", "cost": 0, "chance": 0.7,
				"win": {"effects": [{"type": "happy", "amount": -2.0}, {"type": "crew_energy", "amount": -8.0}],
					"text": "Everyone present, if grumpy about being counted twice. The 'figure' was a lounger with a jacket on it. We sailed on without losing a minute."},
				"lose": {"effects": [{"type": "reputation", "amount": -5.0}, {"type": "happy", "amount": -6.0}, {"type": "delay", "seconds": 10.0}],
					"text": "We were one short. He turned up an hour later, asleep in a lifeboat, but not before his wife had described our sense of urgency to everybody aboard."}},
		]},
	{"id": "inspection", "name": "Surprise Inspection",
		"text": "A person with a clipboard, a torch and no visible sense of humour is on the gangway asking to see 'everything, starting with the bits you'd rather I didn't'. The cleaner the ship, the better this goes.",
		"tannoy": "Crew are reminded that today is a Code Clipboard. Look busy. Busier than that.",
		"day_type": "port", "regions": [], "needs_room": "", "weight": 1.3, "weight_per": {"avg_dirt": 0.02}, "region_mult": {},
		"choices": [
			{"label": "Welcome them aboard", "cost": 0, "chance_by": {"key": "avg_dirt", "at0": 0.95, "at100": -0.45},
				"win": {"effects": [{"type": "reputation", "amount": 4.0}, {"type": "tannoy", "text": "We have passed our inspection. The certificate is on display over the stain."}],
					"text": "The inspector ran a white glove along the buffet and found nothing but disappointment. A certificate has been issued and grudgingly signed."},
				"lose": {"effects": [{"type": "money", "amount": -2000.0}, {"type": "reputation", "amount": -5.0}],
					"text": "The white glove did not survive the buffet. We have been fined, and the report uses the word 'sticky' eleven times."}},
			{"label": "Stall them and scrub like mad", "cost": 700,
				"effects": [{"type": "dirt", "amount": -35.0}, {"type": "crew_energy", "amount": -30.0}, {"type": "reputation", "amount": 1.0}],
				"text": "The purser gave a forty-minute tour of the lobby while every hand aboard scrubbed. A pass, just. The crew can no longer feel their arms."},
			{"label": "Offer a 'gift bag'", "cost": 1000, "chance": 0.75,
				"win": {"effects": [],
					"text": "The inspector weighed the gift bag thoughtfully, found the ship to be in excellent order and left without going below. Nothing more will be said."},
				"lose": {"effects": [{"type": "money", "amount": -2500.0}, {"type": "reputation", "amount": -6.0}],
					"text": "This turned out to be the one incorruptible inspector in the hemisphere. The gift bag is now evidence, and the fine has a second fine attached."}},
		]},
	{"id": "whale", "name": "Whale Off The Port Side",
		"text": "A whale has surfaced alongside and every passenger aboard has rushed to the same rail with a phone. The ship is leaning noticeably and the soup is travelling.",
		"tannoy": "There is a whale to port. Port is the left. No, the other left.",
		"day_type": "sea", "regions": [], "needs_room": "", "weight": 1.1, "weight_per": {}, "region_mult": {"fjords": 1.5},
		"choices": [
			{"label": "Let them enjoy it", "cost": 0,
				"effects": [{"type": "happy", "amount": 6.0}, {"type": "need_add", "need": "fun", "amount": 25.0},
					{"type": "dirt", "amount": 8.0}, {"type": "close_room", "room": "pool", "seconds": 20.0}],
				"text": "Everybody got their photograph. The list emptied a third of the pool across the deck and every drink on the port side, but nobody minded."},
			{"label": "Hire out binoculars", "cost": 0,
				"effects": [{"type": "money", "per_pax": 7.0}, {"type": "happy", "amount": 2.0}, {"type": "dirt", "amount": 8.0}],
				"text": "Binoculars at a very reasonable rate, deposit non-returnable. The whale performed for free and the takings were excellent."},
			{"label": "Steer in for a closer look", "cost": 0, "chance": 0.65,
				"win": {"effects": [{"type": "happy", "amount": 10.0}, {"type": "reputation", "amount": 2.0}, {"type": "need_add", "need": "fun", "amount": 30.0}],
					"text": "It breached twenty yards off the rail. Grown adults wept. This is going straight to the top of every review."},
				"lose": {"effects": [{"type": "happy", "amount": -4.0}, {"type": "dirt", "amount": 14.0}, {"type": "close_room", "room": "pool", "seconds": 20.0}],
					"text": "The whale took one look at us, exhaled across the entire sun deck and left. Everything now smells of elderly fish."}},
		]},
	{"id": "diva", "name": "Artistic Differences",
		"text": "Tonight's headline act, the internationally tolerated crooner Lance Velour, has locked himself in his dressing room. His demands: a bowl of only blue sweets, a bigger poster and 'some respect'.",
		"tannoy": "Tonight's show is subject to change, mood and the availability of blue sweets.",
		"day_type": "", "regions": [], "needs_room": "theatre", "weight": 1.0, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Give him what he wants", "cost": 900,
				"effects": [{"type": "happy", "amount": 4.0}, {"type": "need_add", "need": "fun", "amount": 15.0}],
				"text": "A steward spent two hours sorting sweets by colour. Lance gave the performance of his career, by which we mean it was the same as all the others."},
			{"label": "Cancel the show", "cost": 0,
				"effects": [{"type": "close_room", "room": "theatre", "seconds": 60.0}, {"type": "happy", "amount": -5.0},
					{"type": "tannoy", "text": "Tonight's show has been replaced by an evening of looking at the curtain."}],
				"text": "The theatre is dark and Lance is telling anyone who will listen that he was 'silenced'. The audience has gone to queue for the bar instead."},
			{"label": "Send on the purser and his ukulele", "cost": 0, "chance": 0.45,
				"win": {"effects": [{"type": "happy", "amount": 7.0}, {"type": "reputation", "amount": 1.0}],
					"text": "A triumph. Three encores, a conga line and a standing ovation. Lance has unlocked his door and is said to be 'reassessing his position'."},
				"lose": {"effects": [{"type": "happy", "amount": -7.0}, {"type": "close_room", "room": "theatre", "seconds": 30.0}],
					"text": "He knew one song and played it four times. The audience left during the third. The theatre is being aired."}},
		]},
	{"id": "wedding", "name": "A Sudden Wedding",
		"text": "Two passengers who met at the buffet on the first night have decided to get married. Today. They have asked whether the captain 'does that sort of thing' and whether there is cake.",
		"tannoy": "Would the owner of a lost bouquet please collect it from whoever caught it.",
		"day_type": "", "regions": [], "needs_room": "", "weight": 0.9, "weight_per": {}, "region_mult": {"tropics": 1.4},
		"choices": [
			{"label": "Lay on the full works", "cost": 1000,
				"effects": [{"type": "happy", "amount": 8.0}, {"type": "reputation", "amount": 3.0}, {"type": "dirt", "amount": 10.0},
					{"type": "crew_energy", "amount": -15.0}],
				"text": "Flowers, a cake with three storeys and the captain in his good hat. There was not a dry eye aboard, nor by midnight a clean floor."},
			{"label": "Sell them the bar package", "cost": 0,
				"effects": [{"type": "money", "per_pax": 8.0}, {"type": "happy", "amount": 3.0}, {"type": "dirt", "amount": 15.0},
					{"type": "crew_energy", "amount": -10.0}],
				"text": "No cake and no flowers, but the bar stayed open and the guests paid for every drop. The confetti will be turning up in the carpets for weeks."},
			{"label": "Politely decline", "cost": 0,
				"effects": [{"type": "happy", "amount": -4.0}, {"type": "reputation", "amount": -1.0}],
				"text": "You explained that the captain is licensed only to drive the ship. The couple are engaged, sulking, and telling people about it."},
		]},
	{"id": "poaching", "name": "Headhunters on the Quay",
		"text": "A smiling person in a Costalot Cruises blazer has been handing your crew business cards on the gangway, promising 'proper breaks' and 'a mess room with windows'. The crew have gone very quiet.",
		"tannoy": "Crew are reminded that the grass on other ships is also carpet.",
		"day_type": "port", "regions": [], "needs_room": "", "weight": 1.0, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Match the offer", "cost": 1100,
				"effects": [{"type": "crew_energy", "amount": 25.0}],
				"text": "A bonus all round and a promise to look into the windows. The crew have torn up the business cards and found a second wind."},
			{"label": "Call their bluff", "cost": 0, "chance": 0.55,
				"win": {"effects": [{"type": "crew_energy", "amount": -5.0}],
					"text": "It turns out Costalot's ships have no mess room at all, only 'a designated corridor'. Nobody left. There was a little light grumbling."},
				"lose": {"effects": [{"type": "crew_energy", "amount": -45.0}, {"type": "happy", "amount": -3.0}],
					"text": "Nobody actually left, but everybody thought about it at length and out loud. The crew are working to rule and sighing at passengers."}},
			{"label": "Throw a pizza party", "cost": 250,
				"effects": [{"type": "crew_energy", "amount": -18.0}, {"type": "dirt", "amount": 4.0}],
				"text": "There was one pizza between all of them and a banner reading 'YOU'RE VALUED'. Morale has dipped, though less than it might have."},
		]},
	{"id": "viral_review", "name": "Gone Viral",
		"text": "A passenger with an alarming number of followers has posted a video review of the ship from her sun lounger. It has been viewed two million times. Nobody on the bridge dares press play. The happier the ship, the kinder it is likely to be.",
		"tannoy": "Passengers filming the crew are reminded that the crew's good side is the far side.",
		"day_type": "", "regions": [], "needs_room": "", "weight": 1.0, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Play it to the whole ship", "cost": 0, "chance_by": {"key": "avg_happy", "at0": 0.05, "at100": 1.05},
				"win": {"effects": [{"type": "reputation", "amount": 5.0}, {"type": "happy", "amount": 3.0}],
					"text": "'Honestly? Obsessed.' Five stars, a shot of the sunset and a special mention for the buffet. Bookings are already up."},
				"lose": {"effects": [{"type": "reputation", "amount": -5.0}, {"type": "happy", "amount": -3.0}],
					"text": "It was titled 'I Queued For Everything' and it runs for eleven minutes. We played it on the big screen. All of it."}},
			{"label": "Pay her for a follow-up", "cost": 900,
				"effects": [{"type": "reputation", "amount": 3.0}],
				"text": "For a modest fee she posted a second video in which the ship is 'actually amazing, guys'. The small print says 'paid partnership'. Nobody reads that."},
			{"label": "Ignore the internet", "cost": 0,
				"effects": [{"type": "reputation", "amount": -1.0}],
				"text": "You declined to comment, watch, like or subscribe. It will blow over. Most of it. Probably."},
		]},
	{"id": "pirates", "name": "Pirates (Amateur)",
		"text": "We are being boarded by four archaeology students on a pedalo with a home-made flag. They demand, in their words, 'the wifi password and all your little shampoos'.",
		"tannoy": "We are being held to ransom. Please carry on, the ransom is very small.",
		"day_type": "sea", "regions": ["ruins"], "needs_room": "", "weight": 1.6, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Pay the ransom", "cost": 300,
				"effects": [{"type": "happy", "amount": 2.0}],
				"text": "A carrier bag of miniature toiletries was lowered over the side with some ceremony. The pirates pedalled away victorious and the passengers applauded."},
			{"label": "Repel boarders with leftovers", "cost": 0, "chance": 0.6,
				"win": {"effects": [{"type": "happy", "amount": 6.0}, {"type": "reputation", "amount": 2.0}, {"type": "need_add", "need": "fun", "amount": 20.0}],
					"text": "A volley of yesterday's bread rolls saw them off. The passengers are calling it the best show of the cruise and want to know when the next sitting is."},
				"lose": {"effects": [{"type": "happy", "amount": -5.0}, {"type": "dirt", "amount": 10.0}, {"type": "money", "amount": -500.0}],
					"text": "They threw the rolls back, and they were better shots. One porthole, two parasols and the captain's dignity will need replacing."}},
			{"label": "Invite them aboard to perform", "cost": 0,
				"effects": [{"type": "need_add", "need": "fun", "amount": 30.0}, {"type": "happy", "amount": 3.0}, {"type": "dirt", "amount": 12.0},
					{"type": "reputation", "amount": -1.0}],
				"text": "They did forty minutes of sea shanties and then ate their own weight at the buffet. Great fun, though 'boarded by pirates' now appears in the ship's log."},
		]},
	{"id": "heatwave", "name": "Scorchio",
		"text": "It is the hottest day anyone can remember and the ice machine has chosen this moment to make a sad noise and stop. The bar is serving drinks at what the menu now calls 'ambient'.",
		"tannoy": "Today's weather is hot. Passengers who are turning red are advised to turn over.",
		"day_type": "", "regions": ["tropics"], "needs_room": "", "weight": 1.2, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Fly in ice by helicopter", "cost": 1400,
				"effects": [{"type": "happy", "amount": 5.0}, {"type": "need_add", "need": "fun", "amount": 10.0}],
				"text": "Half a tonne of ice arrived by air to a round of applause. It is, per cube, the most expensive substance aboard, and it was worth it."},
			{"label": "Serve the drinks warm", "cost": 0,
				"effects": [{"type": "happy", "amount": -7.0}, {"type": "close_room", "room": "bar", "seconds": 30.0}],
				"text": "A warm gin and tonic is a sad thing. The bar shut for a while out of embarrassment and the passengers have been fanning themselves with the cocktail menu."},
			{"label": "Hose them down on deck", "cost": 0,
				"effects": [{"type": "happy", "amount": 2.0}, {"type": "dirt", "amount": 15.0}, {"type": "crew_energy", "amount": -20.0},
					{"type": "need_cap", "need": "rest", "value": 50.0}],
				"text": "The crew ran the fire hoses for an hour. The passengers loved it. The decks are a swamp, the crew are wilting and everybody wants a nap."},
		]},
	{"id": "aurora", "name": "The Northern Lights",
		"text": "The night watch reports that the sky may be about to do the thing from the brochure. It is three in the morning, eleven below zero, and every passenger aboard is fast asleep.",
		"tannoy": "If you look up now you may see the Northern Lights. If you look down you will see your slippers.",
		"day_type": "sea", "regions": ["fjords"], "needs_room": "", "weight": 1.6, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Wake everybody up", "cost": 0, "chance": 0.7,
				"win": {"effects": [{"type": "happy", "amount": 10.0}, {"type": "reputation", "amount": 2.0}, {"type": "need_cap", "need": "rest", "value": 40.0}],
					"text": "Green fire from one horizon to the other. A deck full of people in dressing gowns stood speechless on deck. They are shattered and they do not care."},
				"lose": {"effects": [{"type": "happy", "amount": -6.0}, {"type": "need_cap", "need": "rest", "value": 40.0}],
					"text": "By the time everyone was on deck it had clouded over. A deck full of people in dressing gowns looked at a cloud, then at the bridge."}},
			{"label": "Blankets, cocoa and a deck party", "cost": 600,
				"effects": [{"type": "happy", "amount": 6.0}, {"type": "need_cap", "need": "rest", "value": 60.0}, {"type": "need_add", "need": "food", "amount": 15.0}],
				"text": "With a blanket and a mug of cocoa nobody much minded what the sky did. It did a bit. A lovely night was had regardless."},
			{"label": "Let them sleep", "cost": 0,
				"effects": [{"type": "reputation", "amount": -1.0}],
				"text": "The lights were magnificent, the night watch reports. At breakfast you may wish not to mention this."},
		]},
	{"id": "gulls", "name": "Gull Trouble",
		"text": "The local seagulls have worked out where the buffet is. They are large, organised and unafraid, and one has just left with an entire rotisserie chicken.",
		"tannoy": "Passengers are advised not to make eye contact with the gulls. They take it as a challenge.",
		"day_type": "port", "regions": [], "needs_room": "buffet", "weight": 1.0, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Hire the harbour falconer", "cost": 650,
				"effects": [{"type": "happy", "amount": 3.0}],
				"text": "A man arrived with a hawk called Kevin. The gulls left at once. Kevin stayed for lunch and posed for photographs."},
			{"label": "Shut the buffet until they leave", "cost": 0,
				"effects": [{"type": "close_room", "room": "buffet", "seconds": 35.0}, {"type": "dirt", "amount": 5.0}],
				"text": "With the buffet shuttered the gulls sat on the rail and stared in through the windows for a while, then gave up. So, eventually, did the queue."},
			{"label": "Let nature take its course", "cost": 0,
				"effects": [{"type": "dirt", "amount": 20.0}, {"type": "happy", "amount": -4.0}, {"type": "need_cap", "need": "food", "value": 50.0}],
				"text": "The gulls ate well. The passengers did not. What the gulls left behind is going to need a cleaner, a shovel and a strong stomach."},
		]},
	{"id": "stowaway", "name": "Unexpected Item in the Lifeboat",
		"text": "A routine check of lifeboat four has turned up a sleeping bag, a camping stove and a cheerful man called Gary, who says he has been aboard 'since about March'.",
		"tannoy": "Would the gentleman living in lifeboat four please report to the purser. Bring the stove.",
		"day_type": "sea", "regions": [], "needs_room": "", "weight": 0.9, "weight_per": {}, "region_mult": {},
		"choices": [
			{"label": "Give Gary a mop", "cost": 0, "chance": 0.6,
				"win": {"effects": [{"type": "dirt", "amount": -15.0}, {"type": "crew_energy", "amount": 15.0}],
					"text": "Gary is a natural. He has cleaned parts of the ship the crew did not know existed and they have all had a sit down."},
				"lose": {"effects": [{"type": "dirt", "amount": 12.0}, {"type": "happy", "amount": -2.0}],
					"text": "Gary mopped the buffet with the bucket from the toilets and then told the passengers about it. He has been relieved of the mop."}},
			{"label": "Sell Gary a ticket", "cost": 0,
				"effects": [{"type": "money", "amount": 350.0}, {"type": "reputation", "amount": -1.0}],
				"text": "Gary paid in cash, mostly coins, and has since filled in a comment card about the standard of the lifeboats."},
			{"label": "Radio the coastguard", "cost": 0,
				"effects": [{"type": "delay", "seconds": 12.0}, {"type": "reputation", "amount": 1.0}],
				"text": "We hove to while a launch collected him. He waved all the way to the horizon. The paperwork was done properly, which took a while."},
		]},
]


# ============================================================== lookups
static func ids() -> Array:
	var out: Array = []
	for e in EVENTS:
		out.append(e["id"])
	return out


static func get_event(id: String) -> Dictionary:
	for e in EVENTS:
		if e["id"] == id:
			return e
	return {}


static func _choice(event_id: String, choice_index: int) -> Dictionary:
	var e: Dictionary = get_event(event_id)
	if e.is_empty():
		return {}
	var choices: Array = e["choices"]
	if choice_index < 0 or choice_index >= choices.size():
		return {}
	return choices[choice_index]


static func is_gamble(event_id: String, choice_index: int) -> bool:
	var c: Dictionary = _choice(event_id, choice_index)
	return c.has("win")


# How much bigger or smaller the money is on this ship than on a SCALE_REF_PAX-passenger one.
# 1.0 when the ctx has no "pax" (so callers that pass no ctx get the table figures).
static func money_scale(ctx: Dictionary) -> float:
	if not ctx.has("pax"):
		return 1.0
	var pax := float(ctx["pax"])
	if pax <= 0.0:
		return SCALE_MIN
	return clampf(pow(pax / SCALE_REF_PAX, SCALE_POWER), SCALE_MIN, SCALE_MAX)


# A table dollar figure as this ship pays it: scaled, then rounded to MONEY_STEP (never to nothing).
static func scale_money(amount: float, ctx: Dictionary) -> float:
	if amount == 0.0:
		return 0.0
	var v := maxf(MONEY_STEP, round(absf(amount) * money_scale(ctx) / MONEY_STEP) * MONEY_STEP)
	return -v if amount < 0.0 else v


# The up-front price of a choice. Pass the ctx to get what THIS ship pays.
static func choice_cost(event_id: String, choice_index: int, ctx: Dictionary = {}) -> float:
	var c: Dictionary = _choice(event_id, choice_index)
	return scale_money(float(c.get("cost", 0)), ctx)


static func can_afford(event_id: String, choice_index: int, money: float, ctx: Dictionary = {}) -> bool:
	var c: Dictionary = _choice(event_id, choice_index)
	if c.is_empty():
		return false
	var cost := scale_money(float(c.get("cost", 0)), ctx)
	return cost <= 0.0 or money >= cost


# Chance (0-1) of the good branch of a gamble in this context, or -1.0 if the choice is a sure thing.
static func win_chance(event_id: String, choice_index: int, ctx: Dictionary) -> float:
	var c: Dictionary = _choice(event_id, choice_index)
	if not c.has("win"):
		return -1.0
	if c.has("chance_by"):
		var by: Dictionary = c["chance_by"]
		var key: String = by["key"]
		var v := clampf(float(ctx.get(key, 50.0)), 0.0, 100.0) / 100.0
		var at0: float = by["at0"]
		var at100: float = by["at100"]
		return clampf(lerpf(at0, at100, v), 0.05, 0.95)
	return clampf(float(c.get("chance", 0.5)), 0.0, 1.0)


# ============================================================== triggering
# Can this event happen in this context at all?
static func is_eligible(e: Dictionary, ctx: Dictionary) -> bool:
	var fired: Array = ctx.get("fired", [])
	if fired.has(e["id"]):
		return false
	var skip: Array = ctx.get("skip", [])      # kept off this cruise by something else (the weather forecast, for the storm)
	if skip.has(e["id"]):
		return false
	if int(ctx.get("pax", 0)) < 1:
		return false
	var day_type: String = e["day_type"]
	if day_type != "" and day_type != str(ctx.get("day_type", "sea")):
		return false
	var regions: Array = e["regions"]
	if not regions.is_empty() and not regions.has(str(ctx.get("region", ""))):
		return false
	var room: String = e["needs_room"]
	if room != "":
		var rooms: Array = ctx.get("rooms", [])
		if not rooms.has(room):
			return false
	return true


# Weight of an event in the draw (0 if it cannot happen).
static func event_weight(e: Dictionary, ctx: Dictionary) -> float:
	if not is_eligible(e, ctx):
		return 0.0
	var w: float = e["weight"]
	var per: Dictionary = e["weight_per"]
	for k in per:
		var key: String = k
		w += float(per[key]) * float(ctx.get(key, 0.0))
	var mult: Dictionary = e["region_mult"]
	var region := str(ctx.get("region", ""))
	if mult.has(region):
		w *= float(mult[region])
	return maxf(0.0, w)


# Chance that some event fires at this check.
static func fire_chance(ctx: Dictionary) -> float:
	var total := maxf(1.0, float(ctx.get("total_days", 3)))
	var day := clampf(float(ctx.get("day", 1)), 1.0, total)
	var fired: Array = ctx.get("fired", [])
	var target := clampf(total / EVENT_EVERY_DAYS, 1.0, MAX_TARGET)
	var due := target * day / total - float(fired.size())
	return clampf(BASE_CHANCE + DUE_CHANCE * due, MIN_CHANCE, MAX_CHANCE)


# One check. roll_fire and roll_pick are random floats in 0..1 from the caller.
# Returns the event Dictionary, or {} if nothing happens.
static func pick_event(ctx: Dictionary, roll_fire: float, roll_pick: float) -> Dictionary:
	if roll_fire >= fire_chance(ctx):
		return {}
	var weights: Array = []
	var total := 0.0
	for e in EVENTS:
		var w := event_weight(e, ctx)
		weights.append(w)
		total += w
	if total <= 0.0:
		return {}
	var target := clampf(roll_pick, 0.0, 0.999999) * total
	var last: Dictionary = {}
	for i in EVENTS.size():
		var w: float = weights[i]
		if w <= 0.0:
			continue
		last = EVENTS[i]
		if target < w:
			return last
		target -= w
	return last


# ============================================================== what to expect
# For the forecast. No dice are rolled here: these are averages.

# How many events a cruise of this length throws up on average, walking the same
# twice-a-day checks as the game with a running average of how many have fired.
static func expected_count(total_days: int) -> float:
	var total := maxi(1, total_days)
	var target := clampf(float(total) / EVENT_EVERY_DAYS, 1.0, MAX_TARGET)
	var fired := 0.0
	for day in range(1, total + 1):
		for check in 2:
			fired += clampf(BASE_CHANCE + DUE_CHANCE * (target * day / total - fired), MIN_CHANCE, MAX_CHANCE)
	return fired


static func _money_in(effects: Array, ctx: Dictionary) -> float:
	var v := 0.0
	for e in _concrete(effects, ctx):
		if str(e.get("type", "")) == "money":
			v += float(e["amount"])
	return v


# What a choice does to the bank on average: its price, plus the money in its outcome
# (for a gamble, both outcomes weighted by the odds). Negative is a cost.
static func expected_money(event_id: String, choice_index: int, ctx: Dictionary) -> float:
	var c: Dictionary = _choice(event_id, choice_index)
	if c.is_empty():
		return 0.0
	var v := -scale_money(float(c.get("cost", 0)), ctx)
	if c.has("win"):
		var p := win_chance(event_id, choice_index, ctx)
		v += p * _money_in(c["win"]["effects"], ctx) + (1.0 - p) * _money_in(c["lose"]["effects"], ctx)
	else:
		v += _money_in(c.get("effects", []), ctx)
	return v


# The average cost of one event in this context (positive dollars), for a captain who pays
# for the dearest answer every time. Cheaper answers exist, so this is money to set aside,
# not money sure to be spent. Events are weighted as the draw weights them.
static func typical_cost(ctx: Dictionary) -> float:
	var sum := 0.0
	var weight := 0.0
	for e in EVENTS:
		var w := event_weight(e, ctx)
		if w <= 0.0:
			continue
		var choices: Array = e["choices"]
		var dearest := 0.0
		for i in choices.size():
			dearest = minf(dearest, expected_money(str(e["id"]), i, ctx))
		sum += w * dearest
		weight += w
	return 0.0 if weight <= 0.0 else maxf(0.0, -sum / weight)


# ============================================================== resolving
static func _concrete(effects: Array, ctx: Dictionary) -> Array:
	var out: Array = []
	for f in effects:
		var fx: Dictionary = f
		var e: Dictionary = fx.duplicate()
		if e.has("per_pax"):
			var amount := float(e["per_pax"]) * float(ctx.get("pax", 0))
			e.erase("per_pax")
			e["amount"] = clampf(round(amount), -PER_PAX_CAP, PER_PAX_CAP)
		elif str(e.get("type", "")) == "money" and e.has("amount"):
			e["amount"] = scale_money(float(e["amount"]), ctx)
		out.append(e)
	return out


# The player picked a choice. roll is a random float in 0..1 (only used by gambles:
# roll < win_chance() is the good outcome). Returns:
#   "effects"      Array of concrete effect Dictionaries, in the order to apply them
#   "result_text"  what happened, then a line summarising the effects
#   "gamble"       bool, "won" bool (false for a sure thing)
static func resolve(event_id: String, choice_index: int, ctx: Dictionary, roll: float) -> Dictionary:
	var c: Dictionary = _choice(event_id, choice_index)
	if c.is_empty():
		return {"effects": [], "result_text": "", "gamble": false, "won": false}
	var effects: Array = []
	var cost := scale_money(float(c.get("cost", 0)), ctx)
	if cost > 0.0:
		effects.append({"type": "money", "amount": -cost})
	var gamble := c.has("win")
	var won := false
	var branch: Dictionary = c
	var prefix := ""
	if gamble:
		won = roll < win_chance(event_id, choice_index, ctx)
		branch = c["win"] if won else c["lose"]
		prefix = "It paid off. " if won else "It did not pay off. "
	var branch_effects: Array = branch["effects"]
	effects.append_array(_concrete(branch_effects, ctx))
	var text: String = prefix + str(branch["text"])
	var summary := describe_effects(effects)
	if summary != "":
		text += "\n\nOutcome: " + summary + "."
	return {"effects": effects, "result_text": text, "gamble": gamble, "won": won}


# ============================================================== words
static func money_text(v: float) -> String:
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0.0 else "$") + s + out


static func _signed(v: float) -> String:
	return ("+" if v >= 0.0 else "-") + str(int(round(absf(v))))


static func describe_effect(e: Dictionary) -> String:
	var type: String = e["type"]
	match type:
		"money":
			var a: float = e["amount"]
			return ("+" if a >= 0.0 else "-") + money_text(absf(a))
		"happy":
			return "happiness " + _signed(float(e["amount"]))
		"need_cap":
			return str(NEED_CAP_WORD[e["need"]])
		"need_add":
			var add: float = e["amount"]
			return "%s %s" % [NEED_ADD_WORD[e["need"]], "eased" if add >= 0.0 else "worsened"]
		"close_room":
			return "%s closed %ds" % [ROOM_WORD[e["room"]], int(round(float(e["seconds"])))]
		"dirt":
			return "dirt " + _signed(float(e["amount"]))
		"reputation":
			return "reputation " + _signed(float(e["amount"]))
		"crew_energy":
			return "crew energy " + _signed(float(e["amount"]))
		"delay":
			return "arrive %ds late" % int(round(float(e["seconds"])))
		"ill":
			return "%d%% of passengers ill" % int(round(float(e["fraction"]) * 100.0))
	return ""


# "-$900, arrive 15s late, happiness -2". Money effects are added together; tannoy lines are left out.
static func describe_effects(effects: Array) -> String:
	var parts: Array = []
	var cash := 0.0
	var has_cash := false
	for f in effects:
		var e: Dictionary = f
		if e["type"] == "money":
			cash += float(e["amount"])
			has_cash = true
			continue
		var s := describe_effect(e)
		if s != "":
			parts.append(s)
	if has_cash and cash != 0.0:
		parts.push_front(("+" if cash >= 0.0 else "-") + money_text(absf(cash)))
	return ", ".join(PackedStringArray(parts))


# One line for a choice button: what it costs and what it does, with the odds of any gamble.
static func choice_summary(event_id: String, choice_index: int, ctx: Dictionary) -> String:
	var c: Dictionary = _choice(event_id, choice_index)
	if c.is_empty():
		return ""
	var cost := scale_money(float(c.get("cost", 0)), ctx)
	var lead := ("Costs %s. " % money_text(cost)) if cost > 0.0 else "Free. "
	if not c.has("win"):
		var fx: Array = c["effects"]
		var s := describe_effects(_concrete(fx, ctx))
		return lead + _cap(s if s != "" else "nothing else happens") + "."
	var p := win_chance(event_id, choice_index, ctx)
	var win: Dictionary = c["win"]
	var lose: Dictionary = c["lose"]
	var win_fx: Array = win["effects"]
	var lose_fx: Array = lose["effects"]
	var ws := describe_effects(_concrete(win_fx, ctx))
	var ls := describe_effects(_concrete(lose_fx, ctx))
	return "%sGamble: %d%% chance of %s; otherwise %s." % [lead, int(round(p * 100.0)),
		ws if ws != "" else "no further trouble", ls if ls != "" else "no further trouble"]


static func _cap(s: String) -> String:
	if s == "":
		return s
	return s.substr(0, 1).to_upper() + s.substr(1)
