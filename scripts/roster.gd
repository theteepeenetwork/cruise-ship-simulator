extends RefCounted
# Cruise Shipulator - who is who among the crew.
#
# The 40 applicants on the quay (assets/candidates.json, each with a portrait),
# names for crew who were aboard before anyone had a name, the newcomers who turn
# up each time the ship comes home, and what a walking pace means in tiles.

const PACE_WORDS := ["Dawdles", "Ambles", "Steady", "Brisk", "Scurries"]
const PACE_SPEED := [58.0, 65.0, 72.0, 79.0, 86.0]      # the old range was 66 to 78; the average is the same
const NEWCOMERS := 3          # fresh applicants each time the ship comes home
const QUAY_ROOM := 40         # no more than this many wait at once

const FIRST := ["Ida", "Rupert", "Shanice", "Fergus", "Lin", "Brenda", "Amit", "Ken", "Alma", "Desmond", "Maureen", "Tariq",
	"Edna", "Lionel", "Chidi", "Pauline", "Arthur", "Mei", "Derek", "Nora", "Sanjay", "Betty", "Oswald", "Grace", "Vernon",
	"Joyce", "Marek", "Hazel", "Cyril", "Rita", "Emeka", "Dot", "Alan", "Vera", "Hugo", "Peggy", "Ravi", "Elsie", "Monty", "June"]
const LAST := ["Blenkinsop", "Vane", "Okoro", "Tate", "Zhao", "Hartle", "Desai", "Sowerby", "Ashby", "Crump", "Pettifer",
	"Oyelaran", "Wragg", "Gosling", "Nkemelu", "Truscott", "Bagley", "Huang", "Mould", "Ferriby", "Chowdhury", "Sprott",
	"Kettle", "Onions", "Pargeter", "Dabbs", "Nowak", "Tibbs", "Ollerenshaw", "Raikes", "Fawcett", "Binns", "Loomes",
	"Stott", "Hobday", "Mudge", "Clegg"]
const NEW_QUIPS := [
	"Arrived by rowing boat. Will not say from where.",
	"Has a reference from a ferry. The ferry signed it.",
	"Was told this was the queue for chips. Stayed anyway.",
	"Owns one sea shanty and is not afraid to use it.",
	"Came third in a knot-tying contest of two.",
	"Says the last captain cried when they left. Does not say why.",
	"Can fold a deckchair. Cannot unfold one.",
	"Brought their own whistle. Nobody asked.",
	"Has read half a book about boats.",
	"Waves at lighthouses. Waits for an answer.",
	"Once found land by accident and has dined out on it since.",
	"Packed for two weeks. In a biscuit tin.",
]
# The engineers on the quay when a game begins. No portraits: they would not sit still for one.
const ENGINEERS := [
	["Mavis Sprocket", "Mended a lighthouse once. It now also picks up Radio 2."],
	["Gareth Flange", "Calls every machine 'she'. Including the toaster. Especially the toaster."],
	["Olwen Grommet", "Has never lost a spanner. Has lost three apprentices."],
	["Sidney Bodge", "His repairs are temporary. Some are older than the ship."],
	["Delyth Cogwell", "Can hear a loose bolt two decks away. Cannot hear the dinner gong."],
	["Barry Lagging", "Sucks his teeth before every job. It is the only part that is free."],
	["Fraser McWhirr", "Says she cannae take any more. She usually can."],
	["Nadia Welder", "Owns eleven kinds of tape and trusts two of them."],
]
# The Masters-at-Arms on the quay when a game begins: job id "officer". No portraits either: it would be evidence.
const OFFICERS := [
	["Constance Belay", "Twenty years on the door of a Bridlington ballroom. Has heard all the songs."],
	["Hamish Brigg", "Can clear a bar by clearing his throat."],
	["Winifred Stern", "Confiscated a trombone in 1998. Still has it."],
	["Clive Bulwark", "Says 'Now then' and means all of it."],
	["Dilys Ironside", "Has escorted an entire stag party to bed. Twice. The same one."],
	["Obadiah Truncheon", "The surname is a coincidence. He would like that understood."],
	["Maud Halyard", "Walks so quietly that the rowdy sober up out of fright."],
	["Percy Lightfoot", "Believes in second chances. Keeps a list of who has had theirs."],
]
const JOB_NAMES := {"officer": "Master-at-Arms"}
const JOB_PLURALS := {"officer": "Masters-at-Arms"}

