# المملكة النشطة — تحويل اللعب من الانتظار إلى الفعل (المراحل A→E)

**الفرع:** `arena/86946070-malekwars-android`
**نقطة البداية:** `8f93127` (نهاية عمل المباني والقلعة — لم يُلمس)
**النطاق:** خمس مراحل مرتّبة، كل مرحلة التزام مستقل، ولا تغيير في اقتصاد الانتظار
(`EconomyMath.production_for` لم يُعدّل ولا حرفًا).

**ملف مرافق:** `kingdom_active_gameplay_sources.md` يعرض المحتوى النهائي الكامل لكل ملف
معدّل أو جديد (5529 سطرًا) مع خريطة المراحل لكل ملف.

---

## 1. جدول الالتزامات

| # | الالتزام | المرحلة | الملفات |
|---|----------|---------|---------|
| 1 | `b18ddc6` | A — النقر لتحريك الملك | `KingdomController.gd`, `TutorialDirector.gd` |
| 2 | `8e22905` | B — الجمع اليدوي والطاقة والزر السياقي | `KingdomController.gd`, `GameState.gd`, `Loc.gd` |
| 3 | `bd89afd` | C — دورة المزرعة ومقاييس المناجم | `KingdomController.gd`, `Loc.gd` |
| 4 | `8bcc756` | C — ضبط طول سطر مساعد التغذية الراجعة (lint) | `KingdomController.gd` |
| 5 | `9e76b10` | D — السحب والإفلات + حفظ v6 | `KingdomController.gd`, `GameState.gd`, `SaveSystem.gd`, `runtime_tests.gd`, `test_world_gather.gd`, `test_active_kingdom.gd`, `android.yml` |
| 6 | `a14f3e7` | E — المهام اليومية النشطة وتقدّمها | `QuestManager.gd`, `ProgressRules.gd`, `Loc.gd`, `KingdomController.gd`, `test_active_kingdom.gd` |
| 7 | `2e61530` | ضبط تسمية `_press_pos`/`_snap_grid` + حماية الحصاد | `KingdomController.gd` |
| 8 | `8096b06` | D — استعادة سحب فُقد حدث إفلاته (فأرة) | `KingdomController.gd` |
| 9 | `f6fd619` | C — رسم تعبئة المقياس أمام مسارها بعد تدويرها نحو الكاميرا | `KingdomController.gd` |

لا يوجد `git reset` ولا `git clean`، ولا حذف لأي ملف، ولم يُعاد تنفيذ عمل الشخصيات أو
المباني السابق.

التزامات التوثيق المرافقة: `d4e259f` (هذا التقرير)، `177fdeb` (دمج التزام استعادة السحب في
الملحق)، `47e2db8` (سطران في لوحة حالة التطوير).

---

## 2. دورة اللعب كما تُلعب الآن

1. **المس أرضًا فارغة** ⇒ الملك مالك يمشي إلى هناك عبر شبكة التنقّل نفسها التي يستخدمها
   العمال (`KingdomPathPlanner`)، فيلتف حول القلعة بدل اختراقها، وتظهر حلقة أرضية
   (`HeroCommandMarker`) عند نقطة الوصول.
   نقرة البطل نفسها ما زالت تفتح بطاقة البطل؛ ولا يحدث التوجيه إلا عندما لا يصطدم
   النقر بأي بطل أو وحدة أو مبنى.
2. **اقترب من موقع إنتاج ⇒ يظهر زر واحد** أعلى شريط التنقّل مع عدّاد الطاقة:
   - مزرعة: `ازرع` (5 طعام) ⇒ `ينمو Nث` (20 ثانية) ⇒ `احصد`.
   - منشرة: `اجمع خشبًا`.
   - محجر / منجم حديد / منجم ذهب: `استخرج NN%` — كل ضربة +0.2، وعند امتلاء المقياس
     يُصرف المبلغ ويُصفَّر المقياس.
3. **كل فعل** يكلّف 12 طاقة (سقف 100، تجديد 4/ث) وله تهدئة ثانية واحدة، ويلعب مقطع عمل
   البطل، ويُظهر حمولة `manual_cargo` تُحرَّر بعد 0.9 ثانية، وأثرًا فوريًا
   (`CombatVfx.melee_hit`) وصوتًا ورسالة عربية.
4. **اسحب مبنى** (ضغط مطوّل 0.4 ثانية على مبنى مبني ومنطقة مفتوحة) ⇒ شبح ذهبي يتبع
   الإصبع على شبكة مترية؛ الإفلات مرفوض إذا خرج عن `REGION`، أو اقترب أقل من 4.5 م من
   قطعة أخرى، أو دخل حرم القلعة. الإفلات الصحيح يحفظ فورًا ويُعيد بناء الطرق والأسوار
   وأكوام الموارد ومسارات العمال.
5. **المهام**: ثلاث مهام يومية جديدة نشطة + مهمة واحدة دائمة، بشروط عدّ حقيقية، مع إظهار
   `(الحالي/المطلوب)` في شاشة المهام.

---

## 3. مفاتيح `Loc` العربية الجديدة

| المفتاح | النص |
|---------|------|
| `hero_energy` | طاقة |
| `act_gather` | اجمع |
| `act_plant` | ازرع |
| `act_harvest` | احصد |
| `act_growing` | ينمو |
| `act_extract` | استخرج |
| `manual_gather_done` | جمعت %d موردًا! |
| `manual_gather_far` | اقترب من موقع الإنتاج أولًا. |
| `manual_gather_tired` | طاقة الملك لا تكفي، انتظر لحظات. |
| `storage_full` | المخزن ممتلئ لهذا المورد. |
| `auto_workers` | العمال التلقائيون |
| `plant_done` | زرعت البذور، انتظر نضوج المحصول. |
| `plant_no_seed` | لا يكفي الطعام للبذور. |
| `harvest_done` | حصدت %d طعامًا! |
| `mine_payout_done` | استخرجت |
| `arrange_done` | تم ترتيب المبنى في مكانه الجديد. |
| `arrange_blocked` | لا يمكن وضع المبنى هنا: المسافة أو الحدود غير مناسبة. |
| `quest_manual_gather` | اجمع 30 موردًا يدويًا |
| `daily_manual_gather` | اجمع 40 موردًا يدويًا اليوم |
| `daily_harvest` | ازرع واحصد 3 محاصيل اليوم |
| `daily_arrange` | رتّب مبنى في مكان جديد اليوم |

لا نص إنجليزي جديد، ولا لمس لأي مفتاح قائم.

---

## 4. عقد الحفظ v5 → v6

- `GameState.SAVE_VERSION = 6`.
- الحقل الوحيد المضاف إلى الحفظ: `building_layout` بالشكل
  `{"farm": {"x": -4.2, "z": 7.28}, ...}` — المباني غير المحرَّكة لا تدخل الملف إطلاقًا.
- `GameState.layout_pos(id, fallback)` هو القارئ الوحيد، و`KingdomController.slot_pos(id)`
  صار `GameState.layout_pos(id, SLOTS.get(id, Vector3.ZERO))`؛ لذلك أي حفظ v5 (بلا مفتاح)
  يُنتج شبكة `SLOTS` الأصلية حرفيًا.
- `_clean_layout` يرفض أي إدخال غير رقمي أو غير منتهٍ أو خارج `|x|,|z| ≤ 20`، و
  `SaveSystem._is_loadable_data` صار يرفض `building_layout` غير القاموسي أو ذي إحداثيات
  غير رقمية قبل أن يستبدل نسخة احتياطية سليمة.
- `SAVE_VERSION` ارتفع، فحدّثنا تأكيدين في الاختبارات كانا يثبّتان الرقم 5
  (`tests/runtime_tests.gd:1296` و`tests/test_world_gather.gd:47`) إلى 6. لم يُغيَّر أي
  اختبار ترحيل قديم (v1/v3/v4) وسلوكه كما هو.

### ما لا يُحفظ (بقصد)

الطاقة، تقدّم المقياس، حالة المزرعة (`empty/growing/ready`)، وعدّادات المهام اليومية:
كلها حالة جلسة. السبب: المواصفة نصّت أن الحفظ يقبل `building_layout` فقط؛ وحالة
الاستلام (`daily_claimed`) وحدها محفوظة كما كانت، لذا لا يمكن «تجميد» مكافأة غير مستحقة.
العدّادات تُصفَّر عند تغيّر اليوم (`QuestManager.snapshot_day`) تمامًا مثل `daily_claimed`.

---

## 5. تعارضات في المواصفة وكيف عولجت

1. **`GameState.add_resources(deltas, source)` غير موجود** في هذا الشجرة؛ الموجود
   `grant_resources(reward)` الذي لا يقبل مصدرًا ويُطلق `resources_gained(gained, "grant")`.
   الحل: أُضيف `add_resources(deltas, source)` بالتوقيع المطلوب حرفيًا، وبنفس مسار
   التقييد بالسقف وإطلاق `resources_changed` ثم `resources_gained(gained, source)`،
   ولم يُلمس `grant_resources` ولا أي مُستدعٍ قديم له.
2. **`_on_tap` كان يفتح تفاصيل البطل عند لمسه**؛ أُبقي المسار كما هو وأُضيف التوجيه فقط
   في نهاية الدالة عندما يكون `best_id == ""` و`picked_actor.is_empty()`، مع
   `return` صريح بعد فتح المبنى حتى لا يُوجَّه الملك عند لمس قلعة أو قطعة أرض.
3. **`TutorialDirector.allow_free_move()` لم تكن موجودة**؛ أُضيفت وتُعيد `true` دائمًا إلا
   في خطوة `tap_castle` الأولى حيث يشير سهم التعليم إلى القلعة.
4. **تعارض B/C حول المزرعة**: بند B يجعل المزرعة موقع جمع طعام، وبند C يجعلها دورة
   زرع/حصاد. الحل: زر سياقي واحد؛ المزرعة تستخدم الدورة (ازرع/احصد)، و`GATHER_BASE.farm`
   بقي مستخدمًا كأساس لعائد الحصاد ومقياس المناجم. لا يوجد مساران يتنافسان على نفس الفعل.
5. **المناجم بين B و C**: بند B يعطي مبلغًا مباشرًا لكل ضربة، وبند C يراكم 0.2 حتى 1.0.
   الحل الملزم: المحجر/الحديد/الذهب تتراكم، والمنشرة تبقى جمعًا مباشرًا، والمبلغ عند
   امتلاء المقياس = `round(GATHER_BASE × (1 + 0.12·lv) + production_for(site, lv) × 0.35)`
   أي أنه مربوط فعلًا بـ`production_for` كما طُلب.
6. **`runtime_tests.gd` كان يشير إلى إحداثيات `SLOTS` قبل P0**
   (`"warehouse": Vector3(-11, 0, 6)`)، وهي لم تعد موجودة في الملف منذ `7330c16`؛
   صُحّحت التأكيدات الثلاثة إلى القيم الحالية (`-9.8/9.8, 6.6`) حفاظًا على نيّة الاختبار
   («القطعة خارج رقعة القلعة»). هذا إصلاح اختبار معطّل، وليس تغييرًا سلوكيًا.
7. **`SLOTS` بقي كما هو حرفيًا** (لا تغيير في التباعد: أعمدة 9.8/13.8، صفوف 5 م،
   `gold_mine z = -10`)؛ أُضيف عليه فقط `slot_pos()`.
8. **`wanderers`**: بقي الشكل `{n, t, kind, speed, bob, anim, still, ...}`؛ أُضيفت مفاتيح
   اختيارية فقط (`commanded`, `walk_speed`, `route_*`, `phase_time`) و`_move_wanderer`
   يحتفظ بتوقيعه ويقرأ `walk_speed` بقيمة افتراضية 1.55 م/ث.
9. **كان لـ`const WORKER_RESOURCE` خطأ ترتيب في gdlint** (بعد المتغيّرات)؛ نُقل إلى كتلة
   الثوابت فانخفضت تحذيرات الملف من 74 إلى 73 بدل أن ترتفع.

---

## 6. التوازن الاقتصادي

- `EconomyMath.production_for` وسقوف التخزين وكلف التدريب/الترقية/التوسّع/البحث: **بلا أي
  تعديل**. `test_economy_balance` يبقى صالحًا بنيويًا لأن كل معادلاته لم تُمس.
- الجمع اليدوي مقيَّد بثلاثة قيود متعاضدة:
  - طاقة 100 وتجديد 4/ث ⇒ سقف نظري ≈ 20 فعلًا/دقيقة بلا فواصل.
  - تهدئة 1 ث لكل فعل ⇒ سقف فعلي ≈ 60 فعلًا/دقيقة، والطاقة تحدّ أولًا.
  - السقف المخزني لكل مورد يُوقف الفعل عند الامتلاء برسالة عربية.
- الأرقام عند المستوى 1: منشرة 12 خشبًا لكل 12 طاقة (1 طاقة/مورد)، محجر 11 حجرًا،
  حديد 9، ذهب 7 (≈1.7 طاقة/مورد). العائد لكل نقطة طاقة يتدهور مع الموارد الأثمن، وهو
  الاتجاه المقصود.
- المزرعة: 5 طعام بذور مقابل `round(20 × (1 + 0.12·lv))` عند الحصاد (22 طعامًا عند L1)
  كل 20 ثانية — عائد صافٍ 17 طعامًا/20 ثانية، مشروط بالطاقة أيضًا.
- المناجم: 5 ضربات (60 طاقة) مقابل `GATHER_BASE × (1+0.12·lv) + 0.35 × production_for`.
  عند الذهب L1: 7.84 + 2.94 ≈ 11 ذهبًا/5 ثوانٍ؛ عند L7 يصبح 12.88 + 0.35 × 29.4 ≈ 23،
  أي أن العائد اليدوي ينمو بنفس منحنى المبنى ولا يقفز فوقه.
- لذا: الجمع اليدوي «أعلى من الانتظار» (كما اشترطت المرحلة E) لكنه مربوط بالطاقة
  والمخزن والمستوى، وليس بديلًا مجانيًا عن الاقتصاد السلبي على المدى الطويل.

---

## 7. التحقق

| الاختبار | الأمر | النتيجة |
|----------|-------|---------|
| تحليل صياغة كل ملفات `.gd` | `gdparse` على `git ls-files '*.gd'` | **0 فشل** (شمل الملفات الجديدة والمعدّلة) |
| `gdlint` لملف المملكة | `gdlint scripts/kingdom/KingdomController.gd` | 73 مشكلة، كلها `max-line-length`/`max-file-lines` الموجودة أصلًا (كان 74) — لا نوع جديد |
| `gdlint` لـ GameState | `gdlint scripts/autoload/GameState.gd` | نفس أنواع المخالفات السابقة (ترتيب `signal` بعد `var`) + واحد إضافي من نفس النوع؛ لا نوع جديد |
| `QuestManager` | `gdlint` | 4 مشكلات، واحدة منها `unused-argument 'id_key'` قديمة |
| اختبارات Python للنماذج | `test_character_geometry.py`, `test_committed_glb_format.py`, `test_mesh_uv_seams.py` | **OK / OK / OK** |
| فحص الأصول | `tools/check_assets.py` | `ASSET_VALIDATION_PASSED` (0 فشل) |
| محاكاة الاقتصاد | `tools/economy_simulation.py` | أعاد توليد `docs/economy_simulation.md` مطابقًا بايتًا ببايت (`git status` نظيف) |
| فحص مراجع الأكواد | سكربت ثابت: كل استدعاء `_func(` داخل المتحكّم له تعريف، وكل `Loc.t(key)` موجود | **0 مرجع مفقود** (109 دالة، 75 مفتاحًا) |
| اختبار v6 الجديد | `tests/test_active_kingdom.gd` (مُضاف إلى CI) | **لم يُشغَّل** — لا يوجد محرك Godot في هذه البيئة |
| `test_kingdom_progression`, `test_economy_balance`, `test_world_gather`, `test_save_recovery`, `test_runner`, `test_scenes`, `runtime_tests` | `godot --headless --path . --script res://tests/…` | **لم تُشغَّل** لنفس السبب |

**بصراحة:** لا يوجد ملف تنفيذي لـ Godot في هذه البيئة (جرِّب المسارات المعروفة سابقًا
وفشلت: `godot-builds`, PyPI, npm). كل ما سبق تحقّق ثابت (تحليل/لينت/فحص مراجع/فحص
أصول/اختبارات Python). أي سلوك زمني حقيقي — حركة الملك، ملء المقياس، سحب المبنى، استلام
المهام — يحتاج تشغيل CI أو جهازًا فيه Godot 4.4. وقد أُضيف اختبار `test_active_kingdom.gd`
إلى `.github/workflows/android.yml` ليجري تلقائيًا هناك.

---

