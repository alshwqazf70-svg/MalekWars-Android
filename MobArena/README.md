# طوفان الفيلق — Surge Legion

لعبة أندرويد أصلية: مدفع يطلق جيشاً صغيراً، بوابات تضاعفه، وقلاع تهدمها. 100 مرحلة في عشرة عوالم،
عربية وإنجليزية، دون إعلانات أو مشتريات، وتعمل دون اتصال. مستقلة تماماً عن Malek Wars في جذر المستودع.

## أنظمة اللعب الإضافية
- **التحدي اللانهائي:** موجات متصاعدة وزعماء، مع حفظ أفضل رقم.
- **طوفان!:** عبور البوابات يملأ عدّاداً يمنح إطلاقاً أسرع وجنوداً مسرّعين مؤقتاً.
- **صناديق الجوائز:** دعم، شحن القدرات، ترميم القاعدة، أو طوفان فوري.
- **أعداء جدد:** انتحاريون ينفجرون وسط الحشد، ومستدعون يولّدون العفاريت.

- **البطاقات والحزم:** حزم برونزية وفضية وذهبية، تفتح عناصر جديدة وترفع مستواها.
- **قاعدتي والغارات:** اغنم الطوب من خصوم (يولّدهم الجهاز) وابنِ المخازن والأسوار ومصنع السلاح.
- **الدوري:** نجوم ورتب مقابل خصوم آليين محليين.
- **عجلة المضاعفة** بعد الفوز، ومدافع وأبطال وقدرة جديدة، وعمالقة ذهبية.

## التشغيل
افتح المجلد `MobArena/` في **Godot 4.7.2**، أو:

```bash
godot --headless --path MobArena --import
godot --path MobArena
```

التحكم: اضغط مطوّلاً للإطلاق واسحب لتوجيه المدفع. زر البطل وزر القدرة أسفل الشاشة.

## الاختبارات
```bash
godot --headless --path MobArena --script res://tests/run_tests.gd
godot --headless --path MobArena --script res://tests/balance.gd -- --passive
godot --rendering-driver opengl3 --path MobArena --script res://tests/screenshot_tour.gd -- --out=/tmp/shots
```

## بناء APK
من GitHub: سير العمل **Surge Legion (MobArena)** يختبر ويبني ويرفع `SurgeLegion-APK` (ومعه
`SurgeLegion-preview`، صفحة معاينة تُحمَّل من صفحة التشغيل). صفحة المعاينة **ليست** ملفاً في الفرع: كانت
تُلتزم كل تشغيل فتنفخ المستودع ~54 ميجابايت للمرة، فصارت مخرج بناء (artifact) فقط.

محلياً: ثبّت قوالب التصدير 4.7.2 وAndroid SDK (build-tools 36.1.0) وJava 17، ثم:

```bash
godot --headless --path MobArena --export-release "Android Release" build/SurgeLegion-release.apk
```

### توقيع الإصدار
لا يوقّع CI إصداراً بمفتاح مؤقت أبداً: النسخة الموقّعة بمفتاح عابر لا يمكن تحديثها فوق نسخة سابقة على
هاتف اللاعب. إن غابت الأسرار يُبنى **debug APK** فقط ويظهر تحذير في التشغيل؛ وإن أردت أن يفشل البناء
صارماً بلا مفاتيح (وهو المطلوب قبل النشر) ضع متغيّر المستودع `REQUIRE_SIGNED_RELEASE=true` (أو ادفع إلى
`main`).

1. أنشئ المفتاح مرة واحدة واحفظه خارج المستودع:

   ```bash
   keytool -genkeypair -keystore surgelegion-release.jks -alias surgelegion \
     -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Surge Legion, O=Surge Legion"
   base64 -w0 surgelegion-release.jks > surgelegion-release.jks.b64
   ```

2. أضف ثلاثة أسرار في GitHub ← Settings ← Secrets and variables ← Actions:

   | السر | القيمة |
   |---|---|
   | `ANDROID_RELEASE_KEYSTORE_BASE64` | محتوى `surgelegion-release.jks.b64` |
   | `ANDROID_RELEASE_KEY_ALIAS` | `surgelegion` |
   | `ANDROID_RELEASE_KEYSTORE_PASSWORD` | كلمة سر المخزن (نفسها لكلمة سر المفتاح) |

3. تحقّق: شغّل السير فتظهر `::notice::Release signing::Release keystore found` ويُرفع
   `SurgeLegion-release.apk` موقّعاً. احتفظ بالملف `.jks` في مكان آمن: فقدانه يعني عدم القدرة على تحديث
   اللعبة على Play.

## البنية
| المسار | المحتوى |
|---|---|
| `src/gameplay/battle_sim.gd` | كل قواعد المعركة، بلا عُقد، قابلة للاختبار |
| `src/units` | أنواع الوحدات، المسبح، الشبكة المكانية، رسم الحشود بـ MultiMesh |
| `src/gates` `src/levels` `src/effects` | البوابات، تحميل وبناء المراحل، المؤثرات |
| `src/progression` `src/save` | العملات والترقيات والمهام، حفظ آمن |
| `src/ui` `src/audio` `src/android` | الشاشات، الصوت، الاهتزاز وزر الرجوع |
| `tools/` | مولّدا المراحل والأصوات |
| `docs/` | تقرير التحليل وصيغة المراحل |

## حدود الإصدار 1.0
لا PvP ولا دوري ولا أحداث موسمية. الأداء على هاتف حقيقي لم يُقَس بعد.
