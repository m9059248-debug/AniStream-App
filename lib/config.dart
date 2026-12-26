/// AniStream Hindi live Supabase backend & exact theme colors.
class AppConfig {
  static const String appName = 'AniStream';
  static const String appVersion = '2.6.0';
  static const String githubRepo = 'm9059248-debug/AniStream-App';
  static const String supabaseUrl = 'https://gmacsiymybvfcxydvkla.supabase.co';
  static const String supabaseKey =
      'sb_publishable_Li6BRvLN87cvF8zghHQCxw_STmBDeGF';
  static const String siteBaseUrl = 'https://anistreamhindi.in';
  static const String authRedirectUri = 'com.anistream.app://login-callback';
  static const String webProfileRedirect = 'https://anistreamhindi.in/profile.html';

  // Exact dark theme palette from AniStream-hindi index.html
  static const int bgDark = 0xFF040508;
  static const int surfaceDark = 0xFF0A0C14;
  static const int surface2Dark = 0xFF101322;
  static const int cardDark = 0xFF0D0F1A;
  static const int textDark = 0xFFFFFFFF;
  static const int mutedDark = 0xFF8E94A9;
  static const int lineDark = 0x18FFFFFF;

  // Clean light theme palette
  static const int bgLight = 0xFFF4F5F9;
  static const int surfaceLight = 0xFFFFFFFF;
  static const int cardLight = 0xFFFFFFFF;
  static const int textLight = 0xFF0E1018;
  static const int mutedLight = 0xFF5D647A;
  static const int lineLight = 0x18000000;

  // Brand crimson accents
  static const int accent = 0xFFFF003C;
  static const int accent2 = 0xFFFF2A5F;
}
