class CaregiverModel {
  final String id;
  final String code; // كود مقدم الخدمة (e.g. CG-001)
  final String name; // الاسم
  final String nationalId; // الرقم القومي (14 رقم)
  final String phone; // رقم التليفون
  final String qualification; // المؤهل / التخصص
  final String educationLevel; // مستوى التعليم
  final String workSystem; // نظام الشغل (شفتات / إقامة / سد إجازة / روستر)
  final int? age; // السن
  final String gender; // النوع: 'female' (بنات) | 'male' (ولاد) | '' (تلقائي)
  final String address; // العنوان التفصيلي / سكن البطاقة
  final String residenceArea; // مكان السكن / المنطقة / المحافظة
  final double? weight; // الوزن بالكيلوجرام
  final double? height; // الطول بالسنتيمتر
  final String shiftPreference; // 'hours12' | 'hours24' | 'both'
  final bool acceptsQuickVisits; // يقبل زيارات سريعة (كانيولا / حقن / غيار / متابعة سريعة)
  final double dailyPrice; // سعره / اليومية الافتراضية
  final double rating; // التقييم من 1 إلى 5
  final bool isRecommended; // مرشح وموثوق من الإدارة ⭐
  final String? recommendationNote; // تفاصيل الترشيح والتقييم
  final bool isNotRecommended; // غير مرشح صراحة من الإدارة ⚠️
  final String? notRecommendedReason; // سبب عدم الترشيح
  final bool? offersAccessOverride; // null=تلقائي (محظور أثناء الحالة النشطة)، false=حظر يدوي، true=فتح يدوي للفرص
  final bool isSmoker; // مدخن / مدخنة 🚬
  final bool isBlocked; // حظره بسبب مشاكل (البلوك العام)
  final bool isBlockedOffice; // مكتب محظور (ورقة مكتب في البلوك)
  final String? blockReason; // نوع المشكلة / التهمة / سبب الحظر
  final bool hasWorkedWithUs; // إذا كان قد اشتغل مع شركتنا من قبل
  final List<String> pastClients; // أسماء العملاء الذين اشتغل معهم
  final bool isCurrentlyWorking; // شغال معانا الآن
  final String? currentClientName; // اسم الحالة التي يعمل فيها حالياً
  final DateTime? workStartDate; // تاريخ بدء العمل على الحالة / التفعيل
  final DateTime? workStopDate; // تاريخ توقف مقدم الخدمة عن العمل
  final double openingBalance; // رصيد سابق: (+) مستحق للممرض عن خدمة قديمة لم يحصلها / (-) سلف أو مديونية على الممرض
  final String? notes; // ملاحظات إضافية
  final DateTime createdAt;
  final DateTime updatedAt;
  final String createdBy; // wahdan / shimaa
  final bool hasLoginAccount; // هل لديه حساب دخول للنظام
  final String? loginUsername; // اسم المستخدم للدخول
  final String? loginPassword; // كلمة المرور للدخول
  final DateTime? lastSmsSentAt; // تاريخ ووقت آخر إرسال لرسالة SMS
  final double? lastLatitude; // آخر خط عرض للموقع الجغرافي
  final double? lastLongitude; // آخر خط طول للموقع الجغرافي
  final double? lastLocationAccuracy; // دقة تحديد الموقع بالأمتار
  final DateTime? lastLocationUpdate; // وقت آخر تحديث للموقع
  final String? lastLocationSource; // مصدر رصد الموقع (nurse_phone | shift_checkin | shift_checkout | admin_manual)
  final DateTime? lastSeenOnline; // آخر توقيت تواجد ونشاط على النظام
  final DateTime? lastLoginAt; // توقيت آخر تسجيل دخول للنظام
  final double? lastLoginLatitude; // خط عرض موقع تسجيل الدخول
  final double? lastLoginLongitude; // خط طول موقع تسجيل الدخول
  final double? lastLoginAccuracy; // دقة موقع تسجيل الدخول بالأمتار