# One trait each, fixed by name like the pace. drain: how fast they tire. rest: how
# fast a break goes. clean: how long a clean takes. fix: how long a repair takes. charm: what a passenger's mood
# gains (or loses) on leaving a room this steward runs.
# march: an officer's pace with a passenger in tow. notice: how long before an officer notices the singing.
const TRAITS := {
	"tireless": {"name": "Tireless", "note": "Tires a third slower.", "drain": 0.67},
	"napper": {"name": "Fond of a nap", "note": "Tires a third faster.", "drain": 1.33},
	"gulper": {"name": "Bolts their tea", "note": "Breaks take half the time.", "rest": 2.0},
	"lingerer": {"name": "Lingers over tea", "note": "Breaks take half as long again.", "rest": 0.67},
	"charmer": {"name": "Charmer", "note": "Passengers leave their room a little happier.", "charm": 0.6, "job": "steward"},
	"grump": {"name": "Bit of a grump", "note": "Passengers leave their room a little less happy.", "charm": -0.6, "job": "steward"},
	"scrubber": {"name": "Demon scrubber", "note": "Cleans a room in half the time.", "clean": 0.5, "job": "cleaner"},
	"leaner": {"name": "Leans on the mop", "note": "Takes half as long again to clean a room.", "clean": 1.5, "job": "cleaner"},
	"thumper": {"name": "Percussive methods", "note": "Mends a room in half the time, mostly with a hammer.", "fix": 0.5, "job": "engineer"},
	"manual": {"name": "Reads the manual", "note": "Takes half as long again to mend a room. Twice, if it has diagrams.", "fix": 1.5, "job": "engineer"},
	"firm": {"name": "Firm but fair", "note": "Walks a rowdy passenger to bed a third faster.", "march": 1.35, "job": "officer"},
	"blind": {"name": "Turns a blind eye", "note": "Takes three times as long to notice anybody singing.", "notice": 3.0, "job": "officer"},
}
# Ten tickets in the hat for each job: four are blank.
const TRAIT_HAT := {
	"steward": ["", "", "", "", "tireless", "napper", "gulper", "lingerer", "charmer", "grump"],
	"cleaner": ["", "", "", "", "tireless", "napper", "gulper", "lingerer", "scrubber", "leaner"],
	"engineer": ["", "", "", "", "tireless", "napper", "gulper", "lingerer", "thumper", "manual"],
	"officer": ["", "", "", "", "tireless", "napper", "gulper", "lingerer", "firm", "blind"],
}
const STRIPE_EVERY := 3       # cruises served for each stripe
const MAX_STRIPES := 3
const STRIPE_DRAIN := 0.9     # each stripe: tires a tenth slower
const RAISE := 0.1            # each stripe: asks for a tenth of the starting wage more
const PATIENCE := 2           # cruises someone waits for a rise before walking off
const SULK_DRAIN := 1.15      # tires faster while waiting for one

static var faces := {}
static var special: Font


static func pace_of(name: String) -> int:
	# Fixed for each name, so the same applicant always walks the same way.
	return [1, 2, 2, 3, 3, 3, 3, 4, 4, 5][absi(name.hash()) % 10]


static func trait_of(name: String, job: String) -> String:
	# Fixed for each name. A different hash from the pace, so the two are not linked.
	var hat: Array = TRAIT_HAT.get(job, [""])
	return hat[absi((name + "!").hash()) % hat.size()]


static func trait_name(id: String) -> String:
	return str(TRAITS[id]["name"]) if TRAITS.has(id) else "Nothing to declare"


static func trait_note(id: String) -> String:
	return str(TRAITS[id]["note"]) if TRAITS.has(id) else ""


static func trait_num(id: String, key: String, fallback: float) -> float:
	return float(TRAITS[id].get(key, fallback)) if TRAITS.has(id) else fallback


static func stripes_for(trips: int) -> int:
	return clampi(int(trips / float(STRIPE_EVERY)), 0, MAX_STRIPES)


static func raise_for(base_wage: float) -> float:
	return maxf(1.0, round(base_wage * RAISE))


static func pace_from_speed(s: float) -> int:
	return clampi(roundi((s - 58.0) / 7.0) + 1, 1, 5)


static func face_key(name: String) -> String:
	return name.to_lower().replace(" ", "_")


static func candidates() -> Array:
	var out: Array = []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://assets/candidates.json"))
	if parsed is Array:
		for it in parsed:
			if it is Dictionary and it.get("job", "") in ["steward", "cleaner"]:
				var nm := str(it.get("name", ""))
				out.append({"name": nm, "job": str(it["job"]), "quip": str(it.get("quip", "")), "pace": pace_of(nm), "face": face_key(nm), "trait": trait_of(nm, str(it["job"]))})
	out.append_array(engineers())
	out.append_array(officers())
	return out


static func engineers() -> Array:
	# They wear their own faces: "" means the sprite they have on deck.
	var out: Array = []
	for e in ENGINEERS:
		var nm := str(e[0])
		out.append({"name": nm, "job": "engineer", "quip": str(e[1]), "pace": pace_of(nm), "face": "", "trait": trait_of(nm, "engineer")})
	return out


