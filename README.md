# تطبيق المقاطع السلفية القصيرة

## مكونات المشروع
| الملف | شو بيعمل |
|---|---|
| `channels.json` | قائمة القنوات. الـ collector بيقرأ بس القنوات اللي حالتها `"approved"`. |
| `collector/collect.py` | بيجيب المقاطع الجديدة من كل قناة، وبيكمّل أرشيف القناة على كم يوم حسب الحصة المتاحة. |
| `collector/build_site.py` | بيبني الملفات اللي بتنتشر على GitHub Pages، وهي `index.json` وأجزاء المقاطع. |
| `collector/suggest.py` | بيقترح قنوات جديدة في `data/candidates.json`. **ما بيعدّل القائمة أبدًا.** |
| `data/` | قاعدة البيانات (`db/`) وحالة الجمع (`state.json`). الـ workflow بيحدّثهم لحاله. |
| `.github/workflows/` | التشغيل التلقائي: الجمع يوميًا، والاقتراح أسبوعيًا. |

## خطوات الإعداد (مرة وحدة)

### 1) مفتاح YouTube API
1. افتح https://console.cloud.google.com وسجّل دخول بحساب Google.
2. من القائمة اللي فوق اختار **New Project**، وسمّيه مثلًا `salafi-shorts`، وبعدين **Create**.
3. روح على **APIs & Services → Library**، وابحث عن **YouTube Data API v3**، وكبّس **Enable**.
4. روح على **APIs & Services → Credentials → Create credentials → API key**.
5. كبّس على المفتاح الجديد، ومن **API restrictions** اختار **Restrict key** وبعدين **YouTube Data API v3**، وكبّس **Save**.
6. انسخ المفتاح. **ما تحطّه بأي ملف بالمشروع ولا تبعته لحدا.**

ما في داعي لبطاقة دفع. الحصة المجانية هي 10,000 وحدة باليوم.

### 2) مستودع GitHub
1. اعمل حساب على https://github.com، وبعدين **New repository**، وخلّيه **Public** (لأن GitHub Pages مجاني للمستودعات العامة).
2. ارفع ملفات المشروع على المستودع.
3. **Settings → Secrets and variables → Actions → New repository secret**:
   الاسم `YT_API_KEY`، والقيمة هي المفتاح اللي نسخته.
4. **Settings → Pages → Build and deployment → Source**: اختار **GitHub Actions**.
5. **Actions → Collect videos → Run workflow**، عشان تشغّل أول جمع.

## شو بيصير بعدين
- **أول جمع:** الأرشيف كبير (أكتر من 450 ألف فيديو قبل الفلترة)، فرح ياخد تقريبًا يومين لتلات أيام. كل يوم بيكمّل من المكان اللي وقف فيه، وبيتنقّل بين القنوات بالتناوب، فالمقاطع بتوصل لكل المشايخ من أول يوم.
- **بعد ما يخلص الأرشيف:** كل يوم بيجيب بس المقاطع الجديدة، وهاد بيكلّف أقل من 200 وحدة.
- **رابط الـ feed للتطبيق:** `https://<اسم-المستخدم>.github.io/<اسم-المستودع>/v1/index.json`

## تعديل المدة
`max_duration_seconds` في `channels.json` (الافتراضي 180).
الـ collector بيخزّن المقاطع لحد `store_max_seconds` (600)، يعني إذا رفعت الحد لـ 600 أو أقل، التغيير بيطبّق من أول تشغيل بدون ما يرجع يجمع من جديد.

## مراجعة القنوات المقترحة
- workflow **Suggest candidate channels** بيكتب القنوات المقترحة في `data/candidates.json`.
- **لتقبل قناة:** انسخها لـ `channels.json` مع `"status": "approved"` و`scholar`.
- **لتتجاهل قناة:** حط الـ ID تبعها في `rejected_candidates`.

## المحتوى النصي (أحاديث، فتاوى، بوسترات، أذكار، تدبّر)
بنفس الجمع اليومي، بعد المقاطع، بيشتغل `collector/content/sync.py` وبيجيب المحتوى من:
- **HadeethEnc:** الأحاديث مع الشرح وفوائد الحديث.
- **IslamHouse:** بوسترات، وفتاوى، ومقالات، وخطب، وصوتيات.
- **حصن المسلم.**
- **نص المصحف** و**«تدبّر وعمل».**

أول جمع بياخد كم يوم، لأنه كل تشغيل إله حد أقصى 3,000 طلب (`CONTENT_MAX_REQUESTS`).
المحتوى المنشور موجود على `https://<المستخدم>.github.io/<المستودع>/v1/content/manifest.json`.

### مراجعة مؤلفين IslamHouse (`authors.json`)
- ما بينتشر إشي من IslamHouse إلا من مؤلف حالته `"approved"`.
- المشايخ المعتمدين بقائمة القنوات بيتعرّفوا تلقائيًا بالاسم (`SEED_SCHOLARS` بـ `collector/content/authors.py`) وبيصيروا `approved`.
- أي مؤلف جديد بينضاف `"proposed"` مع عدد مواده (`count`). غيّر حالته لـ `"approved"` أو `"rejected"`، والتغيير بيطبّق بأول بناء جاي.
- الشرط بس على المؤلف الأساسي للمادة، مش على المترجم أو المراجع.

### مواضيع المقاطع (`topics.json`)
كل موضوع إله كلمات مفتاحية، وبتنطابق مع الكلمات الكاملة بعنوان المقطع. بتقدر تضيف كلمات أو مواضيع، وكل المقاطع بيتعاد تصنيفها بالبناء الجاي.

## التطبيق (Flutter، مجلد `mobile/`)
- **التنزيل:** آخر نسخة APK دائمًا على صفحة Releases بالمستودع. والتحديث بينزل فوق النسخة القديمة.
- **البناء:** workflow **Build APK** بيبني التطبيق كل ما يتغيّر إشي بـ `mobile/`، بـ Flutter `3.41.9`. وبيوقّعه بنفس المفتاح (من الـ Secrets)، وبينشر `v2.0.<رقم>`.
- **مفتاح التوقيع:** فيه نسخة احتياطية بـ `.secrets/`، وهاد المجلد مش مرفوع على GitHub. **احتفظ فيه بمكان آمن.** إذا ضاع، ما بتقدر تنزّل تحديثات فوق النسخة المثبّتة.
- **التشغيل محليًا:** `cd mobile && flutter pub get && flutter run`.
- **أيقونة التطبيق:** بتنرسم من `mobile/tool/render_icon_test.dart`، وبتعيد توليدها بـ `flutter test tool/render_icon_test.dart`.

## تشغيل الاختبارات محليًا
```
python -m unittest discover -s collector/tests -t .
cd mobile && flutter test
```
