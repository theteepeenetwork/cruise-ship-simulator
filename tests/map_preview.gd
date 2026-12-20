extends Control
# Stand-alone preview of the voyage planner with sample state.
# Run:   godot --path . res://tests/map_preview.tscn
# Shot:  godot --path . res://tests/map_preview.tscn -- --shot      (saves res://map_shot.png and quits)
#        add --locked to the user args to show a locked port's details instead.

const VoyageMap = preload("res://scripts/voyage_map.gd")
const Ports = preload("res://scripts/ports.gd")

var planner: Control
var money := 12000.0
var unlocked: Array = []


func _ready() -> void:
	unlocked = Ports.free_ports()
	planner = VoyageMap.new()
	add_child(planner)
	planner.unlock_requested.connect(_on_unlock)
	planner.itinerary_confirmed.connect(func(stops: Array) -> void: print("CONFIRMED ", stops))
	planner.cancelled.connect(func() -> void: print("CANCELLED"))
	planner.open(money, unlocked, 40, 75.0, ["flipflop_cay", "sangria_sands"])
	var args := OS.get_cmdline_user_args()
	if args.has("--locked"):
		planner.select_port("toga_major")
	if args.has("--shot"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://map_shot.png")
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()


# Stand-in for the game: grant the unlock if the money is there.
func _on_unlock(port_id: String, cost: float) -> void:
	if money >= cost and not unlocked.has(port_id):
		money -= cost
		unlocked.append(port_id)
	planner.set_unlocked(unlocked, money)
