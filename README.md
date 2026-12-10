# مالك وورز (Malek Wars)

استراتيجية خيالية ثلاثية الأبعاد لأندرويد. Godot 4.3. هوية أصلية. **عربية فقط.**

الإصدار 0.4.0 يضيف بداية تعليمية (تحميل، مقدمة، اسم مملكة، فتح أنظمة بالتدريج). الأنظمة العسكرية/الحملة/العالم موجودة في الكود ولم تُلعب على جهاز في هذا المستودع.

معاينة واجهات خفيفة (ليست اللعبة وليست Godot Web): `index.html` (البداية) و `preview/index.html`.

المشهد الرئيسي: `scenes/boot.tscn`

اختبارات:

```
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/test_scenes.gd
```

اختبار زمن التشغيل في CI عبر `tests/runtime_harness.tscn`. لا يوجد لعب على جهاز في هذا المستودع لهذه النسخة.

APK من GitHub Actions: `MalekWars-debug-apk` و `MalekWars-release-apk`. الحزمة `com.malekwars.android`.
