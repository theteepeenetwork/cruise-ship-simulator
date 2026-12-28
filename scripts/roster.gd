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

static var faces := {}
static var special: Font


static func pace_of(name: String) -> int:
	# Fixed for each name, so the same applicant always walks the same way.
	return [1, 2, 2, 3, 3, 3, 3, 4, 4, 5][absi(name.hash()) % 10]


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
				out.append({"name": nm, "job": str(it["job"]), "quip": str(it.get("quip", "")), "pace": pace_of(nm), "face": face_key(nm)})
	return out


static func spare_name(i: int) -> String:
	# A name for crew who had none: every pair is different for the first 1,480.
	return "%s %s" % [FIRST[i % FIRST.size()], LAST[(i + int(i / float(FIRST.size())) * 7) % LAST.size()]]


static func newcomer(serial: int, job: String) -> Dictionary:
	var nm: String = spare_name(700 + serial * 3)
	return {"name": nm, "job": job, "quip": NEW_QUIPS[serial % NEW_QUIPS.size()], "pace": pace_of(nm), "face": ""}


static func clean(it, wages: Dictionary) -> Dictionary:
	# One applicant or crew member read back from a save file, or {} if it is not one.
	if not (it is Dictionary):
		return {}
	var job := str(it.get("job", ""))
	if not wages.has(job):
		return {}
	var p = it.get("pace", 3)
	return {"name": str(it.get("name", "Somebody")).left(40), "job": job, "quip": str(it.get("quip", "")).left(200),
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
