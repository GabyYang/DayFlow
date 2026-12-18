import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 与 Android 桌面小组件双向通信服务
class WidgetSyncService {
  static const MethodChannel _channel = MethodChannel('com.dayflow/widget');
  final StreamController<String> _actionController = StreamController<String>.broadcast();
  bool _initialized = false;

  Stream<String> get onWidgetAction => _actionController.stream;

  void initialize() {
    if (_initialized || kIsWeb || !Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWidgetAction' && call.arguments is String) {
        _actionController.add(call.arguments as String);
      }
    });
    _initialized = true;
  }

  /// 通知 Android 立即重绘所有 DayFlow 桌面小组件
  Future<void> refreshWidgets() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('refreshWidgets');
    } catch (_) {
      // 忽略测试环境或不支持平台的调用
    }
  }

  /// 检查是否是通过小组件快捷按钮（如 "+"）冷启动 APP
  Future<String?> consumeInitialAction() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumeInitialAction');
    } catch (_) {
      return null;
    }
  }
}
