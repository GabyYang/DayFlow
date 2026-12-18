package com.dayflow.dayflow

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

class DayFlowWidgetMediumProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val snapshot = WidgetDataHelper.loadSnapshot(context)
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId, snapshot)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_TOGGLE_TASK -> {
                val taskId = intent.getIntExtra(EXTRA_ITEM_ID, -1)
                if (taskId > 0) {
                    WidgetDataHelper.completeTask(context, taskId)
                    refreshAllWidgets(context)
                }
            }
            ACTION_TOGGLE_HABIT -> {
                val habitId = intent.getIntExtra(EXTRA_ITEM_ID, -1)
                if (habitId > 0) {
                    WidgetDataHelper.checkInHabitToday(context, habitId)
                    refreshAllWidgets(context)
                }
            }
            ACTION_REFRESH -> {
                refreshAllWidgets(context)
            }
        }
    }

    companion object {
        const val ACTION_TOGGLE_TASK = "com.dayflow.dayflow.ACTION_WIDGET_TOGGLE_TASK"
        const val ACTION_TOGGLE_HABIT = "com.dayflow.dayflow.ACTION_WIDGET_TOGGLE_HABIT"
        const val ACTION_REFRESH = "com.dayflow.dayflow.ACTION_WIDGET_REFRESH"
        const val EXTRA_ITEM_ID = "extra_item_id"

        private val rowIds = intArrayOf(R.id.item_row_0, R.id.item_row_1, R.id.item_row_2, R.id.item_row_3)
        private val timeIds = intArrayOf(R.id.item_time_0, R.id.item_time_1, R.id.item_time_2, R.id.item_time_3)
        private val titleIds = intArrayOf(R.id.item_title_0, R.id.item_title_1, R.id.item_title_2, R.id.item_title_3)
        private val tagIds = intArrayOf(R.id.item_tag_0, R.id.item_tag_1, R.id.item_tag_2, R.id.item_tag_3)

        fun refreshAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val snapshot = WidgetDataHelper.loadSnapshot(context)

            val mediumIds = manager.getAppWidgetIds(
                ComponentName(context, DayFlowWidgetMediumProvider::class.java)
            )
            for (id in mediumIds) {
                updateWidget(context, manager, id, snapshot)
            }

            val smallIds = manager.getAppWidgetIds(
                ComponentName(context, DayFlowWidgetSmallProvider::class.java)
            )
            for (id in smallIds) {
                DayFlowWidgetSmallProvider.updateWidget(context, manager, id, snapshot)
            }
        }

        fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            snapshot: WidgetSnapshot
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_dayflow_medium)

            views.setTextViewText(R.id.tv_date, "DayFlow · ${snapshot.dateTitle}")
            views.setTextViewText(R.id.tv_subtitle, "🔥 连续打卡 ${snapshot.bestStreak} 天")
            views.setTextViewText(
                R.id.tv_task_progress,
                "任务 ${snapshot.doneTasks}/${snapshot.totalTasks} (${snapshot.taskPercent}%)"
            )
            views.setProgressBar(R.id.pb_tasks, 100, snapshot.taskPercent, false)
            views.setTextViewText(
                R.id.tv_habit_progress,
                "习惯 ${snapshot.doneHabits}/${snapshot.totalHabits} (${snapshot.habitPercent}%)"
            )
            views.setProgressBar(R.id.pb_habits, 100, snapshot.habitPercent, false)

            // 点击顶部打开首页
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPending = PendingIntent.getActivity(
                context,
                1001,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_header, openPending)

            // 点击 + 直接打开新建任务面板
            val addIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(MainActivity.EXTRA_WIDGET_ACTION, "new_task")
            }
            val addPending = PendingIntent.getActivity(
                context,
                1002,
                addIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.btn_add_task, addPending)

            // 手动刷新按钮
            val refreshIntent = Intent(context, DayFlowWidgetMediumProvider::class.java).apply {
                action = ACTION_REFRESH
            }
            val refreshPending = PendingIntent.getBroadcast(
                context,
                1003,
                refreshIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.btn_refresh, refreshPending)

            // 填充最多 4 条待办/习惯
            if (snapshot.upcomingItems.isEmpty()) {
                val allEmpty = snapshot.totalTasks == 0 && snapshot.totalHabits == 0
                views.setTextViewText(
                    R.id.tv_empty_done,
                    if (allEmpty) "今天还没有待办，点右上角 + 开始规划吧" else "✨ 今日计划与习惯已全部达成！"
                )
                views.setViewVisibility(R.id.tv_empty_done, View.VISIBLE)
                for (i in 0..3) {
                    views.setViewVisibility(rowIds[i], View.GONE)
                }
            } else {
                views.setViewVisibility(R.id.tv_empty_done, View.GONE)
                for (i in 0..3) {
                    if (i < snapshot.upcomingItems.size) {
                        val item = snapshot.upcomingItems[i]
                        views.setViewVisibility(rowIds[i], View.VISIBLE)
                        views.setTextViewText(timeIds[i], item.timeLabel)
                        views.setTextViewText(titleIds[i], item.title)
                        views.setTextViewText(tagIds[i], if (item.isHabit) "习惯" else "任务")

                        val toggleIntent = Intent(context, DayFlowWidgetMediumProvider::class.java).apply {
                            action = if (item.isHabit) ACTION_TOGGLE_HABIT else ACTION_TOGGLE_TASK
                            putExtra(EXTRA_ITEM_ID, item.id)
                        }
                        val togglePending = PendingIntent.getBroadcast(
                            context,
                            2000 + appWidgetId * 10 + i,
                            toggleIntent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                        )
                        views.setOnClickPendingIntent(rowIds[i], togglePending)
                    } else {
                        views.setViewVisibility(rowIds[i], View.GONE)
                    }
                }
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
