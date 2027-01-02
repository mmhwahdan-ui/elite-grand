import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;
import 'location_service.dart';

/// كشف نوع اتصال الشبكة على متصفحات أندرويد Chrome (wifi / cellular / unknown)
/// في آيفون Safari يعيد 'unknown' لأن أبل تحجب Network Information API للخصوصية
String getPlatformNetworkType() {
  try {
    final nav = web.window.navigator as JSObject;
    final connAny = nav.getProperty('connection'.toJS) ??
        nav.getProperty('mozConnection'.toJS) ??
        nav.getProperty('webkitConnection'.toJS);
    if (connAny == null || connAny.isUndefinedOrNull) return 'unknown';
    final conn = connAny as JSObject;
    final typeAny = conn.getProperty('type'.toJS);
    if (typeAny != null && !typeAny.isUndefinedOrNull && typeAny.isA<JSString>()) {
      final t = (typeAny as JSString).toDart.toLowerCase().trim();
      if (t == 'wifi' || t == 'cellular' || t == 'none' || t == 'ethernet') {
        return t;
      }
    }
  } catch (_) {}
  return 'unknown';
}

/// التقاط الموقع الجغرافي الدقيق فقط (GPS حقيقي <= 150 متر).
/// - ممنوع تماماً استخدام الموقع التقريبي (enableHighAccuracy: false) أو الكاش القديم (maximumAge: 0).
/// - يستخدم watchPosition لالتقاط أفضل قراءة خلال بضع ثوانٍ:
///   • لو وصلت قراءة <= 60 متر يكتفي بها فوراً خلال أقل من ثانية.
///   • لو وصلت قراءة بين 60 و 150 متر ينتظر 3.5 ثانية إضافية لتحسين الدقة ثم يعتمد أدق قراءة.
///   • لو الموبايل بيبعت «موقع تقريبي» (> 150 متر مثل 2000 متر) يرفضه تماماً ويرجع رسالة واضحة للمستخدم لتفعيل Precise Location!
Future<GeoLocationResult?> getPlatformLocation({
  double maxAccuracyMeters = GeoLocationResult.maxAllowedPreciseAccuracyMeters,
}) async {
  final completer = Completer<GeoLocationResult?>();
  int? watchId;
  Timer? hardTimer;
  Timer? refineTimer;

  GeoLocationResult? bestPrecise;
  double? bestCoarseAcc;
  String? lastError;

  final ua = web.window.navigator.userAgent.toLowerCase();
  final bool isInAppBrowser = ua.contains('whatsapp') || ua.contains('fban') || ua.contains('fbav') || ua.contains('instagram') || ua.contains('wv');
  final String inAppHint = isInAppBrowser
      ? '\n⚠️ تنبيه مهم: يبدو أنك فتحت الرابط من داخل متصفح واتساب/فيسبوك — اضغط النقاط الثلاث (⋮) بالأعلى واختر «فتح في Chrome / Safari» ليعمل الـ GPS فوراً!'
      : '';

  void finish(GeoLocationResult res) {
    hardTimer?.cancel();
    refineTimer?.cancel();
    if (watchId != null) {
      try {
        web.window.navigator.geolocation.clearWatch(watchId!);
      } catch (_) {}
      watchId = null;
    }
    if (!completer.isCompleted) {
      completer.complete(res);
    }
  }

  void finalizeBestOrReject() {
    if (bestPrecise != null && bestPrecise!.hasValidCoordinates && (bestPrecise!.accuracy ?? 999999) <= maxAccuracyMeters) {
      finish(bestPrecise!);
      return;
    }
    if (bestCoarseAcc != null) {
      final accStr = bestCoarseAcc!.toStringAsFixed(0);
      finish(GeoLocationResult.error(
        '🛑 هاتفك يرسل «موقع تقريبي» فقط (±$accStr متر) وهو مرفوض تماماً!\n'
        'لتشغيل البرنامج يجب تفعيل «الموقع الدقيق / Precise Location»:\n'
        '• أندرويد: إعدادات الموبايل ← التطبيقات ← Chrome ← الأذونات ← الموقع ← فعّل «استخدام الموقع الدقيق (Use precise location)».\n'
        '• آيفون: الإعدادات ← الخصوصية ← خدمات الموقع ← Safari ← فعّل «الموقع الدقيق (Precise Location)».$inAppHint',
        accuracy: bestCoarseAcc,
      ));
      return;
    }
    finish(GeoLocationResult.error(
      '${lastError ?? 'تعذر التقاط إشارة GPS دقيقة، يرجى تفعيل الـ GPS والموقع الدقيق في هاتفك والمحاولة مرة أخرى.'}$inAppHint',
    ));
  }

  hardTimer = Timer(const Duration(seconds: 12), finalizeBestOrReject);

  try {
    watchId = web.window.navigator.geolocation.watchPosition(
      (web.GeolocationPosition pos) {
        final lat = pos.coords.latitude;
        final lng = pos.coords.longitude;
        final acc = pos.coords.accuracy;

        if (lat == 0.0 || lng == 0.0 || lat.abs() <= 0.001 || lng.abs() <= 0.001) {
          return;
        }

        if (acc > 0 && acc <= maxAccuracyMeters) {
          final candidate = GeoLocationResult(
            latitude: lat,
            longitude: lng,
            accuracy: acc,
            timestamp: DateTime.now(),
            isSuccess: true,
          );
          if (bestPrecise == null || acc < (bestPrecise!.accuracy ?? 999999)) {
            bestPrecise = candidate;
          }
          // دقة ممتازة (<= 60 متر): اقبلها فوراً بدون تأخير!
          if (acc <= 60.0) {
            finish(bestPrecise!);
            return;
          }
          // دقة مقبولة (60–150 متر): امنح القمر الصناعي 3.5 ثانية لتحسينها أكثر ثم اعتمد الأفضل
          refineTimer ??= Timer(const Duration(milliseconds: 3500), () {
            if (bestPrecise != null) finish(bestPrecise!);
          });
        } else {
          // قراءة تقريبية مرفوضة (> 150 متر مثل 2000 متر في أندرويد/آيفون)
          if (bestCoarseAcc == null || acc < bestCoarseAcc!) {
            bestCoarseAcc = acc;
          }
          // لا ننهي فوراً في أول ثانية (أحياناً أول عينة تكون شبكة ثم يصل GPS حقيقي بعدها بثانيتين)
          // لكن بعد 4.5 ثانية بدون قراءة دقيقة ننهي بالرفض الواضح
          refineTimer ??= Timer(const Duration(milliseconds: 4500), () {
            if (bestPrecise != null) {
              finish(bestPrecise!);
            } else {
              finalizeBestOrReject();
            }
          });
        }
      }.toJS,
      (web.GeolocationPositionError err) {
        switch (err.code) {
          case 1:
            lastError = 'تم رفض إذن الوصول للموقع الجغرافي. يرجى السماح للمتصفح بالوصول للموقع وتفعيل «الموقع الدقيق / Precise Location».';
            finish(GeoLocationResult.error(lastError!));
            break;
          case 2:
            lastError = 'تعذر تحديد موقع الجهاز، يرجى التأكد من تشغيل الـ GPS والموقع الدقيق في الهاتف.';
            break;
          case 3:
            lastError = 'انتهت مهلة التقاط إشارة الـ GPS الدقيقة. يرجى الاقتراب من نافذة أو التأكد من تفعيل الموقع الدقيق.';
            break;
          default:
            lastError = err.message.isNotEmpty ? err.message : 'تعذر تحديد الموقع الجغرافي الدقيق.';
        }
      }.toJS,
      web.PositionOptions(
        enableHighAccuracy: true,
        timeout: 11000,
        maximumAge: 0,
      ),
    );
  } catch (e) {
    finish(GeoLocationResult.error('خطأ في طلب الموقع الجغرافي الدقيق: $e'));
  }

  return completer.future;
}

void openPlatformMap(String url) {
  try {
    web.window.open(url, '_blank');
  } catch (_) {}
}
