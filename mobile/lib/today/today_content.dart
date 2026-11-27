import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import '../content/content_api.dart';
import '../library/readers.dart';
import '../prayer/models.dart';
import '../store/local_store.dart';
import 'today_picker.dart';

/// The content half of the Today page: azkar of the time, hadith of the day with its
/// lessons, a Quran reflection, a poster and a fatwa — each never seen before.
class TodayContent extends StatefulWidget {
  const TodayContent({
    super.key,
    required this.content,
    required this.prefs,
    required this.store,
    this.prayerDay,
    this.clock = DateTime.now,
    this.imageBuilder,
    this.onOpenReels,
  });

  final ContentApi content;
  final SharedPreferences prefs;
  final ReelsStore store;
  final PrayerDay? prayerDay;
  final DateTime Function() clock;
  final Widget Function(String url)? imageBuilder;
  final VoidCallback? onOpenReels;

  @override
  State<TodayContent> createState() => _TodayContentState();
}

class _TodayContentState extends State<TodayContent> {
  TodaySelection? _sel;
  bool _failed = false;
  bool _hintsOpen = false;
  Map<int, String> _surahNames = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final seen = await widget.store.seenIds();
      final sel = await TodayPicker(widget.prefs, seen, clock: widget.clock, onSeen: widget.store.markSeen).pick(widget.content);
      if (mounted) setState(() => _sel = sel);
      if (sel.tadabbur != null) {
        final q = await widget.content.quran();
        if (mounted) setState(() => _surahNames = {for (final s in q) s.number: s.name});
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _openHisn(AzkarTime t) async {
    try {
      final chapters = await widget.content.hisn();
      final ch = chapters.firstWhere((c) => c.title.contains('الصباح') || c.title.contains('المساء'), orElse: () => chapters.first);
      if (mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => DhikrPage(chapter: ch, store: widget.store)));
    } on ContentUnavailable {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر تحميل الأذكار. تحقق من الاتصال.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final azkar = azkarFor(widget.clock(), widget.prayerDay);
    final sel = _sel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (azkar != null)
          _Card(
            title: azkar == AzkarTime.morning ? 'أذكار الصباح' : 'أذكار المساء',
            onTap: () => _openHisn(azkar),
            child: const Text('من حصن المسلم، مع عدّاد للتكرار', style: TextStyle(color: AppColors.mist)),
          ),
        if (_failed)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('تعذّر تحميل محتوى اليوم. تحقق من الاتصال بالإنترنت.', style: TextStyle(color: AppColors.mist)),
          )
        else if (sel == null)
          const SizedBox(height: 120)
        else ...[
          if (sel.hadith case final h?)
            _Card(
              title: 'حديث اليوم',
              trailing: IconButton(
                icon: const Icon(Icons.bookmark_add_outlined),
                tooltip: 'حفظ الحديث',
                onPressed: () => saveItem(context, widget.store, h.key, 'hadith', h.toJson()),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HadithPage(hadith: h, store: widget.store))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.text, style: sacredText, maxLines: 8, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Text('${h.attribution} · ${h.grade}', style: const TextStyle(color: AppColors.mist, fontSize: 13)),
                if (h.hints.isNotEmpty) ...[
                  TextButton.icon(
                    onPressed: () => setState(() => _hintsOpen = !_hintsOpen),
                    icon: Icon(_hintsOpen ? Icons.expand_less : Icons.expand_more),
                    label: const Text('فوائد الحديث'),
                  ),
                  if (_hintsOpen)
                    for (final x in h.hints) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $x', style: noteText)),
                ],
              ]),
            )
          else
            const _Card(title: 'حديث اليوم', child: Text('قرأت كل الأحاديث المتاحة. تُضاف أحاديث جديدة تباعًا.', style: TextStyle(color: AppColors.mist))),
          if (sel.tadabbur case final t?)
            _Card(
              title: 'وقفة تدبّر',
              trailing: IconButton(
                icon: const Icon(Icons.bookmark_add_outlined),
                tooltip: 'حفظ الوقفة',
                onPressed: () => saveItem(context, widget.store, t.key, 'tadabbur', {'title': '${_surahNames[t.surah] ?? 'سورة ${t.surah}'} · الآية ${t.ayah}', 'text': t.text}),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_surahNames[t.surah] ?? 'سورة ${t.surah}'} · الآية ${t.ayah}', style: const TextStyle(color: AppColors.brass, fontFamily: AppText.naskh)),
                const SizedBox(height: 6),
                Text(t.text, style: noteText, maxLines: 12, overflow: TextOverflow.ellipsis),
              ]),
            ),
          if (sel.poster case final p? when p.image != null)
            _Card(
              title: 'بوستر اليوم',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IhItemPage(item: p, store: widget.store))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: widget.imageBuilder?.call(p.image!.url) ?? CachedNetworkImage(imageUrl: p.image!.url, fit: BoxFit.contain),
                ),
                const SizedBox(height: 6),
                Text(p.title),
                Text(p.author, style: const TextStyle(color: AppColors.mist, fontSize: 13)),
              ]),
            ),
          if (sel.fatwa case final f?)
            _Card(
              title: 'فتوى',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IhItemPage(item: f, store: widget.store))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.title, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(f.html.isNotEmpty ? htmlToText(f.html) : f.description, style: noteText, maxLines: 6, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(f.author, style: const TextStyle(color: AppColors.brass, fontFamily: AppText.naskh)),
              ]),
            ),
        ],
        if (widget.onOpenReels != null)
          _Card(
            title: 'مقاطع لك',
            onTap: widget.onOpenReels,
            child: const Text('مقاطع قصيرة من المشايخ والقرّاء', style: TextStyle(color: AppColors.mist)),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.onTap, this.trailing});
  final String title;
  final Widget child;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
        color: AppColors.ink2,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 24, height: 2, color: AppColors.brass, margin: const EdgeInsetsDirectional.only(end: 8)),
                Expanded(child: Text(title, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18, fontWeight: FontWeight.w700))),
                ?trailing,
              ]),
              const SizedBox(height: 8),
              Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: child),
            ]),
          ),
        ),
      );
}
