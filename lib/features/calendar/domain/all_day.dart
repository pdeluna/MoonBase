/// The stored `startAt` of an all-day event on the calendar date of [day]:
/// 12:00 UTC, which falls on that same date from UTC-12 to UTC+11.
DateTime allDayStartAt(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day, 12);
