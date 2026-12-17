#!/usr/bin/env python3
"""Reproducible baseline/proposal comparison; catalog costs are parsed from game data.

Static collection-only estimates, NOT a playthrough: no quests, gathering, spending,
construction/research timers, gate unlocks or resource changes during the wait.
Run: python3 tools/economy_simulation.py [output.md]
"""
import ast
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEYS = ('food', 'wood', 'stone', 'iron', 'gold')
PRODUCERS = {'farm': ('food', 8, 6), 'lumber': ('wood', 8, 6),
             'quarry': ('stone', 6, 5), 'iron_mine': ('iron', 4, 4),
             'gold_mine': ('gold', 4, 3)}
SCENARIOS = [
    ('بداية جديدة', {'castle': 1}, {'food': 800, 'wood': 900, 'stone': 400, 'iron': 200, 'gold': 350}, {}, 0, 0, 0),
    ('توسع مبكر', {'castle': 2, 'farm': 2, 'lumber': 1, 'quarry': 1}, {}, {}, 0, 0, 0),
    ('متوسط', {'castle': 5, 'warehouse': 2, 'farm': 4, 'lumber': 3, 'quarry': 3, 'iron_mine': 2, 'gold_mine': 2}, {}, {}, 0, 0, 0),
    ('متقدم', {'castle': 10, 'warehouse': 8, 'farm': 9, 'lumber': 8, 'quarry': 8, 'iron_mine': 7, 'gold_mine': 7}, {}, {}, 0, 0, 0),
    ('جيش وجرحى', {'castle': 5, 'farm': 3, 'lumber': 3, 'quarry': 2, 'iron_mine': 1, 'gold_mine': 1}, {}, {}, 100, 20, 0),
    ('مخزن ممتلئ', {'castle': 2, 'warehouse': 1, 'farm': 2, 'lumber': 1}, {'full': True}, {}, 0, 0, 0),
    ('أبحاث إنتاج', {'castle': 6, 'warehouse': 3, 'farm': 4, 'lumber': 4, 'quarry': 3, 'iron_mine': 2, 'gold_mine': 3}, {}, {'food': 3, 'wood': 2, 'stone': 1, 'gold': 4}, 0, 0, 0),
    ('غياب 24 ساعة', {'castle': 4, 'warehouse': 2, 'farm': 3, 'lumber': 2, 'quarry': 2, 'iron_mine': 1, 'gold_mine': 1}, {}, {}, 12, 4, 24),
]

def catalog():
    text = (ROOT / 'scripts/autoload/Catalog.gd').read_text(encoding='utf8')
    rows = re.findall(r'^\s*_b\("([^"]+)",\s*"([^"]+)",\s*"[^"]+",\s*"[^"]+",\s*(\{[^}]*\})', text, re.M)
    result = [(ident, name, ast.literal_eval(cost)) for ident, name, cost in rows]
    assert len(result) == 16, f'catalog changed: {len(result)} buildings'
    return result

def costs(base, level, factor):
    return {k: math.floor(v * factor ** (level - 1) + 0.5) for k, v in base.items()}

def caps(buildings):
    base = 4000 + 1500 * buildings.get('castle', 0) + 2500 * buildings.get('warehouse', 0)
    return dict(food=base, wood=base, stone=base, iron=int(base * .7), gold=int(base * .6))

def rates(buildings, research, factor, legacy):
    result = {k: 0.0 for k in KEYS}
    for ident, (key, base, slope) in PRODUCERS.items():
        level = buildings.get(ident, 0)
        if level > 0:
            result[key] += (base + slope * level) * factor
    for key, level in research.items():
        value = result[key] * (1 + .06 * level)
        result[key] = float(int(value)) if legacy else value
    return result

