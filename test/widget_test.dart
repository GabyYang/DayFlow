import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/services/achievement_service.dart';
import 'package:dayflow/data/services/privacy_lock_service.dart';
import 'package:dayflow/data/services/webdav_sync_service.dart';
import 'package:dayflow/features/journal/journal_editor_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DayFlowDateUtils', () {
    test('startOfWeek always returns Monday', () {
      final fri = DateTime(2026, 12, 18); // Friday
      final monday = DayFlowDateUtils.startOfWeek(fri);
      expect(monday.weekday, DateTime.monday);
      expect(DayFlowDateUtils.toDateKey(monday), '2026-12-14');
    });

    test('isHabitDueOnDate handles daily, weekdays and custom days', () {
      final sat = DateTime(2026, 12, 19); // Saturday (6)
      final mon = DateTime(2026, 12, 14); // Monday (1)

      expect(DayFlowDateUtils.isHabitDueOnDate('daily', '1,2,3,4,5,6,7', sat), isTrue);
      expect(DayFlowDateUtils.isHabitDueOnDate('weekdays', '1,2,3,4,5', sat), isFalse);
      expect(DayFlowDateUtils.isHabitDueOnDate('weekdays', '1,2,3,4,5', mon), isTrue);
      expect(DayFlowDateUtils.isHabitDueOnDate('custom', '1,3,5', mon), isTrue);
      expect(DayFlowDateUtils.isHabitDueOnDate('custom', '1,3,5', sat), isFalse);
    });

    test('timeToMinutes sorts scheduled times before unscheduled', () {
      expect(DayFlowDateUtils.timeToMinutes('08:30'), 510);
      expect(DayFlowDateUtils.timeToMinutes('22:00'), 1320);
      expect(DayFlowDateUtils.timeToMinutes(null), greaterThan(1440));
    });
  });

  group('AchievementService Streak Logic', () {
    test('calculates consecutive daily habit streak accurately', () {
      final now = DateTime.now();
      final habit = Habit(
        id: 1,
        name: '晨间运动',
        description: '',
        iconCode: 0xe15b,
        colorHex: 0xFF4F8A6B,
        reminderTime: '09:00',
        repeatType: 'daily',
        repeatDays: '1,2,3,4,5,6,7',
        reminderEnabled: true,
        snoozeMinutes: 10,
        isPaused: false,
        sortOrder: 0,
        createdAt: now,
      );

      final checked = <String>{
        DayFlowDateUtils.toDateKey(now),
        DayFlowDateUtils.toDateKey(now.subtract(const Duration(days: 1))),
        DayFlowDateUtils.toDateKey(now.subtract(const Duration(days: 2))),
        DayFlowDateUtils.toDateKey(now.subtract(const Duration(days: 4))), // gap on day -3
      };

      expect(AchievementService.calculateHabitStreak(habit, checked), 3);
    });
  });

  group('Theme & JournalMood', () {
    test('builds light and dark Warm Cream themes without errors', () {
      final light = AppTheme.light();
      final dark = AppTheme.dark();
      expect(light.scaffoldBackgroundColor, AppColors.creamBackground);
      expect(dark.scaffoldBackgroundColor, AppColors.darkBackground);
    });

    test('resolves known and fallback moods', () {
      expect(JournalMood.fromKey('happy').label, '开心');
      expect(JournalMood.fromKey('unknown').key, 'calm');
    });
  });

  group('PrivacyLock & WebDAV Helpers', () {
    test('hashes PIN deterministically with salt and differentiates wrong PINs', () {
      final h1 = PrivacyLockService.hashPin('2580', 'salt_abc');
      final h2 = PrivacyLockService.hashPin('2580', 'salt_abc');
      final hWrong = PrivacyLockService.hashPin('1234', 'salt_abc');
      final hOtherSalt = PrivacyLockService.hashPin('2580', 'salt_xyz');

      expect(h1, h2);
      expect(h1, isNot(hWrong));
      expect(h1, isNot(hOtherSalt));
      expect(h1.length, 64); // SHA-256 hex digest
    });

    test('normalizes WebDAV folder URLs consistently', () {
      expect(
        WebDavSyncService.normalizeFolderUrl('https://dav.jianguoyun.com/dav/', 'DayFlow'),
        'https://dav.jianguoyun.com/dav/DayFlow/',
      );
      expect(
        WebDavSyncService.normalizeFolderUrl('https://nas.local/webdav', '/DayFlow/'),
        'https://nas.local/webdav/DayFlow/',
      );
    });
  });
}
