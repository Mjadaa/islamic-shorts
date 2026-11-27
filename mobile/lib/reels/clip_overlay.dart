import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';

/// Text over a clip: title, the scholar's name (the app's signature element, set in
/// Naskh under a brass rule), channel, a link to YouTube and a thin progress line.
class ClipOverlay extends StatelessWidget {
  const ClipOverlay({
    super.key,
    required this.title,
    required this.scholar,
    required this.channel,
    this.youtubeUrl,
    this.progress,
    this.trailing,
  });

  final String title;
  final String scholar;
  final String channel;
  final String? youtubeUrl;
  final Stream<double>? progress;

  /// Extra controls at the end of the meta row (speed button, etc.).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0xB8000000)],
              stops: [0, .55],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 72, 18, 18 + bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, height: 1.55, color: AppColors.paper, shadows: [Shadow(blurRadius: 2)]),
                    ),
                  ),
                Container(width: 38, height: 2, color: AppColors.brass, margin: const EdgeInsets.only(bottom: 8)),
                Text(
                  scholar,
                  style: const TextStyle(fontFamily: AppText.naskh, fontSize: 27, height: 1.35, fontWeight: FontWeight.w700, color: AppColors.paper),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(channel, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: AppColors.mist)),
                    ),
                    if (youtubeUrl != null)
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: AppColors.brass, padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: () => launchUrl(Uri.parse(youtubeUrl!), mode: LaunchMode.externalApplication),
                        child: const Text('فتح على يوتيوب', style: TextStyle(fontSize: 12.5)),
                      ),
                    ?trailing,
                  ],
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 2,
          child: progress == null
              ? const ColoredBox(color: Color(0x1FFFFFFF))
              : StreamBuilder<double>(
                  stream: progress,
                  builder: (_, s) => LinearProgressIndicator(
                    value: s.data ?? 0,
                    minHeight: 2,
                    color: AppColors.brass,
                    backgroundColor: const Color(0x1FFFFFFF),
                  ),
                ),
        ),
      ],
    );
  }
}