## 8. مخاطر وملاحظات

1. **`_input` في المتحكّم يعمل قبل واجهة المستخدم.** لتجنّب بدء سحب من فوق زر، نتحقق من
   `gui_get_hovered_control()` ومن ثلاث مناطق محجوزة (شريط الموارد أعلى 64 بكسل، شريط
   التنقّل أسفل 96 بكسل، عمود الأزرار يمين 80 بكسل) ومن `modal.visible`. على شاشات
   اللمس التي لا تُحدّث التحويم فقد يمر ضغط نادر فوق زر إلى العالم؛ الأثر الأقصى سحب
   مبنى من تحته، ولا يمكن أن يفسد حفظًا (الإفلات يجب أن يمر بفحص المسافات).
   إذا فُقد حدث الإفلات (نافذة فقدت التركيز) فإن `_process` يتحقق من
   `Input.is_mouse_button_pressed` ويُتمّ الإفلات بنفسه، والحالة تتشافى أيضًا عند
   الضغط/الإفلات التالي.
2. **إعادة بناء الروستر تُفقد أمر الملك.** أي تغيير جيش/مبنى يستدعي `_spawn_wanderers`
   فيُعاد إنشاء الأبطال؛ العمال يستمرون عبر `continuing_workers` لكن «مشياً إلى هنا»
   يُلغى. مقصود ومقبول (لا حفظ لحالة الأمر).
3. **الشبح يتحرك في المستوى y = 0** مثل كل المباني؛ لا يستخدم `TerrainFactory.height_at`
   لأن أرضية المملكة مسطحة فعلًا، ولو صارت غير مسطحة لاحقًا يلزم تعديل `_screen_to_ground`.
4. **القيود المفروضة عند الإفلات** تعتمد على `KingdomPathPlanner.REGION` مع هامش 2 م؛
   القلعة لها حرم أوسع (4.5 + 3.0 × مقياس القلعة) لأن نموذجها 15.2 م عند L10.
5. **حالة المزرعة لا تُحفظ** (بقصد، انظر §4)؛ إعادة تشغيل اللعبة تُعيد الأرض «فارغة».
   لو رغب المنتج في حفظها فهذا حقل ثالث في v7، لا v6.

---

## 9. مصفوفة الالتزام بالبرومت (بند بند)

| المرحلة | البند المطلوب | الحالة | مكان التنفيذ |
|---------|----------------|--------|---------------|
| A | `_hero_command_marker` | ✅ | `KingdomController.gd` (متغيّر) |
| A | `_hero_actor(hero_id)` يطابق `kind == "hero"` و`hero_id` | ✅ | `_hero_actor` |
| A | `_command_hero(point)` يستخدم `nearest_open` + `route` ويضبط المسار/`commanded`/`still`/`t` والعلامة وصوت النقر | ✅ | `_command_hero`, `_route_hero` |
| A | `_show_command_marker(at)` بإعادة `make_blob_shadow(0.5)` كطفل `world` عند `y+0.06` | ✅ | `_show_command_marker` |
| A | `_tick_commanded_hero` يُنادى لكل بطل في `_process` قبل `_move_wanderer` | ✅ | `_process` ثم `_tick_commanded_hero` |
| A | `continue` في كتلة التجوال العشوائي | ✅ | `_process` (`if bool(w.get("commanded", false)): continue`) |
| A | سقوط `_on_tap` إلى `_command_hero` + `TutorialDirector.allow_free_move()` | ✅ | `_on_tap`, `TutorialDirector.allow_free_move` |
| B | `hero_energy` 100 وتجديد 4/ث | ✅ | `ENERGY_MAX`, `ENERGY_REGEN`, `_process` |
| B | `_gather_cooldown`, `_gather_btn`, `_near_site` | ✅ | متغيّرات المتحكّم |
| B | `GATHER_COST 12.0`, `GATHER_COOLDOWN 1.0`, `GATHER_BASE` | ✅ | كتلة ثوابت الجمع |
| B | `_nearest_resource_site()` مدى 2.8 + `building_level > 0` + `is_district_open` | ✅ | `_nearest_resource_site` |
| B | `_on_manual_gather()` → `add_resources(..., "manual_gather")` بمقدار `round(base·(1+0.12·lv))` | ✅ | `_on_manual_gather`, `_gather_amount` |
| B | حركة عمل + حمولة `manual_cargo` تُحرَّر بعد 0.9 ث | ✅ | `_hero_gather_feedback`, `_spawn_manual_cargo` |
| B | `CombatVfx.melee_hit(...)` + رسالة عربية | ✅ | `_hero_gather_feedback` |
| B | مفتاح `manual_gather_done` | ✅ | `Loc.gd` |
| B.2 | إعداد `auto_workers` افتراضيًا `true` يوقف `_tick_resource_worker` دون لمس `production_for` | ✅ | `GameState.settings`, `_process`, `_park_auto_worker`, `_toggle_auto_workers` |
| C | آلة حالة المزرعة `{phase, planted_at, grow_seconds 20.0}` | ✅ | `farm_state`, `_farm_phase` |
| C | زرع يكلّف 5 طعامًا | ✅ | `FARM_SEED_COST`, `_on_plant` |
| C | حصاد → `add_resources({food: bonus}, "manual_gather")` | ✅ | `_on_harvest` |
| C | بقعة محصول تتغيّر بالمرحلة + شريط تقدّم | ✅ | `_refresh_crop_patch`, `_refresh_site_meters` |
| C | `mine_progress {quarry, iron_mine, gold_mine}` و+0.2 لكل ضربة | ✅ | `mine_progress`, `MINE_STEP`, `_on_mine_swing` |
| C | صرف عند ≥1.0 مربوط بـ`production_for` ثم تصفير | ✅ | `_on_mine_swing` (`MINE_PAYOUT_SHARE`) |
| C | أثر ضربة + شريط فوق الموقع | ✅ | `_hero_gather_feedback`, `_make_progress_bar` |
| D | `building_layout` + `set_building_layout` + `layout_pos` + حفظ فوري | ✅ | `GameState.gd` |
| D | `SAVE_VERSION` 5 → 6 وتسلسل/قراءة مع ترحيل v5 | ✅ | `GameState.to_save/apply_save/_clean_layout`, `SaveSystem._is_loadable_data` |
| D | `slot_pos(id)` = `layout_pos(id, SLOTS.get(id, Vector3.ZERO))` وإزالة كل `SLOTS[id]` موضعي | ✅ | `slot_pos` (لا يبقى سوى `SLOTS[id]` داخل `slot_pos`) |
| D | `_drag_id`, `_drag_ghost`, `_press_timer`, `_press_pos`, `_dragging`, `_input()` بضغط 0.4 ث | ✅ | كتلة السحب في `KingdomController.gd` |
| D | `_snap_grid` مترية + `_screen_to_ground` عبر `project_ray_origin/normal` | ✅ | `_snap_grid`, `_screen_to_ground` |
| D | `_drop_building()` يتحقق من `REGION` والمسافة 4.5 م وحرم القلعة والقطع المقفلة | ✅ | `_layout_allowed`, `_drop_building` |
| D | إعادة البناء + تحديث التنقّل + استعادة `camera.consume_taps` | ✅ | `_rebuild_after_layout`, `_finish_drag` |
| D | تحديث مواضع العمال/المسارات/نقاط البناء/مواضع الأبطال بعد النقل | ✅ | `_rebuild_after_layout` (إعادة توجيه عامل الموقع، تصفير وظيفة البنّاء، `slot_pos("hero_hall")`) |
| E | مكافآت يدوية أعلى من السلبي مع بوابات طاقة/تهدئة/سقف | ✅ | §6 من هذا التقرير + `_on_*` |
| E | مهام يومية نشطة عبر `QuestManager` («اجمع X يدويًا»، «ازرع واحصد Y»، «رتّب مبنى») بمكافآت | ✅ | `ProgressRules`, `QuestManager.notify_*`, `_quest_progress` |
| E | أثر فوري + رسالة عربية + صوت لكل فعل | ✅ | `CombatVfx.melee_hit`, `skill_burst("heal")`, `AudioManager.play_hit/play_click` |
| E | زر سياقي واحد (اجمع/ازرع/احصد/استخرج) يظهر قرب الموقع فقط | ✅ | `_action_row`, `_action_state`, `_on_action` |
| E | لا أضواء ديناميكية ولا `GPUParticles3D` | ✅ | أشرطة `BoxMesh`، علامة أرضية، `CombatVfx` القائم (CPUParticles3D) |
| تحقق | تشغيل اختبارات Godot الستة لكل مرحلة | ⚠️ **غير ممكن هنا** | لا محرك Godot في البيئة؛ مُوثّق بصراحة في §7 |
| تسليم | التزامات مرتّبة | ✅ | §1 |
| تسليم | المحتوى النهائي الكامل للملفات + مفاتيح Loc | ✅ | §3 هنا + `kingdom_active_gameplay_sources.md` (5529 سطرًا) |

### انحرافات لفظية/هندسية موثّقة (لا تغيّر السلوك)

1. **`route_idx` → `route_index`**: البرومت سمّى حقل المسار `route_idx`، لكن عقد العمال
   القائم (`_send_worker`, `_advance_worker_route`) يستخدم `route_index`، ولا يوجد
   `route_idx` في المستودع إطلاقًا. اتّبعتُ الاصطلاح القائم ليبقى تحديث المسار الموحّد
   يعمل للملك والعمال معًا بدل حقلين متوازيين.
2. **`_tick_commanded_hero(actor, _delta)`**: المعامل غير مستخدم فعليًا (لا يحتاج زمنًا)،
   فسُمّي `_delta` ليمرّ فحص `unused-argument`؛ التوقيع نفسه كما طُلب.
3. **`add_resources`** كان غير موجود؛ أُضيف (لم يُستبدل `grant_resources`) — الالتزام
   بالتوقيع المطلوب حرفيًا.
4. **أشرطة التقدّم** بُنيت من `BoxMesh` (لا `CPUParticles3D`)، والأثر الحركي عبر `CombatVfx`
   القائم. البند نصّ على «`CombatVfx` / جسيمات CPU غير باعثة» وهذا يقع في الشق الأول.
5. **حالة لا تُحفظ بقصد** (طاقة، مقياس منجم، دورة مزرعة، عدّادات مهام): الحفظ v6 يقبل
   `building_layout` فقط كما نصّ البند؛ حالة الاستلام محفوظة أصلًا في `daily_claimed`.
6. **اختبار جديد `test_active_kingdom.gd`** لم يكن في قائمة التحقق، أُضيف ليغطي عقد
   `add_resources` وترحيل v5 والعدّادات، وسُجّل في CI.

## ملحق: الفروقات الكاملة لكل مرحلة

الفروقات التالية مستخرجة حرفيًا من الالتزامات وهي المرجع النهائي للكود المضاف/المحذوف
(الملفات الكاملة في `kingdom_active_gameplay_sources.md` وفي الشجرة نفسها).

### b18ddc6 — A — النقر لتحريك الملك

```diff
diff --git a/scripts/autoload/TutorialDirector.gd b/scripts/autoload/TutorialDirector.gd
index 587731d..d360527 100644
--- a/scripts/autoload/TutorialDirector.gd
+++ b/scripts/autoload/TutorialDirector.gd
@@ -47,6 +47,14 @@ func allow_building(id: String) -> bool:
 	return id == target
 
 
+func allow_free_move() -> bool:
+	# Walking the king around never blocks a tutorial step. Only the opening
+	# "tap the castle" beat keeps him in place, because the arrow points at it.
+	if not is_active():
+		return true
+	return str(current().get("id", "")) != "tap_castle"
+
+
 func allow_tab(id: String) -> bool:
 	if not is_active():
 		return true
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index eaad67e..2d04df7 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -36,6 +36,11 @@ const HERO_SPOT_OFFSETS := [
 	Vector3(-1.3, 0, 2.65), Vector3(0.0, 0, 2.65), Vector3(1.3, 0, 2.65),
 ]
 
+# Tap-to-move: the player taps open ground and the king walks there. The speed
+# is deliberately above the idle stroll (1.55 m/s) so an order feels immediate
+# without letting him outrun the camera.
+const HERO_WALK_SPEED := 2.4
+
 var camera: IsoCamera
 var world: Node3D
 var city_frame_root: Node3D
@@ -56,6 +61,7 @@ var _worker_paths = KingdomPathPlannerScript.new()
 var _worker_path_sig := ""
 var _worker_path_version := 0
 var _construction_sites: Array[String] = []
+var _hero_command_marker: Node3D
 
 # Visual workers do not own resources. GameState remains the sole producer.
 const WORKER_RESOURCE := {"farm": "food", "lumber": "wood", "quarry": "stone", "iron_mine": "iron", "gold_mine": "gold"}
@@ -734,7 +740,10 @@ func _move_wanderer(actor: Dictionary, delta: float) -> bool:
 	direction.y = 0.0
 	var remaining := direction.length()
 	var dt := maxf(delta, 0.0)
-	var target_speed := 1.55 if remaining > 0.05 else 0.0
+	# Commanded heroes ask for a brisker walk than the idle roamers; every other
+	# actor keeps the historic 1.55 m/s because the key is optional.
+	var cruise := maxf(0.35, float(actor.get("walk_speed", 1.55)))
+	var target_speed := cruise if remaining > 0.05 else 0.0
 	var speed := move_toward(float(actor.get("speed", 0.0)), target_speed, dt * 3.2)
 	actor["speed"] = speed
 	if remaining <= 0.001 or dt <= 0.0:
@@ -745,6 +754,100 @@ func _move_wanderer(actor: Dictionary, delta: float) -> bool:
 	return node.position.distance_to(destination) > 0.18
 
 
+func _hero_actor(hero_id: String) -> Dictionary:
+	for actor in wanderers:
+		if str(actor.get("kind", "")) == "hero" and str(actor.get("hero_id", "")) == hero_id:
+			return actor
+	return {}
+
+
+func _command_hero(point: Vector3) -> void:
+	# The king is the player's avatar: one tap on open ground is one order.
+	var actor := _hero_actor("malik")
+	if actor.is_empty():
+		return
+	var hero: Node3D = actor.get("n")
+	if not is_instance_valid(hero):
+		return
+	if _worker_path_version == 0:
+		# A fresh camp has an empty building signature, so the navigation grid
+		# was never configured; force the first pass before asking for a route.
+		_worker_path_sig = ""
+		_refresh_worker_navigation()
+	var destination := _worker_paths.nearest_open(Vector3(point.x, 0.0, point.z))
+	actor["commanded"] = true
+	actor["still"] = false
+	actor["walk_speed"] = HERO_WALK_SPEED
+	# Idle patrols would otherwise steal the order back within a few seconds.
+	actor["patrol"] = []
+	actor["patrol_wait"] = 0.0
+	actor["speed"] = maxf(float(actor.get("speed", 0.0)), 0.4)
+	_route_hero(actor, destination)
+	_show_command_marker(destination)
+	AudioManager.play_click()
+
+
+func _route_hero(actor: Dictionary, destination: Vector3) -> void:
+	var hero: Node3D = actor.get("n")
+	if not is_instance_valid(hero):
+		return
+	var route: Array[Vector3] = _worker_paths.route(hero.position, destination)
+	actor["route"] = route
+	actor["route_index"] = 0
+	actor["route_version"] = _worker_path_version
+	actor["route_destination"] = destination
+	# No path means "stay put"; walking straight at the keep would clip through it.
+	actor["t"] = route[0] if not route.is_empty() else hero.position
+
+
+func _show_command_marker(at: Vector3) -> void:
+	if is_instance_valid(_hero_command_marker):
+		_hero_command_marker.queue_free()
+	_hero_command_marker = null
+	if not is_instance_valid(world):
+		return
+	var marker := Node3D.new()
+	marker.name = "HeroCommandMarker"
+	marker.position = Vector3(at.x, at.y + 0.06, at.z)
+	marker.add_child(MeshFactory.make_blob_shadow(0.5))
+	marker.scale = Vector3(0.45, 1.0, 0.45)
+	world.add_child(marker)
+	_hero_command_marker = marker
+	# One expanding ground ring, tweened: no dynamic lights and no GPU particles.
+	var tween := create_tween()
+	tween.tween_property(marker, "scale", Vector3(1.15, 1.0, 1.15), 0.22)
+	tween.tween_interval(0.30)
+	tween.tween_property(marker, "scale", Vector3(0.05, 1.0, 0.05), 0.28)
+	tween.tween_callback(marker.queue_free)
+
+
+func _tick_commanded_hero(actor: Dictionary, _delta: float) -> void:
+	var hero: Node3D = actor.get("n")
+	if not is_instance_valid(hero) or not bool(actor.get("commanded", false)):
+		return
+	if int(actor.get("route_version", -1)) != _worker_path_version:
+		# A building finished or moved: replan instead of walking the stale path.
+		_route_hero(actor, actor.get("route_destination", hero.position))
+	var route: Array = actor.get("route", [])
+	var index := int(actor.get("route_index", 0))
+	# Consume every waypoint already reached, so the next target is always ahead.
+	while index < route.size() and hero.position.distance_to(route[index]) < 0.30:
+		index += 1
+	actor["route_index"] = index
+	var destination: Vector3 = actor.get("route_destination", hero.position)
+	if index < route.size():
+		destination = route[index]
+	actor["t"] = destination
+	if hero.position.distance_to(destination) > 0.32:
+		return
+	# Arrived: stand on the ordered spot instead of resuming the idle patrol loop.
+	actor["commanded"] = false
+	actor["still"] = true
+	actor["route"] = []
+	actor["t"] = hero.position
+	actor["speed"] = 0.0
+
+
 func _process(delta: float) -> void:
 	# Single wind ticker for the whole settlement (see scripts/mesh/WindSway.gd).
 	WindSway.advance(delta)
@@ -757,6 +860,8 @@ func _process(delta: float) -> void:
 			if worker_caps.is_empty():
 				worker_caps = GameState.storage_caps()
 			_tick_resource_worker(w, delta, worker_caps)
+		elif str(w.get("kind", "")) == "hero":
+			_tick_commanded_hero(w, delta)
 		elif str(w.get("kind", "")) == "builder":
 			_tick_builder(w, delta, _construction_sites)
 		elif w.has("patrol"):
@@ -784,6 +889,9 @@ func _process(delta: float) -> void:
 			continue
 		if bool(w.get("still", false)):
 			continue
+		# A commanded hero owns his target until he reaches it.
+		if bool(w.get("commanded", false)):
+			continue
 		if n.position.distance_to(dest) < 0.2:
 			if bool(w.get("worker", false)):
 				var site := str(w.get("site", "farm"))
@@ -922,6 +1030,12 @@ func _on_tap(point: Vector3) -> void:
 			return
 		_open_building(best_id)
 		TutorialDirector.notify_opened(best_id)
+		return
+	# Nothing was picked: the tap was open ground, so it becomes a king order.
+	if best_id == "" and picked_actor.is_empty():
+		if not TutorialDirector.is_active() or TutorialDirector.allow_free_move():
+			_command_hero(point)
+		return
 
 
 func _clear_modal(restore_bar := true) -> void:
```

