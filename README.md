# Cruise Shipulator

A cheeky cruise ship management sim in the spirit of Theme Hospital and RollerCoaster Tycoon, built in Godot 4 with placeholder graphics while the gameplay is balanced.

Build the decks, hire the crew, plan the route, stock the hold, book the acts, set the prices and keep the queues moving.

## Playing

You need the free [Godot 4](https://godotengine.org/download) editor (made with 4.8).

- **Windows:** double-click `play.bat` (expects Godot installed with `winget install GodotEngine.GodotEngine`), or open `project.godot` in Godot and press Play.
- **Mac:** put Godot.app in Applications and double-click `play.command`, or open `project.godot` in Godot and press Play. The Mac launcher is untested.

## What is in it

- Ship building on a tile grid: rooms, walls and corridors, with congestion-aware passenger pathfinding and a jam map
- A second deck joined by stairs (cheap, single file, tiring) and lifts (dear, one car carrying eight); Tab swaps decks
- A dinner gong every sea day that sends the peckish to the buffet all at once
- Click any passenger to see their mood, needs and where they are going
- Crew: stewards who run the rooms and cleaners, both of whom need breaks
- Voyage planner with twelve ports, provisions, theatre bookings, random events and six passenger types
- Excursions sold through a Tour Desk, a price list for the fare and every outlet, a Casino and Duty Free
- Dry Dock with ten permanent upgrades
- A career of 25 goals across six ranks, three save slots and an autosave

## Tests

Each suite runs headless from the project folder:

    godot --headless --path . -s tests/test_career.gd

`godot --headless --path . -- --autotest` plays three cruises at speed and prints the reports.
