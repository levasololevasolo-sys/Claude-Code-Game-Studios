# Corridor camera and minimap (owner 2026-12-02)

Owner: «тут акцент нужно сделать на карте, впереди по факту не новая комната, а
сплошной коридор, но камера там прыгает страшно».

- `room-seams-all-locations.txt`: tests/integration/camera/room_seam_test.gd, 5
  locations x 6 levels, 2770 room seams walked both ways (side seams) or
  fallen / climbed (top and bottom seams). Old code: every seam moves the view
  up to 430 px in one frame. New code: at most 13 px beyond the hero's own step.
- `swamp-*.jpg`: the real game (`--cam-check`, xvfb, gl_compatibility), the
  hero running right through a passage of 3-4 link rooms; the minimap draws the
  passage as one room. `cam-check-log-seed*.txt`: worst frame move beyond the
  hero in the run, 13.6-16.6 px (gate 30).
