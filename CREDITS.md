# Credits

Cruise Shipulator contains no third-party art, sound or music files.

## Art

Every picture in the game is drawn by the game's own code when it runs: the
ship, the sea, the rooms and their furniture, the passengers and crew, the
icons on the buttons, the voyage chart and the panels. There are no image
files in the project.

- `scripts/ship3d.gd`, `scripts/pieces3d.gd`, `scripts/people3d.gd`, `scripts/kit3d.gd` and the `.gdshader` files beside them: the ship, the sea, the rooms, the furniture and the people, modelled in code from boxes, balls and tubes
- `scripts/ship_view.gd`: the icon bubbles, signs and labels over the ship
- `scripts/room_art.gd`: the flat pictures of the rooms on the build cards (the Spa's couches, hot tub and cucumber, and the Captain's Table with the Captain at the head of it, among them)
- `scripts/follies_view.gd`: the five follies as they sit on the ship (the Fireworks Barge and its man in a tin hat, gold taps, the Helipad and its plum helicopter, the orchestra on the Theatre's stage, the Solid Gold Funnel) and the fireworks display; `scripts/follies_panel.gd` draws the same pictures in the Dry Dock
- `scripts/pennants.gd`: the eight pennants of the Gazette's Season and the line they fly on
- `scripts/stars.gd`: the Shipping Gazette's five stars in the top bar and the Dry Dock
- `scripts/build_button.gd`, `scripts/report_view.gd`, `scripts/tannoy.gd`: HUD pieces
- `scripts/ui_theme.gd`: colours, buttons, tick boxes and sliders
- `scripts/voyage_map.gd`: the sea chart

## Sound and music

Every sound is synthesised by `scripts/audio.gd` when the game starts: the
tannoy chime, the gong, the horn, the grumbles, the clunk of a room going out
of order and the ratchet that mends it, the sneeze, the Sick Bay's chime, the
tuneless singing, the Master-at-Arms's whistle, the Suite guest's glass, the
thunder, the post horn that brings a charter and the stamp and coins when one
is kept, the Spa's singing bowl, the spoon on a glass that calls the Captain's
Table, the fireworks (three shells: a whistle going up, a bang and the crackle
coming down), the harbour and open-sea backgrounds and both tunes. The singing is
two original non-tunes; no real song is quoted. The tunes are original and were written for this
game. There are no audio files in the project.

## Font

Text uses the font built into the Godot engine (Open Sans, by Steve Matteson,
SIL Open Font License 1.1), which ships with Godot itself.

## Engine

Made with [Godot Engine](https://godotengine.org) 4.8 (MIT licence).

## Menu icons

The white pixel icons in `assets/ui/` (build, crew, cruise, view, padlock, shoes) came with the project owner's own design handover for the shelf menu. No third-party source.

## Purser's Office

- **Special Elite** typeface by Astigmatic, in `assets/fonts/`, under the Apache License 2.0 (`assets/fonts/LICENSE.txt`). Source: Google Fonts, https://fonts.google.com/specimen/Special+Elite
- The 40 applicant portraits in `assets/portraits/` and the applicant list in `assets/candidates.json` came with the project owner's own design handover. No third-party source.

## The angled view (prototype)

The ship, rooms, people, plants and sea in `prototypes/look/` are original, built from simple shapes in code for this game. No models, textures or pictures from elsewhere.
