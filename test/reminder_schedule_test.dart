import 'package:flutter_test/flutter_test.dart';
import 'package:quench_flutter/services/reminder_schedule.dart';

void main() {
  group('computeReminderTimes', () {
    test('hourly reminders from 09:00 to 22:00 include both ends', () {
      final times = computeReminderTimes(
        startTime: '09:00',
        endTime: '22:00',
        intervalMinutes: 60,
      );
      expect(times.length, 14);
      expect(times.first, const ReminderTime(9, 0));
      expect(times.last, const ReminderTime(22, 0));
    });

    test('30 minute interval keeps the minutes', () {
      final times = computeReminderTimes(
        startTime: '08:15',
        endTime: '09:15',
        intervalMinutes: 30,
      );
      expect(times, const [
        ReminderTime(8, 15),
        ReminderTime(8, 45),
        ReminderTime(9, 15),
      ]);
    });

    test('90 minute interval rolls over the hour', () {
      final times = computeReminderTimes(
        startTime: '09:00',
        endTime: '12:00',
        intervalMinutes: 90,
      );
      expect(times, const [
        ReminderTime(9, 0),
        ReminderTime(10, 30),
        ReminderTime(12, 0),
      ]);
    });

    test('window that crosses midnight continues into the next day', () {
      final times = computeReminderTimes(
        startTime: '22:00',
        endTime: '01:00',
        intervalMinutes: 60,
      );
      expect(times, const [
        ReminderTime(22, 0),
        ReminderTime(23, 0),
        ReminderTime(0, 0),
        ReminderTime(1, 0),
      ]);
    });

    test('invalid input or non-positive interval schedules nothing', () {
      expect(
        computeReminderTimes(startTime: 'bad', endTime: '22:00', intervalMinutes: 60),
        isEmpty,
      );
      expect(
        computeReminderTimes(startTime: '09:00', endTime: '25:00', intervalMinutes: 60),
        isEmpty,
      );
      expect(
        computeReminderTimes(startTime: '09:00', endTime: '22:00', intervalMinutes: 0),
        isEmpty,
      );
    });

    test('never exceeds the per-day cap', () {
      final times = computeReminderTimes(
        startTime: '00:00',
        endTime: '23:59',
        intervalMinutes: 1,
      );
      expect(times.length, maxRemindersPerDay);
    });
  });

  group('nextOccurrenceComponents', () {
    test('later today stays today', () {
      final c = nextOccurrenceComponents(
        DateTime(2026, 12, 29, 8, 0),
        const ReminderTime(9, 30),
      );
      expect(c, (year: 2026, month: 12, day: 29, hour: 9, minute: 30));
    });

    test('time already passed moves to tomorrow, across month end', () {
      final c = nextOccurrenceComponents(
        DateTime(2026, 12, 31, 9, 30),
        const ReminderTime(9, 30),
      );
      expect(c, (year: 2027, month: 1, day: 1, hour: 9, minute: 30));
    });
  });
}
