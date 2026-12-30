extends RefCounted
# One passenger. All behaviour lives in game.gd; this is just the data.

var pos := Vector2()
var state := 0
var path: Array = []
var path_i := 0
var needs := {"food": 80.0, "loo": 85.0, "fun": 65.0, "rest": 90.0, "shop": 75.0}
var cooldown := {}
var happy := 70.0
var goal := ""
var need := ""
var room = null
var cabin = null
var timer := 0.0
var wait := 0.0
var repath_t := 0.0
var gripe_t := 0.0
var offset := Vector2()
var thought := ""
var thought_t := 0.0
var checked_in := false
var gate := 0              # which gangway they come and go by (scripts/gangways.gd)
var speed := 60.0
var shore_plan := {}       # what this passenger means to do ashore today, if anything
var shore_go_t := 0.0      # time of day they head for the gangway
var tour := {}             # {day, ashore, want, booked}: plans for the next port
var ashore_until := 0.0    # time of day they come back
var type := "regular"    # passenger type id, see passenger_types.gd
var T := {}              # cached type modifiers
var show := {}           # what was on stage when they took their theatre seat
var show_slot := -1

var climb := 0.0         # seconds spent on the current flight of stairs
var riding := false      # shut in a lift between decks
var lift_t := 0.0

var ill := false         # has the lurgy (scripts/sickbay.gd)
var ill_t := 0.0         # seconds spent ill so far
var ill_griped := false  # has already complained that there is nowhere to be cured
var immune := false      # had it this cruise: nobody catches it twice
var frail_t := 0.0       # seconds of getting over it still to go: cured, but off the bar and the shops

var tipsy := 0.0         # 0 to 130: what the Bar has done to them so far (scripts/order.gd)
var rowdy := false       # past the threshold, and singing
var rowdy_t := 0.0       # seconds spent rowdy so far
var rowdy_pulse := 0.0   # seconds until the next verse
var rowdy_by := {}       # the rowdy passengers this one has already complained about
var escort = null        # the Master-at-Arms coming for them, or walking them to bed
var hung_day := -1       # the day they woke with a headache: no spending until it is over

var queasy := false      # the sea is not agreeing with them today (scripts/weather.gd)

var spa_day := -1        # the day they last had a treatment at the Spa: one a day (scripts/luxury.gd)
var dine = null          # the Captain's Table they have been asked to this evening, until they have been or it is too late
var dined_day := -1      # the day they last dined there