### 8e22905 — B — الجمع اليدوي

```diff
diff --git a/scripts/autoload/GameState.gd b/scripts/autoload/GameState.gd
index 88084a9..7d817df 100644
--- a/scripts/autoload/GameState.gd
+++ b/scripts/autoload/GameState.gd
@@ -100,7 +100,7 @@ func reset_new_game() -> void:
 	world_raid = {}
 	world_raid_next_at = 0.0
 	world_raid_sequence = 0
-	settings = {"lang": "ar", "quality": "med", "music": true, "sfx": true, "show_fps": false, "music_volume": 65.0, "sfx_volume": 75.0, "show_input_debug": false}
+	settings = {"lang": "ar", "quality": "med", "music": true, "sfx": true, "show_fps": false, "music_volume": 65.0, "sfx_volume": 75.0, "show_input_debug": false, "auto_workers": true}
 	prod_frac = {"food": 0.0, "wood": 0.0, "stone": 0.0, "iron": 0.0, "gold": 0.0}
 	heal_frac = 0.0
 	last_tick_unix = Time.get_unix_time_from_system()
@@ -405,6 +405,28 @@ func storage_caps() -> Dictionary:
 	return cap
 
 
+func add_resources(deltas: Dictionary, source: String) -> void:
+	# Single entry point for player-driven gains (manual gathering, harvests,
+	# mine pay-outs). Storage caps stay authoritative and the amount actually
+	# credited is published so the caller can report the real number.
+	var caps := storage_caps()
+	var gained := {}
+	for key in deltas.keys():
+		var resource := str(key)
+		if not resources.has(resource):
+			continue
+		var cap := int(caps.get(resource, 999999))
+		var add := mini(maxi(0, int(deltas[key])), maxi(0, cap - int(resources[resource])))
+		if add <= 0:
+			continue
+		resources[resource] = int(resources[resource]) + add
+		gained[resource] = add
+	if gained.is_empty():
+		return
+	resources_changed.emit()
+	resources_gained.emit(gained, source)
+
+
 func grant_resources(reward: Dictionary) -> void:
 	var gained := {}
 	for k in reward.keys():
diff --git a/scripts/autoload/Loc.gd b/scripts/autoload/Loc.gd
index f6efe6f..e0ccda0 100644
--- a/scripts/autoload/Loc.gd
+++ b/scripts/autoload/Loc.gd
@@ -207,6 +207,13 @@ var _t: Dictionary = {
 	"district_2": "القرية",
 	"district_3": "المدينة",
 	"district_4": "الحصن",
+	"hero_energy": "طاقة",
+	"act_gather": "اجمع",
+	"manual_gather_done": "جمعت %d موردًا!",
+	"manual_gather_far": "اقترب من موقع الإنتاج أولًا.",
+	"manual_gather_tired": "طاقة الملك لا تكفي، انتظر لحظات.",
+	"storage_full": "المخزن ممتلئ لهذا المورد.",
+	"auto_workers": "العمال التلقائيون",
 }
 
 
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index 2d04df7..4442ff1 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -41,6 +41,19 @@ const HERO_SPOT_OFFSETS := [
 # without letting him outrun the camera.
 const HERO_WALK_SPEED := 2.4
 
+# Manual gathering: the active answer to passive production. Every order costs
+# energy and has a short cooldown so the crew's hourly rate stays the backbone
+# of the economy (production_for is never touched by this system).
+const ENERGY_MAX := 100.0
+const ENERGY_REGEN := 4.0
+const GATHER_COST := 12.0
+const GATHER_COOLDOWN := 1.0
+const GATHER_RANGE := 2.8
+const GATHER_BASE := {"farm": 14, "lumber": 12, "quarry": 11, "iron_mine": 9, "gold_mine": 7}
+
+# Visual workers do not own resources. GameState remains the sole producer.
+const WORKER_RESOURCE := {"farm": "food", "lumber": "wood", "quarry": "stone", "iron_mine": "iron", "gold_mine": "gold"}
+
 var camera: IsoCamera
 var world: Node3D
 var city_frame_root: Node3D
@@ -53,6 +66,7 @@ var modal: Control
 var resource_bar: ResourceBar
 var nav: NavBar
 var wanderers: Array = []
+var hero_energy: float = ENERGY_MAX
 var _building_sigs: Dictionary = {}
 var _army_sig := ""
 var _city_frame_sig := ""
@@ -62,9 +76,11 @@ var _worker_path_sig := ""
 var _worker_path_version := 0
 var _construction_sites: Array[String] = []
 var _hero_command_marker: Node3D
-
-# Visual workers do not own resources. GameState remains the sole producer.
-const WORKER_RESOURCE := {"farm": "food", "lumber": "wood", "quarry": "stone", "iron_mine": "iron", "gold_mine": "gold"}
+var _gather_cooldown: float = 0.0
+var _near_site := ""
+var _action_row: Control
+var _gather_btn: Button
+var _energy_lbl: Label
 
 
 func _ready() -> void:
@@ -126,9 +142,11 @@ func slot_pos(id: String) -> Vector3:
 func _on_resources_gained(deltas: Dictionary, source: String) -> void:
 	if world == null:
 		return
-	var at: Vector3 = SLOTS["warehouse"] + Vector3(0, 1.4, 0)
+	var at: Vector3 = slot_pos("warehouse") + Vector3(0, 1.4, 0)
 	if source == "gather":
-		at = SLOTS["gold_mine"] + Vector3(0, 1.4, 0)
+		at = slot_pos("gold_mine") + Vector3(0, 1.4, 0)
+	elif source == "manual_gather" and _near_site != "":
+		at = slot_pos(_near_site) + Vector3(0, 1.4, 0)
 	for k in deltas.keys():
 		var amt := int(deltas[k])
 		if amt == 0:
@@ -535,7 +553,7 @@ func _spawn_wanderers() -> void:
 		actor["idle_clip"] = ModelLibrary.idle_animation_name(animation)
 		actor["walk_clip"] = ModelLibrary.walk_animation_name(animation)
 		actor["work_clip"] = ""
-		if animation != null and str(actor.get("kind", "")) in ["resource_worker", "builder"]:
+		if animation != null and str(actor.get("kind", "")) in ["resource_worker", "builder", "hero"]:
 			for animation_name in animation.get_animation_list():
 				if ModelLibrary._clip_basename(str(animation_name)) == "attack":
 					actor["work_clip"] = str(animation_name)
@@ -680,6 +698,11 @@ func _tick_resource_worker(actor: Dictionary, delta: float, caps: Dictionary = {
 	_advance_worker_route(actor, delta)
 	var phase := str(actor.get("phase", "work"))
 	var home: Vector3 = actor.get("home", worker.position)
+	if phase == "parked":
+		# Automatic workers were re-enabled: walk back to the site and resume.
+		actor["phase"] = "to_site"
+		_send_worker(actor, home)
+		return
 	# Finish an already visible delivery before resting; this never grants stock.
 	if not _production_worker_active(site, caps) and phase not in ["to_store", "unload"]:
 		if phase != "rest":
@@ -848,20 +871,179 @@ func _tick_commanded_hero(actor: Dictionary, _delta: float) -> void:
 	actor["speed"] = 0.0
 
 
+func _nearest_resource_site() -> String:
+	# The hero must stand next to a working, unlocked production site.
+	var actor := _hero_actor("malik")
+	var hero: Node3D = actor.get("n")
+	if not is_instance_valid(hero):
+		return ""
+	var best := ""
+	var best_distance := GATHER_RANGE
+	for key in WORKER_RESOURCE.keys():
+		var site := str(key)
+		if GameState.building_level(site) <= 0 or not GameState.is_district_open(site):
+			continue
+		var at := slot_pos(site)
+		var distance := Vector2(at.x - hero.position.x, at.z - hero.position.z).length()
+		if distance < best_distance:
+			best_distance = distance
+			best = site
+	return best
+
+
+func _resource_color(resource: String) -> Color:
+	match resource:
+		"food":
+			return Color(0.95, 0.72, 0.30)
+		"wood":
+			return Color(0.55, 0.36, 0.18)
+		"stone":
+			return Color(0.72, 0.72, 0.68)
+		"iron":
+			return Color(0.62, 0.68, 0.74)
+		"gold":
+			return Color(1.0, 0.84, 0.28)
+	return Color(0.9, 0.9, 0.9)
+
+
+func _gather_amount(site: String, level: int) -> int:
+	# Manual rewards scale with the building level but never with research, so
+	# they cannot compound the passive economy.
+	var base := float(GATHER_BASE.get(site, 8))
+	return int(round(base * (1.0 + 0.12 * float(level))))
+
+
+func _spawn_manual_cargo(actor: Dictionary, site: String) -> void:
+	var hero: Node3D = actor.get("n")
+	if not is_instance_valid(hero):
+		return
+	var previous := hero.get_node_or_null("manual_cargo")
+	if is_instance_valid(previous):
+		previous.free()
+	var cargo := _make_worker_cargo(site)
+	cargo.name = "manual_cargo"
+	hero.add_child(cargo)
+	if get_tree() == null:
+		return
+	get_tree().create_timer(0.9).timeout.connect(func() -> void:
+		if is_instance_valid(cargo):
+			cargo.queue_free()
+	)
+
+
+func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, gained: int) -> void:
+	var hero: Node3D = actor.get("n")
+	if not is_instance_valid(hero):
+		return
+	actor["phase"] = "gather"
+	actor["phase_time"] = 0.9
+	_spawn_manual_cargo(actor, site)
+	if is_instance_valid(world):
+		var from := hero.position + Vector3(0, 0.35, 0)
+		CombatVfx.melee_hit(world, from, slot_pos(site), _resource_color(resource))
+	AudioManager.play_hit()
+	if gained > 0:
+		_toast(Loc.t("manual_gather_done") % gained)
+
+
+func _on_manual_gather() -> void:
+	if _gather_cooldown > 0.0:
+		return
+	var site := _near_site if _near_site != "" else _nearest_resource_site()
+	if site == "" or not WORKER_RESOURCE.has(site):
+		_toast(Loc.t("manual_gather_far"))
+		return
+	var actor := _hero_actor("malik")
+	if actor.is_empty():
+		return
+	var resource := str(WORKER_RESOURCE[site])
+	if hero_energy < GATHER_COST:
+		_toast(Loc.t("manual_gather_tired"))
+		return
+	if int(GameState.resources.get(resource, 0)) >= int(GameState.storage_caps().get(resource, 0)):
+		_toast(Loc.t("storage_full"))
+		return
+	var level := GameState.building_level(site)
+	var amount := _gather_amount(site, level)
+	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
+	_gather_cooldown = GATHER_COOLDOWN
+	# Every manual gain goes through GameState so caps, the resource signal and
+	# the quest hooks keep applying exactly as they do for passive income.
+	var before := int(GameState.resources.get(resource, 0))
+	GameState.add_resources({resource: amount}, "manual_gather")
+	var gained := int(GameState.resources.get(resource, 0)) - before
+	_hero_gather_feedback(actor, site, resource, gained)
+
+
+func _tick_hero_action(actor: Dictionary, delta: float) -> void:
+	if str(actor.get("phase", "")) != "gather":
+		return
+	actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
+	if float(actor["phase_time"]) <= 0.0:
+		actor["phase"] = "idle"
+
+
+func _park_auto_worker(actor: Dictionary) -> void:
+	# Automatic workers switched off: the crew walks home once and waits for a
+	# manual order. Hourly production in GameState is untouched either way.
+	var cargo: Node3D = actor.get("cargo")
+	if is_instance_valid(cargo):
+		cargo.visible = false
+	if str(actor.get("phase", "work")) == "parked":
+		return
+	var worker: Node3D = actor.get("n")
+	actor["phase"] = "parked"
+	actor["t"] = actor.get("home", worker.position if is_instance_valid(worker) else Vector3.ZERO)
+	actor["route"] = []
+
+
+func _action_label() -> String:
+	if _near_site == "":
+		return ""
+	return "%s %s" % [Loc.t("act_gather"), Loc.t(str(WORKER_RESOURCE.get(_near_site, "food")))]
+
+
+func _update_action_row() -> void:
+	if _action_row == null or _gather_btn == null or _energy_lbl == null:
+		return
+	_near_site = _nearest_resource_site()
+	var show := _near_site != "" and modal != null and not modal.visible
+	if _action_row.visible != show:
+		_action_row.visible = show
+	if not show:
+		return
+	var energy_text := "%s %d%%" % [Loc.t("hero_energy"), int(round(hero_energy))]
+	if _energy_lbl.text != energy_text:
+		_energy_lbl.text = energy_text
+	var label := _action_label()
+	if _gather_btn.text != label:
+		_gather_btn.text = label
+	var blocked := hero_energy < GATHER_COST or _gather_cooldown > 0.0
+	if _gather_btn.disabled != blocked:
+		_gather_btn.disabled = blocked
+
+
 func _process(delta: float) -> void:
 	# Single wind ticker for the whole settlement (see scripts/mesh/WindSway.gd).
 	WindSway.advance(delta)
+	hero_energy = minf(ENERGY_MAX, hero_energy + ENERGY_REGEN * delta)
+	_gather_cooldown = maxf(0.0, _gather_cooldown - delta)
+	_update_action_row()
 	var worker_caps: Dictionary = {}
 	for w in wanderers:
 		var n: Node3D = w["n"]
 		if not is_instance_valid(n):
 			continue
 		if str(w.get("kind", "")) == "resource_worker":
-			if worker_caps.is_empty():
-				worker_caps = GameState.storage_caps()
-			_tick_resource_worker(w, delta, worker_caps)
+			if bool(GameState.settings.get("auto_workers", true)):
+				if worker_caps.is_empty():
+					worker_caps = GameState.storage_caps()
+				_tick_resource_worker(w, delta, worker_caps)
+			else:
+				_park_auto_worker(w)
 		elif str(w.get("kind", "")) == "hero":
 			_tick_commanded_hero(w, delta)
+			_tick_hero_action(w, delta)
 		elif str(w.get("kind", "")) == "builder":
 			_tick_builder(w, delta, _construction_sites)
 		elif w.has("patrol"):
@@ -872,7 +1054,7 @@ func _process(delta: float) -> void:
 		var animation: AnimationPlayer = w.get("anim")
 		if is_instance_valid(animation):
 			var clip := str(w.get("walk_clip", "")) if moving else str(w.get("idle_clip", ""))
-			if not moving and str(w.get("phase", "")) in ["work", "building"] and str(w.get("kind", "")) in ["resource_worker", "builder"] and str(w.get("work_clip", "")) != "":
+			if not moving and str(w.get("phase", "")) in ["work", "building", "gather"] and str(w.get("kind", "")) in ["resource_worker", "builder", "hero"] and str(w.get("work_clip", "")) != "":
 				clip = str(w["work_clip"])
 			if clip == "":
 				clip = str(w.get("idle_clip", ""))
@@ -918,6 +1100,24 @@ func _build_hud() -> void:
 	nav = NavBar.new()
 	nav.tab_selected.connect(_on_tab)
 	root.add_child(nav)
+	# One contextual action button: it only appears while the king stands next
+	# to a working production site, above the navigation bar, and never blocks
+	# the world when hidden.
+	_action_row = UIKit.hbox(8)
+	_action_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
+	_action_row.offset_left = -160
+	_action_row.offset_right = 160
+	_action_row.offset_top = -168
+	_action_row.offset_bottom = -104
+	_action_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
+	root.add_child(_action_row)
+	_energy_lbl = UIKit.label("", 13, UIKit.CREAM)
+	_action_row.add_child(_energy_lbl)
+	_gather_btn = UIKit.gold_button(Loc.t("act_gather"), 150)
+	_gather_btn.custom_minimum_size = Vector2(150, 56)
+	_gather_btn.pressed.connect(_on_manual_gather)
+	_action_row.add_child(_gather_btn)
+	_action_row.visible = false
 	# Keep the four stacked kingdom controls at a true 56px touch target.
 	var gear := UIKit.gold_button("⚙", 56)
 	gear.set_anchors_preset(Control.PRESET_TOP_RIGHT)
@@ -1463,6 +1663,10 @@ func _open_settings() -> void:
 	var mus := UIKit.gold_button("%s: %s" % [Loc.t("music"), Loc.t("on") if mus_on else Loc.t("off")])
 	mus.pressed.connect(_toggle_music)
 	v.add_child(mus)
+	var auto_on: bool = bool(GameState.settings.get("auto_workers", true))
+	var auto_b := UIKit.gold_button("%s: %s" % [Loc.t("auto_workers"), Loc.t("on") if auto_on else Loc.t("off")])
+	auto_b.pressed.connect(_toggle_auto_workers)
+	v.add_child(auto_b)
 	var fps_on: bool = bool(GameState.settings.get("show_fps", true))
 	var fps := UIKit.gold_button("%s: %s" % [Loc.t("show_fps"), Loc.t("on") if fps_on else Loc.t("off")])
 	fps.pressed.connect(_toggle_fps)
@@ -1578,6 +1782,13 @@ func _toggle_music() -> void:
 	_open_settings()
 
 
+func _toggle_auto_workers() -> void:
+	AudioManager.play_click()
+	GameState.settings["auto_workers"] = not bool(GameState.settings.get("auto_workers", true))
+	SaveSystem.save_game()
+	_open_settings()
+
+
 func _toggle_fps() -> void:
 	GameState.settings["show_fps"] = not bool(GameState.settings.get("show_fps", true))
 	SaveSystem.save_game()
```

