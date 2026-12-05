// Formatting at the edge only: values arrive computed (integer paise, ISO dates in IST).

/// Integer paise -> "₹1,85,000" (Indian grouping). Paise shown only when non-zero.
String formatPaise(int paise) {
  final neg = paise < 0;
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final rem = abs % 100;
  final out =
      '₹${_indianGroup(rupees)}'
      '${rem == 0 ? '' : '.${rem.toString().padLeft(2, '0')}'}';
  return neg ? '-$out' : out;
}

String _indianGroup(int n) {
  final s = n.toString();
  if (s.length <= 3) return s;
  final head = s.substring(0, s.length - 3);
  final tail = s.substring(s.length - 3);
  final groups = <String>[];
  for (var i = head.length; i > 0; i -= 2) {
    groups.insert(0, head.substring(i < 2 ? 0 : i - 2, i));
  }
  return '${groups.join(',')},$tail';
}

/// Quantity without a trailing ".0": 8.0 -> "8", 2.5 -> "2.5".
String formatQty(num qty) =>
    qty == qty.roundToDouble() ? qty.round().toString() : qty.toString();

const _monthsHi = [
  'जनवरी', 'फ़रवरी', 'मार्च', 'अप्रैल', 'मई', 'जून', //
  'जुलाई', 'अगस्त', 'सितंबर', 'अक्टूबर', 'नवंबर', 'दिसंबर',
];
const _monthsEn = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "2026-11-20" (or a full IST timestamp) -> "20 नवंबर 2026" / "20 Nov 2026".
String formatDate(String iso, String lang) {
  final p = iso.substring(0, 10).split('-');
  final month = (lang == 'hi' ? _monthsHi : _monthsEn)[int.parse(p[1]) - 1];
  return '${int.parse(p[2])} $month ${p[0]}';
}

/// "2026-11" -> "नवंबर 2026" / "Nov 2026".
String formatMonth(String yyyyMm, String lang) {
  final p = yyyyMm.split('-');
  final month = (lang == 'hi' ? _monthsHi : _monthsEn)[int.parse(p[1]) - 1];
  return '$month ${p[0]}';
}

/// "2026-12-03" -> "3 दिसंबर" / "3 Dec" (no year, for lines that say "today's price").
String formatDayMonth(String iso, String lang) {
  final p = iso.substring(0, 10).split('-');
  final month = (lang == 'hi' ? _monthsHi : _monthsEn)[int.parse(p[1]) - 1];
  return '${int.parse(p[2])} $month';
}
