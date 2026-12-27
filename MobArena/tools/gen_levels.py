#!/usr/bin/env python3
"""Authoring tool: writes data/levels/level_NN.json.

The JSON files are what the game loads; edit them directly or edit this file
and re-run `python3 tools/gen_levels.py`. Every level is validated by the test
suite and played by the balance bot.
"""
import json
import math
import pathlib
import random

from stage_layouts import LADDER_LEVELS, apply_layouts, deepen_defense_lines

OUT = pathlib.Path(__file__).resolve().parent.parent / "data" / "levels"


def lane(*pts):
    return [[float(z), float(w)] for z, w in pts]


def wide(length, w=4.6):
    return lane((0, w), (length, w))


def mul(x, z, v, w=2.2, **kw):
    return dict(x=x, z=z, w=w, effects=[{"type": "multiply", "value": v}], **kw)


def gate(x, z, effects, w=2.2, **kw):
    return dict(x=x, z=z, w=w, effects=[{"type": t, "value": v} for t, v in effects], **kw)


def move(amp, speed, phase=0.0):
    return {"amp": amp, "speed": speed, "phase": phase}


def tower(x, z, hp, every=None, n=4, kind="imp", delay=3.0):
    t = {"x": x, "z": z, "hp": hp}
    if every:
        t["spawn"] = {"interval": every, "count": n, "type": kind, "delay": delay}
    return t


def wave(t, kind, count, x=0.0, z=None):
    w = {"t": t, "type": kind, "count": count, "x": x}
    if z is not None:
        w["z"] = z
    return w


def wall(x, z, w, d=0.6, **kw):
    return dict(kind="wall", x=x, z=z, w=w, d=d, **kw)


def post(x, z, r=0.55, **kw):
    return dict(kind="post", x=x, z=z, r=r, **kw)


def rotor(x, z, length=1.6, speed=1.2, arms=2, **kw):
    return dict(kind="rotor", x=x, z=z, len=length, speed=speed, arms=arms, **kw)


def spikes(x, z, w, d, dps=3.0):
    return dict(kind="spikes", x=x, z=z, w=w, d=d, dps=dps)


def pad(x, z, w=1.6, d=1.4):
    return dict(kind="speed", x=x, z=z, w=w, d=d)


def turret(x, z, hp=20, rng=3.5, interval=0.8, splash=0.0):
    return dict(x=x, z=z, hp=hp, range=rng, interval=interval, splash=splash)


def level(n, ar, en, theme, length, lane_pts, towers, gates=(), obstacles=(), turrets=(), waves=(),
          player_hp=60, mode="siege", boss=None, enemy_power=1.0, hint_ar="", hint_en="", **kw):
    d = dict(id=n, name_ar=ar, name_en=en, theme=theme, mode=mode, length=float(length), lane=lane_pts,
             player_hp=player_hp, enemy_power=enemy_power, towers=list(towers), gates=list(gates),
             obstacles=list(obstacles), turrets=list(turrets), waves=list(waves))
    if boss:
        d["boss"] = boss
    if hint_ar:
        d["hint_ar"], d["hint_en"] = hint_ar, hint_en
    d.update(kw)
    return d


