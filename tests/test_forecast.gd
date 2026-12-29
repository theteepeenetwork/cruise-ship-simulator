extends SceneTree
# Headless test for the forecast helpers in scripts/events.gd: how many events to expect
# and what to set aside for them. Run:  godot --headless --path . -s tests/test_forecast.gd
# To mark the whole forecast against real cruises, run tests/forecast_check.sh.

const Events = preload("res://scripts/events.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Suites = preload("res://scripts/suites.gd")
const Room = preload("res://scripts/room.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func ctx(n: int, day_type: String) -> Dictionary:
	return {"day_type": day_type, "region": "tropics", "day": 1, "total_days": 3, "avg_dirt": 20.0, "avg_happy": 60.0,
		"pax": n, "reputation": 60.0, "money": 99999.0, "fired": [], "rooms": ["buffet", "theatre", "bar", "pool"]}


func room(type: String, wear: float):
	var r = Room.new()
	r.type = type
	r.wear = wear
	return r


func _init() -> void:
	var c3: float = Events.expected_count(3)
	var c7: float = Events.expected_count(7)
	check(c3 > 0.8 and c3 < 1.1, "a 3-day cruise expects about one event (%.2f)" % c3)
	check(c7 > c3 and c7 < Events.MAX_TARGET, "a 7-day cruise expects more, but under the cap (%.2f)" % c7)
	check(Events.expected_count(0) > 0.0, "a silly length does not break it")
	# A sure thing: storm, "Sail round it" costs its price and nothing else.
	var k: Dictionary = ctx(24, "sea")
	check(is_equal_approx(Events.expected_money("storm", 1, k), -Events.choice_cost("storm", 1, k)), "a plain paid choice costs exactly its price")
	check(is_equal_approx(Events.expected_money("storm", 0, k), 0.0), "a free choice with no money in it costs nothing")
	# A gamble sits between its two outcomes.
	var worst := 0.0
	var best := -1e9
	var seen_gamble := false
	for id in Events.ids():
		var e: Dictionary = Events.get_event(id)
		for i in e["choices"].size():
			if not Events.is_gamble(id, i):
				continue
			seen_gamble = true
			var lo: float = 1e9
			var hi: float = -1e9
			for roll in [0.0, 0.999]:
				var got := 0.0
				for fx in Events.resolve(id, i, k, roll)["effects"]:
					if fx["type"] == "money":
						got += float(fx["amount"])
				lo = minf(lo, got)
				hi = maxf(hi, got)
			var m: float = Events.expected_money(id, i, k)
			if m < lo - 0.01 or m > hi + 0.01:
				worst += 1.0
			best = maxf(best, m)
	check(seen_gamble and worst == 0.0, "every gamble's average lies between winning and losing")
	check(Events.expected_money("no_such_event", 0, k) == 0.0, "an unknown event costs nothing")
	var small: float = Events.typical_cost(ctx(13, "sea"))
	var big: float = Events.typical_cost(ctx(70, "sea"))
	check(small > 100.0 and big > small, "the allowance grows with the ship ($%.0f for 13, $%.0f for 70)" % [small, big])
	check(Events.typical_cost(ctx(0, "sea")) == 0.0, "no passengers, no events, no allowance")
	# The shipyard's bill: rooms already shaky or broken, and only when nobody aboard can mend them.
	var ship: Array = [room("bar", 74.0), room("pool", 75.0), room("toilet", 100.0), room("cabins", 100.0), room("buffet", 10.0)]
	check(Engineering.count_shaky(ship) == 2, "shaky or broken rooms are counted, and cabins never are")
	check(is_equal_approx(Engineering.yard_guess(ship, 0), 2.0 * Engineering.YARD_FEE), "no engineer: the forecast sets aside the yard's fee for each ($%d)" % int(Engineering.yard_guess(ship, 0)))
	check(Engineering.yard_guess(ship, 1) == 0.0, "an engineer aboard: nothing set aside for the yard")
	check(Engineering.yard_guess([room("bar", 74.0), room("pool", 40.0)], 0) == 0.0, "rooms that are only rattling are not guessed at")
	check(Engineering.yard_guess([], 0) == 0.0, "an empty ship owes the yard nothing")
	check(Engineering.lasting(room("pool", 80.0), 0) == 0.5 and Engineering.lasting(room("pool", 100.0), 0) == 0.0 and Engineering.lasting(room("pool", 74.0), 0) == 1.0, "no engineer: a shaky room is forecast to last half the cruise, a broken one none of it")
	check(Engineering.lasting(room("pool", 100.0), 1) == 1.0 and Engineering.lasting(room("cabins", 100.0), 0) == 1.0, "an engineer aboard, or a room that never wears: open all cruise")
	# The lurgy's refunds: only on a ship with no cleaner at all.
	var bare: float = Sickbay.refund_guess(40, 200.0, 3, 0, false)
	var with_bay: float = Sickbay.refund_guess(40, 200.0, 3, 0, true)
	check(is_equal_approx(bare, 40 * Sickbay.NO_MOP_SHARE * 0.75 * 200.0 * Sickbay.REFUND_SHARE), "no cleaners, no Sick Bay: three quarters of the ill go home green on a 3-day cruise ($%d)" % int(bare))
	check(with_bay > 0.0 and with_bay < bare * 0.1, "a Sick Bay leaves a small fraction of that ($%d)" % int(with_bay))
	check(Sickbay.refund_guess(40, 200.0, 3, 1, false) == 0.0 and Sickbay.refund_guess(0, 200.0, 3, 0, false) == 0.0, "one cleaner, or no passengers: nothing set aside")
	check(Sickbay.refund_guess(40, 200.0, 7, 0, false) < bare and Sickbay.refund_guess(40, 200.0, 1, 0, false) <= 40 * Sickbay.NO_MOP_SHARE * 200.0 * Sickbay.REFUND_SHARE + 0.01, "a longer cruise gives more of them time to get over it, and a day trip does not divide by zero")
	# Suites: what their guests add to the forecast over the same number of ordinary passengers.
	check(Suites.extra_income(0, 200.0, 3, 28.0) == 0.0, "no Suite guests: nothing added to the forecast")
	check(is_equal_approx(Suites.extra_income(4, 200.0, 3, 28.0), 4 * 200.0 * (Suites.fare_mult() - 1.0) + 4 * 3 * 28.0 * (Suites.spend_mult() - 1.0)), "four Suite guests add the premium on four fares and their extra spending ($%d)" % int(Suites.extra_income(4, 200.0, 3, 28.0)))
	check(is_equal_approx(Suites.fare(200.0), 200.0 * Suites.fare_mult()) and Suites.fare_mult() >= 2.0 and Suites.spend_mult() >= 2.0, "a Suite fare is %s times the ticket, and its guests spend double" % Suites.mult_text())
	check(Suites.booked(4, 20.0) == 0 and Suites.booked(4, Suites.SELLS_FROM) == 0 and Suites.booked(4, 80.0) == 4 and Suites.booked(4, 100.0) == 4 and Suites.booked(0, 100.0) == 0, "Suites sell nothing at one star and every bed at four")
	var climbing := true
	for rep in range(0, 100):
		if Suites.booked(8, float(rep + 1)) < Suites.booked(8, float(rep)):
			climbing = false
	check(climbing and Suites.booked(8, (Suites.SELLS_FROM + Suites.SELLS_OUT) * 0.5) == 4, "a better name never sells fewer Suite beds; half of them halfway up")
	print("FORECAST: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
