extends SceneTree
# Headless test for the parts of scripts/advice.gd (the Purser's Advice) that need no ship: the words of
# the line, "when funds allow", which of several wants is named, which room for the bored, the order the
# Purser looks in and the flags that switch him on. What he says on a real deck, and where a click on the
# line goes, is in the game's own self-test ("ADVICE TEST", --autotest --savetest).
# Run:  godot --headless --path . -s tests/test_advice.gd

const Advice = preload("res://scripts/advice.gd")
const Refit = preload("res://scripts/refit.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _init() -> void:
	# ---------------------------------------------------------------- the words
	check(Advice.commas(0) == "0" and Advice.commas(999) == "999" and Advice.commas(2500) == "2,500" and Advice.commas(18000) == "18,000" and Advice.commas(1234567) == "1,234,567", "prices have their commas")
	var boats: Dictionary = Advice.item("lifeboats", "Lifeboats", 2500.0, "28 beds and 24 lifeboat seats: there is custom for 28, and 4 are turned away.", "dock", ["refit", "lifeboats"])
	check(Advice.say(boats) == "Purser's advice: Lifeboats, $2,500. 28 beds and 24 lifeboat seats: there is custom for 28, and 4 are turned away.", "the line names the thing, its price and why")
	var hand: Dictionary = Advice.item("steward", "a steward", 60.0, "5 rooms want one and there are 4: the rest stay shut.", "crew:steward", ["hire", "steward"], true)
	check(Advice.say(hand) == "Purser's advice: a steward, $60 a day. 5 rooms want one and there are 4: the rest stay shut.", "wages are so much a day")
	check(Advice.say({}) == Advice.NOTHING and Advice.NOTHING.begins_with("Purser's advice: nothing wants buying"), "with nothing to buy he says so")
	check(Advice.door_word(boats) == "Dry Dock" and Advice.door_word(hand) == "Purser's Office" and Advice.door_word(Advice.item("wants", "a Buffet", 2500.0, "", "build:buffet", ["build", "buffet"])) == "Build"
		and Advice.door_word(Advice.item("x", "an upper deck", 6000.0, "", "view", ["deck"])) == "View" and Advice.door_word(Advice.item("folly", "a Gold Funnel", 1.0, "", "follies", ["folly", "funnel"])) == "Dry Dock" and Advice.door_word({}) == "", "each line knows which door it opens")

	# ---------------------------------------------------------------- when funds allow
	var dear: Dictionary = Advice.item("lifeboats", "Lifeboats", 6000.0, "Why.", "dock", ["refit", "lifeboats"])
	var cheap: Dictionary = Advice.item("wants", "Toilets", 600.0, "Why.", "build:toilet", ["build", "toilet"])
	var beds: Dictionary = Advice.item("cabins", "a Cabin Block", 1500.0, "Why.", "build:cabins", ["build", "cabins"])
	var got: Dictionary = Advice.choose([dear.duplicate(), cheap.duplicate(), beds.duplicate()], 7000.0)
	check(got["id"] == "lifeboats" and got["afford"] and not Advice.say(got).contains("when funds allow"), "the first on the list, when the till can pay for it")
	got = Advice.choose([dear.duplicate(), cheap.duplicate(), beds.duplicate()], 2000.0)
	check(got["id"] == "wants" and got["afford"], "a cheap need further down may be bought while the till saves up")
	got = Advice.choose([dear.duplicate(), beds.duplicate()], 2000.0)
	check(got["id"] == "lifeboats" and not got["afford"] and Advice.say(got) == "Purser's advice, when funds allow: Lifeboats, $6,000. Why.", "but more beds may not jump the queue: the line says \"when funds allow\"")
	got = Advice.choose([dear.duplicate(), cheap.duplicate()], 100.0)
	check(got["id"] == "lifeboats" and not got["afford"] and Advice.say(got).begins_with("Purser's advice, when funds allow: "), "and with nothing affordable it names the first, and says so plainly")
	var shop: Dictionary = Advice.item("trade", "a Gift Shop", 2000.0, "Why.", "build:shop", ["build", "shop"])
	got = Advice.choose([shop.duplicate(), beds.duplicate()], 1600.0)
	check(got["id"] == "cabins" and got["afford"], "a shop he cannot pay for does not keep the beds waiting")
	got = Advice.choose([shop.duplicate(), beds.duplicate()], 100.0)
	check(got["id"] == "cabins" and not got["afford"], "and it is the beds he saves up for")
	got = Advice.choose([shop.duplicate()], 100.0)
	check(got["id"] == "trade" and not got["afford"], "unless a shop is all there is to want")
	got = Advice.choose([shop.duplicate(), beds.duplicate()], 5000.0)
	check(got["id"] == "trade" and got["afford"], "with the money for it, the shop comes first as listed")
	check(Advice.choose([], 1e9).is_empty(), "nothing wanted, nothing named")
	for id in Advice.JUMPS:
		check(Advice.ORDER.has(id), "%s is on the list" % id)
	check(not Advice.JUMPS.has("cabins") and not Advice.JUMPS.has("lifeboats") and not Advice.JUMPS.has("folly") and not Advice.JUMPS.has("refit"), "beds, seats, follies and odds and ends wait their turn")

	# ---------------------------------------------------------------- the order
	var o: Array = Advice.ORDER
	check(o[0] == "stores" and Advice.JUMPS[0] == "stores", "bare shelves before anything else: nothing else is so cheap and so missed")
	check(o.find("steward") < o.find("lifeboats") and o.find("engineer") < o.find("lifeboats"), "crew a room is shut for want of come before anything from the yard")
	check(o.find("lifeboats") < o.find("port") and o.find("port") < o.find("wants") and o.find("wants") < o.find("cabins"), "seats, then the port, then what the ship is short of, then more beds")
	check(o.find("cabins") < o.find("rank") and o.find("rank") < o.find("star") and o.find("star") < o.find("folly") and o.find("folly") == o.size() - 2 and o[-1] == "command", "the luxuries after the beds, then a folly, and a new command last of all")
	var seen := {}
	for id in o:
		seen[id] = true
	check(seen.size() == o.size() and o.size() == 28, "twenty-eight rules, none twice")
	for up in Advice.YARD + Advice.REFIT_LAST:
		check(not Refit.new().get_upgrade(up).is_empty(), "the yard sells %s" % up)

	# ---------------------------------------------------------------- something for the bored
	var amuses := {"bar": 12.0, "pool": 20.0, "theatre": 40.0, "casino": 25.0}
	var costs := {"bar": 1800.0, "pool": 3000.0, "theatre": 5000.0, "casino": 6000.0}
	check(Advice.fun_room(4, amuses, costs) == "bar", "four bored: a Bar will do")
	check(Advice.fun_room(18, amuses, costs) == "pool", "eighteen: a Pool, the cheapest that covers them")
	check(Advice.fun_room(30, amuses, costs) == "theatre", "thirty: a Theatre")
	check(Advice.fun_room(90, amuses, costs) == "theatre", "ninety: nothing covers them, so the most amusement for the money")
	check(Advice.fun_room(4, amuses, costs, 4, 1) == "pool" and Advice.fun_room(4, amuses, costs, 3, 1) == "bar" and Advice.fun_room(4, amuses, costs, 2, 1, 0) == "pool" and Advice.fun_room(4, {"bar": 12.0}, costs, 9, 0) == "bar", "but not another Bar on a ship that is mostly Bars")
	check(o.find("trade") > o.find("wants") and o.find("trade") < o.find("cabins") and Advice.JUMPS.has("trade") and Advice.HEADS_A_SHOP == 40, "a shop for the trade, after what people queue for and before more beds")
	amuses.erase("theatre")
	check(Advice.fun_room(22, amuses, costs) == "casino" and Advice.fun_room(3, {}, {}) == "", "and never a room head office has not allowed")

	# ---------------------------------------------------------------- bargains
	check(is_equal_approx(Advice.pays_back(3000.0, 1500.0), 2.0) and Advice.pays_back(3000.0, 0.0) > 100.0 and Advice.pays_back(1500.0, 549.0) <= Advice.PAYS_IN and Advice.pays_back(3500.0, 549.0) > Advice.PAYS_IN, "a bargain is something that comes back in three cruises")

	# ---------------------------------------------------------------- the switch
	var a = Advice.new()
	a.setup(PackedStringArray(["--autotest", "--seed=7"]), true)
	check(not a.on and a.order == Advice.ORDER, "off under plain --autotest")
	a = Advice.new()
	a.setup(PackedStringArray(["--autotest", "--advice"]), true)
	check(a.on, "on with --advice")
	a = Advice.new()
	a.setup(PackedStringArray(["--autotest", "--career"]), true)
	check(a.on, "on for the --career captain")
	a = Advice.new()
	a.setup(PackedStringArray([]), false)
	check(a.on, "and on in real play")
	a = Advice.new()
	a.setup(PackedStringArray(["--autotest", "--advice=cabins,wants,nonsense"]), true)
	check(a.on and a.order[0] == "cabins" and a.order[1] == "wants" and a.order.size() == Advice.ORDER.size() and not a.order.has("nonsense"), "--advice=a,b puts those first and keeps the rest, for measuring")
	check(Advice.ORDER[0] == "stores", "and the list itself is not disturbed by it")

	print("ADVICE: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
