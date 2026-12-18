import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/services/achievement_service.dart';
import 'package:dayflow/data/services/backup_service.dart';
import 'package:dayflow/data/services/notification_service.dart';
import 'package:dayflow/data/services/photo_storage_service.dart';
import 'package:dayflow/data/services/privacy_lock_service.dart';
import 'package:dayflow/data/services/webdav_sync_service.dart';
import 'package:dayflow/data/services/widget_sync_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ==================== 核心单例服务 Providers ====================

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final photoStorageServiceProvider = Provider<PhotoStorageService>((ref) {
  return PhotoStorageService();
});

final achievementServiceProvider = Provider<AchievementService>((ref) {
  return AchievementService(ref.watch(databaseProvider));
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(databaseProvider));
});

final widgetSyncServiceProvider = Provider<WidgetSyncService>((ref) {
  return WidgetSyncService();
});

final privacyLockServiceProvider = Provider<PrivacyLockService>((ref) {
  return PrivacyLockService();
});

final webDavSyncServiceProvider = Provider<WebDavSyncService>((ref) {
  return WebDavSyncService(ref.watch(backupServiceProvider));
});

// ==================== 隐私锁全局状态 ====================

class PrivacyLockState {
  final PrivacyLockConfig config;
  final bool isUnlocked;
  final bool showBackgroundShield;
  final bool loaded;

  const PrivacyLockState({
    this.config = const PrivacyLockConfig(),
    this.isUnlocked = true,
    this.showBackgroundShield = false,
    this.loaded = false,
  });

  bool get isAppLocked => loaded && config.enabled && config.scope == 'app' && !isUnlocked;
  bool get isDiaryLocked => loaded && config.enabled && config.scope == 'diary' && !isUnlocked;

  PrivacyLockState copyWith({
    PrivacyLockConfig? config,
    bool? isUnlocked,
    bool? showBackgroundShield,
    bool? loaded,
  }) {
    return PrivacyLockState(
      config: config ?? this.config,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      showBackgroundShield: showBackgroundShield ?? this.showBackgroundShield,
      loaded: loaded ?? this.loaded,
    );
  }
}

class PrivacyLockNotifier extends Notifier<PrivacyLockState> {
  DateTime? _backgroundedAt;

  @override
  PrivacyLockState build() {
    _loadInitial();
    return const PrivacyLockState();
  }

  Future<void> _loadInitial() async {
    final cfg = await ref.read(privacyLockServiceProvider).loadConfig();
    state = PrivacyLockState(
      config: cfg,
      isUnlocked: !cfg.enabled,
      showBackgroundShield: false,
      loaded: true,
    );
  }

  Future<void> updateConfig(PrivacyLockConfig newConfig) async {
    await ref.read(privacyLockServiceProvider).saveConfig(newConfig);
    state = state.copyWith(
      config: newConfig,
      isUnlocked: true, // 用户刚在设置页完成验证/修改，保持当前会话已解锁
      loaded: true,
    );
  }

  void markUnlocked() {
    _backgroundedAt = null;
    state = state.copyWith(isUnlocked: true, showBackgroundShield: false);
  }

  void onBackgrounded() {
    if (!state.config.enabled) return;
    _backgroundedAt ??= DateTime.now();
    if (state.config.backgroundShield) {
      state = state.copyWith(showBackgroundShield: true);
    }
  }

  void onResumed() {
    if (!state.config.enabled) return;
    bool shouldRelock = false;
    if (_backgroundedAt != null) {
      final elapsed = DateTime.now().difference(_backgroundedAt!).inSeconds;
      if (elapsed >= state.config.autoLockSeconds) {
        shouldRelock = true;
      }
      _backgroundedAt = null;
    }
    state = state.copyWith(
      showBackgroundShield: false,
      isUnlocked: shouldRelock ? false : state.isUnlocked,
    );
  }
}

final privacyLockProvider =
    NotifierProvider<PrivacyLockNotifier, PrivacyLockState>(PrivacyLockNotifier.new);

// ==================== 全局 UI 状态 Providers ====================

class CurrentTabNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void setTab(int index) => state = index;
}

final currentTabProvider = NotifierProvider<CurrentTabNotifier, int>(CurrentTabNotifier.new);

class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void setDate(DateTime date) => state = DateTime(date.year, date.month, date.day);
  void goToday() {
    final now = DateTime.now();
    state = DateTime(now.year, now.month, now.day);
  }

  void shiftDays(int delta) => state = state.add(Duration(days: delta));
}

final selectedDateProvider = NotifierProvider<SelectedDateNotifier, DateTime>(SelectedDateNotifier.new);

