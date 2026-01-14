import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Initialize timezone
      tz.initializeTimeZones();

      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('launcher_icon');

      const DarwinInitializationSettings initializationSettingsIOS =
          DarwinInitializationSettings(
        requestSoundPermission: true,
        requestBadgePermission: true,
        requestAlertPermission: true,
      );

      const InitializationSettings initializationSettings =
          InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsIOS,
        macOS: initializationSettingsIOS,
      );

      final initialized = await _notifications.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      if (initialized == true) {
        _initialized = true;
        if (kDebugMode) {
          debugPrint('✅ Enhanced notification service (Snaptick-style) initialized successfully');
        }
      } else {
        if (kDebugMode) {
          debugPrint('⚠️ Notification service initialization returned false');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to initialize notification service: $e');
      }
      // Don't throw - let app continue without notifications
    }
  }

  static void _onNotificationTapped(NotificationResponse notificationResponse) {
    if (kDebugMode) {
      debugPrint('Notification tapped: ${notificationResponse.payload}');
    }

    // Handle reschedule notifications
    final payload = notificationResponse.payload;
    if (payload != null && payload.startsWith('reschedule:')) {
      _handleReschedulePayload(payload);
    }
  }

  /// SNAPTICK-STYLE: Handle reschedule notification payload
  static void _handleReschedulePayload(String payload) async {
    try {
      // Parse payload: 'reschedule:true:60:09:00:22:00'
      final parts = payload.split(':');
      if (parts.length == 6) {
        final enabled = parts[1] == 'true';
        final intervalMinutes = int.parse(parts[2]);
        final startTime = '${parts[3]}:${parts[4]}';
        final endTime = '${parts[5]}:${parts[6]}';

        if (enabled) {
          // Reschedule today's reminders
          await scheduleWaterReminders(
            enabled: enabled,
            intervalMinutes: intervalMinutes,
            startTime: startTime,
            endTime: endTime,
          );

          if (kDebugMode) {
            debugPrint('🔄 SNAPTICK-STYLE: Auto-rescheduled today\'s reminders');
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to handle reschedule payload: $e');
      }
    }
  }

  static Future<bool> requestPermissions() async {
    if (!_initialized) {
      await initialize();
    }

    if (!_initialized) {
      if (kDebugMode) {
        debugPrint('⚠️ Cannot request permissions - notification service not initialized');
      }
      return false;
    }

    try {
      if (Platform.isAndroid) {
        final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
            _notifications.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();

        if (androidImplementation != null) {
          final bool? granted = await androidImplementation.requestNotificationsPermission();
          return granted ?? false;
        }
      } else if (Platform.isIOS || Platform.isMacOS) {
        final bool? result = await _notifications
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            );
        return result ?? false;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to request permissions: $e');
      }
      return false;
    }

    return true;
  }

  static Future<void> showInstantNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized) {
      await initialize();
    }

    if (!_initialized) {
      if (kDebugMode) {
        debugPrint('⚠️ Cannot show notification - service not initialized');
      }
      return;
    }

    try {
      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'quench_reminders',
        'Water Reminders',
        channelDescription: 'Notifications to remind you to drink water',
        importance: Importance.high,
        priority: Priority.high,
        color: Color(0xFF06b6d4),
      );

      const DarwinNotificationDetails iosPlatformChannelSpecifics =
          DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iosPlatformChannelSpecifics,
        macOS: iosPlatformChannelSpecifics,
      );

      await _notifications.show(
        0,
        title,
        body,
        platformChannelSpecifics,
        payload: payload,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to show notification: $e');
      }
    }
  }


  static Future<void> scheduleWaterReminders({
    required bool enabled,
    required int intervalMinutes,
    required String startTime,
    required String endTime,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) {
      if (kDebugMode) {
        debugPrint('⚠️ Cannot schedule reminders - service not initialized');
      }
      return;
    }

    // Always cancel previous reminders to avoid duplicates
    await cancelAllNotifications();

    if (!enabled) {
      if (kDebugMode) {
        debugPrint('🔕 Water reminders have been disabled and all notifications canceled.');
      }
      return;
    }

    try {
      const List<String> messages = [
        "Time to hydrate! 💧",
        "Don't forget to drink water! 🌊",
        "Stay hydrated, stay healthy! 💙",
        "Your body needs water! 💧",
        "Hydration reminder! 🌟",
        "Time for a water break! 💧",
      ];

      const List<String> bodies = [
        "Keep your hydration on track with Quench",
        "Your daily water goal is waiting for you",
        "Stay refreshed and energized",
        "Your health depends on proper hydration",
        "Take a moment to drink some water",
        "Every sip counts towards your goal",
      ];

      const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        'quench_reminders',
        'Water Reminders',
        channelDescription: 'Notifications to remind you to drink water',
        importance: Importance.high,
        priority: Priority.high,
        color: Color(0xFF06b6d4),
        playSound: true,
        enableVibration: true,
        autoCancel: true,
      );

      const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
        macOS: iosDetails,
      );

      final startHour = int.parse(startTime.split(':')[0]);
      final startMinute = int.parse(startTime.split(':')[1]);
      final endHour = int.parse(endTime.split(':')[0]);
      final endMinute = int.parse(endTime.split(':')[1]);

      var currentTime = TimeOfDay(hour: startHour, minute: startMinute);
      final endTimeOfDay = TimeOfDay(hour: endHour, minute: endMinute);

      int notificationId = 1000;

      while (
          currentTime.hour < endTimeOfDay.hour ||
          (currentTime.hour == endTimeOfDay.hour &&
              currentTime.minute <= endTimeOfDay.minute)) {

        final now = tz.TZDateTime.now(tz.local);
        var scheduledDate = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day,
          currentTime.hour,
          currentTime.minute,
        );

        // If the scheduled time has already passed today, schedule it for tomorrow
        if (scheduledDate.isBefore(now)) {
          scheduledDate = scheduledDate.add(const Duration(days: 1));
        }

        final title = messages[notificationId % messages.length];
        final body = bodies[notificationId % bodies.length];

        // SNAPTICK-STYLE: Use exactAllowWhileIdle with ONE-TIME scheduling (not daily repeat)
        await _notifications.zonedSchedule(
          notificationId,
          title,
          body,
          scheduledDate,
          platformChannelSpecifics,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, // Critical reliability fix
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          // REMOVED: matchDateTimeComponents - this causes daily repeating which isn't what Snaptick does
          payload: 'water_reminder_$notificationId',
        );

        if (kDebugMode) {
          debugPrint('✅ SNAPTICK-STYLE: Scheduled ONE-TIME reminder #$notificationId at ${currentTime.hour}:${currentTime.minute}');
        }

        // Increment time for the next notification
        final newMinute = currentTime.minute + intervalMinutes;
        currentTime = TimeOfDay(
          hour: currentTime.hour + (newMinute ~/ 60),
          minute: newMinute % 60,
        );
        notificationId++;
      }

      // SNAPTICK-STYLE: Schedule a "reschedule" notification for tomorrow to continue the cycle
      await _scheduleNextDayReschedule(enabled, intervalMinutes, startTime, endTime);

    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to schedule water reminders: $e');
      }
    }
  }

  /// SNAPTICK-STYLE: Schedule a notification to reschedule tomorrow's reminders
  static Future<void> _scheduleNextDayReschedule(
    bool enabled,
    int intervalMinutes,
    String startTime,
    String endTime,
  ) async {
    if (!enabled) return;

    try {
      final now = tz.TZDateTime.now(tz.local);
      final tomorrow = now.add(const Duration(days: 1));
      final rescheduleTime = tz.TZDateTime(
        tz.local,
        tomorrow.year,
        tomorrow.month,
        tomorrow.day,
        6, // 6 AM - early enough to reschedule before start time
        0,
      );

      const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        'quench_reschedule',
        'Reminder Rescheduler',
        channelDescription: 'Internal system for rescheduling daily reminders',
        importance: Importance.low,
        priority: Priority.low,
        color: Color(0xFF06b6d4),
        playSound: false,
        enableVibration: false,
        autoCancel: true,
        silent: true, // Silent reschedule notification
      );

      const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: false,
        presentBadge: false,
        presentSound: false,
      );

      const NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
        macOS: iosDetails,
      );

      await _notifications.zonedSchedule(
        99999, // Special ID for reschedule notifications
        'Reschedule Reminders',
        'Setting up today\'s hydration reminders...',
        rescheduleTime,
        platformChannelSpecifics,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'reschedule:$enabled:$intervalMinutes:$startTime:$endTime',
      );

      if (kDebugMode) {
        debugPrint('✅ SNAPTICK-STYLE: Scheduled tomorrow\'s reschedule notification at 6:00 AM');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to schedule next day reschedule: $e');
      }
    }
  }

  static Future<void> cancelAllNotifications() async {
    if (!_initialized) return;

    try {
      await _notifications.cancelAll();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to cancel notifications: $e');
      }
    }
  }

  static Future<void> cancelNotification(int id) async {
    if (!_initialized) return;

    try {
      await _notifications.cancel(id);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to cancel notification $id: $e');
      }
    }
  }

  static Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    if (!_initialized) return [];

    try {
      return await _notifications.pendingNotificationRequests();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to get pending notifications: $e');
      }
      return [];
    }
  }

}