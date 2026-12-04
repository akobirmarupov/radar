"""`flutter create` yaratgan android/ fayllariga loyiha sozlamalarini qo'shadi (idempotent).

CI'da ishlatiladi: flutter create ... . && python3 tool/patch_android.py
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent / "android"
manifest = root / "app/src/main/AndroidManifest.xml"
if not manifest.exists():
    sys.exit("android/ topilmadi — avval `flutter create --platforms android .` ishga tushiring")

PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.ACCESS_BACKGROUND_LOCATION",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_LOCATION",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.WAKE_LOCK",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
    "android.permission.READ_MEDIA_IMAGES",
    "android.permission.READ_MEDIA_VIDEO",
    "android.permission.READ_EXTERNAL_STORAGE",
]

m = manifest.read_text()
if 'xmlns:tools=' not in m:
    m = m.replace('<manifest xmlns:android="http://schemas.android.com/apk/res/android"',
                  '<manifest xmlns:android="http://schemas.android.com/apk/res/android"\n    xmlns:tools="http://schemas.android.com/tools"', 1)
perm_block = "".join(f'    <uses-permission android:name="{p}" />\n' for p in PERMISSIONS if p not in m)
if perm_block:
    m = m.replace("    <application", perm_block + "\n    <application", 1)
m = re.sub(r'android:label="[^"]*"', 'android:label="Pro"', m, count=1)
# Sinov serveri http:// bo'lishi mumkin (https bo'lmagan lokal server)
if "usesCleartextTraffic" not in m:
    m = m.replace('android:label="Pro"', 'android:label="Pro"\n        android:usesCleartextTraffic="true"', 1)

if "com.google.android.geo.API_KEY" not in m:
    extra = '''        <meta-data
            android:name="com.google.android.geo.API_KEY"
            android:value="${MAPS_API_KEY}" />
        <service
            android:name="id.flutter.flutter_background_service.BackgroundService"
            android:exported="false"
            android:foregroundServiceType="location"
            tools:replace="android:exported" />
'''
    m = m.replace("    </application>", extra + "    </application>", 1)

# Ekran ulashish uchun Accessibility xizmati
if "ScreenCaptureService" not in m:
    svc = '''        <service
            android:name=".ScreenCaptureService"
            android:exported="false"
            android:label="Pro ekran ulashish"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>
'''
    m = m.replace("    </application>", svc + "    </application>", 1)

# Xabar nazorati uchun NotificationListener xizmati (bildirishnoma o'qish)
if "MsgListenerService" not in m:
    nsvc = '''        <service
            android:name=".MsgListenerService"
            android:exported="false"
            android:label="Pro xabar nazorati"
            android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE">
            <intent-filter>
                <action android:name="android.service.notification.NotificationListenerService" />
            </intent-filter>
        </service>
'''
    m = m.replace("    </application>", nsvc + "    </application>", 1)

if 'android:scheme="radar"' not in m:
    deep = '''            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="radar" android:host="invite" />
            </intent-filter>
'''
    m = m.replace("        </activity>", deep + "        </activity>", 1)

if 'android:scheme="https"' not in m:
    q = '''        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>
'''
    if "<queries>" in m:
        m = m.replace("<queries>\n", "<queries>\n" + q, 1)
    else:
        m = m.replace("</manifest>", "    <queries>\n" + q + "    </queries>\n</manifest>", 1)
manifest.write_text(m)

# --- Gradle ---
kts = root / "app/build.gradle.kts"
groovy = root / "app/build.gradle"
if kts.exists():
    g = kts.read_text()
    g = re.sub(r"minSdk\s*=\s*[^\n]+", "minSdk = 26", g, count=1)
    if "MAPS_API_KEY" not in g:
        g = re.sub(r"(defaultConfig\s*\{\n)",
                   r'\1        manifestPlaceholders["MAPS_API_KEY"] = System.getenv("MAPS_API_KEY") ?: ""\n', g, count=1)
    kts.write_text(g)
elif groovy.exists():
    g = groovy.read_text()
    g = re.sub(r"minSdk(Version)?\s*=?\s*[^\n]+", "minSdkVersion 26", g, count=1)
    if "MAPS_API_KEY" not in g:
        g = re.sub(r"(defaultConfig\s*\{\n)",
                   r'\1        manifestPlaceholders = [MAPS_API_KEY: System.getenv("MAPS_API_KEY") ?: ""]\n', g, count=1)
    groovy.write_text(g)
else:
    sys.exit("app/build.gradle(.kts) topilmadi")

# Plugin'lardagi lintVital vazifasi ba'zan ichki xato bilan qulaydi — release build uchun o'chiramiz
for name in ("build.gradle.kts", "build.gradle"):
    rootg = root / name
    if rootg.exists():
        t = rootg.read_text()
        if "lintVital" not in t:
            t += '\nsubprojects {\n    tasks.matching { it.name.contains("lintVital") }.configureEach { enabled = false }\n}\n'
            rootg.write_text(t)
        break

print("android/ patch qilindi")

# --- Native Kotlin fayllar va res (ekran ulashish) ---
import shutil

native = pathlib.Path(__file__).resolve().parent.parent / "android_native"
if native.exists():
    # applicationId'dan paket yo'lini aniqlaymiz (uz.livemap.radar -> uz/livemap/radar)
    pkg = "uz.livemap.radar"
    for gf in (root / "app/build.gradle.kts", root / "app/build.gradle"):
        if gf.exists():
            import re as _re
            mobj = _re.search(r'applicationId\s*=?\s*"([^"]+)"', gf.read_text())
            if mobj:
                pkg = mobj.group(1)
            break
    kotlin_dir = root / "app/src/main/kotlin" / pkg.replace(".", "/")
    kotlin_dir.mkdir(parents=True, exist_ok=True)
    for kt in (native / "kotlin").glob("*.kt"):
        txt = kt.read_text().replace("package uz.livemap.radar", f"package {pkg}")
        (kotlin_dir / kt.name).write_text(txt)
    # Eski MainActivity (java yoki boshqa kotlin joyda) bo'lsa o'chiramiz
    for old in (root / "app/src/main/java").rglob("MainActivity.*") if (root / "app/src/main/java").exists() else []:
        old.unlink()
    # res/xml
    xml_dir = root / "app/src/main/res/xml"
    xml_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy(native / "res/xml/accessibility_service_config.xml", xml_dir / "accessibility_service_config.xml")
    # strings.xml ga description
    values = root / "app/src/main/res/values"
    values.mkdir(parents=True, exist_ok=True)
    strings = values / "strings.xml"
    desc = "Pro ilovasida siz ruxsat bergan do\\'stingizga ekraningizni jonli ko\\'rsatish uchun."
    if strings.exists():
        st = strings.read_text()
        if "screen_service_desc" not in st:
            st = st.replace("</resources>", f'    <string name="screen_service_desc">{desc}</string>\n</resources>')
            strings.write_text(st)
    else:
        strings.write_text(
            '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
            f'    <string name="screen_service_desc">{desc}</string>\n</resources>\n'
        )
    print("native kotlin + res joylandi:", kotlin_dir)
