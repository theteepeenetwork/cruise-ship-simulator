# Decks and ships: plan and log

Branch `decks`, cut from `main` at b61abe2. Owner's brief: turn the flat, straight-down deck into a classic cruise
ship seen at an angle, that grows deck by deck and then by moving to a bigger ship. One planned stop, at the end of
stage 1. Push the branch and open a pull request at the end; the owner merges.

**Where it stands (30 December 2026):** stages 1 and 2 done. The owner chose 3D. Stage 3 is next.
The owner then asked for **modular rooms**: see "Stage 6".

## The picture

Five cartoon mock-ups of a cruise game from the owner. They are not in the repo; never trace or copy them.

- **View:** from above at an angle, the deck running diagonally. Dark outlines, soft shading, warm light, full colours. Not pixel art.
- **Walls:** thick, with flat white tops. Outsides lilac panelling with doors and portholes; insides warm wood or teal tile. The near walls are cut low.
- **Floors:** peach-coloured planks outside; red and purple carpets and pale tiles inside.
- **Dressing:** many potted palms in white pots, lamps with a warm glow, lit signs on room walls, white tablecloths, wooden beds with blue and white covers.
- **Pool deck:** light-blue water with a pale stone edge, striped loungers, blue and white parasols.
- **Railings:** white posts, gold top rail, curving with the hull; orange and white life rings.
- **Hull:** white, with rows of dark-blue windows and orange lifeboats in bays; deep-blue sea.
- **People:** small, outlined, heads a little too big (three to four heads tall), hats and uniforms that tell you who they are.
- **Bubbles:** white, rounded, dark edge, a tail and one bold icon.
- **Ignore:** its menus, panels, pound signs, and muddles such as dining tables in a bedroom.

## Stage 1: the look

`prototypes/look/` (removed in stage 2; see commit 935462a) held one scene made two ways from one layout (`layout.gd`) and one pair of view functions (`iso.gd`).
All of the art is made in code. It was run with:

    godot --path . res://prototypes/look/look.tscn -- --look=3d      (or --look=2d; --people=200; --simple; --time; --check)

Pictures: `docs/shots/decks/stage1-2d.png`, `stage1-3d.png`, `stage1-3d-close.png`, and both with 200 people.

Timed on an Apple M5 with the game's own Compatibility renderer, 1280 x 764, nothing holding the frames back,
1,500 frames each, one run at a time. These are drawing only: no game rules are running.

| | average | 99 frames in 100 under |
|---|---|---|
| 2D, 200 people | 13.1 ms | 23.6 ms |
| 3D, 200 people | 3.2 ms | 3.7 ms |
| 3D simple mode, 200 people | 1.9 ms | 4.0 ms |
| 2D, 6 people | 8.3 ms | 12.6 ms |
| 3D, 6 people | 1.5 ms | 2.9 ms |

