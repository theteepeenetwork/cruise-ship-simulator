extends SceneTree
# Headless test for scripts/career.gd (and a smoke test of scripts/career_panel.gd).
# Run:  godot --headless --path . -s tests/test_career.gd

const Career = preload("res://scripts/career.gd")
const CareerPanel = preload("res://scripts/career_panel.gd")

const ALL_ROOMS := ["checkin", "cabins", "buffet", "toilet", "bar", "theatre", "shop", "pool", "mess", "desk", "boutique", "casino"]

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.0001


# A full stats Dictionary for a new player's 20-bed ship; `extra` overrides keys.
func stats(extra: Dictionary = {}) -> Dictionary:
	var s := {
		"voyage": 0, "money": 2000.0, "profit": 0.0, "rating": -1.0, "reputation": 60.0,
		"pax": 0, "furious": 0, "queue_walkouts": 0, "days": 0, "ports_this_cruise": [],
		"unlocked_ports": 3, "beds": 20,
		"rooms": {"checkin": 1, "cabins": 5, "buffet": 1, "toilet": 1, "bar": 0, "theatre": 0, "shop": 0, "pool": 0, "mess": 0, "desk": 0, "boutique": 0, "casino": 0},
		"stewards": 2, "cleaners": 1, "refit_levels": 0, "refit_maxed": 0,
		"tours_sold": 0, "casino_income": 0.0, "shop_income": 0.0,
	}
	for k in extra:
		s[k] = extra[k]
	return s


# The stats at the end of a cruise.
func cruise(profit: float, rating: float, pax: int, extra: Dictionary = {}) -> Dictionary:
	var e := {"profit": profit, "rating": rating, "pax": pax, "days": 4, "ports_this_cruise": ["sangria_sands"]}
	for k in extra:
		e[k] = extra[k]
	return stats(e)


func ids_of(list: Array) -> Array:
	var out: Array = []
	for g in list:
		out.append(g["id"])
	return out


func view(c, id: String) -> Dictionary:
	for g in c.goals():
		if g["id"] == id:
			return g
	return {}


