# طوفان الفيلق — Surge Legion

لعبة أندرويد أصلية: مدفع يطلق جيشاً صغيراً، بوابات تضاعفه، وقلاع تهدمها. 24 مرحلة، عربية وإنجليزية،
دون إعلانات أو مشتريات، وتعمل دون اتصال. مستقلة تماماً عن Malek Wars في جذر المستودع.

## أنظمة اللعب الإضافية
- **التحدي اللانهائي:** موجات متصاعدة وزعماء، مع حفظ أفضل رقم.
- **طوفان!:** عبور البوابات يملأ عدّاداً يمنح إطلاقاً أسرع وجنوداً مسرّعين مؤقتاً.
- **صناديق الجوائز:** دعم، شحن القدرات، ترميم القاعدة، أو طوفان فوري.
- **أعداء جدد:** انتحاريون ينفجرون وسط الحشد، ومستدعون يولّدون العفاريت.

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
من GitHub: سير العمل **Surge Legion (MobArena)** يختبر ويبني ويشغّل على محاكي، ويرفع
`SurgeLegion-APK`.

محلياً: ثبّت قوالب التصدير 4.7.2 وAndroid SDK (build-tools 36.1.0) وJava 17، ثم:

```bash
godot --headless --path MobArena --export-release "Android Release" build/SurgeLegion-release.apk
```

**التوقيع:** دون السرّين `ANDROID_RELEASE_KEYSTORE_BASE64` و`..._PASSWORD`/`ALIAS` يُوقَّع إصدار CI بمفتاح
مؤقت، ولا يصلح للنشر أو للتحديث فوق نسخة سابقة.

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
