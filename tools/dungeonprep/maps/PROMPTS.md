# Deadmines map v4 prompts (filled margins with goblin-mine / pirate-cove sketches)

Generator: Codex CLI 0.167.0-alpha.4.1 with its built-in image generation tool, on 2026-11-28. Command, run once per file from a folder holding the floor's jpg:

    codex exec --skip-git-repo-check --sandbox workspace-write -C . -i DM<n>.jpg -   (prompt on stdin)

Only input image: `tools/dungeonprep/maps/DM1.jpg` (floor 1, The Deadmines) or `DM2.jpg` (floor 2, Ironclad Cove) from branch feature/dungeon-map, 1503x1002. Each file is one attempt.

## dm1-v4-1.png (input DM1.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm1-v4-1.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. We are drawing a MAP: the whole sheet must look rich and finished, with no empty parchment. Redraw it in exactly the same style (warm parchment, dark brown ink, hand-drawn World of Warcraft cartography, the torn edge and gold corners of the frame) and keep every wall, room, corridor, walkway, the water and the ship of the map EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added inside them. Then fill every empty part of the parchment around the map (the corners, the left side, the bottom, the gaps between rooms) with decorative pencil-and-ink sketches in the same faded style as the existing ship and lantern drawings: things of a goblin mine and a pirate cove, such as mine carts on rails, pickaxes and lanterns, crates and barrels, gears and a goblin cannon, an anchor and coiled rope, a compass rose, rocks and stalagmites, faint sea waves. The sketches stay pale and light so the map stands out, and never touch or cross the map's walls. Keep the existing ship and lantern drawings. Keep the empty title scroll at the top centre exactly as it is, empty. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## dm1-v4-2.png (input DM1.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm1-v4-2.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. We are drawing a MAP: the whole sheet must look rich and finished, with no empty parchment. Redraw it in exactly the same style (warm parchment, dark brown ink, hand-drawn World of Warcraft cartography, the torn edge and gold corners of the frame) and keep every wall, room, corridor, walkway, the water and the ship of the map EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added inside them. Then fill every empty part of the parchment around the map (the corners, the left side, the bottom, the gaps between rooms) with decorative pencil-and-ink sketches in the same faded style as the existing ship and lantern drawings: things of a goblin mine and a pirate cove, such as mine carts on rails, pickaxes and lanterns, crates and barrels, gears and a goblin cannon, an anchor and coiled rope, a compass rose, rocks and stalagmites, faint sea waves. The sketches stay pale and light so the map stands out, and never touch or cross the map's walls. Keep the existing ship and lantern drawings. Keep the empty title scroll at the top centre exactly as it is, empty. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## dm2-v4-1.png (input DM2.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm2-v4-1.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. We are drawing a MAP: the whole sheet must look rich and finished, with no empty parchment. Redraw it in exactly the same style (warm parchment, dark brown ink, hand-drawn World of Warcraft cartography, the torn edge and gold corners of the frame) and keep every wall, room, corridor, walkway, the water and the ship of the map EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added inside them. Then fill every empty part of the parchment around the map (the corners, the left side, the bottom, the gaps between rooms) with decorative pencil-and-ink sketches in the same faded style as the existing ship and lantern drawings: things of a goblin mine and a pirate cove, such as mine carts on rails, pickaxes and lanterns, crates and barrels, gears and a goblin cannon, an anchor and coiled rope, a compass rose, rocks and stalagmites, faint sea waves. The sketches stay pale and light so the map stands out, and never touch or cross the map's walls. Keep the existing ship and lantern drawings. Keep a plain area at the top right corner (about the right sixth of the width, the top third of the height) light and simple, since a title scroll is laid there later. Remove the small ink chevrons in the tunnel and on the walkways. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## dm2-v4-2.png (input DM2.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm2-v4-2.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. We are drawing a MAP: the whole sheet must look rich and finished, with no empty parchment. Redraw it in exactly the same style (warm parchment, dark brown ink, hand-drawn World of Warcraft cartography, the torn edge and gold corners of the frame) and keep every wall, room, corridor, walkway, the water and the ship of the map EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added inside them. Then fill every empty part of the parchment around the map (the corners, the left side, the bottom, the gaps between rooms) with decorative pencil-and-ink sketches in the same faded style as the existing ship and lantern drawings: things of a goblin mine and a pirate cove, such as mine carts on rails, pickaxes and lanterns, crates and barrels, gears and a goblin cannon, an anchor and coiled rope, a compass rose, rocks and stalagmites, faint sea waves. The sketches stay pale and light so the map stands out, and never touch or cross the map's walls. Keep the existing ship and lantern drawings. Keep a plain area at the top right corner (about the right sixth of the width, the top third of the height) light and simple, since a title scroll is laid there later. Remove the small ink chevrons in the tunnel and on the walkways. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## Check (each output scaled to 1503x1002 and blended 50% over its input)

