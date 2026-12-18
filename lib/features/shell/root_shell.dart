import 'dart:async';

import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/core/widgets/celebration_overlay.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/data/services/notification_service.dart';
import 'package:dayflow/features/daily_plan/daily_plan_screen.dart';
import 'package:dayflow/features/daily_plan/task_editor_sheet.dart';
import 'package:dayflow/features/habits/habits_screen.dart';
import 'package:dayflow/features/journal/journal_screen.dart';
import 'package:dayflow/features/plans/plans_screen.dart';
import 'package:dayflow/features/profile/profile_screen.dart';
import 'package:dayflow/features/security/pin_lock_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class RootShell extends ConsumerStatefulWidget {
  const RootShell({super.key});

  @override
  ConsumerState<RootShell> createState() => _RootShellState();
}

class _RootShellState extends ConsumerState<RootShell> with WidgetsBindingObserver {
  StreamSubscription<NotificationTapEvent>? _notifSub;
  StreamSubscription<String>? _widgetActionSub;
  bool _showingDialog = false;

  static const _pages = [
    DailyPlanScreen(),
    PlansScreen(),
    HabitsScreen(),
    JournalScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initNotifications();
    _initWidgetSync();
  }

  Future<void> _initWidgetSync() async {
    final widgetSync = ref.read(widgetSyncServiceProvider);
    widgetSync.initialize();
    _widgetActionSub = widgetSync.onWidgetAction.listen(_handleWidgetAction);

    final initialAction = await widgetSync.consumeInitialAction();
    if (initialAction != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleWidgetAction(initialAction));
    }
    await widgetSync.refreshWidgets();
  }

  void _handleWidgetAction(String action) {
    if (!mounted) return;
    if (action == 'new_task') {
      ref.read(selectedDateProvider.notifier).goToday();
      ref.read(currentTabProvider.notifier).setTab(0);
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => TaskEditorSheet(dateKey: DayFlowDateUtils.todayKey()),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      ref.read(privacyLockProvider.notifier).onBackgrounded();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(privacyLockProvider.notifier).onResumed();
      // 若用户在桌面小组件直接完成了打卡，切回 APP 时立即触发 Drift 流刷新
      final db = ref.read(databaseProvider);
      db.markTablesUpdated([db.dailyTasks, db.habitCheckins]);
      ref.read(widgetSyncServiceProvider).refreshWidgets();
    }
  }

  Future<void> _initNotifications() async {
    final notif = ref.read(notificationServiceProvider);
    await notif.initialize();

    // 启动时同步所有活跃习惯的定时提醒，确保重启或首次安装后闹钟生效
    final habits = await ref.read(databaseProvider).getAllHabits();
    await notif.syncAllHabitReminders(habits);

    _notifSub = notif.onNotificationTap.listen(_handleNotificationEvent);
  }

  Future<void> _handleNotificationEvent(NotificationTapEvent event) async {
    final payload = event.payload;
    final db = ref.read(databaseProvider);
    final controller = ref.read(dayFlowControllerProvider);

    if (payload.startsWith('habit:')) {
      final habitId = int.tryParse(payload.split(':')[1]);
      if (habitId == null) return;
      final habit = await (db.select(db.habits)..where((t) => t.id.equals(habitId))).getSingleOrNull();
      if (habit == null) return;

      if (event.actionId == 'action_checkin') {
        await controller.toggleHabitCheckin(habit, DayFlowDateUtils.todayKey());
      } else if (event.actionId == 'action_snooze') {
        await ref.read(notificationServiceProvider).scheduleSnooze(
              id: habit.id,
              title: '习惯提醒 · ${habit.name}',
              body: habit.description.isNotEmpty ? habit.description : '该完成「${habit.name}」啦！',
              minutes: habit.snoozeMinutes,
              payload: payload,
            );
      } else {
        ref.read(currentTabProvider.notifier).setTab(2); // 跳转到打卡页
      }
    } else if (payload.startsWith('task:')) {
      final parts = payload.split(':');
      final taskId = int.tryParse(parts[1]);
      if (taskId == null) return;
      final task = await (db.select(db.dailyTasks)..where((t) => t.id.equals(taskId))).getSingleOrNull();
      if (task == null) return;

      if (event.actionId == 'action_complete_task') {
        if (task.status != 1) await controller.toggleTaskCompleted(task);
      } else if (event.actionId == 'action_snooze_task') {
        await ref.read(notificationServiceProvider).scheduleSnooze(
              id: 50000 + task.id,
              title: '任务提醒 · ${task.title}',
              body: task.description.isNotEmpty ? task.description : '别忘了完成这项任务！',
              minutes: 10,
              payload: payload,
            );
      } else {
        ref.read(selectedDateProvider.notifier).setDate(DayFlowDateUtils.fromDateKey(task.dateKey));
        ref.read(currentTabProvider.notifier).setTab(0); // 跳转到首页对应日期
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notifSub?.cancel();
    _widgetActionSub?.cancel();
    super.dispose();
  }

  Future<void> _drainCelebrationQueue(List<Achievement> queue) async {
    if (_showingDialog || queue.isEmpty || !mounted) return;

    final settings = ref.read(userSettingsProvider).value;
    final quietMode = settings?.quietMode ?? false;
    final animationsEnabled = settings?.animationsEnabled ?? true;

    if (quietMode) {
      // 安静模式不弹窗打扰，直接静默出队
      ref.read(celebrationQueueProvider.notifier).dismissFirst();
      return;
    }

    _showingDialog = true;
    final first = queue.first;
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => CelebrationDialog(
        achievement: first,
        playAnimation: animationsEnabled,
      ),
    );
    _showingDialog = false;
    if (mounted) {
      ref.read(celebrationQueueProvider.notifier).dismissFirst();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTab = ref.watch(currentTabProvider);
    final lockState = ref.watch(privacyLockProvider);
    final lockService = ref.watch(privacyLockServiceProvider);

    // 监听任务、习惯或打卡变动，实时同步刷新桌面小组件
    ref.listen(allTasksProvider, (_, __) => ref.read(widgetSyncServiceProvider).refreshWidgets());
    ref.listen(allHabitsProvider, (_, __) => ref.read(widgetSyncServiceProvider).refreshWidgets());
    ref.listen(allCheckinsProvider, (_, __) => ref.read(widgetSyncServiceProvider).refreshWidgets());

    ref.listen<List<Achievement>>(celebrationQueueProvider, (_, next) {
      if (next.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _drainCelebrationQueue(next));
      }
    });

    final tabPages = [
      _pages[0],
      _pages[1],
      _pages[2],
      lockState.isDiaryLocked
          ? PinLockView(
              key: const ValueKey('diary_lock'),
              title: '私密手账已锁定',
              subtitle: '请验证指纹/面容或输入 4 位 PIN 码查看日记',
              allowBiometric: lockState.config.biometricEnabled,
              service: lockService,
              onUnlocked: () => ref.read(privacyLockProvider.notifier).markUnlocked(),
            )
          : _pages[3],
      _pages[4],
    ];

    return Stack(
      children: [
        Scaffold(
          body: IndexedStack(
            index: currentTab,
            children: tabPages,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: currentTab,
            onDestinationSelected: (idx) => ref.read(currentTabProvider.notifier).setTab(idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.today_outlined),
                selectedIcon: Icon(Icons.today_rounded),
                label: '首页',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: '计划',
              ),
              NavigationDestination(
                icon: Icon(Icons.check_circle_outline_rounded),
                selectedIcon: Icon(Icons.check_circle_rounded),
                label: '打卡',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book_rounded),
                label: '日记',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: '我的',
              ),
            ],
          ),
        ),
        if (lockState.isAppLocked)
          Positioned.fill(
            child: PinLockView(
              key: const ValueKey('app_lock'),
              title: 'DayFlow 已锁定',
              subtitle: '请验证指纹/面容或输入 4 位 PIN 码进入应用',
              allowBiometric: lockState.config.biometricEnabled,
              service: lockService,
              onUnlocked: () => ref.read(privacyLockProvider.notifier).markUnlocked(),
            ),
          ),
        if (lockState.showBackgroundShield)
          const Positioned.fill(child: BackgroundPrivacyShield()),
      ],
    );
  }
}
