# Own maps from the Atlas overviews (owner's request of 2026-12-02)

`in/<KEY><n>-in.png` from `wowpeek.py inputs`, `style-ref.jpg` our look, `prompts/<KEY><n>.txt` the prompt.
For each floor, in a fresh folder holding only `<KEY><n>-in.png` and `style-ref.jpg`:

    codex exec --skip-git-repo-check --sandbox workspace-write -C . -i <KEY><n>-in.png -i style-ref.jpg - < prompt

Put every `<KEY><n>-out.png` into `out/`.
