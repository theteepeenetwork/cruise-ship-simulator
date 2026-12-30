# Decks and ships: plan and log

Branch `decks`, cut from `main` at b61abe2. Owner's brief: turn the flat, straight-down deck into a classic cruise
ship seen at an angle, that grows deck by deck and then by moving to a bigger ship. One planned stop, at the end of
stage 1. Push the branch and open a pull request at the end; the owner merges.

**Where it stands (30 December 2026):** stage 1 done. Waiting for the owner to choose the look. No game code changed yet.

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

`prototypes/look/` holds one scene made two ways from one layout (`layout.gd`) and one pair of view functions (`iso.gd`).
All of the art is made in code. Run it with:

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

## Stage 3: decks

1. Replace "upper or not" with a deck number everywhere: `deck_of`, `upper_deck`, stairs, lifts, `find_path` over any number of flights.
2. Inside and open parts, doorways, the refusal words on the ghost, scenery on empty open deck from its own random generator.
3. Decks step back from the stern; cut-open view of the deck in hand; deck buttons and keys.
4. Old saves: rooms stay; anything with no deck under it is refunded in full, and the tannoy says so.

The starting figures, worked through (first column of the inside part, and how long it is):

| | deck 1 | deck 2 | deck 3 | deck 4 | deck 5 |
|---|---|---|---|---|---|
| Small, 28 | 9, 19 long | 15, 13 | 21, 7 | | |
| Medium, 35 | 9, 26 | 15, 20 | 21, 14 | 27, 8 | |
| Large, 42 | 9, 33 | 15, 27 | 21, 21 | 27, 15 | 33, 9 |

The bow narrows over the last 8 columns, so the top deck of each ship is almost all bow. The small ship's third deck may
hold only two or three rooms. If so, step back 5 instead of 6 on the small ship, or start the narrowing later upstairs.

## Stage 4: ships

Three ships in one table (name, length, decks, shape, price). The yard sells the next one when the decks are full.
Everything aboard comes across by column and deck, unchanged, because hulls grow at the bow. Then prices, from six
careers: decks before the medium ship, 200 seats in 20 to 30 cruises, no step longer than 7.

## Stage 5: everything that talks about the ship

Tour, Purser's Advice, Dry Dock, goals, tannoy, README, new layouts for the career captain, test ships and the five
mouse playtests. Then play it by mouse, fix what confuses, take the final pictures, open the pull request.

## Saves

The owner's save folder is copied to `~/cruise-shipulator-saves-backup-2026-12-30` and, after they played on,
`...-2144`. Before restoring, compare dates: a newer save in `user://` is the owner's and must not be overwritten.
`--perf=long` was checked and leaves the saves alone.

## Log

- **30 Dec 2026:** branch cut. Nothing uncommitted needed saving: the working copy was clean, and the older copy in Documents holds only work already on `main`. Stage 1 built, timed and compared.