### bd89afd — C — دورة المزرعة ومقاييس المناجم

```diff
diff --git a/scripts/autoload/Loc.gd b/scripts/autoload/Loc.gd
index e0ccda0..57396f0 100644
--- a/scripts/autoload/Loc.gd
+++ b/scripts/autoload/Loc.gd
@@ -214,6 +214,14 @@ var _t: Dictionary = {
 	"manual_gather_tired": "طاقة الملك لا تكفي، انتظر لحظات.",
 	"storage_full": "المخزن ممتلئ لهذا المورد.",
 	"auto_workers": "العمال التلقائيون",
+	"act_plant": "ازرع",
+	"act_harvest": "احصد",
+	"act_growing": "ينمو",
+	"act_extract": "استخرج",
+	"plant_done": "زرعت البذور، انتظر نضوج المحصول.",
+	"plant_no_seed": "لا يكفي الطعام للبذور.",
+	"harvest_done": "حصدت %d طعامًا!",
+	"mine_payout_done": "استخرجت",
 }
 
 
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index 4442ff1..185d1a0 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -51,6 +51,16 @@ const GATHER_COOLDOWN := 1.0
 const GATHER_RANGE := 2.8
 const GATHER_BASE := {"farm": 14, "lumber": 12, "quarry": 11, "iron_mine": 9, "gold_mine": 7}
 
+# Active farm cycle and mine swings. The farm is a three-state plot (empty,
+# growing, ready) and every mine fills a 0..1 meter in 0.2 steps, so a single
+# finished cycle pays a production-derived amount instead of a free stream.
+const FARM_GROW_SECONDS := 20.0
+const FARM_SEED_COST := 5
+const FARM_HARVEST_BASE := 20.0
+const MINE_STEP := 0.2
+const MINE_PAYOUT_SHARE := 0.35
+const PROGRESS_BAR_WIDTH := 1.4
+
 # Visual workers do not own resources. GameState remains the sole producer.
 const WORKER_RESOURCE := {"farm": "food", "lumber": "wood", "quarry": "stone", "iron_mine": "iron", "gold_mine": "gold"}
 
@@ -67,6 +77,12 @@ var resource_bar: ResourceBar
 var nav: NavBar
 var wanderers: Array = []
 var hero_energy: float = ENERGY_MAX
+var farm_state: Dictionary = {
+	"phase": "empty",
+	"planted_at": 0.0,
+	"grow_seconds": FARM_GROW_SECONDS,
+}
+var mine_progress: Dictionary = {"quarry": 0.0, "iron_mine": 0.0, "gold_mine": 0.0}
 var _building_sigs: Dictionary = {}
 var _army_sig := ""
 var _city_frame_sig := ""
@@ -81,6 +97,10 @@ var _near_site := ""
 var _action_row: Control
 var _gather_btn: Button
 var _energy_lbl: Label
+var _crop_patch: Node3D
+var _crop_overlay: StandardMaterial3D
+var _site_bars: Dictionary = {}
+var _meter_tick := 0.0
 
 
 func _ready() -> void:
@@ -931,7 +951,7 @@ func _spawn_manual_cargo(actor: Dictionary, site: String) -> void:
 	)
 
 
-func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, gained: int) -> void:
+func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, gained: int, message_key := "manual_gather_done") -> void:
 	var hero: Node3D = actor.get("n")
 	if not is_instance_valid(hero):
 		return
@@ -943,7 +963,7 @@ func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, ga
 		CombatVfx.melee_hit(world, from, slot_pos(site), _resource_color(resource))
 	AudioManager.play_hit()
 	if gained > 0:
-		_toast(Loc.t("manual_gather_done") % gained)
+		_toast(Loc.t(message_key) % gained)
 
 
 func _on_manual_gather() -> void:
@@ -975,32 +995,170 @@ func _on_manual_gather() -> void:
 	_hero_gather_feedback(actor, site, resource, gained)
 
 
-func _tick_hero_action(actor: Dictionary, delta: float) -> void:
-	if str(actor.get("phase", "")) != "gather":
+func _farm_phase() -> String:
+	var phase := str(farm_state.get("phase", "empty"))
+	if phase != "growing":
+		return phase
+	var elapsed := GameState.now() - float(farm_state.get("planted_at", 0.0))
+	if elapsed >= float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)):
+		return "ready"
+	return "growing"
+
+
+func _farm_remaining() -> float:
+	if _farm_phase() != "growing":
+		return 0.0
+	var elapsed := GameState.now() - float(farm_state.get("planted_at", 0.0))
+	return maxf(0.0, float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)) - elapsed)
+
+
+func _spend(amount: int, resource: String) -> bool:
+	# Same bookkeeping as every other purchase: clamp, then announce the change.
+	var cost := EconomyMath.empty_res()
+	cost[resource] = amount
+	if not EconomyMath.can_afford(GameState.resources, cost):
+		return false
+	EconomyMath.sub_res(GameState.resources, cost)
+	GameState.resources_changed.emit()
+	return true
+
+
+func _action_state() -> Dictionary:
+	# One button, four verbs; the text comes from the site the king stands on.
+	var blocked := hero_energy < GATHER_COST or _gather_cooldown > 0.0
+	var info := {"text": Loc.t("act_gather"), "disabled": blocked}
+	if _near_site == "":
+		info["text"] = ""
+		info["disabled"] = true
+		return info
+	if _near_site == "farm":
+		var phase := _farm_phase()
+		if phase == "growing":
+			info["text"] = "%s %d%s" % [Loc.t("act_growing"), ceili(_farm_remaining()), Loc.t("seconds")]
+			info["disabled"] = true
+			return info
+		if phase == "ready":
+			info["text"] = "%s %s" % [Loc.t("act_harvest"), Loc.t("food")]
+			return info
+		info["text"] = "%s %s" % [Loc.t("act_plant"), Loc.t("food")]
+		var seedless := int(GameState.resources.get("food", 0)) < FARM_SEED_COST
+		info["disabled"] = bool(info["disabled"]) or seedless
+		return info
+	if mine_progress.has(_near_site):
+		var share := int(round(float(mine_progress[_near_site]) * 100.0))
+		info["text"] = "%s %d%%" % [Loc.t("act_extract"), share]
+		return info
+	info["text"] = "%s %s" % [Loc.t("act_gather"), Loc.t(str(WORKER_RESOURCE.get(_near_site, "food")))]
+	return info
+
+
+func _on_action() -> void:
+	if _near_site == "":
 		return
-	actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
-	if float(actor["phase_time"]) <= 0.0:
-		actor["phase"] = "idle"
+	if _near_site == "farm":
+		var phase := _farm_phase()
+		if phase == "ready":
+			_on_harvest()
+		elif phase == "empty":
+			_on_plant()
+		return
+	if mine_progress.has(_near_site):
+		_on_mine_swing(_near_site)
+		return
+	_on_manual_gather()
 
 
-func _park_auto_worker(actor: Dictionary) -> void:
-	# Automatic workers switched off: the crew walks home once and waits for a
-	# manual order. Hourly production in GameState is untouched either way.
-	var cargo: Node3D = actor.get("cargo")
-	if is_instance_valid(cargo):
-		cargo.visible = false
-	if str(actor.get("phase", "work")) == "parked":
+func _on_plant() -> void:
+	if _gather_cooldown > 0.0:
 		return
-	var worker: Node3D = actor.get("n")
-	actor["phase"] = "parked"
-	actor["t"] = actor.get("home", worker.position if is_instance_valid(worker) else Vector3.ZERO)
-	actor["route"] = []
+	if _farm_phase() != "empty":
+		return
+	if hero_energy < GATHER_COST:
+		_toast(Loc.t("manual_gather_tired"))
+		return
+	if int(GameState.resources.get("food", 0)) < FARM_SEED_COST:
+		_toast(Loc.t("plant_no_seed"))
+		return
+	_spend(FARM_SEED_COST, "food")
+	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
+	_gather_cooldown = GATHER_COOLDOWN
+	farm_state["phase"] = "growing"
+	farm_state["planted_at"] = GameState.now()
+	farm_state["grow_seconds"] = FARM_GROW_SECONDS
+	var actor := _hero_actor("malik")
+	if not actor.is_empty():
+		actor["phase"] = "gather"
+		actor["phase_time"] = 0.9
+	AudioManager.play_click()
+	if is_instance_valid(world):
+		var hero: Node3D = actor.get("n")
+		var from := slot_pos("farm")
+		if is_instance_valid(hero):
+			from = hero.position + Vector3(0, 0.35, 0)
+		CombatVfx.melee_hit(world, from, slot_pos("farm"), Color(0.55, 0.78, 0.35))
+	_toast(Loc.t("plant_done"))
 
 
-func _action_label() -> String:
-	if _near_site == "":
-		return ""
-	return "%s %s" % [Loc.t("act_gather"), Loc.t(str(WORKER_RESOURCE.get(_near_site, "food")))]
+func _on_harvest() -> void:
+	if _gather_cooldown > 0.0:
+		return
+	if _farm_phase() != "ready":
+		return
+	if hero_energy < GATHER_COST:
+		_toast(Loc.t("manual_gather_tired"))
+		return
+	var level := maxi(1, GameState.building_level("farm"))
+	var amount := int(round(FARM_HARVEST_BASE * (1.0 + 0.12 * float(level))))
+	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
+	_gather_cooldown = GATHER_COOLDOWN
+	var before := int(GameState.resources.get("food", 0))
+	# The harvest is a manual gain like any other: caps and signals apply.
+	GameState.add_resources({"food": amount}, "manual_gather")
+	var gained := int(GameState.resources.get("food", 0)) - before
+	farm_state["phase"] = "empty"
+	farm_state["planted_at"] = 0.0
+	var actor := _hero_actor("malik")
+	if not actor.is_empty():
+		_hero_gather_feedback(actor, "farm", "food", gained, "harvest_done")
+	else:
+		AudioManager.play_hit()
+		_toast(Loc.t("harvest_done") % gained)
+
+
+func _on_mine_swing(site: String) -> void:
+	if _gather_cooldown > 0.0:
+		return
+	var actor := _hero_actor("malik")
+	if actor.is_empty():
+		return
+	var resource := str(WORKER_RESOURCE.get(site, "stone"))
+	if hero_energy < GATHER_COST:
+		_toast(Loc.t("manual_gather_tired"))
+		return
+	if int(GameState.resources.get(resource, 0)) >= int(GameState.storage_caps().get(resource, 0)):
+		_toast(Loc.t("storage_full"))
+		return
+	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
+	_gather_cooldown = GATHER_COOLDOWN
+	var progress := float(mine_progress.get(site, 0.0)) + MINE_STEP
+	_hero_gather_feedback(actor, site, resource, 0)
+	if progress < 0.999:
+		mine_progress[site] = progress
+		_update_progress_bar(site)
+		return
+	# Meter full: pay an amount derived from the building's own hourly rate, so a
+	# manual cycle can never outrun a high-level passive economy.
+	mine_progress[site] = 0.0
+	var level := maxi(1, GameState.building_level(site))
+	var passive := float(EconomyMath.production_for(site, level).get(resource, 0.0))
+	var base := float(GATHER_BASE.get(site, 8)) * (1.0 + 0.12 * float(level))
+	var amount := int(round(base + passive * MINE_PAYOUT_SHARE))
+	var before := int(GameState.resources.get(resource, 0))
+	GameState.add_resources({resource: amount}, "manual_gather")
+	var gained := int(GameState.resources.get(resource, 0)) - before
+	_update_progress_bar(site)
+	if gained > 0:
+		_toast("%s %d %s" % [Loc.t("mine_payout_done"), gained, Loc.t(resource)])
 
 
 func _update_action_row() -> void:
@@ -1012,15 +1170,139 @@ func _update_action_row() -> void:
 		_action_row.visible = show
 	if not show:
 		return
+	var state := _action_state()
 	var energy_text := "%s %d%%" % [Loc.t("hero_energy"), int(round(hero_energy))]
 	if _energy_lbl.text != energy_text:
 		_energy_lbl.text = energy_text
-	var label := _action_label()
-	if _gather_btn.text != label:
-		_gather_btn.text = label
-	var blocked := hero_energy < GATHER_COST or _gather_cooldown > 0.0
-	if _gather_btn.disabled != blocked:
-		_gather_btn.disabled = blocked
+	if _gather_btn.text != str(state["text"]):
+		_gather_btn.text = str(state["text"])
+	if _gather_btn.disabled != bool(state["disabled"]):
+		_gather_btn.disabled = bool(state["disabled"])
+
+
+func _make_progress_bar(meter: String) -> Node3D:
+	# Two boxes: a dark track and a gold fill that grows from the left edge.
+	# No textures, no lights, no particles - safe on the GL compatibility path.
+	var root := Node3D.new()
+	root.name = "Meter_%s" % meter
+	var size := Vector3(PROGRESS_BAR_WIDTH, 0.14, 0.05)
+	var track := MeshFactory.add_box(root, Vector3(0, 0, 0.02), size, Color(0.10, 0.10, 0.12))
+	track.name = "track"
+	var fill_size := Vector3(PROGRESS_BAR_WIDTH, 0.10, 0.05)
+	var fill := MeshFactory.add_box(root, Vector3(0, 0, -0.02), fill_size, Color(0.95, 0.78, 0.26))
+	fill.name = "fill"
+	return root
+
+
+func _update_progress_bar(meter: String) -> void:
+	var bar: Node3D = _site_bars.get(meter)
+	if not is_instance_valid(bar):
+		return
+	var share := 0.0
+	if meter == "farm":
+		var phase := _farm_phase()
+		if phase == "growing":
+			var total := maxf(0.1, float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)))
+			share = clampf(1.0 - _farm_remaining() / total, 0.0, 1.0)
+		elif phase == "ready":
+			share = 1.0
+	else:
+		share = clampf(float(mine_progress.get(meter, 0.0)), 0.0, 1.0)
+	var fill := bar.get_node_or_null("fill") as Node3D
+	if is_instance_valid(fill):
+		fill.scale.x = maxf(0.02, share)
+		fill.position.x = -PROGRESS_BAR_WIDTH * (1.0 - fill.scale.x) * 0.5
+
+
+func _refresh_site_meters() -> void:
+	# Meters exist only for built sites; the farm shows the growth clock and each
+	# mine shows its swing meter.
+	for meter in ["farm", "quarry", "iron_mine", "gold_mine"]:
+		var built := GameState.building_level(str(meter)) > 0 and GameState.is_district_open(str(meter))
+		var bar: Node3D = _site_bars.get(meter)
+		if not built:
+			if is_instance_valid(bar):
+				bar.queue_free()
+			_site_bars.erase(meter)
+			continue
+		if not is_instance_valid(bar):
+			bar = _make_progress_bar(str(meter))
+			world.add_child(bar)
+			_site_bars[meter] = bar
+		bar.position = slot_pos(str(meter)) + Vector3(0, 2.35, 0)
+		if camera != null:
+			# Billboard: the meter always faces the camera so the fill is readable.
+			bar.rotation.y = atan2(camera.position.x - bar.position.x, camera.position.z - bar.position.z)
+		_update_progress_bar(str(meter))
+
+
+func _refresh_crop_patch() -> void:
+	# The plot grows with the crop: a scale ramp while growing, a golden overlay
+	# when ready, nothing when the field is empty.
+	var built := GameState.building_level("farm") > 0 and GameState.is_district_open("farm")
+	if not built:
+		if is_instance_valid(_crop_patch):
+			_crop_patch.queue_free()
+		_crop_patch = null
+		return
+	if not is_instance_valid(_crop_patch):
+		var patch_rng := RandomNumberGenerator.new()
+		patch_rng.seed = 20240501
+		_crop_patch = Node3D.new()
+		_crop_patch.name = "FarmCropPatch"
+		_crop_patch.add_child(MeshFactory.make_crop_patch(patch_rng))
+		world.add_child(_crop_patch)
+		_crop_overlay = StandardMaterial3D.new()
+		_crop_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
+		_crop_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
+		_crop_overlay.albedo_color = Color(1.0, 0.93, 0.52, 0.0)
+		_crop_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
+		for child in _crop_patch.get_children():
+			_apply_crop_overlay(child)
+	_crop_patch.position = slot_pos("farm") + Vector3(0, 0.03, 0)
+	var phase := _farm_phase()
+	var share := 0.0
+	if phase == "growing":
+		var total := maxf(0.1, float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)))
+		share = clampf(1.0 - _farm_remaining() / total, 0.0, 1.0)
+	elif phase == "ready":
+		share = 1.0
+	var target := Vector3(0.28, 0.06, 0.28)
+	if phase != "empty":
+		target = Vector3(0.35 + 0.65 * share, 0.25 + 0.75 * share, 0.35 + 0.65 * share)
+	var grown := _crop_patch.scale.lerp(target, 0.12)
+	_crop_patch.scale = grown
+	if _crop_overlay != null:
+		_crop_overlay.albedo_color.a = 0.42 if phase == "ready" else 0.0
+
+
+func _apply_crop_overlay(node: Node) -> void:
+	if node is MeshInstance3D and _crop_overlay != null:
+		(node as MeshInstance3D).material_overlay = _crop_overlay
+	for child in node.get_children():
+		_apply_crop_overlay(child)
+
+
+func _tick_hero_action(actor: Dictionary, delta: float) -> void:
+	if str(actor.get("phase", "")) != "gather":
+		return
+	actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
+	if float(actor["phase_time"]) <= 0.0:
+		actor["phase"] = "idle"
+
+
+func _park_auto_worker(actor: Dictionary) -> void:
+	# Automatic workers switched off: the crew walks home once and waits for a
+	# manual order. Hourly production in GameState is untouched either way.
+	var cargo: Node3D = actor.get("cargo")
+	if is_instance_valid(cargo):
+		cargo.visible = false
+	if str(actor.get("phase", "work")) == "parked":
+		return
+	var worker: Node3D = actor.get("n")
+	actor["phase"] = "parked"
+	actor["t"] = actor.get("home", worker.position if is_instance_valid(worker) else Vector3.ZERO)
+	actor["route"] = []
 
 
 func _process(delta: float) -> void:
@@ -1029,6 +1311,11 @@ func _process(delta: float) -> void:
 	hero_energy = minf(ENERGY_MAX, hero_energy + ENERGY_REGEN * delta)
 	_gather_cooldown = maxf(0.0, _gather_cooldown - delta)
 	_update_action_row()
+	_meter_tick = maxf(0.0, _meter_tick - delta)
+	if _meter_tick <= 0.0:
+		_meter_tick = 0.12
+		_refresh_site_meters()
+		_refresh_crop_patch()
 	var worker_caps: Dictionary = {}
 	for w in wanderers:
 		var n: Node3D = w["n"]
@@ -1115,7 +1402,7 @@ func _build_hud() -> void:
 	_action_row.add_child(_energy_lbl)
 	_gather_btn = UIKit.gold_button(Loc.t("act_gather"), 150)
 	_gather_btn.custom_minimum_size = Vector2(150, 56)
-	_gather_btn.pressed.connect(_on_manual_gather)
+	_gather_btn.pressed.connect(_on_action)
 	_action_row.add_child(_gather_btn)
 	_action_row.visible = false
 	# Keep the four stacked kingdom controls at a true 56px touch target.
```

