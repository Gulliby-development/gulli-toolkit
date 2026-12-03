# Dungeon Journal book: cover prompts

Generator: Codex CLI 0.167 (`codex.exe` of the ChatGPT plugin app server) with its built-in image generation tool, on 2026-11-30. One attempt per file, three runs side by side.

Command (run in `tools/dungeonprep/book/variants/`, the prompt file on stdin):

```sh
codex exec --skip-git-repo-check --sandbox workspace-write -C tools/dungeonprep/book/variants - < prompt-<n>.txt
```

The variants were the originals; `cover.jpg` here is the third one, toned down by `book_art.py`. They were, 1536x1024 (3:2, the landscape size nearest to 4:3 that the tool gives). Each prompt below is the whole text Codex got.

## cover-1.png

```text
Use your image generation tool to create exactly one image, landscape, 1536x1024 (3:2, the widest landscape size closest to 4:3 the tool offers), then copy the resulting PNG into the current directory as cover-1.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.

Image prompt:
Top-down flat scan of the closed front board of an old leather-bound tome, filling the whole frame edge to edge with no background and no perspective. Dark warm brown hand-tooled leather with visible grain, scuffs and soft wear, a row of pale waxed thread stitches running parallel to all four edges about 3% in from the edge, small aged brass corner fittings with engraved filigree on all four corners, a faint double tooled line border about 8% in from the edges. The whole centre (the inner 80% of the picture) is plain, even leather with no emblem, no title, no text, no clasp, no ornament, because a window will cover it. Even soft lighting from the top left, no strong shadows, no vignette, no letters, no watermark. Classic fantasy RPG interface art style, painterly but detailed, World of Warcraft Classic palette. Variant: plain worn leather; keep the tooled border very faint and simple.
```

## cover-2.png

```text
Use your image generation tool to create exactly one image, landscape, 1536x1024 (3:2, the widest landscape size closest to 4:3 the tool offers), then copy the resulting PNG into the current directory as cover-2.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.

Image prompt:
Top-down flat scan of the closed front board of an old leather-bound tome, filling the whole frame edge to edge with no background and no perspective. Dark warm brown hand-tooled leather with visible grain, scuffs and soft wear, a row of pale waxed thread stitches running parallel to all four edges about 3% in from the edge, small aged brass corner fittings with engraved filigree on all four corners, a faint double tooled line border about 8% in from the edges. The whole centre (the inner 80% of the picture) is plain, even leather with no emblem, no title, no text, no clasp, no ornament, because a window will cover it. Even soft lighting from the top left, no strong shadows, no vignette, no letters, no watermark. Classic fantasy RPG interface art style, painterly but detailed, World of Warcraft Classic palette. Variant: the tooled border is a set of fine, crisp, thin parallel tooled lines (still only near the edges), slightly more precise craftsmanship.
```

## cover-3.png

```text
Use your image generation tool to create exactly one image, landscape, 1536x1024 (3:2, the widest landscape size closest to 4:3 the tool offers), then copy the resulting PNG into the current directory as cover-3.png. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only.

Image prompt:
Top-down flat scan of the closed front board of an old leather-bound tome, filling the whole frame edge to edge with no background and no perspective. Dark warm brown hand-tooled leather with visible grain, scuffs and soft wear, a row of pale waxed thread stitches running parallel to all four edges about 3% in from the edge, small aged brass corner fittings with engraved filigree on all four corners, a faint double tooled line border about 8% in from the edges. The whole centre (the inner 80% of the picture) is plain, even leather with no emblem, no title, no text, no clasp, no ornament, because a window will cover it. Even soft lighting from the top left, no strong shadows, no vignette, no letters, no watermark. Classic fantasy RPG interface art style, painterly but detailed, World of Warcraft Classic palette. Variant: darker and older leather, deeper brown, more scuffs, rubbed edges and faded patina, the brass corners more tarnished.
```

## The bookmarks' cloth (ribbons/)

Same generator and command, on 2026-11-30, one attempt each; the prompts are `ribbons/prompt-1.txt` and `ribbons/prompt-2.txt`, whole. `ribbon-1.png` (pale silk grosgrain, the whole frame) is the cloth of `Art/Ribbon.tga`, made grey so `Book.lua` tints it per page tab; the gold cord of `ribbon-2.png` (one ribbon on black with a gold-thread hem) is the hem in `Art/RibbonTrim.tga`. `book_art.py` cuts both.

## The ornaments (ornaments/)

Same generator and command, on 2026-12-01, one attempt each; each prompt is `ornaments/prompt-<name>.txt`, whole. Five stand on a flat magenta ground (about 252, 3, 251) or, the flourish, on black, which `book_art.py` cuts away: `frame-boss.png` (the carved frame around a boss's model), `frame-plate.png` (the gilded frame of the title page's picture, cut into nine parts), `stud.png` (the brass button that closes the book), `clasp.png` (the clasp on the fore edge), `flourish.png` (the gold line beside a heading) and `paper.png` (the parchment grain on the pages).
