import 'dart:math';

/// دعوة / تكليف تحرّك لمقدم خدمة (جديد أو سابق) للتوجه لمقر الحالة وإثبات الحضور عند الوصول
/// ملاحظة أمان: لا تحتوي الدعوة على رقم تليفون العميل إطلاقاً منعاً للتسريب.
class DispatchInvitationModel {
  /// أقصى مسافة مسموح بها لإثبات الحضور التلقائي من موبايل مقدم الخدمة عند توفر إحداثيات الحالة (500 متر)
  static const double maxCheckInDistanceMeters = 500.0;

  final String id;
  final String clientId;
  final String clientName;
  final String clientAddress;
  final String locationUrl;
  final double? clientLatitude;
  final double? clientLongitude;

  final String caregiverId;
  final String nurseName;
  final String nursePhone;

  final String shiftType;
  final double nurseDailyPrice;
  final DateTime scheduledDate;
  final String scheduledTimeLabel;
  final String notes;

  final String sentBy;
  final DateTime sentAt;

  /// 'pending' | 'en_route' | 'arrived_checked_in' | 'manual_checked_in' | 'cancelled'
  final String status;
  final DateTime? acceptedAt;
  final DateTime? arrivedAt;
  final double? arrivalLatitude;
  final double? arrivalLongitude;
  final double? arrivalAccuracy;
  final double? arrivalDistanceMeters;
  final String? manualCheckInBy;
  final String? manualCheckInReason;

  const DispatchInvitationModel({
    required this.id,
    required this.clientId,
    required this.clientName,
    this.clientAddress = '',
    this.locationUrl = '',
    this.clientLatitude,
    this.clientLongitude,
    this.caregiverId = '',
    required this.nurseName,
    this.nursePhone = '',
    this.shiftType = 'hours24',
    this.nurseDailyPrice = 0.0,
    required this.scheduledDate,
    this.scheduledTimeLabel = '',
    this.notes = '',
    this.sentBy = 'الإدارة',
    required this.sentAt,
    this.status = 'pending',
    this.acceptedAt,
    this.arrivedAt,
    this.arrivalLatitude,
    this.arrivalLongitude,
    this.arrivalAccuracy,
    this.arrivalDistanceMeters,
    this.manualCheckInBy,
    this.manualCheckInReason,
  });

  bool get isPending => status == 'pending';
  bool get isEnRoute => status == 'en_route';
  bool get isActive => status == 'pending' || status == 'en_route';
  bool get isCompleted => status == 'arrived_checked_in' || status == 'manual_checked_in';
  bool get isCancelled => status == 'cancelled';

  bool get hasClientCoordinates =>
      clientLatitude != null &&
      clientLongitude != null &&
      clientLatitude!.abs() > 0.001 &&
      clientLongitude!.abs() > 0.001;

