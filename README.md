# مالك وورز (Malek Wars)

استراتيجية خيالية ثلاثية الأبعاد لأندرويد. Godot 4.3 Compatibility. هوية أصلية. **عربية فقط.**

الإصدار 0.8.0 يضيف مظهر مخيّم كرتوني مشرق (أسوار خشبية دائرية، شارات العدد، ظلال قرصية، عوامات +N) مع إصلاح تصدير الأصول عبر `ResourceLoader.exists`. الأنظمة العسكرية/الحملة/العالم موجودة في الكود. **لم تُلعب على جهاز في هذا المستودع لهذه النسخة.** هذا تقريب أسلوبي أصلي وليس نسخة من أي لعبة متجر.

معاينة واجهات خفيفة (ليست اللعبة وليست Godot Web): `index.html` و `preview/index.html`.

المشهد الرئيسي: `scenes/boot.tscn`

اختبارات:

```
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/test_scenes.gd
```

APK تُبنى في GitHub Actions: `MalekWars-debug-apk` و `MalekWars-release-apk` و النسخة الشاملة. الحزمة `com.malekwars.android`. `show_fps` افتراضياً مخفي.