Today's whole game, rules included, on its biggest ship (86 aboard, 4x speed, `--perf=long --seed=7 --blocks=9 --upper
--upperextra --stairs=2 --lifts=2 --stewards=8`): 7.05 ms average, 99 in 100 under 9.3 ms, 23 of 6,000 frames over 16 ms.
This is the figure to beat at the end.

**Recommendation: 3D.** It comes closer to the picture (round shapes, real shadows, light), it is faster, and who stands
in front of whom is settled by the graphics card for every wall, deck and person. In 2D that is a sorting rule for every
piece of furniture, and got the chef wrong on the first try.

What is fair to say for 2D: it was not tuned. Baking the furniture into pictures would speed it up; that was not
measured. Its faces read better, because they are drawn towards you. Its edges are jagged because this renderer cannot
smooth 2D shapes.

Known faults in the prototype, to put right in stage 2:
- 3D people look down and away from the camera. Tilt the heads up and draw people about 15% bigger.
- A 3D person is about 11,000 triangles. Aim for 2,000, or slower computers will feel it.
- 3D lifeboats hang from davits; the picture has them in bays in the hull.
- 2D people lose the top of their hats when zoomed in (stamp size). Not worth fixing unless 2D is chosen.

View functions: there and back is right to 0.0002 of a deck pixel, and agrees with the 3D camera to 0.0011 of a screen
pixel, at three zoom levels and two heights (`--check`).

## Stage 2: new view, same rules

1. Before anything: save `seed_check` baselines for all three hull lengths, three saves (small, upper deck, late game) and before pictures.
2. `scripts/iso.gd` becomes the only way between deck pixels and the screen. Clicks, ghosts, floating money and the tour's pointers all go through it.
3. A 3D ship behind the 2D menus: hull, floors and walls rebuilt when the layout changes; people as one batch for each kind and pose.
4. All 16 rooms with `RoomArt`'s seats and doors, so people still sit where the rules put them. Then every passenger and crew kind, moods, dirt, breakdowns, weather, follies, gangways, ghosts, jam map.
5. Wheel or pinch to zoom, middle-drag or arrow keys to pan, a key and button for the whole ship. Left-drag still paints.
6. Simple detail: no outlines, shadows or smoothing.
7. Proof: `seed_check` IDENTICAL for all three ships, all suites, a click test at every zoom level. Delete `prototypes/`.

**Done.** `seed_check` IDENTICAL for all three; 19 suites and both self-tests pass; `CLICK TEST` (in `--savetest`) picks
50,700 places right out of 50,700; same speed run as below: 7.73 ms average, 99 in 100 under 8.3 ms, none of 6,000 over 16 ms.
`tests/seed_check.sh` itself had to be mended for the Mac's `grep`; the baselines did not change.
How it is built: `ship3d.gd` draws the ship in batches (one per piece of furniture, shape of room, kind of person and pose);
`ship_view.gd` is the flat layer on top and the camera; `pieces3d.gd` has each piece of furniture on its own, with its seats,
and a recipe of pieces for each room, which is what modular rooms will need; `iso.gd` is the only way there and back.

## Stage 3: decks

1. Replace "upper or not" with a deck number everywhere: `deck_of`, `upper_deck`, stairs, lifts, `find_path` over any number of flights.
2. Inside and open parts, doorways, the refusal words on the ghost, scenery on empty open deck from its own random generator.
3. Decks step back from the stern; cut-open view of the deck in hand; deck buttons and keys.
4. Old saves: rooms stay; anything with no deck under it is refunded in full, and the tannoy says so.

Done. The rules are in `scripts/ships.gd` (shape), `scripts/decks.gd` (wall, stairs, lifts, finding the way, loungers) and
`scripts/berths.gd` (where the test ships and the career captain build).

Each deck steps back 5 squares, not 6: with 6, the small ship's third deck was 7 squares of narrowing bow and held next to
nothing. It has to be the same on all three ships, or rooms could not keep their squares when they move.
First column of the inside part, and how long it is:

| | deck 1 | deck 2 | deck 3 | deck 4 | deck 5 |
|---|---|---|---|---|---|
| Small, 28 | 9, 19 long | 14, 14 | 19, 9 | | |
| Medium, 35 | 9, 26 | 14, 21 | 19, 16 | 24, 11 | |
| Large, 42 | 9, 33 | 14, 28 | 19, 23 | 24, 18 | 29, 13 |

The wall takes that first column. Its doorways are at rows 2, 9, 10 and 17. In an old save it opens wherever a corridor or
somebody's door already crosses it. The seeded results were saved again: the test ships have new layouts, the Pool is
outside, people walk round by the doorways, and stairs are chosen by the whole journey.

## Stage 4: ships

Done. The table is `SHIPS` in `scripts/ships.gd`: Plucky Duckling (28 squares, 3 decks), Duchess of Bilge (35, 4) and
Queen Mildred the Second (42, 5), each with her own bow, colours and nameplate. The ship is the level of the dock's old
`hull` upgrade, so old saves come home as the right one. The yard will not sell the next ship until this one has every deck.

Prices: decks $4,000, $8,000, $10,000 and $14,000; the medium ship $10,000, the large one $24,000. With them six careers
(seeds 1 to 6) buy both decks before the medium ship and reach 200 seats before cruise 20, 20, 22, 24, 23 and 25, with no
step between seat levels longer than 7. The first try gave 21 to 31 and more, and dear prices were not why: the career
captain put every Toilet and Buffet on the bottom deck. `scripts/berths.gd` now puts them where the beds are.

## Stage 5: everything that talks about the ship

Done. The tour sends rooms indoors and ends on more decks and a bigger ship; the Purser advises stairs for a dark deck, then
another deck, then the next ship; passengers' notes name the deck they are going to; README.md describes all of it. The goals
needed no change: none speaks of the hull or a deck.

Playing by mouse: the five old playtests pass, and `--playtest=ships` is new. What they found: the playtesters clicked people
where the flat grid has them and not where they are drawn, the funnel's smoke rose from the deck in view, and simple detail
came out dark.

## Stage 6: modular rooms (asked for on 30 December, after stage 1)

The owner, in their words: "Modular rooms like theme hospital with furniture on a pre-defined shape, rather than premade
ploppable rooms." So: drag out a room's shape, choose its door, then place the furniture inside it. This replaces the
brief's "every room keeps its current size in squares". Stages 3 to 5 go first; furniture is already separate pieces.

The owner said "Build them" to these rules, and they are built:
- **Capacity:** the furniture decides. A staffed room serves at most twice the standard number, and past the standard
  number visits take up to 25% longer (one steward).
- **Cost:** by the square plus by the piece. The standard shape with the standard furniture costs, serves and runs at
  exactly what the one-click room does, so the prices in `furniture.gd` are fixed by `DEFS` in `game.gd`.
- **Opening:** nothing is built or paid for until "Open it", which is locked until the must-haves are in.
- **Rearranging:** from the room's card. New floor and pieces at full price, half back for what goes.
- **Old saves:** a room with no `kit` in the save is the standard one, shape and furniture.
- **Quick option:** a click without a drag is still the standard room.

## Saves

The owner's save folder is copied to `~/cruise-shipulator-saves-backup-2026-12-30` and, after they played on,
`...-2144`. Before restoring, compare dates: a newer save in `user://` is the owner's and must not be overwritten.
`--perf=long` was checked and leaves the saves alone.

