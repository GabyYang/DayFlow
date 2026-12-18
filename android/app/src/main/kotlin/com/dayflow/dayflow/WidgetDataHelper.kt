package com.dayflow.dayflow

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

data class WidgetItem(
    val id: Int,
    val isHabit: Boolean,
    val timeLabel: String,
    val title: String,
    val sortMinutes: Int
)

data class WidgetSnapshot(
    val dateKey: String,
    val dateTitle: String,
    val doneTasks: Int,
    val totalTasks: Int,
    val doneHabits: Int,
    val totalHabits: Int,
    val bestStreak: Int,
    val upcomingItems: List<WidgetItem>
) {
    val taskPercent: Int get() = if (totalTasks == 0) 0 else (doneTasks * 100 / totalTasks)
    val habitPercent: Int get() = if (totalHabits == 0) 0 else (doneHabits * 100 / totalHabits)
}

object WidgetDataHelper {
    private val dateKeyFormat = SimpleDateFormat("yyyy-MM-dd", Locale.US)
    private val weekdayNames = arrayOf("周日", "周一", "周二", "周三", "周四", "周五", "周六")

    private fun getDbFile(context: Context): File {
        return context.getDatabasePath("dayflow.sqlite")
    }

    private fun todayDateKey(cal: Calendar = Calendar.getInstance()): String {
        return dateKeyFormat.format(cal.time)
    }

    private fun formatDateTitle(cal: Calendar = Calendar.getInstance()): String {
        val month = cal.get(Calendar.MONTH) + 1
        val day = cal.get(Calendar.DAY_OF_MONTH)
        val wd = weekdayNames[cal.get(Calendar.DAY_OF_WEEK) - 1]
        return "${month}月${day}日 $wd"
    }

    private fun isoWeekday(cal: Calendar): Int {
        // Calendar.MONDAY=2..SATURDAY=7, SUNDAY=1 -> ISO 1..7
        val dow = cal.get(Calendar.DAY_OF_WEEK)
        return if (dow == Calendar.SUNDAY) 7 else dow - 1
    }

    private fun isHabitDueOnDate(repeatType: String, repeatDaysCsv: String, cal: Calendar): Boolean {
        val wd = isoWeekday(cal)
        return when (repeatType) {
            "daily" -> true
            "weekdays" -> wd in 1..5
            "weekly", "custom" -> repeatDaysCsv
                .split(",")
                .mapNotNull { it.trim().toIntOrNull() }
                .contains(wd)
            else -> true
        }
    }

    private fun timeToMinutes(hhmm: String?): Int {
        if (hhmm.isNullOrBlank() || !hhmm.contains(":")) return 9999
        val parts = hhmm.split(":")
        val h = parts[0].toIntOrNull() ?: 0
        val m = parts.getOrNull(1)?.toIntOrNull() ?: 0
        return h * 60 + m
    }