  String get effectiveMapsUrl {
    final trimmed = locationUrl.trim();
    if (trimmed.isNotEmpty) return trimmed;
    if (hasClientCoordinates) {
      return 'https://www.google.com/maps?q=$clientLatitude,$clientLongitude';
    }
    if (clientAddress.trim().isNotEmpty) {
      return 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(clientAddress.trim())}';
    }
    return '';
  }

  String get statusArabic {
    switch (status) {
      case 'pending':
        return '⏳ بانتظار قبول مقدم الخدمة';
      case 'en_route':
        return '🚗 في الطريق إلى الحالة الآن';
      case 'arrived_checked_in':
        return '✅ وصل وأثبت الحضور بالـ GPS';
      case 'manual_checked_in':
        return '✅ تم إثبات الحضور يدوياً من الإدارة';
      case 'cancelled':
        return '❌ ملغاة';
      default:
        return status;
    }
  }

  String get shiftTypeArabic {
    switch (shiftType) {
      case 'hours8':
        return 'وردية 8 ساعات';
      case 'hours10':
        return 'وردية 10 ساعات';
      case 'hours12':
        return 'وردية 12 ساعة';
      case 'hours24':
        return 'إقامة 24 ساعة';
      default:
        return 'وردية عمل';
    }
  }

  DispatchInvitationModel copyWith({
    String? id,
    String? clientId,
    String? clientName,
    String? clientAddress,
    String? locationUrl,
    double? clientLatitude,
    double? clientLongitude,
    String? caregiverId,
    String? nurseName,
    String? nursePhone,
    String? shiftType,
    double? nurseDailyPrice,
    DateTime? scheduledDate,
    String? scheduledTimeLabel,
    String? notes,
    String? sentBy,
    DateTime? sentAt,
    String? status,
    DateTime? acceptedAt,
    DateTime? arrivedAt,
    double? arrivalLatitude,
    double? arrivalLongitude,
    double? arrivalAccuracy,
    double? arrivalDistanceMeters,
    String? manualCheckInBy,
    String? manualCheckInReason,
  }) {
    return DispatchInvitationModel(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      clientName: clientName ?? this.clientName,
      clientAddress: clientAddress ?? this.clientAddress,
      locationUrl: locationUrl ?? this.locationUrl,
      clientLatitude: clientLatitude ?? this.clientLatitude,
      clientLongitude: clientLongitude ?? this.clientLongitude,
      caregiverId: caregiverId ?? this.caregiverId,
      nurseName: nurseName ?? this.nurseName,
      nursePhone: nursePhone ?? this.nursePhone,
      shiftType: shiftType ?? this.shiftType,
      nurseDailyPrice: nurseDailyPrice ?? this.nurseDailyPrice,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      scheduledTimeLabel: scheduledTimeLabel ?? this.scheduledTimeLabel,
      notes: notes ?? this.notes,
      sentBy: sentBy ?? this.sentBy,
      sentAt: sentAt ?? this.sentAt,
      status: status ?? this.status,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      arrivedAt: arrivedAt ?? this.arrivedAt,
      arrivalLatitude: arrivalLatitude ?? this.arrivalLatitude,
      arrivalLongitude: arrivalLongitude ?? this.arrivalLongitude,
      arrivalAccuracy: arrivalAccuracy ?? this.arrivalAccuracy,
      arrivalDistanceMeters: arrivalDistanceMeters ?? this.arrivalDistanceMeters,
      manualCheckInBy: manualCheckInBy ?? this.manualCheckInBy,
      manualCheckInReason: manualCheckInReason ?? this.manualCheckInReason,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'clientId': clientId,
      'clientName': clientName,
      'clientAddress': clientAddress,
      'locationUrl': locationUrl,
      if (clientLatitude != null) 'clientLatitude': clientLatitude,
      if (clientLongitude != null) 'clientLongitude': clientLongitude,
      'caregiverId': caregiverId,
      'nurseName': nurseName,
      'nursePhone': nursePhone,
      'shiftType': shiftType,
      'nurseDailyPrice': nurseDailyPrice,
      'scheduledDate': scheduledDate.toIso8601String(),
      'scheduledTimeLabel': scheduledTimeLabel,
      'notes': notes,
      'sentBy': sentBy,
      'sentAt': sentAt.toIso8601String(),
      'status': status,
      if (acceptedAt != null) 'acceptedAt': acceptedAt!.toIso8601String(),
      if (arrivedAt != null) 'arrivedAt': arrivedAt!.toIso8601String(),
      if (arrivalLatitude != null) 'arrivalLatitude': arrivalLatitude,
      if (arrivalLongitude != null) 'arrivalLongitude': arrivalLongitude,
      if (arrivalAccuracy != null) 'arrivalAccuracy': arrivalAccuracy,
      if (arrivalDistanceMeters != null) 'arrivalDistanceMeters': arrivalDistanceMeters,
      if (manualCheckInBy != null) 'manualCheckInBy': manualCheckInBy,
      if (manualCheckInReason != null) 'manualCheckInReason': manualCheckInReason,
    };
  }

  factory DispatchInvitationModel.fromMap(Map<String, dynamic> map) {
    return DispatchInvitationModel(
      id: map['id']?.toString() ?? '',
      clientId: map['clientId']?.toString() ?? '',
      clientName: map['clientName']?.toString() ?? '',
      clientAddress: map['clientAddress']?.toString() ?? '',
      locationUrl: map['locationUrl']?.toString() ?? '',
      clientLatitude: (map['clientLatitude'] as num?)?.toDouble(),
      clientLongitude: (map['clientLongitude'] as num?)?.toDouble(),
      caregiverId: map['caregiverId']?.toString() ?? '',
      nurseName: map['nurseName']?.toString() ?? '',
      nursePhone: map['nursePhone']?.toString() ?? '',
      shiftType: map['shiftType']?.toString() ?? 'hours24',
      nurseDailyPrice: (map['nurseDailyPrice'] as num?)?.toDouble() ?? 0.0,
      scheduledDate: map['scheduledDate'] != null
          ? DateTime.tryParse(map['scheduledDate'].toString()) ?? DateTime.now()
          : DateTime.now(),
      scheduledTimeLabel: map['scheduledTimeLabel']?.toString() ?? '',
      notes: map['notes']?.toString() ?? '',
      sentBy: map['sentBy']?.toString() ?? 'الإدارة',
      sentAt: map['sentAt'] != null
          ? DateTime.tryParse(map['sentAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      status: map['status']?.toString() ?? 'pending',
      acceptedAt: map['acceptedAt'] != null ? DateTime.tryParse(map['acceptedAt'].toString()) : null,
      arrivedAt: map['arrivedAt'] != null ? DateTime.tryParse(map['arrivedAt'].toString()) : null,
      arrivalLatitude: (map['arrivalLatitude'] as num?)?.toDouble(),
      arrivalLongitude: (map['arrivalLongitude'] as num?)?.toDouble(),
      arrivalAccuracy: (map['arrivalAccuracy'] as num?)?.toDouble(),
      arrivalDistanceMeters: (map['arrivalDistanceMeters'] as num?)?.toDouble(),
      manualCheckInBy: map['manualCheckInBy']?.toString(),
      manualCheckInReason: map['manualCheckInReason']?.toString(),
    );
  }

  /// استخراج الإحداثيات (خط العرض وخط الطول) تلقائياً من أي رابط Google Maps أو نص مبعوت من واتساب العميل
  static ({double lat, double lng})? parseCoordinatesFromText(String raw) {
    final text = Uri.decodeFull(raw.trim());
    if (text.isEmpty) return null;

    // 1. Google Maps !3dLAT!4dLNG pattern (most exact pin coordinate in full Maps URLs)
    final d3d4 = RegExp(r'!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)').firstMatch(text);
    if (d3d4 != null) {
      final lat = double.tryParse(d3d4.group(1)!);
      final lng = double.tryParse(d3d4.group(2)!);
      if (_isValidCoord(lat, lng)) return (lat: lat!, lng: lng!);
    }

    // 2. ?q=LAT,LNG | query=LAT,LNG | ll=LAT,LNG | @LAT,LNG | plain "LAT, LNG"
    final general = RegExp(r'(?:[?&](?:q|query|ll)=|@|^|\s)(-?\d{1,2}\.\d{3,})\s*[,،]\s*(-?\d{1,3}\.\d{3,})').firstMatch(text);
    if (general != null) {
      final lat = double.tryParse(general.group(1)!);
      final lng = double.tryParse(general.group(2)!);
      if (_isValidCoord(lat, lng)) return (lat: lat!, lng: lng!);
    }
    return null;
  }

  static bool _isValidCoord(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    return lat.abs() > 0.5 && lat.abs() <= 90.0 && lng.abs() > 0.5 && lng.abs() <= 180.0;
  }

  /// حساب المسافة بين نقطتين بالأمتار (Haversine)
  static double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
    const p = 0.017453292519943295;
    final a = 0.5 -
        cos((lat2 - lat1) * p) / 2 +
        cos(lat1 * p) * cos(lat2 * p) * (1 - cos((lon2 - lon1) * p)) / 2;
    return 12742000 * asin(sqrt(a.clamp(0.0, 1.0)));
  }
}
