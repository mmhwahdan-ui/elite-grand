/// إعدادات القواعد المالية وتوزيع الأرباح القابلة للتعديل المباشر من داخل البرنامج
/// حصرياً لـ أ/ وهدان (المدير العام) و أ/ زيزو (المدير المالي) — متزامنة لحظياً 24/7 على السحابة
class FinancialSettingsModel {
  final double mandatoryReserve; // الاحتياطي الإجباري / أصل رأس المال (افتراضي 36,000 ج)
  final double wahdanSharePct; // نسبة أ/ وهدان (افتراضي 40%)
  final double shimaaSharePct; // نسبة أ/ شيماء (افتراضي 40%)
  final double zezoSharePct; // نسبة أ/ زيزو (افتراضي 20%)
  final bool shimaaMinGuaranteeEnabled; // تفعيل بند الحد الأدنى لشيماء (ملغى افتراضياً = false)
  final double shimaaMinGuaranteeAmount; // مبلغ الحد الأدنى لو تم تفعيله (0 افتراضياً)
  final bool allPartnerLoansFromReserve; // اعتبار كل سلف الشركاء المعلقة قروض طويلة الأجل تُخصم من الاحتياطي
  final bool singleInstallmentPerPartner; // خصم قسط واحد موحّد شهرياً لكل شريك حتى لو لديه أكثر من قرض
  final bool assistantEnabledForZezo; // إظهار المساعد الذكي لحساب أ/ زيزو (بتحكم أ/ وهدان)
  final bool assistantEnabledForShimaa; // إظهار المساعد الذكي لحساب أ/ شيماء (بتحكم أ/ وهدان)
  final bool autoSendFinancialToWhatsAppAccountsGroup; // إرسال الحركات المالية تلقائياً لجروب «حسابات Elite»
  final String updatedAt;
  final String updatedBy;

  const FinancialSettingsModel({
    this.mandatoryReserve = 36000.0,
    this.wahdanSharePct = 40.0,
    this.shimaaSharePct = 40.0,
    this.zezoSharePct = 20.0,
    this.shimaaMinGuaranteeEnabled = false,
    this.shimaaMinGuaranteeAmount = 0.0,
    this.allPartnerLoansFromReserve = true,
    this.singleInstallmentPerPartner = true,
    this.assistantEnabledForZezo = true,
    this.assistantEnabledForShimaa = true,
    this.autoSendFinancialToWhatsAppAccountsGroup = true,
    this.updatedAt = '',
    this.updatedBy = '',
  });

  factory FinancialSettingsModel.defaults() => const FinancialSettingsModel();

  FinancialSettingsModel copyWith({
    double? mandatoryReserve,
    double? wahdanSharePct,
    double? shimaaSharePct,
    double? zezoSharePct,
    bool? shimaaMinGuaranteeEnabled,
    double? shimaaMinGuaranteeAmount,
    bool? allPartnerLoansFromReserve,
    bool? singleInstallmentPerPartner,
    bool? assistantEnabledForZezo,
    bool? assistantEnabledForShimaa,
    bool? autoSendFinancialToWhatsAppAccountsGroup,
    String? updatedAt,
    String? updatedBy,
  }) {
    return FinancialSettingsModel(
      mandatoryReserve: mandatoryReserve ?? this.mandatoryReserve,
      wahdanSharePct: wahdanSharePct ?? this.wahdanSharePct,
      shimaaSharePct: shimaaSharePct ?? this.shimaaSharePct,
      zezoSharePct: zezoSharePct ?? this.zezoSharePct,
      shimaaMinGuaranteeEnabled: shimaaMinGuaranteeEnabled ?? this.shimaaMinGuaranteeEnabled,
      shimaaMinGuaranteeAmount: shimaaMinGuaranteeAmount ?? this.shimaaMinGuaranteeAmount,
      allPartnerLoansFromReserve: allPartnerLoansFromReserve ?? this.allPartnerLoansFromReserve,
      singleInstallmentPerPartner: singleInstallmentPerPartner ?? this.singleInstallmentPerPartner,
      assistantEnabledForZezo: assistantEnabledForZezo ?? this.assistantEnabledForZezo,
      assistantEnabledForShimaa: assistantEnabledForShimaa ?? this.assistantEnabledForShimaa,
      autoSendFinancialToWhatsAppAccountsGroup:
          autoSendFinancialToWhatsAppAccountsGroup ?? this.autoSendFinancialToWhatsAppAccountsGroup,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'mandatoryReserve': mandatoryReserve,
      'wahdanSharePct': wahdanSharePct,
      'shimaaSharePct': shimaaSharePct,
      'zezoSharePct': zezoSharePct,
      'shimaaMinGuaranteeEnabled': shimaaMinGuaranteeEnabled,
      'shimaaMinGuaranteeAmount': shimaaMinGuaranteeAmount,
      'allPartnerLoansFromReserve': allPartnerLoansFromReserve,
      'singleInstallmentPerPartner': singleInstallmentPerPartner,
      'assistantEnabledForZezo': assistantEnabledForZezo,
      'assistantEnabledForShimaa': assistantEnabledForShimaa,
      'autoSendFinancialToWhatsAppAccountsGroup': autoSendFinancialToWhatsAppAccountsGroup,
      'updatedAt': updatedAt,
      'updatedBy': updatedBy,
    };
  }

  factory FinancialSettingsModel.fromMap(Map<String, dynamic>? map) {
    if (map == null) return FinancialSettingsModel.defaults();
    return FinancialSettingsModel(
      mandatoryReserve: (map['mandatoryReserve'] as num?)?.toDouble() ?? 36000.0,
      wahdanSharePct: (map['wahdanSharePct'] as num?)?.toDouble() ?? 40.0,
      shimaaSharePct: (map['shimaaSharePct'] as num?)?.toDouble() ?? 40.0,
      zezoSharePct: (map['zezoSharePct'] as num?)?.toDouble() ?? 20.0,
      shimaaMinGuaranteeEnabled: map['shimaaMinGuaranteeEnabled'] == true,
      shimaaMinGuaranteeAmount: (map['shimaaMinGuaranteeAmount'] as num?)?.toDouble() ?? 0.0,
      allPartnerLoansFromReserve: map['allPartnerLoansFromReserve'] != false,
      singleInstallmentPerPartner: map['singleInstallmentPerPartner'] != false,
      assistantEnabledForZezo: map['assistantEnabledForZezo'] != false,
      assistantEnabledForShimaa: map['assistantEnabledForShimaa'] != false,
      autoSendFinancialToWhatsAppAccountsGroup: map['autoSendFinancialToWhatsAppAccountsGroup'] != false,
      updatedAt: map['updatedAt']?.toString() ?? '',
      updatedBy: map['updatedBy']?.toString() ?? '',
    );
  }
}