    fun loadSnapshot(context: Context): WidgetSnapshot {
        val now = Calendar.getInstance()
        val dateKey = todayDateKey(now)
        val dateTitle = formatDateTitle(now)
        val dbFile = getDbFile(context)

        if (!dbFile.exists()) {
            return WidgetSnapshot(dateKey, dateTitle, 0, 0, 0, 0, 0, emptyList())
        }

        var db: SQLiteDatabase? = null
        return try {
            db = SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READONLY)

            // 1. 读取今日任务
            var totalTasks = 0
            var doneTasks = 0
            val pendingItems = mutableListOf<WidgetItem>()

            db.rawQuery(
                "SELECT id, title, scheduled_time, status FROM daily_tasks WHERE date_key = ? ORDER BY sort_order ASC, id ASC",
                arrayOf(dateKey)
            ).use { c ->
                while (c.moveToNext()) {
                    val id = c.getInt(0)
                    val title = c.getString(1) ?: ""
                    val schedTime = if (c.isNull(2)) null else c.getString(2)
                    val status = c.getInt(3)
                    if (status == 2) continue // 跳过不计入
                    totalTasks++
                    if (status == 1) {
                        doneTasks++
                    } else {
                        pendingItems.add(
                            WidgetItem(
                                id = id,
                                isHabit = false,
                                timeLabel = schedTime ?: "全天",
                                title = title,
                                sortMinutes = timeToMinutes(schedTime)
                            )
                        )
                    }
                }
            }

            // 2. 读取全部打卡记录用于计算今日与连续打卡天数
            val checkinsByHabit = mutableMapOf<Int, MutableSet<String>>()
            db.rawQuery("SELECT habit_id, date_key FROM habit_checkins", null).use { c ->
                while (c.moveToNext()) {
                    val hid = c.getInt(0)
                    val dk = c.getString(1) ?: continue
                    checkinsByHabit.getOrPut(hid) { mutableSetOf() }.add(dk)
                }
            }

            // 3. 读取活跃习惯
            var totalHabits = 0
            var doneHabits = 0
            var bestStreak = 0

            db.rawQuery(
                "SELECT id, name, reminder_time, repeat_type, repeat_days, is_paused FROM habits ORDER BY sort_order ASC, id ASC",
                null
            ).use { c ->
                while (c.moveToNext()) {
                    val hid = c.getInt(0)
                    val name = c.getString(1) ?: ""
                    val remTime = c.getString(2) ?: "09:00"
                    val repType = c.getString(3) ?: "daily"
                    val repDays = c.getString(4) ?: "1,2,3,4,5,6,7"
                    val isPaused = c.getInt(5) != 0

                    val checkedSet = checkinsByHabit[hid] ?: emptySet()
                    val streak = calcStreak(repType, repDays, checkedSet)
                    if (streak > bestStreak) bestStreak = streak

                    if (!isPaused && isHabitDueOnDate(repType, repDays, now)) {
                        totalHabits++
                        if (checkedSet.contains(dateKey)) {
                            doneHabits++
                        } else {
                            pendingItems.add(
                                WidgetItem(
                                    id = hid,
                                    isHabit = true,
                                    timeLabel = remTime,
                                    title = name,
                                    sortMinutes = timeToMinutes(remTime)
                                )
                            )
                        }
                    }
                }
            }

            pendingItems.sortWith(compareBy<WidgetItem> { it.sortMinutes }.thenBy { it.isHabit })

            WidgetSnapshot(
                dateKey = dateKey,
                dateTitle = dateTitle,
                doneTasks = doneTasks,
                totalTasks = totalTasks,
                doneHabits = doneHabits,
                totalHabits = totalHabits,
                bestStreak = bestStreak,
                upcomingItems = pendingItems.take(4)
            )
        } catch (_: Exception) {
            WidgetSnapshot(dateKey, dateTitle, 0, 0, 0, 0, 0, emptyList())
        } finally {
            db?.close()
        }
    }

    private fun calcStreak(repeatType: String, repeatDays: String, checkedKeys: Set<String>): Int {
        var streak = 0
        val cursor = Calendar.getInstance()
        if (!checkedKeys.contains(todayDateKey(cursor))) {
            cursor.add(Calendar.DAY_OF_YEAR, -1)
        }
        for (i in 0 until 365) {
            if (!isHabitDueOnDate(repeatType, repeatDays, cursor)) {
                cursor.add(Calendar.DAY_OF_YEAR, -1)
                continue
            }
            if (checkedKeys.contains(todayDateKey(cursor))) {
                streak++
                cursor.add(Calendar.DAY_OF_YEAR, -1)
            } else {
                break
            }
        }
        return streak
    }

    /** 桌面直接勾选完成任务（直写 SQLite，毫秒级响应） */
    fun completeTask(context: Context, taskId: Int) {
        val dbFile = getDbFile(context)
        if (!dbFile.exists()) return
        var db: SQLiteDatabase? = null
        try {
            db = SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READWRITE)
            val values = ContentValues().apply {
                put("status", 1)
                put("completed_at", System.currentTimeMillis() / 1000L)
            }
            db.update("daily_tasks", values, "id = ?", arrayOf(taskId.toString()))
        } catch (_: Exception) {
        } finally {
            db?.close()
        }
    }

    /** 桌面直接完成今日习惯打卡（直写 SQLite，带去重保护） */
    fun checkInHabitToday(context: Context, habitId: Int) {
        val dbFile = getDbFile(context)
        if (!dbFile.exists()) return
        val dateKey = todayDateKey()
        var db: SQLiteDatabase? = null
        try {
            db = SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READWRITE)
            val values = ContentValues().apply {
                put("habit_id", habitId)
                put("date_key", dateKey)
                put("checked_at", System.currentTimeMillis() / 1000L)
                put("note", "")
            }
            db.insertWithOnConflict("habit_checkins", null, values, SQLiteDatabase.CONFLICT_IGNORE)
        } catch (_: Exception) {
        } finally {
            db?.close()
        }
    }
}