LEVELS = [
    level(1, "الدفعة الأولى", "First Surge", "oasis", 22, wide(22),
          [tower(0, 20, 60, every=3.2, n=4, delay=4.0)],
          gates=[mul(0, 8, 2, w=2.8)],
          hint_ar="اضغط مطوّلاً للإطلاق واسحب لتحريك المدفع", hint_en="Hold to fire, drag to steer"),
    level(2, "البوابتان", "Twin Arches", "oasis", 22, wide(22),
          [tower(0, 20, 130, every=2.8, n=5, delay=3.0)],
          gates=[mul(-2.0, 8, 2), mul(2.0, 8, 3, w=1.6)],
          hint_ar="البوابة الأضيق تعطي أكثر", hint_en="The narrow gate pays more"),
    level(3, "برجان", "Two Towers", "oasis", 24, wide(24),
          [tower(-2.4, 22, 90, every=3.0, n=4), tower(2.4, 22, 90, every=3.0, n=4, delay=4.5)],
          gates=[gate(-2.2, 7, [("add", 8)]), mul(2.2, 9, 2), mul(0, 15, 2, w=2.0)],
          hint_ar="بوابة + تمنح جنوداً ثم تُعيد الشحن", hint_en="+ gates grant soldiers, then recharge"),
    level(4, "القوس المتحرك", "Drifting Arch", "dunes", 24, wide(24),
          [tower(0, 22, 200, every=2.4, n=6)],
          gates=[mul(0, 9, 3, w=1.8, move=move(2.4, 1.1)), mul(0, 15, 2, w=2.6)]),
    level(5, "الجدار الأوسط", "The Divide", "dunes", 25, wide(25),
          [tower(0, 23, 220, every=2.3, n=6)],
          gates=[mul(-2.4, 9, 4, w=1.8), gate(2.4, 9, [("add", 12)]), mul(0, 18, 2)],
          obstacles=[wall(0, 10, 0.6, 5.0)],
          waves=[wave(10, "brute", 3)], hint_ar="اختر الممر بعناية", hint_en="Pick your lane"),
    level(6, "الجسر الضيق", "Narrow Span", "canyon", 26, lane((0, 4.6), (8, 4.6), (11, 1.8), (17, 1.8), (20, 4.2), (26, 4.2)),
          [tower(0, 24, 240, every=2.2, n=6)],
          gates=[mul(0, 7, 2, w=2.4), mul(0, 13.5, 3, w=3.0)],
          waves=[wave(6, "imp", 24, z=17.0), wave(16, "brute", 4)], player_hp=60),
    level(7, "الصخرة الحية", "Living Rock", "canyon", 26, wide(26),
          [tower(-2.0, 24, 160, every=2.6, n=5), tower(2.0, 24, 160, every=2.6, n=5, delay=4.0)],
          gates=[mul(-2.0, 9, 3, w=1.8), mul(2.0, 9, 3, w=1.8), mul(0, 14, 2)],
          waves=[wave(8, "golem", 1), wave(20, "golem", 2)],
          hint_ar="حرر البطل عند امتلاء العداد", hint_en="Release your champion when charged"),
    level(8, "سيد الرماد", "The Ash Warlord", "night", 27, wide(27),
          [tower(0, 26, 180, every=3.0, n=5)],
          gates=[mul(-2.2, 8, 3), mul(2.2, 8, 3, move=move(1.0, 1.5)), mul(0, 13, 2)],
          boss={"type": "warlord", "z": 21.0, "hp_mult": 1.0}, mode="boss", player_hp=80),
    level(9, "الفخ الأحمر", "Red Snare", "dunes", 26, wide(26),
          [tower(0, 24, 300, every=2.2, n=7)],
          gates=[gate(-2.2, 8, [("subtract", 40)]), mul(1.8, 8, 2, w=2.4),
                 mul(-2.2, 12, 5, w=1.6), gate(1.8, 16, [("divide", 3)], w=2.0), mul(-0.5, 18, 2)],
          waves=[wave(12, "brute", 4)], hint_ar="البوابات الحمراء تقلل جيشك", hint_en="Red gates shrink your army"),
    level(10, "الرحى الدوارة", "Spinning Mill", "canyon", 26, wide(26),
          [tower(-2.2, 24, 180, every=2.6, n=5), tower(2.2, 24, 180, every=2.6, n=5, delay=4)],
          gates=[mul(0, 7, 3, w=2.0), mul(-2.6, 17, 2), mul(2.6, 17, 2)],
          obstacles=[rotor(0, 12, length=2.2, speed=1.3, arms=2)],
          waves=[wave(14, "sprinter", 12)]),
    level(11, "حقل الأشواك", "Thorn Fields", "night", 27, wide(27),
          [tower(0, 25, 320, every=2.2, n=7)],
          gates=[mul(-2.8, 7, 3, w=1.6), mul(2.8, 7, 3, w=1.6), mul(0, 16, 3, w=1.6)],
          obstacles=[spikes(0, 10, 3.2, 3.0), spikes(-3.2, 17, 2.4, 2.0), spikes(3.2, 17, 2.4, 2.0)],
          waves=[wave(9, "brute", 4), wave(18, "golem", 1)]),
    level(12, "كنز الواحة", "Oasis Treasure", "oasis", 24, wide(24, 4.8),
          [tower(0, 21, 100000)],
          gates=[mul(-2.4, 7, 2, move=move(1.0, 1.4)), mul(2.4, 9, 3, move=move(1.0, 1.9)),
                 gate(0, 13, [("add", 15)]), mul(0, 17, 2, w=3.0)],
          mode="bonus", duration=22.0, hint_ar="أوصل أكبر عدد إلى الصندوق", hint_en="Get as many as you can to the chest"),
    level(13, "أبراج الرصد", "Watch Spires", "dunes", 27, wide(27),
          [tower(0, 25, 300, every=2.2, n=7)],
          gates=[mul(-2.4, 8, 3, w=2.0), mul(2.4, 8, 3, w=2.0), mul(0, 18, 2)],
          turrets=[turret(-3.4, 14, hp=25), turret(3.4, 14, hp=25)],
          waves=[wave(10, "brute", 6), wave(22, "golem", 1)], player_hp=70),
    level(14, "بوابة الحرس", "Guard Gate", "canyon", 27, lane((0, 4.6), (10, 4.6), (13, 3.0), (27, 3.6)),
          [tower(0, 25, 340, every=2.0, n=7)],
          gates=[gate(-2.3, 8, [("transform", "guardian")], w=2.0), mul(2.0, 8, 3, w=1.8), mul(0, 15, 3, w=2.4)],
          waves=[wave(8, "golem", 1), wave(18, "brute", 8)],
          hint_ar="الحرس أبطأ لكنه أقوى", hint_en="Guards are slower but tougher"),
    level(15, "ريح العدّائين", "Runner's Gale", "dunes", 28, wide(28),
          [tower(-2.5, 26, 180, every=1.8, n=5, kind="sprinter"), tower(2.5, 26, 180, every=1.8, n=5, kind="sprinter", delay=4)],
          gates=[mul(-2.2, 9, 3, move=move(1.2, 1.2)), mul(2.2, 13, 3, move=move(1.2, 1.6, 2.0))],
          obstacles=[pad(-2.2, 5), pad(2.2, 5), wall(0, 16, 1.6)]),
    level(16, "الحارس القرمزي", "Crimson Keeper", "night", 28, wide(28),
          [tower(-2.8, 26, 160, every=2.8, n=5), tower(2.8, 26, 160, every=2.8, n=5, delay=4.5)],
          gates=[mul(-2.4, 8, 3), mul(2.4, 8, 3), mul(0, 13, 2, move=move(2.0, 1.0))],
          boss={"type": "warlord", "z": 21.0, "hp_mult": 1.6}, mode="boss", player_hp=90,
          waves=[wave(12, "golem", 1, x=-2.0)]),
    level(17, "لهب الوادي", "Valley Flame", "canyon", 28, wide(28),
          [tower(0, 26, 450, every=2.0, n=8)],
          gates=[gate(-2.4, 8, [("multiply", 2), ("fire", 1)]), gate(2.4, 8, [("multiply", 3)], w=1.8),
                 gate(0, 17, [("multiply", 2), ("haste", 1)], w=2.6)],
          waves=[wave(8, "brute", 8), wave(16, "golem", 2), wave(24, "brute", 8)], player_hp=70),
    level(18, "غابة الأعمدة", "Pillar Grove", "oasis", 29, wide(29),
          [tower(0, 27, 420, every=2.0, n=8)],
          gates=[mul(0, 6, 2), mul(-2.8, 15, 3, w=1.8), mul(2.8, 15, 3, w=1.8), mul(0, 21, 2)],
          obstacles=[post(-2, 9), post(0, 10.5), post(2, 9), post(-1, 12.5), post(1, 12.5),
                     post(-3, 19), post(3, 19), post(0, 18)],
          waves=[wave(14, "golem", 1), wave(20, "sprinter", 16)], player_hp=70),
    level(19, "رماة الظل", "Shade Slingers", "night", 29, wide(29),
          [tower(-2.2, 27, 240, every=2.4, n=4, kind="hexer"), tower(2.2, 27, 240, every=2.4, n=6, delay=4)],
          gates=[gate(-2.2, 8, [("multiply", 3), ("shield", 1)], w=2.0), mul(2.2, 8, 4, w=1.4), mul(0, 16, 2)],
          obstacles=[wall(-2.5, 14, 1.8), wall(2.5, 14, 1.8)],
          waves=[wave(10, "brute", 6), wave(22, "golem", 2)], player_hp=70, enemy_power=1.1),
    level(20, "الأبواب المنزلقة", "Sliding Doors", "canyon", 30, wide(30),
          [tower(0, 28, 500, every=2.0, n=8)],
          gates=[mul(0, 7, 3, w=2.0, move=move(2.6, 0.9)), mul(0, 16, 3, w=2.0, move=move(2.6, 1.3, 3.0)),
                 mul(0, 23, 2, w=3.0)],
          obstacles=[wall(0, 11, 3.2, move=move(2.6, 1.2)), wall(0, 20, 3.0, move=move(2.6, 1.7, 1.5))],
          waves=[wave(9, "golem", 1), wave(20, "brute", 10)], player_hp=70, enemy_power=1.1),
    level(21, "الحصن الثلاثي", "Triple Bastion", "dunes", 30, wide(30, 4.8),
          [tower(-3.2, 27, 220, every=2.6, n=5), tower(0, 28, 260, every=2.2, n=4, kind="brute", delay=6),
           tower(3.2, 27, 220, every=2.6, n=5, delay=4)],
          gates=[mul(-3.0, 9, 4, w=1.6), mul(0, 9, 2, w=2.0), mul(3.0, 9, 4, w=1.6), mul(0, 18, 3, w=2.0)],
          obstacles=[wall(-1.5, 12, 0.5, 4.0), wall(1.5, 12, 0.5, 4.0)],
          turrets=[turret(0, 22, hp=40, splash=0.8, interval=1.2)], player_hp=80, enemy_power=1.15),
    level(22, "المرآة الحمراء", "Red Mirror", "night", 30, wide(30),
          [tower(0, 28, 420, every=2.4, n=4, delay=5)],
          gates=[mul(-2.4, 9, 3), mul(2.4, 9, 3), mul(0, 14, 3, w=1.6),
                 gate(-2.4, 20, [("multiply", 2)], team=1), gate(2.4, 20, [("multiply", 2)], team=1)],
          waves=[wave(12, "golem", 2), wave(26, "golem", 2)], player_hp=80, enemy_power=1.1,
          hint_ar="بوابات العدو تضاعف جنوده", hint_en="Enemy gates multiply the foe"),
    level(23, "نصل العاصفة", "Storm Blades", "canyon", 30, lane((0, 4.6), (9, 4.6), (13, 3.4), (30, 4.4)),
          [tower(0, 28, 480, every=2.0, n=8)],
          gates=[mul(0, 7, 4, w=2.0), mul(-2.0, 17, 3), mul(2.0, 17, 3), mul(0, 23, 2)],
          obstacles=[rotor(-1.7, 13, length=1.4, speed=1.8, arms=1, lethal=True),
                     rotor(1.7, 13, length=1.4, speed=-1.8, arms=1, lethal=True),
                     rotor(0, 20, length=1.6, speed=1.0, arms=2)],
          waves=[wave(10, "brute", 8), wave(18, "golem", 2), wave(26, "sprinter", 20)], player_hp=80, enemy_power=1.15),
    level(24, "قلعة الفجر المظلم", "The Dark Dawn Keep", "night", 32, wide(32, 4.8),
          [tower(-3.0, 30, 300, every=2.6, n=6), tower(3.0, 30, 300, every=2.6, n=4, kind="brute", delay=5)],
          gates=[mul(-2.8, 8, 4, w=1.6), mul(2.8, 8, 4, w=1.6), gate(0, 12, [("multiply", 2), ("fire", 1)], w=2.4),
                 mul(0, 18, 3, w=1.8, move=move(2.6, 1.2))],
          obstacles=[post(-1.6, 15), post(1.6, 15), rotor(0, 22, length=2.0, speed=0.9)],
          turrets=[turret(-4.2, 20, hp=30), turret(4.2, 20, hp=30)],
          boss={"type": "warlord", "z": 26.0, "hp_mult": 2.4}, mode="boss", player_hp=110, enemy_power=1.15,
          waves=[wave(14, "golem", 2), wave(30, "brute", 12)]),
]


# Worlds three: the Ember Peaks (volcano) and the Crystal Realm. Built from
# a compact recipe so each keeps its own shape.
def fantasy(n, ar, en, theme, towers, gates, obstacles=(), **kw):
    length = max(t["z"] for t in towers) + 2
    LEVELS.append(level(n, ar, en, theme, length, wide(length, kw.pop("w", 4.8)), towers,
                        gates=list(gates), obstacles=list(obstacles), **kw))


fantasy(25, "بوابة الجحيم", "Hellgate", "volcano", [tower(0, 28, 520, every=2.2, n=8)],
        [mul(-2.4, 8, 3), mul(2.4, 10, 3), mul(0, 17, 3, move=move(2.4, 1.1))],
        [pad(0, 5), rotor(0, 13, length=2.0, speed=1.0)], waves=[wave(10, "golem", 1)], player_hp=90, enemy_power=1.1)
