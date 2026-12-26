#!/usr/bin/env python3
"""Writes docs/STAGES60_AR.md: one honest row per campaign stage (1..60),
read straight from the level JSON the game ships. Run from anywhere:

    python3 tools/stage_report.py
"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "STAGES60_AR.md"

MUTATOR_AR = {
    "gold_rush": "ذهب المضاعفات ×2 عند الشوكات",
    "second_wind": "ريح ثانية: شفاء وظهور عند تخطي الجبهة 55٪",
    "meteor_rain": "مطر نيزكي دوري على أزحم نقطة",
    "heavy_volley": "المدفع أسرع بـ30٪",
    "swift_stream": "جنود اللاعب أسرع بـ25٪",
    "iron_keep": "أبراج العدو أضعف بـ30٪",
}

FORK_AR = {"road": "طريق مأمون/قوة", "treasure": "كنز/خطر", "sacrifice": "تضحية/قوة"}


def lane_shape(d) -> str:
    # Lane points are [z, half_width, centre_x]: depth first, sideways third.
    lane = d.get("lane", [])
    if len(lane) <= 2:
        return "مستقيم"

    def cen(p):
        return float(p[2]) if len(p) > 2 else 0.0

    z0, c0 = float(lane[0][0]), cen(lane[0])
    z1, c1 = float(lane[-1][0]), cen(lane[-1])
    dev = 0.0
    for pt in lane[1:-1]:
        t = 0.0 if z1 == z0 else (float(pt[0]) - z0) / (z1 - z0)
        dev = max(dev, abs(cen(pt) - (c0 + (c1 - c0) * t)))
    if dev < 0.4:
        return "مستقيم تقريباً"
    if dev < 1.6:
        return "انحناءة واحدة"
    return "انحناءة عميقة / S"


def tower_pattern(d) -> str:
    tw = d.get("towers", [])
    if not tw:
        return "بلا أبراج"
    if len(tw) == 1:
        return "قلعة وحيدة في العمق"
    zs = sorted(t["z"] for t in tw)
    span = zs[-1] - zs[0]
    if span < 2.0:
        return "زوج/صف عند خط واحد"
    return "دفاعات متدرجة العمق"


def enemy_types(d) -> str:
    types = set()
    for w in d.get("waves", []):
        types.add(w.get("type", "?"))
    for t in d.get("towers", []):
        sp = t.get("spawn") or {}
        if "type" in sp:
            types.add(sp["type"])
    boss = d.get("boss") or {}
    if boss.get("kind"):
        types.add("زعيم:" + boss["kind"])
    return "، ".join(sorted(types)) or "—"


def events_of(d) -> str:
    ev = d.get("events") or d.get("world_events") or []
    kinds = sorted({e.get("kind", "?") for e in ev if isinstance(e, dict)})
    return "، ".join(kinds) if kinds else "—"


def forks_of(d) -> str:
    fk = d.get("forks") or []
    if not fk:
        return "—"
    return " + ".join(FORK_AR.get(f.get("kind", "?"), f.get("kind", "?")) for f in fk)


def gates_of(d) -> str:
    gs = d.get("gates", [])
    if not gs:
        return "—"
    mults = []
    for g in gs:
        for e in g.get("effects", []):
            if e.get("type") == "multiply":
                mults.append("×%s" % e.get("value"))
    return "%d بوابة (%s)" % (len(gs), "، ".join(mults) or "جوائز جمع")


def neighbours_diff(rows, i):
    keys = ["theme", "mode", "shape", "towers", "mutator", "forks", "boss"]
    diffs = []
    for j in (i - 1, i + 1):
        if 0 <= j < len(rows):
            diffs.append(sum(1 for k in keys if rows[i][k] != rows[j][k]))
    return min(diffs) if diffs else 0


def main() -> None:
    rows = []
    for n in range(1, 61):
        d = json.loads((ROOT / "data" / "levels" / f"level_{n:02d}.json").read_text(encoding="utf-8"))
        boss = (d.get("boss") or {}).get("kind", "—")
        ladder = d.get("ladder") or {}
        if ladder.get("boss"):
            boss = "سلّم:" + ladder["boss"]
        row = {
            "id": n,
            "theme": d.get("theme", "?"),
            "mode": d.get("mode", "siege"),
            "shape": lane_shape(d),
            "len": d.get("length"),
            "towers": tower_pattern(d),
            "gates": gates_of(d),
            "forks": forks_of(d),
            "mutator": MUTATOR_AR.get(d.get("mutator", ""), "—"),
            "boss": boss,
            "enemies": enemy_types(d),
            "events": events_of(d),
            "ep": d.get("enemy_power", 1.0),
            "waves": sum(int(w.get("count", 0)) for w in d.get("waves", [])),
        }
        rows.append(row)

    lines = []
    lines.append("# تقرير مراحل الحملة الستون (١–٦٠)")
    lines.append("")
    lines.append("مولّد آلياً من ملفات JSON التي تشحنها اللعبة (`tools/stage_report.py`)،")
    lines.append("فكل رقم هنا قابل للتحقق من `data/levels/level_NN.json` مباشرة.")
    lines.append("")
    lines.append("**ملاحظة صدق:** المراحل تُبنى من عائلات تخطيط مشتركة (مسارات مستقيمة/منحنية،")
    lines.append("أبراج مفردة/مزدوجة/متدرجة) ثم تُنوَّع لكل مرحلة عبر: الشكل والانحناء، نمط الأبراج،")
    lines.append("البوابات وجوائزها، الشوكات (الفوركات) بأسعارها، قانون المرحلة (المُتحوِّل)،")
    lines.append("أحداث العالم، نوع الزعيم، وأعداء الموجات. العمود الأخير يقيس فعلياً في كم بُعداً")
    lines.append("تختلف المرحلة عن أقرب جارتها؛ لا توجد مرحلتان متجاورتان متطابقتان في كل شيء،")
    lines.append("لكن الادعاء بأنها ٦٠ تصميماً مستقلاً تماماً سيكون مبالغة — التنويع حقيقي ومقاس،")
    lines.append("والتكرار البنيوي موجود ومعلن هنا بدل إخفائه.")
    lines.append("")
    lines.append("| # | العالم | النمط | شكل المسار | العمق | الأبراج | البوابات | الشوكات | قانون المرحلة | الزعيم | أبرز الأعداء | أحداث العالم | قوة العدو | أمواج | الاختلاف عن أقرب جار |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    for i, r in enumerate(rows):
        lines.append(
            "| {id} | {theme} | {mode} | {shape} | {len} | {towers} | {gates} | {forks} | {mutator} | {boss} | {enemies} | {events} | {ep} | {waves} | {diff} أبعاد |".format(
                diff=neighbours_diff(rows, i), **r
            )
        )
    lines.append("")
    distinct = sum(1 for i in range(len(rows)) if neighbours_diff(rows, i) >= 2)
    lines.append(f"**الخلاصة:** {distinct} من ٦٠ مرحلة تختلف عن أقرب جارة في بُعدين على الأقل")
    lines.append("(عالم/نمط/شكل/أبراج/قانون/شوكات/زعيم). الأبعاد تُقرأ من البيانات لا من الانطباع.")
    lines.append("")
    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"wrote {OUT} ({len(rows)} stages, {distinct} differ in >=2 dims)")


if __name__ == "__main__":
    main()
