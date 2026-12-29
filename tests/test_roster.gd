extends SceneTree
# Headless test for scripts/roster.gd: the applicants, their portraits, spare names and pace.
# Run:  godot --headless --path . -s tests/test_roster.gd

const Roster = preload("res://scripts/roster.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _init() -> void:
	var c: Array = Roster.candidates()
	check(c.size() == 56, "56 applicants on the quay (%d)" % c.size())
	check(c.filter(func(a): return a["job"] == "steward").size() == 25, "25 of them stewards")
	check(c.filter(func(a): return a["job"] == "cleaner").size() == 15, "15 of them cleaners")
	var eng: Array = c.filter(func(a): return a["job"] == "engineer")
	check(eng.size() == 8 and eng == Roster.engineers(), "8 of them engineers, the same eight each time")
	var off: Array = c.filter(func(a): return a["job"] == "officer")
	check(off.size() == 8 and off == Roster.officers(), "8 of them Masters-at-Arms, the same eight each time")
	var seen := {}
	var faces := 0
	var pace_sum := 0
	for a in c:
		seen[a["name"]] = true
		if a["job"] == "engineer" or a["job"] == "officer":
			continue      # no portraits: they wear the sprite they have on deck
		pace_sum += int(a["pace"])
		if FileAccess.file_exists("res://assets/portraits/%s.png" % a["face"]):
			faces += 1
	check(seen.size() == 56, "every applicant has a different name")
	check(faces == 40, "every steward and cleaner has a portrait file (%d)" % faces)
	check(eng.all(func(a): return a["face"] == "" and str(a["quip"]).length() > 20 and int(a["pace"]) >= 1 and int(a["pace"]) <= 5), "every engineer has a quip, a pace and no portrait")
	check(off.all(func(a): return a["face"] == "" and str(a["quip"]).length() > 20 and int(a["pace"]) >= 1 and int(a["pace"]) <= 5), "every Master-at-Arms has a quip, a pace and no portrait")
	check(pace_sum >= 100 and pace_sum <= 140, "average pace is near the middle (total %d of 40 x 3 = 120)" % pace_sum)
	var clash := 0
	for i in 120:
		var n: String = Roster.spare_name(i)
		if seen.has(n):
			clash += 1
		seen[n] = true
	check(clash == 0 and seen.size() == 176, "120 spare names, all different from each other and the applicants")
	for i in 60:
		var nc: Dictionary = Roster.newcomer(i, "steward")
		if seen.has(nc["name"]):
			clash += 1
		seen[nc["name"]] = true
	check(clash == 0, "60 newcomers have names nobody else has")
	check(Roster.pace_from_speed(66.0) == 2 and Roster.pace_from_speed(72.0) == 3 and Roster.pace_from_speed(78.0) == 4, "old walking speeds map to 2, 3 and 4 shoes")
	var mean := 0.0
	for s in Roster.PACE_SPEED:
		mean += s / 5.0
	check(is_equal_approx(mean, 72.0), "the five paces average the old speed, 72")
	var wages := {"steward": 60.0, "cleaner": 45.0}
	check(Roster.clean("junk", wages).is_empty() and Roster.clean({"job": "pirate"}, wages).is_empty(), "rubbish in a save file is refused")
	var ok: Dictionary = Roster.clean({"name": "A B", "job": "cleaner", "pace": 99.0, "face": "../x"}, wages)
	check(ok["pace"] == 5 and Roster.portrait(str(ok["face"])) == null, "a silly pace is clamped and an odd face path opens nothing")
	# Traits, stripes and pay rises.
	var jobs_ok := true
	var with_trait := 0
	for a in c:
		var tr: String = a["trait"]
		if tr != "":
			with_trait += 1
			jobs_ok = jobs_ok and Roster.TRAITS.has(tr) and str(Roster.TRAITS[tr].get("job", a["job"])) == a["job"]
		jobs_ok = jobs_ok and tr == Roster.trait_of(a["name"], a["job"])
	check(jobs_ok, "every trait suits the job and is the same each time it is asked for")
	check(with_trait >= 22 and with_trait <= 46, "roughly six in ten applicants have a trait (%d of 56)" % with_trait)
	var notes_ok := true
	for id in Roster.TRAITS:
		notes_ok = notes_ok and Roster.trait_name(id).length() <= 18 and Roster.trait_note(id).ends_with(".")
	check(notes_ok and Roster.trait_name("") == "Nothing to declare" and Roster.trait_note("nonsense") == "", "every trait has a short name and a note, and no trait reads sensibly")
	check(Roster.trait_num("tireless", "drain", 1.0) < 1.0 and Roster.trait_num("napper", "drain", 1.0) > 1.0 and Roster.trait_num("", "drain", 1.0) == 1.0 and Roster.trait_num("charmer", "drain", 1.0) == 1.0, "a trait changes only what it says it does")
	check(Roster.stripes_for(0) == 0 and Roster.stripes_for(2) == 0 and Roster.stripes_for(3) == 1 and Roster.stripes_for(8) == 2 and Roster.stripes_for(40) == 3, "a stripe every 3 cruises, 3 at most")
	check(Roster.raise_for(60.0) == 6.0 and Roster.raise_for(45.0) == 5.0, "a rise is a tenth of the starting wage: $6 and $5")
	var old: Dictionary = Roster.clean({"name": "Nigel Haddock", "job": "steward", "pace": 3, "face": "nigel_haddock"}, wages)
	check(old["trait"] == Roster.trait_of("Nigel Haddock", "steward") and old["wage"] == 60.0 and old["trips"] == 0 and old["ask"] == 0.0, "crew from an older save start on the basic wage with no service")
	var odd: Dictionary = Roster.clean({"name": "A B", "job": "steward", "trait": "scrubber", "wage": 9999, "ask": -4, "trips": "lots", "waited": 2}, wages)
	check(odd["trait"] != "scrubber" and odd["wage"] == 180.0 and odd["ask"] == 0.0 and odd["trips"] == 0 and odd["waited"] == 2, "a cleaner's trait on a steward, a silly wage and a silly rise are all put right")
	# Engineers.
	var ewages := {"steward": 60.0, "cleaner": 45.0, "engineer": 70.0, "officer": 65.0}
	var before_officers := {"steward": 60.0, "cleaner": 45.0, "engineer": 70.0}
	check(Roster.TRAIT_HAT.has("engineer") and Roster.TRAIT_HAT["engineer"].size() == 10 and Roster.TRAIT_HAT["engineer"].has("thumper") and Roster.TRAIT_HAT["engineer"].has("manual")
		and not Roster.TRAIT_HAT["engineer"].has("scrubber") and not Roster.TRAIT_HAT["steward"].has("thumper") and not Roster.TRAIT_HAT["cleaner"].has("manual"), "engineers draw from their own hat of ten, and nobody else gets their traits")
	check(str(Roster.TRAITS["thumper"]["job"]) == "engineer" and str(Roster.TRAITS["manual"]["job"]) == "engineer" and Roster.trait_num("thumper", "fix", 1.0) < 1.0
		and Roster.trait_num("manual", "fix", 1.0) > 1.0 and Roster.trait_num("scrubber", "fix", 1.0) == 1.0 and Roster.trait_num("thumper", "clean", 1.0) == 1.0, "one engineer trait mends faster, one slower, and neither does anything else")
	var hat_seen := {}
	for i in 400:
		hat_seen[Roster.trait_of("Engineer %d" % i, "engineer")] = true
	check(hat_seen.has("thumper") and hat_seen.has("manual") and hat_seen.has("") and not hat_seen.has("scrubber") and not hat_seen.has("charmer"), "names hand engineers both their traits, and none of anyone else's")
	check(Roster.clean({"name": "A B", "job": "engineer"}, wages).is_empty() and not Roster.clean({"name": "A B", "job": "engineer"}, ewages).is_empty(), "an engineer is only read back by a game that pays engineers")
	var round_ok := true
	for a in c:
		var back: Dictionary = Roster.clean(a, ewages)
		for k in ["name", "job", "quip", "pace", "face", "trait"]:
			round_ok = round_ok and back.get(k) == a[k]
		round_ok = round_ok and back["wage"] == ewages[a["job"]] and back["trips"] == 0
	check(round_ok, "all 56 applicants come back from a save as they went in")
	var kept: Dictionary = Roster.clean({"name": "Mavis Sprocket", "job": "engineer", "quip": "q", "pace": 2, "face": "", "trait": "thumper", "trips": 7, "wage": 84.0, "ask": 7.0, "waited": 1}, ewages)
	check(kept == {"name": "Mavis Sprocket", "job": "engineer", "quip": "q", "pace": 2, "face": "", "trait": "thumper", "trips": 7, "wage": 84.0, "ask": 7.0, "waited": 1}, "an engineer with service, a rise and a request round-trips through clean()")
	var wrong: Dictionary = Roster.clean({"name": "A B", "job": "engineer", "trait": "scrubber", "wage": 10}, ewages)
	check(wrong["trait"] == Roster.trait_of("A B", "engineer") and wrong["wage"] == 70.0, "a cleaner's trait on an engineer and a wage below the basic are put right")
	check(Roster.raise_for(70.0) == 7.0, "an engineer's rise is $7")
	# Engineers and Masters-at-Arms were $70 and $65 a day and are now $60 and $55. A save from before comes back on the new wage.
	var eased := {"steward": 60.0, "cleaner": 45.0, "engineer": 60.0, "officer": 55.0}
	check(Roster.OLD_WAGE == {"engineer": 70.0, "officer": 65.0} and Roster.raise_for(60.0) == 6.0 and Roster.raise_for(55.0) == 6.0, "the old wages are remembered, and a rise on the new ones is $6")
	check(Roster.rebase("engineer", 70.0, 0.0, eased) == {"wage": 60.0, "ask": 0.0} and Roster.rebase("officer", 65.0, 0.0, eased) == {"wage": 55.0, "ask": 0.0}, "an old engineer on $70 comes back on $60, an old Master-at-Arms on $65 on $55")
	check(Roster.rebase("engineer", 84.0, 7.0, eased) == {"wage": 72.0, "ask": 6.0} and Roster.rebase("officer", 78.0, 0.0, eased) == {"wage": 67.0, "ask": 0.0}, "rises already paid are kept at the new rate, and a rise asked for is asked again at it")
	check(Roster.rebase("steward", 72.0, 6.0, eased) == {"wage": 72.0, "ask": 6.0} and Roster.rebase("cleaner", 45.0, 0.0, eased) == {"wage": 45.0, "ask": 0.0}, "stewards and cleaners are left exactly as they were")
	check(Roster.rebase("engineer", 9999.0, 0.0, eased)["wage"] == 78.0 and Roster.rebase("engineer", 10.0, 0.0, eased)["wage"] == 60.0, "a silly old wage comes back as no more than three rises, and no less than the basic")
	var from_old: Dictionary = Roster.clean({"name": "Mavis Sprocket", "job": "engineer", "trait": "thumper", "trips": 7, "wage": 77.0, "ask": 7.0, "waited": 1}, eased, false)
	var from_new: Dictionary = Roster.clean({"name": "Mavis Sprocket", "job": "engineer", "trait": "thumper", "trips": 7, "wage": 77.0, "ask": 7.0, "waited": 1}, eased)
	check(from_old["wage"] == 66.0 and from_old["ask"] == 6.0 and from_old["trips"] == 7 and from_old["waited"] == 1 and from_new["wage"] == 77.0 and from_new["ask"] == 7.0, "clean() rebases only a save from before the change")
	var turn_up := {"steward": 0, "cleaner": 0, "engineer": 0, "officer": 0}
	for i in 42:
		turn_up[Roster.newcomer_job(i)] += 1
		var ne: Dictionary = Roster.newcomer(i, Roster.newcomer_job(i))
		if ne["job"] == "engineer" or ne["job"] == "officer":
			jobs_ok = jobs_ok and ne["trait"] == Roster.trait_of(ne["name"], ne["job"])
	check(turn_up["engineer"] == 6 and turn_up["cleaner"] == 12 and turn_up["steward"] == 21 and turn_up["officer"] == 3 and jobs_ok, "of 42 newcomers, 6 are engineers, 12 cleaners, 21 stewards and 3 Masters-at-Arms (%s)" % str(turn_up))
	# The Master-at-Arms: job id "officer".
	check(Roster.TRAIT_HAT.has("officer") and Roster.TRAIT_HAT["officer"].size() == 10 and Roster.TRAIT_HAT["officer"].has("firm") and Roster.TRAIT_HAT["officer"].has("blind")
		and not Roster.TRAIT_HAT["officer"].has("thumper") and not Roster.TRAIT_HAT["engineer"].has("firm") and not Roster.TRAIT_HAT["steward"].has("blind"), "officers draw from their own hat of ten, and nobody else gets their traits")
	check(str(Roster.TRAITS["firm"]["job"]) == "officer" and str(Roster.TRAITS["blind"]["job"]) == "officer" and Roster.trait_num("firm", "march", 1.0) > 1.0
		and Roster.trait_num("blind", "notice", 1.0) > 1.0 and Roster.trait_num("firm", "notice", 1.0) == 1.0 and Roster.trait_num("blind", "march", 1.0) == 1.0 and Roster.trait_num("thumper", "march", 1.0) == 1.0,
		"one officer trait walks them to bed faster, one is slower to notice, and neither does anything else")
	var off_seen := {}
	for i in 400:
		off_seen[Roster.trait_of("Officer %d" % i, "officer")] = true
	check(off_seen.has("firm") and off_seen.has("blind") and off_seen.has("") and not off_seen.has("thumper") and not off_seen.has("charmer"), "names hand officers both their traits, and none of anyone else's")
	check(Roster.clean({"name": "A B", "job": "officer"}, before_officers).is_empty() and not Roster.clean({"name": "A B", "job": "officer"}, ewages).is_empty(), "a Master-at-Arms is only read back by a game that pays them")
	var kept_o: Dictionary = Roster.clean({"name": "Hamish Brigg", "job": "officer", "quip": "q", "pace": 4, "face": "", "trait": "firm", "trips": 6, "wage": 78.0, "ask": 7.0, "waited": 1}, ewages)
	check(kept_o == {"name": "Hamish Brigg", "job": "officer", "quip": "q", "pace": 4, "face": "", "trait": "firm", "trips": 6, "wage": 78.0, "ask": 7.0, "waited": 1}, "a Master-at-Arms with service, a rise and a request round-trips through clean()")
	var wrong_o: Dictionary = Roster.clean({"name": "A B", "job": "officer", "trait": "thumper", "wage": 10}, ewages)
	check(wrong_o["trait"] == Roster.trait_of("A B", "officer") and wrong_o["wage"] == 65.0, "an engineer's trait on an officer and a wage below the basic are put right")
	check(Roster.job_name("officer") == "Master-at-Arms" and Roster.job_plural("officer") == "Masters-at-Arms" and Roster.job_name("cleaner") == "Cleaner" and Roster.job_plural("engineer") == "Engineers", "the job is called Master-at-Arms on paper, and the others keep their names")
	print("ROSTER: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