fantasy(26, "أنهار الحمم", "Lava Rivers", "volcano", [tower(-2.6, 27, 260, every=2.4, n=6), tower(2.6, 27, 260, every=2.4, n=6, delay=5)],
        [mul(-2.6, 8, 4, w=1.6), mul(2.6, 8, 4, w=1.6), gate(0, 17, [("multiply", 2), ("fire", 1)], w=2.6)],
        [wall(0, 11, 1.6, 4.0)], waves=[wave(12, "brute", 8), wave(24, "golem", 1)], player_hp=90, enemy_power=1.1)
fantasy(27, "مطارق النار", "Fire Hammers", "volcano", [tower(0, 29, 560, every=2.2, n=8)],
        [mul(0, 6, 3, w=2.6), mul(-2.4, 16, 3), mul(2.4, 16, 3)],
        [rotor(-2.0, 11, length=1.6, speed=1.6, arms=1, lethal=True), rotor(2.0, 11, length=1.6, speed=-1.6, arms=1, lethal=True),
         rotor(0, 22, length=2.4, speed=0.9)], turrets=[turret(-4.2, 21, hp=34)], player_hp=90, enemy_power=1.1)
fantasy(28, "جيش الرماد", "Army of Ash", "volcano", [tower(-3.0, 28, 240, every=2.6, n=5, kind="brute"), tower(3.0, 28, 240, every=2.4, n=6)],
        [mul(-2.4, 9, 3), mul(2.4, 9, 3), mul(0, 15, 4, w=1.6), mul(0, 22, 2, w=3.0)],
        waves=[wave(9, "golem", 1), wave(19, "golem", 2), wave(29, "brute", 10)], player_hp=100, enemy_power=1.15)
fantasy(29, "فوهة البركان", "The Crater", "volcano", [tower(0, 29, 600, every=2.0, n=8)],
        [mul(-2.6, 7, 3, move=move(1.2, 1.3)), mul(2.6, 7, 3, move=move(1.2, 1.3, 3.0)), mul(0, 19, 3, w=2.2)],
        [post(-2, 11), post(0, 12.5), post(2, 11), wall(0, 15, 2.4, move=move(2.6, 1.0))],
        turrets=[turret(4.2, 22, hp=36)], waves=[wave(14, "golem", 2)], player_hp=100, enemy_power=1.15)
fantasy(30, "سيد اللهب", "Lord of Flame", "volcano", [tower(-3.0, 30, 300, every=2.8, n=5), tower(3.0, 30, 300, every=2.8, n=5, delay=5)],
        [mul(-2.6, 8, 4, w=1.8), mul(2.6, 8, 4, w=1.8), mul(0, 14, 3, w=2.0), gate(0, 20, [("multiply", 2), ("fire", 1)], w=2.6)],
        boss={"type": "warlord", "z": 26.0, "hp_mult": 2.4}, mode="boss", player_hp=130, enemy_power=1.15,
        waves=[wave(15, "golem", 2)])
fantasy(31, "مملكة البلور", "Crystal Kingdom", "crystal", [tower(0, 28, 540, every=2.2, n=8)],
        [mul(0, 7, 4, w=2.0), mul(-2.8, 15, 3, w=1.8, move=move(1.0, 1.4)), mul(2.8, 15, 3, w=1.8, move=move(1.0, 1.4, 3.0)),
         gate(0, 21, [("multiply", 2), ("shield", 1)], w=2.4)],
        [pad(-2.4, 10), pad(2.4, 10)], waves=[wave(11, "golem", 1)], player_hp=100, enemy_power=1.1)
fantasy(32, "مرايا السحر", "Spell Mirrors", "crystal", [tower(-2.6, 27, 270, every=2.6, n=5, kind="hexer"), tower(2.6, 27, 270, every=2.4, n=6)],
        [mul(-2.6, 8, 3), mul(2.6, 8, 3), mul(0, 13, 3, w=1.8), gate(0, 20, [("multiply", 2)], team=1, w=1.8)],
        [wall(-3.4, 16, 1.8), wall(3.4, 16, 1.8)], waves=[wave(12, "golem", 2)], player_hp=100, enemy_power=1.1)
fantasy(33, "دوامة النجوم", "Star Vortex", "crystal", [tower(0, 30, 620, every=2.0, n=8)],
        [mul(-2.6, 7, 3), mul(2.6, 7, 3), mul(0, 16, 3, w=2.0, move=move(2.6, 1.2)), mul(0, 24, 2, w=3.0)],
        [rotor(-2.0, 12, length=1.8, speed=1.3), rotor(2.0, 12, length=1.8, speed=-1.3), rotor(0, 20, length=2.2, speed=1.0, arms=2)],
        waves=[wave(10, "brute", 8), wave(22, "golem", 2)], player_hp=100, enemy_power=1.15)
fantasy(34, "الحصون العائمة", "Floating Bastions", "crystal",
        [tower(-3.2, 28, 230, every=2.8, n=5), tower(0, 29, 270, every=2.4, n=4, kind="brute", delay=6), tower(3.2, 28, 230, every=2.8, n=5, delay=4)],
        [mul(-3.0, 9, 4, w=1.6), mul(0, 9, 3, w=1.8), mul(3.0, 9, 4, w=1.6), mul(0, 19, 3, w=2.4)],
        turrets=[turret(0, 23, hp=40, splash=0.8, interval=1.2)], waves=[wave(16, "golem", 2)], player_hp=110, enemy_power=1.15)
fantasy(35, "حارس الأبدية", "Eternal Guard", "crystal", [tower(0, 30, 660, every=2.0, n=8)],
        [mul(0, 7, 3, w=2.0, move=move(2.6, 1.0)), mul(-2.4, 14, 3), mul(2.4, 14, 3), mul(0, 23, 2, w=3.2)],
        [wall(0, 11, 2.8, move=move(2.6, 1.4)), wall(0, 19, 2.6, move=move(2.6, 1.7, 1.5))],
        turrets=[turret(-4.2, 22, hp=36), turret(4.2, 22, hp=36)], waves=[wave(12, "golem", 2), wave(24, "golem", 2)],
        player_hp=110, enemy_power=1.15)
fantasy(36, "عرش الأساطير", "Throne of Legends", "crystal", [tower(-3.0, 31, 330, every=2.8, n=5), tower(3.0, 31, 330, every=2.8, n=5, kind="brute", delay=6)],
        [mul(-2.8, 8, 4, w=1.8), mul(2.8, 8, 4, w=1.8), gate(0, 13, [("multiply", 3), ("fire", 1)], w=2.4), mul(0, 21, 3, w=2.0, move=move(2.6, 1.1))],
        boss={"type": "warlord", "z": 27.0, "hp_mult": 2.8}, mode="boss", player_hp=140, enemy_power=1.15,
        waves=[wave(14, "golem", 2), wave(30, "golem", 2)])


# Difficulty curve. Level layouts above describe shape and relative strength;
# these factors set absolute strength and were tuned with tests/balance.gd.
def curve(n: int):
    # Past level 24 the growth slows to a gentle slope.
    k = min(n - 1, 23) / 23.0 + max(0, n - 24) * 0.006
    return {
        "tower_hp": 3.0 + 6.0 * k,
        "spawn": 2.0 + 3.5 * k,
        "waves": 1.2 + 2.3 * k,
    }


