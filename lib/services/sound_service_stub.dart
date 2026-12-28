import 'package:flutter/services.dart';

void playNotificationAlert([String soundType = 'general']) {
  SystemSound.play(SystemSoundType.alert);
}

String getNotificationPermission() => 'unsupported';

Future<String> requestNotificationPermission() async => 'unsupported';

void showOsNotification(String title, String body, String tag, String soundType) {
  playNotificationAlert(soundType);
}

void syncSwContext(String role, String? lastUpdated, bool offersBlocked) {}

void setAppBadge(int count) {}
