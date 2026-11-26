import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/core/reminders.dart';

void main() {
  test(
    'background timer follows Chinese system language without a saved override',
    () {
      expect(
        resolveReminderLocale(
          savedLocale: null,
          systemLocales: const [Locale('zh', 'CN')],
        ),
        'zh',
      );
      expect(
        resolveReminderLocale(
          savedLocale: null,
          systemLocales: const [
            Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
          ],
        ),
        'zh',
      );
    },
  );

  test(
    'background timer respects an explicit language and supported fallback',
    () {
      expect(
        resolveReminderLocale(
          savedLocale: 'zh',
          systemLocales: const [Locale('en', 'GB')],
        ),
        'zh',
      );
      expect(
        resolveReminderLocale(
          savedLocale: 'en',
          systemLocales: const [Locale('zh')],
        ),
        'en',
      );
      expect(
        resolveReminderLocale(
          savedLocale: null,
          systemLocales: const [Locale('fr'), Locale('zh')],
        ),
        'zh',
      );
      expect(
        resolveReminderLocale(savedLocale: null, systemLocales: const []),
        'en',
      );
    },
  );
}