### 8bcc756 — C — ضبط لينت

```diff
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index 185d1a0..39aaf0b 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -951,7 +951,8 @@ func _spawn_manual_cargo(actor: Dictionary, site: String) -> void:
 	)
 
 
-func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, gained: int, message_key := "manual_gather_done") -> void:
+func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, gained: int,
+		message_key := "") -> void:
 	var hero: Node3D = actor.get("n")
 	if not is_instance_valid(hero):
 		return
@@ -963,7 +964,8 @@ func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, ga
 		CombatVfx.melee_hit(world, from, slot_pos(site), _resource_color(resource))
 	AudioManager.play_hit()
 	if gained > 0:
-		_toast(Loc.t(message_key) % gained)
+		var key := message_key if message_key != "" else "manual_gather_done"
+		_toast(Loc.t(key) % gained)
 
 
 func _on_manual_gather() -> void:
```

### f6fd619 — C — تعبئة المقياس أمام مسارها

```diff
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index d703338..bbb080a 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -1225,11 +1225,13 @@ func _make_progress_bar(meter: String) -> Node3D:
 	# No textures, no lights, no particles - safe on the GL compatibility path.
 	var root := Node3D.new()
 	root.name = "Meter_%s" % meter
+	# The bar is turned to face the camera, so its local +Z is the side the player
+	# sees: the fill must sit in front of the track or it is hidden by it.
 	var size := Vector3(PROGRESS_BAR_WIDTH, 0.14, 0.05)
-	var track := MeshFactory.add_box(root, Vector3(0, 0, 0.02), size, Color(0.10, 0.10, 0.12))
+	var track := MeshFactory.add_box(root, Vector3(0, 0, 0.0), size, Color(0.10, 0.10, 0.12))
 	track.name = "track"
 	var fill_size := Vector3(PROGRESS_BAR_WIDTH, 0.10, 0.05)
-	var fill := MeshFactory.add_box(root, Vector3(0, 0, -0.02), fill_size, Color(0.95, 0.78, 0.26))
+	var fill := MeshFactory.add_box(root, Vector3(0, 0, 0.06), fill_size, Color(0.95, 0.78, 0.26))
 	fill.name = "fill"
 	return root
 
```

### 9e76b10 — D — السحب والإفلات وحفظ v6

