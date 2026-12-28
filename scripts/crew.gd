extends RefCounted
# One crew member. Shares the walking fields with passengers so the same
# path-following code moves both.

var role := "steward"      # steward or cleaner
var pos := Vector2()
var state := 0
var path: Array = []
var path_i := 0
var goal := ""             # work, clean, rest, skulk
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