def run_ticks(stock, cap, prod, upkeep, seconds, step, legacy):
    stock = stock.copy()
    fractions = {k: 0.0 for k in KEYS}
    elapsed = 0.0
    while elapsed < seconds:
        dt = min(step, seconds - elapsed) / 3600.0
        if legacy:
            fractions['food'] = max(-1.0, fractions['food'] - upkeep * dt)
        for key in KEYS:
            fractions[key] += prod[key] * dt - (upkeep * dt if key == 'food' and not legacy else 0.0)
            whole = int(fractions[key])
            if legacy:
                if whole > 0:
                    stock[key] += whole
                    fractions[key] -= whole
            elif whole != 0:
                stock[key] += whole
                fractions[key] -= whole
            stock[key] = max(0, min(cap[key], stock[key]))
            if not legacy and key == 'food' and stock[key] == 0 and fractions[key] < 0:
                fractions[key] = 0.0
        elapsed += min(step, seconds - elapsed)
    return stock, fractions


def collect_time(cost, stock, cap, prod, upkeep, legacy):
    # Simultaneous passive gains from the stated initial stock. Legacy _produce
    # never removes whole food for negative net production. Current fix does.
    elapsed = 0.0
    for key, need in cost.items():
        if need > cap[key]:
            return math.inf
        rate = prod[key] - (upkeep if key == 'food' else 0)
        if stock[key] < need:
            if rate <= 0:
                return math.inf
            elapsed = max(elapsed, (need - stock[key]) / rate)
    if not legacy and 'food' in cost and prod['food'] < upkeep and stock['food'] + (prod['food'] - upkeep) * elapsed < cost['food'] - 1e-9:
        return math.inf
    return elapsed

def fmt(cost):
    return ', '.join(f'{k}:{v}' for k, v in cost.items())

def hours(x):
    return '∞' if math.isinf(x) else f'{x:.2f}'

