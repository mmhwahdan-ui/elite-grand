import 'dart:math';
import 'location_service_stub.dart'
    if (dart.library.js_interop) 'location_service_web.dart' as platform;

class GeoLocationResult {
  /// الحد الأقصى المسموح به لدقة الموقع الجغرافي عند إثبات الحضور (150 متر).
  static const double maxAllowedPreciseAccuracyMeters = 150.0;

  /// الحد الأقصى المسموح به لدخول التطبيق داخل المباني المغلقة (300 متر) — مع استمرار رفض الموقع التقريبي (> 300م مثل 2000م) تماماً!
  static const double maxAllowedLoginAccuracyMeters = 300.0;

  final double latitude;
  final double longitude;
  final double? accuracy;
  final DateTime timestamp;
  final bool isSuccess;
  final String? errorMessage;

  GeoLocationResult({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    DateTime? timestamp,
    this.isSuccess = true,
    this.errorMessage,
  }) : timestamp = timestamp ?? DateTime.now();

  factory GeoLocationResult.error(String msg, {double? accuracy}) {
    return GeoLocationResult(
      latitude: 0.0,
      longitude: 0.0,
      accuracy: accuracy,
      isSuccess: false,
      errorMessage: msg,
    );
  }

  /// هل الإحداثيات حقيقية وصالحة (ليست صفرية ولا في المحيط)
  bool get hasValidCoordinates =>
      isSuccess &&
      latitude != 0.0 &&
      longitude != 0.0 &&
      latitude.abs() > 0.001 &&
      longitude.abs() > 0.001;

  /// هل الموقع دقيق فعلاً (GPS حقيقي <= 150 متر) ومقبول لإثبات الحضور عند العميل؟
  bool get isPreciseEnough =>
      hasValidCoordinates &&
      accuracy != null &&
      accuracy! > 0 &&
      accuracy! <= maxAllowedPreciseAccuracyMeters;

  /// هل الموقع مقبول لفتح التطبيق والدخول (داخل المباني حتى 300 متر، مع رفض الموقع التقريبي > 300 متر)؟
  bool get isAcceptableForLogin =>
      hasValidCoordinates &&
      accuracy != null &&
      accuracy! > 0 &&
      accuracy! <= maxAllowedLoginAccuracyMeters;

  /// هل الهاتف يرسل "موقع تقريبي / Approximate" مرفوض (> 300 متر)؟
  bool get isApproximateLocation =>
      accuracy != null && accuracy! > maxAllowedLoginAccuracyMeters;

  /// هل دقة التحديد ممتازة (GPS أقمار صناعية <= 35 متر)
  bool get isHighPrecision => hasValidCoordinates && (accuracy != null && accuracy! <= 35.0);

  /// هل دقة التحديد مقبولة (واي فاي / A-GPS <= 150 متر)
  bool get isModeratePrecision =>
      hasValidCoordinates &&
      (accuracy != null && accuracy! > 35.0 && accuracy! <= maxAllowedPreciseAccuracyMeters);

  /// هل دقة التحديد تقريبية / مرفوضة (> 150 متر)
  bool get isCoarsePrecision =>
      !hasValidCoordinates || accuracy == null || accuracy! > maxAllowedPreciseAccuracyMeters;

  /// وصف الدقة بالعربية
  String get accuracyDescriptionArabic {
    if (!hasValidCoordinates) return errorMessage ?? 'فشل تحديد الموقع الدقيق — يرجى تفعيل الموقع الدقيق (Precise GPS)';
    if (accuracy == null) return '⚠️ لم يتم التحقق من دقة الـ GPS — يرجى تفعيل الموقع الدقيق';
    final acc = accuracy!.toStringAsFixed(0);
    if (accuracy! <= 35) return '🎯 دقة ممتازة (GPS أقمار صناعية: ±$acc متر)';
    if (accuracy! <= maxAllowedPreciseAccuracyMeters) return '🟢 دقة جيدة ومقبولة (±$acc متر)';
    return '🛑 موقع تقريبي مرفوض (±$acc متر) — يرجى تفعيل «الموقع الدقيق / Precise Location» من إعدادات الموبايل!';
  }

  String? get googleMapsUrl => hasValidCoordinates ? 'https://www.google.com/maps?q=$latitude,$longitude' : null;

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'timestamp': timestamp.toIso8601String(),
      'isSuccess': isSuccess,
    };
  }

  factory GeoLocationResult.fromMap(Map<String, dynamic> map) {
    return GeoLocationResult(
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      accuracy: (map['accuracy'] as num?)?.toDouble(),
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp']) ?? DateTime.now()
          : DateTime.now(),
      isSuccess: map['isSuccess'] ?? true,
    );
  }
}

class LocationService {
  /// كشف نوع الشبكة الحالية ('wifi' | 'cellular' | 'unknown')
  static String getNetworkType() => platform.getPlatformNetworkType();

  /// هل الهاتف متصل حالياً بشبكة واي فاي (Wi-Fi)؟ (ممنوع لمقدمي الخدمة لضمان دقة الـ GPS)
  static bool isUsingWifi() => getNetworkType() == 'wifi';

  /// هل الهاتف متصل ببيانات الموبايل (4G/5G)؟
  static bool isUsingCellular() => getNetworkType() == 'cellular';

  /// جلب الموقع الجغرافي الدقيق (افتراضياً <= 150م للحضور، أو 300م لدخول المباني المغلقة) — يرفض الموقع التقريبي تماماً
  static Future<GeoLocationResult?> getCurrentLocation({
    double maxAccuracyMeters = GeoLocationResult.maxAllowedPreciseAccuracyMeters,
  }) async {
    return await platform.getPlatformLocation(maxAccuracyMeters: maxAccuracyMeters);
  }

  /// فتح إحداثيات الموقع على خرائط Google Maps
  static void openCoordinatesOnMap(double lat, double lng) {
    final url = 'https://www.google.com/maps?q=$lat,$lng';
    openMapUrl(url);
  }

  /// فتح رابط الخريطة في تبويب مستقل
  static void openMapUrl(String url) {
    platform.openPlatformMap(url);
  }

  /// حساب المسافة بين نقطتين بالأمتار (Haversine Formula)
  static double calculateDistanceInMeters(double lat1, double lon1, double lat2, double lon2) {
    const p = 0.017453292519943295; // Math.PI / 180
    final a = 0.5 - cos((lat2 - lat1) * p) / 2 +
        cos(lat1 * p) * cos(lat2 * p) * (1 - cos((lon2 - lon1) * p)) / 2;
    return 12742000 * asin(sqrt(a));
  }
}
