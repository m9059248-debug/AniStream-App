# AniStream (Native Android App)

**Real Native Flutter Android Anime Streaming App** — वेबसाइट खोलने वाला WebView रैपर **नहीं**, बल्कि सीधे **`AniStream-hindi` के live Supabase डेटा** से चलने वाला **ad-free** मोबाइल ऐप!

## Features (`v2.0.0`)
- **Zero Website Ads**: कोई `abscloud.org` / `asiafilm.org` / पॉपअप ऐड नहीं। सीधे Supabase API (`anime`, `episodes`, `episode_links`, `language_episodes`, `fan_dub_anime`, `fan_dub_episodes`, `anime_likes`, `anime_comments`, `watch_history`) से डेटा।
- **Proper Mobile Screen & `SafeArea`**: ऊपर फ़ोन के टाइम, बैटरी, चार्जिंग आइकन या नॉच के साथ **कोई ओवरलैप नहीं**; नीचे gesture/navigation bar के लिए भी साफ़ स्पेसिंग।
- **Modern Native UI (`Plus Jakarta Sans`, `#040508` + `#FF003C`)**:
  - **Home**: Auto-swiping Hero Carousel, Continue Watching, Trending Now, Genre filter chips, 3-column Poster Grid, Pull-to-refresh।
  - **Fan Dub**: Hindi Fan Dub एनिमे सेक्शन व एपिसोड्स।
  - **Search**: लाइव इंस्टेंट सर्च (title, genre, language)।
  - **Anime Details**: Backdrop + Poster, Like बटन (Supabase synced), Season tabs, Episode list, और Comments (Admin reply सहित + नया comment पोस्ट करें)।
  - **Ad-Blocked Video Player**: नेटिव Android `PlatformView` (`AniPlayerView.kt`) — 35+ ad डोमेन और सारे पॉपअप रीडायरेक्ट ब्लॉक, फुलस्क्रीन लैंडस्केप रोटेशन + `KEEP_SCREEN_ON`, Prev/Next episode, Server/Language स्विचर, और DownloadManager।
  - **Profile**: Supabase Email/Password Login & Signup, Liked Anime, Watch History, Dark/Light mode स्विच।

## Build APK Locally
```bash
flutter pub get
flutter test
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk`
