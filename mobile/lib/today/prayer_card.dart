import 'dart:async';

import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../prayer/models.dart';

class PrayerCardData {
  const PrayerCardData(this.day, this.next);
  final PrayerDay? day;
  final (Prayer, DateTime)? next;
}

String _hm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

String _countdown(Duration d) {
  if (d.isNegative) d = Duration.zero;
  String two(int n) => n.toString().padLeft(2, '0');
  return 'بعد ${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

/// Today's prayer times: next prayer with a live countdown, then the six times.
class PrayerCard extends StatefulWidget {
  const PrayerCard({super.key, required this.city, required this.load, required this.onOpenSettings, this.clock = DateTime.now});

  /// null when no location has been chosen yet.
  final String? city;
  final Future<PrayerCardData> Function() load;
  final VoidCallback onOpenSettings;
  final DateTime Function() clock;

  @override
  State<PrayerCard> createState() => PrayerCardState();
}

class PrayerCardState extends State<PrayerCard> {
  PrayerCardData? _data;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    reload();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final next = _data?.next;
      if (next != null && !widget.clock().isBefore(next.$2)) {
        reload(); // the prayer time arrived: move on to the next one
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> reload() async {
    final d = await widget.load();
    if (mounted) setState(() => _data = d);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final city = widget.city;
    return Card(
      color: AppColors.ink2,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: city == null
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('مواقيت الصلاة', style: TextStyle(fontFamily: AppText.naskh, fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                const Text('اختر مدينتك لعرض المواقيت وتفعيل الأذان.', style: TextStyle(color: AppColors.mist)),
                const SizedBox(height: 10),
                FilledButton(onPressed: widget.onOpenSettings, child: const Text('اختيار المدينة')),
              ])
            : data == null
                ? const SizedBox(height: 80)
                : data.day == null
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(city, style: const TextStyle(color: AppColors.mist)),
                        const SizedBox(height: 6),
                        const Text('المواقيت غير متاحة الآن. تحقق من الاتصال بالإنترنت.'),
                      ])
                    : _times(context, city, data.day!, data.next),
      ),
    );
  }

  Widget _times(BuildContext context, String city, PrayerDay day, (Prayer, DateTime)? next) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text('$city · ${day.hijri}', style: const TextStyle(color: AppColors.mist, fontSize: 13))),
          IconButton(icon: const Icon(Icons.tune, size: 20), tooltip: 'إعدادات المواقيت والأذان', onPressed: widget.onOpenSettings),
        ]),
        if (next != null) ...[
          Text(prayerNames[next.$1]!, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 30, fontWeight: FontWeight.w700)),
          Text(_countdown(next.$2.difference(widget.clock())),
              style: const TextStyle(color: AppColors.brass, fontSize: 16, fontFeatures: [FontFeature.tabularFigures()])),
        ],
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final p in Prayer.values)
              Column(children: [
                Text(prayerNames[p]!, style: TextStyle(fontSize: 12, color: next?.$1 == p ? AppColors.brass : AppColors.mist)),
                const SizedBox(height: 2),
                Text(_hm(day.times[p]!), style: TextStyle(fontSize: 14, fontWeight: next?.$1 == p ? FontWeight.w700 : FontWeight.w400)),
              ]),
          ],
        ),
      ],
    );
  }
}
