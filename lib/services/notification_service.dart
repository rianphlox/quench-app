import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_schedule.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static Future<void>? _initializing;

  /// Must match a drawable resource. The plugin resolves the default icon with
  /// Resources.getIdentifier(name, "drawable", ...), so a mipmap launcher icon
  /// (or a name with an "@mipmap/" prefix) makes initialize() fail and every
  /// later notification call silently does nothing.
  static const String _androidIcon = 'ic_stat_quench';

  static const MethodChannel _timezoneChannel = MethodChannel('quench/timezone');

  static const String _channelId = 'quench_reminders';
  static const String _channelName = 'Water Reminders';
  static const String _channelDescription = 'Notifications to remind you to drink water';

  /// Notification ids for daily reminders are 1000 + index.
  static const int _reminderIdBase = 1000;

  static Future<void> initialize() {
    if (_initialized) return Future.value();
    // Share one in-flight initialization: main() and AppProvider both call this.
    return _initializing ??= _doInitialize().whenComplete(() {
      _initializing = null;
    });
  }

  static Future<void> _doInitialize() async {
    try {
      await _configureLocalTimeZone();

      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings(_androidIcon);

      // Permissions are requested explicitly via requestPermissions(), so the
      // prompt appears once the UI is up rather than during startup.
      const DarwinInitializationSettings initializationSettingsDarwin =
          DarwinInitializationSettings(
        requestSoundPermission: false,
        requestBadgePermission: false,
        requestAlertPermission: false,
      );

      const InitializationSettings initializationSettings =
          InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsDarwin,
        macOS: initializationSettingsDarwin,
      );

      final initialized = await _notifications.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Android reports true/false; treat only an explicit false as failure.
      if (initialized == false) {
        if (kDebugMode) {
          debugPrint('⚠️ Notification service initialization returned false');
        }
        return;
      }
      _initialized = true;

      if (!kIsWeb && Platform.isAndroid) {
        await _notifications
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.createNotificationChannel(const AndroidNotificationChannel(
              _channelId,
              _channelName,
              description: _channelDescription,
              importance: Importance.high,
            ));
      }

      if (kDebugMode) {
        debugPrint('✅ Notification service initialized (local zone: ${tz.local.name})');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to initialize notification service: $e');
      }
      // Don't throw - let app continue without notifications
    }
  }

  /// Makes tz.local the device's time zone. Without this the timezone package
  /// defaults tz.local to UTC, so reminders fire at the wrong wall-clock time
  /// anywhere outside UTC.
  static Future<void> _configureLocalTimeZone() async {
    tz.initializeTimeZones();
    String? zoneId;
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
      try {
        zoneId = await _timezoneChannel.invokeMethod<String>('getLocalTimezone');
      } catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ Could not read device time zone: $e');
        }
      }
    }
    if (zoneId != null) {
      try {
        tz.setLocalLocation(tz.getLocation(zoneId));
        return;
      } catch (_) {
        // Unknown id: fall through to the offset-based fallback.
      }
    }
    tz.setLocalLocation(_fixedOffsetLocation(DateTime.now().timeZoneOffset));
  }

  static tz.Location _fixedOffsetLocation(Duration offset) {
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.zones.length == 1 &&
          !location.zones.first.isDst &&
          location.zones.first.offset == offset.inMilliseconds) {
        return location;
      }
    }
    return tz.UTC;
  }

  static void _onNotificationTapped(NotificationResponse notificationResponse) {
    if (kDebugMode) {
      debugPrint('Notification tapped: ${notificationResponse.payload}');
    }
  }

  static Future<bool> _ensureInitialized() async {
    if (!_initialized) {
      await initialize();
    }
    return _initialized;
  }

  static Future<bool> requestPermissions() async {
    if (!await _ensureInitialized()) {
      if (kDebugMode) {
        debugPrint('⚠️ Cannot request permissions - notification service not initialized');
      }
      return false;
    }

    try {
      if (kIsWeb) return true;
      if (Platform.isAndroid) {
        final androidImplementation =
            _notifications.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (androidImplementation == null) return false;

        final granted = await androidImplementation.requestNotificationsPermission();
        // Exact alarms are optional: scheduling falls back to inexact alarms
        // when they are not allowed, so don't send the user to system settings.
        return granted ?? await areNotificationsEnabled();
      } else if (Platform.isIOS) {
        final result = await _notifications
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, badge: true, sound: true);
        return result ?? false;
      } else if (Platform.isMacOS) {
        final result = await _notifications
            .resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, badge: true, sound: true);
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

  /// Whether the OS currently allows this app to post notifications.
  static Future<bool> areNotificationsEnabled() async {
    if (!await _ensureInitialized()) return false;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        final enabled = await _notifications
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.areNotificationsEnabled();
        return enabled ?? true;
      }
    } catch (_) {}
    return true;
  }

  static const NotificationDetails _reminderDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: _androidIcon,
      color: Color(0xFF06b6d4),
      playSound: true,
      enableVibration: true,
      autoCancel: true,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
    macOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  static Future<void> showInstantNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!await _ensureInitialized()) {
      if (kDebugMode) {
        debugPrint('⚠️ Cannot show notification - service not initialized');
      }
      return;
    }

    try {
      await _notifications.show(0, title, body, _reminderDetails, payload: payload);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to show notification: $e');
      }
    }
  }

  static Future<AndroidScheduleMode> _androidScheduleMode() async {
    if (kIsWeb || !Platform.isAndroid) return AndroidScheduleMode.exactAllowWhileIdle;
    try {
      final canExact = await _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.canScheduleExactNotifications();
      if (canExact == false) {
        return AndroidScheduleMode.inexactAllowWhileIdle;
      }
    } catch (_) {}
    return AndroidScheduleMode.exactAllowWhileIdle;
  }

  static Future<void> _scheduleDaily({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required AndroidScheduleMode mode,
  }) async {
    Future<void> schedule(AndroidScheduleMode m) => _notifications.zonedSchedule(
          id,
          title,
          body,
          when,
          _reminderDetails,
          androidScheduleMode: m,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          // Repeat every day at this wall-clock time.
          matchDateTimeComponents: DateTimeComponents.time,
          payload: 'water_reminder_$id',
        );

    try {
      await schedule(mode);
    } on PlatformException catch (e) {
      if (mode != AndroidScheduleMode.inexactAllowWhileIdle &&
          e.code == 'exact_alarms_not_permitted') {
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      } else {
        rethrow;
      }
    }
  }

  /// Schedules a daily repeating reminder for every slot between [startTime]
  /// and [endTime]. Returns the number of reminders scheduled.
  static Future<int> scheduleWaterReminders({
    required bool enabled,
    required int intervalMinutes,
    required String startTime,
    required String endTime,
  }) async {
    if (!await _ensureInitialized()) {
      if (kDebugMode) {
        debugPrint('⚠️ Cannot schedule reminders - service not initialized');
      }
      return 0;
    }

    // Always cancel previous reminders to avoid duplicates
    await cancelAllNotifications();

    if (!enabled) {
      if (kDebugMode) {
        debugPrint('🔕 Water reminders have been disabled and all notifications canceled.');
      }
      return 0;
    }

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

    final times = computeReminderTimes(
      startTime: startTime,
      endTime: endTime,
      intervalMinutes: intervalMinutes,
    );

    final mode = await _androidScheduleMode();
    var scheduled = 0;

    for (var i = 0; i < times.length; i++) {
      final id = _reminderIdBase + i;
      final c = nextOccurrenceComponents(tz.TZDateTime.now(tz.local), times[i]);
      final when = tz.TZDateTime(tz.local, c.year, c.month, c.day, c.hour, c.minute);
      try {
        await _scheduleDaily(
          id: id,
          title: messages[id % messages.length],
          body: bodies[id % bodies.length],
          when: when,
          mode: mode,
        );
        scheduled++;
        if (kDebugMode) {
          debugPrint('✅ Scheduled daily reminder #$id at ${times[i]} (next: $when, mode: ${mode.name})');
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('❌ Failed to schedule reminder #$id: $e');
        }
      }
    }
    return scheduled;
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
