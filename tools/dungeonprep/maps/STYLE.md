# Dungeon map style: the prompt for a new floor

This is the one prompt to give Codex for every new dungeon floor of the Dungeon Journal's Map tab, so
all maps look like the Deadmines (`DM1.jpg`, `DM2.jpg`). The owner approved this look on 2026-11-28.
`PROMPTS.md` keeps the history of each attempt; this file is what to use next time.

## What the owner asked for (keep all of it)

- A map, not a scheme: hand-drawn World of Warcraft cartography that fills the whole sheet. No empty
  parchment anywhere.
- Dark parchment: a deep warm dark-brown sheet (#1e150d to #2b1f14, like dark leather or old dark
  paper) with a faint grain. Every line is light ink: cream and soft gold (#e8d6ad, #c9a25a).
- The walkable floor of rooms and corridors is a slightly lighter brown than the sheet. Water is dark
  muted teal with light wave lines. Wooden walkways, bridges and ships are light lines over dark wood.
- The geometry is the game's own: every wall, bend, alcove, room, corridor, walkway, pool and ship
  traced exactly in place over the game's map of that floor, nothing moved, simplified or invented.
- Around the dungeon: faint sketches of the place (for the Deadmines a goblin mine and a pirate cove:
  mine carts on rails, pickaxes, lanterns, crates, barrels, gears, a cannon, an anchor and rope, a
  compass rose, rocks and stalagmites, sea waves). They never touch or cross the dungeon's walls.
- Afterwards the sketches are washed into the sheet in code, 30% of their contrast left, so the eye
  goes to the route. Only the sketches: the dungeon, its water (also a pool at the edge of the sheet),
  the torn frame, the gold corners, the curled corner of the sheet and the name scroll keep full light.
- An empty name scroll at the top (the code writes the floor's name on it). A floor whose top centre is
  busy keeps a plain spot at the top right for a scroll that `maps.py` copies there (`BANNER`).
- NO text, letters or numbers. NO route line, arrows, chevrons, slope marks or markers: the route,
  bosses, stairs and the entrance are drawn by the addon's code over the picture in every state
  (owner's decision of 2026-11-28).
- The same frame as the input, 1503x1002, so the route points of MapData.lua land on it 1:1.

## Steps

1. Take the game's map of the floor (1503x1002 with its frame; ForeverDungeonRoutes ships the tiles of
   every dungeon, MIT, `Data/Minimaps.lua`). This is the only geometry input.
2. Run the prompt below with Codex CLI's image tool, from a folder holding that picture:

       codex exec --skip-git-repo-check --sandbox workspace-write -C . -i <floor>.png -   (prompt on stdin)

   Make two attempts per floor and keep the one that overlays best.
3. Check: scale the result to 1503x1002 (Codex returns about 1536x1024) and blend it 50% over the
   game's map. Walls must not show doubled (best shift 0,0). Reject an attempt with text, arrows or
   markers, or with sketches over the walls.
4. Make the mask of the dungeon (white = dungeon with its water, walkways and ship, black = the rest),
   from the plain traced floor: dark ink splits the sheet, the largest light area is the empty
   parchment, the big shapes not joined to it are the dungeon. Grow it by 3 px, feather about 8 px.
   Save it as `mask/<KEY><floor>.png`.
5. Wash the sketches: outside the mask and outside the frame, gold corners, curled corner and scroll,
   pull every pixel toward the local sheet colour (40 px box blur), 30% of the contrast left. Save the
   result as `<KEY><floor>.jpg` (quality 92) and copy it into `parchment/`.
6. Add the floor's `EMPTY` boxes (plain sheet areas, at least 110 px square) and, if needed, `BANNER`
   in `maps.py`, run `python3 tools/dungeonprep/maps.py`, and look at the TGA and the preview.

## The prompt (fill in the parts in <>)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the
> current directory as <file>.png. Do not create or modify any other file. Do not draw it with code;
> use the image generation tool. Make one attempt only.
>
> The attached picture is the game's own map of one floor of the dungeon <name> (<what it is: e.g. a
> goblin mine and a pirate cove>). Redraw it as a finished hand-drawn World of Warcraft cartography map
> on DARK parchment: a deep warm dark-brown sheet (around #1e150d to #2b1f14, the colour of dark
> leather or old dark paper, with a faint paper grain, slightly darker torn edges and gold corners),
> with every line drawn in light ink: pale parchment, cream and soft gold lines (around #e8d6ad and
> #c9a25a). Trace EVERY wall, bend, alcove, room, corridor, walkway, stair, pool and ship of the input
> exactly in place: same pixel positions and sizes, nothing simplified, straightened, moved or added.
> Give it depth like the game's own dungeon maps: soft shadows along the walls, the walkable floor of
> rooms and corridors a slightly lighter brown than the sheet so the map reads clearly, stairs drawn as
> steps, wooden walkways and bridges drawn as planks in light lines over dark wood, water a dark muted
> teal with light wave lines. Then fill every empty part of the sheet around the map (the corners, the
> sides, the bottom, the gaps between rooms) with decorative pencil-and-ink sketches in light lines at
> low contrast: things of <the place: e.g. a goblin mine and a pirate cove, such as mine carts on
> rails, pickaxes and lanterns, crates and barrels, gears and a goblin cannon, an anchor and coiled
> rope, a compass rose, rocks and stalagmites, faint sea waves>. The sketches stay faint so the map
> stands out, and never touch or cross the map's walls. <Either: Keep an empty title scroll at the top
> centre, drawn in light lines. Or: Keep the top right corner plain and simple.> NO text, NO letters,
> NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing
> as the input, so it overlays it 1:1.

If one pass loses the geometry, do it in two, as for the Deadmines: first the trace on light
parchment (v3 in `PROMPTS.md`), then the filled margins (v4), then the dark redraw with the last
paragraph of the prompt above (the dark section of `PROMPTS.md`), each time with the previous picture
as the only input and "keep every wall ... and every decorative sketch EXACTLY in place".
