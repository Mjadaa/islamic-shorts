import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import '../content/content_api.dart';
import '../store/local_store.dart';

/// Plain text from IslamHouse's HTML (tags removed, common entities decoded).
String htmlToText(String html) => html
    .replaceAll(RegExp(r'<br\s*/?>|</p>|</div>|</li>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll(RegExp(r'\n\s*\n+'), '\n\n')
    .trim();

const sacredText = TextStyle(fontFamily: AppText.naskh, fontSize: 19, height: 1.9, color: AppColors.paper);
const noteText = TextStyle(fontSize: 15, height: 1.8, color: AppColors.paper);

Future<void> saveItem(BuildContext context, ReelsStore store, String key, String kind, Map<String, dynamic> data) async {
  await store.save(SavedItem(key: key, kind: kind, data: data, at: DateTime.now()));
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('حُفظ في المحفوظات')));
  }
}

class _Reader extends StatelessWidget {
  const _Reader({required this.title, required this.children, this.onSave, this.saveTooltip = 'حفظ'});
  final String title;
  final List<Widget> children;
  final VoidCallback? onSave;
  final String saveTooltip;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          backgroundColor: AppColors.ink,
          actions: [if (onSave != null) IconButton(icon: const Icon(Icons.bookmark_add_outlined), tooltip: saveTooltip, onPressed: onSave)],
        ),
        body: SelectionArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: children)),
      );
}

Widget _section(String title) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(title, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.brass)),
    );

class HadithPage extends StatelessWidget {
  const HadithPage({super.key, required this.hadith, this.store});
  final Hadith hadith;
  final ReelsStore? store;

  @override
  Widget build(BuildContext context) => _Reader(
        title: hadith.title,
        onSave: store == null ? null : () => saveItem(context, store!, hadith.key, 'hadith', hadith.toJson()),
        saveTooltip: 'حفظ الحديث',
        children: [
          Text(hadith.text, style: sacredText),
          const SizedBox(height: 8),
          Text('${hadith.attribution} · ${hadith.grade}', style: const TextStyle(color: AppColors.mist)),
          if (hadith.explanation.isNotEmpty) ...[_section('الشرح'), Text(hadith.explanation, style: noteText)],
          if (hadith.hints.isNotEmpty) ...[
            _section('فوائد الحديث'),
            for (final h in hadith.hints) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('• $h', style: noteText)),
          ],
          TextButton(
            onPressed: () => launchUrl(Uri.parse(hadith.url), mode: LaunchMode.externalApplication),
            child: const Text('المصدر: موسوعة الأحاديث النبوية (HadeethEnc)'),
          ),
        ],
      );
}

class IhItemPage extends StatelessWidget {
  const IhItemPage({super.key, required this.item, this.store});
  final IhItem item;
  final ReelsStore? store;

  @override
  Widget build(BuildContext context) {
    final text = htmlToText(item.html);
    return _Reader(
      title: item.title,
      onSave: store == null ? null : () => saveItem(context, store!, item.key, item.type == 'khotab' ? 'khotba' : item.type, item.toJson()),
      children: [
        Text(item.title, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(item.author, style: const TextStyle(fontFamily: AppText.naskh, color: AppColors.brass, fontSize: 16)),
        if (item.image != null) ...[
          const SizedBox(height: 12),
          CachedNetworkImage(imageUrl: item.image!.url, fit: BoxFit.contain),
        ],
        if (text.isNotEmpty) ...[const SizedBox(height: 12), Text(text, style: noteText)] else if (item.description.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(item.description, style: noteText),
        ],
        const SizedBox(height: 12),
        for (final a in item.attachments.where((a) => a.ext != 'JPG' && a.ext != 'JPEG' && a.ext != 'PNG'))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(a.ext == 'MP3' ? Icons.headphones : Icons.description_outlined, color: AppColors.brass),
            title: Text(a.ext == 'MP3' ? 'استماع (${a.size})' : 'فتح الملف ${a.ext} (${a.size})'),
            onTap: () => launchUrl(Uri.parse(a.url), mode: LaunchMode.externalApplication),
          ),
        TextButton(
          onPressed: () => launchUrl(Uri.parse(item.url), mode: LaunchMode.externalApplication),
          child: const Text('المصدر: دار الإسلام (IslamHouse)'),
        ),
      ],
    );
  }
}

/// A Hisn al-Muslim chapter with tap-to-count repeat counters.
class DhikrPage extends StatefulWidget {
  const DhikrPage({super.key, required this.chapter, this.store});
  final HisnChapter chapter;
  final ReelsStore? store;
  @override
  State<DhikrPage> createState() => _DhikrPageState();
}

class _DhikrPageState extends State<DhikrPage> {
  final _left = <int, int>{};

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.chapter.title), backgroundColor: AppColors.ink),
        body: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: widget.chapter.items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final d = widget.chapter.items[i];
            final left = _left[d.id] ?? d.repeat;
            return Card(
              color: left == 0 ? const Color(0xFF12302F) : AppColors.ink2,
              child: InkWell(
                onTap: left == 0 ? null : () => setState(() => _left[d.id] = left - 1),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.text, style: sacredText),
                    const SizedBox(height: 10),
                    Row(children: [
                      Text(left == 0 ? 'تمّ' : 'المتبقي: $left', style: TextStyle(color: left == 0 ? AppColors.brass : AppColors.mist)),
                      const Spacer(),
                      if (widget.store != null)
                        IconButton(
                          icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                          tooltip: 'حفظ الذكر',
                          onPressed: () => saveItem(context, widget.store!, 'dhikr:${d.id}', 'dhikr', {'id': d.id, 'title': widget.chapter.title, 'text': d.text, 'repeat': d.repeat}),
                        ),
                    ]),
                  ]),
                ),
              ),
            );
          },
        ),
      );
}