  CaregiverModel({
    required this.id,
    required this.code,
    required this.name,
    this.nationalId = '',
    this.phone = '',
    this.qualification = '',
    this.educationLevel = '',
    this.workSystem = '',
    this.age,
    this.gender = '',
    this.address = '',
    this.residenceArea = '',
    this.weight,
    this.height,
    this.shiftPreference = 'both',
    this.acceptsQuickVisits = false,
    this.dailyPrice = 0.0,
    this.rating = 5.0,
    this.isRecommended = false,
    this.recommendationNote,
    this.isNotRecommended = false,
    this.notRecommendedReason,
    this.offersAccessOverride,
    this.isSmoker = false,
    this.isBlocked = false,
    this.isBlockedOffice = false,
    this.blockReason,
    this.hasWorkedWithUs = false,
    this.pastClients = const [],
    this.isCurrentlyWorking = false,
    this.currentClientName,
    this.workStartDate,
    this.workStopDate,
    this.openingBalance = 0.0,
    this.notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.createdBy = 'shimaa',
    this.hasLoginAccount = false,
    this.loginUsername,
    this.loginPassword,
    this.lastSmsSentAt,
    this.lastLatitude,
    this.lastLongitude,
    this.lastLocationAccuracy,
    this.lastLocationUpdate,
    this.lastLocationSource,
    this.lastSeenOnline,
    this.lastLoginAt,
    this.lastLoginLatitude,
    this.lastLoginLongitude,
    this.lastLoginAccuracy,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  bool get hasLocation =>
      lastLatitude != null &&
      lastLongitude != null &&
      lastLatitude != 0.0 &&
      lastLongitude != 0.0 &&
      lastLatitude!.abs() > 0.001 &&
      lastLongitude!.abs() > 0.001;
  String? get locationMapsUrl => hasLocation ? 'https://www.google.com/maps?q=$lastLatitude,$lastLongitude' : null;

  /// هل مقدم الخدمة متواجد أونلاين على النظام حالياً (خلال آخر 15 دقيقة من آخر ظهور أو دخول أو موقع)
  bool get isOnline {
    DateTime? latest = lastSeenOnline;
    if (lastLoginAt != null && (latest == null || lastLoginAt!.isAfter(latest))) {
      latest = lastLoginAt;
    }
    if (lastLocationUpdate != null &&
        lastLocationSource != 'simulation_test' &&
        (latest == null || lastLocationUpdate!.isAfter(latest))) {
      latest = lastLocationUpdate;
    }
    if (latest == null) return false;
    return DateTime.now().difference(latest).inMinutes < 15;
  }

  /// هل يتوفر موقع موثق لتسجيل الدخول
  bool get hasLoginLocation =>
      lastLoginLatitude != null &&
      lastLoginLongitude != null &&
      lastLoginLatitude != 0.0 &&
      lastLoginLongitude != 0.0 &&
      lastLoginLatitude!.abs() > 0.001 &&
      lastLoginLongitude!.abs() > 0.001;
  String? get loginLocationMapsUrl => hasLoginLocation ? 'https://www.google.com/maps?q=$lastLoginLatitude,$lastLoginLongitude' : null;

  bool get hasVerifiedNurseLocation =>
      hasLocation && (lastLocationSource == 'nurse_phone' || lastLocationSource == 'shift_checkin' || lastLocationSource == 'shift_checkout');

  String get locationSourceArabic {
    switch (lastLocationSource) {
      case 'shift_checkin':
        return 'إثبات حضور وردية من هاتف الممرض 📱';
      case 'shift_checkout':
        return 'إثبات انصراف وردية من هاتف الممرض 🏁';
      case 'nurse_phone':
        return 'تحديث مباشر من هاتف الممرض 📲';
      case 'admin_manual':
        return 'تعيين يدوي من الإدارة 🏢';
      default:
        return 'إثبات حضور وردية 📍';
    }
  }

  String get shiftPreferenceArabic {
    switch (shiftPreference) {
      case 'hours12':
        return '12 ساعة فقط';
      case 'hours24':
        return '24 ساعة (إقامة)';
      case 'both':
      default:
        return 'متاح للاثنين (12 و 24 ساعة)';
    }
  }

  double? get bmi {
    if (weight != null && height != null && height! > 0) {
      final heightInMeters = height! / 100.0;
      return weight! / (heightInMeters * heightInMeters);
    }
    return null;
  }

  /// السن الفعلي (من حقل السن المباشر أو محسوباً تلقائياً من الرقم القومي المصري 14 رقم)
  int? get effectiveAge => age ?? extractAgeFromNationalId(nationalId);

  /// استخراج النوع تلقائياً من الرقم الـ 13 في الرقم القومي المصري (فردي = ذكر / زوجي = أنثى)
  static String? extractGenderFromNationalId(String rawNid) {
    final digits = _toWesternDigits(rawNid).replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 14) return null;
    final d13 = int.tryParse(digits[12]);
    if (d13 == null) return null;
    return d13.isOdd ? 'male' : 'female';
  }

  /// النوع الفعلي: 'female' (بنات) أو 'male' (ولاد)
  String get effectiveGender {
    final g = gender.trim().toLowerCase();
    if (g == 'male' || g == 'm' || g == 'ذكر' || g == 'ولاد') return 'male';
    if (g == 'female' || g == 'f' || g == 'أنثى' || g == 'انثى' || g == 'بنات') return 'female';
    final fromNid = extractGenderFromNationalId(nationalId);
    if (fromNid != null) return fromNid;
    final rawNotes = notes ?? '';
    if (rawNotes.contains('النوع: ولاد') || rawNotes.contains('النوع: ذكر')) return 'male';
    if (rawNotes.contains('النوع: بنات') || rawNotes.contains('النوع: أنثى')) return 'female';
    final q = qualification;
    if (q.contains('جليسه') || q.contains('جليسة') || q.contains('طالبه') || q.contains('طالبة') || q.contains('طباخه') || q.contains('طباخة')) {
      return 'female';
    }
    if ((q.contains('جليس') && !q.contains('جليسه') && !q.contains('جليسة')) ||
        (q.contains('طالب') && !q.contains('طالبه') && !q.contains('طالبة')) ||
        q.contains('مشرف')) {
      return 'male';
    }
    return 'female';
  }

  bool get isMale => effectiveGender == 'male';
  bool get isFemale => !isMale;

  /// هل يقبل زيارات سريعة (كانيولا / حقن / غيار / زيارات قصيرة)
  bool get effectiveAcceptsQuickVisits {
    if (acceptsQuickVisits) return true;
    final blob = '$workSystem $qualification ${notes ?? ''}';
    return blob.contains('زيار') ||
        blob.contains('سريع') ||
        blob.contains('كانيول') ||
        blob.contains('حقن') ||
        blob.contains('غيار') ||
        blob.contains('جروح');
  }

  /// يدعم شفت 12 ساعة
  bool get supports12h =>
      shiftPreference == 'hours12' ||
      shiftPreference == 'both' ||
      workSystem.contains('شفت') ||
      workSystem.contains('12');

  /// يدعم إقامة 24 ساعة
  bool get supports24h =>
      shiftPreference == 'hours24' ||
      shiftPreference == 'both' ||
      workSystem.contains('اقام') ||
      workSystem.contains('إقام') ||
      workSystem.contains('24');

  /// تصنيف التخصص الموحّد: 'gov_nurse' | 'priv_nurse' | 'sitter' | 'other'
  String get specialtyCategory {
    final q = qualification.trim().toLowerCase();
    if (q.contains('حكوم') ||
        q.contains('ت ح') ||
        q.contains('ت-ح') ||
        q.contains('تمريض ح') ||
        q.contains('مزاول') ||
        q.contains('امتياز') ||
        q.contains('بكالوريوس') ||
        q.contains('بكالريوس') ||
        q.contains('كليه تمريض') ||
        q.contains('كلية تمريض') ||
        q.contains('icu')) {
      return 'gov_nurse';
    }
    if (q.contains('خاص') ||
        q.contains('تمريض خ') ||
        q.contains('ت خ') ||
        q.contains('ت-خ') ||
        q.contains('تمريض منزلي') ||
        q.contains('تمريض عام') ||
        q.contains('تمريض ع') ||
        q.contains('مساعد') ||
        q.contains('مشرف تمريض') ||
        q == 'تمريض') {
      return 'priv_nurse';
    }
    if (q.contains('جليس') || q.contains('مرافق') || q.startsWith('ج-') || q.startsWith('ج ')) {
      return 'sitter';
    }
    return 'other';
  }

  /// استخراج السن تلقائياً من الرقم القومي المصري المكون من 14 رقم
  static int? extractAgeFromNationalId(String rawNid) {
    final digits = _toWesternDigits(rawNid).replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 14) return null;
    final centuryDigit = int.tryParse(digits[0]);
    final yy = int.tryParse(digits.substring(1, 3));
    final mm = int.tryParse(digits.substring(3, 5));
    final dd = int.tryParse(digits.substring(5, 7));
    if (centuryDigit == null || yy == null || mm == null || dd == null) return null;
    if (centuryDigit != 2 && centuryDigit != 3) return null;
    if (mm < 1 || mm > 12 || dd < 1 || dd > 31) return null;
    final birthYear = (centuryDigit == 2 ? 1900 : 2000) + yy;
    final now = DateTime.now();
    int computed = now.year - birthYear;
    if (now.month < mm || (now.month == mm && now.day < dd)) {
      computed--;
    }
    if (computed < 14 || computed > 90) return null;
    return computed;
  }

