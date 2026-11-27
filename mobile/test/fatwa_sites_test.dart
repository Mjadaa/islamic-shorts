import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/library/fatwa_sites.dart';

void main() {
  test('search URLs for both sites', () {
    final qa = fatwaSites.firstWhere((s) => s.id == 'islamqa');
    final web = fatwaSites.firstWhere((s) => s.id == 'islamweb');
    expect(qa.searchUri('صلاة الوتر').toString(), 'https://islamqa.info/ar/search?q=%D8%B5%D9%84%D8%A7%D8%A9+%D8%A7%D9%84%D9%88%D8%AA%D8%B1');
    expect(web.searchUri('صلاة الوتر').queryParameters, {'page': 'websearch', 'stxt': 'صلاة الوتر'});
    expect(web.searchUri('صلاة الوتر').path, '/ar/fatwa/');
  });

  test('only the two sites open inside the app', () {
    expect(isFatwaSite(Uri.parse('https://islamqa.info/ar/answers/12345/x')), isTrue);
    expect(isFatwaSite(Uri.parse('https://www.islamweb.net/ar/fatwa/1313/x')), isTrue);
    expect(isFatwaSite(Uri.parse('https://islamweb.net/ar/fatwa/1313')), isTrue);
    expect(isFatwaSite(Uri.parse('https://facebook.com/share')), isFalse);
    expect(isFatwaSite(Uri.parse('https://evil-islamqa.info/x')), isFalse);
  });

  test('saved web page snapshot', () {
    final data = webSaveData('https://islamqa.info/ar/answers/1/a', 'حكم كذا - الإسلام سؤال وجواب');
    expect(data['title'], 'حكم كذا - الإسلام سؤال وجواب');
    expect(data['site'], 'الإسلام سؤال وجواب');
    expect(webSaveKey('https://islamqa.info/ar/answers/1/a'), 'web:https://islamqa.info/ar/answers/1/a');
  });
}