```diff
diff --git a/.github/workflows/android.yml b/.github/workflows/android.yml
index a6ba6c7..9144c5f 100644
--- a/.github/workflows/android.yml
+++ b/.github/workflows/android.yml
@@ -251,6 +251,20 @@ jobs:
           if [ -f save-recovery-tests.log ]; then
             grep -E 'SCRIPT ERROR|ERROR:|Parse Error|SAVE_RECOVERY_FAILED' save-recovery-tests.log | head -30 | while IFS= read -r line; do echo "::error::$line"; done
           fi
+      - name: Test active kingdom contracts
+        run: |
+          set -euo pipefail
+          mkdir -p "$RUNNER_TEMP/malek-active-kingdom-data"
+          XDG_DATA_HOME="$RUNNER_TEMP/malek-active-kingdom-data" "$HOME/godot/godot" --headless --path "$GITHUB_WORKSPACE" --script res://tests/test_active_kingdom.gd 2>&1 | tee active-kingdom-tests.log
+          grep -q "ACTIVE_KINGDOM_PASSED" active-kingdom-tests.log
+          grep '^ACTIVE_KINGDOM_CHECKS=' active-kingdom-tests.log | while IFS= read -r line; do echo "::notice::$line"; done
+          if grep -E "SCRIPT ERROR|Parse Error|ACTIVE_KINGDOM_FAILED" active-kingdom-tests.log; then exit 1; fi
+      - name: Report active kingdom failures
+        if: failure()
+        run: |
+          if [ -f active-kingdom-tests.log ]; then
+            grep -E 'SCRIPT ERROR|ERROR:|Parse Error|ACTIVE_KINGDOM_FAILED' active-kingdom-tests.log | head -30 | while IFS= read -r line; do echo "::error::$line"; done
+          fi
       - name: Install virtual display and software OpenGL
         run: |
           set -euo pipefail
diff --git a/scripts/autoload/GameState.gd b/scripts/autoload/GameState.gd
index 7d817df..13ef65e 100644
--- a/scripts/autoload/GameState.gd
+++ b/scripts/autoload/GameState.gd
@@ -1,6 +1,6 @@
 extends Node
 
-const SAVE_VERSION := 5
+const SAVE_VERSION := 6
 const _WorldRaidRules := preload("res://scripts/world/WorldRaidRules.gd")
 # Computer-controlled partners only; no network or simulated player presence.
 const AI_PARTNERS := {
@@ -22,6 +22,10 @@ const DISTRICT_OF := {
 
 var resources: Dictionary = {}
 var buildings: Dictionary = {}
+# Drag-and-drop layout: building id -> {"x": float, "z": float}. Missing ids
+# fall back to the KingdomController.SLOTS default, so save v5 and older keep
+# their exact settlement and only moved buildings are stored.
+var building_layout: Dictionary = {}
 var army: Dictionary = {}
 var wounded: Dictionary = {}
 var training: Dictionary = {}
@@ -76,6 +80,7 @@ func reset_new_game() -> void:
 	buildings = {
 		"castle": {"level": 1, "busy_until": 0, "pending_level": 0},
 	}
+	building_layout = {}
 	army = {}
 	wounded = {}
 	training = {}
@@ -120,6 +125,7 @@ func to_save() -> Dictionary:
 		"version": SAVE_VERSION,
 		"resources": resources,
 		"buildings": buildings,
+		"building_layout": building_layout,
 		"army": army,
 		"wounded": wounded,
 		"training": training,
@@ -162,6 +168,9 @@ func apply_save(data: Dictionary) -> void:
 		push_warning("Save is newer than this build; loading compatible fields only.")
 	resources = _merge_dict(resources, data.get("resources", {}))
 	buildings = data.get("buildings", buildings)
+	# Version six stores only moved buildings; a version-five record has no key
+	# at all and therefore keeps every default slot untouched.
+	building_layout = _clean_layout(data.get("building_layout", {}))
 	army = _to_int_dict(data.get("army", army))
 	wounded = _to_int_dict(data.get("wounded", {}))
 	training = data.get("training", {})
@@ -405,6 +414,55 @@ func storage_caps() -> Dictionary:
 	return cap
 
 
+func layout_pos(id: String, fallback: Vector3) -> Vector3:
+	# KingdomController.slot_pos() is the only reader: unmoved buildings keep the
+	# canonical slot grid, moved ones use their saved x/z on the ground plane.
+	var entry: Dictionary = building_layout.get(id, {})
+	if entry.is_empty():
+		return fallback
+	return Vector3(float(entry.get("x", fallback.x)), 0.0, float(entry.get("z", fallback.z)))
+
+
+func set_building_layout(id: String, pos: Vector3) -> void:
+	if id == "" or id == "castle":
+		return
+	building_layout[id] = {"x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01)}
+	# Layout edits are committed immediately: a crash mid-drag must not lose the
+	# settlement the player just arranged.
+	var saver := get_node_or_null("/root/SaveSystem")
+	if saver != null:
+		saver.save_game()
+
+
+func clear_building_layout(id: String) -> void:
+	if building_layout.erase(id):
+		var saver := get_node_or_null("/root/SaveSystem")
+		if saver != null:
+			saver.save_game()
+
+
+func _clean_layout(raw: Variant) -> Dictionary:
+	# Untrusted save data: keep only finite, in-bounds x/z pairs.
+	var out := {}
+	if typeof(raw) != TYPE_DICTIONARY:
+		return out
+	for key in (raw as Dictionary).keys():
+		var entry: Variant = (raw as Dictionary)[key]
+		if typeof(entry) != TYPE_DICTIONARY:
+			continue
+		var pos: Dictionary = entry
+		if typeof(pos.get("x")) not in [TYPE_INT, TYPE_FLOAT] or typeof(pos.get("z")) not in [TYPE_INT, TYPE_FLOAT]:
+			continue
+		var x := float(pos["x"])
+		var z := float(pos["z"])
+		if not is_finite(x) or not is_finite(z):
+			continue
+		if absf(x) > 20.0 or absf(z) > 20.0:
+			continue
+		out[str(key)] = {"x": x, "z": z}
+	return out
+
+
 func add_resources(deltas: Dictionary, source: String) -> void:
 	# Single entry point for player-driven gains (manual gathering, harvests,
 	# mine pay-outs). Storage caps stay authoritative and the amount actually
diff --git a/scripts/autoload/Loc.gd b/scripts/autoload/Loc.gd
index 57396f0..57b3938 100644
--- a/scripts/autoload/Loc.gd
+++ b/scripts/autoload/Loc.gd
@@ -222,6 +222,8 @@ var _t: Dictionary = {
 	"plant_no_seed": "لا يكفي الطعام للبذور.",
 	"harvest_done": "حصدت %d طعامًا!",
 	"mine_payout_done": "استخرجت",
+	"arrange_done": "تم ترتيب المبنى في مكانه الجديد.",
+	"arrange_blocked": "لا يمكن وضع المبنى هنا: المسافة أو الحدود غير مناسبة.",
 }
 
 
diff --git a/scripts/autoload/SaveSystem.gd b/scripts/autoload/SaveSystem.gd
index 43be0ca..ad3c15c 100644
--- a/scripts/autoload/SaveSystem.gd
+++ b/scripts/autoload/SaveSystem.gd
@@ -84,7 +84,7 @@ func _is_loadable_data(data: Variant) -> bool:
 	# Older saves can omit fields, but present collections must have the types
 	# expected by apply_save. A syntactically valid JSON object can still be
 	# damaged; reject it before replacing a known-good backup.
-	for key in ["resources", "buildings", "army", "wounded", "training", "heroes_state", "research_lv", "researching", "campaign_stars", "occupied", "army_away", "settings", "prod_frac", "quest_claimed", "daily_claimed", "world_resource_stock", "world_bounty_next_at", "ai_diplomacy", "world_raid"]:
+	for key in ["resources", "buildings", "army", "wounded", "training", "heroes_state", "research_lv", "researching", "campaign_stars", "occupied", "army_away", "settings", "prod_frac", "quest_claimed", "daily_claimed", "world_resource_stock", "world_bounty_next_at", "ai_diplomacy", "world_raid", "building_layout"]:
 		if data.has(key) and typeof(data[key]) != TYPE_DICTIONARY:
 			return false
 	for key in ["selected_heroes", "inventory", "marches"]:
@@ -94,6 +94,14 @@ func _is_loadable_data(data: Variant) -> bool:
 		for id in data.get(key, {}):
 			if typeof(data[key][id]) != TYPE_DICTIONARY:
 				return false
+	# A moved building is a plain {"x", "z"} pair; anything else is corruption.
+	for id in data.get("building_layout", {}):
+		var placed: Variant = data["building_layout"][id]
+		if typeof(placed) != TYPE_DICTIONARY:
+			return false
+		for axis in ["x", "z"]:
+			if placed.has(axis) and typeof(placed[axis]) not in [TYPE_INT, TYPE_FLOAT]:
+				return false
 	for id in data.get("heroes_state", {}):
 		var hero: Dictionary = data["heroes_state"][id]
 		if hero.has("gear") and typeof(hero["gear"]) != TYPE_DICTIONARY:
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index 39aaf0b..6d87374 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -61,6 +61,13 @@ const MINE_STEP := 0.2
 const MINE_PAYOUT_SHARE := 0.35
 const PROGRESS_BAR_WIDTH := 1.4
 
+# Drag-and-drop layout: hold a building, drag it on the ground grid, drop it.
+const DRAG_HOLD := 0.4
+const DRAG_SNAP := 1.0
+const DRAG_SPACING := 4.5
+const DRAG_CANCEL_PX := 22.0
+const DRAG_HIT_RADIUS := 2.4
+
 # Visual workers do not own resources. GameState remains the sole producer.
 const WORKER_RESOURCE := {"farm": "food", "lumber": "wood", "quarry": "stone", "iron_mine": "iron", "gold_mine": "gold"}
 
@@ -101,6 +108,16 @@ var _crop_patch: Node3D
 var _crop_overlay: StandardMaterial3D
 var _site_bars: Dictionary = {}
 var _meter_tick := 0.0
+var _press_active := false
+var _press_timer := 0.0
+var _press_screen := Vector2.ZERO
+var _press_id := ""
+var _dragging := false
+var _drag_id := ""
+var _drag_pos := Vector3.ZERO
+var _drag_ghost: Node3D
+var _drag_taps_backup := true
+var _drag_overlay: StandardMaterial3D
 
 
 func _ready() -> void:
@@ -154,9 +171,11 @@ func _ready() -> void:
 
 
 func slot_pos(id: String) -> Vector3:
+	# SLOTS stays the single source of default positions; a building the player
+	# dragged simply overrides its own entry from the save file.
 	if SLOTS.has(id):
-		return SLOTS[id]
-	return Vector3.ZERO
+		return GameState.layout_pos(id, SLOTS[id])
+	return GameState.layout_pos(id, Vector3.ZERO)
 
 
 func _on_resources_gained(deltas: Dictionary, source: String) -> void:
@@ -255,7 +274,7 @@ func _build_city_frame() -> void:
 		# reaching into the neighbouring lumber yard.
 		var farm_pen := MeshFactory.make_palisade_ring(2.4, 2.4, 14, 1.05)
 		farm_pen.name = "farm_pen"
-		farm_pen.position = SLOTS["farm"]
+		farm_pen.position = slot_pos("farm")
 		city_frame_root.add_child(farm_pen)
 
 	# Build only roads that lead to structures the player has actually built.
@@ -263,7 +282,7 @@ func _build_city_frame() -> void:
 	for id in SLOTS.keys():
 		if id == "castle" or not GameState.is_district_open(id):
 			continue
-		var dest: Vector3 = SLOTS[id]
+		var dest: Vector3 = slot_pos(str(id))
 		var mid := dest * 0.5
 		var road := MeshFactory.make_road(dest.length() + 0.5, 1.15)
 		road.name = "KingdomRoad_%s" % id
@@ -305,7 +324,7 @@ func _build_city_frame() -> void:
 		elif id == "warehouse":
 			pile_kind = "cash"
 		var pile := MeshFactory.make_resource_pile(pile_kind, 4)
-		pile.position = SLOTS[id] + Vector3(1.6, 0, 1.35)
+		pile.position = slot_pos(str(id)) + Vector3(1.6, 0, 1.35)
 		city_frame_root.add_child(pile)
 
 
@@ -344,7 +363,7 @@ func _spawn_locked_plots() -> void:
 		pad.name = "KingdomPlot_%s" % id if GameState.is_district_open(id) else marker_name
 		pad.set_meta("building_id", id)
 		pad.set_meta("district_locked", not GameState.is_district_open(id))
-		pad.position = SLOTS[id]
+		pad.position = slot_pos(str(id))
 		pad.scale = Vector3(0.85, 0.7, 0.85)
 		if GameState.is_district_open(id):
 			var label := MeshFactory.make_nameplate(Loc.building_name(id))
@@ -368,7 +387,7 @@ func _spawn_building(id: String) -> void:
 	var vis := BuildingNode.new()
 	vis.name = "KingdomBuilding_%s" % id
 	vis.configure(id, lv, busy, starter_visuals_active and id == "castle", just_finished)
-	vis.position = SLOTS[id]
+	vis.position = slot_pos(id)
 	world.add_child(vis)
 	visuals[id] = vis
 	_building_sigs[id] = "%d_%s" % [lv, busy]
@@ -449,7 +468,7 @@ func _spawn_wanderers() -> void:
 	# the keep as the player's ruler; later heroes appear only after the Hero Hall exists.
 	var hero_spots: Array = []
 	for offset in HERO_SPOT_OFFSETS:
-		hero_spots.append(SLOTS["hero_hall"] + offset)
+		hero_spots.append(slot_pos("hero_hall") + offset)
 	var hero_index := 0
 	for hero_id in GameState.unlocked_hero_ids():
 		if not GameState.is_active_hero(str(hero_id)):
@@ -492,9 +511,9 @@ func _spawn_wanderers() -> void:
 	# Two builders form the tiny starting crew. When the farm enters construction,
 	# they walk from the keep's camp to the farm scaffold instead of roaming the map.
 	var worker_spots := [Vector3(-4.8, 0, 4.2), Vector3(-6.2, 0, 5.4)] if starter_visuals_active else [
-		SLOTS["warehouse"] + Vector3(2.1, 0, -1.9),
-		SLOTS["lumber"] + Vector3(2.2, 0, 1.9),
-		SLOTS["quarry"] + Vector3(-2.2, 0, 1.9),
+		slot_pos("warehouse") + Vector3(2.1, 0, -1.9),
+		slot_pos("lumber") + Vector3(2.2, 0, 1.9),
+		slot_pos("quarry") + Vector3(-2.2, 0, 1.9),
 	]
 	for worker_index in worker_spots.size():
 		var identity := "builder:%d" % worker_index
@@ -506,7 +525,7 @@ func _spawn_wanderers() -> void:
 		worker.position = worker_spots[worker_index]
 		world.add_child(worker)
 		var home := worker.position
-		var target := SLOTS["farm"] + Vector3(-1.0 if worker_index == 0 else 1.0, 0, 0.8)
+		var target := slot_pos("farm") + Vector3(-1.0 if worker_index == 0 else 1.0, 0, 0.8)
 		var builder_actor := {"n": worker, "t": home + Vector3(0.7, 0, 0.3), "home": home, "target": target, "worker": true, "site": "farm", "index": worker_index, "bob": rng.randf() * TAU, "still": false}
 		if not starter_visuals_active:
 			builder_actor["kind"] = "builder"
@@ -527,7 +546,7 @@ func _spawn_wanderers() -> void:
 				continue
 			var site_worker := _make_worker(worker_spots.size() + si)
 			site_worker.name = "KingdomResourceWorker_%s" % site_id
-			site_worker.position = _worker_paths.nearest_open(SLOTS[site_id] + Vector3(2.0, 0, 1.1))
+			site_worker.position = _worker_paths.nearest_open(slot_pos(site_id) + Vector3(2.0, 0, 1.1))
 			var cargo := _make_worker_cargo(site_id)
 			site_worker.add_child(cargo)
 			cargo.visible = false
@@ -535,7 +554,7 @@ func _spawn_wanderers() -> void:
 			wanderers.append({"n": site_worker, "t": site_worker.position, "home": site_worker.position, "worker": true, "kind": "resource_worker", "phase": "work", "phase_time": 1.0 + float(si) * 0.3, "cargo": cargo, "site": site_id, "index": worker_spots.size() + si, "bob": rng.randf() * TAU, "still": false})
 
 	if not starter_visuals_active and GameState.building_level("barracks") > 0:
-		var yard := SLOTS["barracks"]
+		var yard := slot_pos("barracks")
 		for gi in 3:
 			var guard := Node3D.new()
 			guard.name = "KingdomYardGuard_%d" % gi
@@ -599,7 +618,11 @@ func _refresh_worker_navigation() -> void:
 		var base := 3.0 if id == "castle" else 1.6
 		var radius := base * ModelLibrary.building_scale(str(id), GameState.building_level(str(id)))
 		signature_parts.append("%d" % int(round(radius * 100.0)))
-		obstacles.append({"position": SLOTS[id], "radius": radius})
+		var at := slot_pos(str(id))
+		# Dragging a building must rebuild the grid, so its position is part of
+		# the signature just like its radius.
+		signature_parts.append("%d:%d" % [int(round(at.x * 10.0)), int(round(at.z * 10.0))])
+		obstacles.append({"position": at, "radius": radius})
 	_construction_sites = busy_sites
 	var signature := ",".join(signature_parts)
 	if signature == _worker_path_sig:
@@ -662,7 +685,7 @@ func _tick_builder(actor: Dictionary, delta: float, sites: Array) -> void:
 			actor["phase"] = "return"
 			_send_worker(actor, home)
 		elif SLOTS.has(job):
-			var site: Vector3 = SLOTS[job]
+			var site: Vector3 = slot_pos(job)
 			var offset := Vector3(-2.0 + float(int(actor.get("index", 0)) % 3) * 1.4, 0, 2.5)
 			actor["phase"] = "to_build"
 			_send_worker(actor, site + offset)
@@ -744,7 +767,9 @@ func _tick_resource_worker(actor: Dictionary, delta: float, caps: Dictionary = {
 	elif phase == "work":
 		actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
 		if float(actor["phase_time"]) <= 0.0:
-			var destination: Vector3 = SLOTS["warehouse"] + Vector3(-2.3, 0, 1.6) if GameState.building_level("warehouse") > 0 else SLOTS["castle"] + Vector3(3.7, 0, -1.5)
+			var destination := slot_pos("castle") + Vector3(3.7, 0, -1.5)
+			if GameState.building_level("warehouse") > 0:
+				destination = slot_pos("warehouse") + Vector3(-2.3, 0, 1.6)
 			_send_worker(actor, destination)
 			actor["phase"] = "to_store"
 			cargo.visible = true
@@ -1307,6 +1332,259 @@ func _park_auto_worker(actor: Dictionary) -> void:
 	actor["route"] = []
 
 
+func _screen_to_ground(screen: Vector2) -> Vector3:
+	# Flat kingdom floor: every building sits on y = 0, so the drop plane matches
+	# the slot grid exactly and a dragged model lands where it is drawn.
+	if camera == null:
+		return Vector3.ZERO
+	var origin := camera.project_ray_origin(screen)
+	var direction := camera.project_ray_normal(screen)
+	if absf(direction.y) < 0.0001:
+		return Vector3(origin.x, 0.0, origin.z)
+	var distance := -origin.y / direction.y
+	if distance <= 0.0:
+		return Vector3(origin.x, 0.0, origin.z)
+	var hit := origin + direction * distance
+	return Vector3(hit.x, 0.0, hit.z)
+
+
+func _draggable_at_screen(screen: Vector2) -> String:
+	if modal == null or modal.visible:
+		return ""
+	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
+	# Keep clear of the resource bar, the navigation bar and the control column.
+	if screen.y > view.size.y - 96.0 or screen.y < 64.0 or screen.x > view.size.x - 80.0:
+		return ""
+	var hovered := get_viewport().gui_get_hovered_control()
+	if hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
+		return ""
+	var ground := _screen_to_ground(screen)
+	var best := ""
+	var best_distance := DRAG_HIT_RADIUS
+	for key in SLOTS.keys():
+		var id := str(key)
+		if id == "castle" or not GameState.is_district_open(id):
+			continue
+		if GameState.building_level(id) <= 0 or not _building_visible(id) or GameState.building_busy(id):
+			continue
+		var at := slot_pos(id)
+		var distance := Vector2(at.x - ground.x, at.z - ground.z).length()
+		if distance < best_distance:
+			best_distance = distance
+			best = id
+	return best
+
+
+func _drag_material() -> StandardMaterial3D:
+	if _drag_overlay != null:
+		return _drag_overlay
+	_drag_overlay = StandardMaterial3D.new()
+	_drag_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
+	_drag_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
+	_drag_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
+	_drag_overlay.albedo_color = Color(0.98, 0.82, 0.30, 0.32)
+	return _drag_overlay
+
+
+func _apply_drag_overlay(node: Node) -> void:
+	if node is MeshInstance3D:
+		(node as MeshInstance3D).material_overlay = _drag_material()
+	for child in node.get_children():
+		_apply_drag_overlay(child)
+
+
+func _make_drag_ghost(id: String) -> Node3D:
+	if is_instance_valid(_drag_ghost):
+		_drag_ghost.queue_free()
+	_drag_ghost = null
+	var ghost := Node3D.new()
+	ghost.name = "BuildingDragGhost"
+	var pad := MeshFactory.make_plot()
+	pad.scale = Vector3(1.05, 0.55, 1.05)
+	ghost.add_child(pad)
+	var label := MeshFactory.make_nameplate(Loc.building_name(id))
+	label.position = Vector3(0, 1.1, 0)
+	ghost.add_child(label)
+	_apply_drag_overlay(ghost)
+	ghost.position = slot_pos(id)
+	world.add_child(ghost)
+	return ghost
+
+
+func _begin_drag() -> void:
+	_press_active = false
+	if _press_id == "" or not SLOTS.has(_press_id) or _press_id == "castle":
+		return
+	_dragging = true
+	_drag_id = _press_id
+	_drag_pos = slot_pos(_drag_id)
+	_drag_taps_backup = camera.consume_taps if camera != null else true
+	# The camera must not turn the release into a world tap or pan the view.
+	if camera != null:
+		camera.consume_taps = false
+	_drag_ghost = _make_drag_ghost(_drag_id)
+	AudioManager.play_click()
+
+
+func _cancel_press_if_moved(screen: Vector2) -> void:
+	if not _press_active:
+		return
+	if screen.distance_to(_press_screen) > DRAG_CANCEL_PX:
+		_press_active = false
+		_press_id = ""
+
+
+func _update_drag(screen: Vector2) -> void:
+	if not _dragging or not is_instance_valid(_drag_ghost):
+		return
+	var ground := _screen_to_ground(screen)
+	_drag_pos = Vector3(snappedf(ground.x, DRAG_SNAP), 0.0, snappedf(ground.z, DRAG_SNAP))
+	_drag_ghost.position = _drag_pos
+	var allowed := _layout_allowed(_drag_id, _drag_pos)
+	var tint := Color(0.98, 0.82, 0.30, 0.32) if allowed else Color(0.92, 0.26, 0.20, 0.32)
+	if _drag_overlay != null and _drag_overlay.albedo_color != tint:
+		_drag_overlay.albedo_color = tint
+
+
+func _layout_allowed(id: String, target: Vector3) -> bool:
+	# Bounded by the navigation region, clear of every other plot (a wider ring
+	# around the keep, which is 15.2 m across at level 10) and never on a locked
+	# district pad.
+	var nav_region: Rect2i = KingdomPathPlannerScript.REGION
+	var region := Rect2(Vector2(nav_region.position), Vector2(nav_region.size))
+	if not region.grow(-2.0).has_point(Vector2(target.x, target.z)):
+		return false
+	for key in SLOTS.keys():
+		var other := str(key)
+		if other == id:
+			continue
+		var need := 3.0
+		if _building_visible(other) and GameState.building_level(other) > 0:
+			need = DRAG_SPACING
+		if other == "castle":
+			var keep_level := maxi(1, GameState.building_level("castle"))
+			var keep_scale := ModelLibrary.building_scale("castle", keep_level)
+			need = DRAG_SPACING + 3.0 * keep_scale
+		var at := slot_pos(other)
+		if Vector2(at.x - target.x, at.z - target.z).length() < need:
+			return false
+	return true
+
+
+func _drop_building() -> void:
+	var id := _drag_id
+	if id == "" or not SLOTS.has(id):
+		return
+	if not _layout_allowed(id, _drag_pos):
+		_toast(Loc.t("arrange_blocked"))
+		AudioManager.play_click()
+		return
+	GameState.set_building_layout(id, _drag_pos)
+	_rebuild_after_layout(id)
+	AudioManager.play_click()
+	_toast(Loc.t("arrange_done"))
+
+
+func _rebuild_after_layout(_moved_id: String) -> void:
+	# Every derived position (roads, fences, resource piles, obstacle grid,
+	# worker homes, builder sites, hero spots) hangs off slot_pos(), so forcing
+	# each cache to miss is the whole update.
+	_city_frame_sig = ""
+	_plot_sig = ""
+	_worker_path_sig = ""
+	_building_sigs.clear()
+	_army_sig = ""
+	_rebuild_buildings()
+	_spawn_wanderers()
+	_refresh_worker_navigation()
+	for actor in wanderers:
+		var node: Node3D = actor.get("n")
+		if not is_instance_valid(node):
+			continue
+		if str(actor.get("kind", "")) == "resource_worker":
+			var site := str(actor.get("site", ""))
+			if site == "" or not SLOTS.has(site):
+				continue
+			var home := _worker_paths.nearest_open(slot_pos(site) + Vector3(2.0, 0, 1.1))
+			actor["home"] = home
+			actor["phase"] = "to_site"
+			_send_worker(actor, home)
+		elif str(actor.get("kind", "")) == "builder":
+			# Clearing the cached job makes the builder re-derive its build point.
+			actor["job"] = ""
+			actor["phase"] = "idle"
+
+
+func _finish_drag() -> void:
+	if is_instance_valid(_drag_ghost):
+		_drag_ghost.queue_free()
+	_drag_ghost = null
+	_dragging = false
+	_drag_id = ""
+	_press_id = ""
+	_press_active = false
+	_press_timer = 0.0
+	if camera != null:
+		camera.consume_taps = _drag_taps_backup
+
+
+func _input(event: InputEvent) -> void:
+	# Long-press a built, unlocked building to drag it on the ground grid. Presses
+	# are only observed here; the drag itself consumes input once it starts so
+	# the camera neither pans nor emits a world tap on release.
+	var screen := Vector2.INF
+	if event is InputEventScreenTouch:
+		var touch := event as InputEventScreenTouch
+		screen = touch.position
+		if not touch.pressed:
+			_release_drag()
+			return
+		_begin_press(screen)
+		return
+	if event is InputEventScreenDrag:
+		if _dragging:
+			_update_drag((event as InputEventScreenDrag).position)
+			get_viewport().set_input_as_handled()
+		else:
+			_cancel_press_if_moved((event as InputEventScreenDrag).position)
+		return
+	if event is InputEventMouseButton:
+		var mouse := event as InputEventMouseButton
+		# The emulated mouse copy of a touch must not start a second drag.
+		if mouse.device == InputEvent.DEVICE_ID_EMULATION or mouse.button_index != MOUSE_BUTTON_LEFT:
+			return
+		if not mouse.pressed:
+			_release_drag()
+			return
+		_begin_press(mouse.position)
+		return
+	if event is InputEventMouseMotion:
+		if _dragging:
+			_update_drag((event as InputEventMouseMotion).position)
+			get_viewport().set_input_as_handled()
+		elif _press_active:
+			_cancel_press_if_moved((event as InputEventMouseMotion).position)
+
+
+func _begin_press(screen: Vector2) -> void:
+	if _dragging:
+		return
+	_press_screen = screen
+	_press_timer = 0.0
+	_press_id = _draggable_at_screen(screen)
+	_press_active = _press_id != ""
+
+
+func _release_drag() -> void:
+	_press_active = false
+	_press_timer = 0.0
+	if not _dragging:
+		return
+	_drop_building()
+	_finish_drag()
+	get_viewport().set_input_as_handled()
+
+
 func _process(delta: float) -> void:
 	# Single wind ticker for the whole settlement (see scripts/mesh/WindSway.gd).
 	WindSway.advance(delta)
@@ -1318,6 +1596,10 @@ func _process(delta: float) -> void:
 		_meter_tick = 0.12
 		_refresh_site_meters()
 		_refresh_crop_patch()
+	if _press_active and not _dragging:
+		_press_timer += delta
+		if _press_timer >= DRAG_HOLD:
+			_begin_drag()
 	var worker_caps: Dictionary = {}
 	for w in wanderers:
 		var n: Node3D = w["n"]
@@ -1367,7 +1649,7 @@ func _process(delta: float) -> void:
 			if bool(w.get("worker", false)):
 				var site := str(w.get("site", "farm"))
 				if SLOTS.has(site) and (GameState.building_busy(site) or GameState.building_level(site) > 0):
-					w["t"] = SLOTS[site] + Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.1, 1.1))
+					w["t"] = slot_pos(site) + Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.1, 1.1))
 				else:
 					var home: Vector3 = w.get("home", n.position)
 					w["t"] = home + Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-0.8, 0.8))
@@ -1504,7 +1786,7 @@ func _on_tap(point: Vector3) -> void:
 	var best_id := ""
 	var best := 2.6
 	for id in SLOTS.keys():
-		var p: Vector3 = SLOTS[id]
+		var p: Vector3 = slot_pos(str(id))
 		var d := Vector2(p.x, p.z).distance_to(Vector2(point.x, point.z))
 		if d < best:
 			best = d
diff --git a/tests/runtime_tests.gd b/tests/runtime_tests.gd
index e7b35ec..d8a30c3 100644
--- a/tests/runtime_tests.gd
+++ b/tests/runtime_tests.gd
@@ -1293,7 +1293,7 @@ func _run() -> void:
 	GameState.apply_save(snapshot)
 	_check(absf(GameState.heal_frac - 0.42) < 0.001, "Healing fraction survives save and restore")
 	_check(absf(float(GameState.prod_frac.get("food", 0.0)) - 0.37) < 0.001, "Production fraction survives save and restore")
-	_check(int(snapshot.get("version", 0)) == 5, "Save version is 5")
+	_check(int(snapshot.get("version", 0)) == 6, "Save version is 6")
 
 	GameState.reset_new_game()
 	GameState.buildings["barracks"] = {"level": 1, "busy_until": 0, "pending_level": 0}
@@ -1887,8 +1887,8 @@ func _run() -> void:
 	_release_test_node(host3)
 	_check(Catalog.units.has("ghost"), "catalog includes original ghost unit")
 	var ksrc := FileAccess.get_file_as_string("res://scripts/kingdom/KingdomController.gd")
-	_check(ksrc.find("\"warehouse\": Vector3(-11, 0, 6)") >= 0, "warehouse slot sits outside the castle pad")
-	_check(ksrc.find("\"hospital\": Vector3(11, 0, 6)") >= 0, "hospital slot sits outside the castle pad")
+	_check(ksrc.find("\"warehouse\": Vector3(-9.8, 0, 6.6)") >= 0, "warehouse slot sits outside the castle pad")
+	_check(ksrc.find("\"hospital\": Vector3(9.8, 0, 6.6)") >= 0, "hospital slot sits outside the castle pad")
 	_check(ksrc.find("\"walls\": Vector3(0, 0, 11)") >= 0, "walls slot sits outside the castle pad")
 
 	# --- Regression: overlapping hit flashes restore the true instance material ---
diff --git a/tests/test_active_kingdom.gd b/tests/test_active_kingdom.gd
new file mode 100644
index 0000000..a3cf547
--- /dev/null
+++ b/tests/test_active_kingdom.gd
@@ -0,0 +1,134 @@
+extends SceneTree
+
+# Contracts for the active-kingdom conversion: the manual-gather entry point in
+# GameState, the save-v6 building layout and the tunables the controller exposes.
+# Runs headless against the real autoloads with an isolated XDG_DATA_HOME.
+var state
+var checks := 0
+var failures := 0
+
+
+func _init() -> void:
+	call_deferred("_run")
+
+
+func check(condition: bool, message: String) -> void:
+	checks += 1
+	if not condition:
+		failures += 1
+		push_error("ACTIVE_KINGDOM_FAILED: " + message)
+
+
+func _run() -> void:
+	state = root.get_node("GameState")
+	_test_save_version()
+	_test_layout_round_trip()
+	_test_layout_migration()
+	_test_add_resources()
+	_test_tunables()
+	state.reset_new_game()
+	print("ACTIVE_KINGDOM_CHECKS=", checks, " FAILURES=", failures)
+	if failures == 0:
+		print("ACTIVE_KINGDOM_PASSED")
+	quit(0 if failures == 0 else 1)
+
+
+func _test_save_version() -> void:
+	state.reset_new_game()
+	check(int(state.SAVE_VERSION) == 6, "save version raised to six")
+	check(state.building_layout.is_empty(), "a fresh game has no moved buildings")
+	check(state.to_save().has("building_layout"), "layout is part of the save record")
+
+
+func _test_layout_round_trip() -> void:
+	state.reset_new_game()
+	var fallback := Vector3(0, 0, -3.4)
+	check(state.layout_pos("farm", fallback) == fallback, "an unmoved building keeps its default slot")
+	state.set_building_layout("farm", Vector3(-4.2, 0, 7.28))
+	var placed: Vector3 = state.layout_pos("farm", fallback)
+	check(is_equal_approx(placed.x, -4.2) and is_equal_approx(placed.z, 7.28), "a moved building reports its saved spot")
+	check(is_equal_approx(placed.y, 0.0), "layout keeps the settlement on the ground plane")
+	state.set_building_layout("castle", Vector3(5, 0, 5))
+	var castle_default := Vector3(0, 0, 0)
+	check(state.layout_pos("castle", castle_default).is_equal_approx(castle_default), "the keep cannot be dragged")
+	var snapshot: Dictionary = state.to_save().duplicate(true)
+	state.building_layout = {}
+	state.apply_save(snapshot)
+	placed = state.layout_pos("farm", Vector3.ZERO)
+	check(is_equal_approx(placed.x, -4.2) and is_equal_approx(placed.z, 7.28), "a moved building survives save and reload")
+
+
+func _test_layout_migration() -> void:
+	# Version five had no layout key at all: every building must land on its slot.
+	state.reset_new_game()
+	state.set_building_layout("lumber", Vector3(4.0, 0, -8.0))
+	var snapshot: Dictionary = state.to_save().duplicate(true)
+	var legacy := snapshot.duplicate(true)
+	legacy.erase("building_layout")
+	legacy["version"] = 5
+	state.apply_save(legacy)
+	var fallback := Vector3(-13.8, 0, -3.4)
+	check(state.building_layout.is_empty(), "version five saves load with an empty layout")
+	check(state.layout_pos("lumber", fallback).is_equal_approx(fallback), "version five keeps the default slot grid")
+	# A damaged record must not move anything to an impossible place.
+	var broken := snapshot.duplicate(true)
+	broken["building_layout"] = {
+		"farm": {"x": "left", "z": 3.0},
+		"lumber": {"x": 999.0, "z": 0.0},
+		"quarry": {"x": 2.5, "z": -3.5},
+	}
+	state.apply_save(broken)
+	check(not state.building_layout.has("farm"), "a non-numeric placement is dropped")
+	check(not state.building_layout.has("lumber"), "an out-of-bounds placement is dropped")
+	check(state.building_layout.has("quarry"), "a valid placement in the same record survives")
+
+
+func _test_add_resources() -> void:
+	state.reset_new_game()
+	var seen: Array = []
+	var handler := func(deltas: Dictionary, source: String) -> void:
+		seen.append([deltas.duplicate(), source])
+	state.resources_gained.connect(handler)
+	state.resources["food"] = 0
+	state.add_resources({"food": 42, "wood": 0}, "manual_gather")
+	check(int(state.resources["food"]) == 42, "a manual gain is credited")
+	check(seen.size() == 1, "a manual gain announces itself once")
+	if seen.size() == 1:
+		check(str(seen[0][1]) == "manual_gather", "the announcement keeps the manual_gather source")
+		check(int(seen[0][0].get("food", 0)) == 42, "the announcement carries the delivered amount")
+		check(not seen[0][0].has("wood") or int(seen[0][0]["wood"]) == 0, "empty deltas are not announced")
+	var cap := int(state.storage_caps()["food"])
+	state.resources["food"] = cap - 5
+	seen.clear()
+	state.add_resources({"food": 100}, "manual_gather")
+	check(int(state.resources["food"]) == cap, "storage caps clamp manual gains")
+	check(seen.size() == 1 and int(seen[0][0]["food"]) == 5, "only the delivered amount is announced")
+	seen.clear()
+	state.add_resources({"food": 10}, "manual_gather")
+	check(seen.is_empty(), "a full store announces nothing")
+	check(int(state.resources["food"]) == cap, "a full store cannot overflow")
+	state.resources_gained.disconnect(handler)
+
+
+func _test_tunables() -> void:
+	var konst: Dictionary = load("res://scripts/kingdom/KingdomController.gd").get_script_constant_map()
+	check(is_equal_approx(float(konst.get("GATHER_COST", 0.0)), 12.0), "gather costs twelve energy")
+	check(is_equal_approx(float(konst.get("GATHER_COOLDOWN", 0.0)), 1.0), "gathering has a one second cooldown")
+	check(is_equal_approx(float(konst.get("ENERGY_MAX", 0.0)), 100.0), "the king has one hundred energy")
+	check(is_equal_approx(float(konst.get("ENERGY_REGEN", 0.0)), 4.0), "energy regenerates four per second")
+	check(is_equal_approx(float(konst.get("GATHER_RANGE", 0.0)), 2.8), "gathering needs two point eight metres")
+	check(is_equal_approx(float(konst.get("FARM_GROW_SECONDS", 0.0)), 20.0), "a farm crop grows in twenty seconds")
+	check(int(konst.get("FARM_SEED_COST", 0)) == 5, "a seed costs five food")
+	check(is_equal_approx(float(konst.get("MINE_STEP", 0.0)), 0.2), "one swing fills a fifth of the meter")
+	check(is_equal_approx(float(konst.get("DRAG_HOLD", 0.0)), 0.4), "dragging needs a four hundred millisecond hold")
+	check(is_equal_approx(float(konst.get("DRAG_SNAP", 0.0)), 1.0), "drops snap to a one metre grid")
+	check(is_equal_approx(float(konst.get("DRAG_SPACING", 0.0)), 4.5), "buildings keep four point five metres apart")
+	var base: Dictionary = konst.get("GATHER_BASE", {})
+	check(int(base.get("farm", 0)) == 14 and int(base.get("lumber", 0)) == 12 and int(base.get("quarry", 0)) == 11, "gather bases match the design")
+	check(int(base.get("iron_mine", 0)) == 9 and int(base.get("gold_mine", 0)) == 7, "mine gather bases match the design")
+	var loc = root.get_node("Loc")
+	for key in ["manual_gather_done", "manual_gather_far", "manual_gather_tired", "storage_full", "act_gather",
+			"act_plant", "act_harvest", "act_growing", "act_extract", "plant_done", "plant_no_seed",
+			"harvest_done", "mine_payout_done", "arrange_done", "arrange_blocked", "auto_workers", "hero_energy"]:
+		check(str(loc.t(key)) != str(key), "Arabic string exists for %s" % str(key))
+	check(str(loc.t("manual_gather_done")).contains("%d"), "the gather toast keeps its amount placeholder")
diff --git a/tests/test_world_gather.gd b/tests/test_world_gather.gd
index 413ebf4..de77072 100644
--- a/tests/test_world_gather.gd
+++ b/tests/test_world_gather.gd
@@ -44,7 +44,7 @@ func _run() -> void:
 	check(state.gather_arrived(mid).is_empty() and state.start_march("oasis", {"swordsman": 1}, []).is_empty(), "active collection cannot be duplicated or bypassed")
 	march = state.march_by_id(mid)
 	var saved: Dictionary = state.to_save().duplicate(true)
-	check(int(saved.get("version", 0)) == 5, "new resource mission uses a versioned save")
+	check(int(saved.get("version", 0)) == 6, "new resource mission uses a versioned save")
 	var malformed := saved.duplicate(true)
 	malformed["marches"][0]["cargo"] = "broken"
 	check(not root.get_node("SaveSystem")._is_loadable_data(malformed), "invalid cargo is rejected before overwriting a sound backup")
```

