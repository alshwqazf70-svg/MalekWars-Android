"""Hand-designed battlefield layouts.

Each siege stage gets one of these identities: its own road shape, gate
placement, hazards and rule. Neighbouring stages never share one, and a layout
only returns after all the others have been played; the return is mirrored and
harder. Towers, armies and waves come from the level itself.
"""

# Spread out, one per tyrant: the siege mode returns, but never as a streak.
LADDER_LEVELS = {1, 10, 16, 28, 46}
FIRST_LEVEL = 4  # levels 2 and 3 stay the gentle tutorial roads


def _g(x, z, kind, value=None, w=2.0, **kw):
    e = {"type": kind}
    if value is not None:
        e["value"] = value
    return dict(x=round(x, 2), z=round(z, 2), w=w, effects=[e], **kw)


def mul(x, z, v, w=2.0, **kw):
    return _g(x, z, "multiply", v, w, **kw)


def add(x, z, v, w=2.0, **kw):
    return _g(x, z, "add", v, w, **kw)


def wall(x, z, w, d=0.6, **kw):
    return dict(kind="wall", x=x, z=round(z, 2), w=w, d=round(d, 2), **kw)


def post(x, z, r=0.5):
    return dict(kind="post", x=round(x, 2), z=round(z, 2), r=r)


def spikes(x, z, w, d, dps=3.0):
    return dict(kind="spikes", x=x, z=round(z, 2), w=w, d=round(d, 2), dps=dps)


def door(x, z, w, phase, period=4.4, open_for=2.2):
    return dict(kind="door", x=x, z=round(z, 2), w=w, d=0.45, period=period, open_for=open_for, phase=phase)


class Stage:
    def __init__(self, level):
        self.d = level
        self.n = level["id"]
        self.L = level["length"]
        self.hi = 3 + (self.n > 30)          # the rich multiplier
        self.bonus = 5 + self.n // 6         # soldiers granted by + gates
        self.hard = self.n > 34              # second visit adds a twist

    def z(self, f):
        return round(self.L * f, 2)


def fork(s):
    """A long rampart splits the road: thorns and riches, or the safe way."""
    d = s.d
    d["gates"] = [mul(-2.4, s.z(.46), s.hi + 1, 1.7), add(2.4, s.z(.34), s.bonus, 2.4),
                  mul(2.4, s.z(.52), 3, 2.4), mul(0, s.z(.70), 3, 3.4)]
    d["obstacles"] = [wall(0, s.z(.42), .7, s.L * .30), spikes(-2.4, s.z(.34), 2.6, 1.8)]
    if s.hard:
        d["obstacles"].append(spikes(2.4, s.z(.43), 1.4, 1.0))


def serpent(s):
    """The road coils left and right; steer ahead of the bends."""
    d, L = s.d, s.L
    bend = 1.7
    d["lane"] = [[0, 3.6, 0], [s.z(.2), 3.0, 0], [s.z(.40), 2.9, bend], [s.z(.62), 2.9, -bend],
                 [s.z(.80), 3.2, bend * .5], [s.z(.92), 4.2, 0], [L, 4.2, 0]]
    d["gates"] = [mul(-1.1, s.z(.27), 2), add(1.2, s.z(.27), s.bonus),
                  mul(bend - 1.3, s.z(.40), s.hi, 1.8), mul(-bend + 1.2, s.z(.62), 2)]
    d["obstacles"] = [post(bend + .9, s.z(.46)), post(-bend - .9, s.z(.66))]
    if s.hard:
        d["obstacles"].append(spikes(-bend, s.z(.56), 1.6, 1.2))


def bridges(s):
    """Wide islands joined by narrow offset bridges."""
    d, L = s.d, s.L
    d["lane"] = [[0, 4.2, 0], [s.z(.28), 4.2, 0], [s.z(.36), 1.5, -1.9], [s.z(.44), 1.5, -1.9],
                 [s.z(.52), 4.4, 0], [s.z(.60), 1.5, 1.9], [s.z(.68), 1.5, 1.9], [s.z(.78), 4.4, 0], [L, 4.4, 0]]
    d["gates"] = [mul(-2.0, s.z(.22), 2), add(2.0, s.z(.22), s.bonus),
                  mul(-1.9, s.z(.40), s.hi, 2.6), mul(1.9, s.z(.64), 2, 2.6)]
    d["obstacles"] = [post(0, s.z(.52), .7)]


