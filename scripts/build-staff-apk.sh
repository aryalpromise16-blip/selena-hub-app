#!/usr/bin/env bash
# Builds the Selena Staff app (com.selenahub.staff). Uses its own folder,
# Firebase file and signing key, so the player app is not affected.
set -e

mkdir -p staff-app/www
cd staff-app
npm init -y >/dev/null
npm i @capacitor/core@6 @capacitor/cli@6 @capacitor/android@6 @capacitor/push-notifications@6
echo '<!doctype html><html><body>Loading Selena Staff…</body></html>' > www/index.html

cat > capacitor.config.json <<'CFG'
{
  "appId": "com.selenahub.staff",
  "appName": "Selena Staff",
  "webDir": "www",
  "server": {
    "url": "https://selenahub.com/staff",
    "cleartext": false,
    "allowNavigation": [
      "selenahub.com",
      "*.selenahub.com"
    ]
  },
  "android": {
    "appendUserAgent": "SelenaHubApp SelenaStaffApp",
    "useLegacyBridge": true
  }
}
CFG

npx cap add android

# Staff icon (falls back to the main logo)
pip install --break-system-packages pillow || pip install pillow
curl -fsSL "https://selenahub.com/__l5e/assets-v1/158a0a2c-903e-4141-9b09-1e8dc93438b9/selena-staff-512.png" -o staff-logo.png \
  || curl -fsSL "https://selenahub.com/favicon.png" -o staff-logo.png

python3 - <<'PY'
import os
from PIL import Image
img = Image.open("staff-logo.png").convert("RGBA")
res = "android/app/src/main/res"
for folder, (std, fgs) in {"mipmap-mdpi": (48, 108), "mipmap-hdpi": (72, 162), "mipmap-xhdpi": (96, 216),
                           "mipmap-xxhdpi": (144, 324), "mipmap-xxxhdpi": (192, 432)}.items():
    d = os.path.join(res, folder); os.makedirs(d, exist_ok=True)
    icon = img.resize((std, std), Image.Resampling.LANCZOS)
    icon.save(os.path.join(d, "ic_launcher.png")); icon.save(os.path.join(d, "ic_launcher_round.png"))
    fg = Image.new("RGBA", (fgs, fgs), (0, 0, 0, 0)); c = int(fgs * 0.72)
    s = img.resize((c, c), Image.Resampling.LANCZOS); o = (fgs - c) // 2
    fg.paste(s, (o, o), s); fg.save(os.path.join(d, "ic_launcher_foreground.png"))
print("Generated staff icons")
PY

cat > android/app/src/main/res/values/ic_launcher_background.xml <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#23032b</color>
</resources>
XML

# Staff signing key comes from GitHub secrets (never stored in the repo)
if [ -n "$STAFF_KEYSTORE_B64" ]; then
  echo "$STAFF_KEYSTORE_B64" | base64 -d > staff-release.p12
fi

python3 - <<'PY'
import os
m = "android/app/src/main/AndroidManifest.xml"
t = open(m, encoding="utf-8").read()
perms = """
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <uses-permission android:name="android.permission.WAKE_LOCK" />
"""
if "POST_NOTIFICATIONS" not in t:
    t = t.replace("<application", perms + "\n    <application", 1); open(m, "w", encoding="utf-8").write(t)

g = "android/app/build.gradle"
s = open(g, encoding="utf-8").read()
vc = os.environ.get("STAFF_VERSION_CODE", "1")
s = s.replace("versionCode 1", f"versionCode {vc}").replace('versionName "1.0"', f'versionName "1.{vc}"')
if os.path.exists("staff-release.p12") and "signingConfigs {" not in s:
    signing = """signingConfigs {
        release {
            storeFile file("../../staff-release.p12")
            storePassword System.getenv("STAFF_KEYSTORE_PASSWORD")
            keyAlias "staff"
            keyPassword System.getenv("STAFF_KEYSTORE_PASSWORD")
            storeType "PKCS12"
        }
    }
    """
    s = s.replace("buildTypes {", signing + "buildTypes {", 1)
    s = s.replace("buildTypes {\n        release {", "buildTypes {\n        release {\n            signingConfig signingConfigs.release", 1)
open(g, "w", encoding="utf-8").write(s)
print("Configured staff version", vc)
PY

cp ../staff/google-services.json android/app/google-services.json
npx cap sync android

cd android
chmod +x gradlew
if [ -f ../staff-release.p12 ]; then
  ./gradlew assembleRelease --no-daemon
  cp app/build/outputs/apk/release/app-release.apk ../selena-staff.apk
else
  ./gradlew assembleDebug --no-daemon
  cp app/build/outputs/apk/debug/app-debug.apk ../selena-staff.apk
fi
rm -f ../staff-release.p12
echo "Staff APK build complete: staff-app/selena-staff.apk"
