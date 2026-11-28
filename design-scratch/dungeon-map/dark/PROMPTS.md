# Deadmines map, dark parchment test (light lines on dark brown)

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

## v2 of dim30: dm1-dark-dim30-v2.png, dm2-dark-dim30-v2.png (owner's note of 2026-11-28)

Only the drawings around the map are dimmed; the sheet itself stays at full strength. In the first dim30, the gold corners and the curled page corner at the top right were partly dimmed, because Codex drew them a little differently from the original frame and the frame mask came from the original. v2 also keeps, taken from the dark picture itself:
- the torn edge (34 px band left/right, 30 px top/bottom);
- the page curl at the top right (150 x 110 px);
- the gold of the corners (strongly gold pixels, R>150, G>105, R-B>110, R+G+B>360, inside 150 x 130 px corner boxes).
The dungeon (floor 2's water circle included) and floor 1's title scroll were already kept.

dungeon-mask-DM1.png / dungeon-mask-DM2.png: the dungeon alone (plus the title scroll on floor 1), white = dungeon, grown by 4 px and feathered, 1503 x 1002 in the frame of DM1/DM2.jpg. They are for tools/dungeonprep/maps.py: its soft paste mask (FEATHER 56) fades the outer 56 px of the cropped drawing into the quilted parchment, and floor 2's water circle (frame x 64..296) lies in that band, so in the game its left side fades. Pasting with max(soft mask, this dungeon mask, cropped and scaled like the drawing) keeps the dungeon at full strength.
