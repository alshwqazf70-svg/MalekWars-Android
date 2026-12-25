#!/usr/bin/env python3
"""Builds one self-contained HTML page from engine renders of the game.

    python3 tools/make_preview.py <folder with png + mp4> <out.html> [version]
"""
import base64
import io
import pathlib
import sys

from PIL import Image

SCREENS = [
    ("menu", "القائمة الرئيسية"), ("dragon", "التنين الأسطوري"), ("level25_t09", "عالم البركان"),
    ("level31_t10", "عالم البلور"), ("level01_t03", "حصار السلالم"), ("level01_t10", "حصار السلالم"), ("level01_t30", "هجوم العملاق"),
    ("level04_t12", "المرحلة 4: العدّاؤون"), ("level07_t12", "المرحلة 7: الأسوار الثلاثة"),
    ("level10_t12", "المرحلة 10: سيّد الحمم"), ("level13_t12", "المرحلة 13: المتاهة — ممران ناجحان"),
    ("level16_t14", "المرحلة 16: ملك التنانين"), ("level22_t12", "المرحلة 22"), ("level28_t10", "المرحلة 28: طاغية الجليد"),
    ("level05_t08", "المرحلة 5: الملتقى — ثلاثة طرق"), ("level06_t07", "المرحلة 6: الجسران فوق الهاوية"),
    ("level09_t11", "المرحلة 9: الصمود"), ("level11_t06", "المرحلة 11: خط التحصينات"), ("level14_t09", "المرحلة 14: الساحة المفتوحة"),
    ("level15_t08", "المرحلة 15: الطريق المنهار"), ("level17_t09", "المرحلة 17: المطاردة"), ("level18_t09", "المرحلة 18: ثلاث مسارات"),
    ("level19_t18", "المرحلة 19: الكمين"), ("level20_t09", "المرحلة 20: حقل الأعمدة"), ("level21_t09", "المرحلة 21: الطاحونتان"),
    ("level36_t08", "المرحلة 36: الزعيم المدرّع"), ("level08_t06", "المرحلة 8"), ("level08_t16", "الزعيم"),
    ("level12_t08", "تحدي الوقت"), ("level23_t12", "المرحلة 23"),
    ("level24_t08", "التنين العدو"), ("level24_t16", "معركة التنين العدو"),
    ("level00_t20", "اللانهائي"), ("level-1_t12", "الغارة"), ("victory", "الفوز"), ("levels", "المراحل"),
    ("base", "قاعدتي"), ("armory", "الترسانة"), ("missions", "المهام"), ("pause", "الإيقاف"),
    ("settings", "الإعدادات"), ("menu_en", "English"),
]
VIDEOS = [("level1", "المرحلة 1"), ("level5", "الملتقى"), ("level6", "الجسران"), ("level13", "المتاهة"),
          ("level11", "خط التحصينات"), ("level7", "الأسوار الثلاثة"), ("level17", "المطاردة"),
          ("level16", "ملك التنانين"), ("level25", "التنين في عالم البركان"), ("level36", "عرش الأساطير"),
          ("level24", "مواجهة التنين العدو")]

PAGE = """<!doctype html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>معاينة طوفان الفيلق</title>
<style>
body{margin:0;background:#0f1226;color:#eef;font-family:system-ui,sans-serif;text-align:center;padding:16px}
h2{margin:28px 0 12px;color:#ffc53d}
p{color:#aab;margin:6px auto;max-width:640px}
.row{display:flex;flex-wrap:wrap;gap:18px;justify-content:center}
figure{margin:0;width:min(300px,92vw)}
img,video{width:100%;display:block;border-radius:28px;border:8px solid #05060d;box-sizing:border-box;background:#000}
img{cursor:zoom-in}
figcaption{margin-top:6px}
dialog{border:0;background:transparent;padding:0;max-height:96vh}
dialog img{width:auto;max-width:96vw;max-height:94vh;cursor:zoom-out}
dialog::backdrop{background:#000d}
</style></head><body>
<h1>طوفان الفيلق — معاينة</h1>
<p>كل صورة وفيديو هنا من محرك اللعبة نفسه بنفس مُصيّر أندرويد (GL Compatibility) وبمقاس هاتف طويل.
ليست رسوماً دعائية. الصوت غير مسجّل، وسلاسة الحركة وسرعتها على هاتفك قد تختلف. النسخة: VERSION</p>
<h2>فيديو من داخل المعارك</h2><div class="row">VIDEOS</div>
<h2>الشاشات (اضغط للتكبير)</h2><div class="row">SHOTS</div>
<dialog id="z" onclick="this.close()"><img alt=""></dialog>
<script>
const z=document.getElementById('z');
document.querySelectorAll('figure img').forEach(i=>i.onclick=()=>{z.firstElementChild.src=i.src;z.showModal()});
</script>
</body></html>
"""


def data(mime: str, raw: bytes) -> str:
    return "data:%s;base64,%s" % (mime, base64.b64encode(raw).decode())


def main() -> None:
    src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    videos, shots = [], []
    for name, title in VIDEOS:
        path = src / (name + ".mp4")
        if path.exists():
            videos.append('<figure><video src="%s" autoplay loop muted playsinline controls></video>'
                          '<figcaption>%s</figcaption></figure>' % (data("video/mp4", path.read_bytes()), title))
    for name, title in SCREENS:
        path = src / (name + ".png")
        if path.exists():
            buf = io.BytesIO()
            Image.open(path).convert("RGB").save(buf, "JPEG", quality=84, optimize=True)
            shots.append('<figure><img src="%s" alt="%s" loading="lazy"><figcaption>%s</figcaption></figure>'
                         % (data("image/jpeg", buf.getvalue()), title, title))
    if not shots:
        sys.exit("no screenshots in %s" % src)
    version = sys.argv[3] if len(sys.argv) > 3 else "local"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(PAGE.replace("VERSION", version).replace("VIDEOS", "".join(videos))
                   .replace("SHOTS", "".join(shots)), encoding="utf-8")
    print(out, len(shots), "shots,", len(videos), "videos,", out.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
