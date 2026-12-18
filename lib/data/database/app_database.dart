import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_sqflite/drift_sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;

part 'app_database.g.dart';

/// 1. 用户设置表
class UserSettings extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get userName => text().withDefault(const Constant('DayFlow 用户'))();
  TextColumn get themeMode => text().withDefault(const Constant('system'))(); // system, light, dark
  BoolColumn get quietMode => boolean().withDefault(const Constant(false))();
  BoolColumn get animationsEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get defaultSnoozeMinutes => integer().withDefault(const Constant(10))();
  IntColumn get dailySummaryHour => integer().withDefault(const Constant(22))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 2. 月计划表
class MonthlyPlans extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get yearMonth => text()(); // YYYY-MM
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get deadline => text().nullable()(); // YYYY-MM-DD
  IntColumn get colorHex => integer().withDefault(const Constant(0xFF4F8A6B))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// 3. 周计划表
class WeeklyPlans extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get weekStartDate => text()(); // 周一日期 YYYY-MM-DD
  IntColumn get monthlyPlanId => integer().nullable().references(MonthlyPlans, #id, onDelete: KeyAction.setNull)();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get colorHex => integer().withDefault(const Constant(0xFFD97B59))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// 4. 每日任务表
/// status: 0=待完成, 1=已完成, 2=已跳过, 3=已延期
class DailyTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get dateKey => text()(); // YYYY-MM-DD
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get scheduledTime => text().nullable()(); // HH:mm，null 表示灵活/全天任务
  IntColumn get priority => integer().withDefault(const Constant(1))(); // 0=低, 1=中, 2=高
  IntColumn get status => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isAdHoc => boolean().withDefault(const Constant(false))(); // 是否临时新增任务
  IntColumn get weeklyPlanId => integer().nullable().references(WeeklyPlans, #id, onDelete: KeyAction.setNull)();
  IntColumn get monthlyPlanId => integer().nullable().references(MonthlyPlans, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// 5. 习惯设置表
class Habits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get iconCode => integer().withDefault(const Constant(0xe15b))();
  IntColumn get colorHex => integer().withDefault(const Constant(0xFF4F8A6B))();
  TextColumn get reminderTime => text()(); // HH:mm
  TextColumn get repeatType => text().withDefault(const Constant('daily'))(); // daily, weekdays, weekly, custom
  TextColumn get repeatDays => text().withDefault(const Constant('1,2,3,4,5,6,7'))();
  BoolColumn get reminderEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get snoozeMinutes => integer().withDefault(const Constant(10))();
  BoolColumn get isPaused => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// 6. 习惯打卡记录表
@TableIndex(name: 'idx_habit_checkin_unique', columns: {#habitId, #dateKey}, unique: true)
class HabitCheckins extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId => integer().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get dateKey => text()(); // YYYY-MM-DD
  DateTimeColumn get checkedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get note => text().withDefault(const Constant(''))();
}

/// 7. 每日日记表
class DailyJournals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get dateKey => text().unique()(); // YYYY-MM-DD
  TextColumn get mood => text().withDefault(const Constant('calm'))(); // happy, calm, fulfilled, tired, anxious, excited
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get gains => text().withDefault(const Constant(''))(); // 今日收获
  TextColumn get reflection => text().withDefault(const Constant(''))(); // 今日反思
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// 8. 特殊事件表
class SpecialEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get journalId => integer().references(DailyJournals, #id, onDelete: KeyAction.cascade)();
  TextColumn get dateKey => text()(); // YYYY-MM-DD
  TextColumn get eventTime => text()(); // HH:mm
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// 9. 照片附件表
class PhotoAttachments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get journalId => integer().references(DailyJournals, #id, onDelete: KeyAction.cascade)();
  TextColumn get dateKey => text()(); // YYYY-MM-DD
  TextColumn get relativePath => text()(); // photos/YYYY/MM/DD/<uuid>.jpg
  TextColumn get caption => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// 10. 成就记录表
class Achievements extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get code => text().unique()();
  TextColumn get category => text()(); // daily, weekly, monthly, streak, milestone
  TextColumn get title => text()();
  TextColumn get description => text()();
  TextColumn get iconName => text().withDefault(const Constant('star'))();
  DateTimeColumn get unlockedAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: [
  UserSettings,
  MonthlyPlans,
  WeeklyPlans,
  DailyTasks,
  Habits,
  HabitCheckins,
  DailyJournals,
  SpecialEvents,
  PhotoAttachments,
  Achievements,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _seedInitialData();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<void> _seedInitialData() async {
    await into(userSettings).insertOnConflictUpdate(
      const UserSettingsCompanion(id: Value(1)),
    );

    // 预置用户常用的日常习惯模板，开箱即用，用户可随时编辑、暂停或删除
    final defaultHabits = [
      HabitsCompanion.insert(
        name: '起床',
        description: const Value('喝一杯温水，开启清醒的一天'),
        reminderTime: '08:30',
        colorHex: const Value(0xFFD9A04C),
        sortOrder: const Value(0),
      ),
      HabitsCompanion.insert(
        name: '晨间运动',
        description: const Value('拉伸或慢跑 20 分钟'),
        reminderTime: '09:00',
        colorHex: const Value(0xFF4F8A6B),
        sortOrder: const Value(1),
      ),
      HabitsCompanion.insert(
        name: '开始学习',
        description: const Value('专注核心目标学习'),
        reminderTime: '09:30',
        colorHex: const Value(0xFF5C85A6),
        sortOrder: const Value(2),
      ),
      HabitsCompanion.insert(
        name: '午餐',
        description: const Value('按时吃饭，短暂放松'),
        reminderTime: '12:00',
        colorHex: const Value(0xFFD97B59),
        sortOrder: const Value(3),
      ),
      HabitsCompanion.insert(
        name: '阅读',
        description: const Value('睡前或晚间阅读 30 分钟'),
        reminderTime: '20:00',
        colorHex: const Value(0xFF8C7AA9),
        sortOrder: const Value(4),
      ),
      HabitsCompanion.insert(
        name: '睡前复盘',
        description: const Value('记录今日收获与日记'),
        reminderTime: '22:30',
        colorHex: const Value(0xFF4F8A6B),
        sortOrder: const Value(5),
      ),
      HabitsCompanion.insert(
        name: '准备睡觉',
        description: const Value('放下手机，保持规律作息'),
        reminderTime: '23:00',
        colorHex: const Value(0xFF5C85A6),
        sortOrder: const Value(6),
      ),
    ];

    for (final h in defaultHabits) {
      await into(habits).insert(h);
    }
  }

  /// 获取数据库文件路径（供备份/恢复使用）
  static Future<File> getDatabaseFile() async {
    final dbDir = await sqflite.getDatabasesPath();
    return File(p.join(dbDir, 'dayflow.sqlite'));
  }

  // ==================== User Settings ====================
  Stream<UserSetting> watchSettings() {
    return (select(userSettings)..where((t) => t.id.equals(1))).watchSingle();
  }

  Future<UserSetting> getSettings() async {
    final existing = await (select(userSettings)..where((t) => t.id.equals(1))).getSingleOrNull();
    if (existing != null) return existing;
    await into(userSettings).insertOnConflictUpdate(const UserSettingsCompanion(id: Value(1)));
    return (select(userSettings)..where((t) => t.id.equals(1))).getSingle();
  }

  Future<void> updateSettings(UserSettingsCompanion companion) async {
    await (update(userSettings)..where((t) => t.id.equals(1))).write(companion);
  }

  // ==================== Daily Tasks ====================
  Stream<List<DailyTask>> watchTasksForDate(String dateKey) {
    return (select(dailyTasks)
          ..where((t) => t.dateKey.equals(dateKey))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Future<List<DailyTask>> getTasksForDate(String dateKey) {
    return (select(dailyTasks)
          ..where((t) => t.dateKey.equals(dateKey))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  Stream<List<DailyTask>> watchTasksInDateRange(String startDate, String endDate) {
    return (select(dailyTasks)
          ..where((t) => t.dateKey.isBiggerOrEqualValue(startDate) & t.dateKey.isSmallerOrEqualValue(endDate))
          ..orderBy([(t) => OrderingTerm.asc(t.dateKey), (t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<DailyTask>> watchAllTasks() {
    return (select(dailyTasks)..orderBy([(t) => OrderingTerm.desc(t.dateKey)])).watch();
  }

  Future<int> insertTask(DailyTasksCompanion entry) => into(dailyTasks).insert(entry);

  Future<bool> updateTask(DailyTask task) => update(dailyTasks).replace(task);

  Future<int> deleteTaskById(int id) => (delete(dailyTasks)..where((t) => t.id.equals(id))).go();

  Future<void> setTaskStatus(int id, int status) async {
    await (update(dailyTasks)..where((t) => t.id.equals(id))).write(
      DailyTasksCompanion(
        status: Value(status),
        completedAt: Value(status == 1 ? DateTime.now() : null),
      ),
    );
  }

  Future<void> postponeTask(int id, String newDateKey) async {
    await (update(dailyTasks)..where((t) => t.id.equals(id))).write(
      DailyTasksCompanion(
        dateKey: Value(newDateKey),
        status: const Value(0),
        completedAt: const Value(null),
      ),
    );
  }

  Future<void> updateTaskSortOrders(List<DailyTask> ordered) async {
    await batch((b) {
      for (var i = 0; i < ordered.length; i++) {
        b.update(
          dailyTasks,
          DailyTasksCompanion(sortOrder: Value(i)),
          where: (t) => t.id.equals(ordered[i].id),
        );
      }
    });
  }

  // ==================== Weekly Plans ====================
  Stream<List<WeeklyPlan>> watchWeeklyPlans(String weekStartDate) {
    return (select(weeklyPlans)
          ..where((t) => t.weekStartDate.equals(weekStartDate))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Stream<List<WeeklyPlan>> watchAllWeeklyPlans() => select(weeklyPlans).watch();

  Future<int> insertWeeklyPlan(WeeklyPlansCompanion entry) => into(weeklyPlans).insert(entry);

  Future<bool> updateWeeklyPlan(WeeklyPlan plan) => update(weeklyPlans).replace(plan);

  Future<int> deleteWeeklyPlanById(int id) => (delete(weeklyPlans)..where((t) => t.id.equals(id))).go();

  // ==================== Monthly Plans ====================
  Stream<List<MonthlyPlan>> watchMonthlyPlans(String yearMonth) {
    return (select(monthlyPlans)
          ..where((t) => t.yearMonth.equals(yearMonth))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Stream<List<MonthlyPlan>> watchAllMonthlyPlans() => select(monthlyPlans).watch();

  Future<int> insertMonthlyPlan(MonthlyPlansCompanion entry) => into(monthlyPlans).insert(entry);

  Future<bool> updateMonthlyPlan(MonthlyPlan plan) => update(monthlyPlans).replace(plan);

  Future<int> deleteMonthlyPlanById(int id) => (delete(monthlyPlans)..where((t) => t.id.equals(id))).go();

  // ==================== Habits & Checkins ====================
  Stream<List<Habit>> watchAllHabits() {
    return (select(habits)..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)])).watch();
  }

  Future<List<Habit>> getAllHabits() {
    return (select(habits)..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)])).get();
  }

  Future<int> insertHabit(HabitsCompanion entry) => into(habits).insert(entry);

  Future<bool> updateHabit(Habit habit) => update(habits).replace(habit);

  Future<int> deleteHabitById(int id) => (delete(habits)..where((t) => t.id.equals(id))).go();

  Stream<List<HabitCheckin>> watchCheckinsForDate(String dateKey) {
    return (select(habitCheckins)..where((t) => t.dateKey.equals(dateKey))).watch();
  }

  Stream<List<HabitCheckin>> watchCheckinsForHabit(int habitId) {
    return (select(habitCheckins)
          ..where((t) => t.habitId.equals(habitId))
          ..orderBy([(t) => OrderingTerm.desc(t.dateKey)]))
        .watch();
  }

  Stream<List<HabitCheckin>> watchAllCheckins() => select(habitCheckins).watch();

  Future<bool> toggleHabitCheckin(int habitId, String dateKey) async {
    final existing = await (select(habitCheckins)
          ..where((t) => t.habitId.equals(habitId) & t.dateKey.equals(dateKey)))
        .getSingleOrNull();
    if (existing != null) {
      await (delete(habitCheckins)..where((t) => t.id.equals(existing.id))).go();
      return false;
    } else {
      await into(habitCheckins).insert(
        HabitCheckinsCompanion.insert(
          habitId: habitId,
          dateKey: dateKey,
          checkedAt: Value(DateTime.now()),
        ),
      );
      return true;
    }
  }

  // ==================== Journals, Special Events & Photos ====================
  Future<DailyJournal> getOrCreateJournal(String dateKey) async {
    final existing = await (select(dailyJournals)..where((t) => t.dateKey.equals(dateKey))).getSingleOrNull();
    if (existing != null) return existing;
    final id = await into(dailyJournals).insert(DailyJournalsCompanion.insert(dateKey: dateKey));
    return (select(dailyJournals)..where((t) => t.id.equals(id))).getSingle();
  }

  Stream<DailyJournal?> watchJournalForDate(String dateKey) {
    return (select(dailyJournals)..where((t) => t.dateKey.equals(dateKey))).watchSingleOrNull();
  }

  Stream<List<DailyJournal>> watchAllJournals() {
    return (select(dailyJournals)..orderBy([(t) => OrderingTerm.desc(t.dateKey)])).watch();
  }

  Future<void> updateJournal(DailyJournalsCompanion entry, int id) async {
    await (update(dailyJournals)..where((t) => t.id.equals(id))).write(
      entry.copyWith(updatedAt: Value(DateTime.now())),
    );
  }

  Future<int> deleteJournalById(int id) => (delete(dailyJournals)..where((t) => t.id.equals(id))).go();

  Stream<List<SpecialEvent>> watchEventsForDate(String dateKey) {
    return (select(specialEvents)
          ..where((t) => t.dateKey.equals(dateKey))
          ..orderBy([(t) => OrderingTerm.asc(t.eventTime)]))
        .watch();
  }

  Future<int> insertSpecialEvent(SpecialEventsCompanion entry) => into(specialEvents).insert(entry);

  Future<int> deleteSpecialEventById(int id) => (delete(specialEvents)..where((t) => t.id.equals(id))).go();

  Stream<List<PhotoAttachment>> watchPhotosForDate(String dateKey) {
    return (select(photoAttachments)
          ..where((t) => t.dateKey.equals(dateKey))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Stream<List<PhotoAttachment>> watchAllPhotos() {
    return (select(photoAttachments)
          ..orderBy([(t) => OrderingTerm.desc(t.dateKey), (t) => OrderingTerm.desc(t.id)]))
        .watch();
  }

  Future<List<PhotoAttachment>> getPhotosForJournal(int journalId) {
    return (select(photoAttachments)..where((t) => t.journalId.equals(journalId))).get();
  }

  Future<int> insertPhotoAttachment(PhotoAttachmentsCompanion entry) => into(photoAttachments).insert(entry);

  Future<void> updatePhotoCaption(int id, String caption) async {
    await (update(photoAttachments)..where((t) => t.id.equals(id))).write(
      PhotoAttachmentsCompanion(caption: Value(caption)),
    );
  }

  Future<int> deletePhotoAttachmentById(int id) => (delete(photoAttachments)..where((t) => t.id.equals(id))).go();

  // ==================== Achievements ====================
  Stream<List<Achievement>> watchAllAchievements() {
    return (select(achievements)..orderBy([(t) => OrderingTerm.desc(t.unlockedAt)])).watch();
  }

  Future<bool> hasAchievement(String code) async {
    final row = await (select(achievements)..where((t) => t.code.equals(code))).getSingleOrNull();
    return row != null;
  }

  Future<Achievement?> unlockAchievement({
    required String code,
    required String category,
    required String title,
    required String description,
    String iconName = 'star',
  }) async {
    final exists = await hasAchievement(code);
    if (exists) return null;
    final id = await into(achievements).insert(
      AchievementsCompanion.insert(
        code: code,
        category: category,
        title: title,
        description: description,
        iconName: Value(iconName),
        unlockedAt: Value(DateTime.now()),
      ),
    );
    return (select(achievements)..where((t) => t.id.equals(id))).getSingle();
  }
}

QueryExecutor _openConnection() {
  return SqfliteQueryExecutor.inDatabaseFolder(
    path: 'dayflow.sqlite',
    singleInstance: true,
  );
}
