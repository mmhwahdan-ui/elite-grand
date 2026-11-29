import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'location_service.dart';

Future<GeoLocationResult?> getPlatformLocation() async {
  // المحاولة الأولى: دقة عالية (أقمار صناعية GPS + شبكات، مهلة 10 ثوانٍ، سماح بذاكرة تخزين 30 ثانية)
  final highAccuracyRes = await _requestPosition(
    enableHighAccuracy: true,
    timeoutMs: 10000,
    maxAgeMs: 30000,
  );

  if (highAccuracyRes != null && highAccuracyRes.hasValidCoordinates) {
    return highAccuracyRes;
  }

  // المحاولة الثانية الاحتياطية (مهمة جداً داخل المباني والمستشفيات):
  // الاستعانة بشبكة المحمول والواي فاي (A-GPS / Network Triangulation) بمهلة 8 ثوانٍ
  final fallbackRes = await _requestPosition(
    enableHighAccuracy: false,
    timeoutMs: 8000,
    maxAgeMs: 120000,
  );

  if (fallbackRes != null && fallbackRes.hasValidCoordinates) {
    return fallbackRes;
  }

  // في حال فشل المحاولتين، نعيد تفاصيل الخطأ لتوجيه المستخدم
  return fallbackRes ?? highAccuracyRes ?? GeoLocationResult.error('تعذر تحديد الموقع الجغرافي، يرجى تفعيل الـ GPS في هاتفك');
}

Future<GeoLocationResult?> _requestPosition({
  required bool enableHighAccuracy,
  required int timeoutMs,
  required int maxAgeMs,
}) {
  final completer = Completer<GeoLocationResult?>();
  Timer? safetyTimer;

  safetyTimer = Timer(Duration(milliseconds: timeoutMs + 1000), () {
    if (!completer.isCompleted) {
      completer.complete(GeoLocationResult.error('استغرقت محاولة التقاط الـ GPS وقتاً أطول من المتوقع'));
    }
  });

  try {
    web.window.navigator.geolocation.getCurrentPosition(
      (web.GeolocationPosition pos) {
        safetyTimer?.cancel();
        final lat = pos.coords.latitude;
        final lng = pos.coords.longitude;
        final acc = pos.coords.accuracy;

        if (!completer.isCompleted) {
          if (lat != 0.0 && lng != 0.0 && lat.abs() > 0.001 && lng.abs() > 0.001) {
            completer.complete(GeoLocationResult(
              latitude: lat,
              longitude: lng,
              accuracy: acc,
              timestamp: DateTime.now(),
              isSuccess: true,
            ));
          } else {
            completer.complete(GeoLocationResult.error('تم استقبال إحداثيات صفرية غير صالحة'));
          }
        }
      }.toJS,
      (web.GeolocationPositionError err) {
        safetyTimer?.cancel();
        if (!completer.isCompleted) {
          String msg = 'تعذر تحديد الموقع الجغرافي';
          switch (err.code) {
            case 1:
              msg = 'تم رفض إذن الوصول للموقع الجغرافي. يرجى السماح للمتصفح بالوصول للموقع.';
              break;
            case 2:
              msg = 'تعذر تحديد موقع الجهاز، يرجى التأكد من تشغيل الـ GPS.';
              break;
            case 3:
              msg = 'انتهت مهلة البحث عن إشارة الـ GPS.';
              break;
            default:
              if (err.message.isNotEmpty) msg = err.message;
          }
          completer.complete(GeoLocationResult.error(msg));
        }
      }.toJS,
      web.PositionOptions(
        enableHighAccuracy: enableHighAccuracy,
        timeout: timeoutMs,
        maximumAge: maxAgeMs,
      ),
    );
  } catch (e) {
    safetyTimer.cancel();
    if (!completer.isCompleted) {
      completer.complete(GeoLocationResult.error('خطأ في طلب الموقع: $e'));
    }
  }

  return completer.future;
}

void openPlatformMap(String url) {
  try {
    web.window.open(url, '_blank');
  } catch (_) {}
}