  /// توحيد رقم الموبايل المصري (تحويل الأرقام العربية، إزالة المسافات، وإضافة الصفر الناقص في البداية)
  static String normalizeEgyptianPhone(String raw) {
    var d = _toWesternDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return '';
    if (d.startsWith('0020') && d.length >= 14) {
      d = d.substring(3);
    } else if (d.startsWith('20') && d.length == 12) {
      d = '0${d.substring(2)}';
    }
    if (d.length == 10 &&
        (d.startsWith('10') || d.startsWith('11') || d.startsWith('12') || d.startsWith('15'))) {
      d = '0$d';
    }
    return d;
  }

  static String _toWesternDigits(String input) {
    const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const persian = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    var out = input;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return out;
  }

  CaregiverModel copyWith({
    String? id,
    String? code,
    String? name,
    String? nationalId,
    String? phone,
    String? qualification,
    String? educationLevel,
    String? workSystem,
    int? age,
    bool clearAge = false,
    String? gender,
    String? address,
    String? residenceArea,
    double? weight,
    double? height,
    String? shiftPreference,
    bool? acceptsQuickVisits,
    double? dailyPrice,
    double? rating,
    bool? isRecommended,
    String? recommendationNote,
    bool? isNotRecommended,
    String? notRecommendedReason,
    bool clearNotRecommendedReason = false,
    bool? offersAccessOverride,
    bool clearOffersAccessOverride = false,
    bool? isSmoker,
    bool? isBlocked,
    bool? isBlockedOffice,
    String? blockReason,
    bool? hasWorkedWithUs,
    List<String>? pastClients,
    bool? isCurrentlyWorking,
    String? currentClientName,
    DateTime? workStartDate,
    DateTime? workStopDate,
    bool clearCurrentClient = false,
    bool clearWorkStartDate = false,
    bool clearWorkStopDate = false,
    bool clearLocation = false,
    bool clearLoginLocation = false,
    double? openingBalance,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? createdBy,
    bool? hasLoginAccount,
    String? loginUsername,
    String? loginPassword,
    DateTime? lastSmsSentAt,
    double? lastLatitude,
    double? lastLongitude,
    double? lastLocationAccuracy,
    DateTime? lastLocationUpdate,
    String? lastLocationSource,
    DateTime? lastSeenOnline,
    DateTime? lastLoginAt,
    double? lastLoginLatitude,
    double? lastLoginLongitude,
    double? lastLoginAccuracy,
  }) {
    // Sanitize any coordinates (never allow 0.0 or near-zero)
    final candidateLat = clearLocation ? null : (lastLatitude ?? this.lastLatitude);
    final candidateLng = clearLocation ? null : (lastLongitude ?? this.lastLongitude);
    final validLat = (candidateLat != null && candidateLat != 0.0 && candidateLat.abs() > 0.001) ? candidateLat : null;
    final validLng = (candidateLng != null && candidateLng != 0.0 && candidateLng.abs() > 0.001) ? candidateLng : null;
    final hasFullLocation = validLat != null && validLng != null;

    final candidateLoginLat = clearLoginLocation ? null : (lastLoginLatitude ?? this.lastLoginLatitude);
    final candidateLoginLng = clearLoginLocation ? null : (lastLoginLongitude ?? this.lastLoginLongitude);
    final validLoginLat = (candidateLoginLat != null && candidateLoginLat != 0.0 && candidateLoginLat.abs() > 0.001) ? candidateLoginLat : null;
    final validLoginLng = (candidateLoginLng != null && candidateLoginLng != 0.0 && candidateLoginLng.abs() > 0.001) ? candidateLoginLng : null;
    final hasFullLoginLocation = validLoginLat != null && validLoginLng != null;

    return CaregiverModel(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      nationalId: nationalId ?? this.nationalId,
      phone: phone ?? this.phone,
      qualification: qualification ?? this.qualification,
      educationLevel: educationLevel ?? this.educationLevel,
      workSystem: workSystem ?? this.workSystem,
      age: clearAge ? null : (age ?? this.age),
      gender: gender ?? this.gender,
      address: address ?? this.address,
      residenceArea: residenceArea ?? this.residenceArea,
      weight: weight ?? this.weight,
      height: height ?? this.height,
      shiftPreference: shiftPreference ?? this.shiftPreference,
      acceptsQuickVisits: acceptsQuickVisits ?? this.acceptsQuickVisits,
      dailyPrice: dailyPrice ?? this.dailyPrice,
      rating: rating ?? this.rating,
      isRecommended: isRecommended ?? this.isRecommended,
      recommendationNote: recommendationNote ?? this.recommendationNote,
      isNotRecommended: isNotRecommended ?? this.isNotRecommended,
      notRecommendedReason: clearNotRecommendedReason ? null : (notRecommendedReason ?? this.notRecommendedReason),
      offersAccessOverride: clearOffersAccessOverride ? null : (offersAccessOverride ?? this.offersAccessOverride),
      isSmoker: isSmoker ?? this.isSmoker,
      isBlocked: isBlocked ?? this.isBlocked,
      isBlockedOffice: isBlockedOffice ?? this.isBlockedOffice,
      blockReason: blockReason ?? this.blockReason,
      hasWorkedWithUs: hasWorkedWithUs ?? this.hasWorkedWithUs,
      pastClients: pastClients ?? this.pastClients,
      isCurrentlyWorking: isCurrentlyWorking ?? this.isCurrentlyWorking,
      currentClientName: clearCurrentClient ? null : (currentClientName ?? this.currentClientName),
      workStartDate: clearWorkStartDate ? null : (workStartDate ?? this.workStartDate),
      workStopDate: clearWorkStopDate ? null : (workStopDate ?? this.workStopDate),
      openingBalance: openingBalance ?? this.openingBalance,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      createdBy: createdBy ?? this.createdBy,
      hasLoginAccount: hasLoginAccount ?? this.hasLoginAccount,
      loginUsername: loginUsername ?? this.loginUsername,
      loginPassword: loginPassword ?? this.loginPassword,
      lastSmsSentAt: lastSmsSentAt ?? this.lastSmsSentAt,
      lastLatitude: hasFullLocation ? validLat : null,
      lastLongitude: hasFullLocation ? validLng : null,
      lastLocationAccuracy: hasFullLocation ? (lastLocationAccuracy ?? this.lastLocationAccuracy) : null,
      lastLocationUpdate: hasFullLocation ? (lastLocationUpdate ?? this.lastLocationUpdate) : null,
      lastLocationSource: hasFullLocation ? (lastLocationSource ?? this.lastLocationSource) : null,
      lastSeenOnline: lastSeenOnline ?? this.lastSeenOnline,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      lastLoginLatitude: hasFullLoginLocation ? validLoginLat : null,
      lastLoginLongitude: hasFullLoginLocation ? validLoginLng : null,
      lastLoginAccuracy: hasFullLoginLocation ? (lastLoginAccuracy ?? this.lastLoginAccuracy) : null,
    );
  }

