# Cruise Shipulator

A cheeky cruise ship management sim in the spirit of Theme Hospital and RollerCoaster Tycoon, built in Godot 4. All of its art and sound is made by the game's own code, so there are no asset files (see CREDITS.md).

Build the decks, hire the crew, plan the route, stock the hold, book the acts, set the prices and keep the queues moving.

## Playing

You need the free [Godot 4](https://godotengine.org/download) editor (made with 4.8).

- **Windows:** double-click `play.bat` (expects Godot installed with `winget install GodotEngine.GodotEngine`), or open `project.godot` in Godot and press Play.
- **Mac:** put Godot.app in Applications and double-click `play.command`, or open `project.godot` in Godot and press Play. The Mac launcher is untested.

## Your first voyage

A new game starts with a short tour that points at each thing to click, from the first Check-in desk to reading the first cruise report. It can be skipped, does not appear when you load a save, and can be replayed from Menu. Volume and mute are in Menu too, and are remembered.

## What is in it

- Ship building on a tile grid: rooms, walls and corridors, with congestion-aware passenger pathfinding and a jam map
- A second deck joined by stairs (cheap, single file, tiring) and lifts (dear, one car carrying eight); Tab swaps decks
- A dinner gong every sea day that sends the peckish to the buffet all at once
- Click any passenger to see their mood, needs and where they are going
- Crew: stewards who run the rooms, cleaners, engineers and a Master-at-Arms, all of whom need breaks. Stewards and engineers are paid $60 a day, a Master-at-Arms $55 and cleaners $45
- Wear and tear: rooms that serve passengers wear out with use and end up OUT OF ORDER. An engineer services them before they break and mends them when they do, and the job takes longer the more worn and the bigger the room is, so one engineer keeps up with about sixty beds and a big ship wants two. With none aboard, rooms stay broken until the shipyard mends them back home, at $200 a room. At sea you can call the shipyard out to one broken room for $350, cash: with no engineer aboard the tannoy says so at the first breakdown of a cruise, and again whenever the last Toilets, the last Buffet or the last thing to do aboard goes. Before that, the first press of Board warns about any room on its last legs, or wearing fast enough to break before home. An engineer aboard also keeps the engines in tune: the fuel each bed burns costs 20% less, on top of anything Dry Dock has done. One engineer is enough for that; a second finds nothing left to tighten
- The lurgy: a filthy room can send a passenger away ill, and ten points crosser about it. The ill go green, mope, make three times the mess in the Toilets and keep away from the bar, the shops and the Tour Desk, and stay off all three for half a day after they are better. A Sick Bay with a steward as its nurse cures them for $35; without one they take to their cabins for a day and a half, and anyone still ill at the gangway claims a quarter of the fare back, on top of the half a furious passenger gets, though nobody is handed back more than they paid. The Sick Bay wears out like any other room
- Rowdy passengers: every drink at the Bar (and, less so, the Casino) makes a passenger tipsier, party people fastest; time, a plate from the Buffet or a lie down wears it off. Three or four quick ones and they turn rowdy (one passenger in seven a cruise at most, and nobody at all with fewer than twenty aboard; the rest stop at merry): they sing, roam the corridors instead of using the rooms, spill things, and knock the mood of everybody in earshot, who complain, once each however many are singing (except the party crowd, who join in). Left alone they sober up after a sea day with a headache and spend nothing more that day. A Master-at-Arms ($55 a day) walks them to their cabin instead, where they sleep it off in seconds, and the moment the singer is taken by the elbow everybody they had been singing at gets back half the mood it cost them. One copes with about forty beds and a Bar; a big ship with two Bars wants two
- Suites: the floor space of a Cabin Block, two beds instead of four, $4,000 and $60 a day. Their guests pay two and a half times the fare (the Price List shows it under the cruise fare) and spend double in the bars, shops, Casino and ashore, where they take the private car. They book by the ship's name and nothing else: none at 40% reputation or below, every bed from 70%. Lifeboat seats still come first: with the boats full, the Suite and the forecast say how many of the beds actually sold. They give up on a queue sooner, complain about a room half as dirty, mind the singing twice as much, and rest only in their own Suite. A furious one wants the whole fare back, not half. And they are listened to: each one who goes home happy (mood 70 or better) adds a point to the ship's reputation, each one who goes home cross (below 50) takes three off, ten at most either way in a cruise. On a well-run ship two Suites earn more than two more Cabin Blocks would; on a grubby one they lose money, and four of them cost the ship its name
- Weather at sea: from the second cruise on, the harbour office posts a forecast for the next one: calm (half the time), choppy (about a third) or a storm (the rest, and never two cruises running). The weather glass in the top bar and the forecast both show it. Rough water only matters on sea days. In a chop about one passenger in eight wakes up queasy, and in a storm one in three: a queasy passenger wants the Toilets twice as often, goes off their food and loses heart all day (twice as fast in a storm). The Pool is half the fun in a chop and shut in a storm, and every rough day shakes each room that wears 2 points nearer to breaking, 6 in a storm, though the weather never breaks a room by itself. You can sail straight through for nothing; pay for the long way round from the forecast ($40 plus $3 a bed for each sea day, in fuel: $320 for a 40-bed ship with two days at sea), which is one step calmer, so a storm becomes a chop and a chop becomes calm; plan a route through kinder waters (the fjords are the roughest, the tropics the calmest); or fit Stabilisers in Dry Dock, which leave 40% and then 70% fewer passengers queasy. A Sick Bay's ginger biscuits spare one more in five. The first press of Board warns about a storm nobody has decided about (when it has no other warning to give), the harbour office posts each new forecast on the tannoy unless the shipyard has a bill to read out, and the cruise report says what was met and what it cost
- The Purser's Office: named applicants, each with a walking pace and sometimes a trait (tireless, charmer, demon scrubber, fond of a nap, percussive methods, firm but fair)
- Service stripes: every third cruise earns a stripe, a tenth less tiring, and a request for a pay rise. Ignore it for two cruises and they leave. "Not now" on the request says so out loud; it buys no extra time, and the row then says how long they will wait
- A forecast before you sail that sets money aside for refunds, surprises, the shipyard's bill for rooms about to give with no engineer aboard, and the lurgy on a ship with no cleaners
- Voyage planner with twelve ports, provisions, theatre bookings, random events and six passenger types
- Excursions sold through a Tour Desk, a price list for the fare and every outlet, a Casino and Duty Free
- Dry Dock with ten permanent upgrades
- A career of 26 goals across six ranks, three save slots and an autosave

## Tests

Each suite runs headless from the project folder:

    godot --headless --path . -s tests/test_career.gd

`godot --headless --path . -- --autotest` plays three cruises at speed and prints the reports. Add `--seed=7` and the output is the same every time; `tests/seed_check.sh` compares three ships against the saved output in `tests/baseline/`, which is how a change that should not touch the rules is checked.

`godot --path . -- --playtest --silent` opens a real window and plays a new game to its first cruise report with real mouse clicks, following only the tour's prompts (`tests/playtester.gd`). It writes the autosave, so back up the game's user folder first.

`godot --path . -- --playtest=voyage --silent --fewboats --worn=80` is the second voyage (`tests/playtester_voyage.gd`, about two minutes). It starts on the test ship with worn rooms and too few lifeboats and plays what the tour never reaches, again with real clicks on whatever is under the pointer: hiring and dismissing in the Purser's Office, building a Sick Bay, the forecast with and without an engineer, Board's warning, the shipyard's call-out and its refusal, an ill passenger and a rowdy one, the cruise report, pay rises, lifeboats, and save, New game and load. It prints a line for every check, a `VOYAGE STEP` line for each of its ten steps and a `VOYAGE SETUP` line for everything it set directly rather than clicked (the lurgy and the singing are handed out, not waited for). Screenshots go to `voyage_NN_name.png` in the project folder, and its saves to a `playtest` folder of their own, which it removes. It moves the real pointer twice, for the deck ghost and the info box that hops aside, so leave the mouse alone while it runs.

`godot --path . -- --perf --seed=7 --blocks=9 --upper --upperextra --stairs=2 --lifts=2 --stewards=8` reports the frame time of a full ship at 4x speed.

Wear is off under `--autotest` so the saved outputs still match. `--autotest --wear` turns it on, `--engineers=2` hires engineers for the test ship, `--worn=90` starts every room that wears at 90%, and `--cruises=6` plays six cruises instead of three, which is how long an overworked engineer takes to fall behind. `--autotest --savetest` runs the built-in self-tests (`scripts/selftests.gd`), including the breakdown one. A `--wear` run with no engineer prints a `BOARD WARNING` line before any cruise the Board button would have warned about; `--latehire` has the test captain take the hint and hire an engineer there and then, and `--callout` has them pay for the shipyard's call-out when the tannoy offers it for the last room of its kind. Two more for the test captain: `--latebay` builds a Sick Bay, and hires its nurse, after the first cruise that has an outbreak, and `--hireat=4` takes on an engineer, a Master-at-Arms and one more cleaner before cruise four, which is how a neglected ship is checked for a way back.

The lurgy is off under `--autotest` for the same reason. `--autotest --sick` turns it on and prints a `SICK:` line for each cruise, `--sickbay` adds a Sick Bay and a steward to be its nurse, and `--cleaners=0` is the quickest way to an outbreak. `--savetest` includes a `SICK TEST`. For a picture, `--shot=play --select=pax:ill` gives a few passengers the lurgy and follows one.

Rowdiness is off under `--autotest` too. `--autotest --rowdy` turns it on and prints an `ORDER:` line for each cruise, and `--officers=1` hires a Master-at-Arms for the test ship. `--savetest` includes an `ORDER TEST`. For a picture, `--shot=play --select=pax:rowdy` makes three passengers rowdy and follows one, and `--select=pax:rowdy:escort --officers=1` has the Master-at-Arms take that one by the elbow. `--shot=inport --select=forecast:loud` is the forecast on the morning after a noisy cruise, and `--select=tip:crew` shows everything the Crew button can say in its tooltip at once.

A ship with no Suite plays exactly as it did, dice and all, so there is no switch. `--autotest --suites=2` adds Suites to the test ship (after the Cabin Blocks, top row then bottom, so `--blocks=6` is the same floor as `--suites=2`) and prints a `SUITES:` line for each cruise. `--savetest` includes a `SUITE TEST`. `--roomy` gives the test ship the Buffets and Toilets its headcount wants (a second Buffet and two more Toilets, and one more of each on the upper deck), which is the ship to judge Suites on: on the ordinary test ship the queues do the talking. For a picture, `--shot=play --suites=4 --select=pax:swell` follows a Suite guest, `--select=room:suite` opens a Suite's details, and `--shot=inport --shelf=build --tool=suite --suites=2` is the build card.

The weather is off under `--autotest` as well. `--autotest --weather` turns it on with a captain who sails through everything, `--weather=round` one who goes round storms and `--weather=roundall` one who goes round anything rough; each cruise prints a `WEATHER:` line and each rough day a `ROUGH:` line. `--outlook=calm`, `choppy` or `storm` makes every forecast that (the maiden voyage included), `--course=round` starts with the long way round chosen, and `--stabilisers=1` fits the test ship with them. The forecast has its own dice, so the same seed gets the same weather whatever the captain does about it. `--savetest` includes a `WEATHER TEST` and a `SPECIALIST TEST` (the engineer's fuel saving, the relief when a singer is led off, and an old save's wages). For a picture, `--shot=play --outlook=storm` is a storm at sea, `--select=pax:queasy` follows a queasy passenger through it, and `--shot=inport --select=forecast --outlook=storm` is the forecast with the button for the long way round.

Engineers and Masters-at-Arms were $70 and $65 a day until the wages were eased. A save from before then comes back with both on the new basic wage ($60 and $55), keeping every rise they had been paid at the new rate of $6: an engineer who was on $77 is on $66.

## Where things live

- `scripts/game.gd`: the rules, the HUD wiring and input
- `scripts/engineering.gd`: wear, breakdowns, the engineer's sums and the shipyard's bill
- `scripts/sickbay.gd`: the lurgy: how it is caught, what it costs, the Sick Bay's fee and the tannoy's lines
- `scripts/order.gd`: rowdy passengers: how tipsy a drink makes them, what the singing costs the neighbours, the Master-at-Arms's numbers and the tannoy's lines
- `scripts/suites.gd`: Suites and their guests: how they book, what they pay, what they think of the ship and what that does to its name
- `scripts/weather.gd`, `scripts/weather_art.gd`, `scripts/weather_glass.gd`: the weather: the forecast, what rough seas do and what going round costs; the white horses, rain and green faces; and the glass in the top bar
- `scripts/roster.gd`, `scripts/purser_office.gd`: who is on the quay, their traits, and the office that hires them
- `scripts/ship_view.gd`, `scripts/room_art.gd`: everything drawn on deck
- `scripts/audio.gd`: every sound, synthesised at startup
- `scripts/guide.gd`: the first-voyage tour
- `scripts/selftests.gd`: the self-tests `--savetest` runs, which drive the real game through `g`
- `scripts/test_ship.gd`: the ships `--autotest`, the screenshots and the voyage playtest start from, built from the command line, and the test captain
- `scripts/ui_theme.gd`, `scripts/tannoy.gd`, `scripts/build_button.gd`, `scripts/report_view.gd`: the HUD's look
