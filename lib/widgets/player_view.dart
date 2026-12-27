import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Represents an embedded audio or subtitle track reported by native ExoPlayer.
class PlayerTrack {
  const PlayerTrack({
    required this.groupIndex,
    required this.trackIndex,
    required this.label,
    required this.language,
    required this.selected,
  });

  final int groupIndex;
  final int trackIndex;
  final String label;
  final String language;
  final bool selected;

  factory PlayerTrack.fromMap(Map<dynamic, dynamic> map) {
    return PlayerTrack(
      groupIndex: (map['groupIndex'] as num?)?.toInt() ?? 0,
      trackIndex: (map['trackIndex'] as num?)?.toInt() ?? 0,
      label: (map['label'] ?? 'Track').toString(),
      language: (map['language'] ?? '').toString(),
      selected: map['selected'] == true,
    );
  }
}

class AniPlayerController {
  AniPlayerController(this._channel);
  final MethodChannel _channel;

  Future<void> selectAudioTrack(PlayerTrack track) async {
    await _channel.invokeMethod<void>('selectAudioTrack', {
      'groupIndex': track.groupIndex,
      'trackIndex': track.trackIndex,
    });
  }

  Future<void> selectSubtitleTrack(PlayerTrack? track) async {
    await _channel.invokeMethod<void>('selectSubtitleTrack', {
      'groupIndex': track?.groupIndex ?? -1,
      'trackIndex': track?.trackIndex ?? -1,
    });
  }
}

/// Dual-engine native Android player:
/// - Native Media3 ExoPlayer for direct multi-audio MKV/MP4/HLS/DASH streams
///   with live embedded Audio Track & Subtitle switching.
/// - Hardened ad-blocking WebView iframe shell for embed players (AbyssPlayer).
class AniPlayerView extends StatelessWidget {
  const AniPlayerView({
    super.key,
    required this.streamUrl,
    required this.onFullscreenChanged,
    this.onControllerReady,
    this.onTracksChanged,
  });

  final String streamUrl;
  final ValueChanged<bool> onFullscreenChanged;
  final ValueChanged<AniPlayerController>? onControllerReady;
  final void Function(
    String engine,
    List<PlayerTrack> audioTracks,
    List<PlayerTrack> subtitleTracks,
  )? onTracksChanged;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Text(
            'Video player Android par available hai.',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    return AndroidView(
      key: ValueKey<String>(streamUrl),
      viewType: 'com.anistream.app/player',
      creationParams: <String, dynamic>{
        'url': streamUrl,
      },
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (int id) {
        final channel = MethodChannel('com.anistream.app/player_$id');
        onControllerReady?.call(AniPlayerController(channel));
        channel.setMethodCallHandler((call) async {
          if (call.method == 'fullscreenChanged') {
            final enabled = call.arguments == true;
            onFullscreenChanged(enabled);
          } else if (call.method == 'tracksChanged') {
            final map = call.arguments;
            if (map is Map) {
              final engine = (map['engine'] ?? 'iframe').toString();
              final rawAudio = (map['audioTracks'] as List?) ?? const [];
              final rawSubs = (map['subtitleTracks'] as List?) ?? const [];
              final audio = rawAudio
                  .whereType<Map<dynamic, dynamic>>()
                  .map(PlayerTrack.fromMap)
                  .toList();
              final subs = rawSubs
                  .whereType<Map<dynamic, dynamic>>()
                  .map(PlayerTrack.fromMap)
                  .toList();
              onTracksChanged?.call(engine, audio, subs);
            }
          }
        });
      },
    );
  }
}
