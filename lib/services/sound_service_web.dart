import 'dart:js_interop';

@JS('playEliteGrandAlertSound')
external void _playEliteGrandAlertSound([JSString? soundType]);

@JS('getEliteGrandNotificationPermission')
external JSString? _getNotificationPermission();

@JS('requestEliteGrandNotificationPermission')
external JSPromise<JSString>? _requestNotificationPermission();

@JS('showEliteGrandOsNotification')
external void _showOsNotification(JSString title, JSString body, JSString tag, JSString soundType);

@JS('syncEliteGrandSwContext')
external void _syncSwContext(JSString role, JSString? lastUpdated, JSBoolean offersBlocked);

@JS('setEliteGrandAppBadge')
external void _setAppBadge(JSNumber count);

void playNotificationAlert([String soundType = 'general']) {
  try {
    _playEliteGrandAlertSound(soundType.toJS);
  } catch (_) {}
}

String getNotificationPermission() {
  try {
    return _getNotificationPermission()?.toDart ?? 'unsupported';
  } catch (_) {
    return 'unsupported';
  }
}

Future<String> requestNotificationPermission() async {
  try {
    final promise = _requestNotificationPermission();
    if (promise != null) {
      final res = await promise.toDart;
      return res.toDart;
    }
    return 'unsupported';
  } catch (_) {
    return 'denied';
  }
}

void showOsNotification(String title, String body, String tag, String soundType) {
  try {
    _showOsNotification(title.toJS, body.toJS, tag.toJS, soundType.toJS);
  } catch (_) {
    playNotificationAlert(soundType);
  }
}

void syncSwContext(String role, String? lastUpdated, bool offersBlocked) {
  try {
    _syncSwContext(role.toJS, lastUpdated?.toJS, offersBlocked.toJS);
  } catch (_) {}
}

void setAppBadge(int count) {
  try {
    _setAppBadge(count.toJS);
  } catch (_) {}
}
