import 'package:intl/intl.dart';

class DayFlowDateUtils {
  static final DateFormat _dateKeyFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _yearMonthFormat = DateFormat('yyyy-MM');
  static final DateFormat _timeFormat = DateFormat('HH:mm');

  static String toDateKey(DateTime dt) => _dateKeyFormat.format(dt);

  static String todayKey() => toDateKey(DateTime.now());

  static DateTime fromDateKey(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static String toYearMonth(DateTime dt) => _yearMonthFormat.format(dt);

  static String formatTime(DateTime dt) => _timeFormat.format(dt);

  static String weekdayZh(DateTime dt) {
    const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return names[dt.weekday - 1];
  }

  static String weekdayShortZh(int weekday) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    return names[(weekday - 1).clamp(0, 6)];
  }

  static String formatFullDateZh(DateTime dt) {
    return '${dt.year}年${dt.month}月${dt.day}日 ${weekdayZh(dt)}';
  }

  static String formatMonthDayZh(DateTime dt) {
    return '${dt.month}月${dt.day}日 ${weekdayZh(dt)}';
  }

  /// 返回所在周的周一日期（00:00:00）
  static DateTime startOfWeek(DateTime dt) {
    final normalized = DateTime(dt.year, dt.month, dt.day);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  static String weekStartKey(DateTime dt) => toDateKey(startOfWeek(dt));

  static List<DateTime> daysInWeek(DateTime weekStart) {
    final start = startOfWeek(weekStart);
    return List.generate(7, (i) => start.add(Duration(days: i)));
  }

  static DateTime startOfMonth(DateTime dt) => DateTime(dt.year, dt.month, 1);

  static int daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 判断习惯在指定日期是否应当执行
  static bool isHabitDueOnDate(
    String repeatType,
    String repeatDaysCsv,
    DateTime date,
  ) {
    final wd = date.weekday; // 1=Mon .. 7=Sun
    switch (repeatType) {
      case 'daily':
        return true;
      case 'weekdays':
        return wd >= 1 && wd <= 5;
      case 'weekly':
      case 'custom':
        final days = repeatDaysCsv
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>()
            .toSet();
        return days.contains(wd);
      default:
        return true;
    }
  }

  /// 将 HH:mm 转为分钟数以便排序
  static int timeToMinutes(String? hhmm) {
    if (hhmm == null || !hhmm.contains(':')) return 9999;
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }
}