func _init() -> void:
	var c = Career.new()

	# ---------------------------------------------------------------- catalogue
	var shape_ok := true
	var seen := {}
	var per_tier := {"early": 0, "mid": 0, "late": 0, "admiral": 0, "captaincy": 0}
	var anchor_sum := 0
	var tier_money := {"early": [99999.0, 0.0], "mid": [99999.0, 0.0], "late": [99999.0, 0.0], "admiral": [99999.0, 0.0], "captaincy": [99999.0, 0.0]}
	for g in Career.GOALS:
		for f in ["id", "tier", "title", "desc", "anchors", "reward", "conds"]:
			if not g.has(f):
				shape_ok = false
		if seen.has(g["id"]) or not per_tier.has(g["tier"]):
			shape_ok = false
		seen[g["id"]] = true
		per_tier[g["tier"]] += 1
		anchor_sum += int(g["anchors"])
		if g["tier"] == "captaincy":      # the next ship's three: four anchors, and a first bonus that does not double what she starts with
			shape_ok = shape_ok and int(g["anchors"]) == 4 and float(g["reward"]) >= 2500.0 and float(g["reward"]) <= 25000.0 and str(g["title"]) != "" and str(g["desc"]).length() >= 20 and not (g["conds"] as Array).is_empty()
			continue
		var grand: bool = g["tier"] == "admiral"      # the Admiral's nine: four anchors each, and five figures
		if int(g["anchors"]) < (4 if grand else 1) or int(g["anchors"]) > (4 if grand else 3) or float(g["reward"]) < (10000.0 if grand else 500.0) or float(g["reward"]) > (15000.0 if grand else 8000.0):
			shape_ok = false
		if str(g["title"]) == "" or str(g["desc"]).length() < 20 or (g["conds"] as Array).is_empty():
			shape_ok = false
		var tm: Array = tier_money[g["tier"]]
		tm[0] = minf(tm[0], float(g["reward"]))
		tm[1] = maxf(tm[1], float(g["reward"]))
	check(shape_ok, "every goal has a unique id, a tier, title, desc, 1-3 anchors and $500-$8,000 (4 and $10,000-$15,000 for an Admiral's) and conditions")
	check(Career.GOALS.size() == 38 and c.goal_count() == 38, "38 goals in the catalogue")
	check(per_tier["early"] == 8 and per_tier["mid"] == 9 and per_tier["late"] == 9 and per_tier["admiral"] == 9 and per_tier["captaincy"] == 3, "8 early, 9 mid, 9 late, 9 for an Admiral and 3 for the next ship")
	check(tier_money["early"][1] < tier_money["mid"][0] and tier_money["mid"][1] < tier_money["late"][0] and tier_money["late"][1] < tier_money["admiral"][0], "rewards grow by tier: early < mid < late < admiral")
	check(anchor_sum == 100, "all the goals together are worth 100 anchors (%d)" % anchor_sum)
	check(Career.TIERS == ["early", "mid", "late", "admiral", "captaincy"] and str(Career.TIER_NAMES["admiral"]) == "Ruling the Waves" and str(Career.TIER_NAMES["captaincy"]) == "The Next Ship", "five tiers, the last of them The Next Ship")

	# ---------------------------------------------------------------- a fresh career
	check(c.rank() == 0 and c.rank_name() == "Pedalo Operator" and c.anchors() == 0, "starts as a Pedalo Operator with no anchors")
	check(c.next_rank_at() == 3 and near(c.total_rewards(), 0.0) and not c.took_rank_up(), "next rank at 3 anchors, nothing paid, no rank-up pending")
	check(c.goals().size() == 38 and c.done_count() == 0, "goals() lists all 38, none done")
	check(c.check(stats()).is_empty(), "check() on a brand new ship completes nothing")
	check(c.report_text([]) == "", "report_text of nothing is empty")

	# ---------------------------------------------------------------- rank thresholds
	var at: Array = []
	for i in c.rank_count():
		at.append(c.rank_at(i))
	check(at == [0, 3, 8, 16, 28, 42, 60] and c.rank_count() == 7, "seven ranks at 0, 3, 8, 16, 28, 42 and 60 anchors")
	check(c.rank_for(2) == 0 and c.rank_for(3) == 1 and c.rank_for(7) == 1 and c.rank_for(8) == 2 and c.rank_for(15) == 2 and c.rank_for(16) == 3, "rank_for: thresholds are inclusive")
	check(c.rank_for(27) == 3 and c.rank_for(28) == 4 and c.rank_for(41) == 4 and c.rank_for(42) == 5 and c.rank_for(50) == 5 and c.rank_for(59) == 5 and c.rank_for(60) == 6 and c.rank_for(76) == 6 and c.rank_for(88) == 6, "rank_for: top three ranks, where they were before the Gazette's goals")
	check(c.rank_name_at(5) == "Admiral of the Buffet" and c.rank_name_at(6) == "Neptune's Line Manager" and c.rank_name_at(99) == "Neptune's Line Manager" and c.rank_name_at(-1) == "Pedalo Operator", "rank names, clamped")

	# ---------------------------------------------------------------- progress strings
	check(view(c, "in_the_black")["progress"] == "$0 / $1,000", "progress before any cruise: $0 / $1,000")
	check(view(c, "nobody_stormed_off")["progress"] == "0 / 10", "compound goal before any cruise: 0 / 10")
	check(view(c, "mod_cons")["progress"] == "4 / 6" and view(c, "world_tour")["progress"] == "3 / 12", "live progress from the stats: 4 / 6 room kinds, 3 / 12 ports")

	# ---------------------------------------------------------------- a new player's first three cruises
	var got: Array = c.record_cruise(cruise(1750.0, 63.0, 15, {"voyage": 1, "furious": 1, "queue_walkouts": 2}))
	check(ids_of(got) == ["maiden", "in_the_black", "mustnt_grumble"], "cruise 1 ($1,750, rated 63, 15 aboard, 1 furious): %s" % str(ids_of(got)))
	check(c.anchors() == 3 and c.rank() == 1 and c.rank_name() == "Deckchair Attendant", "three anchors make a Deckchair Attendant")
	var rep: String = c.report_text(got)
	check(rep.contains("GOAL: Maiden Voyage (+$500, 1 anchor)") and rep.contains("PROMOTED: you are now Deckchair Attendant") and rep.contains("Anchors: 3 of 8 for Ferry Botherer"), "report_text lists the goals, the promotion and the anchor count")
	check(c.took_rank_up() and not c.took_rank_up(), "took_rank_up() is true once, then clears")
	check(view(c, "nobody_stormed_off")["progress"] == "10 / 10, 1 furious", "compound progress shows the last cruise: %s" % view(c, "nobody_stormed_off")["progress"])
	check(view(c, "two_score")["progress"] == "15 / 40" and view(c, "tidy_sum")["progress"] == "$1,750 / $5,000", "totals and best-so-far progress: 15 / 40, $1,750 / $5,000")
	check(view(c, "maiden")["progress"] == "Done" and view(c, "maiden")["done"] == true, "a finished goal reads Done")

	got = c.record_cruise(cruise(1820.0, 66.0, 16, {"voyage": 2}))
	check(ids_of(got) == ["nobody_stormed_off", "not_a_fluke"], "cruise 2 (profit again, nobody furious): %s" % str(ids_of(got)))
	check(not c.took_rank_up() and c.anchors() == 5, "5 anchors, no promotion this time")
	check(not c.report_text(got).contains("PROMOTED"), "no promotion line without a promotion")
	got = c.check(stats({"refit_levels": 1, "voyage": 2}))
	check(ids_of(got) == ["first_refit"], "check() after buying an upgrade in port: %s" % str(ids_of(got)))
	check(float(got[0]["reward"]) == 800.0 and int(got[0]["anchors"]) == 1, "the returned goal carries its reward and anchors")
	got = c.record_cruise(cruise(1900.0, 61.0, 17, {"voyage": 3, "refit_levels": 1, "furious": 2}))
	check(ids_of(got) == ["two_score", "hat_trick"], "cruise 3 (48 carried in all, third profit): %s" % str(ids_of(got)))
	var early_done := 0
	for g in c.goals():
		if g["tier"] == "early" and g["done"]:
			early_done += 1
	check(early_done >= 2 and early_done == 7, "a new player has %d early goals after three cruises" % early_done)
	check(c.anchors() == 9 and c.rank() == 2 and c.took_rank_up(), "9 anchors: Ferry Botherer, and the rank-up flag is set")
	check(near(c.total_rewards(), 500.0 + 500.0 + 600.0 + 750.0 + 1000.0 + 800.0 + 750.0 + 2000.0), "total_rewards() adds up the bonuses ($%d)" % int(c.total_rewards()))

	# ---------------------------------------------------------------- once only
	got = c.record_cruise(cruise(1900.0, 70.0, 18, {"voyage": 4, "refit_levels": 1}))
	check(got.is_empty() and c.anchors() == 9, "the same feats again complete nothing new")
	check(c.check(stats({"refit_levels": 1})).is_empty(), "check() does not hand out a goal twice")
	check(c.check(cruise(9000.0, 95.0, 60)).is_empty(), "check() never judges cruise-result goals, even if handed cruise numbers")

	# ---------------------------------------------------------------- streaks
	var s = Career.new()
	s.record_cruise(cruise(500.0, 80.0, 12))
	check(s.s_profit == 1 and s.s_golden == 1 and not s.is_done("not_a_fluke"), "streaks: one profitable cruise is not a streak")
	s.record_cruise(cruise(-200.0, 80.0, 12))
	check(s.s_profit == 0 and s.s_golden == 0, "streaks: a loss resets both")
	s.record_cruise(cruise(500.0, 80.0, 12))
	got = s.record_cruise(cruise(0.0, 80.0, 12))
	check(s.s_profit == 0 and not s.is_done("not_a_fluke"), "streaks: breaking even is not a profit")
	s.record_cruise(cruise(300.0, 74.0, 12))
	check(s.s_profit == 1 and s.s_golden == 0, "streaks: a profit rated 74 counts for profit but not for the golden run")
	got = s.record_cruise(cruise(300.0, 75.0, 12))
	check(ids_of(got).has("not_a_fluke") and not s.is_done("hat_trick") and s.s_golden == 1, "streaks: two in a row is Not a Fluke")
	got = s.record_cruise(cruise(300.0, 90.0, 12))
	check(ids_of(got).has("hat_trick"), "streaks: three in a row is a Hat Trick")
	check(view(s, "golden_run")["progress"] == "2 / 5", "streak progress: golden run %s" % view(s, "golden_run")["progress"])
	for i in 2:
		s.record_cruise(cruise(300.0, 76.0, 12))
	check(not s.is_done("golden_run"), "golden run: four is not five")
	got = s.record_cruise(cruise(300.0, 76.0, 12))
	check(ids_of(got) == ["golden_run"] and int(got[0]["anchors"]) == 3, "golden run: five profitable cruises rated 75+ in a row")

	# ---------------------------------------------------------------- the other kinds of goal
	var k = Career.new()
	got = k.record_cruise(cruise(100.0, 50.0, 45, {"queue_walkouts": 1, "furious": 4}))
	check(not k.is_done("orderly_queue") and not k.is_done("nobody_stormed_off"), "people-flow goals fail on one walk-out / any furious")
	check(view(k, "orderly_queue")["progress"] == "40 / 40, 1 walked off", "queue progress: %s" % view(k, "orderly_queue")["progress"])
	got = k.record_cruise(cruise(100.0, 50.0, 39, {"queue_walkouts": 0}))
	check(not k.is_done("orderly_queue"), "an orderly queue needs 40 passengers, 39 will not do")
	got = k.record_cruise(cruise(100.0, 50.0, 40, {"queue_walkouts": 0, "tours_sold": 25, "casino_income": 2000.0}))
	check(ids_of(got).has("orderly_queue") and ids_of(got).has("coach_party") and ids_of(got).has("house_wins"), "40 aboard with no walk-outs, 15 tours and $500 at the tables: %s" % str(ids_of(got)))
	check(not k.is_done("full_house"), "45 is the best load so far: no Full House")
	got = k.record_cruise(cruise(5000.0, 60.0, 50, {"ports_this_cruise": ["port_sunburn", "flipflop_cay", "sangria_sands", "flipflop_cay"]}))
	check(ids_of(got).has("full_house") and ids_of(got).has("tidy_sum"), "50 aboard and $5,000: Full House and A Tidy Sum")
	check(k.ports_seen.size() == 2 and view(k, "passport_stamps")["progress"] == "2 / 6", "ports: home and repeats are not counted (%s)" % view(k, "passport_stamps")["progress"])
	got = k.record_cruise(cruise(10.0, 60.0, 10, {"ports_this_cruise": ["lilo_lagoon", "scaffoldia", "crumblios", "toga_major"]}))
	check(ids_of(got).has("passport_stamps"), "six different ports over the career: Passport Stamps")
	got = k.check(stats({"refit_levels": 6, "refit_maxed": 5, "unlocked_ports": 11}))
	check(ids_of(got) == ["first_refit", "grease_monkey"], "six upgrade levels: %s" % str(ids_of(got)))
	got = k.check(stats({"refit_levels": 14, "refit_maxed": 6, "unlocked_ports": 12}))
	check(ids_of(got) == ["gold_taps", "world_tour"], "six maxed upgrades and all twelve ports: %s" % str(ids_of(got)))
	var every := {}
	for t in ALL_ROOMS:
		every[t] = 1
	got = k.check(stats({"rooms": every, "beds": 96}))
	check(ids_of(got) == ["mod_cons"], "every room but only 96 beds: All Mod Cons, not yet a Floating Resort")
	got = k.check(stats({"rooms": every, "beds": 100}))
	check(ids_of(got) == ["floating_resort"], "every room and 100 beds: Floating Resort")
	got = k.record_cruise(cruise(25000.0, 90.0, 99, {"furious": 0, "queue_walkouts": 0}))
	check(ids_of(got).has("swimming_in_it") and not k.is_done("five_stars") and not k.is_done("serene") and not k.is_done("small_town"), "late goals need a 100-passenger ship: 99 aboard is not enough")
	got = k.record_cruise(cruise(100.0, 90.0, 100, {"furious": 0, "queue_walkouts": 1}))
	check(ids_of(got) == ["five_stars", "small_town"] and not k.is_done("serene"), "100 aboard rated 90: %s (one walk-out spoils Serene)" % str(ids_of(got)))
	got = k.record_cruise(cruise(100.0, 50.0, 110, {"furious": 0, "queue_walkouts": 0}))
	check(ids_of(got) == ["serene"], "110 aboard, nobody furious, nobody lost to a queue: Suspiciously Serene")

	# ---------------------------------------------------------------- Suite guests sent home happy
	var sw = Career.new()
	got = sw.record_cruise(cruise(100.0, 80.0, 40, {"suite_happy": 4}))
	check(not ids_of(got).has("carriage_trade") and sw.t_swells == 4 and view(sw, "carriage_trade")["progress"] == "4 / 10", "four happy Suite guests: not yet The Carriage Trade (%s)" % view(sw, "carriage_trade")["progress"])
	got = sw.record_cruise(cruise(100.0, 80.0, 40))
	check(not ids_of(got).has("carriage_trade") and sw.t_swells == 4, "a cruise with no Suite adds none")
	got = sw.record_cruise(cruise(100.0, 80.0, 40, {"suite_happy": 6}))
	check(ids_of(got).has("carriage_trade") and sw.t_swells == 10, "six more over a later cruise makes ten: The Carriage Trade")
	var sw2 = Career.new()
	sw2.load_state(JSON.parse_string(JSON.stringify(sw.save_state())))
	check(sw2.t_swells == 10 and typeof(sw2.t_swells) == TYPE_INT and sw2.is_done("carriage_trade"), "the count of them survives a save")
	var before_suites: Dictionary = sw.save_state()
	before_suites.erase("t_swells")
	before_suites["done"] = ["maiden", "in_the_black"]
	sw2.load_state(before_suites)
	check(sw2.t_swells == 0 and sw2.done.size() == 2 and not sw2.is_done("carriage_trade") and view(sw2, "carriage_trade")["progress"] == "0 / 10", "a save from before Suites loads with none counted and its goals intact")

	# ---------------------------------------------------------------- next_goals
	var fresh = Career.new()
	var hint: Array = fresh.next_goals(stats(), 3)
	check(hint.size() == 3 and hint[0]["id"] == "mod_cons" and hint[0]["tier"] == "early", "next_goals: a new player is pointed at the nearest early goal (%s)" % str(ids_of(hint)))
	var all_early := true
	for g in hint:
		if g["tier"] != "early" or g["done"]:
			all_early = false
	check(all_early, "next_goals: all three hints are unfinished early goals")
	check(fresh.next_goals(stats(), 0).is_empty() and fresh.next_goals(stats(), 99).size() == 38, "next_goals: n is respected")
	check(not ids_of(c.next_goals(stats(), 99)).has("maiden"), "next_goals never offers a finished goal")

	# ---------------------------------------------------------------- everything, and the top rank
	var top = Career.new()
	for g in Career.GOALS:
		top.done[g["id"]] = true
	# ---------------------------------------------------------------- the Admiral's six, and the seventh rank
	var adm = Career.new()
	for g in Career.GOALS:
		if g["tier"] != "admiral" and g["tier"] != "captaincy":
			adm.done[g["id"]] = true
	check(adm.anchors() == 52 and adm.rank() == 5 and adm.rank_name() == "Admiral of the Buffet" and adm.next_rank_at() == 60, "everything a ship of 100 can do: 52 anchors, Admiral of the Buffet, and 8 short of the rank above")
	var big := {"beds": 200, "rooms": {"checkin": 2, "cabins": 50, "buffet": 8, "toilet": 14, "bar": 5, "theatre": 2, "shop": 3, "pool": 3, "mess": 1, "desk": 3, "boutique": 2, "casino": 2}}
	var got2: Array = adm.record_cruise(cruise(30000.0, 74.0, 200, big))
	check(got2.is_empty(), "200 aboard at 74%: not Two Hundred Souls")
	got2 = adm.record_cruise(cruise(30000.0, 75.0, 199, big))
	check(got2.is_empty() and view(adm, "full_muster")["progress"] == "200 / 200", "199 aboard at 75%: not that either")
	got2 = adm.record_cruise(cruise(49999.0, 75.0, 200, big.merged({"tours_sold": 99, "spa_visits": 120, "covers": 75})))
	check(ids_of(got2) == ["full_muster"] and adm.rank() == 5 and view(adm, "fifty_grand")["progress"] == "$49,999 / $50,000" and view(adm, "coach_convoy")["progress"] == "99 / 100", "200 aboard at 75%%: Two Hundred Souls, and a dollar and a ticket short of two more (%s)" % str(ids_of(got2)))
	check(adm.t_spa == 120 and adm.t_covers == 75 and view(adm, "cucumber_shortage")["progress"] == "120 / 300" and view(adm, "top_table")["progress"] == "75 / 150", "treatments and dinners add up over the career: 120 / 300 and 75 / 150")
	got2 = adm.record_cruise(cruise(50000.0, 70.0, 200, big.merged({"tours_sold": 100, "spa_visits": 120, "covers": 75})))
	check(ids_of(got2) == ["fifty_grand", "coach_convoy", "top_table"] and adm.t_covers == 150, "$50,000, 100 tickets and the hundred-and-fiftieth dinner: three more (%s)" % str(ids_of(got2)))
	check(adm.took_rank_up() and adm.rank() == 6 and adm.rank_name() == "Neptune's Line Manager" and adm.anchors() == 68 and adm.next_rank_at() == -1, "which makes a Neptune's Line Manager, with nobody above")
	got2 = adm.record_cruise(cruise(100.0, 50.0, 30, {"spa_visits": 60}))
	check(ids_of(got2) == ["cucumber_shortage"] and adm.t_spa == 300, "a small cruise brings the three-hundredth treatment: Cucumber Shortage")
	check(adm.check(stats({"charters_won": 2})).is_empty() and view(adm, "by_appointment")["progress"] == "2 / 3", "two charters kept is not three")
	got2 = adm.check(stats({"charters_won": 3}))
	check(ids_of(got2) == ["by_appointment"] and adm.done_count() == 32 and adm.anchors() == 76, "the third is By Appointment, in port or at sea: 32 done, 76 anchors")
	# ---- the Gazette's three: stars and follies are read off the ship, in port or at sea
	check(adm.check(stats({"stars": 3, "follies": 4})).is_empty() and view(adm, "four_star")["progress"] == "3 / 4" and view(adm, "because_we_could")["progress"] == "4 / 5", "three stars and four follies: nothing yet (3 / 4 and 4 / 5)")
	got2 = adm.check(stats({"stars": 4, "follies": 4}))
	check(ids_of(got2) == ["four_star"] and adm.anchors() == 80, "the fourth star is Four Stars: 4 anchors (%s)" % str(ids_of(got2)))
	got2 = adm.check(stats({"stars": 5, "follies": 5}))
	check(ids_of(got2) == ["five_star", "because_we_could"] and adm.done_count() == 35 and adm.anchors() == 88 and adm.rank() == 6, "the fifth star and the fifth folly: Five Stars and Because We Could, 35 done, 88 anchors")
	# ---- the next ship's three: what the Hall of Ships says (scripts/hall.gd)
	var cmd = Career.new()
	cmd.load_state(JSON.parse_string(JSON.stringify(adm.save_state())))
	check(cmd.check(stats({"stars": 5, "follies": 5, "ships_retired": 0, "here": 40, "hulls_sailed": 0, "odd_stars": 0})).is_empty() and cmd.check(stats({"ships_retired": 1, "here": 0, "hulls_sailed": 1, "odd_stars": 1})).is_empty(), "five stars on the first ship, or a new one not yet sailed: none of the next ship's three")
	check(ids_of(cmd.check(stats({"ships_retired": 1, "here": 1, "hulls_sailed": 1, "odd_stars": 4}))) == ["second_command"] and view(cmd, "three_hulls")["progress"] == "1 / 3", "the first cruise of the second ship is Second Command, and one hull of three")
	check(ids_of(cmd.check(stats({"ships_retired": 3, "here": 0, "hulls_sailed": 3, "odd_stars": 5}))) == ["three_hulls", "odd_five"] and cmd.anchors() == 100 and cmd.done_count() == 38, "all three hulls and the fifth star on one of them: 38 done, 100 anchors")
	var no_gazette = Career.new()
	check(no_gazette.check(stats()).is_empty() and view(no_gazette, "four_star")["progress"] == "0 / 4", "a ship the Gazette has never seen has none of the three")
	for id in ["four_star", "five_star", "because_we_could"]:
		adm.done.erase(id)
	var adm2 = Career.new()
	adm2.load_state(JSON.parse_string(JSON.stringify(adm.save_state())))
	check(adm2.t_spa == 300 and adm2.t_covers == 150 and typeof(adm2.t_spa) == TYPE_INT and adm2.done_count() == 32 and adm2.rank() == 6, "the treatments, the dinners and the rank survive a save")
	var before_lux: Dictionary = JSON.parse_string(JSON.stringify(adm.save_state()))
	before_lux.erase("t_spa")
	before_lux.erase("t_covers")
	for id in ["full_muster", "fifty_grand", "by_appointment", "coach_convoy", "top_table", "cucumber_shortage"]:
		(before_lux["done"] as Array).erase(id)
	adm2 = Career.new()
	adm2.load_state(before_lux)
	check(adm2.t_spa == 0 and adm2.t_covers == 0 and adm2.done_count() == 26 and adm2.rank() == 5 and adm2.rank_name() == "Admiral of the Buffet" and adm2.next_rank_at() == 60 and view(adm2, "top_table")["progress"] == "0 / 150",
		"a finished career saved before the Admiral's goals loads as an Admiral of the Buffet with six goals to go")

	check(top.anchors() == 100 and top.rank() == 6 and top.rank_name() == "Neptune's Line Manager" and top.next_rank_at() == -1, "all goals: 100 anchors, Neptune's Line Manager, next_rank_at -1")
	check(near(top.total_rewards(), 5600.0 + 19500.0 + 55000.0 + 67000.0 + 37000.0 + 47500.0), "all the bonuses together come to $%d" % int(top.total_rewards()))
	check(top.next_goals(stats(), 3).is_empty() and top.record_cruise(cruise(1.0, 1.0, 1)).is_empty(), "nothing left to earn at the top")
	check(top.report_text([Career.GOALS[0]]).contains("no rank above Neptune's Line Manager"), "report_text at the top of the ladder")

	# ---------------------------------------------------------------- save / load through JSON
	var saved: Dictionary = k.save_state()
	var parsed = JSON.parse_string(JSON.stringify(saved))
	var l = Career.new()
	l.load_state(parsed)
	check(parsed is Dictionary and l.done.size() == k.done.size() and l.anchors() == k.anchors() and l.rank() == k.rank(), "JSON round trip keeps the goals, anchors and rank")
	check(l.cruises == k.cruises and l.t_pax == k.t_pax and l.s_profit == k.s_profit and l.s_golden == k.s_golden and near(l.t_profit, k.t_profit), "JSON round trip keeps the totals and streaks")
	check(typeof(l.cruises) == TYPE_INT and typeof(l.t_pax) == TYPE_INT and l.ports_seen.size() == k.ports_seen.size(), "ints come back as ints; ports visited survive")
	var same := true
	var st := stats({"refit_levels": 14})
	var va: Array = k.goals_view(st)
	var vb: Array = l.goals_view(st)
	for i in va.size():
		if va[i]["progress"] != vb[i]["progress"] or va[i]["done"] != vb[i]["done"]:
			same = false
	check(same, "the reloaded career shows the same progress for every goal")
	check(near(l.total_rewards(), k.total_rewards()) and not l.took_rank_up(), "rewards total survives; loading is not a promotion")
	check(l.check(stats({"refit_levels": 14, "refit_maxed": 6, "unlocked_ports": 12, "rooms": every, "beds": 100})).is_empty(), "a reloaded career does not pay out again")
	var c2 = Career.new()
	c2.load_state(JSON.parse_string(JSON.stringify(c.save_state())))
	got = c2.record_cruise(cruise(1900.0, 70.0, 18))
	check(c2.s_profit == c.s_profit + 1 and got.is_empty(), "a streak carries on across a save and load")
	var odd = Career.new()
	odd.load_state({"done": ["maiden", "walk_the_plank", 7], "cruises": 2.0, "mystery": [1, 2], "best": {"pax": 12.0, "nonsense": 4.0, "profit": "lots"}, "ports": "none"})
	check(odd.done.size() == 1 and odd.cruises == 2 and odd.anchors() == 1 and odd.t_pax == 0 and odd.best.size() == 1, "load_state shrugs off unknown ids, unknown keys, wrong types and missing keys")
	odd.load_state({})
	check(odd.done.is_empty() and odd.cruises == 0 and odd.rank() == 0, "load_state({}) is a fresh career")

	# ---------------------------------------------------------------- two instances
	var other = Career.new()
	check(other.anchors() == 0 and other.cruises == 0 and other.best.is_empty(), "a second Career starts clean (no shared state)")

	# ---------------------------------------------------------------- panel smoke test
	var p = CareerPanel.new()
	root.add_child(p)
	p.open(c, stats({"refit_levels": 1}))
	check(p.visible and p.rows.size() == 38 and p.ladder.size() == 7 and p.heads.size() == 5, "panel: opens with 38 goal rows, 7 ranks and 5 tier headings")
	var on_show := func() -> Array:
		var out: Array = []
		for h in p.heads:
			if (h as Label).visible:
				out.append((h as Label).text)
		return out
	var rows_on_show := func() -> int:
		var shown := 0
		for id in p.rows:
			if (p.rows[id]["panel"] as Panel).visible:
				shown += 1
		return shown
	check(p.page == 0 and on_show.call() == ["Finding Your Sea Legs", "Going Concern", "Floating Empire"] and rows_on_show.call() == 26 and p.btn_page.visible and p.btn_page.text.begins_with("Later goals"),
		"panel: a new career opens on the first three tiers, with a button for the rest")
	check(p.lbl_title.text == "Career: Ferry Botherer" and p.lbl_anchors.text.contains("9 anchors") and p.lbl_anchors.text.contains("7 more for Captain of Some Repute"), "panel: title and anchor line (%s)" % p.lbl_anchors.text)
	check(near(p.bar_fill.size.x, (p.BAR.size.x - 4.0) * (1.0 / 8.0)), "panel: the bar is one eighth of the way from rank 2 to rank 3")
	check(p.rows["maiden"]["progress"].text == "Done" and p.rows["maiden"]["reward"].text == "Paid $500" and p.rows["tidy_sum"]["progress"].text == "$1,900 / $5,000", "panel: done and open rows read correctly")
	var font: Font = ThemeDB.fallback_font
	var fits := true
	var clipped := ""
	var boxes: Array = []
	for id in p.rows:
		var row: Panel = p.rows[id]["panel"]
		if not row.visible:
			continue
		if row.position.y + row.size.y > 686.0 or row.position.x + row.size.x > 1280.0 or row.position.y < p.HEAD_Y + 20.0:
			fits = false
		boxes.append(Rect2(row.position, row.size))
		for part in ["title", "reward", "progress"]:
			var lbl: Label = p.rows[id][part]
			var w: float = font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.get_theme_font_size("font_size")).x
			if w > lbl.size.x:
				clipped += " %s.%s" % [id, part]
		var desc: Label = p.rows[id]["desc"]
		if desc.get_line_count() > 2:
			clipped += " %s.desc" % id
	var overlap := false
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if (boxes[i] as Rect2).intersects(boxes[j]):
				overlap = true
	check(fits and not overlap, "panel: every row sits between the headings and the footer, inside the window, none overlapping")
	for lbl in [p.lbl_title, p.lbl_sub, p.lbl_anchors, p.lbl_summary, p.lbl_hint]:
		var w2: float = font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.get_theme_font_size("font_size")).x
		if w2 > lbl.size.x:
			clipped += " " + lbl.text.substr(0, 16)
	for cell in p.ladder:
		var nl: Label = cell["name"]
		if font.get_string_size(nl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, nl.get_theme_font_size("font_size")).x > nl.size.x:
			clipped += " rank:" + nl.text
	check(clipped == "", "panel: no text is wider than its label, no description runs past two lines%s" % (("  [" + clipped + " ]") if clipped != "" else ""))
	# The other pages: one tier further along each time, the next ship's at the end.
	p.btn_page.pressed.emit()
	check(p.page == 1 and on_show.call() == ["Going Concern", "Floating Empire", "Ruling the Waves"] and rows_on_show.call() == 27 and p.btn_page.text.contains("Later goals"), "panel: the button turns to the Admiral's page (%s)" % str(on_show.call()))
	p.btn_page.pressed.emit()
	check(p.page == 2 and on_show.call() == ["Floating Empire", "Ruling the Waves", "The Next Ship"] and rows_on_show.call() == 21 and p.btn_page.text.contains("Earlier goals"), "panel: and then to the last three tiers (%s)" % str(on_show.call()))
	var fits2 := true
	var clipped2 := ""
	var boxes2: Array = []
	for id in p.rows:
		var row2: Panel = p.rows[id]["panel"]
		if not row2.visible:
			continue
		if row2.position.y + row2.size.y > 686.0 or row2.position.x + row2.size.x > 1280.0 or row2.position.y < p.HEAD_Y + 20.0:
			fits2 = false
		for seen_box in boxes2:
			if (seen_box as Rect2).intersects(Rect2(row2.position, row2.size)):
				fits2 = false
		boxes2.append(Rect2(row2.position, row2.size))
		for part in ["title", "reward", "progress"]:
			var lbl2: Label = p.rows[id][part]
			if font.get_string_size(lbl2.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl2.get_theme_font_size("font_size")).x > lbl2.size.x:
				clipped2 += " %s.%s" % [id, part]
		if (p.rows[id]["desc"] as Label).get_line_count() > 2:
			clipped2 += " %s.desc" % id
	for h in p.heads:
		var hl: Label = h
		if hl.visible and (Rect2(hl.position, Vector2(font.get_string_size(hl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 20)).intersects(Rect2(p.btn_page.position, p.btn_page.size)) or font.get_string_size(hl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > hl.size.x):
			clipped2 += " heading:" + hl.text
	check(fits2 and clipped2 == "", "panel: the later page fits too, nothing clipped, and no heading runs under the button%s" % (("  [" + clipped2 + " ]") if clipped2 != "" else ""))
	p.btn_page.pressed.emit()
	check(p.page == 0 and rows_on_show.call() == 26, "panel: and back again")
	p.open(adm2, stats())
	check(p.page == 2 and on_show.call().has("Ruling the Waves"), "panel: a career with the first two tiers done opens on the last page")
	var half = Career.new()
	for g in Career.GOALS:
		if g["tier"] == "early":
			half.done[g["id"]] = true
	p.open(half, stats())
	check(p.page == 1 and on_show.call()[0] == "Going Concern", "panel: with only the first done, on the middle one")
	p.open(top, stats())
	check(p.lbl_title.text == "Career: Neptune's Line Manager" and near(p.bar_fill.size.x, p.BAR.size.x - 4.0) and p.lbl_summary.text.begins_with("38 of 38"), "panel: a finished career fills the bar")
	var closed_seen: Array = []
	p.closed.connect(func() -> void: closed_seen.append(true))
	p.btn_done.pressed.emit()
	check(closed_seen.size() == 1 and not p.visible, "panel: Done hides the panel and emits closed")
	p.free()

	print("")
	print("CAREER: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
