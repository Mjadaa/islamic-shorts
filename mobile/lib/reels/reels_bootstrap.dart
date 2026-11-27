import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../feed/feed_api.dart';
import '../feed/models.dart';

/// Loads the feed index, then builds the feed. Explains failures instead of a blank screen.
class ReelsBootstrap extends StatefulWidget {
  const ReelsBootstrap({super.key, required this.loadIndex, required this.builder});
  final Future<FeedResult<FeedIndex>> Function() loadIndex;
  final Widget Function(FeedIndex index) builder;
  @override
  State<ReelsBootstrap> createState() => _ReelsBootstrapState();
}

class _ReelsBootstrapState extends State<ReelsBootstrap> {
  FeedIndex? _index;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final r = await widget.loadIndex();
      if (!mounted) return;
      setState(() => _index = r.value);
      if (r.fromCache) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(content: Text('تعذّر تحديث المقاطع، تُعرض آخر نسخة محفوظة')),
            );
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final idx = _index;
    if (idx != null) return widget.builder(idx);
    return ColoredBox(
      color: AppColors.ink,
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _failed
              ? [
                  const Text('تعذّر تحميل المقاطع. تحقق من اتصالك بالإنترنت ثم أعد المحاولة.',
                      style: TextStyle(fontSize: 17, height: 1.8)),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                ]
              : const [Text('جارٍ تحميل المقاطع…', style: TextStyle(fontSize: 17))],
        ),
      ),
    );
  }
}
