"""iOS Info.plist: joylashuv ruxsatlari matnlari va Background Modes (TZ 10)."""
import pathlib

plist = pathlib.Path(__file__).resolve().parent.parent / "ios/Runner/Info.plist"
if not plist.exists():
    raise SystemExit(0)
p = plist.read_text()
entries = {
    "NSLocationWhenInUseUsageDescription": "Do'stlaringiz sizni xaritada ko'rishi uchun joylashuvingiz kerak.",
    "NSLocationAlwaysAndWhenInUseUsageDescription": "Ilova yopiq bo'lsa ham siz tanlagan do'stlarga joylashuvingizni ulashish uchun.",
    "NSLocationAlwaysUsageDescription": "Ilova yopiq bo'lsa ham siz tanlagan do'stlarga joylashuvingizni ulashish uchun.",
}
add = ""
for k, v in entries.items():
    if k not in p:
        add += f"\t<key>{k}</key>\n\t<string>{v}</string>\n"
if "UIBackgroundModes" not in p:
    add += "\t<key>UIBackgroundModes</key>\n\t<array>\n\t\t<string>location</string>\n\t\t<string>fetch</string>\n\t\t<string>remote-notification</string>\n\t</array>\n"
if add:
    idx = p.rfind("</dict>")
    p = p[:idx] + add + p[idx:]
    plist.write_text(p)
print("ios/ patch qilindi")
