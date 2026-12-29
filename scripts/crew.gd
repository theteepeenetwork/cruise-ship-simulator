extends RefCounted
# One crew member. Shares the walking fields with passengers so the same
# path-following code moves both.

var role := "steward"      # steward, cleaner, engineer or officer (the Master-at-Arms)
var pos := Vector2()
var state := 0
var path: Array = []
var path_i := 0
var goal := ""             # work, clean, mend, collar, escort, rest, skulk
var room = null
var timer := 0.0
var repath_t := 0.0
var offset := Vector2()
var speed := 70.0
var energy := 100.0

var climb := 0.0
var riding := false
var lift_t := 0.0

var name := ""             # who they are
var quip := ""             # what the purser wrote on their papers
var face := ""             # portrait file in assets/portraits, or "" to use their sprite
var pace := 3              # 1 to 5 shoes: how fast they walk
var trait_id := ""         # a key of Roster.TRAITS, or "" for nothing to declare
var trips := 0             # cruises served
var wage := 0.0            # what they are paid a day
var ask := 0.0             # the rise they are waiting for, or 0
var waited := 0            # cruises they have waited for it
var put_off := false       # told "Not now" this cruise: nothing changes but what the office shows
# Worked out from the above by game.crew_tune():
var drain := 1.0
var rest_mult := 1.0
var clean_mult := 1.0
var fix_mult := 1.0
var march_mult := 1.0      # officers: walking pace with a passenger in tow
var notice_mult := 1.0     # officers: how long the singing goes on before they notice
var charge = null          # officers: the rowdy passenger they are after, or have by the elbow
var charm := 0.0
