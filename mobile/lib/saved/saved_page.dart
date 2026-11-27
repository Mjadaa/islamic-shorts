import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../content/content_api.dart';
import '../library/fatwa_sites.dart';
import '../library/readers.dart';
import '../feed/models.dart';
import '../links/parse_link.dart';
import '../store/local_store.dart';

const savedKindNames = {
  'clip': 'مقاطع',
  'link': 'روابط',
  'hadith': 'أحاديث',
  'poster': 'بوسترات',
  'fatwa': 'فتاوى',
  'articles': 'مقالات',
  'article': 'مقالات',
  'khotba': 'خطب',
  'audios': 'صوتيات',
  'audio': 'صوتيات',
  'dhikr': 'أذكار',
  'tadabbur': 'تدبّر',
  'web': 'فتاوى المواقع',
};

/// Everything the user saved, newest first, filterable by kind. Swipe to remove.
class SavedPage extends StatefulWidget {
  const SavedPage({super.key, required this.store, this.index, this.onOpenClip});
  final SavedStore store;
  final FeedIndex? index;
  final void Function(Clip clip)? onOpenClip;

  @override
  State<SavedPage> createState() => SavedPageState();
}

class SavedPageState extends State<SavedPage> {
  List<SavedItem>? _items;
  String? _kind;

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// Called when the tab becomes visible (items may have been saved elsewhere).
  Future<void> reload() async {
    final items = await widget.store.saved();
    if (mounted) setState(() => _items = items);
  }

  Clip _clipOf(SavedItem i) => Clip(
        id: i.data['id'] as String,
        channel: (i.data['channel'] as num?)?.toInt() ?? -1,
        seconds: (i.data['seconds'] as num?)?.toInt() ?? 0,
        title: i.data['title'] as String? ?? '',
      );

  void _open(SavedItem i) {
    Widget? page;
    switch (i.kind) {
      case 'clip':
        widget.onOpenClip?.call(_clipOf(i));
        return;
      case 'web':
        page = WebPage(url: i.data['url'] as String);
      case 'hadith':
        page = HadithPage(hadith: Hadith.fromJson(i.data));
      case 'poster' || 'fatwa' || 'articles' || 'article' || 'khotba' || 'khotab' || 'audios' || 'audio':
        page = IhItemPage(item: IhItem.fromJson(i.data));
      case 'dhikr' || 'tadabbur':
        page = Scaffold(
          appBar: AppBar(title: Text(i.data['title'] as String? ?? ''), backgroundColor: AppColors.ink),
          body: SelectionArea(
            child: ListView(padding: const EdgeInsets.all(20), children: [
              Text(i.data['text'] as String? ?? '', style: i.kind == 'dhikr' ? sacredText : noteText),
            ]),
          ),
        );
    }
    if (page != null) Navigator.push(context, MaterialPageRoute(builder: (_) => page!));
  }

  String _subtitle(SavedItem i) {
    if (i.kind == 'clip') {
      final c = _clipOf(i);
      final idx = widget.index;
      if (idx != null && c.channel >= 0 && c.channel < idx.channels.length) return idx.scholarOf(c);
      return 'يوتيوب';
    }
    if (i.kind == 'link') return platformNames[i.data['platform']] ?? '';
    if (i.data['author'] is String) return i.data['author'] as String;
    if (i.data['site'] is String) return i.data['site'] as String;
    return savedKindNames[i.kind] ?? '';
  }

  String _title(SavedItem i) =>
      (i.data['title'] as String?)?.trim().isNotEmpty == true ? i.data['title'] as String : (i.data['url'] as String? ?? i.key);

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const SizedBox();
    final kinds = {for (final i in items) i.kind};
    final shown = [for (final i in items) if (_kind == null || i.kind == _kind) i];
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text('المحفوظات', style: Theme.of(context).textTheme.headlineSmall),
          ),
          if (kinds.length > 1)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  ChoiceChip(label: const Text('الكل'), selected: _kind == null, onSelected: (_) => setState(() => _kind = null)),
                  for (final k in kinds)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: ChoiceChip(label: Text(savedKindNames[k] ?? k), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
                    ),
                ],
              ),
            ),
          Expanded(
            child: shown.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Text('لا توجد عناصر محفوظة بعد. انقر مرتين على أي مقطع لحفظه.',
                          textAlign: TextAlign.center, style: TextStyle(color: AppColors.mist, fontSize: 15, height: 1.7)),
                    ),
                  )
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, n) {
                      final i = shown[n];
                      return Dismissible(
                        key: ValueKey(i.key),
                        background: const ColoredBox(color: AppColors.danger),
                        onDismissed: (_) async {
                          await widget.store.unsave(i.key);
                          setState(() => _items!.remove(i));
                        },
                        child: ListTile(
                          title: Text(_title(i), maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(_subtitle(i), style: const TextStyle(fontFamily: AppText.naskh, color: AppColors.brass)),
                          onTap: () => _open(i),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
