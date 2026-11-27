/// Loose Arabic matching key. Same rules as `collector/content/common.py::normalize_ar`
/// (minus NFKC, which Dart lacks; presentation forms are rare in titles).
library;

final _hashtag = RegExp(r'#\S+');
final _diacritics = RegExp('[ؐ-ًؚ-ٰٟۖ-ۭـ]');
final _nonWord = RegExp(r'[^\p{L}\p{N}_]+', unicode: true);
final _abd = RegExp(r'(^|\s)عبد\s+');
final _ibn = RegExp(r'(^|\s)ابن(?=\s)');
const _letters = {'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ٱ': 'ا', 'ى': 'ي', 'ة': 'ه'};

String normalizeAr(String text) {
  var t = text.replaceAll(_hashtag, ' ').replaceAll(_diacritics, '');
  final b = StringBuffer();
  for (final ch in t.split('')) {
    b.write(_letters[ch] ?? ch);
  }
  t = b.toString().replaceAll(_nonWord, ' ').toLowerCase();
  t = t.replaceAllMapped(_abd, (m) => '${m[1]}عبد').replaceAllMapped(_ibn, (m) => '${m[1]}بن');
  return t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
}
