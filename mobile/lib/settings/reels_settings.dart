import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import '../feed/models.dart';
import '../links/links_page.dart';
import '../store/local_store.dart';

const reelRates = [1.0, 1.25, 1.5];

String rateLabel(double r) => r == 1.0 ? '1×' : '${r.toString()}×';

class ReelsSettings {
  const ReelsSettings({this.defaultRate = 1.0, this.loop = true, this.breakAfter = 0});
  final double defaultRate;

  /// true: replay the clip when it ends; false: move to the next clip.
  final bool loop;

  /// Show a break reminder every N clips per day (0 = off).
  final int breakAfter;

  static const rateKey = 'reels.rate', loopKey = 'reels.loop', breakKey = 'reels.breakAfter';

  factory ReelsSettings.load(SharedPreferences p) => ReelsSettings(
        defaultRate: p.getDouble(rateKey) ?? 1.0,
        loop: p.getBool(loopKey) ?? true,
        breakAfter: p.getInt(breakKey) ?? 0,
      );

  Future<void> save(SharedPreferences p) async {
    await p.setDouble(rateKey, defaultRate);
    await p.setBool(loopKey, loop);
    await p.setInt(breakKey, breakAfter);
  }

  ReelsSettings copyWith({double? defaultRate, bool? loop, int? breakAfter}) => ReelsSettings(
        defaultRate: defaultRate ?? this.defaultRate,
        loop: loop ?? this.loop,
        breakAfter: breakAfter ?? this.breakAfter,
      );
}

/// Reels part of the settings screen. Pops `true` when the feed must restart
/// (history cleared or a channel shown again).
class ReelsSettingsPage extends StatefulWidget {
  const ReelsSettingsPage({super.key, required this.prefs, required this.store, required this.index});
  final SharedPreferences prefs;
  final ReelsStore store;
  final FeedIndex index;

  @override
  State<ReelsSettingsPage> createState() => _ReelsSettingsPageState();
}

class _ReelsSettingsPageState extends State<ReelsSettingsPage> {
  late ReelsSettings _s = ReelsSettings.load(widget.prefs);
  Set<String> _hidden = {};
  bool _restart = false;

  @override
  void initState() {
    super.initState();
    widget.store.hiddenChannels().then((h) => setState(() => _hidden = h));
  }

  Future<void> _set(ReelsSettings s) async {
    setState(() => _s = s);
    await s.save(widget.prefs);
  }

  String _channelName(String id) =>
      widget.index.channels.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? id;

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('مسح سجل المشاهدة'),
        content: const Text('سيُمسح سجل المشاهدة، وقد تظهر لك مقاطع شاهدتها من قبل.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('مسح السجل')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.clearSeen();
    _restart = true;
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم مسح سجل المشاهدة')));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _restart);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('إعدادات المقاطع'), backgroundColor: AppColors.ink),
        body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            ListTile(
              title: const Text('سرعة التشغيل الافتراضية'),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SegmentedButton<double>(
                  segments: [for (final r in reelRates) ButtonSegment(value: r, label: Text(rateLabel(r)))],
                  selected: {_s.defaultRate},
                  onSelectionChanged: (v) => _set(_s.copyWith(defaultRate: v.first)),
                ),
              ),
            ),
            SwitchListTile(
              title: const Text('إعادة المقطع عند انتهائه'),
              subtitle: const Text('عند الإيقاف ينتقل تلقائيًا للمقطع التالي'),
              value: _s.loop,
              onChanged: (v) => _set(_s.copyWith(loop: v)),
            ),
            ListTile(
              title: const Text('تذكير بالاستراحة'),
              trailing: DropdownButton<int>(
                value: _s.breakAfter,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('متوقف')),
                  DropdownMenuItem(value: 20, child: Text('كل 20 مقطعًا')),
                  DropdownMenuItem(value: 40, child: Text('كل 40 مقطعًا')),
                  DropdownMenuItem(value: 60, child: Text('كل 60 مقطعًا')),
                ],
                onChanged: (v) => _set(_s.copyWith(breakAfter: v ?? 0)),
              ),
            ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('القنوات المخفية', style: TextStyle(fontFamily: AppText.naskh, fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            if (_hidden.isEmpty)
              const ListTile(title: Text('لا توجد قنوات مخفية', style: TextStyle(color: AppColors.mist))),
            for (final id in _hidden)
              ListTile(
                title: Text(_channelName(id)),
                trailing: TextButton(
                  onPressed: () async {
                    await widget.store.unhideChannel(id);
                    setState(() {
                      _hidden = {..._hidden}..remove(id);
                      _restart = true;
                    });
                  },
                  child: const Text('إظهار'),
                ),
              ),
            const Divider(),
            ListTile(
              title: const Text('روابط تيك توك وإنستغرام'),
              subtitle: const Text('أضف روابط مقاطع لتظهر بين المقاطع'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => LinksPage(prefs: widget.prefs)));
                _restart = true;
              },
            ),
            ListTile(
              title: const Text('مسح سجل المشاهدة', style: TextStyle(color: AppColors.danger)),
              onTap: _clearHistory,
            ),
          ],
        ),
      ),
    );
  }
}