Outputs come back at 1536x1024 (dm2-v4-1: 1535x1025), not 1503x1002; scaled to 1503x1002 they overlay the input 1:1.

- **dm1-v4-1.png**: walls, rooms, the ring room, the water pool, the title scroll and the ship-and-lantern drawing all line up with the input, no doubled edges. Scroll kept empty. Margins filled: mine entrance with cart and rails, crates and barrels, pickaxes, lantern, gears, goblin cannon, crystals and stalagmites on the left; a gallows lantern and cart in the top middle; palms, sea arch, a small ship, compass rose, anchor, rope and crates on the right. No empty parchment left. Sketches are pale and stay off the walls. No text, numbers, arrows or markers.
- **dm1-v4-2.png**: geometry lines up 1:1 as in -1, scroll empty. Margins filled the same way (goblin with a mine cart, cannon, compass rose between the rooms, jetty, anchor, rope, small ship). Sketches are noticeably darker and busier than in -1, so the map stands out less. No text, arrows or markers.
- **dm2-v4-1.png**: cove outline, water, walkways, ship, tunnel and round foundry line up 1:1; the large ship-mast sketch at bottom right is kept. Chevrons in the tunnel and on the walkway are removed. Top-right sixth is left plain for the title scroll. Fill is lighter than in -2: mine entrance and cart top-left, crates, cannon, anchor, barrels along the bottom; a few modest plain patches remain (between the tunnel and the foundry, and right of the cove). No text, arrows or markers.
- **dm2-v4-2.png**: geometry lines up 1:1, chevrons removed, top-right corner kept plain. Fullest fill of the two: mine scene with carts and lanterns down the whole left side, crates and barrels under the tunnel, compass rose, goblin cannon, anchor and rope along the bottom, lanterns along the top edge. No empty areas left apart from the title corner. No text, arrows or markers.

## Used in the addon

`DM1.jpg` is dm1-v4-1 and `DM2.jpg` is dm2-v4-2, each scaled from 1536x1024 to 1503x1002 (Codex does not keep the size; scaled, the map overlays the input 1:1). The drawings they were made from are in `parchment/`, where `maps.py` quilts the edges from.

## Dark parchment (used in the addon since 2026-11-28)

DM1.jpg and DM2.jpg are dm1-dark-2 and dm2-dark-2 of the prompts below, scaled to 1503x1002, with the sketches outside a mask of the dungeon (made from the plain floor drawing) pulled to the sheet colour, 30% of their contrast left.

### Deadmines map, dark parchment test (light lines on dark brown)

Generator: Codex CLI 0.167.0-alpha.4.1 with its built-in image generation tool, on 2026-11-28. Command, run once per file from a folder holding the floor's jpg:

    codex exec --skip-git-repo-check --sandbox workspace-write -C . -i DM<n>.jpg -   (prompt on stdin)

Only input image: `tools/dungeonprep/maps/DM1.jpg` (floor 1) or `DM2.jpg` (floor 2) from branch feature/dungeon-map at 2d608f2, i.e. the filled v4 pictures, 1503x1002. Each file is one attempt.

