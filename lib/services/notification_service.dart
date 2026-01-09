import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();
  

  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  bool _initialized = false;
  bool _notificationsEnabled = true;

  // Background message handler (must be top-level function)
  @pragma('vm:entry-point')
  static Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
    print('Background message: ${message.notification?.title}');
  }

  Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Initialize timezone
      tz.initializeTimeZones();
      
      // Set to device timezone
      try {
        final String currentTimeZone = DateTime.now().timeZoneName;
        tz.setLocalLocation(tz.getLocation(currentTimeZone));
      } catch (e) {
        // Fallback to UTC if timezone detection fails
        tz.setLocalLocation(tz.getLocation('UTC'));
      }

      // Request notification permissions
      final NotificationSettings settings = await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        print('User granted notification permission');
      } else {
        print('User declined or has not accepted notification permission');
      }

      // Initialize local notifications
      const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('@mipmap/notification_icon');
      const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Create notification channel for Android (required for Android 8.0+)
      if (Platform.isAndroid) {
        final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
            _localNotifications.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();

        // Create calendar channel with max importance
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            'event_channel',
            'Event Notifications',
            description: 'Notifications for calendar events',
            importance: Importance.max,
            enableVibration: true,
            enableLights: true,
            showBadge: true,
            playSound: true,
          ),
        );

        // Request exact alarms permission for Android 12+
        await androidPlugin?.requestExactAlarmsPermission();
      }

      // Request iOS permissions
      if (Platform.isIOS) {
        await _localNotifications
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            );
      }

      // Configure Firebase Messaging
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // Get FCM token
      String? token = await _firebaseMessaging.getToken();
      print('FCM Token: $token');

      // Load notification preference
      await _loadNotificationPreference();

      _initialized = true;
      print('NotificationService initialized successfully');
    } catch (e) {
      print('Error initializing NotificationService: $e');
    }
  }

  void _onNotificationTapped(NotificationResponse response) {
    print('Notification tapped: ${response.payload}');
    // Handle notification tap - navigate to calendar or event
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    print('Foreground message: ${message.notification?.title}');
    
    // Show local notification when app is in foreground
    await showNotification(
      title: message.notification?.title ?? 'New Event',
      body: message.notification?.body ?? '',
      payload: message.data.toString(),
    );
  }

  void _handleMessageOpenedApp(RemoteMessage message) {
    print('Message opened app: ${message.notification?.title}');
    // Handle navigation when notification opens app
  }

  Future<void> _loadNotificationPreference() async {
    final prefs = await SharedPreferences.getInstance();
    _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    _notificationsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', enabled);
    
    if (!enabled) {
      // Cancel all scheduled notifications
      await cancelAllNotifications();
    }
  }

  bool get notificationsEnabled => _notificationsEnabled;

  /// Schedule a notification for an event
  Future<void> scheduleEventNotification({
    required int notificationId,
    required String title,
    required String body,
    required DateTime eventDateTime,
    String? payload,
  }) async {
    if (!_notificationsEnabled) {
      print('Notifications are disabled');
      return;
    }

    // Don't schedule notifications for past events
    if (eventDateTime.isBefore(DateTime.now())) {
      print('Event is in the past, not scheduling notification');
      return;
    }

    // Schedule notification at the exact event time
    final scheduledTime = eventDateTime;
    
    // Convert to timezone-aware DateTime
    final tzScheduledTime = tz.TZDateTime.from(scheduledTime, tz.local);
    final now = tz.TZDateTime.now(tz.local);

    // Only schedule if notification time is in the future
    if (tzScheduledTime.isAfter(now)) {
      // Create notification details with max importance for Android
      final androidDetails = AndroidNotificationDetails(
        'event_channel',
        'Event Notifications',
        channelDescription: 'Notifications for calendar events',
        importance: Importance.max,
        priority: Priority.max,
        enableVibration: true,
        enableLights: true,
        visibility: NotificationVisibility.public,
        icon: '@mipmap/notification_icon',
      );

      final notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(
          sound: 'default',
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      );

      await _localNotifications.zonedSchedule(
        notificationId,
        title,
        body,
        tzScheduledTime,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );

      print('Notification scheduled for ${tzScheduledTime.toString()}');
    } else {
      print('Event is in the past, not scheduling notification');
    }
  }

  /// Schedule notification for all-day event (at 9 AM on event date)
  Future<void> scheduleAllDayEventNotification({
    required int notificationId,
    required String title,
    required String body,
    required DateTime eventDate,
    String? payload,
  }) async {
    if (!_notificationsEnabled) {
      return;
    }

    // Schedule for 9 AM on the event date
    final notificationTime = DateTime(eventDate.year, eventDate.month, eventDate.day, 9, 0);
    
    // Convert to timezone-aware DateTime
    final tzNotificationTime = tz.TZDateTime.from(notificationTime, tz.local);
    final now = tz.TZDateTime.now(tz.local);
    
    if (tzNotificationTime.isAfter(now)) {
      // Create notification details with max importance for Android
      final androidDetails = AndroidNotificationDetails(
        'event_channel',
        'Event Notifications',
        channelDescription: 'Notifications for calendar events',
        importance: Importance.max,
        priority: Priority.max,
        enableVibration: true,
        enableLights: true,
        visibility: NotificationVisibility.public,
        icon: '@mipmap/notification_icon',
      );

      final notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(
          sound: 'default',
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      );

      await _localNotifications.zonedSchedule(
        notificationId,
        title,
        body,
        tzNotificationTime,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
    }
  }

  /// Show immediate notification
  Future<void> showNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch % 100000,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'event_channel',
          'Event Notifications',
          channelDescription: 'Notifications for calendar events',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/notification_icon',
        ),
        iOS: DarwinNotificationDetails(
          sound: 'default',
        ),
      ),
      payload: payload,
    );
  }

  /// Cancel a specific notification
  Future<void> cancelNotification(int notificationId) async {
    await _localNotifications.cancel(notificationId);
  }

  /// Cancel all notifications
  Future<void> cancelAllNotifications() async {
    await _localNotifications.cancelAll();
  }

  /// Cancel notifications for a specific event
  Future<void> cancelEventNotifications(DateTime eventDate, String eventDescription) async {
    // Generate notification IDs based on event date and description
    final baseId = eventDate.millisecondsSinceEpoch % 100000;
    await cancelNotification(baseId);
  }

  /// Get pending notifications
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    return await _localNotifications.pendingNotificationRequests();
  }

  /// Schedule a test notification (for testing purposes)
  /// Schedules a notification 5 seconds from now
  Future<void> scheduleTestNotification() async {
    if (!_notificationsEnabled) {
      print('Notifications are disabled');
      return;
    }

    final testTime = DateTime.now().add(const Duration(seconds: 5));
    
    final tzTestTime = tz.TZDateTime.from(testTime, tz.local);
    
    // Create notification details with max importance
    final androidDetails = AndroidNotificationDetails(
      'event_channel',
      'Event Notifications',
      channelDescription: 'Notifications for calendar events',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
      enableLights: true,
      visibility: NotificationVisibility.public,
      icon: '@mipmap/notification_icon',
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(
        sound: 'default',
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );

    await _localNotifications.zonedSchedule(
      99999, // Use a high ID for test notifications
      'Test Notification',
      'This is a test notification. If you see this, notifications are working!',
      tzTestTime,
      notificationDetails,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );

    print('Test notification scheduled for 5 seconds from now');
  }
}