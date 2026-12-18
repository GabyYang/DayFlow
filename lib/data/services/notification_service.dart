import 'dart:async';
import 'dart:io';

import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// 通知栏快捷动作回调事件
class NotificationTapEvent {
  final String payload;
  final String? actionId;

  const NotificationTapEvent({required this.payload, this.actionId});
}

/// 后台点击通知栏快捷动作时的顶层入口
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  // 后台动作会通过 payload 在应用恢复或独立处理时生效
  debugPrint('DayFlow background notification action: ${response.actionId} payload=${response.payload}');
}

/// 原生本地定时提醒服务（支持精确闹钟、通知栏快捷打卡/稍后提醒、重启恢复）
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static const String _habitChannelId = 'dayflow_habits';
  static const String _taskChannelId = 'dayflow_tasks';

  final StreamController<NotificationTapEvent> _tapController =
      StreamController<NotificationTapEvent>.broadcast();

  Stream<NotificationTapEvent> get onNotificationTap => _tapController.stream;

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    // 初始化本地时区（默认使用设备当前偏移对应的时区，中国区为 Asia/Shanghai）
    tz_data.initializeTimeZones();
    final offsetHours = DateTime.now().timeZoneOffset.inHours;
    if (offsetHours == 8) {
      tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
    } else {
      // 查找匹配当前偏移量的任意时区
      final targetOffset = DateTime.now().timeZoneOffset;
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.currentTimeZone.offset == targetOffset) {
          tz.setLocalLocation(loc);
          break;
        }
      }
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload ?? '';
        _tapController.add(NotificationTapEvent(
          payload: payload,
          actionId: response.actionId,
        ));
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    _initialized = true;
  }

  /// 检查通知权限与精确闹钟权限
  Future<({bool notificationsGranted, bool exactAlarmGranted})> checkPermissions() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return (notificationsGranted: true, exactAlarmGranted: true);
    }

    final notifStatus = await Permission.notification.status;
    bool exactGranted = true;
    if (Platform.isAndroid) {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      exactGranted = await androidImpl?.canScheduleExactNotifications() ?? true;
    }

    return (
      notificationsGranted: notifStatus.isGranted,
      exactAlarmGranted: exactGranted,
    );
  }

  /// 主动请求通知与精确闹钟权限
  Future<({bool notificationsGranted, bool exactAlarmGranted})> requestPermissions() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return (notificationsGranted: true, exactAlarmGranted: true);
    }

    final notifRes = await Permission.notification.request();
    bool exactGranted = true;
    if (Platform.isAndroid) {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
      exactGranted = await androidImpl?.requestExactAlarmsPermission() ?? true;
    }

    return (
      notificationsGranted: notifRes.isGranted,
      exactAlarmGranted: exactGranted,
    );
  }

  /// 为单个习惯排期定时通知（按每个重复星期分配唯一通知 ID：10000 + habitId*10 + weekday）
  Future<void> scheduleHabitReminders(Habit habit) async {
    if (!_initialized) await initialize();
    await cancelHabitReminders(habit.id);

    if (!habit.reminderEnabled || habit.isPaused) return;

    final parts = habit.reminderTime.split(':');
    final hour = int.tryParse(parts[0]) ?? 9;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

    final androidDetails = AndroidNotificationDetails(
      _habitChannelId,
      '习惯打卡提醒',
      channelDescription: 'DayFlow 固定习惯定时打卡提醒',
      importance: Importance.high,
      priority: Priority.high,
      actions: <AndroidNotificationAction>[
        const AndroidNotificationAction(
          'action_checkin',
          '完成打卡',
          showsUserInterface: true,
        ),
        AndroidNotificationAction(
          'action_snooze',
          '稍后 ${habit.snoozeMinutes} 分钟',
          showsUserInterface: false,
        ),
      ],
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(),
    );

    final payload = 'habit:${habit.id}';

    if (habit.repeatType == 'daily') {
      final nextTime = _nextInstanceOfTime(hour, minute);
      await _safeSchedule(
        id: 10000 + habit.id * 10,
        title: '习惯提醒 · ${habit.name}',
        body: habit.description.isNotEmpty ? habit.description : '到时间完成今天的「${habit.name}」啦！',
        scheduledDate: nextTime,
        details: details,
        payload: payload,
        matchComponents: DateTimeComponents.time,
      );
    } else {
      final days = habit.repeatType == 'weekdays'
          ? [1, 2, 3, 4, 5]
          : habit.repeatDays
              .split(',')
              .map((e) => int.tryParse(e.trim()))
              .whereType<int>()
              .toList();

      for (final wd in days) {
        final nextTime = _nextInstanceOfWeekdayTime(wd, hour, minute);
        await _safeSchedule(
          id: 10000 + habit.id * 10 + wd,
          title: '习惯提醒 · ${habit.name}',
          body: habit.description.isNotEmpty ? habit.description : '到时间完成「${habit.name}」啦！',
          scheduledDate: nextTime,
          details: details,
          payload: payload,
          matchComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
  }

  /// 取消某个习惯关联的所有定时通知
  Future<void> cancelHabitReminders(int habitId) async {
    if (!_initialized) return;
    final baseId = 10000 + habitId * 10;
    for (int i = 0; i <= 7; i++) {
      await _plugin.cancel(id: baseId + i);
    }
  }

  /// 为单个有明确计划时间的每日任务排期提醒（通知 ID：50000 + taskId）
  Future<void> scheduleTaskReminder(DailyTask task) async {
    if (!_initialized) await initialize();
    await cancelTaskReminder(task.id);

    if (task.status != 0 || task.scheduledTime == null || !task.scheduledTime!.contains(':')) {
      return;
    }

    final dt = DayFlowDateUtils.fromDateKey(task.dateKey);
    final parts = task.scheduledTime!.split(':');
    final hour = int.tryParse(parts[0]) ?? 9;
    final minute = int.tryParse(parts[1]) ?? 0;

    final scheduled = tz.TZDateTime(tz.local, dt.year, dt.month, dt.day, hour, minute);
    if (scheduled.isBefore(tz.TZDateTime.now(tz.local))) return;

    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        _taskChannelId,
        '每日任务提醒',
        channelDescription: 'DayFlow 每日计划任务定时提醒',
        importance: Importance.high,
        priority: Priority.high,
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction('action_complete_task', '标记完成', showsUserInterface: true),
          AndroidNotificationAction('action_snooze_task', '稍后 10 分钟', showsUserInterface: false),
        ],
      ),
      iOS: const DarwinNotificationDetails(),
    );

    await _safeSchedule(
      id: 50000 + task.id,
      title: '任务提醒 · ${task.title}',
      body: task.description.isNotEmpty ? task.description : '计划时间 ${task.scheduledTime}，开始行动吧！',
      scheduledDate: scheduled,
      details: details,
      payload: 'task:${task.id}:${task.dateKey}',
    );
  }

  Future<void> cancelTaskReminder(int taskId) async {
    if (!_initialized) return;
    await _plugin.cancel(id: 50000 + taskId);
  }

  /// 稍后提醒（Snooze）
  Future<void> scheduleSnooze({
    required int id,
    required String title,
    required String body,
    required int minutes,
    required String payload,
  }) async {
    if (!_initialized) await initialize();
    final target = tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes));
    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        _habitChannelId,
        '习惯打卡提醒',
        channelDescription: 'DayFlow 稍后提醒',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    await _safeSchedule(
      id: 90000 + (id % 9000),
      title: '$title（稍后提醒）',
      body: body,
      scheduledDate: target,
      details: details,
      payload: payload,
    );
  }

  /// 同步重排所有活跃习惯提醒
  Future<void> syncAllHabitReminders(List<Habit> habits) async {
    for (final h in habits) {
      await scheduleHabitReminders(h);
    }
  }

  Future<void> _safeSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails details,
    required String payload,
    DateTimeComponents? matchComponents,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
        matchDateTimeComponents: matchComponents,
      );
    } catch (_) {
      // 若精确闹钟权限被用户拒绝，自动降级为非精确提醒，确保不崩溃
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
          matchDateTimeComponents: matchComponents,
        );
      } catch (e) {
        debugPrint('Notification schedule skipped: $e');
      }
    }
  }

  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextInstanceOfWeekdayTime(int weekday, int hour, int minute) {
    var scheduled = _nextInstanceOfTime(hour, minute);
    while (scheduled.weekday != weekday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
