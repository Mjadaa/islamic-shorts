import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import '../content/content_api.dart';
import '../store/local_store.dart';
import 'fatwa_sites.dart';
import 'readers.dart';

const ihSections = [
  ('fatwa', 'الفتاوى', Icons.question_answer_outlined),
  ('articles', 'المقالات', Icons.article_outlined),
  ('khotab', 'الخطب', Icons.campaign_outlined),
  ('audios', 'المحاضرات الصوتية', Icons.headphones_outlined),
  ('poster', 'البوسترات', Icons.image_outlined),
];

/// Library tab: hadith by category, Hisn al-Muslim, Quran with tafsir, IslamHouse sections, sources.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.content, required this.store});
  final ContentApi content;
  final ReelsStore store;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  Manifest? _m;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final m = await widget.content.manifest();
      if (mounted) setState(() => _m = m);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _go(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final m = _m;
    return SafeArea(
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text('المكتبة', style: Theme.of(context).textTheme.headlineSmall),
          ),
          if (_failed)
            ListTile(
              title: const Text('تعذّر تحميل المكتبة. تحقق من الاتصال بالإنترنت.'),
              trailing: TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
            )
          else if (m != null) ...[
            _tile('الأحاديث', '${m.hadithShards.fold(0, (a, s) => a + s.count)} حديث مع الشرح والفوائد', Icons.menu_book_outlined,
                () => _go(_HadithCategories(content: widget.content, store: widget.store, categories: m.hadithCategories))),
            _tile('حصن المسلم', 'أذكار اليوم والليلة', Icons.shield_moon_outlined, () => _go(_HisnChapters(content: widget.content, store: widget.store))),
            _tile('القرآن الكريم', 'مع التفسير ووقفات التدبّر', Icons.auto_stories_outlined, () => _go(_SurahList(content: widget.content, store: widget.store))),
            _tile('فتاوى المواقع', 'إسلام ويب والإسلام سؤال وجواب، مع البحث', Icons.travel_explore, () => _go(FatwaSitesPage(store: widget.store))),
            for (final (type, title, icon) in ihSections)
              _tile(title, '${m.islamhouse[type]?.count ?? 0} مادة', icon,
                  () => _go(_IhList(content: widget.content, store: widget.store, title: title, type: type, shards: m.islamhouse[type]?.shards ?? const []))),
            _tile('عن التطبيق والمصادر', 'مصادر المحتوى وتراخيصه', Icons.info_outline, () => _go(_About(sources: m.sources))),
          ],
        ],
      ),
    );
  }

  Widget _tile(String title, String subtitle, IconData icon, VoidCallback onTap) => ListTile(
        leading: Icon(icon, color: AppColors.brass),
        title: Text(title, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18)),
        subtitle: Text(subtitle, style: const TextStyle(color: AppColors.mist)),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      );
}

/// Loads a future once and shows loading / error / content.
class _Loader<T> extends StatelessWidget {
  const _Loader({required this.title, required this.future, required this.builder});
  final String title;
  final Future<T> future;
  final Widget Function(BuildContext, T) builder;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), backgroundColor: AppColors.ink),
        body: FutureBuilder<T>(
          future: future,
          builder: (context, s) {
            if (s.hasError) return const Center(child: Text('تعذّر التحميل. تحقق من الاتصال بالإنترنت.'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            return builder(context, s.data as T);
          },
        ),
      );
}

class _HadithCategories extends StatelessWidget {
  const _HadithCategories({required this.content, required this.store, required this.categories});
  final ContentApi content;
  final ReelsStore store;
  final List<HadithCategory> categories;

  @override
  Widget build(BuildContext context) {
    final roots = categories.where((c) => c.parent == null).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('الأحاديث'), backgroundColor: AppColors.ink),
      body: ListView(children: [
        for (final c in roots)
          ListTile(
            title: Text(c.title),
            subtitle: Text('${c.count} حديث', style: const TextStyle(color: AppColors.mist)),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _HadithList(content: content, store: store, category: c))),
          ),
      ]),
    );
  }
}

class _HadithList extends StatelessWidget {
  const _HadithList({required this.content, required this.store, required this.category});
  final ContentApi content;
  final ReelsStore store;
  final HadithCategory category;

  Future<List<Hadith>> _load() async {
    final m = await content.manifest();
    final all = <int, Hadith>{};
    for (final s in m.hadithShards) {
      for (final h in await content.hadiths(s.file)) {
        if (h.categories.contains(category.id)) all[h.id] = h;
      }
    }
    return all.values.toList();
  }

  @override
  Widget build(BuildContext context) => _Loader<List<Hadith>>(
        title: category.title,
        future: _load(),
        builder: (context, list) => list.isEmpty
            ? const Center(child: Text('لا توجد أحاديث في هذا التصنيف بعد.'))
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) => ListTile(
                  title: Text(list[i].title),
                  subtitle: Text(list[i].grade, style: const TextStyle(color: AppColors.mist)),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HadithPage(hadith: list[i], store: store))),
                ),
              ),
      );
}

class _HisnChapters extends StatelessWidget {
  const _HisnChapters({required this.content, required this.store});
  final ContentApi content;
  final ReelsStore store;

  @override
  Widget build(BuildContext context) => _Loader<List<HisnChapter>>(
        title: 'حصن المسلم',
        future: content.hisn(),
        builder: (context, chapters) => ListView.separated(
          itemCount: chapters.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, i) => ListTile(
            title: Text(chapters[i].title),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DhikrPage(chapter: chapters[i], store: store))),
          ),
        ),
      );
}

class _SurahList extends StatelessWidget {
  const _SurahList({required this.content, required this.store});
  final ContentApi content;
  final ReelsStore store;

