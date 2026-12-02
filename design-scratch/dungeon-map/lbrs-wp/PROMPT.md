# LBRS from the WowPeek overview (owner's request of 2026-12-02)

Input per floor: `LBRSWP<n>-in.png` (a part of WowPeek's 3D overview `wp.png`, scaled up, on a flat dark sheet) and `style-ref.jpg` (our approved look).

Run from a folder holding only the two inputs:

    codex exec --skip-git-repo-check --sandbox workspace-write -C . -i LBRSWP<n>-in.png -i style-ref.jpg -   (prompt on stdin)

Prompt (FLOOR NOTE per floor below):

Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as LBRSWP<n>-out.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.
The first attached picture is one level of the dungeon Lower Blackrock Spire (World of Warcraft), seen from straight above as a rough 3D render (stone floors, orange lava, purple light, numbers and letters on it). The second attached picture shows the STYLE we want: a hand-drawn World of Warcraft dungeon map on dark parchment, a deep warm dark-brown sheet (#1e150d to #2b1f14) with every line in light ink, cream and soft gold (#e8d6ad, #c9a25a); walkable floors a slightly lighter brown than the sheet, with clear light outlines of walls.
Redraw the FIRST picture's level as such a map. Keep its layout: every room, hall, corridor, pillar, ramp and bridge in the same place, size and shape relative to each other, and the level in the middle of the image at the same place and size as in the first picture. Make it beautiful and readable: crisp wall outlines, stone floor texture inside rooms, pillars as drawn circles or squares, stairs and ramps drawn as steps, bridges and walkways drawn as planks or stone spans with railings, lava as dark glowing orange-red with light ink lines, the purple-lit parts as webbed or torch-lit areas drawn in light ink (no purple colour). FLOOR NOTE
Fill the whole sheet around the level, to every edge, with rich decorative sketches of Blackrock Spire in the same light-ink style, a little quieter than the map: orc war banners of the Blackrock clan, black dragons and dragon eggs, spider webs, lava falls, chains, spiked shields and axes, rough rock walls. No empty parchment, no frame, no border, no torn edge, no vignette.
NO text, NO letters, NO numbers, NO route line, NO arrows, NO markers anywhere. Output size 1536x1024, the same framing as the first picture.

FLOOR NOTE:
- 1: "This is the entrance level: the narrow passage at the far left is the way in. The orange part in the middle-left is a lava pool. The right part is a hall with four big round pillars."
- 2: "The orange-brown strips on the left are wooden walkways; the purple part at the top left is a webbed corner."
- 3: "A square hall with a pattern on its floor; the small rooms at the left are side chambers."
- 4: "The orange part at the top left is a lava pool with a bridge; the long hall at the top goes to the right; the bottom right is a webbed hall."
- 5: "Two parts: at the top a long narrow stone bridge from the left to a square chamber on the right; below, rooms joined by corridors. Draw the long bridge clearly as a bridge over a dark chasm."
