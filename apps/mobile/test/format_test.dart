import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/core/format/format.dart';

void main() {
  test('paise -> rupees with Indian grouping', () {
    expect(formatPaise(18500000), '₹1,85,000');
    expect(formatPaise(50000), '₹500');
    expect(formatPaise(485000), '₹4,850');
    expect(formatPaise(4200000), '₹42,000');
    expect(formatPaise(123456700), '₹12,34,567');
    expect(formatPaise(0), '₹0');
    expect(formatPaise(12050), '₹120.50');
    expect(formatPaise(-240000), '-₹2,400');
  });

  test('quantities drop trailing .0', () {
    expect(formatQty(8.0), '8');
    expect(formatQty(2.5), '2.5');
  });

  test('Hindi and English dates', () {
    expect(formatDate('2026-11-20', 'hi'), '20 नवंबर 2026');
    expect(formatDate('2026-11-20T06:00:00+05:30', 'en'), '20 Nov 2026');
    expect(formatDate('2026-03-05', 'hi'), '5 मार्च 2026');
    expect(formatMonth('2026-11', 'hi'), 'नवंबर 2026');
  });
}