class CelebrationQueueNotifier extends Notifier<List<Achievement>> {
  @override
  List<Achievement> build() => const [];

  void enqueue(List<Achievement> items) {
    if (items.isEmpty) return;
    state = [...state, ...items];
  }

  void dismissFirst() {
    if (state.isEmpty) return;
    state = state.sublist(1);
  }
}

final celebrationQueueProvider =
    NotifierProvider<CelebrationQueueNotifier, List<Achievement>>(CelebrationQueueNotifier.new);

// ==================== 响应式数据库流 Providers ====================

final userSettingsProvider = StreamProvider<UserSetting>((ref) {
  return ref.watch(databaseProvider).watchSettings();
});

final tasksForDateProvider = StreamProvider.family<List<DailyTask>, String>((ref, dateKey) {
  return ref.watch(databaseProvider).watchTasksForDate(dateKey);
});

final allTasksProvider = StreamProvider<List<DailyTask>>((ref) {
  return ref.watch(databaseProvider).watchAllTasks();
});

final weeklyPlansProvider = StreamProvider.family<List<WeeklyPlan>, String>((ref, weekStartDate) {
  return ref.watch(databaseProvider).watchWeeklyPlans(weekStartDate);
});

final allWeeklyPlansProvider = StreamProvider<List<WeeklyPlan>>((ref) {
  return ref.watch(databaseProvider).watchAllWeeklyPlans();
});

final monthlyPlansProvider = StreamProvider.family<List<MonthlyPlan>, String>((ref, yearMonth) {
  return ref.watch(databaseProvider).watchMonthlyPlans(yearMonth);
});

final allMonthlyPlansProvider = StreamProvider<List<MonthlyPlan>>((ref) {
  return ref.watch(databaseProvider).watchAllMonthlyPlans();
});

final allHabitsProvider = StreamProvider<List<Habit>>((ref) {
  return ref.watch(databaseProvider).watchAllHabits();
});

final checkinsForDateProvider = StreamProvider.family<List<HabitCheckin>, String>((ref, dateKey) {
  return ref.watch(databaseProvider).watchCheckinsForDate(dateKey);
});

final allCheckinsProvider = StreamProvider<List<HabitCheckin>>((ref) {
  return ref.watch(databaseProvider).watchAllCheckins();
});

final journalForDateProvider = StreamProvider.family<DailyJournal?, String>((ref, dateKey) {
  return ref.watch(databaseProvider).watchJournalForDate(dateKey);
});

final allJournalsProvider = StreamProvider<List<DailyJournal>>((ref) {
  return ref.watch(databaseProvider).watchAllJournals();
});

final eventsForDateProvider = StreamProvider.family<List<SpecialEvent>, String>((ref, dateKey) {
  return ref.watch(databaseProvider).watchEventsForDate(dateKey);
});

final photosForDateProvider = StreamProvider.family<List<PhotoAttachment>, String>((ref, dateKey) {
  return ref.watch(databaseProvider).watchPhotosForDate(dateKey);
});

final allPhotosProvider = StreamProvider<List<PhotoAttachment>>((ref) {
  return ref.watch(databaseProvider).watchAllPhotos();
});

final allAchievementsProvider = StreamProvider<List<Achievement>>((ref) {
  return ref.watch(databaseProvider).watchAllAchievements();
});

// ==================== 联动辅助动作（防重复统计 & 自动同步周/月进度） ====================

final dayFlowControllerProvider = Provider<DayFlowController>((ref) {
  return DayFlowController(ref);
});

class DayFlowController {
  final Ref ref;

  DayFlowController(this.ref);

  AppDatabase get _db => ref.read(databaseProvider);
  AchievementService get _achievements => ref.read(achievementServiceProvider);
  NotificationService get _notifications => ref.read(notificationServiceProvider);

  /// 切换任务完成状态，并自动联动周/月目标进度与成就检测
  Future<void> toggleTaskCompleted(DailyTask task) async {
    final newStatus = task.status == 1 ? 0 : 1;
    await _db.setTaskStatus(task.id, newStatus);

    if (newStatus == 1) {
      await _notifications.cancelTaskReminder(task.id);
    } else {
      await _notifications.scheduleTaskReminder(task.copyWith(status: 0));
    }

    await _syncLinkedGoals(task.weeklyPlanId, task.monthlyPlanId);

    if (newStatus == 1) {
      final unlocked = await _achievements.evaluateAll(task.dateKey);
      ref.read(celebrationQueueProvider.notifier).enqueue(unlocked);
    }
  }