def three_roads(s):
    """Two ramparts make three roads with three different bargains."""
    d = s.d
    d["gates"] = [mul(-3.1, s.z(.48), s.hi + 1, 1.5), mul(0, s.z(.40), 2, 2.0),
                  add(3.1, s.z(.40), s.bonus * 2, 1.6), mul(0, s.z(.74), 4, 3.6)]
    d["obstacles"] = [wall(-1.55, s.z(.45), .45, s.L * .24), wall(1.55, s.z(.45), .45, s.L * .24),
                      spikes(-3.15, s.z(.38), 2.2, 2.2, 1.5)]
    d["turrets"] = []  # the three roads are the challenge


def doors(s):
    """Great doors rise and fall in turn: wait, or change side."""
    d = s.d
    d["gates"] = [add(0, s.z(.24), s.bonus, 3.0), mul(-2.3, s.z(.50), s.hi, 2.6), mul(2.3, s.z(.50), s.hi, 2.6),
                  mul(0, s.z(.76), 2, 3.0)]
    d["obstacles"] = [door(-2.4, s.z(.38), 4.6, 0.0), door(2.4, s.z(.38), 4.6, 2.2),
                      wall(0, s.z(.46), .4, s.L * .14)]
    if s.hard:
        d["obstacles"] += [door(-2.4, s.z(.63), 4.6, 2.2), door(2.4, s.z(.63), 4.6, 0.0)]


def pistons(s):
    """Sliding ramparts sweep across the road."""
    d = s.d
    sp = 1.0 + s.n / 120.0
    d["gates"] = [mul(-2.2, s.z(.22), 2), add(2.2, s.z(.22), s.bonus), mul(0, s.z(.48), s.hi, 2.4),
                  mul(0, s.z(.74), 2, 2.4)]
    d["obstacles"] = [wall(0, s.z(.36), 2.8, .7, move={"amp": 2.9, "speed": sp, "phase": 0.0}),
                      wall(0, s.z(.61), 2.8, .7, move={"amp": 2.9, "speed": sp * 1.3, "phase": 3.14})]
    if s.n > 50:  # sweeping walls already cost the late visit its tempo
        for t in d["towers"]:
            t["hp"] = int(t["hp"] * 0.6)


def barricade(s):
    """Break the enemy's palisade to reach the prize behind it."""
    d, n = s.d, s.n
    d["gates"] = [mul(-2.4, s.z(.22), 2, 2.4), add(2.4, s.z(.22), s.bonus, 2.4),
                  mul(-2.4, s.z(.56), s.hi), mul(2.4, s.z(.56), s.hi)]
    d["obstacles"] = [dict(kind="barricade", x=0.0, z=s.z(.40), w=9.6, d=0.7, hp=60 + n * 5)]
    if s.hard:
        d["obstacles"].append(dict(kind="barricade", x=0.0, z=s.z(.66), w=4.4, d=0.7, hp=60 + n * 3))
    d["crates"] = [dict(x=0.0, z=s.z(.50), hp=15 + n, reward="soldiers", value=30 + n)]


