import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../feed/models.dart';
import 'filters.dart';

/// Scholar + topic + newest-first picker. Returns the new filters, or null if dismissed.
Future<ReelFilters?> showFilterSheet(BuildContext context, FeedIndex index, ReelFilters current) =>
    showModalBottomSheet<ReelFilters>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(index: index, initial: current),
    );

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.index, required this.initial});
  final FeedIndex index;
  final ReelFilters initial;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Set<int> _scholars = widget.initial.scholars.isEmpty
      ? {for (var i = 0; i < widget.index.scholars.length; i++) i}
      : {...widget.initial.scholars};
  late final Set<int> _topics = {...widget.initial.topics};
  late bool _newest = widget.initial.newestFirst;

  @override
  Widget build(BuildContext context) {
    final idx = widget.index;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          Text('اختر المشايخ', style: Theme.of(context).textTheme.headlineSmall),
          const Text('تُعرض المقاطع من المشايخ الذين تختارهم فقط.', style: TextStyle(color: AppColors.mist, fontSize: 13.5)),
          const SizedBox(height: 8),
          for (var i = 0; i < idx.scholars.length; i++)
            CheckboxListTile(
              value: _scholars.contains(i),
              onChanged: (v) => setState(() => v! ? _scholars.add(i) : _scholars.remove(i)),
              title: Text(idx.scholars[i].name, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18)),
              secondary: Text('${idx.scholars[i].count} مقطع', style: const TextStyle(color: AppColors.mist, fontSize: 12.5)),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
          if (idx.topics.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('المواضيع', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var t = 0; t < idx.topics.length; t++)
                  FilterChip(
                    label: Text(idx.topics[t].name),
                    selected: _topics.contains(t),
                    onSelected: (v) => setState(() => v ? _topics.add(t) : _topics.remove(t)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SwitchListTile(
            value: _newest,
            onChanged: (v) => setState(() => _newest = v),
            title: const Text('الأحدث أولًا'),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton(
                onPressed: () => setState(() {
                  final all = _scholars.length == idx.scholars.length;
                  _scholars
                    ..clear()
                    ..addAll(all ? <int>{} : {for (var i = 0; i < idx.scholars.length; i++) i});
                }),
                child: const Text('اختيار الكل'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _scholars.isEmpty
                    ? null
                    : () => Navigator.pop(
                          context,
                          ReelFilters(
                            scholars: _scholars.length == idx.scholars.length ? const {} : _scholars,
                            topics: _topics,
                            newestFirst: _newest,
                          ),
                        ),
                child: const Text('عرض المقاطع'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String filterLabel(FeedIndex index, ReelFilters f) {
  final s = f.scholars;
  if (s.isEmpty || s.length == index.scholars.length) return f.topics.isEmpty ? 'كل المشايخ' : 'كل المشايخ · ${f.topics.length} مواضيع';
  return s.length == 1 ? index.scholars[s.first].name : '${s.length} مشايخ';
}
