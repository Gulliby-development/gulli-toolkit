# Module icons in the Gulli Hearth style (2026-12-02)

The icons of the hub list and the minimap buttons. The skin cuts them round and draws the gold rim itself (`S.IconBox`, `S.MapButton`), so the art has no frame.

Generator: Codex CLI image generation, one attempt per icon, run by `tools/icons/run.ps1` from `emblems.json`. Instruction before each prompt:

> Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as FILE. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.

With a module reference (`refs/<key>.png`, its CurseForge art):

> The attached image is this addon's large painted art. Keep its subject and palette, but simplify it as described below.

Without one, `style-ref.png` is attached with:

> The attached image is a style reference from the same addon family: match its painting style and warm palette, but draw the new subject described below.

## Prompt

Square fantasy RPG addon icon in a warm hearthside style, like a classic hand-painted World of Warcraft ability icon but fully original. Background: deep warm brown leather #17120E filling the whole square edge to edge, with a soft warm candle-light radial glow behind the emblem and a subtle paper grain. Centered: an original emblem of EMBLEM. It must read at 22 pixels on a round button: one or two large objects with a bold clear silhouette and strong light-dark contrast, very few small details, no scattered small items. The whole emblem fits inside a centered circle about 70% of the image width; nothing important near the edges or corners, because the icon is cut round. Painted with parchment cream #F4EDE2, warm gold #FFD100 highlights, muted bronze #A9824F and dark brown shadows, soft painterly shading. No frame, no border, no ring, no vignette edge. No text, no letters, no numbers, no game logos. No blue, no teal, no green.