### a14f3e7 — E — المهام النشطة

```diff
diff --git a/scripts/autoload/Loc.gd b/scripts/autoload/Loc.gd
index 57b3938..7aa0edb 100644
--- a/scripts/autoload/Loc.gd
+++ b/scripts/autoload/Loc.gd
@@ -224,6 +224,10 @@ var _t: Dictionary = {
 	"mine_payout_done": "استخرجت",
 	"arrange_done": "تم ترتيب المبنى في مكانه الجديد.",
 	"arrange_blocked": "لا يمكن وضع المبنى هنا: المسافة أو الحدود غير مناسبة.",
+	"quest_manual_gather": "اجمع 30 موردًا يدويًا",
+	"daily_manual_gather": "اجمع 40 موردًا يدويًا اليوم",
+	"daily_harvest": "ازرع واحصد 3 محاصيل اليوم",
+	"daily_arrange": "رتّب مبنى في مكان جديد اليوم",
 }
 
 
diff --git a/scripts/autoload/QuestManager.gd b/scripts/autoload/QuestManager.gd
index 584618e..50da2c4 100644
--- a/scripts/autoload/QuestManager.gd
+++ b/scripts/autoload/QuestManager.gd
@@ -2,6 +2,12 @@ extends Node
 
 signal quests_changed
 
+# Counters for the active-play dailies ("gather X by hand", "plant and harvest",
+# "arrange a building"). They live for one day and only feed the claim checks;
+# what is claimed is persisted in GameState.daily_claimed.
+var _progress: Dictionary = {}
+var _progress_day := ""
+
 
 func _ready() -> void:
 	pass
@@ -12,6 +18,24 @@ func snapshot_day() -> String:
 	return "%04d-%02d-%02d" % [int(t.get("year", 0)), int(t.get("month", 0)), int(t.get("day", 0))]
 
 
+func _counters() -> Dictionary:
+	var today := snapshot_day()
+	if _progress_day != today:
+		_progress_day = today
+		_progress.clear()
+	return _progress
+
+
+func _bump(event: String, amount: int) -> int:
+	var counters := _counters()
+	counters[event] = int(counters.get(event, 0)) + amount
+	return int(counters[event])
+
+
+func progress_of(event: String) -> int:
+	return int(_counters().get(event, 0))
+
+
 func _roll_daily_if_needed() -> void:
 	var today := snapshot_day()
 	if GameState.resources.is_empty():
@@ -53,6 +77,9 @@ func _try_claim(list: Array, id_key: String, claimed: Dictionary, ev: String, pa
 				continue
 			if target == "" and payload.is_empty():
 				continue
+		var need := int(q.get("need", 0))
+		if need > 0 and int(payload.get("count", 0)) < need:
+			continue
 		if ev == "battle_win":
 			var st := str(q.get("stage", ""))
 			if st != "" and st != str(payload.get("stage", "")):
@@ -96,6 +123,30 @@ func notify_gather(delivered: Dictionary) -> void:
 	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "gather", {})
 
 
+func notify_manual_gather(amount: int) -> void:
+	if amount <= 0:
+		return
+	_roll_daily_if_needed()
+	var total := _bump("manual_gather", amount)
+	var payload := {"count": total}
+	# The world-gather quests keep their own event; kingdom gathering never
+	# completes a world map mission.
+	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "manual_gather", payload)
+	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "manual_gather", payload)
+
+
+func notify_harvest() -> void:
+	_roll_daily_if_needed()
+	var total := _bump("harvest", 1)
+	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "harvest", {"count": total})
+
+
+func notify_build_move() -> void:
+	_roll_daily_if_needed()
+	var total := _bump("build_move", 1)
+	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "build_move", {"count": total})
+
+
 func notify_research() -> void:
 	_roll_daily_if_needed()
 	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "research", {})
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index 6d87374..8e7be78 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -1019,6 +1019,8 @@ func _on_manual_gather() -> void:
 	var before := int(GameState.resources.get(resource, 0))
 	GameState.add_resources({resource: amount}, "manual_gather")
 	var gained := int(GameState.resources.get(resource, 0)) - before
+	if gained > 0 and QuestManager != null:
+		QuestManager.notify_manual_gather(gained)
 	_hero_gather_feedback(actor, site, resource, gained)
 
 
@@ -1144,6 +1146,10 @@ func _on_harvest() -> void:
 	var gained := int(GameState.resources.get("food", 0)) - before
 	farm_state["phase"] = "empty"
 	farm_state["planted_at"] = 0.0
+	if gained > 0 and QuestManager != null:
+		QuestManager.notify_manual_gather(gained)
+	if QuestManager != null:
+		QuestManager.notify_harvest()
 	var actor := _hero_actor("malik")
 	if not actor.is_empty():
 		_hero_gather_feedback(actor, "farm", "food", gained, "harvest_done")
@@ -1184,6 +1190,8 @@ func _on_mine_swing(site: String) -> void:
 	GameState.add_resources({resource: amount}, "manual_gather")
 	var gained := int(GameState.resources.get(resource, 0)) - before
 	_update_progress_bar(site)
+	if gained > 0 and QuestManager != null:
+		QuestManager.notify_manual_gather(gained)
 	if gained > 0:
 		_toast("%s %d %s" % [Loc.t("mine_payout_done"), gained, Loc.t(resource)])
 
@@ -1482,6 +1490,11 @@ func _drop_building() -> void:
 	GameState.set_building_layout(id, _drag_pos)
 	_rebuild_after_layout(id)
 	AudioManager.play_click()
+	if is_instance_valid(world):
+		var at := slot_pos(id) + Vector3(0, 0.45, 0)
+		CombatVfx.skill_burst(world, at, Color(0.95, 0.80, 0.35), "heal")
+	if QuestManager != null:
+		QuestManager.notify_build_move()
 	_toast(Loc.t("arrange_done"))
 
 
@@ -2456,12 +2469,23 @@ func _open_quests() -> void:
 	for q in ProgressRules.QUESTS:
 		var qid := str(q.get("id", ""))
 		var mark := Loc.t("claimed") if QuestManager.is_claimed(qid) else Loc.t("idle")
-		v.add_child(UIKit.label("%s — %s" % [Loc.t(str(q.get("text_key", qid))), mark], 14))
+		var qtext := "%s%s — %s" % [Loc.t(str(q.get("text_key", qid))), _quest_progress(q), mark]
+		v.add_child(UIKit.label(qtext, 14))
 	v.add_child(UIKit.label(Loc.t("rewards"), 16, UIKit.GOLD))
 	for q2 in ProgressRules.DAILY:
 		var did := str(q2.get("id", ""))
 		var mark2 := Loc.t("claimed") if QuestManager.is_daily_claimed(did) else Loc.t("idle")
-		v.add_child(UIKit.label("%s — %s" % [Loc.t(str(q2.get("text_key", did))), mark2], 14))
+		var dtext := "%s%s — %s" % [Loc.t(str(q2.get("text_key", did))), _quest_progress(q2), mark2]
+		v.add_child(UIKit.label(dtext, 14))
+
+
+func _quest_progress(quest: Dictionary) -> String:
+	# Only the counted active-play quests show a denominator; every other quest
+	# keeps its original single-line label.
+	var need := int(quest.get("need", 0))
+	if need <= 0 or QuestManager == null:
+		return ""
+	return " (%d/%d)" % [mini(need, QuestManager.progress_of(str(quest.get("event", "")))), need]
 
 
 func _toast(msg: String) -> void:
diff --git a/scripts/progress/ProgressRules.gd b/scripts/progress/ProgressRules.gd
index 5253bbb..a3ff4a8 100644
--- a/scripts/progress/ProgressRules.gd
+++ b/scripts/progress/ProgressRules.gd
@@ -27,6 +27,7 @@ const QUESTS: Array = [
 	{"id": "q_c1s1", "text_key": "quest_c1s1", "event": "battle_win", "stage": "c1s1", "reward": {"wood": 80, "gold": 50, "xp": 20}},
 	{"id": "q_research", "text_key": "quest_research", "event": "research", "reward": {"gold": 45, "iron": 20, "xp": 15}},
 	{"id": "q_world_gather", "text_key": "quest_world_gather", "event": "gather", "reward": {"gold": 30, "food": 30}},
+	{"id": "q_manual_gather", "text_key": "quest_manual_gather", "event": "manual_gather", "need": 30, "reward": {"gold": 20, "wood": 40}},
 ]
 
 const DAILY: Array = [
@@ -35,6 +36,9 @@ const DAILY: Array = [
 	{"id": "d_battle", "text_key": "daily_battle", "event": "battle_win", "reward": {"gold": 35, "iron": 15}},
 	{"id": "d_research", "text_key": "daily_research", "event": "research", "reward": {"gold": 20, "stone": 20}},
 	{"id": "d_world_gather", "text_key": "daily_world_gather", "event": "gather", "reward": {"wood": 25}},
+	{"id": "d_manual_gather", "text_key": "daily_manual_gather", "event": "manual_gather", "need": 40, "reward": {"gold": 25}},
+	{"id": "d_harvest", "text_key": "daily_harvest", "event": "harvest", "need": 3, "reward": {"food": 60}},
+	{"id": "d_arrange", "text_key": "daily_arrange", "event": "build_move", "need": 1, "reward": {"stone": 40}},
 ]
 
 
diff --git a/tests/test_active_kingdom.gd b/tests/test_active_kingdom.gd
index a3cf547..99cf3a1 100644
--- a/tests/test_active_kingdom.gd
+++ b/tests/test_active_kingdom.gd
@@ -26,6 +26,7 @@ func _run() -> void:
 	_test_layout_migration()
 	_test_add_resources()
 	_test_tunables()
+	_test_active_quests()
 	state.reset_new_game()
 	print("ACTIVE_KINGDOM_CHECKS=", checks, " FAILURES=", failures)
 	if failures == 0:
@@ -110,6 +111,34 @@ func _test_add_resources() -> void:
 	state.resources_gained.disconnect(handler)
 
 
+func _test_active_quests() -> void:
+	state.reset_new_game()
+	var quests = root.get_node("QuestManager")
+	state.daily_day = quests.snapshot_day()
+	state.daily_claimed = {}
+	state.quest_claimed = {}
+	# Keep the one-time quests out of the way so only the new dailies can fire.
+	for quest in ProgressRules.QUESTS:
+		if str(quest.get("id", "")) != "q_manual_gather":
+			state.quest_claimed[str(quest.get("id", ""))] = true
+	quests.notify_manual_gather(10)
+	check(quests.progress_of("manual_gather") == 10, "manual gathering accumulates a counter")
+	check(not quests.is_daily_claimed("d_manual_gather"), "the daily is not claimed before its threshold")
+	quests.notify_manual_gather(30)
+	check(quests.progress_of("manual_gather") == 40, "manual gathering keeps counting past the threshold")
+	check(quests.is_daily_claimed("d_manual_gather"), "forty units of hand gathering claim the daily")
+	check(quests.is_claimed("q_manual_gather"), "thirty units also claim the one-time gather quest")
+	quests.notify_harvest()
+	quests.notify_harvest()
+	check(not quests.is_daily_claimed("d_harvest"), "two harvests are not enough")
+	quests.notify_harvest()
+	check(quests.is_daily_claimed("d_harvest"), "three harvests claim the harvest daily")
+	quests.notify_build_move()
+	check(quests.is_daily_claimed("d_arrange"), "one arranged building claims the layout daily")
+	# A world-map gathering delivery still belongs to its own quest line.
+	check(not quests.is_daily_claimed("d_world_gather"), "kingdom gathering never claims the world gather daily")
+
+
 func _test_tunables() -> void:
 	var konst: Dictionary = load("res://scripts/kingdom/KingdomController.gd").get_script_constant_map()
 	check(is_equal_approx(float(konst.get("GATHER_COST", 0.0)), 12.0), "gather costs twelve energy")
```

