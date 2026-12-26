# AniStream (Android App)

[AniStream Hindi](https://anistreamhindi.in/) वेबसाइट के **100% समान UI और सभी फीचर्स** वाला नेटिव Android **Anime Streaming** ऐप।

## Features
- **Same Website UI & Theme**: `#040508` डार्क थीम, `#ff003c` क्रिमसन एक्सेंट, हीरो स्लाइडर, सर्च, जॉनर फ़िल्टर्स, डार्क/लाइट मोड (`theme.js`), Watchlist, Comments, Fan Dub, Login, और Profile।
- **Custom AniStream Logo & Splash**: आपका अपलोड किया हुआ **AniStream** लोगो launcher icon (`mdpi`–`xxxhdpi`), splash screen और offline स्क्रीन पर।
- **Pro Fullscreen Landscape Video Player**: `watch.html` / `fan-dub-watch.html` के वीडियो प्लेयर्स (`iframe`, `abyssplayer`, YouTube आदि) को फुलस्क्रीन करते ही ऑटो-लैंडस्केप रोटेशन, immersive mode और `KEEP_SCREEN_ON`।
- **Native Downloads & File Picker**: एपिसोड डाउनलोड के लिए Android `DownloadManager` और अवतार/फ़ाइल अपलोड के लिए नेटिव फ़ाइल पिकर।
- **Persistent Login & Deep Links**: कुकीज़/localStorage सेव रहता है और `https://anistreamhindi.in/...` लिंक सीधे ऐप में खुलते हैं।
- **Free Offline Screen**: इंटरनेट बंद होने पर कस्टम Retry स्क्रीन (कोई डिफ़ॉल्ट ब्राउज़र एरर नहीं)।
- **100% Free Hosting & Releases**:
  - वेबसाइट पहले से **GitHub Pages** पर फ़्री लाइव है: https://anistreamhindi.in/
  - **Firebase Hosting (Free Spark Plan)** कॉन्फ़िग (`firebase.json`, `.firebaserc` → `anistream-ffab6`, `public/`) तैयार है।
  - हर `v*` टैग पुश पर GitHub Actions मुफ़्त में APK बिल्ड करके Release पर पब्लिश करता है।

## Build APK Locally
```bash
gradle assembleRelease
```
Output: `app/build/outputs/apk/release/app-release.apk`

## Deploy to Firebase Hosting (Free Spark Plan)
```bash
npx -y firebase-tools@latest login
npx -y firebase-tools@latest deploy --only hosting --project anistream-ffab6
```
