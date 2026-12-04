# Dungeon Journal map style: the reusable prompt and recipe

This is how the Deadmines floor pictures are made (owner-approved look of 2026-11-28: dark parchment, light lines; then, the same night, the "trail and rail" pick: no soap around the dungeon, a flat sheet with the sketches as thin linework, a hard edge). Use it as is for any other dungeon or floor. Replace `<…>` with the floor's details.

Approved results to compare against: `DM1.jpg` and `DM2.jpg` here. The step outputs, per-run prompts and the two PowerShell tools named below live on the branch `claude/project-thread-wkiegm` under `design-scratch/dungeon-map/` (scratch, never merged).

## The look in one paragraph

Hand-drawn World of Warcraft cartography on a deep warm dark-brown sheet (around #1e150d to #2b1f14, like dark leather or old dark paper, faint paper grain, slightly darker torn edges, gold corners). Every line is light ink: cream and soft gold (around #e8d6ad and #c9a25a). Walkable floors are a slightly lighter brown than the sheet; water is a dark muted teal with light wave lines; wooden walkways and ships are light lines over dark wood. The whole sheet is filled, with no empty parchment: around the dungeon are sketches of the place (for Deadmines: mine carts on rails, pickaxes, lanterns, crates, barrels, gears, a goblin cannon, an anchor and rope, a compass rose, rocks, stalagmites, faint sea waves). In the game picture these sketches show as drawn but quieter (2026-11-29, `SURROUND` 0.5 of their contrast to the sheet, fading out toward the picture's edge): the owner found the high-passed grey linework cluttered and the empty sheet a void, so the eye still goes to the dungeon and the route. The dungeon itself and the title scroll stay at full strength, with a hard edge. The frame (torn edge, gold corners, page curl) is cut away by the build. No text, letters, numbers, route line, arrows, chevrons or markers.

## Steps

Input: the game's own map of the floor, 1503x1002, light parchment with the frame (for Deadmines: the first light `DM1/DM2.jpg` in the history of `tools/dungeonprep/maps/`, and the step inputs on the scratch branch). The route points in MapData.lua are 0..1 of this frame, so the geometry must not move.

1. **Fill the empty parchment** (light, Codex): prompt A below, 2 attempts per floor.
2. **Make it dark** (Codex): prompt B below, with the picked result of step 1 as the only input, 2 attempts per floor.
3. **Check and pick**: scale each output to 1503x1002, run `tools/align.cs` against the step's input (it must report best shift 0,0), and look at it (no text, arrows, chevrons, nothing moved).
4. **The dungeon's mask** (exact, no Codex): `tools/dim.cs` with `frame = false` (see below) gives the mask of the dungeon and the title scroll, white on black, 1503x1002. Codex does not make sketches faint enough when asked, and every extra pass risks moving walls, so everything around the dungeon is done in code from this mask.
5. Copy the picked dark picture to `tools/dungeonprep/maps/<KEY><floor>.jpg` and the mask to `mask/<KEY><floor>.png`, and build with `python3 tools/dungeonprep/maps.py` (Pillow and NumPy). It lays the flat sheet, turns the sketches into linework and lays the dungeon on it with a hard edge (threshold 150, eroded 3 px, blurred 0.8 px).

Codex command, one run per file, from a folder holding only the input picture:

    codex exec --skip-git-repo-check --sandbox workspace-write -C . -i <INPUT>.jpg -   (prompt on stdin)

Codex CLI 0.167.0-alpha.4.1 (on the owner's PC: `%LOCALAPPDATA%\OpenAI\Codex\bin\<hash>\codex.exe`, not on PATH). About 1-1.5 minutes per image.

## Prompt A: fill the empty parchment (light)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as `<FILE>`. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
> The attached picture is one floor of a dungeon map for a game window. We are drawing a MAP: the whole sheet must look rich and finished, with no empty parchment. Redraw it in exactly the same style (warm parchment, dark brown ink, hand-drawn World of Warcraft cartography, the torn edge and gold corners of the frame) and keep every wall, room, corridor, walkway, the water and the ship of the map EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added inside them. Then fill every empty part of the parchment around the map (the corners, the left side, the bottom, the gaps between rooms) with decorative pencil-and-ink sketches in the same faded style as the existing ship and lantern drawings: things of `<THE PLACE, e.g. a goblin mine and a pirate cove>`, such as `<6-10 THEMED OBJECTS>`. The sketches stay pale and light so the map stands out, and never touch or cross the map's walls. Keep the existing `<EXISTING SKETCHES>` drawings. `<FLOOR LINE>` NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

FLOOR LINE examples:
- floor with a title scroll drawn on it: "Keep the empty title scroll at the top centre exactly as it is, empty."
- floor without one (the build lays a scroll on it later): "Keep a plain area at the top right corner (about the right sixth of the width, the top third of the height) light and simple, since a title scroll is laid there later."
- if the game map has slope chevrons or other marks, name them to remove: "Remove the small ink chevrons in the tunnel and on the walkways."

## Prompt B: dark parchment

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as `<FILE>`. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
> The attached picture is one floor of a dungeon map for a game window. Redraw it as the same hand-drawn World of Warcraft cartography, but on DARK parchment: a deep warm dark-brown sheet (around #1e150d to #2b1f14, the colour of dark leather or old dark paper, with a faint paper grain and slightly darker torn edges and the same gold corners), with every line and sketch drawn in light ink: pale parchment, cream and soft gold lines (around #e8d6ad and #c9a25a) instead of dark brown ink. The walkable floors of the rooms and corridors are a slightly lighter brown than the sheet so the map reads clearly, the water is a dark muted teal with light wave lines, the wooden walkways and the ship are light lines over dark wood. Keep every wall, room, corridor, walkway, the water, the ship and every decorative sketch EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added. The decorative sketches around the map stay faint (light lines at low contrast) so the map stands out. `<FLOOR LINE>` NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

FLOOR LINE: "Keep the title scroll at the top centre, drawn in light lines and empty." or "Keep the top right corner plain and simple."
Adapt the water/wood/ship words to what the floor has (lava, stone bridges, …).

## Step 4: the mask (tools/dim.cs)

`[DimX]::Run(orig, dark, scroll, 0.3, 150, 130, 150, 110, out.png, mask.png)` with `orig` = the floor's ORIGINAL light map without sketches (the mask source) and `dark` = the picked dark picture. Only `mask.png` (with `frame = false`) is used now; its dimmed `out.png` was the look before the flat sheet.

What it keeps at full strength:
- the dungeon: on the original light map, pixels darker than luminance 140 split the sheet; the biggest light area is the empty parchment, and the big shapes not connected to it are the dungeon (walls, floors, water, ship, walkways), whatever touches the edge included (Deadmines floor 2's water circle);
- the title scroll (`scroll = true`; on Deadmines floor 1 it is the 2nd biggest shape, kept only in its box x<1072, y<140, because the hanging ship sketch is joined to it; check this per map);
- the sheet's frame taken from the dark picture itself, because Codex redraws it a little differently: torn edge band (34 px left/right, 30 px top/bottom), the page curl at the top right (150x110), and the gold in the corner boxes (150x130; R>150, G>105, R-B>110, R+G+B>360).
The mask is grown by 4 px and feathered by about 8 px. Everything else is pulled toward the local sheet colour (40 px box blur) to 30% of its contrast. Use `frame = false` to get the dungeon-only mask for the build (dungeon-mask-<KEY>.png).

Owner's notes behind these rules: only the extra drawings are quieted. The water circle where you come in from the floor below, the title scroll and everything that is part of the map stay bright. Nothing may look soft or smeared ("мыльный"): the sheet is flat, the sketches are lines, the dungeon's edge is hard.

## An outdoor floor (whole frame, no walls)

An outdoor floor such as Blackmaw Hold's first is all ground and rocks, so its mask is the whole frame. A faithful redraw shows thousands of single rocks (the owner's word of 2026-11-29: "миллиарды камней"). It was drawn as a calm schematic for a while; the owner took the stony drawing back on 2026-11-30 (its many stones read better than the schematic once a ring of the same stones runs round it), so the floor is the stony drawing again and its ring continues the same boulders outward.

## Known Codex pitfalls

- Output size is never 1503x1002 (1536x1024, 1535x1025, 1519x1035 seen). Scale to 1503x1002 before anything else.
- About 1 in 4 dark redraws drifted (dm1-dark-1: about 8 px down). Always run 2 attempts and the alignment check.
- "Faint sketches" in the prompt is not enough; do the dimming in step 4.
- Ink chevrons and other game marks stay unless the prompt names them for removal.
- Asked to fill empty parchment, Codex fills gaps between rooms too; the sketches stayed off the walls in all runs, but check.

## Build note (tools/dungeonprep/maps.py)

The build cuts 56 px of frame off each side, scales the rest to the picture's height and lays it in the middle of a 2048x1024 flat sheet (`SHEET` #261b11 with grain). Outside the mask the drawing at `SURROUND` of its contrast to the sheet, fading out toward the picture's edge (since 2026-11-29; the old linework, `LINE_K`, is 0 and stays for a later pick, `LINE_RADIUS` 7, `DENSE_RADIUS`/`DENSE_AT` for big sketches, `LINE_FADE` 70 px to the cut); inside the mask the drawing at 108%. The floor takes `RING_K` (75%) of the texture's height, in its middle, and Codex draws the place on all round it (the ring; owner's pick of 2026-11-29, so a player who looks round sees more of the place, never a plain sheet). `python3 tools/dungeonprep/ring.py inputs <folder>` writes `<KEY><floor>-in.png`, 1536x1024 (Codex's own size): the drawing without its torn edge, placed so that the answer scaled to 2048 wide and cut to 1024 high puts it where `maps.py` lays it, and the ring flat dark brown. The prompt, one run per input from a folder holding only it: "Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as <FILE>. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only. The attached picture is a hand-drawn World of Warcraft dungeon map on dark parchment: a deep warm dark-brown sheet with light cream and soft gold ink lines. The map sits in the middle; the wide band all around it (top, bottom, left and right, to every edge of the image) is still empty flat dark brown. Keep the middle EXACTLY as it is, same pixel positions and sizes, nothing moved or redrawn. Fill the whole empty band all around so the scene continues seamlessly outward to every edge: rich, beautiful decorative sketches of the place around the dungeon in the same light-ink style as the sketches already in the middle (look at them and continue their theme: forest, trees, rocks, hills, ruins, water, props of the place), dense enough that no empty parchment is left, but drawn as background art, a little quieter than the map. Where the middle picture has the remains of a torn paper edge or gold frame corners, paint them away so the middle flows into the surroundings. Do NOT draw any new rooms, corridors, walls or map parts, only the surroundings. No frame, no border, no torn edge, no gold corners, no vignette anywhere; the sheet simply continues to the image edge. NO text, NO letters, NO numbers, NO route line, NO arrows, NO markers. Output size 1536x1024, the same framing as the input." `python3 tools/dungeonprep/ring.py take <folder>` lines each `<KEY><floor>-out.png` up with the drawing (Codex sometimes moves the middle a few dozen pixels; a scale and shift search puts it back) and keeps it as `maps/ring/<KEY><floor>.jpg`; `maps.py` lays the drawing itself back over the middle with a 40 px blend (a floor whose mask fills the frame, an outdoor one, fades in over 180 px, `FULL_BLEND`, and its ring keeps the drawing's full light instead of the `SURROUND` quieting, since a 40 px blend and the quieter ring showed the frame as a hard rectangle; its ring prompt asks for the same terrain continued, not a new scene; `take` mirrors a moved answer on at the edge instead of leaving a flat stripe), and the whole texture then gets the same `SURROUND` quieting. Every floor needs its ring, since `MAP_ART` in `Map.lua` is one for all floors (`maps.py` warns when only some have one). There is no soft edge and no vignette. A floor without its own name scroll gets one copied from another floor (`BANNER`), at its spot in `build_maps.LABELS`; keep that spot clear of Whole floor and New run at the top corners, and the floor's way off the bottom strip as far as the drawing lets it. The build also writes `Maps/Sheet.tga`, a 256 px tile of the same sheet that repeats without a seam: the addon lays it round the picture wherever the picture ends, at the picture's scale.

## The route on the map (drawn by the addon, never in the picture)

- The route is a trail of round dots on a dark casing, never a glowing line: the walked way muted cream and thin, the way to the next boss the brightest blue and biggest, the rest pale blue, side ways and skipped ones grey (`INK` in `UI.lua`).
- Large arrows only where a side way forks off the way still to go, and one where the way to the next boss begins (`forks` of `ns.MapView`, found from where each side way starts).
- A boss is its picture in a ring of its state: killed green with a check, the next one blue and bigger, later ones pale, a rare or side boss grey and smaller; a boss of the order has its number in a small disc; the picked boss has a gold ring. No name stands on the map: it goes in the bubble over the strip.
- The entrance and the stairs are round gold icons; their words only in the tooltip. The floor's name only on its scroll.
- The map takes the whole card (2026-11-29: the route list beside it went, the map looked small). The tab opens on the whole floor, fitted into the part above the strip; a picked boss brings the map 1.7 times closer, the pins keep their size, the dots grow a little.
- Over the bottom edge lies the boss strip: a dark pill per floor (the floor tab first, then round faces in route order joined by a thin line), the same rings as the pins; a floor that does not fit folds to its tab and killed/total. One name bubble over the picked face, else over the next boss. A row that is too long scrolls sideways with round arrows at its ends, never a fade at the edges.

## Files

- Step outputs and per-run prompts: `PROMPTS.md` here; on the scratch branch `v4/PROMPTS.md` (fill), `dark/PROMPTS.md` (dark and dimming).
- Tools: `tools/dim.cs` (dimming and masks), `tools/align.cs` (shift check). Both are C# for PowerShell `Add-Type -Path <file> -ReferencedAssemblies System.Drawing`, so no Python or Pillow is needed.