  @override
  Widget build(BuildContext context) => _Loader<List<Surah>>(
        title: 'القرآن الكريم',
        future: content.quran(),
        builder: (context, surahs) => ListView.separated(
          itemCount: surahs.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, i) => ListTile(
            leading: Text('${surahs[i].number}', style: const TextStyle(color: AppColors.mist)),
            title: Text(surahs[i].name, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18)),
            subtitle: Text('${surahs[i].ayahs.length} آية', style: const TextStyle(color: AppColors.mist)),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _SurahPage(content: content, store: store, surah: surahs[i]))),
          ),
        ),
      );
}

class _SurahPage extends StatelessWidget {
  const _SurahPage({required this.content, required this.store, required this.surah});
  final ContentApi content;
  final ReelsStore store;
  final Surah surah;

  Future<void> _explain(BuildContext context, int ayah) async {
    final m = await content.manifest();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TafsirSheet(content: content, surah: surah, ayah: ayah, books: m.tafsirBooks),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(surah.name), backgroundColor: AppColors.ink),
        body: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: surah.ayahs.length,
          itemBuilder: (_, i) => InkWell(
            onTap: () => _explain(context, i + 1),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('${surah.ayahs[i]} ﴿${i + 1}﴾', style: sacredText.copyWith(fontSize: 22, height: 2.1)),
            ),
          ),
        ),
      );
}

class _TafsirSheet extends StatefulWidget {
  const _TafsirSheet({required this.content, required this.surah, required this.ayah, required this.books});
  final ContentApi content;
  final Surah surah;
  final int ayah;
  final List<TafsirBook> books;
  @override
  State<_TafsirSheet> createState() => _TafsirSheetState();
}

class _TafsirSheetState extends State<_TafsirSheet> {
  late String _slug = 'tadabbur';

  Future<String> _text() async {
    final notes = _slug == 'tadabbur' ? await widget.content.tadabbur(widget.surah.number) : await widget.content.tafsir(_slug, widget.surah.number);
    final exact = notes.where((n) => n.ayah == widget.ayah).map((n) => n.text).join('\n\n');
    if (exact.isNotEmpty) return exact;
    // some books group several ayahs in one entry: show the nearest one before this ayah
    final before = notes.where((n) => n.ayah > 0 && n.ayah <= widget.ayah).toList();
    return before.isEmpty ? 'لا يوجد نص لهذه الآية في هذا الكتاب.' : before.last.text;
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .75,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Text('${widget.surah.name} · الآية ${widget.ayah}', style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18, color: AppColors.brass)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(label: const Text('تدبّر وعمل'), selected: _slug == 'tadabbur', onSelected: (_) => setState(() => _slug = 'tadabbur')),
              for (final b in widget.books) ChoiceChip(label: Text(b.name), selected: _slug == b.slug, onSelected: (_) => setState(() => _slug = b.slug)),
            ]),
            const SizedBox(height: 12),
            FutureBuilder<String>(
              key: ValueKey(_slug),
              future: _text(),
              builder: (_, s) => s.hasError
                  ? const Text('تعذّر تحميل التفسير. تحقق من الاتصال.')
                  : !s.hasData
                      ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                      : SelectableText(s.data!, style: noteText),
            ),
          ],
        ),
      );
}

class _IhList extends StatelessWidget {
  const _IhList({required this.content, required this.store, required this.title, required this.type, required this.shards});
  final ContentApi content;
  final ReelsStore store;
  final String title, type;
  final List<FileMeta> shards;

  Future<List<IhItem>> _load() async {
    final out = <IhItem>[];
    for (final s in shards) {
      out.addAll(await content.islamhouse(s.file));
    }
    return out..sort((a, b) => b.id.compareTo(a.id));
  }

  @override
  Widget build(BuildContext context) {
    if (shards.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(title), backgroundColor: AppColors.ink),
        body: const Center(child: Text('لا يوجد محتوى في هذا القسم بعد.')),
      );
    }
    return _Loader<List<IhItem>>(
      title: title,
      future: _load(),
      builder: (context, items) => type == 'poster'
          ? GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 8, crossAxisSpacing: 8),
              itemCount: items.length,
              itemBuilder: (_, i) => InkWell(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IhItemPage(item: items[i], store: store))),
                child: items[i].image == null
                    ? Center(child: Text(items[i].title, textAlign: TextAlign.center))
                    : CachedNetworkImage(imageUrl: items[i].image!.url, fit: BoxFit.cover),
              ),
            )
          : ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => ListTile(
                title: Text(items[i].title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(items[i].author, style: const TextStyle(fontFamily: AppText.naskh, color: AppColors.brass)),
                trailing: items[i].audio != null ? const Icon(Icons.headphones, color: AppColors.mist) : null,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IhItemPage(item: items[i], store: store))),
              ),
            ),
    );
  }
}

class _About extends StatelessWidget {
  const _About({required this.sources});
  final List<(String, String)> sources;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('عن التطبيق والمصادر'), backgroundColor: AppColors.ink),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('تطبيق مجاني يجمع مقاطع وفوائد من مصادر سلفية معتمدة فقط. المقاطع من يوتيوب عبر المشغّل الرسمي، والمحتوى النصي من المصادر التالية:',
              style: TextStyle(height: 1.8)),
          const SizedBox(height: 12),
          for (final (name, url) in sources)
            ListTile(
              title: Text(name),
              subtitle: Text(url, textDirection: TextDirection.ltr, style: const TextStyle(color: AppColors.mist)),
              onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            ),
          const ListTile(title: Text('مواقيت الصلاة'), subtitle: Text('Aladhan API — طريقة الجهة الرسمية حسب البلد')),
          const ListTile(title: Text('الخطوط'), subtitle: Text('Noto Naskh Arabic و Noto Sans Arabic — رخصة SIL OFL')),
        ]),
      );
}
