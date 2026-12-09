import 'package:web/web.dart' as web;

String _normalizeDigits(String input) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final buf = StringBuffer();
  for (int i = 0; i < input.length; i++) {
    final ch = input[i];
    final aIdx = arabic.indexOf(ch);
    if (aIdx != -1) {
      buf.write(aIdx);
      continue;
    }
    final pIdx = persian.indexOf(ch);
    if (pIdx != -1) {
      buf.write(pIdx);
      continue;
    }
    buf.write(ch);
  }
  return buf.toString();
}

String _formatWhatsAppPhone(String phone) {
  String clean = _normalizeDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
  if (clean.startsWith('+')) clean = clean.substring(1);
  if (clean.startsWith('00')) clean = clean.substring(2);
  if (clean.startsWith('01') && clean.length == 11) {
    clean = '2$clean';
  } else if (clean.startsWith('1') && clean.length == 10) {
    clean = '20$clean';
  }
  return clean;
}

void launchSmsUri(String phone, String message) {
  try {
    final cleanPhone = _normalizeDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
    final encoded = Uri.encodeComponent(message);
    final uri = 'sms:$cleanPhone?body=$encoded';
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = uri;
    anchor.target = '_blank';
    anchor.rel = 'noopener noreferrer';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
  } catch (_) {}
}

void launchWhatsAppUri(String phone, String message) {
  try {
    final cleanPhone = _formatWhatsAppPhone(phone);
    final encoded = Uri.encodeComponent(message.trim());
    final uri = cleanPhone.isNotEmpty
        ? 'https://api.whatsapp.com/send?phone=$cleanPhone&text=$encoded'
        : 'https://api.whatsapp.com/send?text=$encoded';
    final win = web.window.open(uri, '_blank');
    if (win == null) {
      final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
      anchor.href = uri;
      anchor.target = '_blank';
      anchor.rel = 'noopener noreferrer';
      web.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
    }
  } catch (_) {}
}

void launchPhoneCallUri(String phone) {
  try {
    final cleanPhone = _normalizeDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = 'tel:$cleanPhone';
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = uri;
    anchor.target = '_blank';
    anchor.rel = 'noopener noreferrer';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
  } catch (_) {}
}
