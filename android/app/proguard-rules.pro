# Keep AniStream native entry points and JobService safe under R8
-keep class com.anistream.app.MainActivity { *; }
-keep class com.anistream.app.NotificationCheckJobService { *; }
-keep class com.anistream.app.AniNotificationHelper { *; }
-keep class com.anistream.app.AniPlayerViewFactory { *; }
-keep class com.anistream.app.AniPlayerView { *; }
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
