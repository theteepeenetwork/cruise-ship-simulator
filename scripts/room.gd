extends RefCounted
# One placed room on the deck.

var type := ""
var rect := Rect2i()
var door := 0              # 0 bottom, 1 left, 2 top, 3 right
var gap := -1              # which square along that side: -1 is the middle one, as in every standard room
var kit: Array = []        # its furniture, [[piece, x, z, turned by], ...] (scripts/furniture.gd). Empty in a standard room: that is the recipe
var cap := 0               # how many it serves at a time
var worth := 0.0           # what it cost
var upkeep := 0.0          # a day
var pace := 1.0            # how much longer a visit takes than in a standard room: over 1 when the steward has more than the usual custom
var entry := Vector2i()    # walkable tile just outside the door
var out_dir := Vector2i()  # direction the queue grows in
var queue: Array = []      # passengers waiting, front first
var inside: Array = []     # passengers being served
var residents: Array = []  # cabins only
var spots: Array = []      # queue standing positions (pixels)
var served := 0
var income := 0.0
var max_queue := 0
var giveups := 0
var dead := false
var worker = null          # steward currently running the room
var claimed = null         # steward on the way to run it
var cleaner = null         # cleaner assigned to it
var dirt := 0.0
var engineer = null        # engineer assigned to it
var wear := 0.0            # 0 to 100: at 100 it is out of order (scripts/engineering.gd)
var wear_from := -1.0     # the wear it began the last cruise with, or -1 before its first: how fast it is going
var wanted := 0.0        # passengers turned away while it was closed
var needs_relief := false   # its steward is tired and wants swapping out
var blocked := 0.0       # seconds crew ignore this room after failing to reach it


func plan() -> Dictionary:
	# What place_room() needs to put the same room up again.
	return {} if kit.is_empty() else {"size": rect.size, "gap": gap, "kit": kit}
