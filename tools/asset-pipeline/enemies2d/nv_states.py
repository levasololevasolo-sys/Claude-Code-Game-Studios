"""State maps of the Navi stages (LairBoss nv_* states) and the wolf's Navi flank.

The game code sets these states (src/enemies/<kind>_boss.gd, wolf.gd); the drawn
registry maps each to an existing anim so the boss is never stuck on idle while
its stage runs. Imported by kinds_bosses.py, kinds_frost.py and navart/enemies.py
so a rebuild of any registry row keeps them. Checked by
tests/unit/enemies/drawn_boss_states_test.gd.
"""

NV_STATES = {
    "kikimora": {
        "nv_w": {
            "anim": "summon_w"
        },
        "nv_whirl": {
            "anim": "wave"
        },
        "nv_reeds": {
            "anim": "summon"
        },
        "nv_stuck": {
            "anim": "hang"
        },
        "open": {
            "anim": "idle"
        },
        "under": {
            "anim": "dive"
        },
        "ng_w": {
            "anim": "summon_w"
        },
        "ng_tide": {
            "anim": "roar"
        }
    },
    "likho": {
        "nv_w": {
            "anim": "summon_w"
        },
        "nv_leap": {
            "anim": "leap"
        },
        "ng_leap": {
            "anim": "leap"
        },
        "nv_gaze": {
            "anim": "gaze"
        },
        "nv_woe": {
            "anim": "woe"
        },
        "nv_sig": {
            "anim": "leap_w"
        },
        "nv_gap": {
            "anim": "land"
        },
        "ng_gap": {
            "anim": "land"
        },
        "ng_w": {
            "anim": "summon_w"
        },
        "ng_tide": {
            "anim": "roar"
        }
    },
    "morena": {
        "nv_w": {
            "anim": "summon_w"
        },
        "nv_breath": {
            "anim": "breath"
        },
        "nv_inhale": {
            "anim": "breath_w"
        },
        "nv_dive": {
            "anim": "dive"
        },
        "nv_rise": {
            "anim": "dive_w"
        },
        "nv_stuck": {
            "anim": "stuck",
            "after": "unstick"
        },
        "nv_glide": {
            "anim": "move"
        },
        "nv_glide_w": {
            "anim": "scythe_w"
        },
        "nv_mirror": {
            "anim": "mirror_w"
        },
        "nv_forest": {
            "anim": "summon"
        },
        "ng_w": {
            "anim": "summon_w"
        },
        "ng_tide": {
            "anim": "roar"
        },
        "lunge": {
            "anim": "scythe"
        }
    },
    "koschei": {
        "nv_w": {
            "anim": "summon_w"
        },
        "nv_dash_w": {
            "anim": "dash_w"
        },
        "nv_dash": {
            "anim": "dash"
        },
        "nv_dash_gap": {
            "anim": "idle"
        },
        "nv_tele": {
            "anim": "teleport"
        },
        "nv_volley": {
            "anim": "spears"
        },
        "nv_walls": {
            "anim": "summon"
        },
        "nv_egg": {
            "anim": "roar"
        },
        "nv_needle": {
            "anim": "roar"
        },
        "nv_mirror": {
            "anim": "mirror_w"
        },
        "nv_spent": {
            "anim": "stuck"
        },
        "nv_stagger": {
            "anim": "stuck"
        },
        "ng_w": {
            "anim": "summon_w"
        },
        "ng_tide": {
            "anim": "roar"
        },
        "nv_breath": {
            "anim": "breath"
        },
        "nv_inhale": {
            "anim": "breath_w"
        },
        "nv_dive": {
            "anim": "dive"
        },
        "nv_rise": {
            "anim": "dive_w"
        },
        "nv_stuck": {
            "anim": "stuck",
            "after": "unstick"
        },
        "nv_glide": {
            "anim": "move"
        },
        "nv_glide_w": {
            "anim": "scythe_w"
        },
        "nv_forest": {
            "anim": "summon"
        },
        "lunge": {
            "anim": "scythe"
        }
    },
    "gorynych": {
        "nv_w": {
            "anim": "summon_w"
        },
        "nv_triple": {
            "anim": "roar"
        },
        "nv_river": {
            "anim": "roar"
        },
        "nv_bridge": {
            "anim": "roar"
        },
        "ng_w": {
            "anim": "summon_w"
        },
        "ng_tide": {
            "anim": "roar"
        }
    },
    "wolf": {
        "flank": {
            "anim": "idle",
            "moving": "move"
        },
        "over": {
            "anim": "hop"
        },
        "land": {
            "anim": "idle"
        }
    }
}
