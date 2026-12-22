/// A calendar file (.ics) built from the term's schedule, so it can be imported
/// into Google Calendar, Outlook or the phone's own calendar.
library;

class IcsEvent {
  final String title;
  final DateTime start;
  final DateTime end;
  final String? place;
  final String? description;
  final int remindMinutes;

  const IcsEvent({
    required this.title,
    required this.start,
    required this.end,
    this.place,
    this.description,
    this.remindMinutes = 0,
  });
}

String _stamp(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  // Written as local time with a floating timezone, which every calendar reads
  // in the device's own zone.
  return '${d.year}${two(d.month)}${two(d.day)}T${two(d.hour)}${two(d.minute)}00';
}

String _escape(String s) => s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');

/// Builds the .ics file. Each event carries its own reminder when one is set.
String buildIcs(List<IcsEvent> events, {String calendarName = 'MedQ teaching schedule'}) {
  final out = StringBuffer();
  out.writeln('BEGIN:VCALENDAR');
  out.writeln('VERSION:2.0');
  out.writeln('PRODID:-//MedQ//Teaching schedule//EN');
  out.writeln('CALSCALE:GREGORIAN');
  out.writeln('X-WR-CALNAME:${_escape(calendarName)}');
  for (var i = 0; i < events.length; i++) {
    final e = events[i];
    out.writeln('BEGIN:VEVENT');
    out.writeln('UID:medq-${e.start.millisecondsSinceEpoch}-$i@medq');
    out.writeln('DTSTAMP:${_stamp(DateTime.now())}');
    out.writeln('DTSTART:${_stamp(e.start)}');
    out.writeln('DTEND:${_stamp(e.end)}');
    out.writeln('SUMMARY:${_escape(e.title)}');
    if ((e.place ?? '').isNotEmpty) out.writeln('LOCATION:${_escape(e.place!)}');
    if ((e.description ?? '').isNotEmpty) out.writeln('DESCRIPTION:${_escape(e.description!)}');
    if (e.remindMinutes > 0) {
      out.writeln('BEGIN:VALARM');
      out.writeln('ACTION:DISPLAY');
      out.writeln('DESCRIPTION:${_escape(e.title)}');
      out.writeln('TRIGGER:-PT${e.remindMinutes}M');
      out.writeln('END:VALARM');
    }
    out.writeln('END:VEVENT');
  }
  out.writeln('END:VCALENDAR');
  return out.toString();
}
