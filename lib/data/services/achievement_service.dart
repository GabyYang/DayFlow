import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';

/// 成就检测与解锁服务
class AchievementService {
  final AppDatabase db;

  AchievementService(this.db);

  /// 每次完成任务或打卡后调用，返回本次新解锁的所有成就（用于触发轻量庆祝动画）
  Future<List<Achievement>> evaluateAll(String dateKey) async {
    final newlyUnlocked = <Achievement>[];

    // 1. 检查每日全部计划达成（当日至少有 1 项任务或习惯，且全部完成）
    final daily = await _checkDailyAchievement(dateKey);
    if (daily != null) newlyUnlocked.add(daily);

    // 2. 检查本周目标达成
    final dt = DayFlowDateUtils.fromDateKey(dateKey);
    final weekStart = DayFlowDateUtils.weekStartKey(dt);
    final weekly = await _checkWeeklyAchievement(weekStart);
    if (weekly != null) newlyUnlocked.add(weekly);

    // 3. 检查本月目标达成
    final ym = DayFlowDateUtils.toYearMonth(dt);
    final monthly = await _checkMonthlyAchievement(ym);
    if (monthly != null) newlyUnlocked.add(monthly);

    // 4. 检查连续打卡成就（7 天 / 30 天）
    final streaks = await _checkStreakAchievements();
    newlyUnlocked.addAll(streaks);

    // 5. 检查累计任务数成就（10 / 50 / 100）
    final milestones = await _checkTaskCountMilestones();
    newlyUnlocked.addAll(milestones);

    return newlyUnlocked;
  }

  Future<Achievement?> _checkDailyAchievement(String dateKey) async {
    final tasks = await db.getTasksForDate(dateKey);
    final activeTasks = tasks.where((t) => t.status != 2).toList(); // 排除已跳过
    final allHabits = await db.getAllHabits();
    final dt = DayFlowDateUtils.fromDateKey(dateKey);
    final dueHabits = allHabits
        .where((h) => !h.isPaused && DayFlowDateUtils.isHabitDueOnDate(h.repeatType, h.repeatDays, dt))
        .toList();

    if (activeTasks.isEmpty && dueHabits.isEmpty) return null;

    final allTasksDone = activeTasks.every((t) => t.status == 1);
    if (!allTasksDone) return null;

    final checkins = await (db.select(db.habitCheckins)..where((t) => t.dateKey.equals(dateKey))).get();
    final checkedIds = checkins.map((c) => c.habitId).toSet();
    final allHabitsDone = dueHabits.every((h) => checkedIds.contains(h.id));
    if (!allHabitsDone) return null;

    return db.unlockAchievement(
      code: 'daily_$dateKey',
      category: 'daily',
      title: 'Daily Achievement · 完美一天',
      description: '你在 $dateKey 完成了全部计划与习惯打卡，为你点赞！',
      iconName: 'wb_sunny',
    );
  }

  Future<Achievement?> _checkWeeklyAchievement(String weekStart) async {
    final plans = await (db.select(db.weeklyPlans)..where((t) => t.weekStartDate.equals(weekStart))).get();
    if (plans.isEmpty) return null;

    final allCompleted = plans.every((p) => p.isCompleted);
    if (!allCompleted) return null;

    return db.unlockAchievement(
      code: 'weekly_$weekStart',
      category: 'weekly',
      title: 'Weekly Congratulations · 周目标达成',
      description: '你圆满完成了 $weekStart 所在周的全部核心目标！',
      iconName: 'emoji_events',
    );
  }

  Future<Achievement?> _checkMonthlyAchievement(String yearMonth) async {
    final plans = await (db.select(db.monthlyPlans)..where((t) => t.yearMonth.equals(yearMonth))).get();
    if (plans.isEmpty) return null;

    final allCompleted = plans.every((p) => p.isCompleted);
    if (!allCompleted) return null;

    return db.unlockAchievement(
      code: 'monthly_$yearMonth',
      category: 'monthly',
      title: 'Monthly Achievement · 月度大师',
      description: '恭喜你完成了 $yearMonth 的全部月度核心目标，见证非凡成长！',
      iconName: 'workspace_premium',
    );
  }

  Future<List<Achievement>> _checkStreakAchievements() async {
    final result = <Achievement>[];
    final maxStreak = await computeBestCurrentStreak();

    if (maxStreak >= 7) {
      final a = await db.unlockAchievement(
        code: 'streak_7',
        category: 'streak',
        title: '七日坚持 · 习惯初成',
        description: '连续 7 天完成习惯打卡，好习惯正在扎根！',
        iconName: 'local_fire_department',
      );
      if (a != null) result.add(a);
    }

    if (maxStreak >= 30) {
      final a = await db.unlockAchievement(
        code: 'streak_30',
        category: 'streak',
        title: '三十日徽章 · 长期主义者',
        description: '连续 30 天坚持习惯打卡，解锁专属长期成长徽章！',
        iconName: 'military_tech',
      );
      if (a != null) result.add(a);
    }
    return result;
  }

  Future<List<Achievement>> _checkTaskCountMilestones() async {
    final result = <Achievement>[];
    final completed = await (db.select(db.dailyTasks)..where((t) => t.status.equals(1))).get();
    final count = completed.length;

    const thresholds = [
      (10, 'tasks_10', '初露锋芒 · 完成 10 项任务', '已经踏出高效执行的第一步！'),
      (50, 'tasks_50', '步履不停 · 完成 50 项任务', '累计完成 50 项每日任务，行动力满满！'),
      (100, 'tasks_100', '百战成章 · 完成 100 项任务', '累计完成 100 项每日任务，成就更好的自己！'),
    ];

    for (final item in thresholds) {
      if (count >= item.$1) {
        final a = await db.unlockAchievement(
          code: item.$2,
          category: 'milestone',
          title: item.$3,
          description: item.$4,
          iconName: 'verified',
        );
        if (a != null) result.add(a);
      }
    }
    return result;
  }

  /// 计算单个习惯的当前连续打卡天数
  static int calculateHabitStreak(Habit habit, Set<String> checkedDateKeys) {
    int streak = 0;
    var cursor = DateTime.now();
    // 如果今天尚未打卡，从昨天开始往前算，避免白天断连误判
    if (!checkedDateKeys.contains(DayFlowDateUtils.toDateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }

    for (int i = 0; i < 365; i++) {
      final isDue = DayFlowDateUtils.isHabitDueOnDate(habit.repeatType, habit.repeatDays, cursor);
      if (!isDue) {
        cursor = cursor.subtract(const Duration(days: 1));
        continue;
      }
      final key = DayFlowDateUtils.toDateKey(cursor);
      if (checkedDateKeys.contains(key)) {
        streak++;
        cursor = cursor.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return streak;
  }

  Future<int> computeBestCurrentStreak() async {
    final allHabits = await db.getAllHabits();
    final allCheckins = await db.select(db.habitCheckins).get();
    final byHabit = <int, Set<String>>{};
    for (final c in allCheckins) {
      byHabit.putIfAbsent(c.habitId, () => <String>{}).add(c.dateKey);
    }
    int best = 0;
    for (final h in allHabits) {
      final s = calculateHabitStreak(h, byHabit[h.id] ?? {});
      if (s > best) best = s;
    }
    return best;
  }
}
