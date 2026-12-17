# مالك وورز — تقرير 0.8.0 (مظهر كرتوني نهاري + إصلاح التصدير)

الفرع: `arena/f7a0484c-malekwars-android`  
الأساس: `af50c10` ثم هذه الطبقة الفنية.

## ما أُضيف فعلياً

- **خامات أصلية** 512px: حجر، قرميد، خشب، عشب، تراب، معدن، قماش تركواز، جلد (`assets/materials/`).
- **شخصيات أصلية** عبر `CharacterFactory`: وجه (عينان/حواجب/فم)، أطقم مختلفة لكل فئة، CapsuleMesh للأطراف كما في `af50c10`.
- **هيكل Skeleton3D** (8+ عظام) و **AnimationPlayer** بمشاهد: idle, walk, run, attack, defend, hurt, death, victory.
- **تضاريس** ArrayMesh مع ارتفاع، MultiMesh للعشب، بركة ماء، سماء إجرائية سابقة.
- **المباني** ما زالت أطقم Godot مع خامات حجر/عشب/تراب؛ ليست نماذج glTF خارجية.

## الوحدات والأبطال

وحدات: سياف، رماح، درع، رامق، قواس، فارس، فارس ثقيل، منجنيق، ساحر + وحوش.  
أبطال: مالك، ليلى، فارس، زهرة، وردان، رامي — أطقم مختلفة (تاج/قلنسوة/خوذة/لحية/شعر).

لا ملفات Mixamo/Kenney في المستودع. التراخيص في `assets/LICENSE.md`.

## الرسوم المتحركة

تعمل عبر AnimationPlayer على الجنود البشريين. الفرسان يحرّكون أرجل الحصان بالتحريك السابق. لم تُختبر على جهاز.

## الصدق البصري

هذا **ليس** مستوى لعبة تجارية مرجعية. القلعة والمباني ما زالت هندسة منخفضة التكلفة + خامة. الشخصيات stylized منخفضة الأضلاع مع وجوه وأسلحة مميزة — أفضل من المكعب الرمادي، وليست شخصيات AAA.

## الاختبار والجهاز

تُشغَّل في CI. لا ادّعاء لعب على هاتف لهذه النسخة.


## تحديث التدقيق الفني — commit d1213f3

- أضيفت ملفات GLB مستقلة مع أطلس خامات مضمن، وتم ربطها عبر `ModelLibrary.instance_unit` و`MeshFactory.make_unit`؛ لا يزال هناك fallback إجرائي عند غياب الأصل.
- الفارس ومالك والرامي يملكون meshes متعددة ومواد وبيانات skinning وحركات GLTF مستوردة. المنجنيق وآلات الحصار أصول مستقلة stylized.
- معرض HTML يحمّل الأصول ذاتها من `preview/models/malek`، ولا يستخدم البديل المكعّب إلا عند تشغيل وضع المقارنة يدوياً.
- ما زال مستوى الفن Stylized procedural وليس AAA، والمباني مبنية من أجزاء Kenney معيارية وليست مجموعة مبانٍ فريدة عالية التفاصيل.
- التحقق الآلي لا يثبت المظهر على كل هاتف؛ يلزم فحص بصري على جهاز Android بعد البناء.

## إصلاحات الجودة والتحقق

- فاحص الأصول الصارم `tools/check_assets.py` يتحقق من سلامة GLB، والـ textures/skins/animations، وتطابق نسخ اللعبة والمعرض.
- CI يشغّل فاحص الأصول قبل اختبارات Godot.
- معرض HTML يستخدم رقم طلب لمنع نتائج التحميل القديمة من استبدال الاختيار الحالي، ويتخلص من هندسة وخامات النموذج عند تبديله.


## Art overhaul — 2026-12-10

- Expanded the modular castle composition with a raised foundation, gate approach, layered keep details, windowed wall accents, corner stonework, roofline variation, banners, rocks and entrance torches.
- Improved tower assembly with alternating architectural trim, upper window/roof variants and pennants.
- Corrected kingdom terrain layering: the large ground sheet now sits below the height mesh instead of hiding most relief.
- Removed the oversized flat yard/ring overlays and flattened the buildable town footprint in the terrain mesh itself, blending into perimeter hills beyond the outer wall.
- This is a cohesive in-game scene and architecture pass, not a claim of AAA or exact asset parity with Lords Mobile. The current architecture still uses licensed modular Kenney GLBs; bespoke high-detail building art and a visual device review remain future work.

## Tactical systems pass — 2026-12-10

- Added role-aware deployment lanes: infantry forward, ranged/support and artillery behind, cavalry split onto flanks, and battering rams on the forward line.
- Reworked unit target selection to prioritize exposed ranged/siege targets for cavalry and ranged units, while ranged actors maintain firing distance rather than running into melee.
- Added a distinct multi-phase boss controller for giant/dragon encounters, with data-driven abilities and visible phase-transition shockwaves.
- Added ballista, battering ram, and trebuchet as trainable siege units. Siege training is gated by the Workshop; siege attack and durability research now affect their stats.
- Catapult/trebuchet boulders now apply compact area damage with distance falloff; ballista bolts receive an armor-piercing damage modifier.
- Expanded runtime regression checks for formations, cavalry target priority, boss ability data, siege asset availability, Workshop gating, and siege research.
- This is still a single-player campaign/battle implementation. It does not add online multiplayer, persistent alliances, or a full destructible castle-siege simulation. The current stylized art direction and modular buildings still require visual review on a real Android device; automated tests do not prove visual parity with a commercial reference game.

