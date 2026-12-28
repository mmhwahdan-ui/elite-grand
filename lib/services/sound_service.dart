import 'sound_service_stub.dart'
    if (dart.library.js_interop) 'sound_service_web.dart' as sound_impl;

class SoundService {
  static void playNotificationSound([String soundType = 'general']) {
    try {
      sound_impl.playNotificationAlert(soundType);
    } catch (_) {}
  }

  /// صوت عالي جداً للشات الداخلي للإدارة
  static void playAdminChatSound() => playNotificationSound('admin_chat');

  /// صوت عالي احتفالي لفرصة حالة تمريض جديدة
  static void playOpportunitySound() => playNotificationSound('opportunity');

  /// صوت عالي مميز لرسالة خاصة من الإدارة لمقدم الخدمة
  static void playAdminMessageSound() => playNotificationSound('admin_message');

  /// صوت عالي مميز لتقفيل الحساب الأسبوعي يوم الخميس
  static void playWeeklySettlementSound() => playNotificationSound('weekly_settlement');

  /// حالة إذن إشعارات الهاتف/المتصفح ('granted' | 'denied' | 'default' | 'unsupported')
  static String getNotificationPermission() {
    try {
      return sound_impl.getNotificationPermission();
    } catch (_) {
      return 'unsupported';
    }
  }

  /// طلب تفعيل إشعارات الهاتف بالصوت في الخلفية
  static Future<String> requestNotificationPermission() async {
    try {
      return await sound_impl.requestNotificationPermission();
    } catch (_) {
      return 'denied';
    }
  }

  /// إرسال إشعار نظام حقيقي على الهاتف (يظهر على شاشة القفل وبالصوت والاهتزاز حتى والتطبيق في الخلفية)
  static void showOsNotification({
    required String title,
    required String body,
    String tag = 'elite-grand',
    String soundType = 'general',
  }) {
    try {
      sound_impl.showOsNotification(title, body, tag, soundType);
    } catch (_) {
      playNotificationSound(soundType);
    }
  }

  /// إبلاغ الـ Service Worker بدور المستخدم وآخر تحديث لدعم الفحص في الخلفية
  static void syncSwContext({required String role, String? lastUpdated, bool offersBlocked = false}) {
    try {
      sound_impl.syncSwContext(role, lastUpdated, offersBlocked);
    } catch (_) {}
  }

  /// تحديث رقم الشارة الحمراء على أيقونة التطبيق المثبت على الهاتف
  static void setAppBadge(int count) {
    try {
      sound_impl.setAppBadge(count);
    } catch (_) {}
  }
}
