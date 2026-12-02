/// Whether [value] is a Sri Lankan phone number the server will accept, however it is typed:
/// 077 123 4567, 0771234567, +94 77 123 4567, 0094771234567. The server stores it as +94 77 123 4567.
bool isSriLankanPhone(String value) {
  final text = value.trim();
  if (text.isEmpty || text.length > 25 || !RegExp(r'^[+0-9 ()-]+$').hasMatch(text)) return false;
  var digits = text.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('0094')) {
    digits = digits.substring(4);
  } else if (digits.startsWith('94') && digits.length == 11) {
    digits = digits.substring(2);
  } else if (digits.startsWith('0') && digits.length == 10) {
    digits = digits.substring(1);
  } else if (text.startsWith('+') && digits.startsWith('940') && digits.length == 12) {
    digits = digits.substring(3);
  }
  return RegExp(r'^[1-9][0-9]{8}$').hasMatch(digits);
}

const phoneHint = 'Enter a Sri Lankan number, like 077 123 4567.';