## Siege objectives and archer protection — 2026-12-11

- Added destructible enemy fortifications to battle encounters: gate, two wall sections, and two watchtowers. They use the existing building models and have independent health bars/health pools.
- Siege units now value fortifications as objectives; battering rams strongly prefer the gate, while ordinary infantry deprioritizes structures while defenders remain alive.
- Siege damage is specialized by engine: rams deal heavy gate/wall damage, catapults and trebuchets damage fortifications at range, and ballistae have a separate structure-damage bonus.
- Added bodyguard target selection: infantry evaluates enemies threatening nearby allied archers, mages, and siege crews, and can intercept those threats instead of always chasing the nearest enemy.
- Added runtime regression checks for archer protection and battering-ram gate targeting.
- This is a first playable siege-objective layer, not yet a complete castle-breach simulation: walls do not yet open a navigable breach, towers do not independently fire, and there are no ladders, climbing units, or building repair/upgrade state during battle. Those remain planned follow-up work.

## Active siege defense and traversal — 2026-12-11

- Replaced the oversized castle placeholder at the gate with a dedicated destructible timber-and-iron gate model.
- Enemy watchtowers now acquire the nearest living attacking unit within range and fire tracking arrow projectiles on a cooldown.
- Destroying the gate marks the breach as open. Infantry and siege crews hold at the outer gate face until it falls, then align with the central passage before entering.
- Added two visible assault ladders. Cavalry can approach a ladder, climb over the wall with a raised-body/limb pose, and descend on the inner side while the gate remains intact.
- Units now receive persistent detour waypoints around nearby defensive towers instead of steering directly through their collision space. Intact wall segments are approached from the outer face rather than crossed.
- Added runtime coverage for tower projectile firing, obstacle detours, gate queue/breach routing, and ladder climb completion.
- Remaining navigation limitation: this is a deterministic battle-lane navigation layer, not a general-purpose navmesh/A* solution for arbitrary terrain. Ladders are currently cavalry traversal routes; infantry uses the gate breach. Tower targeting is single-target and does not yet support multiple ammo types or advanced tower abilities.
- Visual quality still requires a real-device gallery/battle review; headless tests can validate model construction and behavior but cannot certify visual fidelity.

## 0.8.0 casual restyle + export remap (this branch)

- Phase 0: `ModelLibrary` / `ArtMaterials` use `ResourceLoader.exists` for imported GLB/JPG so APK remaps do not collapse art to boxes.
- Phase 1: `MeshFactory.merge_sibling_meshes`, torch Omni budget, quality passthrough on the castle, differential kingdom rebuilds, pooled combat spray/slash/flash.
- Phase 2: building slots moved off the castle pad; props use `TerrainFactory.height_at`; pond at y=0.12; village gate gap; MultiMesh trunks; `st.index()`; WindSway default tree; no shared-material writes.
- Phase 3: brighter kingdom daylight, palisade pens, count-badge pills, blob shadows, pickup floaters, resource piles, ghost, chibi fallback, pointing hand, compact «ملك» HUD.
- This is an original stylistic approximation of a bright casual mob-control look. It does **not** equal any commercial reference.

On-device visual/FPS/touch validation is STILL PENDING.

## Character draw-call pass (this branch)

- **Before:** each Malek GLB used one material/primitive per body part (swordsman 29, hero_malik 31, knight 42, rider 35). Fallback humans were ~50 MeshInstance3D nodes. `_loop_clips` was a no-op; HP bars called `MeshFactory.mat` every hit; victory/defend/hurt were overwritten next frame.
- **After:** each Malek GLB is **1 primitive + 1 atlas material** with part colors in `COLOR_0` (mesh draw ≈ 1, plus ring + HP bar + blob shadow ≈ 4). Fallback units merge meshes per bone with vertex colors (≤ ~20 MeshInstance3D). Walk/idle/run/trot/victory loop; one-shot clips lock; HP bar uses a duplicated per-unit material.
- Boss `buff_time = 999` is an intentional enrage duration, not a leak. Wolf/dragon quadrupeds reuse humanoid bone names (`hips,spine,head,arm_l,arm_r,weapon,leg_l,leg_r`) as a stylized rig.
- Battle draw-call budget target remains ≤ ~300 on medium. Counts above are mesh instances, not GPU profiler samples.

On-device visual/FPS/touch validation is STILL PENDING.

## Phase 0 audit + A/B slice (this branch)

Working: save v3, economy tick, scaffold upgrades, tutorial, campaign/battle/siege, Malek GLBs, Kenney kit buildings, Arabic RTL.

Still prototype: fixed `SLOTS` (no free placement/rotation), workers are mostly cosmetic, kit-bash architecture, no in-kingdom army orders.

Phase A/B now in game: wrapping resource bar, beginner building hints, camp→village→town→fort districts that grow the palisade and unlock plots. Old saves with a farm keep the full town. Not a complete city builder and not device-certified.