  /// 切换习惯今日打卡，并触发成就检测
  Future<bool> toggleHabitCheckin(Habit habit, String dateKey) async {
    final checked = await _db.toggleHabitCheckin(habit.id, dateKey);
    if (checked) {
      final unlocked = await _achievements.evaluateAll(dateKey);
      ref.read(celebrationQueueProvider.notifier).enqueue(unlocked);
    }
    return checked;
  }

  /// 根据底层唯一任务完成情况，自动更新关联的周目标与月目标完成状态
  Future<void> _syncLinkedGoals(int? weeklyPlanId, int? monthlyPlanId) async {
    int? targetMonthlyId = monthlyPlanId;

    if (weeklyPlanId != null) {
      final wp = await (_db.select(_db.weeklyPlans)..where((t) => t.id.equals(weeklyPlanId))).getSingleOrNull();
      if (wp != null) {
        targetMonthlyId ??= wp.monthlyPlanId;
        final childTasks = await (_db.select(_db.dailyTasks)
              ..where((t) => t.weeklyPlanId.equals(weeklyPlanId)))
            .get();
        if (childTasks.isNotEmpty) {
          final active = childTasks.where((t) => t.status != 2).toList();
          final allDone = active.isNotEmpty && active.every((t) => t.status == 1);
          if (wp.isCompleted != allDone) {
            await _db.updateWeeklyPlan(wp.copyWith(
              isCompleted: allDone,
              completedAt: Value(allDone ? DateTime.now() : null),
            ));
          }
        }
      }
    }

    if (targetMonthlyId != null) {
      final mp = await (_db.select(_db.monthlyPlans)..where((t) => t.id.equals(targetMonthlyId!))).getSingleOrNull();
      if (mp != null) {
        final linkedWeekly = await (_db.select(_db.weeklyPlans)
              ..where((t) => t.monthlyPlanId.equals(targetMonthlyId!)))
            .get();
        final weeklyIds = linkedWeekly.map((w) => w.id).toSet();

        final allTasks = await _db.select(_db.dailyTasks).get();
        // 去重收集属于该月目标的所有底层任务（直接关联或通过周目标间接关联）
        final uniqueTasks = allTasks.where((t) {
          return t.monthlyPlanId == targetMonthlyId ||
              (t.weeklyPlanId != null && weeklyIds.contains(t.weeklyPlanId));
        }).toList();

        if (uniqueTasks.isNotEmpty) {
          final active = uniqueTasks.where((t) => t.status != 2).toList();
          final allDone = active.isNotEmpty && active.every((t) => t.status == 1);
          if (mp.isCompleted != allDone) {
            await _db.updateMonthlyPlan(mp.copyWith(
              isCompleted: allDone,
              completedAt: Value(allDone ? DateTime.now() : null),
            ));
          }
        }
      }
    }
  }

  /// 手动切换没有子项的周目标或月目标
  Future<void> toggleWeeklyPlanManual(WeeklyPlan plan) async {
    final next = !plan.isCompleted;
    await _db.updateWeeklyPlan(plan.copyWith(
      isCompleted: next,
      completedAt: Value(next ? DateTime.now() : null),
    ));
    if (next) {
      final unlocked = await _achievements.evaluateAll(plan.weekStartDate);
      ref.read(celebrationQueueProvider.notifier).enqueue(unlocked);
    }
  }

  Future<void> toggleMonthlyPlanManual(MonthlyPlan plan) async {
    final next = !plan.isCompleted;
    await _db.updateMonthlyPlan(plan.copyWith(
      isCompleted: next,
      completedAt: Value(next ? DateTime.now() : null),
    ));
    if (next) {
      final dateKey = '${plan.yearMonth}-01';
      final unlocked = await _achievements.evaluateAll(dateKey);
      ref.read(celebrationQueueProvider.notifier).enqueue(unlocked);
    }
  }

  /// 将某周所有未完成任务一键顺延至下一周对应日期
  Future<int> rolloverUnfinishedWeekTasks(DateTime weekStart) async {
    final startKey = DayFlowDateUtils.toDateKey(weekStart);
    final endKey = DayFlowDateUtils.toDateKey(weekStart.add(const Duration(days: 6)));
    final tasks = await (_db.select(_db.dailyTasks)
          ..where((t) =>
              t.dateKey.isBiggerOrEqualValue(startKey) &
              t.dateKey.isSmallerOrEqualValue(endKey) &
              t.status.equals(0)))
        .get();

    for (final t in tasks) {
      final nextDate = DayFlowDateUtils.fromDateKey(t.dateKey).add(const Duration(days: 7));
      await _db.postponeTask(t.id, DayFlowDateUtils.toDateKey(nextDate));
    }
    return tasks.length;
  }
}
