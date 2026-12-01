import 'package:intl/intl.dart';

final _lkr = NumberFormat('#,##0', 'en_US');

/// Formats an amount in rupees, e.g. `Rs 4,850`.
/// Zero is written as a plain zero: on the web, `-0` would otherwise print as "Rs -0".
String rs(num amount) => 'Rs ${_lkr.format(amount == 0 ? 0 : amount)}';

/// "1 item", "3 items".
String itemCount(int n) => '$n ${n == 1 ? 'item' : 'items'}';

String orderDate(DateTime d) {
  final now = DateTime.now();
  final isToday = d.year == now.year && d.month == now.month && d.day == now.day;
  final time = DateFormat('h:mm a').format(d);
  if (isToday) return 'Today, $time';
  return '${DateFormat('EEE, d MMM').format(d)} · $time';
}
