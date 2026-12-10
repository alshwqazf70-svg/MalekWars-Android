# مالك وورز (Malek Wars)

استراتيجية خيالية ثلاثية الأبعاد لأندرويد. Godot 4.3. هوية أصلية. **عربية فقط.**

الإصدار 0.5.0 يوسّع التعليم وفتح الأنظمة (الأبطال بعد أول نصر، العالم بعد قلعة 2 ونصر). الأنظمة العسكرية/الحملة/العالم موجودة في الكود. **لم تُلعب على جهاز في هذا المستودع لهذه النسخة.**

معاينة واجهات خفيفة (ليست اللعبة وليست Godot Web): `index.html` و `preview/index.html`.

المشهد الرئيسي: `scenes/boot.tscn`

اختبارات:

```
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/test_scenes.gd
```

APK من GitHub Actions: `MalekWars-debug-apk` و `MalekWars-release-apk`. الحزمة `com.malekwars.android`.
