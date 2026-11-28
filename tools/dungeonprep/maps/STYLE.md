# Dungeon Journal map style: the reusable prompt and recipe

This is how the Deadmines floor pictures were made (owner-approved look of 2026-11-28: dark parchment, light lines, sketches around the dungeon washed into the sheet). Use it as is for any other dungeon or floor. Replace `<…>` with the floor's details.

Approved results to compare against: `DM1.jpg` and `DM2.jpg` here. The step outputs, per-run prompts and the two PowerShell tools named below live on the branch `claude/project-thread-wkiegm` under `design-scratch/dungeon-map/` (scratch, never merged).

## The look in one paragraph

Hand-drawn World of Warcraft cartography on a deep warm dark-brown sheet (around #1e150d to #2b1f14, like dark leather or old dark paper, faint paper grain, slightly darker torn edges, gold corners). Every line is light ink: cream and soft gold (around #e8d6ad and #c9a25a). Walkable floors are a slightly lighter brown than the sheet; water is a dark muted teal with light wave lines; wooden walkways and ships are light lines over dark wood. The whole sheet is filled, with no empty parchment: around the dungeon are sketches of the place (for Deadmines: mine carts on rails, pickaxes, lanterns, crates, barrels, gears, a goblin cannon, an anchor and rope, a compass rose, rocks, stalagmites, faint sea waves). These sketches are quiet: about 30% of their contrast, as if seen through the sheet, so the eye goes to the dungeon and the route. The dungeon itself, the frame (gold corners, torn edge, page curl) and the title scroll stay at full strength. No text, letters, numbers, route line, arrows, chevrons or markers.

## Steps

Input: the game's own map of the floor, 1503x1002, light parchment with the frame (for Deadmines: `tools/dungeonprep/maps/parchment/DM1.jpg`, `DM2.jpg` on feature/dungeon-map; the very first light versions were the old `DM1/DM2.jpg`). The route points in MapData.lua are 0..1 of this frame, so the geometry must not move.

1. **Fill the empty parchment** (light, Codex): prompt A below, 2 attempts per floor.
2. **Make it dark** (Codex): prompt B below, with the picked result of step 1 as the only input, 2 attempts per floor.
3. **Check and pick**: scale each output to 1503x1002, run `tools/align.cs` against the step's input (it must report best shift 0,0), and look at it (no text, arrows, chevrons, nothing moved).
4. **Dim the sketches** (exact, no Codex): `tools/dim.cs`, 30% (see below). Codex does not make sketches faint enough when asked, and every extra pass risks moving walls, so the dimming is done in code.
5. Copy the result to `tools/dungeonprep/maps/<KEY><floor>.jpg` and `parchment/<KEY><floor>.jpg`, the dungeon-only mask to `mask/<KEY><floor>.png`, add the floor's `EMPTY` boxes in `maps.py` and build with `python3 tools/dungeonprep/maps.py`.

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

## Step 4: dimming the sketches (tools/dim.cs)

`[DimX]::Run(orig, dark, scroll, 0.3, 150, 130, 150, 110, out.png, mask.png)` with `orig` = the floor's ORIGINAL light map without sketches (the mask source) and `dark` = the picked dark picture.

What it keeps at full strength:
- the dungeon: on the original light map, pixels darker than luminance 140 split the sheet; the biggest light area is the empty parchment, and the big shapes not connected to it are the dungeon (walls, floors, water, ship, walkways), whatever touches the edge included (Deadmines floor 2's water circle);
- the title scroll (`scroll = true`; on Deadmines floor 1 it is the 2nd biggest shape, kept only in its box x<1072, y<140, because the hanging ship sketch is joined to it; check this per map);
- the sheet's frame taken from the dark picture itself, because Codex redraws it a little differently: torn edge band (34 px left/right, 30 px top/bottom), the page curl at the top right (150x110), and the gold in the corner boxes (150x130; R>150, G>105, R-B>110, R+G+B>360).
The mask is grown by 4 px and feathered by about 8 px. Everything else is pulled toward the local sheet colour (40 px box blur) to 30% of its contrast. Use `frame = false` to get the dungeon-only mask for the build (dungeon-mask-<KEY>.png).

Owner's notes behind these rules: only the extra drawings are dimmed. The gold frame, the page curl, the water circle where you come in from the floor below, and everything that is part of the map stay bright.

## Known Codex pitfalls

- Output size is never 1503x1002 (1536x1024, 1535x1025, 1519x1035 seen). Scale to 1503x1002 before anything else.
- About 1 in 4 dark redraws drifted (dm1-dark-1: about 8 px down). Always run 2 attempts and the alignment check.
- "Faint sketches" in the prompt is not enough; do the dimming in step 4.
- Ink chevrons and other game marks stay unless the prompt names them for removal.
- Asked to fill empty parchment, Codex fills gaps between rooms too; the sketches stayed off the walls in all runs, but check.

## Build note (tools/dungeonprep/maps.py)

The build cuts 56 px of frame off each side and pastes the drawing with a 56 px soft edge (FEATHER). Anything of the dungeon within about 110 px of the frame's edge fades into the quilted parchment (Deadmines floor 2's water circle at frame x 64..296). `maps.py` pastes with max(soft edge, `mask/<KEY><floor>.png`), so it stays bright; a new floor needs its mask there.

## Files

- Step outputs and per-run prompts: `PROMPTS.md` here; on the scratch branch `v4/PROMPTS.md` (fill), `dark/PROMPTS.md` (dark and dimming).
- Tools: `tools/dim.cs` (dimming and masks), `tools/align.cs` (shift check). Both are C# for PowerShell `Add-Type -Path <file> -ReferencedAssemblies System.Drawing`, so no Python or Pillow is needed.
