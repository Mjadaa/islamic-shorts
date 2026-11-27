import '../feed/models.dart';

const repoUrl = 'https://github.com/Mjadaa/islamic-shorts';

/// A prefilled GitHub issue for reporting a clip that shouldn't be in the app.
Uri reportUri(Clip clip, String channelName) => Uri.https('github.com', '/Mjadaa/islamic-shorts/issues/new', {
      'title': 'بلاغ عن مقطع: ${clip.id}',
      'body': 'العنوان: ${clip.title}\n'
          'القناة: $channelName\n'
          'الرابط: ${clip.youtubeUrl}\n\n'
          'سبب البلاغ: ',
    });
