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
]

m = manifest.read_text()
if 'xmlns:tools=' not in m:
    m = m.replace('<manifest xmlns:android="http://schemas.android.com/apk/res/android"',
                  '<manifest xmlns:android="http://schemas.android.com/apk/res/android"\n    xmlns:tools="http://schemas.android.com/tools"', 1)
perm_block = "".join(f'    <uses-permission android:name="{p}" />\n' for p in PERMISSIONS if p not in m)
if perm_block:
    m = m.replace("    <application", perm_block + "\n    <application", 1)
m = re.sub(r'android:label="[^"]*"', 'android:label="Radar"', m, count=1)
# Sinov serveri http:// bo'lishi mumkin (https bo'lmagan lokal server)
if "usesCleartextTraffic" not in m:
    m = m.replace('android:label="Radar"', 'android:label="Radar"\n        android:usesCleartextTraffic="true"', 1)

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