def survival(s):
    """No keep to storm: hold the pass until the horn, against raids from both walls."""
    d = s.d
    hold = 45 + s.n // 3
    d["survive"] = hold
    for t in d["towers"]:
        t["hp"] *= 8
    d["gates"] = [mul(-2.0, s.z(.20), 2, 2.2), add(2.0, s.z(.20), s.bonus, 2.2), mul(0, s.z(.33), s.hi, 2.4)]
    d["obstacles"] = [post(-3.6, s.z(.27), .7), post(3.6, s.z(.27), .7), post(0, s.z(.46), .8)]
    for k in range((hold - 8) // 11):
        d["waves"].append(dict(t=9.0 + k * 11.0, type="sprinter", count=8 + s.n // 5,
                               x=3.8 if k % 2 else -3.8, z=s.z(.46), ambush=True))


def fleeing_keep(s):
    """The keeps ride from side to side; lead your shots through the pillars."""
    d = s.d
    towers = d["towers"]
    for k, t in enumerate(towers):
        amp = 3.0 if len(towers) == 1 else 1.3
        t["move"] = {"amp": amp, "speed": 0.45 + s.n / 300.0, "phase": 3.14 * k}
    d["gates"] = [mul(0, s.z(.24), 2, 2.4, move={"amp": 2.6, "speed": 1.0}),
                  mul(0, s.z(.50), s.hi, 2.0, move={"amp": 2.6, "speed": 1.3, "phase": 3.14}),
                  add(0, s.z(.66), s.bonus, 2.0, move={"amp": 2.6, "speed": 0.8, "phase": 1.6}),
                  mul(0, s.z(.78), 3, 3.4)]
    d["turrets"] = []  # hitting a moving keep is the whole challenge
    d["obstacles"] = [post(-1.8, s.z(.37)), post(1.8, s.z(.37)), post(0, s.z(.60))]


def pillar_field(s):
    """A forest of stone pillars that splits the army into many streams."""
    d = s.d
    d["gates"] = [mul(-2.5, s.z(.22), 2), mul(2.5, s.z(.22), 2),
                  mul(0, s.z(.47), s.hi, 1.8), mul(0, s.z(.72), 3, 3.4), add(-3.0, s.z(.66), s.bonus), add(3.0, s.z(.66), s.bonus)]
    obs = []
    for row, f in enumerate((.32, .39, .57)):
        xs = (-3.2, -1.1, 1.1, 3.2) if row % 2 == 0 else (-2.2, 0.0, 2.2)
        obs += [post(x, s.z(f), .42) for x in xs]
    d["obstacles"] = obs


def surprises(s):
    """Gates appear and vanish, and raiders leap from the sides."""
    d = s.d
    d["gates"] = [mul(-2.4, s.z(.24), 2, 2.4), add(2.4, s.z(.24), s.bonus, 2.4, expires=16.0),
                  mul(2.4, s.z(.34), s.hi, 2.4, **{"from": 16.0}), mul(0, s.z(.52), s.hi + 1, 2.0, expires=28.0, **{"from": 9.0}),
                  mul(0, s.z(.68), 2, 3.0, **{"from": 28.0})]
    d["obstacles"] = [dict(kind="speed", x=-2.4, z=s.z(.40), w=1.8, d=1.6),
                      dict(kind="speed", x=2.4, z=s.z(.46), w=1.8, d=1.6)]
    for k in range(4):
        d["waves"].append(dict(t=12.0 + k * 12.0, type="brute" if k % 2 else "sprinter",
                               count=(3 if k % 2 else 9) + s.n // 12,
                               x=3.8 if k % 2 else -3.8, z=s.z(.55), ambush=True))


def mills(s):
    """Twin grinding mills guard the best gate."""
    d = s.d
    sp = 1.0 + s.n / 100.0
    d["gates"] = [mul(0, s.z(.24), 2, 2.6), mul(0, s.z(.52), s.hi + 1, 2.0),
                  add(-3.2, s.z(.52), s.bonus, 1.8), add(3.2, s.z(.52), s.bonus, 1.8)]
    d["obstacles"] = [dict(kind="rotor", x=-2.2, z=s.z(.40), len=1.7, speed=sp, arms=2),
                      dict(kind="rotor", x=2.2, z=s.z(.40), len=1.7, speed=-sp, arms=2)]
    if s.hard:
        d["obstacles"].append(dict(kind="rotor", x=0.0, z=s.z(.66), len=1.8, speed=sp * .8, arms=3))


LAYOUTS = [
    ("fork", "مفترق الطريقين", "Forked Road", "يسار: أشواك وكنز\nيمين: طريق آمن", "Left: thorns and riches. Right: safety", fork),
    ("serpent", "الطريق الأفعواني", "Serpent Road", "الطريق يتلوّى: استبق المنعطف", "The road coils: steer ahead", serpent),
    ("doors", "بوابات الإغلاق", "Falling Doors", "الأبواب تنغلق بالتناوب: بدّل جهتك", "Doors shut in turn: switch sides", doors),
    ("survival", "الصمود", "Last Stand", "اصمد حتى ينتهي العدّاد", "Hold until the count ends", survival),
    ("barricade", "خط التحصينات", "Palisade", "حطّم التحصين لتعبر", "Break the palisade to pass", barricade),
    ("bridges", "الجسور الضيقة", "Narrow Bridges", "وجّه جيشك إلى فم الجسر", "Aim your army at the bridge", bridges),
    ("pistons", "المكابس", "Sweeping Walls", "أطلق حين ينفتح الطريق", "Fire when the way opens", pistons),
    ("chase", "القلعة الهاربة", "Fleeing Keep", "القلعة تتحرك: لاحقها", "The keep rides away: chase it", fleeing_keep),
    ("three", "ثلاث مسارات", "Three Roads", "ثلاثة طرق وثلاث صفقات", "Three roads, three bargains", three_roads),
    ("surprise", "مفاجآت الميدان", "Ambush Field", "البوابات تظهر وتختفي", "Gates come and go", surprises),
    ("pillars", "حقل الأعمدة", "Pillar Field", "الأعمدة تقسم جيشك", "Pillars split your army", pillar_field),
    ("mills", "طاحونتا الموت", "Twin Mills", "مرّ بين الطاحونتين", "Slip between the mills", mills),
]


def _mirror(d):
    for group in ("gates", "obstacles", "crates", "turrets", "waves", "towers"):
        for item in d.get(group, []):
            if "x" in item:
                item["x"] = -item["x"]
    d["lane"] = [p[:2] + [-p[2]] if len(p) > 2 else p for p in d["lane"]]


# Bosses: how this tyrant has to be fought.
BOSS_PLANS = {8: ("warlord", "totems"), 24: ("dragon", "cover"), 30: ("necro", "pillars"),
              36: ("warlord", "totems_doors"), 48: ("necro", "totems"), 54: ("dragon", "pistons"),
              40: ("necro", "pillars"), 60: ("dragon", "totems_mills")}


def _totems(d):
    """Two flank keeps feed the boss's shield: the army has to split."""
    z = round(d["boss"]["z"] - 3.0, 2)
    hp = max(150, d["towers"][0]["hp"] // 30)
    d["towers"] += [dict(x=side * 3.4, z=z, hp=hp, totem=True) for side in (-1, 1)]


def _boss_stage(d):
    n = d["id"]
    kind, plan = BOSS_PLANS[n]
    d["boss"]["kind"] = kind
    if n == 8:  # the first lair lasts long enough to show all three phases
        d["boss"]["hp_mult"] = round(d["boss"]["hp_mult"] * 1.7, 2)
    s = Stage(d)
    d["gates"] = [mul(-2.4, s.z(.26), s.hi, 2.2), mul(2.4, s.z(.26), s.hi, 2.2), mul(0, s.z(.46), 2, 2.4), mul(0, s.z(.70), 2, 3.0)]
    d["obstacles"] = []
    d["crates"] = [dict(x=0.0, z=s.z(.36), hp=20 + n, reward="charge", value=0)]
    names = {"warlord": ("أمير الحرب", "Warlord"), "necro": ("سيّد الأرواح", "Necromancer"), "dragon": ("التنين", "Dragon")}
    ar, en = names[kind]
    d["stage_ar"], d["stage_en"] = "عرين " + ar, en + "'s Lair"
    if plan.startswith("totems"):
        _totems(d)
        d["hint_ar"], d["hint_en"] = "دمّر البرجين الجانبيين لكسر الدرع", "Break both side keeps to drop the shield"
    if plan == "totems_doors":
        d["obstacles"] = [door(-2.4, s.z(.58), 4.4, 0.0), door(2.4, s.z(.58), 4.4, 2.2)]
    elif plan == "cover":
        d["obstacles"] = [wall(-2.2, s.z(.56), 2.0, .7), wall(2.2, s.z(.56), 2.0, .7)]
        d["hint_ar"], d["hint_en"] = "نَفَس التنين يحرق خطاً: هاجم من الجانبين", "The breath burns a line: flank it"
    elif plan == "pillars":
        d["obstacles"] = [post(x, s.z(.57), .6) for x in (-2.6, 0.0, 2.6)]
        d["hint_ar"], d["hint_en"] = "يستدعي الموتى: أبقِ السيل متواصلاً", "He raises the dead: keep the stream going"
    elif plan == "pistons":
        d["obstacles"] = [wall(0, s.z(.58), 2.6, .7, move={"amp": 3.0, "speed": 1.4, "phase": 0.0})]
        d["hint_ar"], d["hint_en"] = "أطلق حين ينزاح الجدار", "Fire when the wall slides away"
    elif plan == "totems_mills":
        d["obstacles"] = [dict(kind="rotor", x=0.0, z=s.z(.60), len=1.8, speed=1.3, arms=2)]


def ramparts(s):
    """Three lines of defence, each half palisade and half open road: go round
    for safety, or break through for the richer gate behind."""
    d = s.d
    d["gates"] = [mul(-2.4, s.z(.24), 2, 2.4), add(2.4, s.z(.24), s.bonus, 2.4)]
    d["obstacles"] = []
    for k, f in enumerate((.36, .54, .72)):
        side = -1 if k % 2 == 0 else 1
        d["obstacles"].append(dict(kind="barricade", x=side * 2.4, z=s.z(f), w=4.8, d=0.7, hp=20 + 12 * k))
        d["gates"].append(mul(side * 2.4, s.z(f + .08), 3 if k == 1 else 2, 2.4))
    d["turrets"] = []


def maze(s):
    """Walls reaching from alternate sides: the army has to weave."""
    d = s.d
    d["obstacles"] = [wall(-1.7, s.z(.34), 6.2, 0.7), wall(1.7, s.z(.54), 6.2, 0.7), wall(-1.7, s.z(.74), 6.2, 0.7)]
    d["gates"] = [mul(-2.4, s.z(.20), 2, 2.4), add(2.4, s.z(.20), s.bonus, 2.4),
                  mul(3.0, s.z(.37), s.hi, 2.4), mul(-3.0, s.z(.57), 2, 2.4), mul(3.0, s.z(.77), 2, 2.4)]
    d["turrets"] = []


# Stages with a design of their own, outside the rotation.
FIXED = {
    7: ("ramparts", "الأسوار الثلاثة", "Three Ramparts", "التف حول الحاجز أو اخترقه", "Go round, or break through", ramparts),
    13: ("maze", "المتاهة", "The Maze", "الجدران تجبرك على المناورة", "Weave between the walls", maze),
}


def apply_layouts(built):
    index = 0
    for d in built:
        if d["mode"] == "bonus" or d["id"] < FIRST_LEVEL or d["id"] in LADDER_LEVELS:
            continue
        if "boss" in d:
            _boss_stage(d)
            continue
        if d["id"] in FIXED:
            key, ar, en, hint_ar, hint_en, design = FIXED[d["id"]]
            visit = 0
        else:
            key, ar, en, hint_ar, hint_en, design = LAYOUTS[index % len(LAYOUTS)]
            visit = index // len(LAYOUTS)
            index += 1
        # Every road starts plain and full width; the design reshapes it.
        d["lane"] = [[0.0, 4.8], [d["length"], 4.8]]
        d["turrets"] = d.get("turrets", []) if visit else []
        design(Stage(d))
        if visit % 2 == 1:
            _mirror(d)
            if key == "fork":
                hint_ar, hint_en = "يمين: أشواك وكنز\nيسار: طريق آمن", "Right: thorns and riches. Left: safety"
        d["layout"] = key
        d["stage_ar"], d["stage_en"] = ar, en
        d["hint_ar"], d["hint_en"] = hint_ar, hint_en
        d["waves"].sort(key=lambda w: w["t"])
    return built