def main():
    buildings = catalog()
    lines = ['# محاكاة اقتصاد قابلة للتكرار', '',
      'المصدر: تكاليف Catalog.gd؛ المقارنة 1.45 و100% مقابل 1.10 و120%. تقريب التكلفة للأقرب ونصف القيمة للأعلى. المستويات هي المستوى المستهدف.',
      'الوقت بالساعات لإنتاج تكلفة واحدة بالتوازي من المخزون والمنتجين المحددين لكل سيناريو. ∞ يعني موردًا ناقصًا بلا إنتاج صافٍ أو تكلفة تتجاوز السعة. لا تُنمذج المهام والغنائم أو توقيت البناء أو فتح المناطق والمتطلبات أو إنفاقًا آخر؛ هذه ليست محاكاة مسار تقدم كامل.',
      'اللعبة تخزن مبنى واحدًا لكل معرّف في قاموس، ولا يوجد نظام نسخ متعددة من النوع نفسه. المستويات المفترضة لا تعني أن جميع الترقيات مسموحة حالياً. دار التحالف متاحة عند فتح منطقتها؛ تجارة الإمارات الآلية غير مشمولة في المحاكاة.',
      'مخزون البداية مطابق للعبة الجديدة؛ السيناريوهات الأخرى تبدأ بمخزون صفري إلا إذا ذُكر خلاف ذلك. الأعداد الكسرية تعرض دقة النقطة العائمة ولا تقرّبها إلى وحدة. احتساب الاستهلاك القديم يصف العيب الموجود: الطعام لا يُخصم من المخزون عند صافي سالب؛ الجديد يحتسب 0.12 لكل جندي وجريح/ساعة. عند الغياب تحد اللعبة الإنتاج إلى 8 ساعات؛ النموذج السابق يسوّي المؤقت أولًا، والحالي يقسم الفترة عند أحداث البناء والبحث والتدريب؛ سيناريوهات الجدول تفترض عدم وجود مؤقتات نشطة. الأبحاث السابقة كانت تُقصّ إلى عدد صحيح.', '',
      '## إنتاج المباني في الساعة قبل → بعد', '', '| مورد | مبنى | ' + ' | '.join(str(x) for x in range(1, 11)) + ' |', '|---|---|' + '---|' * 10]
    for ident, (key, base, slope) in PRODUCERS.items():
        lines.append('| %s | %s | %s |' % (key, ident, ' | '.join(f'{base+slope*l} → {(base+slope*l)*1.2:g}' for l in range(1, 11))))
    lines += ['', '## السيناريوهات: الإنتاج الإجمالي والمخزون والقدرة', '']
    prepared = []
    for name, owned, initial, research, army, wounded, offline in SCENARIOS:
        cap = caps(owned)
        stock = {k: cap[k] if initial.get('full') else int(initial.get(k, 0)) for k in KEYS}
        old = rates(owned, research, 1., True)
        new = rates(owned, research, 1.2, False)
        upkeep = .12 * (army + wounded)
        lines += [f'### {name}', f'- المباني: `{owned}`؛ الأبحاث: `{research}`؛ الجيش {army}، الجرحى {wounded}؛ الاستهلاك {upkeep:g}/ساعة.',
                  f'- المخزون الابتدائي: `{stock}`؛ السعة: `{cap}`.',
                  f'- الإنتاج الإجمالي القديم: `{old}`؛ الجديد: `{new}`. الصافي الغذائي الجديد = {new["food"] - upkeep:g}/ساعة.']
        tick_old = run_ticks(stock, cap, old, upkeep, 3600, 1, True)
        tick_new = run_ticks(stock, cap, new, upkeep, 3600, 1, False)
        lines.append(f'- محاكاة 3600 تحديث كل ثانية، (المخزون، الكسور) القديم: `{tick_old}`؛ الجديد: `{tick_new}`.')
        if offline:
            duration = min(offline, 8) * 3600
            offline_old = run_ticks(stock, cap, old, upkeep, duration, duration, True)
            offline_new = run_ticks(stock, cap, new, upkeep, duration, duration, False)
            lines.append(f'- غياب {offline} ساعة يقتصر على 8 ساعات بتحديث واحد؛ (المخزون، الكسور) القديم: `{offline_old}`؛ الجديد: `{offline_new}`.')
        prepared.append((stock, cap, old, new, upkeep))
    lines += ['', '## جميع المباني والمستويات: التكلفة وأوقات التجميع', '', 'الانخفاض لكل مورد = القديم − الجديد؛ النسبة من تكلفته القديمة. لا تشمل التكاليف الصفرية.', '']
    for ident, name, base in buildings:
        lines += [f'### {name} ({ident})', '| المستوى | القديم | الجديد | الانخفاض (%) | ' + ' | '.join(s[0] for s in SCENARIOS) + ' |', '|---:|---|---|---|' + '---|'*len(SCENARIOS)]
        for level in range(1, 11):
            oldcost, newcost = costs(base,level,1.45), costs(base,level,1.10)
            delta = ', '.join(f'{k}:{oldcost[k]-newcost[k]} ({100*(oldcost[k]-newcost[k])/oldcost[k]:.1f}%)' for k in base)
            times = []
            for stock, cap, old, new, upkeep in prepared:
                times.append(hours(collect_time(oldcost,stock,cap,old,upkeep,True))+' → '+hours(collect_time(newcost,stock,cap,new,upkeep,False)))
            lines.append(f'| {level} | {fmt(oldcost)} | {fmt(newcost)} | {delta} | ' + ' | '.join(times) + ' |')
        lines.append('')
    lines += ['## الحدود', 'الأرقام افتراضات ثابتة للحساب لا نتائج تشغيل محرك Godot. لا تشكل تحققًا من الحفظ أو اختبارًا للعبة؛ اختبارات Godot منفصلة.']
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'docs/economy_simulation.md'
    target.write_text('\n'.join(lines)+'\n',encoding='utf8')
    print(f'{target}: {len(buildings)} buildings, 10 levels, {len(SCENARIOS)} scenarios')
if __name__ == '__main__': main()