### 2e61530 — ضبط التسمية وحماية الحصاد

```diff
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index 8e7be78..acb4350 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -110,7 +110,7 @@ var _site_bars: Dictionary = {}
 var _meter_tick := 0.0
 var _press_active := false
 var _press_timer := 0.0
-var _press_screen := Vector2.ZERO
+var _press_pos := Vector2.ZERO
 var _press_id := ""
 var _dragging := false
 var _drag_id := ""
@@ -1136,6 +1136,10 @@ func _on_harvest() -> void:
 	if hero_energy < GATHER_COST:
 		_toast(Loc.t("manual_gather_tired"))
 		return
+	if int(GameState.resources.get("food", 0)) >= int(GameState.storage_caps().get("food", 0)):
+		# A ripe crop waits in the field instead of being harvested into a full store.
+		_toast(Loc.t("storage_full"))
+		return
 	var level := maxi(1, GameState.building_level("farm"))
 	var amount := int(round(FARM_HARVEST_BASE * (1.0 + 0.12 * float(level))))
 	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
@@ -1294,7 +1298,8 @@ func _refresh_crop_patch() -> void:
 		_crop_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
 		for child in _crop_patch.get_children():
 			_apply_crop_overlay(child)
-	_crop_patch.position = slot_pos("farm") + Vector3(0, 0.03, 0)
+	# The field lies in front of the farm house so the two models never intersect.
+	_crop_patch.position = slot_pos("farm") + Vector3(0, 0.03, 1.55)
 	var phase := _farm_phase()
 	var share := 0.0
 	if phase == "growing":
@@ -1437,16 +1442,20 @@ func _begin_drag() -> void:
 func _cancel_press_if_moved(screen: Vector2) -> void:
 	if not _press_active:
 		return
-	if screen.distance_to(_press_screen) > DRAG_CANCEL_PX:
+	if screen.distance_to(_press_pos) > DRAG_CANCEL_PX:
 		_press_active = false
 		_press_id = ""
 
 
+func _snap_grid(point: Vector3) -> Vector3:
+	# Whole-metre grid so a dropped building lines up with its neighbours.
+	return Vector3(snappedf(point.x, DRAG_SNAP), 0.0, snappedf(point.z, DRAG_SNAP))
+
+
 func _update_drag(screen: Vector2) -> void:
 	if not _dragging or not is_instance_valid(_drag_ghost):
 		return
-	var ground := _screen_to_ground(screen)
-	_drag_pos = Vector3(snappedf(ground.x, DRAG_SNAP), 0.0, snappedf(ground.z, DRAG_SNAP))
+	_drag_pos = _snap_grid(_screen_to_ground(screen))
 	_drag_ghost.position = _drag_pos
 	var allowed := _layout_allowed(_drag_id, _drag_pos)
 	var tint := Color(0.98, 0.82, 0.30, 0.32) if allowed else Color(0.92, 0.26, 0.20, 0.32)
@@ -1483,6 +1492,9 @@ func _drop_building() -> void:
 	var id := _drag_id
 	if id == "" or not SLOTS.has(id):
 		return
+	if slot_pos(id).distance_to(_drag_pos) < 0.2:
+		# A long press that never moved is not an arrangement; stay silent.
+		return
 	if not _layout_allowed(id, _drag_pos):
 		_toast(Loc.t("arrange_blocked"))
 		AudioManager.play_click()
@@ -1545,7 +1557,7 @@ func _input(event: InputEvent) -> void:
 	# Long-press a built, unlocked building to drag it on the ground grid. Presses
 	# are only observed here; the drag itself consumes input once it starts so
 	# the camera neither pans nor emits a world tap on release.
-	var screen := Vector2.INF
+	var screen := Vector2.ZERO
 	if event is InputEventScreenTouch:
 		var touch := event as InputEventScreenTouch
 		screen = touch.position
@@ -1582,7 +1594,7 @@ func _input(event: InputEvent) -> void:
 func _begin_press(screen: Vector2) -> void:
 	if _dragging:
 		return
-	_press_screen = screen
+	_press_pos = screen
 	_press_timer = 0.0
 	_press_id = _draggable_at_screen(screen)
 	_press_active = _press_id != ""
```

### 8096b06 — استعادة سحب فُقد إفلاته

```diff
diff --git a/scripts/kingdom/KingdomController.gd b/scripts/kingdom/KingdomController.gd
index acb4350..d703338 100644
--- a/scripts/kingdom/KingdomController.gd
+++ b/scripts/kingdom/KingdomController.gd
@@ -117,6 +117,7 @@ var _drag_id := ""
 var _drag_pos := Vector3.ZERO
 var _drag_ghost: Node3D
 var _drag_taps_backup := true
+var _drag_from_mouse := false
 var _drag_overlay: StandardMaterial3D
 
 
@@ -1581,7 +1582,7 @@ func _input(event: InputEvent) -> void:
 		if not mouse.pressed:
 			_release_drag()
 			return
-		_begin_press(mouse.position)
+		_begin_press(mouse.position, true)
 		return
 	if event is InputEventMouseMotion:
 		if _dragging:
@@ -1591,13 +1592,14 @@ func _input(event: InputEvent) -> void:
 			_cancel_press_if_moved((event as InputEventMouseMotion).position)
 
 
-func _begin_press(screen: Vector2) -> void:
+func _begin_press(screen: Vector2, from_mouse := false) -> void:
 	if _dragging:
 		return
 	_press_pos = screen
 	_press_timer = 0.0
 	_press_id = _draggable_at_screen(screen)
 	_press_active = _press_id != ""
+	_drag_from_mouse = from_mouse
 
 
 func _release_drag() -> void:
@@ -1625,6 +1627,11 @@ func _process(delta: float) -> void:
 		_press_timer += delta
 		if _press_timer >= DRAG_HOLD:
 			_begin_drag()
+	# Safety net for a missed mouse release (window unfocused mid-drag): never
+	# leave the building lifted or the camera taps disabled.
+	if _dragging and _drag_from_mouse and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
+		_drop_building()
+		_finish_drag()
 	var worker_caps: Dictionary = {}
 	for w in wanderers:
 		var n: Node3D = w["n"]
```

