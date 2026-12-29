extends RefCounted
# Cruise Shipulator - the lurgy, and what the Sick Bay does about it.
#
# A passenger who uses a filthy room may come out of it ill. An ill passenger is
# green, glum, hard on the Toilets and no use to the bar. The Sick Bay cures them
# for a fee. Without one they take to their cabin and get over it by themselves in
# about a day and a half, and anyone still ill at the gangway wants money back.
# The game (game.gd) owns the passengers and the rooms; the numbers, the sums and
# the words live here.

# Chance of catching it from one visit to a filthy room, by room type.
const CATCH := {"toilet": 0.10, "buffet": 0.10}
const CATCH_OTHER := 0.04     # any other room that gets dirty
const DRAIN := 0.12           # mood lost each second while ill
const TOILET_MESS := 3.0      # an ill passenger leaves the Toilets this many times dirtier
const AVOID := ["fun", "shop", "tour"]   # needs nobody sees to while ill
const BODILY := ["food", "loo", "rest"]   # needs that will not wait, lurgy or no lurgy
const FEE := 35.0             # what the Sick Bay charges for a cure
const CURE_JOY := 4.0         # relief at being cured
const ALONE_DAYS := 1.5       # sea days to get over it with no help
const LIE_DOWN := 20.0        # seconds in the cabin at a stretch, feeling sorry for themselves
const RETRY := 6.0            # seconds before an ill passenger looks for the Sick Bay again
const REFUND_SHARE := 0.25    # of the fare, claimed by anyone still ill at the gangway
const OUTBREAK := 5           # this many ill at once is worth a second announcement
const COMPLAINT := "Caught something aboard"
const GRIPE_HIT := 6.0        # what having nowhere to be cured does to their mood
const THOUGHT := "I've got the lurgy"
const BETTER := "Feeling human again"

# The first case of a cruise goes out on the tannoy, with what can be done about it.
const LINES := [
	"A passenger has gone green, and not with envy.",
	"Somebody aboard has the lurgy. Passengers are asked not to share.",
	"We have our first case of the lurgy. The buffet denies everything.",
	"A passenger is unwell. It was probably something they touched, such as the ship.",
]
const CURE := {
	"none": "There is no Sick Bay aboard, so the cure is a lie down. Build one.",
	"shut": "The Sick Bay is shut: there is no steward free to be the nurse.",
	"open": "The nurse is in, and will see them now. For a fee.",
}
const SPREAD := {
	"none": "A Sick Bay would help. So would a mop.",
	"shut": "The Sick Bay is still waiting for a nurse.",
	"open": "The queue for the nurse is the liveliest place aboard.",
}


static func chance(type: String, dirt: float, filthy: float, dirty_types: Dictionary) -> float:
	# Clean rooms are safe, and so are rooms that never get dirty.
	if dirt < filthy or not dirty_types.has(type):
		return 0.0
	return float(CATCH.get(type, CATCH_OTHER))


static func catches(type: String, dirt: float, filthy: float, dirty_types: Dictionary, roll: float) -> bool:
	return roll < chance(type, dirt, filthy, dirty_types)


static func mess(type: String) -> float:
	return TOILET_MESS if type == "toilet" else 1.0


static func avoids(need: String) -> bool:
	return AVOID.has(need)


static func alone_time(day_len: float) -> float:
	return ALONE_DAYS * day_len


static func refund(fare: float) -> float:
	return fare * REFUND_SHARE


static func state(bays: int, open_bays: int) -> String:
	if bays == 0:
		return "none"
	return "open" if open_bays > 0 else "shut"


static func line(pick: int, how: String) -> String:
	return "%s %s" % [LINES[posmod(pick, LINES.size())], CURE[how]]


static func outbreak_line(ill: int, how: String) -> String:
	return "That is %d passengers down with the lurgy. It is now officially going round. %s" % [ill, SPREAD[how]]


static func report_line(ill: int, treated: int, alone: int, still: int, refunds: float) -> String:
	# One line for the cruise report, or "" when nobody was ill.
	if ill <= 0:
		return ""
	var t := "Taken ill: %d. Treated in the Sick Bay: %d." % [ill, treated]
	if alone > 0:
		t += " Got over it in bed: %d." % alone
	if still > 0:
		t += " Still green at the gangway: %d, refunded $%d." % [still, int(refunds)]
	return t


static func summary(ill: int, treated: int, alone: int, still: int, refunds: float, takings: float) -> String:
	return "SICK: %d taken ill, %d treated, %d got over it alone, %d still ill at the gangway (refunds $%d), Sick Bay took $%d" % [ill, treated, alone, still, int(refunds), int(takings)]


static func tip() -> String:
	return "Cures the lurgy at $%d a patient. Without one, the ill take to their cabins and sulk." % int(FEE)