## Log

- **30 Dec 2026:** branch cut. Nothing uncommitted needed saving: the working copy was clean, and the older copy in Documents holds only work already on `main`. Stage 1 built, timed and compared.
- **30 Dec 2026:** the owner chose 3D, and asked for modular rooms. Stage 2 built. Careers on the unchanged game reach 200 seats at cruise 17, 20, 21, 19, 19 and 19 (seeds 1 to 6), not the 20 to 25 the brief remembers.
- **30 Dec 2026:** stage 3 built. Suites, self-tests and new deck tests pass (`--autotest --savetest`), and the three old saves load. Still to do: the mouse playtests need the new layout.
- **30 Dec 2026:** stage 4 built: three ships, the yard's rule, names, a launch, prices.
- **30 Dec 2026:** stage 5 built; six mouse playtests, 19 suites, self-tests and six careers pass.
- **30 Dec 2026:** last checks: on the biggest ship at 4x, 99 frames in 100 under 10.4 ms and none over 16 (the old game: 12.1 ms, 21 over 16). Pictures are `docs/shots/decks/final-*.png`. Next: settle stage 6 with the owner.
- **31 Dec 2026:** stage 6 built: rooms of the player's own shape and furniture. 20 suites, self-tests (five new) and seven mouse playtests pass; the seed check is identical, so no baseline was saved. Careers with standard rooms reach 200 seats at cruise 20, 20, 22, 24, 23 and 25, no step over 7. A captain who packs every room (`--career --design`) gets there at 21, 26, 26, 30, 26 and 23, so packing is not a short cut. Biggest ship at 4x: 99 frames in 100 under 11.3 ms.
