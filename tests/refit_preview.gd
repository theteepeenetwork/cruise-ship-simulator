extends Control
# Stand-alone preview of the dry dock panel with sample state.
# Run:   godot --path . res://tests/refit_preview.tscn             (saves res://refit_shot.png and quits)
#        -- --stay       keep the window open to click around instead
#        -- --fresh      nothing bought yet
#        -- --maxed      everything bought
#        -- --money=NN   funds (default 4200)
#        -- --out=NAME   save the screenshot as res://NAME.png instead

const Refit = preload("res://scripts/refit.gd")
const RefitPanel = preload("res://scripts/refit_panel.gd")

var panel: Control
var refit
var money := 4200.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "refit_shot"
	for a in args:
		if a.begins_with("--money="):
			money = float(a.substr(8))
		elif a.begins_with("--out="):
			out = a.substr(6)
	refit = Refit.new()
	if args.has("--maxed"):
		refit.max_all()
	elif not args.has("--fresh"):
		for id in ["lifeboats", "engines", "engines", "hold", "gangway", "quarters", "quarters"]:
			refit.buy(id)
	panel = RefitPanel.new()
	add_child(panel)
	panel.buy_requested.connect(_on_buy)
	panel.closed.connect(func() -> void:
		print("CLOSED  ", refit.summary())
		get_tree().quit())
	panel.open(refit, money)
	if not args.has("--stay"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://%s.png" % out)
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()


# Stand-in for the game: check the money, buy, pay, refresh the panel.
func _on_buy(id: String) -> void:
	if refit.can_buy(id, money):
		money -= refit.buy(id)
		print("BOUGHT %s, level %d, $%d left" % [id, refit.level(id), int(money)])
	panel.refresh(money)
