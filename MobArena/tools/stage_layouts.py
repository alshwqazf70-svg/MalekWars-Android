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


def thin_out(d, factor):
    """A wide, winding stage fights more fronts than a corridor, so its keep
    throws fewer bodies: same pressure, fewer stalemates at the gaps."""
    for t in d["towers"]:
        if "spawn" in t:
            t["spawn"]["count"] = max(3, int(round(float(t["spawn"]["count"]) * factor)))


def pit(x, z, w, d):
    """A chasm: solid ground on both sides, nothing to walk on in between."""
    return dict(kind="pit", x=round(x, 2), z=round(z, 2), w=round(w, 2), d=round(d, 2))


def door(x, z, w, phase, period=4.4, open_for=2.2):
    return dict(kind="door", x=x, z=round(z, 2), w=w, d=0.45, period=period, open_for=open_for, phase=phase)


def widen(d, z_from, z_to, half, length):
    """Open the road out into a plaza between two depths, then close it again."""
    z_from = min(max(z_from, 1.6), length - 3.0)
    z_to = min(max(z_to, z_from + 6.0), length - 1.2)
    pts = [[0.0, 4.8], [round(z_from - 1.5, 2), 4.8], [round(z_from, 2), half], [round(z_to, 2), half]]
    if z_to + 1.5 < length - 0.4:
        pts.append([round(z_to + 1.5, 2), 4.8])
    pts.append([length, 4.8])
    d["lane"] = pts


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
    d["crates"] = d.get("crates", []) + [dict(x=2.4, z=s.z(.60), hp=14 + s.n, reward="rescue", value=12)]
    d["events"] = [dict(t=16.0, kind="rockfall", x=-2.4, z=s.z(.40))]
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
    """A real breach-or-flank siege: the first wall leaves two broad bypasses;
    the hard visit staggers a second wall onto one flank and changes the route."""
    d, n = s.d, s.n
    d["nav"] = True
    widen(d, s.z(.18), s.z(.90), 7.4, s.L)
    d["gates"] = [mul(-5.0, s.z(.22), 2, 2.6), add(5.0, s.z(.22), s.bonus * 2, 2.6),
                  # Break the centre for a direct bonus, or flank for safer passage.
                  add(0.0, s.z(.48), s.bonus, 3.2),
                  mul(-5.0, s.z(.56), s.hi + 1, 2.6), mul(5.0, s.z(.56), s.hi + 1, 2.6),
                  add(0.0, s.z(.82), s.bonus * 2, 3.4)]
    # A central palisade must not seal the whole road: both shoulders remain
    # navigable. The second visit shifts its next wall to the opposite flank.
    d["obstacles"] = [dict(kind="barricade", x=0.0, z=s.z(.40), w=5.0, d=0.7, hp=55 + n * 2)]
    if s.hard:
        d["obstacles"].append(dict(kind="barricade", x=-2.8, z=s.z(.66), w=3.8, d=0.7, hp=60 + n * 2))
    # Each route has a distinct pickup: charge before the breach, recruits on
    # the open flank, and a rescue reward after the second line.
    d["crates"] = [dict(x=-5.4, z=s.z(.34), hp=12 + n // 2, reward="charge", value=0),
                   dict(x=5.4, z=s.z(.50), hp=15 + n, reward="soldiers", value=30 + n),
                   dict(x=0.0, z=s.z(.82), hp=16 + n, reward="rescue", value=12)]
    d["keep_trim"] = 0.75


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
    d["events"] = [dict(t=20.0, kind="rockfall", x=0.0, z=s.z(.50))]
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

def flank_canyon(s):
    """A broken river divides the field; the army must choose a bank and cross."""
    d, L = s.d, s.L
    d["nav"] = True
    widen(d, s.z(.18), s.z(.88), 8.0, L)
    d["obstacles"] = [pit(0.0, s.z(.48), 3.2, s.z(.24)),
                      wall(-4.1, s.z(.34), 4.8, 0.8), wall(4.1, s.z(.64), 4.8, 0.8),
                      post(-5.8, s.z(.68), 0.55), post(5.8, s.z(.34), 0.55)]
    d["gates"] = [mul(-5.4, s.z(.28), s.hi + 1, 3.0), add(5.4, s.z(.28), s.bonus * 2, 3.0),
                  add(-5.4, s.z(.62), s.bonus, 3.0), mul(5.4, s.z(.62), 3, 3.0),
                  mul(0.0, s.z(.86), 3, 5.0)]
    d["events"] = [dict(t=24.0, kind="rockfall", x=0.0, z=s.z(.54))]
    d["turrets"] = []


def crossfire(s):
    """Alternating firing lanes: each wall leaves a different exposed flank."""
    d, L = s.d, s.L
    d["nav"] = True
    widen(d, s.z(.20), s.z(.90), 8.2, L)
    d["obstacles"] = [wall(-3.0, s.z(.34), 6.0, 0.8), wall(3.0, s.z(.55), 6.0, 0.8),
                      wall(-3.0, s.z(.76), 6.0, 0.8), spikes(5.8, s.z(.43), 2.4, 1.8, 2.0)]
    d["gates"] = [mul(5.2, s.z(.25), s.hi, 3.0), add(-5.2, s.z(.25), s.bonus, 3.0),
                  add(5.2, s.z(.48), s.bonus * 2, 3.0), mul(-5.2, s.z(.68), 3, 3.0),
                  mul(0.0, s.z(.88), 3, 5.0)]
    d["waves"] = d.get("waves", []) + [
        dict(t=12.0, type="sprinter", count=10 + s.n // 10, x=-6.0, z=s.z(.50), ambush=True),
        dict(t=27.0, type="brute", count=4 + s.n // 14, x=6.0, z=s.z(.68), ambush=True)]
    d["events"] = [dict(t=22.0, kind="meteor", x=0.0, z=s.z(.60))]
    d["turrets"] = []


def rotor_gauntlet(s):
    """A timed gauntlet of rotating blades with safe pockets between sweeps."""
    d, L = s.d, s.L
    d["nav"] = True
    widen(d, s.z(.16), s.z(.90), 7.8, L)
    speed = 1.0 + s.n / 150.0
    d["obstacles"] = [dict(kind="rotor", x=-4.2, z=s.z(.34), len=2.0, speed=speed, arms=2),
                      dict(kind="rotor", x=4.2, z=s.z(.52), len=2.0, speed=-speed * 1.1, arms=2),
                      door(0.0, s.z(.70), 5.4, 0.0, period=5.2, open_for=2.6)]
    if s.hard:
        d["obstacles"].append(dict(kind="rotor", x=0.0, z=s.z(.82), len=2.1, speed=speed * 1.25, arms=3))
    d["gates"] = [mul(-5.2, s.z(.24), 3, 3.0), add(5.2, s.z(.24), s.bonus, 3.0),
                  mul(5.2, s.z(.46), s.hi + 1, 3.0), add(-5.2, s.z(.64), s.bonus, 3.0),
                  mul(0.0, s.z(.88), 3, 5.0)]
    d["events"] = [dict(t=26.0, kind="storm", value=7.0)]
    d["turrets"] = []


def staggered_bastion(s):
    """Three staggered palisade rows create a breach-or-flank siege."""
    d, L = s.d, s.L
    d["nav"] = True
    widen(d, s.z(.18), s.z(.92), 8.0, L)
    d["obstacles"] = []
    for row, f in enumerate((.34, .54, .74)):
        side = -1.0 if row % 2 == 0 else 1.0
        d["obstacles"].append(dict(kind="barricade", x=side * 3.7, z=s.z(f),
                                   w=5.8, d=0.8, hp=48 + s.n * 3))
        d["obstacles"].append(post(-side * 5.8, s.z(f + .04), 0.5))
    d["gates"] = [add(-5.2, s.z(.24), s.bonus * 2, 3.0), mul(5.2, s.z(.24), 3, 3.0),
                  mul(5.2, s.z(.44), s.hi + 1, 3.0), add(-5.2, s.z(.64), s.bonus, 3.0),
                  mul(0.0, s.z(.88), 3, 5.0)]
    d["crates"] = d.get("crates", []) + [dict(x=-6.0, z=s.z(.48), hp=18 + s.n, reward="rescue", value=12)]
    d["events"] = [dict(t=28.0, kind="rockfall", x=0.0, z=s.z(.58))]
    d["turrets"] = []


def deepen_defense_lines(built):
    """Move real enemy objectives deeper and extend the walkable lane."""
    for d in built:
        stage_id = int(d.get("id", 0))
        if stage_id < 1 or stage_id > 60 or d.get("mode") in ("ladder", "bonus", "endless"):
            continue
        towers = d.get("towers", [])
        if not towers:
            continue
        delta = round(3.0 + 0.3 * (stage_id % 3), 2)
        new_length = round(float(d["length"]) + delta, 2)
        last = list(d["lane"][-1])
        endpoint = [new_length, last[1]]
        if len(last) > 2:
            endpoint.append(last[2])
        d["lane"].append(endpoint)
        d["length"] = new_length
        old_front = max(float(t["z"]) for t in towers)
        for t in towers:
            t["z"] = round(float(t["z"]) + delta, 2)
        for turret in d.get("turrets", []):
            if old_front - float(turret.get("z", 0.0)) <= 8.0:
                turret["z"] = round(float(turret["z"]) + delta, 2)
        # Keep the last rank of the red legion and any giant guarding that
        # rank attached to the moved fortress; otherwise the new rear gap
        # grows by the full depth extension and the battle front becomes hollow.
        horde = d.get("horde", {})
        if "z1" in horde:
            horde["z1"] = round(float(horde["z1"]) + delta, 2)
        for giant in horde.get("giants", []):
            if old_front - float(giant.get("z", 0.0)) <= 8.0:
                giant["z"] = round(float(giant["z"]) + delta, 2)
        if d.get("boss"):
            d["boss"]["z"] = round(float(d["boss"].get("z", old_front)) + delta, 2)
        d["fortress_depth"] = delta
        d["defense_line_z"] = round(max(float(t["z"]) for t in towers), 2)
    return built


LAYOUTS = [
    ("fork", "مفترق الطريقين", "Forked Road", "يسار: أشواك وكنز\nيمين: طريق آمن", "Left: thorns and riches. Right: safety", fork),
    ("serpent", "الطريق الأفعواني", "Serpent Road", "الطريق يتلوّى: استبق المنعطف", "The road coils: steer ahead", serpent),
    ("doors", "بوابات الإغلاق", "Falling Doors", "الأبواب تنغلق بالتناوب: بدّل جهتك", "Doors shut in turn: switch sides", doors),
    ("survival", "الصمود", "Last Stand", "اصمد حتى ينتهي العدّاد", "Hold until the count ends", survival),
    ("barricade", "خط التحصينات", "Palisade", "صفّ الهدايا خلف التحصين: اكسره بالبطل", "The gifts are behind it: break it with the hero", barricade),
    ("bridges", "الجسور الضيقة", "Narrow Bridges", "وجّه جيشك إلى فم الجسر", "Aim your army at the bridge", bridges),
    ("pistons", "المكابس", "Sweeping Walls", "أطلق حين ينفتح الطريق", "Fire when the way opens", pistons),
    ("chase", "القلعة الهاربة", "Fleeing Keep", "القلعة تتحرك: لاحقها", "The keep rides away: chase it", fleeing_keep),
    ("three", "ثلاث مسارات", "Three Roads", "ثلاثة طرق وثلاث صفقات", "Three roads, three bargains", three_roads),
    ("surprise", "مفاجآت الميدان", "Ambush Field", "البوابات تظهر وتختفي", "Gates come and go", surprises),
    ("pillars", "حقل الأعمدة", "Pillar Field", "الأعمدة تقسم جيشك", "Pillars split your army", pillar_field),
    ("mills", "طاحونتا الموت", "Twin Mills", "مرّ بين الطاحونتين", "Slip between the mills", mills),
    ("flank_canyon", "وادي الضفتين", "Twin-Bank Canyon", "اختر ضفة النهر واعبر الهاوية", "Choose a bank and cross the ravine", flank_canyon),
    ("crossfire", "ممر النيران المتقاطعة", "Crossfire Lanes", "بدّل الجهة مع كل حاجز", "Switch flanks at every barricade", crossfire),
    ("rotor_gauntlet", "دهليز الشفرات", "Rotor Gauntlet", "اعبر بين الشفرات في التوقيت الصحيح", "Time your advance between the blades", rotor_gauntlet),
    ("staggered_bastion", "حصن الطبقات", "Staggered Bastion", "اكسر التحصينات أو التف حولها", "Breach the palisades or flank them", staggered_bastion),
]


def _mirror(d):
    for group in ("gates", "obstacles", "crates", "turrets", "waves", "towers", "events"):
        for item in d.get(group, []):
            if "x" in item:
                item["x"] = -item["x"]
    d["lane"] = [p[:2] + [-p[2]] if len(p) > 2 else p for p in d["lane"]]


# Bosses: how this tyrant has to be fought.
BOSS_PLANS = {8: ("warlord", "totems"), 24: ("dragon", "cover"), 30: ("necro", "pillars"),
              36: ("hunter", "totems_doors"), 48: ("guardian", "totems"), 54: ("frost", "pistons"),
              40: ("necro", "pillars"), 60: ("dragon", "totems_mills")}


def _totems(d):
    """Two flank keeps feed the boss's shield: the army has to split."""
    z = round(d["boss"]["z"] - 3.0, 2)
    hp = max(150, d["towers"][0]["hp"] // 30)
    d["towers"] += [dict(x=side * 3.4, z=z, hp=hp, totem=True) for side in (-1, 1)]


def _boss_stage(d):
    n = d["id"]
    # The campaign runs past the hand-planned lairs: the later ones cycle the
    # same three fight styles through the arena plans, so no two neighbours
    # repeat the same fight.
    if n in BOSS_PLANS:
        kind, plan = BOSS_PLANS[n]
    else:
        keys = sorted(BOSS_PLANS)
        kind, plan = BOSS_PLANS[keys[(n * 7) % len(keys)]]
    d["boss"]["kind"] = kind
    if n == 8:  # the first lair lasts long enough to show all three phases
        d["boss"]["hp_mult"] = round(d["boss"]["hp_mult"] * 1.7, 2)
    if kind == "frost":  # a frozen cannon cannot pay for a full-health drake
        d["boss"]["hp_mult"] = round(d["boss"]["hp_mult"] * 0.9, 2)
    if kind == "guardian":  # the shell eats blows between exposed moments
        d["boss"]["hp_mult"] = round(d["boss"]["hp_mult"] * 0.95, 2)
    s = Stage(d)
    # A lair has to fit the creature: a plaza around the boss instead of a
    # corridor, with cover to break the line and room to dodge its blows.
    d["nav"] = True
    widen(d, s.z(.34), s.z(.94), 7.8, d["length"])
    zj = ((n * 13) % 7 - 3) * 0.012
    xj = ((n * 7) % 5 - 2) * 0.2
    d["gates"] = [mul(-2.4, s.z(.26), s.hi, 2.2), mul(2.4, s.z(.26), s.hi, 2.2), mul(0, s.z(.46 + zj), 2, 2.4),
                  mul(-5.2 + xj, s.z(.60), 2, 2.4), mul(5.2 + xj, s.z(.60), 2, 2.4), mul(0, s.z(.70 - zj), 2, 3.0)]
    d["obstacles"] = [post(-5.2, s.z(.52), .6), post(5.2, s.z(.52), .6)]
    d["crates"] = [dict(x=0.0, z=s.z(.36), hp=20 + n, reward="charge", value=0)]
    d["events"] = [dict(t=28.0, kind="storm", value=5.0)]
    names = {"warlord": ("أمير الحرب", "Warlord"), "necro": ("سيّد الأرواح", "Necromancer"), "dragon": ("التنين", "Dragon"),
             "frost": ("تنين الجليد", "Frost Drake"), "guardian": ("حارس الصخور", "Rock Guardian"), "hunter": ("الصياد", "The Hunter")}
    ar, en = names[kind]
    d["adventure"] = "boss"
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


# ---------------------------------------------------------------- true routes
# The six layouts below opt into "nav": the simulation builds a walkable map
# from the road envelope minus its walls and pits, so the army really chooses
# between routes instead of following one corridor.


def crossroads(s):
    """The road opens into a plaza and splits three ways: thorns, tithe, or the
    long way round. The chasms between the roads are new ground, not paint."""
    d, L = s.d, s.L
    d["nav"] = True
    a, b = s.z(.30), s.z(.74)
    widen(d, a, b, 8.6, L)
    mid = (a + b) * 0.5
    span = b - a - 2.6
    d["obstacles"] = [pit(-2.8, mid, 0.8, span), pit(2.8, mid, 0.8, span)]
    d["gates"] = [mul(-5.9, s.z(.42), s.hi + 1, 3.1), add(-5.9, s.z(.52), s.bonus, 3.4),
                  add(0.0, s.z(.40), s.bonus * 2, 4.3), mul(0.0, s.z(.62), 2, 4.3),
                  mul(5.9, s.z(.42), 2, 3.1), add(5.9, s.z(.66), s.bonus, 3.4),
                  mul(0.0, s.z(.84), 3, 5.3)]
    d["turrets"] = []
    d["events"] = [dict(t=22.0, kind="rockfall", x=0.0, z=s.z(.52))]
    if s.n >= 33:
        d["obstacles"][1]["kind"] = "rift"
    if s.hard:
        d["obstacles"].append(dict(kind="rotor", x=-5.9, z=s.z(.47), len=1.6, speed=1.4, arms=2))
        d["obstacles"].append(dict(kind="rotor", x=5.9, z=s.z(.55), len=1.6, speed=-1.4, arms=2))


def viaduct(s):
    """Two roads with a chasm between them, joined by two narrow bridges. One
    side pays in multipliers, the other in soldiers: commit, or split."""
    d, L = s.d, s.L
    d["nav"] = True
    top, bottom = s.z(.20), s.z(.82)
    widen(d, top, bottom, 8.2, L)
    deck = 1.5
    bridges = (s.z(.40), s.z(.62))
    spans = [[top + 0.4, bridges[0] - deck], [bridges[0] + deck, bridges[1] - deck], [bridges[1] + deck, bottom - 0.4]]
    d["obstacles"] = [pit(0.0, (a + b) * 0.5, 3.2, max(0.6, b - a)) for a, b in spans]
    for z in bridges:
        d["obstacles"].append(post(-1.75, z, 0.32))
        d["obstacles"].append(post(1.75, z, 0.32))
        d["gates"].append(mul(0.0, z, 2, 2.2))
    d["gates"] += [mul(-5.4, s.z(.34), s.hi + 1, 3.4), add(-5.4, s.z(.56), s.bonus, 3.4),
                   add(5.4, s.z(.34), s.bonus * 2, 3.4), mul(5.4, s.z(.56), 3, 3.4),
                   mul(-5.4, s.z(.74), 2, 3.7), mul(5.4, s.z(.74), 2, 3.7)]
    d["turrets"] = []
    if s.hard:
        d["obstacles"][1]["kind"] = "rift"
        d["obstacles"].append(dict(kind="spikes", x=-5.4, z=s.z(.48), w=3.0, d=1.6, dps=2.5))


def arena(s):
    """An open fighting square: no corridor to hide in, pillars to break the
    line, and gates in the corners."""
    d, L = s.d, s.L
    d["nav"] = True
    top, bottom = s.z(.18), s.z(.80)
    widen(d, top, bottom, 9.2, L)
    obs = [door(-5.4, top + 1.2, 3.4, 0.0), door(5.4, top + 1.2, 3.4, 2.2)]
    for k, x in enumerate((-6.2, -3.1, 0.0, 3.1, 6.2)):
        obs.append(post(x, s.z(.36) + (k % 2) * 1.6, 0.52))
        obs.append(post(x, s.z(.66) - (k % 2) * 1.6, 0.52))
    if s.hard:
        obs.append(dict(kind="rotor", x=0.0, z=s.z(.51), len=2.0, speed=1.5, arms=2))
    d["obstacles"] = obs
    d["gates"] = [mul(-6.4, s.z(.30), s.hi, 3.4), add(6.4, s.z(.30), s.bonus * 2, 3.4),
                  mul(0.0, s.z(.48), s.hi + 1, 4.7),
                  add(-6.4, s.z(.70), s.bonus, 3.4), mul(6.4, s.z(.70), s.hi, 3.4),
                  mul(0.0, s.z(.86), 3, 5.4)]
    d["crates"] = d.get("crates", []) + [dict(x=-6.4, z=s.z(.70), hp=18 + s.n, reward="rescue", value=12)]
    d["events"] = [dict(t=20.0, kind="meteor", x=-3.0, z=s.z(.45)), dict(t=38.0, kind="meteor", x=3.0, z=s.z(.60))]
    # The horde holds the square itself, so the fight is in the open.
    d["horde"] = {"z0": s.z(.30), "z1": s.z(.66), "brutes": True}
    for k in range(3):
        d["waves"].append(dict(t=10.0 + k * 11.0, type="brute" if k % 2 else "sprinter",
                               count=(3 if k % 2 else 8) + s.n // 12,
                               x=(-6.0 if k % 2 else 6.0), z=s.z(.44) + k * 0.8, ambush=True))
    d["turrets"] = []


def labyrinth(s):
    """Two walls that reach from alternate sides, one row with two ways
    through, and pockets that reward the detour. Real gaps, wide enough for an
    army to pour through, and the lower half left open to form up in."""
    d, L = s.d, s.L
    d["nav"] = True
    widen(d, s.z(.24), s.z(.94), 7.6, L)
    obs = []
    for f, side in ((.42, -1), (.62, 1)):
        z = s.z(f)
        if side < 0:
            obs.append(wall(-2.7, z, 7.6, 0.8))
        else:
            obs.append(wall(2.7, z, 7.6, 0.8))
    # One row offers two ways through: the short guarded one, the long plain one.
    z = s.z(.80)
    obs += [wall(-6.2, z, 2.6, 0.8), wall(0.0, z, 3.2, 0.8), wall(6.2, z, 2.6, 0.8)]
    # Pockets off the main path, with a bonus gate tucked inside each.
    obs += [wall(-6.4, s.z(.52), 2.4, 0.8), wall(6.4, s.z(.70), 2.4, 0.8)]
    d["events"] = [dict(t=26.0, kind="storm", value=6.0)]
    if s.hard:
        obs.append(dict(kind="spikes", x=4.6, z=s.z(.74), w=3.2, d=1.4, dps=3.0))
    d["obstacles"] = obs
    d["gates"] = [mul(-4.6, s.z(.17), 2, 3.4), add(4.6, s.z(.17), s.bonus, 3.4),
                  mul(4.8, s.z(.36), s.hi + 1, 3.4), mul(-4.8, s.z(.55), 2, 3.4),
                  mul(-5.2, s.z(.72), s.hi, 3.4), add(5.2, s.z(.72), s.bonus, 3.4),
                  mul(-4.0, s.z(.88), 2, 3.4), mul(4.0, s.z(.88), 2, 3.4),
                  mul(0.0, s.z(.96), 3, 4.6)]
    d["turrets"] = []
    if "horde" in d:
        d["horde"]["fill"] = min(float(d["horde"].get("fill", 1.0)), 0.62 if s.hard else 0.75)
    thin_out(d, 0.5 if s.hard else 0.7)


def causeway(s):
    """Two bridges over one chasm. The rich one falls at 14 s; a shortcut opens
    later. Rerouting happens in front of the player, not on paper."""
    d, L = s.d, s.L
    d["nav"] = True
    top, bottom = s.z(.22), s.z(.86)
    widen(d, top, bottom, 8.4, L)
    deck = 1.6
    left_x, right_x = -3.0, 3.0
    obs = []
    # A chasm down the middle, cut by two bridge decks.
    for z in (s.z(.42), s.z(.66)):
        obs.append(pit(0.0, z - 1.9, 3.4, 3.0))
        obs.append(pit(0.0, z + 1.9, 3.4, 3.0))
    obs.append(pit(0.0, s.z(.54), 3.4, 1.2))
    # The left bridge carries stone until it drops; the right one is plain.
    obs.append(dict(kind="wall", x=left_x, z=s.z(.58), w=2.6, d=0.7, collapse_at=14.0))
    # A walled shortcut with the best gate behind it, opened at 20 s.
    obs.append(dict(kind="wall", x=6.0, z=s.z(.50), w=2.0, d=0.7, opens_at=20.0))
    d["obstacles"] = obs
    d["gates"] = [mul(left_x, s.z(.30), s.hi + 1, 3.4), add(left_x, s.z(.50), s.bonus * 2, 3.4),
                  mul(right_x, s.z(.36), 2, 3.4), add(right_x, s.z(.58), s.bonus, 3.4),
                  mul(right_x, s.z(.74), s.hi, 3.7),
                  mul(6.0, s.z(.58), s.hi + 1, 3.1),
                  mul(0.0, s.z(.94), 3, 5.4)]
    d["turrets"] = []
    d["events"] = [dict(t=24.0, kind="meteor", x=right_x, z=s.z(.60))]
    if s.hard:
        d["obstacles"][0]["kind"] = "rift"
        d["obstacles"].append(dict(kind="rotor", x=right_x, z=s.z(.66), len=1.5, speed=1.6, arms=2))


def hunt(s):
    """The keep runs. An open field, no castle to stand in front of: chase it
    down while it dodges across the road."""
    d, L = s.d, s.L
    d["nav"] = True
    widen(d, s.z(.12), s.z(.96), 8.8, L)
    for t in d["towers"]:
        t["flee"] = True
        t["flee_speed"] = round(1.1 + s.n / 90.0, 2)
        t["move"] = {}
    d["obstacles"] = [post(x, s.z(f), 0.46) for f in (.30, .52, .74) for x in (-5.6, -2.0, 2.0, 5.6)]
    if s.hard:
        d["obstacles"].append(dict(kind="rotor", x=0.0, z=s.z(.62), len=2.0, speed=1.5, arms=2))
    d["gates"] = [mul(-6.0, s.z(.24), 2, 3.4), add(6.0, s.z(.24), s.bonus, 3.4),
                  mul(0.0, s.z(.40), s.hi + 1, 4.7), mul(-6.0, s.z(.62), s.hi, 3.4),
                  add(6.0, s.z(.62), s.bonus, 3.4), mul(0.0, s.z(.86), 3, 5.4)]
    # No marching legion: the chase is the stage, and its keep brings its own
    # guards. A horde would simply walk past the hunters to the cannon.
    d["horde"] = {}
    d["turrets"] = []
    d["events"] = [dict(t=14.0, kind="storm", value=7.0)]
    d["crates"] = d.get("crates", []) + [dict(x=-5.6, z=s.z(.52), hp=16 + s.n, reward="rescue", value=12)]
    d["stage_ar"], d["stage_en"] = "المطاردة", "The Hunt"
    d["hint_ar"], d["hint_en"] = "القلعة تهرب: اقتطع طريقها بالمدفع", "The keep runs: cut it off with the cannon"


# Stages with a design of their own, outside the rotation.
FIXED = {
    5: ("crossroads", "الملتقى", "The Crossroads", "ثلاثة طرق: أشواك، عطاء، أو اللفة الطويلة",
        "Three roads: thorns, tithe, or the long way", crossroads),
    6: ("viaduct", "الجسران", "Twin Viaducts", "طريقان يفصلهما هاوية: اعبر بجسر أو اثبت على جهة",
        "Two roads over one chasm: cross, or hold a side", viaduct),
    7: ("ramparts", "الأسوار الثلاثة", "Three Ramparts", "التف حول الحاجز أو اخترقه", "Go round, or break through", ramparts),
    13: ("labyrinth", "المتاهة", "The Labyrinth", "طرق مسدودة وممران ناجحان: اختر",
         "Dead ends and two ways through: choose", labyrinth),
    14: ("arena", "الساحة", "The Arena", "عراك في العراء: لا ممر تحتمي به", "A fight in the open: no corridor to hide in", arena),
    15: ("causeway", "الطريق المنهار", "The Falling Road", "الجسر الغني يسقط بعد 14 ثانية",
         "The rich bridge falls at 14 seconds", causeway),
    17: ("hunt", "المطاردة", "The Hunt", "القلعة تهرب: اقتطع طريقها بالمدفع", "The keep runs: cut it off with the cannon", hunt),
    33: ("crossroads", "الملتقى", "The Crossroads", "ثلاثة طرق: أشواك، عطاء، أو اللفة الطويلة",
         "Three roads: thorns, tithe, or the long way", crossroads),
    41: ("viaduct", "الجسران", "Twin Viaducts", "طريقان يفصلهما هاوية: اعبر بجسر أو اثبت على جهة",
         "Two roads over one chasm: cross, or hold a side", viaduct),
    44: ("arena", "الساحة", "The Arena", "عراك في العراء: لا ممر تحتمي به", "A fight in the open: no corridor to hide in", arena),
    45: ("causeway", "الطريق المنهار", "The Falling Road", "الجسر الغني يسقط بعد 14 ثانية",
         "The rich bridge falls at 14 seconds", causeway),
    47: ("hunt", "المطاردة", "The Hunt", "القلعة تهرب: اقتطع طريقها بالمدفع", "The keep runs: cut it off with the cannon", hunt),
    51: ("labyrinth", "المتاهة", "The Labyrinth", "طرق مسدودة وممران ناجحان: اختر",
         "Dead ends and two ways through: choose", labyrinth),
}


ADVENTURE_OF = {
    "fork": "branching", "serpent": "timing", "doors": "timing", "survival": "survival",
    "barricade": "siege_treasure", "bridges": "bridges", "pistons": "timing", "chase": "chase",
    "three": "branching", "surprise": "ambush", "pillars": "open_field", "mills": "timing",
    "crossroads": "branching", "viaduct": "bridges", "arena": "arena", "labyrinth": "maze",
    "causeway": "bridges", "hunt": "chase", "ramparts": "siege_treasure", "maze": "maze",
    "flank_canyon": "bridges", "crossfire": "ambush", "rotor_gauntlet": "timing", "staggered_bastion": "siege_treasure",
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
        if not d.get("events"):
            # Timing roads get a storm to ride; blunt roads get falling rock.
            if key in ("serpent", "doors", "pistons", "mills", "chase"):
                d["events"] = [dict(t=22.0, kind="storm", value=6.0)]
            else:
                d["events"] = [dict(t=26.0, kind="rockfall", x=0.0, z=round(d["length"] * 0.5, 2))]
        if visit % 2 == 1:
            _mirror(d)
            if key == "fork":
                hint_ar, hint_en = "يمين: أشواك وكنز\nيسار: طريق آمن", "Right: thorns and riches. Left: safety"
        d["layout"] = key
        d["adventure"] = ADVENTURE_OF.get(key, key)
        d["stage_ar"], d["stage_en"] = ar, en
        d["hint_ar"], d["hint_en"] = hint_ar, hint_en
        d["waves"].sort(key=lambda w: w["t"])
    return built
