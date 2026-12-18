# DayFlow — 个人日常计划与成长记录 APP

**DayFlow** 是一款采用 **Local-First（本地优先）** 架构的个人生活管理与成长记录 Android/iOS 跨平台应用（基于 Flutter + Drift SQLite）。它集成每日时间轴计划、周/月目标分解、习惯打卡与精确闹钟提醒、电子手账日记、成就奖励、成长统计热力图、桌面小组件、隐私锁与 WebDAV 一键云同步。

---

## 核心功能

- **每日计划与时间轴（Daily Plan）**
  - 双轨进度圆环（每日任务与习惯打卡分开统计）。
  - 顶部「全天 / 灵活任务」区支持长按自由拖动排序，下方「今日时间轴」统一排程定时任务与今日到期习惯。
  - 支持任务勾选动画、实际完成时间记录、临时任务标记、延期/跳过/撤销（Undo）及每日自动总结。
- **周计划与月计划（Weekly & Monthly Plan）**
  - 周一至周日排期条与完整月历视图。
  - 支持「月目标 → 周目标 → 每日任务」三层分解，按底层唯一任务自动联动进度（防重复统计）。
  - 支持未完成任务一键顺延至下周与周/月自动总结。
- **习惯打卡与原生定时提醒（Habit Tracker）**
  - 支持每天、工作日、自定义星期重复，支持暂停/恢复、稍后提醒（Snooze）、连续打卡天数（Streak）与历史打卡日历。
  - 集成 Android 精确闹钟（`SCHEDULE_EXACT_ALARM`）、重启自动恢复（`BOOT_COMPLETED`）与通知栏快捷打卡/稍后提醒按钮。
- **电子手账日记（Daily Journal）**
  - 心情标签、文字记录、今日收获与反思、带时间戳的特殊事件、自动关联当日任务完成情况。
  - 支持多图上传/拍照，按 `photos/YYYY/MM/DD/<uuid>` 私有归档，支持照片说明、按月筛选、全文搜索与照片时间线。
- **成就系统与成长统计（Achievements & Growth）**
  - Daily / Weekly / Monthly 成就、7 天 / 30 天连续打卡徽章与任务里程碑，配轻量彩带动画（支持关闭动画与安静模式）。
  - 包含今日/本周/本月完成率、近 12 周行动热力图、月度趋势柱状图、各习惯完成率与年度回顾。
- **Android 原生桌面小组件（AppWidget）**
  - 提供 **4×2 今日概览清单**（支持桌面直接打卡、右上角 `+` 快捷新建任务）与 **2×2 极简进度卡**。
  - 自动跟随系统浅色/深色模式，与 APP 内数据实时双向同步。
- **隐私锁与 Local-First 数据安全**
  - 支持「仅锁日记」或「锁定整个 APP」，采用指纹/面容生物识别 + 随机加盐 SHA-256 4 位 PIN 码，支持后台防偷窥遮罩。
  - 全量 `.zip` 备份/恢复、Markdown + 照片包导出、以及 **WebDAV 一键云同步**（内置坚果云预设与 NAS/AList 支持，云端自动保留上一份历史快照）。

---

## 技术栈

- **框架**：Flutter 3 + Dart 3
- **状态管理**：Riverpod 3 (`flutter_riverpod`)
- **本地存储**：Drift + `drift_sqflite` (SQLite, 10 张核心表) + `flutter_secure_storage`
- **原生能力**：`flutter_local_notifications`（精确闹钟与开机恢复）、`local_auth`（生物识别）、原生 Kotlin `AppWidgetProvider`
- **视觉风格**：暖米白治愈手账风（Warm Cream `#FAF8F5` + 鼠尾草绿 + 暖陶橙），支持浅色 / 深色 / 跟随系统

---

## 本地构建与运行

### 环境要求
- Flutter SDK `>= 3.40`
- Android Studio / Android SDK（`compileSdk = 37`，`minSdk = 26`）
- JDK 17+

### 快速开始

```bash
# 1. 拉取依赖
flutter pub get

# 2. 生成 Drift 数据库代码（如修改了表结构）
dart run build_runner build

# 3. 运行单元测试
flutter test

# 4. 编译 Android Release APK
flutter build apk --release
```

编译完成后，APK 位于：`build/app/outputs/flutter-apk/app-release.apk`。

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