def scaled(d: dict) -> dict:
    d = json.loads(json.dumps(d))
    if d["mode"] == "bonus":
        return d
    c = curve(d["id"])
    for t in d["towers"]:
        t["hp"] = int(round(t["hp"] * c["tower_hp"] / 10.0) * 10)
        if "spawn" in t:
            sp = t["spawn"]
            f = c["spawn"]
            if sp["type"] == "brute":
                f = 1.0 + (f - 1.0) * 0.5
            sp["count"] = int(round(sp["count"] * f))
    for w in d["waves"]:
        w["count"] = max(1, int(round(w["count"] * c["waves"])))
    # From level 4 on, runners periodically break in from alternating flanks so
    # the cannon has to move to defend.
    n = min(d["id"], 24)
    if d["id"] >= 4:
        for i in range(10):
            z = d["length"] * 0.45
            half = min(p[1] for p in d["lane"] if p[0] <= z)
            x = (half - 0.7) * (1 if i % 2 else -1)
            count = int(round(4 + n * 0.55 + i))
            d["waves"].append(wave(7.0 + i * 8.0, "sprinter", count, x=round(x, 2), z=round(z, 1)))
            if n >= 9 and i % 3 == 2:
                d["waves"].append(wave(9.0 + i * 8.0, "brute", 2 + n // 5, x=round(-x, 2), z=round(z + 2.0, 1)))
    return d


def crate(x, z, hp, reward="soldiers", value=20):
    return dict(x=x, z=z, hp=hp, reward=reward, value=value)


# Extra content layered on the hand-shaped levels: breakable reward crates,
# exploding bombers and summoners.
CRATES = {
    3: [crate(0, 11, 12, "soldiers", 20)],
    5: [crate(2.6, 14, 25, "charge", 0)],
    7: [crate(-3.4, 12, 30, "soldiers", 40)],
    9: [crate(3.4, 12, 40, "fever", 0)],
    11: [crate(0, 21, 50, "heal", 25)],
    13: [crate(0, 12, 60, "soldiers", 60)],
    15: [crate(0, 21, 50, "fever", 0)],
    17: [crate(0, 12, 70, "charge", 0)],
    19: [crate(0, 12, 80, "heal", 30)],
    21: [crate(-3.6, 15, 60, "soldiers", 80), crate(3.6, 15, 60, "fever", 0)],
    23: [crate(3.4, 10, 90, "soldiers", 100)],
    24: [crate(-3.6, 12, 90, "charge", 0), crate(3.6, 12, 90, "heal", 40)],
}
CRATES.update({
    26: [crate(0, 13, 90, "soldiers", 100)],
    28: [crate(-3.6, 13, 90, "fever", 0), crate(3.6, 13, 90, "heal", 40)],
    31: [crate(0, 12, 90, "charge", 0)],
    33: [crate(3.6, 10, 90, "soldiers", 120)],
    35: [crate(-3.6, 9, 90, "charge", 0)],
})
BOMBER_LEVELS = [27, 29, 32, 34, 36, 6, 9, 11, 14, 16, 18, 19, 21, 22, 23, 24]
SUMMONER_LEVELS = [30, 33, 36, 10, 13, 15, 17, 20, 22, 24]


def enrich(d: dict) -> dict:
    n = d["id"]
    if n in CRATES:
        d["crates"] = CRATES[n]
    elif d["mode"] != "bonus" and n > 1:
        # Every road has an unlock pad to shoot open, alternating sides.
        reward, value = [("soldiers", 30 + n * 2), ("charge", 0), ("fever", 0), ("heal", 30)][n % 4]
        d["crates"] = [crate(3.2 if n % 2 else -3.2, 9.0, 12 + min(n, 40), reward, value)]
    far = d["length"] - 5.0
    if n in BOMBER_LEVELS:
        for i, t in enumerate([6.0, 17.0, 30.0, 44.0, 60.0]):
            d["waves"].append(wave(t, "bomber", 2 + n // 8, x=(-1.8 if i % 2 else 1.8), z=round(d["length"] * 0.6, 1)))
    if n in SUMMONER_LEVELS:
        d["waves"].append(wave(5.0, "summoner", 1, x=-2.6, z=far))
        d["waves"].append(wave(24.0, "summoner", 1, x=2.6, z=far))
    return d


# The cannon fires pairs of soldiers, so the enemy side is scaled up to match:
# bigger hordes and sturdier keeps read as a real clash of crowds.
def swarm(d: dict) -> dict:
    if d["mode"] == "bonus":
        return d
    for t in d["towers"]:
        t["hp"] = int(t["hp"] * 2)
        if "spawn" in t:
            t["spawn"]["count"] = int(round(t["spawn"]["count"] * 1.8))
    for w in d["waves"]:
        if w["type"] in ("imp", "sprinter", "brute"):
            w["count"] = int(round(w["count"] * 1.6))
    for t in d.get("turrets", []):
        t["hp"] = int(t["hp"] * 1.6)
    for c in d.get("crates", []):
        c = c
        c["hp"] = int(c["hp"] * 2)
    if "boss" in d:
        d["boss"]["hp_mult"] = round(d["boss"].get("hp_mult", 1.0) * 1.8, 2)
    return d


# The war got harder: larger hordes, tougher keeps, and heavy assault squads
# that march on the cannon. Bosses have their own powers.
BOSS_KINDS = {8: "warlord", 16: "necro", 24: "dragon", 30: "necro", 36: "dragon"}


def siege(d: dict) -> dict:
    n = d["id"]
    if d["mode"] == "bonus" or n < 3:
        return d
    hard = min(n, 24) / 24.0
    for t in d["towers"]:
        t["hp"] = int(round(t["hp"] * (1.0 + 0.25 * hard) / 10.0) * 10)
        if "spawn" in t:
            t["spawn"]["count"] = int(round(t["spawn"]["count"] * (1.0 + 0.45 * hard)))
    for w in d["waves"]:
        if w["type"] in ("imp", "sprinter", "brute"):
            w["count"] = int(round(w["count"] * (1.0 + 0.5 * hard)))
    if n >= 6:
        for i, t in enumerate([20.0, 38.0, 56.0]):
            x = [-2.0, 2.0, 0.0][i]
            d["waves"].append(wave(t, "golem", 1 + n // 14, x=x, z=round(d["length"] * 0.55, 1)))
            d["waves"].append(wave(t + 4.0, "sprinter", 8 + n // 2, x=-x, z=round(d["length"] * 0.4, 1)))
    if "boss" in d:
        d["boss"]["kind"] = BOSS_KINDS.get(n, "warlord")
        d["boss"]["hp_mult"] = round(d["boss"]["hp_mult"] * 1.3, 2)
    return d


def pipe(x, z, to_x, to_z, w=1.5):
    return dict(kind="pipe", x=x, z=z, to_x=to_x, to_z=to_z, w=w)


PIPE_LEVELS = (7, 10, 14, 18, 22, 26, 29, 32, 35)


def pipes(d: dict) -> dict:
    n = d["id"]
    if n in PIPE_LEVELS:
        side = 1 if n % 2 else -1
        d["obstacles"].append(pipe(3.1 * side, 6.0, -2.0 * side, round(d["length"] * 0.66, 1)))
    return d


THEMES = ["oasis", "beach", "night", "dunes", "canyon", "volcano", "crystal"]
# Meadow, beach, snow, desert and sea bridge, so no two neighbours look alike.
WORLDS = ["oasis", "beach", "night", "dunes", "canyon"]


def mirrored(src: dict, n: int) -> dict:
    """A harder, mirrored remix of an earlier level in another world."""
    d = json.loads(json.dumps(src))
    d["id"] = n
    d["theme"] = THEMES[n % len(THEMES)]
    d["name_ar"] = src["name_ar"] + " ٢"
    d["name_en"] = src["name_en"] + " II"
    for group in ("towers", "gates", "obstacles", "turrets", "waves", "initial", "crates"):
        for item in d.get(group, []):
            for key in ("x", "to_x"):
                if key in item:
                    item[key] = -item[key]
    for t in d["towers"]:
        t["hp"] = int(round(t["hp"] * 1.08 / 10.0) * 10)
    # A legion on the road plus spinning blades would be a wall, not a fight.
    for o in d["obstacles"]:
        o.pop("lethal", None)
    if n % 3 == 0 and not any(o["kind"] == "pipe" for o in d["obstacles"]):
        d["obstacles"].append(pipe(-3.1, 6.0, 2.0, round(d["length"] * 0.66, 1)))
    return d


def widen_gates(d: dict) -> dict:
    """Broad banner gates like the genre's, without overlapping a neighbour."""
    gates = d.get("gates", [])
    half = min(p[1] for p in d["lane"])
    old = [(g["x"], g["z"], g.get("w", 2.2)) for g in gates]
    for i, g in enumerate(gates):
        if g.get("move"):
            continue
        w = old[i][2]
        room = min(w * 1.75, 2.0 * (half - abs(g["x"]) - 0.05))
        for j, (x, z, _) in enumerate(old):
            if j != i and abs(z - g["z"]) < 1.0:
                room = min(room, abs(x - g["x"]) - 0.1)
        g["w"] = round(max(w, room), 2)
    return d


def ladder(d: dict) -> dict:
    """A side ladder of small bonus gates, where the road has room for it."""
    if d["mode"] == "bonus" or d["id"] < 2:
        return d
    half = min(p[1] for p in d["lane"])
    w = 1.75
    zs = [3.4, 4.9, 6.4, 7.9]
    first = 1 if d["id"] % 2 else -1
    for side in (first, -first):
        x = round(side * (half - w / 2 - 0.05), 2)
        clear = True
        for group, pad in (("gates", 0.8), ("obstacles", 1.4), ("crates", 1.0), ("turrets", 1.2)):
            for o in d.get(group, []):
                reach = o.get("w", 1.5) / 2 + o.get("move", {}).get("amp", 0.0) + o.get("len", 0.0) / 2
                if zs[0] - pad < o["z"] < zs[-1] + pad and abs(o["x"] - x) < reach + w / 2:
                    clear = False
        if clear:
            d["gates"] += [gate(x, z, [("add", 2 + min(d["id"], 24) // 8)], w=w, rung=True) for z in zs]
            break
    return d


def horde(d: dict) -> dict:
    """The massed red legion on the road, its giants and periodic assaults."""
    if d["mode"] == "bonus" or not d["towers"]:
        return d
    n = min(d["id"], 24)
    length = d["length"]
    z1 = min(t["z"] for t in d["towers"]) - 2.0
    z0 = round(max(length * (0.66 if n < 3 else 0.5), 10.0), 2)
    fill = 0.55 if n == 1 else (0.75 if n == 2 else 1.0)
    h = dict(z0=z0, z1=round(z1, 2), fill=fill, brutes=n >= 6, giants=[])
    mid = round(z0 + (z1 - z0) * 0.35, 2)
    if n >= 4:
        h["giants"].append(dict(type="golem", x=0.0, z=mid, hp_mult=round(1.0 + n / 5.0, 2)))
    if n >= 15:
        h["giants"] += [dict(type="golem", x=s * 2.8, z=round(mid + 3.0, 2), hp_mult=round(n / 8.0, 2)) for s in (-1, 1)]
    d["horde"] = h
    if n >= 3:
        # The keeps now hold out behind their legion and keep pouring troops.
        for t in d["towers"]:
            t["hp"] = int(round(t["hp"] * (1.35 + 0.035 * n) / 10.0) * 10)
            if "spawn" in t:
                t["spawn"]["count"] = int(round(t["spawn"]["count"] * 1.4))
        half = min(p[1] for p in d["lane"])
        # Tougher enemies the further the player goes.
        d["enemy_power"] = round(d["enemy_power"] * (1.0 + n / 90.0), 3)
        for i, t in enumerate([4.0, 10.0, 17.0, 24.0, 31.0, 39.0, 47.0, 56.0, 66.0, 77.0, 89.0, 102.0]):
            d["waves"].append(dict(wave(t + (4.0 if n < 6 else 0.0), "imp", int((70 + n * 8 + i * 22) * min(1.0, 0.4 + n * 0.1)),
                x=0.0, z=round(length * 0.55, 1)), charge=n >= 6))
            if n >= 5:
                # Fast raiders slip down one side of the road, then the other.
                side = -1 if i % 2 else 1
                d["waves"].append(dict(wave(t + 3.0, "sprinter", min(40, 14 + n + i * 4),
                    x=round(side * (half - 1.3), 2), z=round(length * 0.36, 1)), flank=True))
            if n >= 9 and i % 2 == 1:
                d["waves"].append(dict(wave(t + 1.0, "brute", 6 + n // 2 + i, x=0.0, z=round(length * 0.55, 1)), flank=True))
    d["waves"].sort(key=lambda w: w["t"])
    return d


def reinforce(d: dict) -> dict:
    """The cannon fires five abreast (was three): the enemy grows to match."""
    if d["mode"] == "bonus":
        return d
    k = 1.4
    for t in d["towers"]:
        t["hp"] = int(round(t["hp"] * 1.55 / 10.0) * 10)
        if "spawn" in t:
            t["spawn"]["count"] = int(round(t["spawn"]["count"] * k))
    for w in d["waves"]:
        if w["type"] in ("imp", "sprinter", "brute"):
            w["count"] = int(round(w["count"] * k))
    for t in d.get("turrets", []):
        t["hp"] = int(t["hp"] * 1.5)
    for c in d.get("crates", []):
        c["hp"] = int(c["hp"] * 1.6)
    for g in d.get("horde", {}).get("giants", []):
        g["hp_mult"] = round(g["hp_mult"] * 1.5, 2)
    if "boss" in d:
        d["boss"]["hp_mult"] = round(d["boss"].get("hp_mult", 1.0) * 1.5, 2)
    return d


# Every level gets the next world, so no two neighbours ever look alike.
CYCLE = ["dunes", "oasis", "night", "volcano", "beach", "sakura", "canyon", "crystal", "jungle", "sunset"]
# Ladder sieges, in order: boss, elite monsters, special cards, horde colour.
# Each new one adds a twist on top of the last.
SIEGES = [
    ("colossus", [], ["rapid", "dragon"], "red"),
    ("colossus", ["runners"], ["rapid", "heal", "dragon"], "orange"),
    ("frost", ["brute"], ["freeze", "rapid", "bomb"], "crimson"),
    ("magma", ["bomber"], ["bomb", "heal", "trap", "rapid"], "ember"),
    ("necro", ["runners", "brute"], ["hero", "trap", "freeze"], "violet"),
    ("drake", ["brute", "bomber"], ["double", "rapid", "heal", "trap"], "magenta"),
    ("colossus", ["brute", "runners", "bomber"], ["bomb", "hero", "double", "trap"], "orange"),
    ("frost", ["bomber", "runners"], ["freeze", "double", "trap", "dragon"], "crimson"),
    ("necro", ["brute", "bomber"], ["heal", "bomb", "hero", "trap"], "toxic"),
    ("magma", ["brute", "runners", "bomber"], ["double", "freeze", "trap", "bomb"], "ember"),
]


# Per-siege difficulty trim measured with tests/balance.gd: it evens out the
# spikes the new bosses and cards add, so the climb stays steady.
TUNE = {1: 1.15, 4: 1.15, 7: 1.08, 10: 0.76, 13: 1.08, 16: 1.08, 19: 0.64, 22: 1.0, 25: 0.88, 28: 0.88,
        31: 0.7, 34: 1.0, 37: 0.94, 40: 0.82, 43: 0.88, 46: 1.08, 49: 0.88, 52: 1.08, 55: 0.94, 58: 0.94}


def conveyor(d: dict) -> dict:
    """Levels 1, 4, 7, ... are ladder sieges: rolling upgrade ladders, golden
    blocks, a packed horde behind a multiplier gate and a charging tyrant."""
    n = d["id"]
    d["theme"] = CYCLE[(n - 1) % len(CYCLE)]
    if n not in LADDER_LEVELS:
        return d
    k = (n - 1) / 59.0
    index = (n - 1) // 3
    # Frost and necro tyrants moved along when stages 7 and 13 became roads.
    boss, elites, cards, horde_color = SIEGES[{28: 2, 46: 4}.get(n, index) % len(SIEGES)]
    cfg = dict(boss_hp=int(1900 + 2600 * k), regen=int(145 + 95 * k), block=int(120 + 210 * k),
               jackpot=5 if n < 30 else 4, boss_at=round(18.0 - 5.0 * k, 1), boss_speed=round(0.78 + 0.26 * k, 2),
               speed=round(1.7 + 0.3 * k, 2), front=round(12.0 - 1.5 * k, 1), starter=3 if n == 1 else 8,
               boss=boss, elites=elites, elite_every=round(10.0 - 2.5 * k, 1), cards=cards,
               horde_color=horde_color, tier=index // 5,
               # The rich ladder changes sides, and late sieges lock both.
               rich_side=-1 if index % 3 == 2 else 1,
               # Keep a single reward lane on these multi-elite sieges: double-lock
               # removed the early squad-growth route and made the passive-bot
               # balance impossible without weakening their boss progression.
               double_lock=index >= 6 and index % 2 == 0 and n not in {19, 25, 43, 49, 55})
    trim = TUNE.get(n, 1.0)
    cfg["regen"] = int(cfg["regen"] * trim)
    cfg["block"] = int(cfg["block"] * trim)
    cfg["boss_hp"] = int(cfg["boss_hp"] * trim ** 0.5)
    rich = "يسار" if cfg["rich_side"] < 0 else "يمين"
    plain = "يمين" if cfg["rich_side"] < 0 else "يسار"
    return dict(
        id=n, name_ar=d["name_ar"], name_en=d["name_en"], theme=d["theme"], mode="ladder", length=24.0,
        lane=[[0.0, 4.8], [24.0, 4.8]], player_hp=d["player_hp"], enemy_power=1.0, towers=[],
        gates=[dict(x=0.0, z=round(4.2 + ({28: 2, 46: 4}.get(n, index) % len(SIEGES)) * 0.35, 2), w=4.5, effects=[dict(type="multiply", value=5)])],
        obstacles=[], turrets=[], waves=[], ladder=cfg,
        hint_ar=f"{plain}: كبّر فرقتك\n{rich}: حطّم الذهب\nوسط: أوقف الزحف",
        hint_en="Smash the gold\nGrow your squad\nStop the tide",
    )


# Siege stages take turns at these signature assaults, so two sieges in a row
# never send the same monsters at the same pace or offer the same gate bet.
# (name_ar, name_en, type, squad size, first, every, how many squads, spread)
ASSAULTS = [
    ("اقتحام العدّائين", "runner rush", "sprinter", 14, 9.0, 11.0, 6, 2.6),
    ("رماة السحر", "hexer line", "hexer", 5, 12.0, 16.0, 4, 2.0),
    ("جدار العمالقة", "brute wall", "brute", 9, 14.0, 15.0, 4, 0.0),
    ("فرقة الانتحاريين", "bomber squad", "bomber", 3, 13.0, 14.0, 5, 1.8),
    ("مستدعو الظلام", "dark summoners", "summoner", 1, 15.0, 30.0, 2, 2.6),
]


def variety(built: list) -> list:
    sieges = [d for d in built if d["mode"] == "siege" and d["id"] >= 5 and "ladder" not in d]
    for i, d in enumerate(sieges):
        name_ar, name_en, kind, size, first, every, squads, spread = ASSAULTS[i % len(ASSAULTS)]
        d["signature"] = name_en
        if "hint_ar" not in d:
            d["hint_ar"], d["hint_en"] = "احذر: " + name_ar, "Beware: " + name_en
        grow = 1.0 + d["id"] / 120.0
        for k in range(squads):
            d["waves"].append(wave(first + k * every, kind, max(1, int(size * grow)),
                                   x=(spread if k % 2 else -spread), z=round(d["length"] * 0.6, 1)))
        d["waves"].sort(key=lambda w: w["t"])
    return built


def never_easier(values: list, step: float = 1.004) -> list:
    """The closest rising curve to the hand-tuned numbers (pool adjacent
    violators), then nudged so every stage is a little above the one before."""
    blocks = []
    for v in values:
        blocks.append([float(v), 1])
        while len(blocks) > 1 and blocks[-2][0] > blocks[-1][0]:
            v2, n2 = blocks.pop()
            v1, n1 = blocks.pop()
            blocks.append([(v1 * n1 + v2 * n2) / (n1 + n2), n1 + n2])
    out, prev = [], 0.0
    for v, n in blocks:
        for _ in range(n):
            prev = max(v, prev * step)
            out.append(prev)
    return out


def steady_climb(built: list) -> list:
    sieges = [d for d in built if d["mode"] != "bonus" and "ladder" not in d and d["towers"]]

    def curve_of(levels, read, write, step=1.004):
        for d, target in zip(levels, never_easier([read(d) for d in levels], step)):
            if read(d) > 0:
                write(d, target / read(d), target)

    def keeps(d, k, _):
        for t in d["towers"]:
            t["hp"] = int(round(t["hp"] * k / 10.0) * 10)

    horde_kinds = ("imp", "sprinter", "brute")

    def troops(d, k, _):
        for w in d["waves"]:
            if w["type"] in horde_kinds:
                w["count"] = max(1, int(round(w["count"] * k)))

    def spawn_rate(d):
        return sum(t["spawn"]["count"] / t["spawn"]["interval"] for t in d["towers"] if "spawn" in t)

    def spawns(d, k, _):
        for t in d["towers"]:
            if "spawn" in t:
                t["spawn"]["count"] = max(1, int(round(t["spawn"]["count"] * k)))

    def giants(d, k, _):
        for g in d["horde"]["giants"]:
            g["hp_mult"] = round(g["hp_mult"] * k, 2)

    curve_of(sieges, lambda d: sum(t["hp"] for t in d["towers"]), keeps)
    curve_of(sieges, lambda d: sum(w["count"] for w in d["waves"] if w["type"] in horde_kinds), troops)
    curve_of(sieges, spawn_rate, spawns)
    curve_of(sieges, lambda d: d["enemy_power"],
             lambda d, _, v: d.__setitem__("enemy_power", round(v, 3)), 1.001)
    curve_of([d for d in sieges if d.get("horde", {}).get("giants")],
             lambda d: sum(g["hp_mult"] for g in d["horde"]["giants"]), giants)
    curve_of([d for d in sieges if "boss" in d], lambda d: d["boss"]["hp_mult"],
             lambda d, _, v: d["boss"].__setitem__("hp_mult", round(v, 2)), 1.03)
    # Ladder sieges keep their TUNE trims: those numbers offset how hard each
    # tyrant's power is, so raw values are not comparable between bosses.
    return built


# Stages with a crystal pipe: a one-way shortcut that spits a soldier out deep
# in the enemy's ground, doubled and sprinting, skipping whatever gates sit in
# between. The families share a shape, so the pipe lands on the same relative
# spot on every one of them.
PIPE_LAYOUTS = {"bridges", "viaduct", "fork"}


def add_pipes(built: list) -> list:
    for d in built:
        if d.get("layout") not in PIPE_LAYOUTS:
            continue
        lane = d["lane"]
        length = float(d["length"])
        z_in = round(length * 0.55, 2)
        z_out = round(length * 0.72, 2)
        hw_in = LevelData_width(lane, z_in)
        hw_out = LevelData_width(lane, z_out)
        if hw_in <= 0.0 or hw_out <= 0.0:
            continue
        d.setdefault("obstacles", []).append(dict(
            kind="pipe", x=round(-hw_in * 0.45, 2), z=z_in, w=1.6,
            to_x=round(hw_out * 0.45, 2), to_z=z_out))
    return built


def LevelData_width(lane, z):
    """Half width of the road at z, straight from the lane points."""
    prev = lane[0]
    for p in lane:
        if float(p[0]) >= z:
            span = max(0.001, float(p[0]) - float(prev[0]))
            t = (z - float(prev[0])) / span
            return float(prev[1]) + (float(p[1]) - float(prev[1])) * t
        prev = p
    return float(lane[-1][1])


# The three new raiders are introduced one at a time, then together, so the
# player meets each silhouette in a stage where it is the point of the stage.
NEW_FOE_STAGES = {
    15: [("shielder", 4, 13.0)],
    25: [("splitter", 6, 11.0), ("splitter", 6, 22.0)],
    35: [("totem", 1, 10.0), ("shielder", 5, 16.0)],
    45: [("splitter", 8, 12.0), ("totem", 1, 20.0)],
    55: [("shielder", 5, 11.0), ("splitter", 8, 18.0), ("totem", 1, 24.0)],
}


def new_foes(built: list) -> list:
    """Drop the new raiders into five named stages, then rotate them back
    through every late siege, so the shield board, the splitter and the
    healer idol keep appearing long after their introductions."""
    for d in built:
        plan = NEW_FOE_STAGES.get(int(d["id"]))
        if plan and "ladder" not in d:
            for kind, n, t in plan:
                z = round(float(d["length"]) * 0.62, 1)
                d["waves"].append({"t": t, "type": kind, "count": n, "x": 0.0, "z": z})
            d["waves"].sort(key=lambda w: w["t"])
        if d.get("mode") == "siege" and int(d["id"]) >= 58 and "ladder" not in d:
            kind, n = [("shielder", 5), ("splitter", 8), ("totem", 1)][int(d["id"]) % 3]
            d["waves"].append({"t": 16.0 + (int(d["id"]) % 4) * 3.0, "type": kind,
                               "count": n, "x": 0.0, "z": round(float(d["length"]) * 0.6, 1)})
            d["waves"].sort(key=lambda w: w["t"])
    return built


def trim_keeps(built: list) -> list:
    """Layouts that cost the army on the way in ask for a slightly lighter keep.

    The trim is applied after the rising curve so a design that spends soldiers
    does not drag every later stage down with it.
    """
    for d in built:
        factor = d.get("keep_trim")
        if not factor:
            continue
        for t in d["towers"]:
            t["hp"] = max(20, int(round(t["hp"] * factor / 10.0) * 10))
        d.pop("keep_trim")
    return built


def steady_ladder_climb(built: list, step: float = 1.01) -> list:
    """Keep every ladder siege's core pressure above the previous one.

    TUNE still softens unusually punishing boss/card combinations, but it may
    not make a later ladder cheaper in boss health, horde regeneration, or the
    golden block. The boss abilities and cards provide variety between stages.
    """
    ladders = [d for d in built if "ladder" in d]
    floors = {key: 0.0 for key in ("boss_hp", "regen", "block")}
    for d in ladders:
        cfg = d["ladder"]
        for key, floor in floors.items():
            value = float(cfg[key])
            cfg[key] = max(int(math.ceil(value)), int(math.ceil(floor * step)))
            floors[key] = float(cfg[key])
    return built



# ------------------------------------------------------------------ road fit
# Every stage gets a road shape of its own. The older layouts left most
# corridors perfectly straight, so a plain two-point lane is reshaped here
# into a gentle bend with its own widths; a shaped lane that repeats an
# earlier stage's normalised shape is nudged until it differs. Whatever the
# road becomes, everything placed on it (gates, crates, turrets, keeps,
# obstacles, giants) is then eased back onto the road surface. Waves keep
# their centre-relative x, which the simulation already clamps onto the lane.

def _interp_lane(lane, z):
    """(half width, centre) at depth z, mirroring LevelData in GDScript."""
    def pt(p):
        return float(p[1]), (float(p[2]) if len(p) > 2 else 0.0)
    if z <= lane[0][0]:
        return pt(lane[0])
    prev = lane[0]
    for p in lane[1:]:
        if z <= p[0]:
            span = max(0.001, float(p[0]) - float(prev[0]))
            t = (z - float(prev[0])) / span
            w0, c0 = pt(prev)
            w1, c1 = pt(p)
            ss = t * t * (3.0 - 2.0 * t)
            return w0 + (w1 - w0) * t, c0 + (c1 - c0) * ss
        prev = p
    return pt(lane[-1])


def _fit_x(d, item, half_needed, key="x", zkey="z", old_lane=None):
    if key not in item:
        return
    z = min(max(float(item.get(zkey, 0.0)), 0.0), float(d["length"]))
    hw, c = _interp_lane(d["lane"], z)
    if old_lane is not None:
        # The road bent under this thing: travel with it, keeping the
        # authored offset from the centre, or gates end up beside the
        # swarm's path and whole armies march past them.
        item[key] = float(item[key]) + c - _interp_lane(old_lane, z)[1]
    lim = max(0.0, hw - half_needed)
    item[key] = round(min(max(float(item[key]), c - lim), c + lim), 2)


def _fit_move(d, item, half_needed):
    m = item.get("move") or {}
    if not m.get("amp"):
        return
    z = min(max(float(item.get("z", 0.0)), 0.0), float(d["length"]))
    hw, c = _interp_lane(d["lane"], z)
    avail = hw - abs(float(item["x"]) - c) - half_needed - 0.05
    if avail < float(m["amp"]):
        m["amp"] = round(max(0.3, avail), 2)


def fit_to_lane(d, old_lane=None):
    """Ease every placed thing back onto the road it stands on, carrying
    it with the centre if the road shape just changed (old_lane)."""
    if d.get("mode") == "ladder":
        return d
    for g in d.get("gates", []):
        w = float(g.get("w", 2.2))
        _fit_x(d, g, w / 2 + 0.1, old_lane=old_lane)
        _fit_move(d, g, w / 2 + 0.05)
    for c in d.get("crates", []):
        _fit_x(d, c, 0.85, old_lane=old_lane)
    for t in d.get("turrets", []):
        _fit_x(d, t, 0.6, old_lane=old_lane)
    for t in d.get("towers", []):
        _fit_x(d, t, 0.9, old_lane=old_lane)
        _fit_move(d, t, 1.1)
    if "boss" in d:
        _fit_x(d, d["boss"], 1.1, old_lane=old_lane)
    for o in d.get("obstacles", []):
        k = o.get("kind", "")
        half = 0.3
        if k in ("wall", "door", "barricade", "pit", "rift", "spikes", "speed"):
            half = float(o.get("w", 1.0)) / 2 + 0.1
        elif k == "post":
            half = float(o.get("r", 0.5)) + 0.1
        elif k == "rotor":
            half = float(o.get("len", 1.5)) + 0.2
        _fit_x(d, o, half, old_lane=old_lane)
        if k == "pipe":
            _fit_x(d, o, 0.8, "to_x", "to_z", old_lane)
        _fit_move(d, o, half)
    for ev in d.get("events", []):
        if "x" in ev:
            _fit_x(d, ev, 0.6, old_lane=old_lane)
    for g in d.get("horde", {}).get("giants", []):
        # Centre-relative, like waves: clamp the offset, not the absolute x.
        z = min(max(float(g["z"]), 0.0), float(d["length"]))
        hw, _c = _interp_lane(d["lane"], z)
        lim = max(0.0, hw - 0.9)
        g["x"] = round(min(max(float(g["x"]), -lim), lim), 2)
    return d


def _lane_sig(d):
    L = float(d["length"])
    return tuple((round(float(p[0]) / L, 3), round(float(p[1]), 2),
                  round(float(p[2]), 2) if len(p) > 2 else 0.0) for p in d["lane"])


def _is_plain(lane):
    return len(lane) == 2 and all(len(p) <= 2 or float(p[2]) == 0.0 for p in lane)


def uniquify_roads(built):
    """Road shapes stay exactly as authored: the balance pass was tuned
    against them, and reshaping a lane (bend, width profile or jitter)
    flips marginal stages to timeouts. Per-stage difference comes from
    the layouts, gates, obstacles, events and waves above, not from
    bending roads under placed things. Ladder arenas keep their
    per-siege width rotation, which their fixed machinery tolerates."""
    ladder_widths = [5.2, 4.4, 5.0, 4.6, 5.3]
    ladder_i = 0
    for d in sorted(built, key=lambda x: x["id"]):
        if d.get("mode") == "ladder":
            w = ladder_widths[ladder_i % len(ladder_widths)]
            ladder_i += 1
            d["lane"] = [[0.0, w], [float(d["length"]), w]]
    return built


# ------------------------------------------------------------- balance trims
# The world events (storm / rockfall / meteor) and the late rotating
# raider waves perturbed the deterministic bot battles: about a quarter
# of the sieges flipped to timeouts or losses against the expected
# loadout. Each stage's battle depends only on its own data, so a local
# trim cannot disturb its neighbours. These stages get a slightly
# softer keep line (and, where the bot actually lost, a little less
# enemy bite) until they are winnable again with margin to spare.
_TRIM_TIMEOUT = {21, 50, 55, 76, 97}
_TRIM_LOSE = {39}
# Round two: the first trim (keeps only) was not enough on these stages:
# the front stalls against the horde legion and the keep-spawned
# defenders long before it ever reaches the towers, so the deeper trim
# thins the legion, the defender stream and the wave pressure too.
_STUB_TIMEOUT = {19, 26, 38, 67, 68, 81, 95, 98}
_STUB_LOSE = {61}
# Round three: a dozen stages still stall or fall even after the
# round-two front trims, so they get a deeper cut across the board.
_STUB3_TIMEOUT = {22, 31, 32, 35, 53, 57, 71}
_STUB3_LOSE = {69, 86, 90}
# Round four: the last two timeouts. Their fronts lock against the
# legion itself, so the cut goes deepest here.
_STUB4_TIMEOUT = {29, 100}
# Round five: stages the later systems (stage laws, fork bargains, the
# equipped-only spec pass) pushed back over the 180 s line. A light extra
# shave on top of their earlier rounds, applied after the main chain.
_STUB5_TIMEOUT = {22, 66, 67, 81}


def _trim(d: dict, tower_mult: float, giant_mult: float, ep_mult: float,
          fill_mult: float = 1.0, spawn_mult: float = 1.0, wave_mult: float = 1.0) -> None:
    for t in d.get("towers", []):
        t["hp"] = round(float(t["hp"]) * tower_mult, 1)
        sp = t.get("spawn") or {}
        if "count" in sp:
            sp["count"] = max(1, round(int(sp["count"]) * spawn_mult))
    horde = d.get("horde", {})
    for g in horde.get("giants", []):
        g["hp_mult"] = round(float(g.get("hp_mult", 1.0)) * giant_mult, 2)
    if "fill" in horde:
        horde["fill"] = round(float(horde["fill"]) * fill_mult, 2)
    d["enemy_power"] = round(float(d.get("enemy_power", 1.0)) * ep_mult, 3)
    if wave_mult < 1.0:
        for w in d.get("waves", []):
            w["count"] = max(1, round(int(w["count"]) * wave_mult))


def balance_trims(built: list) -> list:
    for d in built:
        n = int(d["id"])
        if n in _STUB4_TIMEOUT:
            _trim(d, 0.35, 0.3, 1.8, fill_mult=0.4, spawn_mult=0.25, wave_mult=0.5)
        elif n in _STUB3_TIMEOUT:
            _trim(d, 0.45, 0.4, 1.45, fill_mult=0.5, spawn_mult=0.35, wave_mult=0.65)
        elif n in _STUB3_LOSE:
            _trim(d, 0.5, 0.45, 1.7, fill_mult=0.55, spawn_mult=0.4, wave_mult=0.6)
        elif n in _STUB_TIMEOUT:
            _trim(d, 0.6, 0.55, 1.18, fill_mult=0.65, spawn_mult=0.55, wave_mult=0.85)
        elif n in _STUB_LOSE:
            _trim(d, 0.65, 0.6, 1.3, fill_mult=0.7, spawn_mult=0.6, wave_mult=0.8)
        elif n in _TRIM_TIMEOUT:
            _trim(d, 0.72, 0.8, 1.05)
        elif n in _TRIM_LOSE:
            _trim(d, 0.78, 0.85, 1.12)
    for d in built:
        if int(d["id"]) in _STUB5_TIMEOUT:
            _trim(d, 0.8, 0.8, 1.1, spawn_mult=0.9, wave_mult=0.95)

    # The full-campaign bot sweep exposed five late pressure stalls. These
    # trims target the measured bottlenecks: long-lived keep HP, repeat spawns,
    # and packed wave volume. Enemy power is eased slightly so the army can
    # clear the lane instead of accumulating an unwinnable wall.
    for d in built:
        n = int(d["id"])
        if n == 37:
            _trim(d, 0.70, 0.8, 0.85, fill_mult=0.8, spawn_mult=0.65, wave_mult=0.70)
        elif n == 43:
            _trim(d, 0.88, 0.9, 0.94, fill_mult=0.9, spawn_mult=0.78, wave_mult=0.82)
        elif n == 62:
            _trim(d, 0.55, 0.7, 0.80, fill_mult=0.75, spawn_mult=0.55, wave_mult=0.65)
        elif n == 70:
            _trim(d, 0.88, 0.9, 0.94, fill_mult=0.9, spawn_mult=0.78, wave_mult=0.82)
        elif n == 94:
            _trim(d, 0.65, 0.8, 0.85, fill_mult=0.85, spawn_mult=0.65, wave_mult=0.72)
    return built

def clamp_gate_spans(built):
    """Every gate's whole span rests on the road (0.5 shoulder apron),
    so a gate the army can actually walk through in full. Gates already
    resting on the road are left byte-for-byte alone."""
    for d in built:
        for g in d.get("gates", []):
            hw, c = _interp_lane(d["lane"], float(g["z"]))
            half = float(g.get("w", 2.2)) * 0.5
            reach = max(0.4, hw + 0.5 - half)
            moved = c + max(-reach, min(reach, float(g["x"]) - c))
            if abs(moved - float(g["x"])) > 1e-9:
                g["x"] = round(moved, 2)
    return built


# Fork bargains, priced in the open. The left road is always the safe one
# the steering bot takes; the right road trades blood or risk for power.
# `spawn_frac` is a share of the live army, so the muster scales with the
# battle instead of a flat number tuned for one stage.
FORK_TEMPLATES = {
    "road": (
        {"spawn_frac": 0.5, "spawn": 40},
        {"power": 1.25, "ambush": {"type": "brute", "count": 14, "ahead": 4.0}},
    ),
    "treasure": (
        {"gold": 150, "spawn": 30},
        {"gold": 420, "ambush": {"type": "sprinter", "count": 16, "ahead": 4.0}, "boss_hp": 0.08},
    ),
    "sacrifice": (
        {"heal": 0.15, "gold": 60},
        {"power": 1.4, "sacrifice": 0.2, "tower_dmg": 150},
    ),
    # A field hospital on the safe bank; the exposed bank pays in gold but
    # springs a fast raid. Both bargains have a visible, immediate payoff.
    "supply": (
        {"heal": 0.10, "spawn": 28},
        {"gold": 260, "ambush": {"type": "sprinter", "count": 12, "ahead": 4.0}},
    ),
    # A muster cache versus a relic that lends siege power at a soldier toll.
    "relic": (
        {"gold": 110, "spawn": 32},
        {"power": 1.3, "sacrifice": 0.12, "tower_dmg": 110},
    ),
}


def add_forks(built):
    """Decision points where steering chooses the road. A fork stands in
    a clear stretch of road (away from gates, obstacles and keeps, wide
    enough to commit left or right). Seeded per stage, so the authored
    stage always carries the same fork; variants may slide it and trade
    its roads."""
    for d in built:
        if d["id"] < 8 or d.get("mode") in ("ladder", "bonus", "endless"):
            continue
        rng = random.Random(777000 + d["id"] * 131)
        roll = rng.random()
        count = 2 if roll < 0.25 else (1 if roll < 0.8 else 0)
        if not count:
            continue
        length = float(d["length"])
        blockers = [(float(g["z"]), 3.0) for g in d.get("gates", [])]
        blockers += [(float(o["z"]), 2.5) for o in d.get("obstacles", []) if "z" in o]
        blockers += [(float(t["z"]), 3.5) for t in d.get("towers", [])]
        spots = []
        z = 6.0
        while z <= length - 6.0:
            hw, _c = _interp_lane(d["lane"], z)
            if hw >= 3.4 and all(abs(z - bz) >= br for bz, br in blockers):
                spots.append(round(z, 2))
            z += 1.0
        rng.shuffle(spots)
        forks = []
        for z in spots:
            if len(forks) >= count:
                break
            if any(abs(z - float(f["z"])) < 6.0 for f in forks):
                continue
            kind = rng.choice(["road", "treasure", "sacrifice", "supply", "relic"])
            left, right = FORK_TEMPLATES[kind]
            forks.append({"z": z, "kind": kind,
                          "left": json.loads(json.dumps(left)),
                          "right": json.loads(json.dumps(right))})
        forks.sort(key=lambda f: f["z"])
        if forks:
            d["forks"] = forks
    return built


MUTATORS = ["gold_rush", "second_wind", "meteor_rain", "heavy_volley", "swift_stream", "iron_keep"]


def add_mutators(built):
    """The stage's own law. Seeded per stage, never the neighbour's, so
    back-to-back stages differ in theme, layout AND law. Every mutator
    favours the player or the purse — see BattleSim._update_mutators."""
    prev = ""
    for d in sorted(built, key=lambda x: x["id"]):
        if d["id"] < 8 or d.get("mode") in ("ladder", "bonus", "endless"):
            continue
        rng = random.Random(555000 + d["id"] * 71)
        if rng.random() < 0.45:
            m = rng.choice([m for m in MUTATORS if m != prev])
            d["mutator"] = m
            prev = m
    return built


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    built = [pipes(siege(swarm(json.loads(json.dumps(enrich(scaled(x))))))) for x in LEVELS]
    # Levels 37-60: remixes of the siege levels from 13 upwards.
    for d in built:
        if d["id"] <= 24:
            d["theme"] = WORLDS[(d["id"] - 1) % len(WORLDS)]
    sources = [d for d in built if d["id"] >= 13 and d["mode"] != "bonus"]
    built += [mirrored(src, 37 + k) for k, src in enumerate(sources[:24])]
    # 61-84: the remixes come back in the other worlds, rotated so a world never
    # repeats two stages running. 85-100: the deep campaign reworks the older
    # remixes once more, with the full strength curve behind them.
    remixes = [d for d in built if 37 <= d["id"] <= 60]
    for k, src in enumerate(remixes):
        d = mirrored(src, 61 + k)
        d["name_ar"] = d["name_ar"].replace(" ٢", " ٣")
        d["name_en"] = d["name_en"].replace(" II", " III")
        d["theme"] = WORLDS[(k + 2) % len(WORLDS)]
        built.append(d)
    deep = [d for d in built if 13 <= d["id"] <= 28][:16]
    for k, src in enumerate(deep):
        d = json.loads(json.dumps(src))
        d["id"] = 85 + k
        d["name_ar"] = d["name_ar"] + " ٤"
        d["name_en"] = d["name_en"] + " IV"
        d["theme"] = WORLDS[(k + 4) % len(WORLDS)]
        built.append(d)
    built.sort(key=lambda d: d["id"])
    built = [conveyor(ladder(widen_gates(reinforce(horde(d))))) for d in built]
    built = steady_ladder_climb(steady_climb(apply_layouts(variety(built))))
    built = uniquify_roads(trim_keeps(built))
    built = add_pipes(built)
    built = balance_trims(new_foes(built))
    built = add_mutators(add_forks(clamp_gate_spans(built)))
    built = deepen_defense_lines(built)
    for d in built:
        if "adventure" not in d:
            if d.get("mode") == "ladder":
                d["adventure"] = "ladder"
            elif d.get("mode") == "bonus":
                d["adventure"] = "bonus"
            elif "boss" in d:
                d["adventure"] = "boss"
            elif d["id"] < 4:
                d["adventure"] = "tutorial"
            else:
                d["adventure"] = "siege"
        path = OUT / f"level_{d['id']:02d}.json"
        path.write_text(json.dumps(d, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"wrote {len(built)} levels to {OUT}")


if __name__ == "__main__":
    main()