static func officers() -> Array:
	var out: Array = []
	for e in OFFICERS:
		var nm := str(e[0])
		out.append({"name": nm, "job": "officer", "quip": str(e[1]), "pace": pace_of(nm), "face": "", "trait": trait_of(nm, "officer")})
	return out


static func job_name(job: String) -> String:
	# What the job is called on paper: "Steward", "Master-at-Arms".
	return str(JOB_NAMES.get(job, job.capitalize()))


static func job_plural(job: String) -> String:
	return str(JOB_PLURALS.get(job, job.capitalize() + "s"))


static func spare_name(i: int) -> String:
	# A name for crew who had none: every pair is different for the first 1,480.
	return "%s %s" % [FIRST[i % FIRST.size()], LAST[(i + int(i / float(FIRST.size())) * 7) % LAST.size()]]


static func newcomer_job(serial: int) -> String:
	# Who turns up on the quay: mostly stewards, a cleaner every third, an engineer now and then,
	# a Master-at-Arms less often still.
	if serial % 7 == 3:
		return "engineer"
	if serial % 11 == 6:
		return "officer"
	return "cleaner" if serial % 3 == 2 else "steward"


static func newcomer(serial: int, job: String) -> Dictionary:
	var nm: String = spare_name(700 + serial * 3)
	return {"name": nm, "job": job, "quip": NEW_QUIPS[serial % NEW_QUIPS.size()], "pace": pace_of(nm), "face": "", "trait": trait_of(nm, job)}


const OLD_WAGE := {"engineer": 70.0, "officer": 65.0}      # what these two were paid a day before their wages were eased


static func rebase(job: String, wage: float, ask: float, wages: Dictionary) -> Dictionary:
	# Somebody from a save made when engineers and Masters-at-Arms cost more. They come back on
	# today's basic wage, plus today's rise for every rise they had been paid, and anything they
	# were asking for is asked again at today's rate. Nobody else is touched.
	if not OLD_WAGE.has(job) or not wages.has(job):
		return {"wage": wage, "ask": ask}
	var was: float = float(OLD_WAGE[job])
	var now: float = float(wages[job])
	var paid: int = clampi(roundi((wage - was) / raise_for(was)), 0, MAX_STRIPES)
	return {"wage": now + paid * raise_for(now), "ask": raise_for(now) if ask > 0.0 else 0.0}


static func clean(it, wages: Dictionary, eased: bool = true) -> Dictionary:
	# One applicant or crew member read back from a save file, or {} if it is not one.
	# eased is false for a save from before the specialists' wages came down: see rebase().
	if not (it is Dictionary):
		return {}
	var job := str(it.get("job", ""))
	if not wages.has(job):
		return {}
	var p = it.get("pace", 3)
	var nm := str(it.get("name", "Somebody")).left(40)
	# A save from before traits: everyone gets the one their name always had coming.
	var tr = it.get("trait")
	if not (tr is String and (tr == "" or (TRAITS.has(tr) and str(TRAITS[tr].get("job", job)) == job))):
		tr = trait_of(nm, job)
	var base: float = float(wages[job])
	var num := func(key: String, fallback: float, lo: float, hi: float) -> float:
		var v = it.get(key)
		return clampf(float(v), lo, hi) if (v is float or v is int) else fallback
	var pay := {"wage": num.call("wage", base, base, base * 3.0), "ask": num.call("ask", 0.0, 0.0, base)}
	if not eased:
		pay = rebase(job, float(pay["wage"]), float(pay["ask"]), wages)
	return {"trait": tr, "trips": int(num.call("trips", 0.0, 0.0, 9999.0)), "wage": pay["wage"],
		"ask": pay["ask"], "waited": int(num.call("waited", 0.0, 0.0, 99.0)),
		"name": nm, "job": job, "quip": str(it.get("quip", "")).left(200),
		"pace": clampi(int(p) if (p is float or p is int) else 3, 1, 5), "face": str(it.get("face", "")).left(60)}


static func portrait(key: String) -> Texture2D:
	if key == "" or key.contains("/") or key.contains("."):
		return null
	if not faces.has(key):
		var bytes := FileAccess.get_file_as_bytes("res://assets/portraits/%s.png" % key)
		var img := Image.new()
		faces[key] = ImageTexture.create_from_image(img) if not bytes.is_empty() and img.load_png_from_buffer(bytes) == OK else null
	return faces[key]


static func typewriter() -> Font:
	# Special Elite, for the office title and the quips.
	if special == null:
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes("res://assets/fonts/SpecialElite-Regular.woff2")
		special = ff if ff.data.size() > 0 else ThemeDB.fallback_font
	return special
