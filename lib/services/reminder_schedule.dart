/// Pure helpers that decide *when* water reminders should fire.
///
/// Kept free of plugin calls so the schedule can be unit tested.
library;

/// A wall-clock time of day (24h).
class ReminderTime {
  final int hour;
  final int minute;
  const ReminderTime(this.hour, this.minute);

  int get minutesOfDay => hour * 60 + minute;

  @override
  bool operator ==(Object other) =>
      other is ReminderTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// Parses "HH:MM" (24h). Returns null when the value is malformed.
ReminderTime? parseReminderTime(String value) {
  final parts = value.trim().split(':');
  if (parts.length < 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return ReminderTime(hour, minute);
}

/// Upper bound on reminders per day. iOS keeps at most 64 pending local
/// notifications per app, so stay well below that.
const int maxRemindersPerDay = 60;

/// Returns the reminder times between [startTime] and [endTime] (inclusive),
/// spaced [intervalMinutes] apart.
///
/// When the end time is earlier than the start time the window is treated as
/// spanning midnight (e.g. 22:00 -> 06:00). Invalid input or a non-positive
/// interval yields an empty list instead of looping forever.
List<ReminderTime> computeReminderTimes({
  required String startTime,
  required String endTime,
  required int intervalMinutes,
}) {
  final start = parseReminderTime(startTime);
  final end = parseReminderTime(endTime);
  if (start == null || end == null || intervalMinutes <= 0) {
    return const [];
  }

  final startMin = start.minutesOfDay;
  var endMin = end.minutesOfDay;
  if (endMin < startMin) {
    endMin += 24 * 60; // window crosses midnight
  }

  final result = <ReminderTime>[];
  for (var m = startMin; m <= endMin; m += intervalMinutes) {
    final ofDay = m % (24 * 60);
    result.add(ReminderTime(ofDay ~/ 60, ofDay % 60));
    if (result.length >= maxRemindersPerDay) break;
  }
  return result;
}

/// Calendar components of the next moment strictly after [now] at which
/// [time] occurs. [now] is the current wall-clock time in the device's zone.
/// Calendar arithmetic (day + 1) keeps this correct across month ends and
/// daylight-saving changes.
({int year, int month, int day, int hour, int minute}) nextOccurrenceComponents(
  DateTime now,
  ReminderTime time,
) {
  final today = DateTime(now.year, now.month, now.day, time.hour, time.minute);
  final chosen = today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
  return (
    year: chosen.year,
    month: chosen.month,
    day: chosen.day,
    hour: chosen.hour,
    minute: chosen.minute,
  );
}
