# Застава structures and the чур-лампа from the PC, 2026-11-30

PC art d411727e (claude/local-art): kapishe_rod, lavka_ofenya, fx_meeting_lamp.

- `yard-kapishe.png`, `yard-lavka-ofenya.png`: `lobby` check (GREEN). The капище Рода
  behind Чур and Офеня's striped awning, cut by `navart/outpost.py`; placement was
  already in `assets/data/outpost.json` waiting for the webp.
- `lamp-lit.png`, `lamp-out.png`: `encounter` check (GREEN). The painted lamp
  (`navart/meeting_lamp.py`, lit / dying / out) replaces the drawn post.
  First run showed a white box: the texture was loaded inside `_draw` and freed
  before the frame rendered; the site now holds it.

Unit suite 2690/0.
