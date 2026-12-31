class ServiceDayModel {
  final String id;
  final String clientId;
  final String clientName;
  final DateTime date;
  final String nurseName; // الممرض الذي نفذ الخدمة في هذا اليوم
  final String shiftType; // 'hours8', 'hours10', 'hours12', 'hours24', 'custom'
  final double clientPrice; // سعر هذا اليوم المحسوب على العميل
  final double nursePrice; // يومية الممرض المستحقة في هذا اليوم
  final String notes;
  final String recordedBy;
  final DateTime createdAt;
  final String? startTime; // وقت استلام الخدمة (مثلاً 08:00 ص)
  final String? endTime; // وقت إنهاء الخدمة والتسليم (مثلاً 08:00 م)
  final double? hoursCount; // عدد ساعات العمل الفعلي (مثلاً 12 أو 24 أو 8)

  // إثبات الحضور الجغرافي بالـ GPS
  final double? checkInLatitude;
  final double? checkInLongitude;
  final double? checkInAccuracy;
  final DateTime? checkInAt;

  // إثبات الانصراف الجغرافي بالـ GPS
  final double? checkOutLatitude;
  final double? checkOutLongitude;
  final DateTime? checkOutAt;

  // يوم تبديل مشترك بين ممرضتين (تسليم + استلام في نفس اليوم بحساب ساعات أوتوماتيك)
  final bool isHandoverSplit;
  final String? handoverRole; // 'outgoing' (تسليم/انصراف) | 'incoming' (استلام جديد) | null

  ServiceDayModel({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.date,
    required this.nurseName,
    this.shiftType = 'hours12',
    required this.clientPrice,
    required this.nursePrice,
    this.notes = '',
    required this.recordedBy,
    required this.createdAt,
    this.startTime,
    this.endTime,
    this.hoursCount,
    this.checkInLatitude,
    this.checkInLongitude,
    this.checkInAccuracy,
    this.checkInAt,
    this.checkOutLatitude,
    this.checkOutLongitude,
    this.checkOutAt,
    this.isHandoverSplit = false,
    this.handoverRole,
  });

  /// الساعات القياسية للوردية الكاملة
  double get fullShiftHours {
    switch (shiftType) {
      case 'hours24':
        return 24.0;
      case 'hours12':
        return 12.0;
      case 'hours10':
        return 10.0;
      case 'hours8':
        return 8.0;
      default:
        return 12.0;
    }
  }

  /// نسبة اليوم المنفذ (1.0 لليوم الكامل، أو جزء اليوم في يوم التبديل)
  double get dayFraction {
    if (!isHandoverSplit || hoursCount == null || hoursCount! <= 0) return 1.0;
    return (hoursCount! / fullShiftHours).clamp(0.05, 1.0);
  }

  // Gross profit for this specific day
  double get companyDayProfit => clientPrice - nursePrice;

  // هل تم إثبات الحضور بالـ GPS
  bool get hasGpsCheckIn =>
      checkInLatitude != null &&
      checkInLongitude != null &&
      checkInLatitude != 0.0 &&
      checkInLongitude != 0.0 &&
      checkInLatitude!.abs() > 0.001 &&
      checkInLongitude!.abs() > 0.001;
  String? get checkInMapsUrl => hasGpsCheckIn ? 'https://www.google.com/maps?q=$checkInLatitude,$checkInLongitude' : null;

  // هل تم إثبات الانصراف بالـ GPS
  bool get hasGpsCheckOut =>
      checkOutLatitude != null &&
      checkOutLongitude != null &&
      checkOutLatitude != 0.0 &&
      checkOutLongitude != 0.0 &&
      checkOutLatitude!.abs() > 0.001 &&
      checkOutLongitude!.abs() > 0.001;
  String? get checkOutMapsUrl => hasGpsCheckOut ? 'https://www.google.com/maps?q=$checkOutLatitude,$checkOutLongitude' : null;

  String get shiftTypeArabic {
    switch (shiftType) {
      case 'hours24':
        return 'إقامة 24 ساعة';
      case 'hours12':
        return 'وردية 12 ساعة';
      case 'hours10':
        return 'وردية 10 ساعات';
      case 'hours8':
        return 'وردية 8 ساعات';
      case 'custom':
        return hoursCount != null ? 'وردية ${hoursCount!.toStringAsFixed(0)} ساعة' : 'ساعات مخصصة';
      case 'day_off':
        return 'إجازة / بدون خدمة';
      default:
        return 'وردية 12 ساعة';
    }
  }

  String get timeRangeDisplay {
    final hasStart = startTime != null && startTime!.trim().isNotEmpty;
    final hasEnd = endTime != null && endTime!.trim().isNotEmpty;
    final hrsSuffix = (isHandoverSplit && hoursCount != null && hoursCount! > 0)
        ? ' (${hoursCount! % 1 == 0 ? hoursCount!.toStringAsFixed(0) : hoursCount!.toStringAsFixed(1)} س)'
        : '';
    if (hasStart && hasEnd) {
      return 'من $startTime إلى $endTime$hrsSuffix';
    } else if (hasStart) {
      return 'استلام: $startTime$hrsSuffix';
    } else if (hasEnd) {
      return 'إنهاء: $endTime$hrsSuffix';
    }
    return hrsSuffix.trim();
  }

  ServiceDayModel copyWith({
    String? id,
    String? clientId,
    String? clientName,
    DateTime? date,
    String? nurseName,
    String? shiftType,
    double? clientPrice,
    double? nursePrice,
    String? notes,
    String? recordedBy,
    DateTime? createdAt,
    String? startTime,
    String? endTime,
    double? hoursCount,
    double? checkInLatitude,
    double? checkInLongitude,
    double? checkInAccuracy,
    DateTime? checkInAt,
    double? checkOutLatitude,
    double? checkOutLongitude,
    DateTime? checkOutAt,
    bool? isHandoverSplit,
    String? handoverRole,
  }) {
    return ServiceDayModel(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      clientName: clientName ?? this.clientName,
      date: date ?? this.date,
      nurseName: nurseName ?? this.nurseName,
      shiftType: shiftType ?? this.shiftType,
      clientPrice: clientPrice ?? this.clientPrice,
      nursePrice: nursePrice ?? this.nursePrice,
      notes: notes ?? this.notes,
      recordedBy: recordedBy ?? this.recordedBy,
      createdAt: createdAt ?? this.createdAt,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      hoursCount: hoursCount ?? this.hoursCount,
      checkInLatitude: checkInLatitude ?? this.checkInLatitude,
      checkInLongitude: checkInLongitude ?? this.checkInLongitude,
      checkInAccuracy: checkInAccuracy ?? this.checkInAccuracy,
      checkInAt: checkInAt ?? this.checkInAt,
      checkOutLatitude: checkOutLatitude ?? this.checkOutLatitude,
      checkOutLongitude: checkOutLongitude ?? this.checkOutLongitude,
      checkOutAt: checkOutAt ?? this.checkOutAt,
      isHandoverSplit: isHandoverSplit ?? this.isHandoverSplit,
      handoverRole: handoverRole ?? this.handoverRole,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'clientId': clientId,
      'clientName': clientName,
      'date': date.toIso8601String(),
      'nurseName': nurseName,
      'shiftType': shiftType,
      'clientPrice': clientPrice,
      'nursePrice': nursePrice,
      'notes': notes,
      'recordedBy': recordedBy,
      'createdAt': createdAt.toIso8601String(),
      if (startTime != null) 'startTime': startTime,
      if (endTime != null) 'endTime': endTime,
      if (hoursCount != null) 'hoursCount': hoursCount,
      if (hasGpsCheckIn) ...{
        'checkInLatitude': checkInLatitude,
        'checkInLongitude': checkInLongitude,
        if (checkInAccuracy != null) 'checkInAccuracy': checkInAccuracy,
        if (checkInAt != null) 'checkInAt': checkInAt!.toIso8601String(),
      },
      if (hasGpsCheckOut) ...{
        'checkOutLatitude': checkOutLatitude,
        'checkOutLongitude': checkOutLongitude,
        if (checkOutAt != null) 'checkOutAt': checkOutAt!.toIso8601String(),
      },
      if (isHandoverSplit) 'isHandoverSplit': true,
      if (handoverRole != null && handoverRole!.isNotEmpty) 'handoverRole': handoverRole,
    };
  }

  factory ServiceDayModel.fromMap(Map<String, dynamic> map) {
    final rawInLat = (map['checkInLatitude'] as num?)?.toDouble();
    final rawInLng = (map['checkInLongitude'] as num?)?.toDouble();
    final safeInLat = (rawInLat != null && rawInLat != 0.0 && rawInLat.abs() > 0.001) ? rawInLat : null;
    final safeInLng = (rawInLng != null && rawInLng != 0.0 && rawInLng.abs() > 0.001) ? rawInLng : null;
    final hasIn = safeInLat != null && safeInLng != null;

    final rawOutLat = (map['checkOutLatitude'] as num?)?.toDouble();
    final rawOutLng = (map['checkOutLongitude'] as num?)?.toDouble();
    final safeOutLat = (rawOutLat != null && rawOutLat != 0.0 && rawOutLat.abs() > 0.001) ? rawOutLat : null;
    final safeOutLng = (rawOutLng != null && rawOutLng != 0.0 && rawOutLng.abs() > 0.001) ? rawOutLng : null;
    final hasOut = safeOutLat != null && safeOutLng != null;

    return ServiceDayModel(
      id: map['id'] ?? '',
      clientId: map['clientId'] ?? '',
      clientName: map['clientName'] ?? '',
      date: map['date'] != null
          ? DateTime.tryParse(map['date']) ?? DateTime.now()
          : DateTime.now(),
      nurseName: map['nurseName'] ?? 'ممرض غير محدد',
      shiftType: map['shiftType'] ?? 'hours12',
      clientPrice: (map['clientPrice'] as num?)?.toDouble() ?? 0.0,
      nursePrice: (map['nursePrice'] as num?)?.toDouble() ?? 0.0,
      notes: map['notes'] ?? '',
      recordedBy: map['recordedBy'] ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
      startTime: map['startTime'],
      endTime: map['endTime'],
      hoursCount: (map['hoursCount'] as num?)?.toDouble(),
      checkInLatitude: hasIn ? safeInLat : null,
      checkInLongitude: hasIn ? safeInLng : null,
      checkInAccuracy: hasIn ? (map['checkInAccuracy'] as num?)?.toDouble() : null,
      checkInAt: hasIn && map['checkInAt'] != null ? DateTime.tryParse(map['checkInAt']) : null,
      checkOutLatitude: hasOut ? safeOutLat : null,
      checkOutLongitude: hasOut ? safeOutLng : null,
      checkOutAt: hasOut && map['checkOutAt'] != null ? DateTime.tryParse(map['checkOutAt']) : null,
      isHandoverSplit: map['isHandoverSplit'] == true,
      handoverRole: map['handoverRole']?.toString(),
    );
  }
}
