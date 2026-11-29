import 'dart:math';

class LeakageAlertModel {
  final String id;
  final String clientId;
  final String clientName;
  final String clientAddress;
  final DateTime clientTerminatedAt;
  final String nurseId;
  final String nurseName;
  final String nursePhone;
  final double clientLatitude;
  final double clientLongitude;
  final double nurseLatitude;
  final double nurseLongitude;
  final double distanceMeters;
  final DateTime detectedAt;
  final String suspicionLevel; // 'critical' (<300m) | 'high' (<600m) | 'medium' (<1000m)
  final bool isDismissed;
  final String notes;

  LeakageAlertModel({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.clientAddress,
    required this.clientTerminatedAt,
    required this.nurseId,
    required this.nurseName,
    required this.nursePhone,
    required this.clientLatitude,
    required this.clientLongitude,
    required this.nurseLatitude,
    required this.nurseLongitude,
    required this.distanceMeters,
    required this.detectedAt,
    required this.suspicionLevel,
    this.isDismissed = false,
    this.notes = '',
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clientId': clientId,
      'clientName': clientName,
      'clientAddress': clientAddress,
      'clientTerminatedAt': clientTerminatedAt.toIso8601String(),
      'nurseId': nurseId,
      'nurseName': nurseName,
      'nursePhone': nursePhone,
      'clientLatitude': clientLatitude,
      'clientLongitude': clientLongitude,
      'nurseLatitude': nurseLatitude,
      'nurseLongitude': nurseLongitude,
      'distanceMeters': distanceMeters,
      'detectedAt': detectedAt.toIso8601String(),
      'suspicionLevel': suspicionLevel,
      'isDismissed': isDismissed,
      'notes': notes,
    };
  }

  factory LeakageAlertModel.fromJson(Map<String, dynamic> json) {
    return LeakageAlertModel(
      id: json['id'] as String? ?? '',
      clientId: json['clientId'] as String? ?? '',
      clientName: json['clientName'] as String? ?? '',
      clientAddress: json['clientAddress'] as String? ?? '',
      clientTerminatedAt: json['clientTerminatedAt'] != null
          ? DateTime.tryParse(json['clientTerminatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      nurseId: json['nurseId'] as String? ?? '',
      nurseName: json['nurseName'] as String? ?? '',
      nursePhone: json['nursePhone'] as String? ?? '',
      clientLatitude: (json['clientLatitude'] as num?)?.toDouble() ?? 0.0,
      clientLongitude: (json['clientLongitude'] as num?)?.toDouble() ?? 0.0,
      nurseLatitude: (json['nurseLatitude'] as num?)?.toDouble() ?? 0.0,
      nurseLongitude: (json['nurseLongitude'] as num?)?.toDouble() ?? 0.0,
      distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0.0,
      detectedAt: json['detectedAt'] != null
          ? DateTime.tryParse(json['detectedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      suspicionLevel: json['suspicionLevel'] as String? ?? 'high',
      isDismissed: json['isDismissed'] as bool? ?? false,
      notes: json['notes'] as String? ?? '',
    );
  }

  LeakageAlertModel copyWith({
    bool? isDismissed,
    String? notes,
  }) {
    return LeakageAlertModel(
      id: id,
      clientId: clientId,
      clientName: clientName,
      clientAddress: clientAddress,
      clientTerminatedAt: clientTerminatedAt,
      nurseId: nurseId,
      nurseName: nurseName,
      nursePhone: nursePhone,
      clientLatitude: clientLatitude,
      clientLongitude: clientLongitude,
      nurseLatitude: nurseLatitude,
      nurseLongitude: nurseLongitude,
      distanceMeters: distanceMeters,
      detectedAt: detectedAt,
      suspicionLevel: suspicionLevel,
      isDismissed: isDismissed ?? this.isDismissed,
      notes: notes ?? this.notes,
    );
  }

  /// حساب المسافة بالأمتار بين نقطتين جغرافيّتين بمعادلة Haversine
  static double calculateDistanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double p = 0.017453292519943295; // Math.PI / 180
    final double a = 0.5 -
        cos((lat2 - lat1) * p) / 2 +
        cos(lat1 * p) * cos(lat2 * p) * (1 - cos((lon2 - lon1) * p)) / 2;
    return 12742000 * asin(sqrt(a));
  }
}
