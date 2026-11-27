import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../feed/models.dart';
import 'search.dart';

/// Title search. Pops the chosen clip.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.search, required this.index});
  final ClipSearch search;
  final FeedIndex index;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  List<Clip>? _results;
  bool _busy = false;

  Future<void> _run(String q) async {
    setState(() => _busy = true);
    try {
      final r = await widget.search.query(q);
      if (mounted) setState(() => _results = r);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر البحث. تحقق من الاتصال.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _results;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        title: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'ابحث في عناوين المقاطع', border: InputBorder.none),
          onSubmitted: _run,
        ),
      ),
      body: _busy
          ? const Center(child: Text('جارٍ البحث… أول بحث يحمّل الفهرس كاملًا', style: TextStyle(color: AppColors.mist)))
          : r == null
              ? const SizedBox()
              : r.isEmpty
                  ? const Center(child: Text('لا نتائج. جرّب كلمة أخرى.', style: TextStyle(color: AppColors.mist)))
                  : ListView.separated(
                      itemCount: r.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) => ListTile(
                        title: Text(r[i].title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(widget.index.scholarOf(r[i]), style: const TextStyle(fontFamily: AppText.naskh, color: AppColors.brass)),
                        onTap: () => Navigator.pop(context, r[i]),
                      ),
                    ),
    );
  }
}
