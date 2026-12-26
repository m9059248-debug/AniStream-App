import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'models.dart';
import 'screens/anime_details_screen.dart';
import 'screens/fan_dub_screen.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'supabase_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Color(AppConfig.bgDark),
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(AppConfig.surfaceDark),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const AniStreamApp());
}

class AniStreamApp extends StatefulWidget {
  const AniStreamApp({super.key});

  @override
  State<AniStreamApp> createState() => _AniStreamAppState();
}

class _AniStreamAppState extends State<AniStreamApp> {
  final SupabaseService _supabase = SupabaseService();
  bool _isLightMode = false;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final light = await _supabase.loadIsLightMode();
    if (!mounted) return;
    setState(() => _isLightMode = light);
    _applyOverlayStyle(light);
  }

  void _toggleTheme() {
    final next = !_isLightMode;
    setState(() => _isLightMode = next);
    _supabase.saveIsLightMode(next);
    _applyOverlayStyle(next);
  }

  void _applyOverlayStyle(bool light) {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Color(light ? AppConfig.surfaceLight : AppConfig.bgDark),
        statusBarIconBrightness: light ? Brightness.dark : Brightness.light,
        statusBarBrightness: light ? Brightness.light : Brightness.dark,
        systemNavigationBarColor:
            Color(light ? AppConfig.surfaceLight : AppConfig.surfaceDark),
        systemNavigationBarIconBrightness:
            light ? Brightness.dark : Brightness.light,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      themeMode: _isLightMode ? ThemeMode.light : ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'PlusJakartaSans',
        scaffoldBackgroundColor: const Color(AppConfig.bgDark),
        colorScheme: const ColorScheme.dark(
          primary: Color(AppConfig.accent),
          secondary: Color(AppConfig.accent2),
          surface: Color(AppConfig.surfaceDark),
        ),
        useMaterial3: true,
      ),
      theme: ThemeData(
        brightness: Brightness.light,
        fontFamily: 'PlusJakartaSans',
        scaffoldBackgroundColor: const Color(AppConfig.bgLight),
        colorScheme: const ColorScheme.light(
          primary: Color(AppConfig.accent),
          secondary: Color(AppConfig.accent2),
          surface: Color(AppConfig.surfaceLight),
        ),
        useMaterial3: true,
      ),
      home: AniStreamShell(
        supabase: _supabase,
        isLightMode: _isLightMode,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class AniStreamShell extends StatefulWidget {
  const AniStreamShell({
    super.key,
    required this.supabase,
    required this.isLightMode,
    required this.onToggleTheme,
  });

  final SupabaseService supabase;
  final bool isLightMode;
  final VoidCallback onToggleTheme;

  @override
  State<AniStreamShell> createState() => _AniStreamShellState();
}

class _AniStreamShellState extends State<AniStreamShell> {
  int _tabIndex = 0;
  bool _loading = true;
  bool _loadingFanDub = true;
  String? _error;

  List<AnimeItem> _animeList = const [];
  List<FanDubAnime> _fanDubList = const [];
  Map<String, int> _likeCounts = {};
  Set<String> _likedIds = {};
  List<WatchHistoryItem> _watchHistory = const [];
  AuthSession? _session;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.supabase.fetchAnimeList(),
        widget.supabase.fetchLikes(),
        widget.supabase.fetchFanDubList(),
        widget.supabase.loadWatchHistory(),
        widget.supabase.getSession(),
      ]);
      if (!mounted) return;
      final likes = results[1] as LikeSnapshot;
      setState(() {
        _animeList = results[0] as List<AnimeItem>;
        _likeCounts = likes.counts;
        _likedIds = likes.likedIds;
        _fanDubList = results[2] as List<FanDubAnime>;
        _watchHistory = results[3] as List<WatchHistoryItem>;
        _session = results[4] as AuthSession?;
        _loading = false;
        _loadingFanDub = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
        _loadingFanDub = false;
      });
    }
  }

  Future<void> _refreshHistory() async {
    final h = await widget.supabase.loadWatchHistory();
    if (mounted) setState(() => _watchHistory = h);
  }

  Future<void> _refreshAuth() async {
    final s = await widget.supabase.getSession();
    final likes = await widget.supabase.fetchLikes();
    if (!mounted) return;
    setState(() {
      _session = s;
      _likeCounts = likes.counts;
      _likedIds = likes.likedIds;
    });
  }

  Future<bool> _toggleLike(AnimeItem anime) async {
    final wasLiked = _likedIds.contains(anime.animeId);
    final nowLiked = await widget.supabase.toggleLike(anime.animeId, wasLiked);
    if (mounted) {
      setState(() {
        if (nowLiked) {
          _likedIds.add(anime.animeId);
          _likeCounts[anime.animeId] = (_likeCounts[anime.animeId] ?? 0) + 1;
        } else {
          _likedIds.remove(anime.animeId);
          _likeCounts[anime.animeId] =
              ((_likeCounts[anime.animeId] ?? 1) - 1).clamp(0, 999999);
        }
      });
    }
    return nowLiked;
  }

  void _openAnime(AnimeItem anime, {bool isFanDub = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailsScreen(
          anime: anime,
          supabase: widget.supabase,
          isLiked: _likedIds.contains(anime.animeId),
          likeCount: _likeCounts[anime.animeId] ?? 0,
          onToggleLike: () => _toggleLike(anime),
          onHistoryUpdated: _refreshHistory,
          isFanDub: isFanDub,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Color(isDark ? AppConfig.bgDark : AppConfig.bgLight);
    final surface = Color(isDark ? AppConfig.surfaceDark : AppConfig.surfaceLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    final likedAnime =
        _animeList.where((a) => _likedIds.contains(a.animeId)).toList();

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            // Clean, properly padded mobile app bar (NEVER overlaps time/battery!)
            Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: surface,
                border: Border(bottom: BorderSide(color: line)),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.asset(
                      'assets/icon.png',
                      width: 32,
                      height: 32,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 9),
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                      children: [
                        TextSpan(text: 'Ani', style: TextStyle(color: textColor)),
                        const TextSpan(
                          text: 'Stream',
                          style: TextStyle(color: Color(AppConfig.accent)),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Search',
                    icon: Icon(Icons.search_rounded, color: textColor, size: 22),
                    onPressed: () => setState(() => _tabIndex = 2),
                  ),
                  IconButton(
                    tooltip: 'Toggle Theme',
                    icon: Icon(
                      widget.isLightMode
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      color: textColor,
                      size: 20,
                    ),
                    onPressed: widget.onToggleTheme,
                  ),
                ],
              ),
            ),

            // Main tab body
            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: [
                  HomeScreen(
                    animeList: _animeList,
                    likeCounts: _likeCounts,
                    likedIds: _likedIds,
                    watchHistory: _watchHistory,
                    loading: _loading,
                    error: _error,
                    onRefresh: _loadAll,
                    onOpenAnime: (a) => _openAnime(a),
                    onToggleLike: (a) {
                      _toggleLike(a).catchError((Object e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString())),
                          );
                        }
                        return _likedIds.contains(a.animeId);
                      });
                    },
                    onOpenSearch: () => setState(() => _tabIndex = 2),
                  ),
                  FanDubScreen(
                    items: _fanDubList,
                    loading: _loadingFanDub,
                    onRefresh: _loadAll,
                    onOpenFanDub: (fd) =>
                        _openAnime(fd.toAnimeItem(), isFanDub: true),
                  ),
                  SearchScreen(
                    animeList: _animeList,
                    likeCounts: _likeCounts,
                    likedIds: _likedIds,
                    onOpenAnime: (a) => _openAnime(a),
                  ),
                  ProfileScreen(
                    supabase: widget.supabase,
                    session: _session,
                    watchHistory: _watchHistory,
                    likedAnime: likedAnime,
                    isLightMode: widget.isLightMode,
                    onToggleTheme: widget.onToggleTheme,
                    onAuthChanged: _refreshAuth,
                    onOpenAnime: (a) => _openAnime(a),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: surface,
          border: Border(top: BorderSide(color: line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _NavItem(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  active: _tabIndex == 0,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 0),
                ),
                _NavItem(
                  icon: Icons.record_voice_over_rounded,
                  label: 'Fan Dub',
                  active: _tabIndex == 1,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 1),
                ),
                _NavItem(
                  icon: Icons.search_rounded,
                  label: 'Search',
                  active: _tabIndex == 2,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 2),
                ),
                _NavItem(
                  icon: Icons.person_rounded,
                  label: 'Profile',
                  active: _tabIndex == 3,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.muted,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(AppConfig.accent) : muted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
