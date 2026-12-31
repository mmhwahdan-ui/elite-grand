class DuesRequestModel {
  final String id;
  final String caregiverId;
  final String nurseName;
  final String phone;
  final String clientId;
  final String clientName;
  final double requestedAmount;
  final double earnedAmount;
  final double advancesAmount;
  final double payoutsAmount;
  final int daysCount;
  final String walletOrNotes;
  final String status; // 'pending' | 'paid' | 'rejected'
  final DateTime requestedAt;
  final DateTime? processedAt;
  final String? processedBy;
  final double? paidAmount;
  final String paymentChannel; // 'bank' | 'wallet' | 'cash'
  final bool radarEnabled; // تشغيل رادار تسريب الحالات بعد ساعتين من الصرف
  final DateTime? radarScheduledAt; // موعد تفعيل رادار التسريب (وقت الصرف + ساعتين)
  final bool radarActivated; // هل تم تفعيل الرادار بالفعل بعد مرور الساعتين

  const DuesRequestModel({
    required this.id,
    required this.caregiverId,
    required this.nurseName,
    this.phone = '',
    this.clientId = '',
    this.clientName = '',
    required this.requestedAmount,
    this.earnedAmount = 0.0,
    this.advancesAmount = 0.0,
    this.payoutsAmount = 0.0,
    this.daysCount = 0,
    this.walletOrNotes = '',
    this.status = 'pending',
    required this.requestedAt,
    this.processedAt,
    this.processedBy,
    this.paidAmount,
    this.paymentChannel = 'bank',
    this.radarEnabled = false,
    this.radarScheduledAt,
    this.radarActivated = false,
  });

  bool get isPending => status == 'pending';
  bool get isPaid => status == 'paid';
  bool get isRejected => status == 'rejected';

  /// هل الرادار مجدول في انتظار مرور الساعتين؟
  bool get isRadarPendingCountdown =>
      isPaid && radarEnabled && !radarActivated && radarScheduledAt != null;

  DuesRequestModel copyWith({
    String? id,
    String? caregiverId,
    String? nurseName,
    String? phone,
    String? clientId,
    String? clientName,
    double? requestedAmount,
    double? earnedAmount,
    double? advancesAmount,
    double? payoutsAmount,
    int? daysCount,
    String? walletOrNotes,
    String? status,
    DateTime? requestedAt,
    DateTime? processedAt,
    String? processedBy,
    double? paidAmount,
    String? paymentChannel,
    bool? radarEnabled,
    DateTime? radarScheduledAt,
    bool? radarActivated,
  }) {
    return DuesRequestModel(
      id: id ?? this.id,
      caregiverId: caregiverId ?? this.caregiverId,
      nurseName: nurseName ?? this.nurseName,
      phone: phone ?? this.phone,
      clientId: clientId ?? this.clientId,
      clientName: clientName ?? this.clientName,
      requestedAmount: requestedAmount ?? this.requestedAmount,
      earnedAmount: earnedAmount ?? this.earnedAmount,
      advancesAmount: advancesAmount ?? this.advancesAmount,
      payoutsAmount: payoutsAmount ?? this.payoutsAmount,
      daysCount: daysCount ?? this.daysCount,
      walletOrNotes: walletOrNotes ?? this.walletOrNotes,
      status: status ?? this.status,
      requestedAt: requestedAt ?? this.requestedAt,
      processedAt: processedAt ?? this.processedAt,
      processedBy: processedBy ?? this.processedBy,
      paidAmount: paidAmount ?? this.paidAmount,
      paymentChannel: paymentChannel ?? this.paymentChannel,
      radarEnabled: radarEnabled ?? this.radarEnabled,
      radarScheduledAt: radarScheduledAt ?? this.radarScheduledAt,
      radarActivated: radarActivated ?? this.radarActivated,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'caregiverId': caregiverId,
      'nurseName': nurseName,
      'phone': phone,
      'clientId': clientId,
      'clientName': clientName,
      'requestedAmount': requestedAmount,
      'earnedAmount': earnedAmount,
      'advancesAmount': advancesAmount,
      'payoutsAmount': payoutsAmount,
      'daysCount': daysCount,
      'walletOrNotes': walletOrNotes,
      'status': status,
      'requestedAt': requestedAt.toIso8601String(),
      if (processedAt != null) 'processedAt': processedAt!.toIso8601String(),
      if (processedBy != null) 'processedBy': processedBy,
      if (paidAmount != null) 'paidAmount': paidAmount,
      'paymentChannel': paymentChannel,
      'radarEnabled': radarEnabled,
      if (radarScheduledAt != null) 'radarScheduledAt': radarScheduledAt!.toIso8601String(),
      'radarActivated': radarActivated,
    };
  }

  factory DuesRequestModel.fromMap(Map<String, dynamic> map) {
    return DuesRequestModel(
      id: (map['id'] ?? '').toString(),
      caregiverId: (map['caregiverId'] ?? '').toString(),
      nurseName: (map['nurseName'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      clientId: (map['clientId'] ?? '').toString(),
      clientName: (map['clientName'] ?? '').toString(),
      requestedAmount: (map['requestedAmount'] as num?)?.toDouble() ?? 0.0,
      earnedAmount: (map['earnedAmount'] as num?)?.toDouble() ?? 0.0,
      advancesAmount: (map['advancesAmount'] as num?)?.toDouble() ?? 0.0,
      payoutsAmount: (map['payoutsAmount'] as num?)?.toDouble() ?? 0.0,
      daysCount: (map['daysCount'] as num?)?.toInt() ?? 0,
      walletOrNotes: (map['walletOrNotes'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString(),
      requestedAt: map['requestedAt'] != null
          ? DateTime.tryParse(map['requestedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      processedAt: map['processedAt'] != null ? DateTime.tryParse(map['processedAt'].toString()) : null,
      processedBy: map['processedBy']?.toString(),
      paidAmount: (map['paidAmount'] as num?)?.toDouble(),
      paymentChannel: (map['paymentChannel'] ?? 'bank').toString(),
      radarEnabled: map['radarEnabled'] == true,
      radarScheduledAt: map['radarScheduledAt'] != null
          ? DateTime.tryParse(map['radarScheduledAt'].toString())
          : null,
      radarActivated: map['radarActivated'] == true,
    );
  }
}
