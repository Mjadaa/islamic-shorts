import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/report.dart';
import '../feed/models.dart';
import '../store/local_store.dart';
import 'reels_page.dart';

/// Long-press menu for a feed item: not interested, hide channel, share, report, save.
Future<void> showClipActions(BuildContext context, ReelsPageState page, FeedItem item,
    {required ReelsStore store, required FeedIndex index}) async {
  final clip = item is ClipItem ? item.clip : null;
  final channel = clip != null && clip.channel >= 0 ? index.channels[clip.channel] : null;
  final saveKey = '${item is ClipItem ? 'clip' : 'link'}:${item.key}';
  final saved = await store.isSaved(saveKey);
  if (!context.mounted) return;

  Future<void> run(Future<void> Function() action) async {
    Navigator.pop(context);
    await action();
  }

  await showModalBottomSheet<void>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.not_interested),
            title: const Text('لا أريد هذا المقطع'),
            onTap: () => run(() async {
              await store.hideClip(item.key);
              page.source.hideClip(item.key);
              page.removeUpcoming((i) => i.key == item.key);
            }),
          ),
          if (channel != null)
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('إخفاء هذه القناة'),
              subtitle: Text(channel.name),
              onTap: () => run(() async {
                await store.hideChannel(channel.id);
                page.source.hideChannel(channel.id);
                page.removeUpcoming((i) => i is ClipItem && i.clip.channel >= 0 && index.channels[i.clip.channel].id == channel.id);
              }),
            ),
          ListTile(
            leading: Icon(saved ? Icons.bookmark_remove_outlined : Icons.bookmark_add_outlined),
            title: Text(saved ? 'إزالة من المحفوظات' : 'حفظ في المحفوظات'),
            onTap: () => run(() async {
              if (saved) {
                await store.unsave(saveKey);
              } else {
                await store.save(SavedItem(
                  key: saveKey,
                  kind: item is ClipItem ? 'clip' : 'link',
                  data: switch (item) {
                    ClipItem(:final clip) => {'id': clip.id, 'title': clip.title, 'channel': clip.channel, 'seconds': clip.seconds},
                    LinkItem(:final link) => link.toJson(),
                  },
                  at: DateTime.now(),
                ));
              }
            }),
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('مشاركة'),
            onTap: () => run(() async {
              final text = switch (item) {
                ClipItem(:final clip) => '${clip.title}\n${clip.youtubeUrl}'.trim(),
                LinkItem(:final link) => link.url!,
              };
              await SharePlus.instance.share(ShareParams(text: text));
            }),
          ),
          if (clip != null && channel != null)
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('إبلاغ عن المقطع'),
              onTap: () => run(() => launchUrl(reportUri(clip, channel.name), mode: LaunchMode.externalApplication)),
            ),
        ],
      ),
    ),
  );
}
