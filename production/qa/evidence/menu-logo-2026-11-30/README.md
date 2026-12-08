# Main menu: painted logo and key art (cloud order У1)

- `menu-main-continue.png`, `menu-main-empty.png`, `menu-slots.png`: the `menu`
  scenario check (GREEN), 2026-11-30, with `assets/art/ui/logo_chur.webp` and
  `assets/art/ui/keyart_menu.webp` in place.
- The logo is keyed off its magenta by `tools/asset-pipeline/navart/menu_art.py`
  (the same key and edge despill as the art drop, `prepare.key`), trimmed,
  lossless WebP. The key art is used as is: its left 60 % is painted dark for
  the menu, so it is not dimmed.
- Without the files the menu falls back to the title text
  (`game_title()`) over the dimmed village.
