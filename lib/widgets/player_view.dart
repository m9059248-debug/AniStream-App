import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Embeds the hardened ad-blocking native Android player PlatformView.
/// Blocks popup windows, external ad redirects, and 30+ ad networks.
class AniPlayerView extends StatelessWidget {
  const AniPlayerView({
    super.key,
    required this.streamUrl,
    required this.onFullscreenChanged,
  });

  final String streamUrl;
  final ValueChanged<bool> onFullscreenChanged;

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
        MethodChannel('com.anistream.app/player_$id')
            .setMethodCallHandler((call) async {
          if (call.method == 'fullscreenChanged') {
            final enabled = call.arguments == true;
            onFullscreenChanged(enabled);
          }
        });
      },
    );
  }
}