  CaregiverModel clearLocation() {
    return copyWith(
      clearLocation: true,
      clearLoginLocation: true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code,
      'name': name,
      'nationalId': nationalId,
      'phone': phone,
      'qualification': qualification,
      if (educationLevel.isNotEmpty) 'educationLevel': educationLevel,
      if (workSystem.isNotEmpty) 'workSystem': workSystem,
      if (age != null) 'age': age,
      if (gender.isNotEmpty) 'gender': gender,
      'address': address,
      'residenceArea': residenceArea,
      'weight': weight,
      'height': height,
      'shiftPreference': shiftPreference,
      if (acceptsQuickVisits) 'acceptsQuickVisits': acceptsQuickVisits,
      'dailyPrice': dailyPrice,
      'rating': rating,
      if (isRecommended) 'isRecommended': isRecommended,
      if (recommendationNote != null && recommendationNote!.isNotEmpty) 'recommendationNote': recommendationNote,
      if (isNotRecommended) 'isNotRecommended': isNotRecommended,
      if (notRecommendedReason != null && notRecommendedReason!.isNotEmpty) 'notRecommendedReason': notRecommendedReason,
      if (offersAccessOverride != null) 'offersAccessOverride': offersAccessOverride,
      if (isSmoker) 'isSmoker': isSmoker,
      'isBlocked': isBlocked,
      if (isBlockedOffice) 'isBlockedOffice': isBlockedOffice,
      'blockReason': blockReason,
      'hasWorkedWithUs': hasWorkedWithUs,
      'pastClients': pastClients,
      'isCurrentlyWorking': isCurrentlyWorking,
      'currentClientName': currentClientName,
      if (workStartDate != null) 'workStartDate': workStartDate!.toIso8601String(),
      if (workStopDate != null) 'workStopDate': workStopDate!.toIso8601String(),
      'openingBalance': openingBalance,
      'notes': notes,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'createdBy': createdBy,
      'hasLoginAccount': hasLoginAccount,
      'loginUsername': loginUsername,
      'loginPassword': loginPassword,
      'lastSmsSentAt': lastSmsSentAt?.toIso8601String(),
      if (hasLocation) ...{
        'lastLatitude': lastLatitude,
        'lastLongitude': lastLongitude,
        if (lastLocationAccuracy != null) 'lastLocationAccuracy': lastLocationAccuracy,
        if (lastLocationUpdate != null) 'lastLocationUpdate': lastLocationUpdate!.toIso8601String(),
        if (lastLocationSource != null) 'lastLocationSource': lastLocationSource,
      },
      if (lastSeenOnline != null) 'lastSeenOnline': lastSeenOnline!.toIso8601String(),
      if (lastLoginAt != null) 'lastLoginAt': lastLoginAt!.toIso8601String(),
      if (hasLoginLocation) ...{
        'lastLoginLatitude': lastLoginLatitude,
        'lastLoginLongitude': lastLoginLongitude,
        if (lastLoginAccuracy != null) 'lastLoginAccuracy': lastLoginAccuracy,
      },
    };
  }

