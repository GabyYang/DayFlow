package com.dayflow.dayflow

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class DayFlowWidgetSmallProvider : AppWidgetProvider() {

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
        if (intent.action == DayFlowWidgetMediumProvider.ACTION_REFRESH) {
            DayFlowWidgetMediumProvider.refreshAllWidgets(context)
        }
    }

    companion object {
        fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            snapshot: WidgetSnapshot
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_dayflow_small)

            views.setTextViewText(R.id.tv_small_date, snapshot.dateTitle)
            views.setTextViewText(
                R.id.tv_small_task,
                "任务 ${snapshot.taskPercent}% (${snapshot.doneTasks}/${snapshot.totalTasks})"
            )
            views.setProgressBar(R.id.pb_small_tasks, 100, snapshot.taskPercent, false)

            views.setTextViewText(
                R.id.tv_small_habit,
                "习惯 ${snapshot.habitPercent}% (${snapshot.doneHabits}/${snapshot.totalHabits})"
            )
            views.setProgressBar(R.id.pb_small_habits, 100, snapshot.habitPercent, false)
            views.setTextViewText(R.id.tv_small_streak, "🔥 连续打卡 ${snapshot.bestStreak} 天")

            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPending = PendingIntent.getActivity(
                context,
                3001,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.small_body, openPending)
            views.setOnClickPendingIntent(R.id.tv_small_date, openPending)

            val addIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(MainActivity.EXTRA_WIDGET_ACTION, "new_task")
            }
            val addPending = PendingIntent.getActivity(
                context,
                3002,
                addIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.btn_small_add, addPending)

            val refreshIntent = Intent(context, DayFlowWidgetSmallProvider::class.java).apply {
                action = DayFlowWidgetMediumProvider.ACTION_REFRESH
            }
            val refreshPending = PendingIntent.getBroadcast(
                context,
                3003,
                refreshIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.btn_small_refresh, refreshPending)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