## dm1-dark-1.png (input DM1.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm1-dark-1.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. Redraw it as the same hand-drawn World of Warcraft cartography, but on DARK parchment: a deep warm dark-brown sheet (around #1e150d to #2b1f14, the colour of dark leather or old dark paper, with a faint paper grain and slightly darker torn edges and the same gold corners), with every line and sketch drawn in light ink: pale parchment, cream and soft gold lines (around #e8d6ad and #c9a25a) instead of dark brown ink. The walkable floors of the rooms and corridors are a slightly lighter brown than the sheet so the map reads clearly, the water is a dark muted teal with light wave lines, the wooden walkways and the ship are light lines over dark wood. Keep every wall, room, corridor, walkway, the water, the ship and every decorative sketch EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added. The decorative sketches around the map stay faint (light lines at low contrast) so the map stands out. Keep the title scroll at the top centre, drawn in light lines and empty. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## dm1-dark-2.png (input DM1.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm1-dark-2.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. Redraw it as the same hand-drawn World of Warcraft cartography, but on DARK parchment: a deep warm dark-brown sheet (around #1e150d to #2b1f14, the colour of dark leather or old dark paper, with a faint paper grain and slightly darker torn edges and the same gold corners), with every line and sketch drawn in light ink: pale parchment, cream and soft gold lines (around #e8d6ad and #c9a25a) instead of dark brown ink. The walkable floors of the rooms and corridors are a slightly lighter brown than the sheet so the map reads clearly, the water is a dark muted teal with light wave lines, the wooden walkways and the ship are light lines over dark wood. Keep every wall, room, corridor, walkway, the water, the ship and every decorative sketch EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added. The decorative sketches around the map stay faint (light lines at low contrast) so the map stands out. Keep the title scroll at the top centre, drawn in light lines and empty. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## dm2-dark-1.png (input DM2.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm2-dark-1.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. Redraw it as the same hand-drawn World of Warcraft cartography, but on DARK parchment: a deep warm dark-brown sheet (around #1e150d to #2b1f14, the colour of dark leather or old dark paper, with a faint paper grain and slightly darker torn edges and the same gold corners), with every line and sketch drawn in light ink: pale parchment, cream and soft gold lines (around #e8d6ad and #c9a25a) instead of dark brown ink. The walkable floors of the rooms and corridors are a slightly lighter brown than the sheet so the map reads clearly, the water is a dark muted teal with light wave lines, the wooden walkways and the ship are light lines over dark wood. Keep every wall, room, corridor, walkway, the water, the ship and every decorative sketch EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added. The decorative sketches around the map stay faint (light lines at low contrast) so the map stands out. Keep the top right corner plain and simple. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## dm2-dark-2.png (input DM2.jpg)

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as dm2-dark-2.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
>
> The attached picture is one floor of a dungeon map for a game window. Redraw it as the same hand-drawn World of Warcraft cartography, but on DARK parchment: a deep warm dark-brown sheet (around #1e150d to #2b1f14, the colour of dark leather or old dark paper, with a faint paper grain and slightly darker torn edges and the same gold corners), with every line and sketch drawn in light ink: pale parchment, cream and soft gold lines (around #e8d6ad and #c9a25a) instead of dark brown ink. The walkable floors of the rooms and corridors are a slightly lighter brown than the sheet so the map reads clearly, the water is a dark muted teal with light wave lines, the wooden walkways and the ship are light lines over dark wood. Keep every wall, room, corridor, walkway, the water, the ship and every decorative sketch EXACTLY in place, same pixel positions and sizes, nothing moved, simplified or added. The decorative sketches around the map stay faint (light lines at low contrast) so the map stands out. Keep the top right corner plain and simple. NO text, NO letters, NO numbers, NO route line, NO arrows or chevrons, NO markers. Output size 1503x1002, the same framing as the input, so it overlays it 1:1.

## Check

Each output was scaled to 1503x1002 and compared with its input: a 50% blend by eye, and an edge-correlation search for the best x/y shift (±20 px).
Output sizes: dm1-dark-1 1519x1035, dm1-dark-2 1536x1024, dm2-dark-1 and dm2-dark-2 1534x1025.

- **dm1-dark-1.png**: does NOT overlay 1:1. The best match is about 8 px lower than the input and still weaker than the others, so walls show doubled in the blend. Dark warm-brown sheet, cream/gold lines, teal pool, title scroll empty. The margin sketches are bright cream lines, more prominent than "faint". No text, arrows or markers.
- **dm1-dark-2.png**: overlays 1:1 (best shift 0,0). Dark brown sheet with gold lines and a slightly lighter brown floor, dark teal pool, title scroll in light lines and empty. Sketches are gold and a bit dimmer than in -1, but still fairly strong. No text, arrows or markers. Best of floor 1.
- **dm2-dark-1.png**: overlays 1:1. Dark brown sheet, dark teal cove and foundry water with light wave lines, ship and walkways as light lines over dark wood. Top-right corner plain. Sketches medium contrast. No chevrons, text or markers.
- **dm2-dark-2.png**: overlays 1:1 (closest match of all four). Almost the same as -1, with slightly crisper light outlines on the cove walls, ship and walkways, so the map reads a little more clearly. Top-right corner plain. No chevrons, text or markers. Best of floor 2.

## Dimmed margins: dm1-dark-dim50/30.png, dm2-dark-dim50/30.png (no Codex, exact edit)

Made from dm1-dark-2.png and dm2-dark-2.png, so the eye goes to the dungeon and the route instead of the drawings around it. This is not a new generation: the map pixels are untouched, so the geometry stays exactly as in -2, and the output is 1503x1002.

How: the map mask comes from the original unfilled floor jpg (pre-v4 DM1/DM2.jpg). Dark ink pixels (luminance < 140) split the sheet; the largest light area is the empty parchment, and the large shapes not connected to it are the dungeon (walls, floors, water, ship, walkways) and the frame. On floor 1, the title scroll is kept too, and the hanging ship and lantern drawing counts as decoration. The mask is grown by 3 px and feathered by about 8 px. Outside the mask, every pixel is pulled toward the local sheet colour (40 px box blur): dim50 keeps 50% of the drawings' contrast, dim30 keeps 30%. The frame, gold corners, map and scroll stay at full strength.

## Washed sketches v2 (used since 2026-11-29)

The frame of the wash mask is now taken from the dark picture itself, so its torn edge, gold corners and the curled corner at the top right keep full light (Codex drew them a little off the old frame). `mask/DM1.png` and `mask/DM2.png` are the dungeon masks; `maps.py` lays the dungeon in whole past its soft edge, so the pool of floor 2 at the left edge no longer fades. The reusable prompt and steps for a new floor are in `STYLE.md`.
