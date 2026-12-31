/// تنسيق موحد للتواريخ في كامل البرنامج مع إظهار اسم اليوم بالعربي للتأكيد
/// مثال: الإثنين 2026/12/28  |  الإثنين 2026/12/28 • 08:30 م
class ArabicDateFmt {
  final String _mode;
  const ArabicDateFmt._(this._mode);

  /// الإثنين 2026/12/28
  static const ArabicDateFmt date = ArabicDateFmt._('date');

  /// الإثنين 28/12/2026
  static const ArabicDateFmt dmy = ArabicDateFmt._('dmy');

  /// الإثنين 12/28
  static const ArabicDateFmt shortDate = ArabicDateFmt._('shortDate');

  /// الإثنين 2026/12/28 • 08:30 م
  static const ArabicDateFmt dateTime = ArabicDateFmt._('dateTime');

  /// 08:30 م
  static const ArabicDateFmt time = ArabicDateFmt._('time');

  static const List<String> _weekdays = [
    'الإثنين', // 1
    'الثلاثاء', // 2
    'الأربعاء', // 3
    'الخميس', // 4
    'الجمعة', // 5
    'السبت', // 6
    'الأحد', // 7
  ];

  static String weekday(DateTime dt) => _weekdays[(dt.weekday - 1).clamp(0, 6)];

  static String formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${weekday(dt)} $y/$m/$d';
  }

  static String formatDmy(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${weekday(dt)} $d/$m/$y';
  }

  static String formatShort(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${weekday(dt)} $m/$d';
  }

  static String formatTime(DateTime dt) {
    final h12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final min = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'م' : 'ص';
    return '${h12.toString().padLeft(2, '0')}:$min $period';
  }

  static String formatDateTime(DateTime dt) => '${formatDate(dt)} • ${formatTime(dt)}';

  String format(DateTime dt) {
    switch (_mode) {
      case 'dmy':
        return formatDmy(dt);
      case 'shortDate':
        return formatShort(dt);
      case 'dateTime':
        return formatDateTime(dt);
      case 'time':
        return formatTime(dt);
      case 'date':
      default:
        return formatDate(dt);
    }
  }
}