  factory CaregiverModel.fromMap(Map<String, dynamic> map) {
    final rawLat = (map['lastLatitude'] as num?)?.toDouble();
    final rawLng = (map['lastLongitude'] as num?)?.toDouble();
    final rawLoginLat = (map['lastLoginLatitude'] as num?)?.toDouble();
    final rawLoginLng = (map['lastLoginLongitude'] as num?)?.toDouble();

    final safeLat = (rawLat != null && rawLat != 0.0 && rawLat.abs() > 0.001) ? rawLat : null;
    final safeLng = (rawLng != null && rawLng != 0.0 && rawLng.abs() > 0.001) ? rawLng : null;
    final hasLoc = safeLat != null && safeLng != null;

    final safeLoginLat = (rawLoginLat != null && rawLoginLat != 0.0 && rawLoginLat.abs() > 0.001) ? rawLoginLat : null;
    final safeLoginLng = (rawLoginLng != null && rawLoginLng != 0.0 && rawLoginLng.abs() > 0.001) ? rawLoginLng : null;
    final hasLoginLoc = safeLoginLat != null && safeLoginLng != null;

    final rawCode = (map['code'] ?? '').toString().trim();
    final rawNotes = map['notes']?.toString() ?? '';
    final rawNid = (map['nationalId'] ?? '').toString();
    final rawQual = (map['qualification'] ?? '').toString();

    // Resilient fallbacks so even if an older app version syncs back without new JSON keys,
    // recommended / roster / blocked-office / age tags are NEVER lost!
    final bool recoveredBlockedOffice =
        map['isBlockedOffice'] == true || rawCode.toUpperCase().startsWith('BO-');
    final bool recoveredRecommended =
        map['isRecommended'] == true || rawNotes.contains('⭐ مرشح') || rawNotes.contains('مرشح وموثوق');
    final bool recoveredNotRecommended =
        map['isNotRecommended'] == true || rawNotes.contains('⚠️ غير مرشح');
    String? recoveredNotRecReason = map['notRecommendedReason']?.toString();
    if ((recoveredNotRecReason == null || recoveredNotRecReason.trim().isEmpty) && rawNotes.contains('سبب عدم الترشيح:')) {
      final m = RegExp(r'سبب عدم الترشيح:\s*([^|]+)').firstMatch(rawNotes);
      if (m != null) recoveredNotRecReason = m.group(1)!.trim();
    }
    bool? recoveredOffersOverride;
    if (map['offersAccessOverride'] is bool) {
      recoveredOffersOverride = map['offersAccessOverride'] as bool;
    } else if (rawNotes.contains('حظر الفرص: يدوي')) {
      recoveredOffersOverride = false;
    } else if (rawNotes.contains('فتح الفرص: يدوي')) {
      recoveredOffersOverride = true;
    }
    final bool recoveredSmoker =
        map['isSmoker'] == true || rawNotes.contains('مدخن') || rawNotes.contains('مدخخن');
    String recoveredGender = (map['gender'] ?? '').toString().trim().toLowerCase();
    if (recoveredGender.isEmpty) {
      if (rawNotes.contains('النوع: ولاد') || rawNotes.contains('النوع: ذكر')) {
        recoveredGender = 'male';
      } else if (rawNotes.contains('النوع: بنات') || rawNotes.contains('النوع: أنثى')) {
        recoveredGender = 'female';
      } else {
        recoveredGender = extractGenderFromNationalId(rawNid) ?? '';
      }
    }
    final bool recoveredQuickVisits =
        map['acceptsQuickVisits'] == true ||
        rawNotes.contains('زيارات سريعة') ||
        rawNotes.contains('زيار') ||
        (map['workSystem'] ?? '').toString().contains('زيار');
    String recoveredWorkSystem = (map['workSystem'] ?? '').toString().trim();
    if (recoveredWorkSystem.isEmpty) {
      final m = RegExp(r'نظام:\s*([^|]+)').firstMatch(rawNotes);
      if (m != null) recoveredWorkSystem = m.group(1)!.trim();
    }
    String recoveredEducation = (map['educationLevel'] ?? '').toString().trim();
    if (recoveredEducation.isEmpty) {
      final m = RegExp(r'التعليم:\s*([^|]+)').firstMatch(rawNotes);
      if (m != null) recoveredEducation = m.group(1)!.trim();
    }
    int? recoveredAge = (map['age'] as num?)?.toInt();
    if (recoveredAge == null) {
      final m = RegExp(r'السن:\s*(\d{2})').firstMatch(rawNotes);
      if (m != null) recoveredAge = int.tryParse(m.group(1)!);
    }
    recoveredAge ??= extractAgeFromNationalId(rawNid);

    return CaregiverModel(
      id: map['id'] ?? '',
      code: rawCode,
      name: map['name'] ?? '',
      nationalId: rawNid,
      phone: phoneClean(map['phone']),
      qualification: rawQual,
      educationLevel: recoveredEducation,
      workSystem: recoveredWorkSystem,
      age: recoveredAge,
      gender: recoveredGender,
      address: map['address'] ?? '',
      residenceArea: map['residenceArea'] ?? '',
      weight: (map['weight'] as num?)?.toDouble(),
      height: (map['height'] as num?)?.toDouble(),
      shiftPreference: map['shiftPreference'] ?? 'both',
      acceptsQuickVisits: recoveredQuickVisits,
      dailyPrice: (map['dailyPrice'] as num?)?.toDouble() ?? 0.0,
      rating: (map['rating'] as num?)?.toDouble() ?? 5.0,
      isRecommended: recoveredRecommended && !recoveredNotRecommended,
      recommendationNote: map['recommendationNote']?.toString(),
      isNotRecommended: recoveredNotRecommended,
      notRecommendedReason: recoveredNotRecReason,
      offersAccessOverride: recoveredOffersOverride,
      isSmoker: recoveredSmoker,
      isBlocked: map['isBlocked'] ?? false,
      isBlockedOffice: recoveredBlockedOffice,
      blockReason: map['blockReason'],
      hasWorkedWithUs: map['hasWorkedWithUs'] ?? false,
      pastClients: (map['pastClients'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      isCurrentlyWorking: map['isCurrentlyWorking'] ?? false,
      currentClientName: map['currentClientName'],
      workStartDate: map['workStartDate'] != null ? DateTime.tryParse(map['workStartDate'].toString()) : null,
      workStopDate: map['workStopDate'] != null ? DateTime.tryParse(map['workStopDate'].toString()) : null,
      openingBalance: (map['openingBalance'] as num?)?.toDouble() ?? 0.0,
      notes: map['notes'],
      createdAt: map['createdAt'] != null ? DateTime.tryParse(map['createdAt']) : null,
      updatedAt: map['updatedAt'] != null ? DateTime.tryParse(map['updatedAt']) : null,
      createdBy: map['createdBy'] ?? 'shimaa',
      hasLoginAccount: map['hasLoginAccount'] ?? false,
      loginUsername: map['loginUsername'],
      loginPassword: map['loginPassword'],
      lastSmsSentAt: map['lastSmsSentAt'] != null ? DateTime.tryParse(map['lastSmsSentAt']) : null,
      lastLatitude: hasLoc ? safeLat : null,
      lastLongitude: hasLoc ? safeLng : null,
      lastLocationAccuracy: hasLoc ? (map['lastLocationAccuracy'] as num?)?.toDouble() : null,
      lastLocationUpdate: hasLoc && map['lastLocationUpdate'] != null ? DateTime.tryParse(map['lastLocationUpdate']) : null,
      lastLocationSource: hasLoc ? map['lastLocationSource'] : null,
      lastSeenOnline: map['lastSeenOnline'] != null ? DateTime.tryParse(map['lastSeenOnline']) : null,
      lastLoginAt: map['lastLoginAt'] != null ? DateTime.tryParse(map['lastLoginAt']) : null,
      lastLoginLatitude: hasLoginLoc ? safeLoginLat : null,
      lastLoginLongitude: hasLoginLoc ? safeLoginLng : null,
      lastLoginAccuracy: hasLoginLoc ? (map['lastLoginAccuracy'] as num?)?.toDouble() : null,
    );
  }

  static String phoneClean(dynamic val) {
    if (val == null) return '';
    final s = val.toString().trim();
    if (s.isEmpty) return '';
    return normalizeEgyptianPhone(s);
  }
}
