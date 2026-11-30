import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../constants/api_constants.dart';
import 'api_service.dart';

class NotificationAlert {
  final int id;
  final String title;
  final String body;
  final String? payload;
  final DateTime timestamp;

  NotificationAlert({
    required this.id,
    required this.title,
    required this.body,
    this.payload,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  Timer? _pollingTimer;
  final List<NotificationAlert> _recentAlerts = [];

  List<NotificationAlert> get recentAlerts => List.unmodifiable(_recentAlerts);
  bool get isInitialized => _isInitialized;

  static const String channelId = 'dreamthali_alerts';
  static const String channelName = 'Dream Thali Alerts';
  static const String channelDescription =
      'Notifications for order updates, menu alerts, and platform approvals';

  /// Initialize local notification plugin and channel settings
  Future<void> initialize({bool requestPermissionOnStart = true}) async {
    if (_isInitialized) return;

    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _notificationsPlugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          // Handle notification tap
          debugPrint('Notification tapped: ${response.payload}');
        },
      );

      _isInitialized = true;

      if (requestPermissionOnStart) {
        await requestPermission();
      }
    } catch (e) {
      debugPrint('NotificationService init error (running in fallback/test mode): $e');
      _isInitialized = true;
    }
  }

  /// Request runtime permission for Android 13+ (POST_NOTIFICATIONS)
  Future<bool?> requestPermission() async {
    try {
      final androidImplementation = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (androidImplementation != null) {
        return await androidImplementation.requestNotificationsPermission();
      }
    } catch (e) {
      debugPrint('Error requesting notification permission: $e');
    }
    return null;
  }

  /// Display a local Android notification alert
  Future<void> showNotification({
    int? id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final alertId = id ?? DateTime.now().millisecondsSinceEpoch.remainder(100000);
    final alert = NotificationAlert(
      id: alertId,
      title: title,
      body: body,
      payload: payload,
    );
    _recentAlerts.add(alert);

    try {
      const androidDetails = AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        enableVibration: true,
        playSound: true,
        showWhen: true,
      );

      const notificationDetails = NotificationDetails(android: androidDetails);

      await _notificationsPlugin.show(
        id: alertId,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Error showing local notification (stored in recentAlerts): $e');
    }
  }

  /// Synchronize unread notifications from the backend and trigger local alerts
  Future<int> syncNotifications() async {
    try {
      final res = await ApiService.get('${ApiConstants.notifications}?unread=true');
      if (res['success'] == true && res['notifications'] is List) {
        final notifications = res['notifications'] as List;
        int triggeredCount = 0;

        for (final item in notifications) {
          final id = int.tryParse('${item['id']}') ??
              DateTime.now().millisecondsSinceEpoch.remainder(100000);
          final title = item['title'] ?? 'Dream Thali Alert';
          final message = item['message'] ?? '';
          final type = item['notification_type'] ?? '';

          await showNotification(
            id: id,
            title: title,
            body: message,
            payload: type,
          );

          // Mark notification as read on the backend
          try {
            await ApiService.patch('${ApiConstants.notifications}/$id/read', {});
          } catch (_) {}

          triggeredCount++;
        }
        return triggeredCount;
      }
    } catch (e) {
      debugPrint('Error syncing notifications: $e');
    }
    return 0;
  }

  /// Start background polling for active notifications
  void startPolling({Duration interval = const Duration(seconds: 15)}) {
    stopPolling();
    // Immediate initial sync
    syncNotifications();
    _pollingTimer = Timer.periodic(interval, (_) => syncNotifications());
  }

  /// Stop active polling timer
  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  /// Clear in-memory alert history (used in tests)
  void clearHistory() {
    _recentAlerts.clear();
  }
}
