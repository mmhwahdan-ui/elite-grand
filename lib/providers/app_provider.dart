import 'package:intl/intl.dart' hide TextDirection;
import '../models/app_notification_model.dart';
import '../models/period_financial_summary.dart';
import '../services/sound_service.dart';
import '../services/sms_service.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/user_model.dart';
import '../models/client_model.dart';
import '../models/payment_model.dart';
import '../models/expense_model.dart';
import '../models/service_day_model.dart';
import '../models/nurse_transaction_model.dart';
import '../models/partner_loan_model.dart';
import '../models/partner_settlement_model.dart';
import '../models/caregiver_model.dart';
import '../models/chat_message_model.dart';
import '../models/case_offer_model.dart';
import '../models/management_instruction_model.dart';
import '../models/settlement_report_model.dart';
import '../models/leakage_alert_model.dart';
import '../models/establishment_debt_model.dart';
import '../models/financial_settings_model.dart';
import '../models/dues_request_model.dart';
import '../models/dispatch_invitation_model.dart';
import '../models/whatsapp_bridge_model.dart';
import '../data/app_guide_data.dart';
import '../services/storage_service.dart';
import '../services/cloud_sync_service.dart';
import '../utils/arabic_date_format.dart';

class CaregiverRegistrationResult {
  final bool success;
  final String message;
  final CaregiverModel? caregiver;
  final String? username;
  final String? password;
  final bool isDuplicate;

  const CaregiverRegistrationResult({
    required this.success,
    required this.message,
    this.caregiver,
    this.username,
    this.password,
    this.isDuplicate = false,
  });
}

class AppProvider extends ChangeNotifier {
  final StorageService storageService;
  late final CloudSyncService cloudSyncService;
  final Uuid _uuid = const Uuid();

  UserModel? _currentUser;
  UserModel? _impersonatorAdminUser;
  List<UserModel> _users = [];
  List<ClientModel> _clients = [];
  List<PaymentModel> _payments = [];
  List<ExpenseModel> _expenses = [];
  List<ServiceDayModel> _serviceDays = [];
  List<NurseTransactionModel> _nurseTransactions = [];
  List<PartnerLoanModel> _partnerLoans = [];
  List<PartnerSettlementModel> _partnerSettlements = [];
  List<CaregiverModel> _caregivers = [];
  List<ChatMessageModel> _chatMessages = [];
  final Set<String> _knownChatMessageIds = {};
  int _unreadChatCount = 0;
  List<CaseOfferModel> _caseOffers = [];
  final Set<String> _knownCaseOfferIds = {};
  List<ManagementInstructionModel> _managementInstructions = [];
  final Set<String> _knownInstructionIds = {};
  List<String> _deletedIds = [];
  Map<String, double> _openingBalances = {'bank': 0.0, 'wallet': 0.0, 'cash': 0.0};
  EstablishmentDebtLedger _establishmentDebt = EstablishmentDebtLedger.defaultSeeded();
  FinancialSettingsModel _financialSettings = FinancialSettingsModel.defaults();
  List<DuesRequestModel> _duesRequests = [];
  List<DispatchInvitationModel> _dispatchInvitations = [];
  String _lastSeenGuideVersion = '';

  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  List<AppNotificationModel> _notifications = [];
  final Set<String> _knownNotificationIds = {};
  int _unreadNotificationCount = 0;
  bool _soundAlertsEnabled = true;

  List<LeakageAlertModel> _leakageAlerts = [];
  final Set<String> _knownLeakageAlertIds = {};

  WhatsAppBridgeState _whatsappBridge = WhatsAppBridgeState.empty();
  WhatsAppBridgeState get whatsappBridge => _whatsappBridge;

  /// حصرياً للإدارة الثلاثة فقط (أ/ وهدان، أ/ شيماء، أ/ زيزو) — منفصل تماماً عن التمريض أو أي شركة أخرى
  bool get canAccessWhatsAppGroups {
    final u = _currentUser?.username.toLowerCase().trim() ?? '';
    return u == 'wahdan' || u == 'shimaa' || u == 'zezo';
  }

  bool _isLoading = false;
  String? _statusMessage;
  String _companyName = 'إيليت هوم كير';
  String _companySubtitle = 'تمريض منزلي ورعاية صحية متكاملة';
  String? _companyLogoUrl;
  double _fontScale = 1.0;

  // =========================================================================
  // Ultra-fast per-generation in-memory caches (cleared automatically on every
  // state change via notifyListeners() AND on calendar date rollover)
  // =========================================================================
  String _cacheDayKey = '';
  final Map<String, List<ServiceDayModel>> _cachedClientEffectiveDays = {};
  List<ServiceDayModel>? _cachedAllEffectiveServiceDays;
  List<ServiceDayModel>? _cachedTodayEffectiveShifts;
  List<String>? _cachedAllNurseNames;
  final Map<String, String> _cachedCanonicalNurseName = {};
  final Map<String, bool> _cachedNurseNameMatch = {};
  final Map<String, List<ServiceDayModel>> _cachedNurseShifts = {};
  double? _cachedTotalClientDebts;
  double? _cachedTotalClientAdvances;
  double? _cachedTotalUnpaidCaregiverDues;
  double? _cachedTotalCaregiverOverpaidAdvances;

  void _invalidateDerivedCaches() {
    _cachedClientEffectiveDays.clear();
    _cachedAllEffectiveServiceDays = null;
    _cachedTodayEffectiveShifts = null;
    _cachedAllNurseNames = null;
    _cachedCanonicalNurseName.clear();
    _cachedNurseNameMatch.clear();
    _cachedNurseShifts.clear();
    _cachedTotalClientDebts = null;
    _cachedTotalClientAdvances = null;
    _cachedTotalUnpaidCaregiverDues = null;
    _cachedTotalCaregiverOverpaidAdvances = null;
  }

  void _ensureCacheDayFresh() {
    final now = DateTime.now();
    final key = '${now.year}-${now.month}-${now.day}';
    if (_cacheDayKey != key) {
      _cacheDayKey = key;
      _invalidateDerivedCaches();
    }
  }

  bool _isBackgroundPushing = false;
  bool _needsAnotherBackgroundPush = false;

  void _triggerBackgroundPush() {
    if (_isBackgroundPushing) {
      _needsAnotherBackgroundPush = true;
      return;
    }
    _isBackgroundPushing = true;
    Future<void>(() async {
      try {
        do {
          _needsAnotherBackgroundPush = false;
          final success = await cloudSyncService.pushData(
            clients: List<ClientModel>.from(_clients),
            payments: List<PaymentModel>.from(_payments),
            expenses: List<ExpenseModel>.from(_expenses),
            serviceDays: List<ServiceDayModel>.from(_serviceDays),
            nurseTransactions: List<NurseTransactionModel>.from(_nurseTransactions),
            partnerLoans: List<PartnerLoanModel>.from(_partnerLoans),
            partnerSettlements: List<PartnerSettlementModel>.from(_partnerSettlements),
            users: List<UserModel>.from(_users),
            caregivers: List<CaregiverModel>.from(_caregivers),
            chatMessages: List<ChatMessageModel>.from(_chatMessages),
            caseOffers: List<CaseOfferModel>.from(_caseOffers),
            notifications: List<AppNotificationModel>.from(_notifications),
            managementInstructions: List<ManagementInstructionModel>.from(_managementInstructions),
            deletedIds: List<String>.from(_deletedIds),
            openingBalances: Map<String, double>.from(_openingBalances),
            establishmentDebt: _establishmentDebt,
            financialSettings: _financialSettings,
            duesRequests: List<DuesRequestModel>.from(_duesRequests),
            dispatchInvitations: List<DispatchInvitationModel>.from(_dispatchInvitations),
          );
          if (success && !_needsAnotherBackgroundPush) {
            _hasPendingOfflineSync = false;
            await storageService.savePendingOfflineSync(false);
            super.notifyListeners(); // Sync badge update only — no need to bust math caches
          }
        } while (_needsAnotherBackgroundPush);
      } catch (_) {
        // Offline mode: changes safely saved locally, will auto-sync once online
      } finally {
        _isBackgroundPushing = false;
      }
    });
  }

  AppProvider({required this.storageService}) {
    cloudSyncService = CloudSyncService(
      cloudEndpoint: storageService.getCloudEndpoint(),
    );
    _initData();
  }

  // Getters
  UserModel? get currentUser => _currentUser;
  UserModel? get impersonatorAdminUser => _impersonatorAdminUser;
  bool get isImpersonating => _impersonatorAdminUser != null;
  String get companyName => _companyName;
  String get companySubtitle => _companySubtitle;
  String? get companyLogoUrl => _companyLogoUrl;
  double get fontScale => _fontScale;

  String get fontScaleLabel {
    final pct = (_fontScale * 100).round();
    if (pct <= 93) return 'صغير ($pct%)';
    if (pct <= 105) return 'عادي ($pct%)';
    if (pct <= 118) return 'كبير ($pct%)';
    return 'كبير جداً ($pct%)';
  }

  Future<void> setFontScale(double scale) async {
    final clamped = double.parse(scale.clamp(0.85, 1.30).toStringAsFixed(2));
    if ((_fontScale - clamped).abs() < 0.001) return;
    _fontScale = clamped;
    await storageService.saveFontScale(_fontScale);
    notifyListeners();
  }
  List<LeakageAlertModel> get leakageAlerts => List.unmodifiable(_leakageAlerts);
  List<LeakageAlertModel> get activeLeakageAlerts => _leakageAlerts.where((a) => !a.isDismissed).toList();
  int get activeLeakageAlertsCount => activeLeakageAlerts.length;
  List<UserModel> get users => List.unmodifiable(_users);
  List<ClientModel> get clients => List.unmodifiable(_clients);
  List<PaymentModel> get payments => List.unmodifiable(_payments);
  List<ExpenseModel> get expenses => List.unmodifiable(_expenses);
  List<ServiceDayModel> get serviceDays => List.unmodifiable(_serviceDays);
  List<NurseTransactionModel> get nurseTransactions => List.unmodifiable(_nurseTransactions);
  List<PartnerLoanModel> get partnerLoans => List.unmodifiable(_partnerLoans);
  List<PartnerSettlementModel> get partnerSettlements => List.unmodifiable(_partnerSettlements);
  List<CaregiverModel> get caregivers => List.unmodifiable(_caregivers);
  List<ChatMessageModel> get chatMessages => List.unmodifiable(_chatMessages);
  int get unreadChatCount => _unreadChatCount;
  List<CaseOfferModel> get caseOffers => List.unmodifiable(_caseOffers);
  List<CaseOfferModel> get openCaseOffers => _caseOffers.where((o) => o.isOpen).toList();
  int get openCaseOffersCount => openCaseOffers.length;
  List<ManagementInstructionModel> get managementInstructions => List.unmodifiable(_managementInstructions);
  List<ManagementInstructionModel> get activeManagementInstructions => _managementInstructions.where((i) => i.isActive).toList();
  List<String> get deletedIds => List.unmodifiable(_deletedIds);
  Map<String, double> get openingBalances => Map.unmodifiable(_openingBalances);
  EstablishmentDebtLedger get establishmentDebt => _establishmentDebt;
  FinancialSettingsModel get financialSettings => _financialSettings;
  List<DuesRequestModel> get duesRequests => List.unmodifiable(_duesRequests);
  List<DuesRequestModel> get pendingDuesRequests =>
      _duesRequests.where((r) => r.isPending).toList()
        ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
  int get pendingDuesRequestsCount => _duesRequests.where((r) => r.isPending).length;

  List<DispatchInvitationModel> get dispatchInvitations => List.unmodifiable(_dispatchInvitations);
  List<DispatchInvitationModel> get activeDispatchInvitations =>
      _dispatchInvitations.where((d) => d.isActive).toList()
        ..sort((a, b) => b.sentAt.compareTo(a.sentAt));
  int get activeDispatchInvitationsCount => _dispatchInvitations.where((d) => d.isActive).length;

  /// دعوات التحرّك النشطة الموجّهة لمقدم الخدمة المسجل دخوله حالياً
  List<DispatchInvitationModel> get currentNurseActiveDispatches {
    final cg = currentNurseCaregiver;
    if (cg == null) return const [];
    return _dispatchInvitations
        .where((d) =>
            d.isActive &&
            ((d.caregiverId.isNotEmpty && d.caregiverId == cg.id) ||
                isNurseNameMatch(d.nurseName, cg.name)))
        .toList()
      ..sort((a, b) => b.sentAt.compareTo(a.sentAt));
  }

  /// دعوات التحرّك النشطة الخاصة بحالة عميل معينة (تظهر في كارت العميل للإدارة مع زر إثبات حضور يدوي)
  List<DispatchInvitationModel> getActiveDispatchesForClient(String clientId) =>
      _dispatchInvitations.where((d) => d.clientId == clientId && d.isActive).toList()
        ..sort((a, b) => b.sentAt.compareTo(a.sentAt));
  List<DuesRequestModel> get scheduledPostPayoutRadars =>
      _duesRequests.where((r) => r.isRadarPendingCountdown).toList();
  bool get hasUnseenGuideUpdate => _lastSeenGuideVersion != AppGuideData.currentAppVersion;

  Future<void> markGuideVersionSeen(String version) async {
    if (_lastSeenGuideVersion == version) return;
    _lastSeenGuideVersion = version;
    await storageService.saveLastSeenGuideVersion(version);
    super.notifyListeners();
  }

  /// صلاحية تعديل القواعد المالية وقروض الشركاء وتصفير الأرصدة — حصرياً لـ أ/ وهدان و أ/ زيزو
  bool get canManageFinancialRules => isManager || isAccountant;
  List<ClientModel> get recurringActiveClients =>
      _clients.where((c) => c.status == 'active' && c.id != 'cli_quick_visit').toList();

  /// إجمالي سلف التمريض القائمة حالياً (المبالغ المصروفة كسلف للتمريض)
  double get activeNurseAdvancesTotal {
    return _nurseTransactions
        .where((t) => t.type == 'advance')
        .fold(0.0, (s, t) => s + t.amount);
  }

  /// إجمالي سلف الشركاء قصيرة الأجل (غير قرض رأس المال)
  double get partnerShortTermAdvancesTotal {
    return _partnerLoans
        .where((l) => l.remainingAmount > 0 && !(l.partnerUsername == 'shimaa' && l.repaymentType == 'installments'))
        .fold(0.0, (s, l) => s + l.remainingAmount);
  }
  bool get isLoading => _isLoading;
  String? get statusMessage => _statusMessage;
  SyncStatus get syncStatus => cloudSyncService.status;
  DateTime? get lastSyncTime => cloudSyncService.lastSyncTime;
  bool _hasPendingOfflineSync = false;
  bool get hasPendingOfflineSync => _hasPendingOfflineSync;
  bool get isOnline => cloudSyncService.status != SyncStatus.offline;

  List<AppNotificationModel> get notifications => List.unmodifiable(_notifications);
  int get unreadNotificationCount => _unreadNotificationCount;
  int get unreadNotificationsCount => _unreadNotificationCount;
  bool get soundAlertsEnabled => _soundAlertsEnabled;

  void toggleSoundAlerts(bool val) {
    _soundAlertsEnabled = val;
    notifyListeners();
  }

  void markNotificationsAsRead() {
    _unreadNotificationCount = 0;
    notifyListeners();
  }

  void clearNotifications() async {
    _notifications.clear();
    await storageService.saveNotifications(_notifications);
    notifyListeners();
  }

  bool _hasDismissedThursdayBanner = false;

  bool get isTodayThursday => DateTime.now().weekday == DateTime.thursday;

  bool get showThursdayBanner => isTodayThursday && !_hasDismissedThursdayBanner && (isAdmin || isManager || isFollowup || isAccountant);

  void dismissThursdayBanner() {
    _hasDismissedThursdayBanner = true;
    notifyListeners();
  }

  /// فحص وإطلاق تنبيه صوتي وإشعار للإدارة يوم الخميس لتقفيل الحساب الأسبوعي
  Future<void> checkThursdayWeeklySettlementAlert({bool forcePlaySound = false}) async {
    final now = DateTime.now();
    final isThursday = now.weekday == DateTime.thursday;
    final todayStr = DateFormat('yyyy-MM-dd').format(now);

    final lastAlert = storageService.loadLastThursdayAlertDate();
    final shouldAlertToday = isThursday && (lastAlert != todayStr);

    if (shouldAlertToday || forcePlaySound) {
      if (_soundAlertsEnabled) {
        SoundService.playWeeklySettlementSound();
      }

      if (shouldAlertToday) {
        await storageService.saveLastThursdayAlertDate(todayStr);

        final notifId = 'ntf_thu_$todayStr';
        if (!_notifications.any((n) => n.id == notifId)) {
          final notif = AppNotificationModel(
            id: notifId,
            title: '🔔 تنبيه تقفيل الحساب الأسبوعي (يوم الخميس)',
            description: 'اليوم موعد انتهاء دورة الخدمة الأسبوعية وتقفيل حسابات الورديات ومستحقات مقدمي الخدمة والعملاء.',
            actionType: 'weekly_settlement',
            userId: _currentUser?.id ?? 'sys_settlement',
            userName: 'النظام الآلي للشركة',
            userRole: 'التنبيهات الإدارية',
            timestamp: now,
          );
          _notifications.insert(0, notif);
          _unreadNotificationCount++;
          await storageService.saveNotifications(_notifications);
        }
      }
      notifyListeners();
    }
  }

  // Opening Balances Getters
  double get bankOpeningBalance => _openingBalances['bank'] ?? 0.0;
  double get walletOpeningBalance => _openingBalances['wallet'] ?? 0.0;
  double get cashOpeningBalance => _openingBalances['cash'] ?? 0.0;

  // Channel Collections (الوارد والتحصيلات حسب القناة)
  double get bankCollections =>
      _payments.where((p) => p.paymentChannel == 'bank').fold(0.0, (s, p) => s + p.amount);

  double get walletCollections =>
      _payments.where((p) => p.paymentChannel == 'wallet').fold(0.0, (s, p) => s + p.amount);

  double get cashCollections =>
      _payments.where((p) => p.paymentChannel == 'cash').fold(0.0, (s, p) => s + p.amount);

  // Channel Expenses (المنصرف والمصروفات حسب القناة)
  double get bankExpenses =>
      _expenses.where((e) => e.paymentChannel == 'bank').fold(0.0, (s, e) => s + e.amount);

  double get walletExpenses =>
      _expenses.where((e) => e.paymentChannel == 'wallet').fold(0.0, (s, e) => s + e.amount);

  double get cashExpenses =>
      _expenses.where((e) => e.paymentChannel == 'cash').fold(0.0, (s, e) => s + e.amount);

  // Current Running Channel Balances (الأرصدة الحالية الفعلية)
  double get currentBankBalance => bankOpeningBalance + bankCollections - bankExpenses;
  double get currentWalletBalance => walletOpeningBalance + walletCollections - walletExpenses;
  double get currentCashBalance => cashOpeningBalance + cashCollections - cashExpenses;

  // Total Available Treasury Balance (إجمالي السيولة المتاحة)
  double get totalTreasuryBalance => currentBankBalance + currentWalletBalance + currentCashBalance;

  // Role checks for convenience
  bool get isManager => _currentUser?.roleType == 'manager' || _currentUser?.username == 'wahdan';
  bool get isAccountant => _currentUser?.roleType == 'accountant' || _currentUser?.username == 'zezo';
  bool get isFollowup => _currentUser?.roleType == 'followup' || _currentUser?.username == 'shimaa';
  bool get isAdmin => isManager || isFollowup || isAccountant || canManageCaregivers;

  // Permission checks
  bool get canAddClient => isManager || (_currentUser?.permissions.canAddClient ?? false);
  bool get canEditClient => isManager || (_currentUser?.permissions.canEditClient ?? false);
  bool get canSetPrice =>
      isManager ||
      isFollowup ||
      _currentUser?.username == 'shimaa' ||
      (_currentUser?.permissions.canSetPrice ?? false);
  bool get canStartService => isManager || (_currentUser?.permissions.canStartService ?? false);
  bool get canEndService => isManager || (_currentUser?.permissions.canEndService ?? false);
  bool get canRecordPayment => isManager || (_currentUser?.permissions.canRecordPayment ?? false);
  bool get canRecordExpense => isManager || (_currentUser?.permissions.canRecordExpense ?? false);
  bool get canViewFinancialReports =>
      isManager ||
      isFollowup ||
      isAccountant ||
      _currentUser?.username == 'wahdan' ||
      _currentUser?.username == 'shimaa' ||
      _currentUser?.username == 'zezo' ||
      (_currentUser?.permissions.canViewFinancialReports ?? false);
  bool get canManagePermissions => isManager || (_currentUser?.permissions.canManagePermissions ?? false);
  bool get canEditAnyData => isManager || (_currentUser?.permissions.canEditAnyData ?? false);

  /// صلاحية ملء وتعديل قاعدة بيانات مقدمي الخدمة (حصرياً لمديرة المتابعة shimaa والمدير wahdan)
  bool get canManageCaregivers =>
      _currentUser?.username == 'wahdan' ||
      _currentUser?.username == 'shimaa' ||
      isManager ||
      isFollowup ||
      (_currentUser?.permissions.canEditAnyData ?? false);

  /// هل الحساب الحالي للاطلاع فقط على قاعدة بيانات مقدمي الخدمة (مثل أ/ زيزو)
  bool get isCaregiverViewerOnly => _currentUser?.username == 'zezo' || (!canManageCaregivers);

  /// صلاحية توزيع الورديات اليومية للتمريض على الحالات (متاحة لزيزو وشيماء ووهدان والإدارة)
  bool get canDistributeShifts =>
      isManager ||
      isAccountant ||
      isFollowup ||
      _currentUser?.username == 'zezo' ||
      _currentUser?.username == 'shimaa' ||
      _currentUser?.username == 'wahdan' ||
      canStartService ||
      canEditClient ||
      canEditAnyData;

  String _dateKey(DateTime d) {
    final local = d.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  /// هل يقع هذا التاريخ ضمن أيام الخدمة التعاقدية النشطة للعميل
  bool isDateInClientContractSchedule(ClientModel client, DateTime date) {
    if (client.startDate == null || client.dailyPrice <= 0) return false;
    final eligibleStatus = client.status == 'active' ||
        client.status == 'completed' ||
        (client.status == 'stopped_by_accountant' && client.endDate != null);
    if (!eligibleStatus) return false;

    final startLocal = client.startDate!.toLocal();
    final startNorm = DateTime(startLocal.year, startLocal.month, startLocal.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final DateTime endLimit;
    if (client.endDate != null) {
      final endLocal = client.endDate!.toLocal();
      endLimit = DateTime(endLocal.year, endLocal.month, endLocal.day);
    } else {
      endLimit = today;
    }

    final dayLocal = date.toLocal();
    final dayNorm = DateTime(dayLocal.year, dayLocal.month, dayLocal.day);
    return !dayNorm.isBefore(startNorm) &&
        !dayNorm.isAfter(endLimit) &&
        client.isActiveOnWeekday(dayNorm.weekday);
  }

  /// جلب السجل اليدوي (بما في ذلك إجازة/بدون خدمة) لعميل في تاريخ محدد
  ServiceDayModel? getLoggedDayForClientDate(String clientId, DateTime date) {
    final key = _dateKey(date);
    for (final d in _serviceDays) {
      if (d.clientId == clientId && _dateKey(d.date) == key) {
        return d;
      }
    }
    return null;
  }

  /// المصدر المحاسبي الموحد لأيام الخدمة الفعلية لعميل محدد (يوم بيوم بدون أي ازدواجية أو فقدان أيام)
  /// - أي يوم مسجل في دفتر الورديات (_serviceDays) يُعتمد بممرضته وأجرها الفعلي بدقة ويُستبعد منه الممرض التلقائي تماماً.
  /// - أي يوم مُسجّل كـ 'day_off' (إجازة / بدون خدمة) يُحسب بـ 0 ج.م على العميل والممرض.
  /// - أي يوم داخل مدة العقد النشط ولم يُوزّع يدوياً بعد يُحسب تلقائياً على ممرض العقد الافتراضي.
  List<ServiceDayModel> getEffectiveClientServiceDays(ClientModel client) {
    _ensureCacheDayFresh();
    final cached = _cachedClientEffectiveDays[client.id];
    if (cached != null) return cached;
    final explicitDays = _serviceDays.where((d) => d.clientId == client.id).toList();
    final Map<String, List<ServiceDayModel>> loggedByDate = {};
    for (final d in explicitDays) {
      loggedByDate.putIfAbsent(_dateKey(d.date), () => []).add(d);
    }

    final List<ServiceDayModel> effective = [];

    // 1. Add explicitly logged working shifts (skip day_off markers; preserve both nurses on handover split days!)
    for (final entry in loggedByDate.entries) {
      final daysOnDate = entry.value;
      if (daysOnDate.any((d) => d.shiftType == 'day_off')) {
        continue;
      }
      final hasHandoverSplit = daysOnDate.any((d) => d.isHandoverSplit);
      if (hasHandoverSplit && daysOnDate.length > 1) {
        // Deduplicate by canonical nurse name so each nurse on a handover day appears once (outgoing + incoming)
        final Map<String, ServiceDayModel> byNurse = {};
        daysOnDate.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        for (final d in daysOnDate) {
          final key = getCanonicalNurseName(d.nurseName).toLowerCase();
          byNurse.putIfAbsent(key, () => d);
        }
        final splitList = byNurse.values.toList();
        // Show incoming (latest) above outgoing on the same date
        splitList.sort((a, b) {
          final aOrd = a.handoverRole == 'incoming' ? 0 : 1;
          final bOrd = b.handoverRole == 'incoming' ? 0 : 1;
          return aOrd.compareTo(bOrd);
        });
        effective.addAll(splitList);
      } else {
        // Keep the most recently created record if accidental duplicate entries exist for the exact same client & date
        daysOnDate.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        effective.add(daysOnDate.first);
      }
    }

    // 2. Fill remaining contractual working days that were not explicitly overridden
    final eligibleStatus = client.status == 'active' ||
        client.status == 'completed' ||
        (client.status == 'stopped_by_accountant' && client.endDate != null);
    if (eligibleStatus && client.startDate != null && client.dailyPrice > 0) {
      final startLocal = client.startDate!.toLocal();
      final startNorm = DateTime(startLocal.year, startLocal.month, startLocal.day);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final DateTime endLimit;
      if (client.endDate != null) {
        final endLocal = client.endDate!.toLocal();
        final candidateEnd = DateTime(endLocal.year, endLocal.month, endLocal.day);
        // Anti-regression guard: if an active client has a stale endDate older than startDate, ignore it!
        if (client.status == 'active' && candidateEnd.isBefore(startNorm)) {
          endLimit = today;
        } else {
          endLimit = candidateEnd;
        }
      } else {
        endLimit = today;
      }

      if (!startNorm.isAfter(endLimit)) {
        // استخراج آخر وقت استلام مسجّل لوردية 24 ساعة لهذه الحالة (مثل 06:30 م) لتطبيق قاعدة «كل 24 ساعة = يوم» بدقة
        String? inherited24hStartTime;
        int? inherited24hStartMins;
        if (client.serviceType == 'hours24') {
          final timed24h = explicitDays
              .where((d) =>
                  d.shiftType == 'hours24' &&
                  d.startTime != null &&
                  d.startTime!.trim().isNotEmpty &&
                  parseTimeLabelToMinutes(d.startTime) != null)
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date));
          if (timed24h.isNotEmpty) {
            inherited24hStartTime = timed24h.first.startTime!.trim();
            inherited24hStartMins = parseTimeLabelToMinutes(inherited24hStartTime);
          }
        }

        DateTime cur = startNorm;
        final defaultNurse = (client.nurseAssigned != null && client.nurseAssigned!.trim().isNotEmpty)
            ? client.nurseAssigned!.trim()
            : 'ممرض غير محدد';
        while (!cur.isAfter(endLimit)) {
          if (client.isActiveOnWeekday(cur.weekday)) {
            final key = _dateKey(cur);
            if (!loggedByDate.containsKey(key)) {
              // قاعدة الـ 24 ساعة: إذا كان اليوم هو اليوم الحالي (today) وكانت وردية أمس (24 ساعة) لا تزال جارية ولم تكمل 24 ساعة بعد، لا نولّد يوماً جديداً قبل موعد انتهائها!
              bool blockEarlyToday = false;
              if (client.serviceType == 'hours24' &&
                  cur.year == today.year &&
                  cur.month == today.month &&
                  cur.day == today.day &&
                  inherited24hStartMins != null) {
                final todayShiftStart = DateTime(
                  today.year,
                  today.month,
                  today.day,
                  inherited24hStartMins ~/ 60,
                  inherited24hStartMins % 60,
                );
                if (now.isBefore(todayShiftStart)) {
                  blockEarlyToday = true;
                }
              }
              if (!blockEarlyToday) {
                effective.add(ServiceDayModel(
                  id: 'calc_${client.id}_$key',
                  clientId: client.id,
                  clientName: client.name,
                  date: cur,
                  nurseName: defaultNurse,
                  shiftType: client.serviceType,
                  clientPrice: client.dailyPrice,
                  nursePrice: client.nurseDailyPrice,
                  startTime: inherited24hStartTime,
                  endTime: inherited24hStartTime,
                  notes: 'محسوب تلقائياً من عقد الحالة (${client.scheduleDescriptionArabic})',
                  recordedBy: client.createdBy,
                  createdAt: client.createdAt,
                ));
              }
            }
          }
          cur = cur.add(const Duration(days: 1));
        }
      }
    }

    effective.sort((a, b) => b.date.compareTo(a.date));
    _cachedClientEffectiveDays[client.id] = effective;
    return effective;
  }

  /// المصدر المحاسبي الموحد لجميع أيام الخدمة الفعلية على مستوى الشركة بالكامل
  List<ServiceDayModel> get allEffectiveServiceDays {
    _ensureCacheDayFresh();
    final cached = _cachedAllEffectiveServiceDays;
    if (cached != null) return cached;
    final List<ServiceDayModel> all = [];
    final Set<String> clientIds = {};
    for (final c in _clients) {
      clientIds.add(c.id);
      all.addAll(getEffectiveClientServiceDays(c));
    }
    // Include any orphan logged shifts whose client record was removed (excluding day_off)
    for (final d in _serviceDays) {
      if (!clientIds.contains(d.clientId) && d.shiftType != 'day_off') {
        all.add(d);
      }
    }
    all.sort((a, b) => b.date.compareTo(a.date));
    _cachedAllEffectiveServiceDays = all;
    return all;
  }

  // Filtered Client Lists (exclude synthetic cli_quick_visit bucket from active nursing case counts!)
  List<ClientModel> get activeClients =>
      _clients.where((c) => c.status == 'active' && c.id != 'cli_quick_visit').toList();

  List<ClientModel> get pendingPricingClients =>
      _clients.where((c) => c.status == 'pending_pricing').toList();

  List<ClientModel> get readyToStartClients =>
      _clients.where((c) => c.status == 'ready_to_start').toList();

  List<ClientModel> get stoppedClients =>
      _clients.where((c) => c.status == 'stopped_by_accountant').toList();

  List<ClientModel> get completedClients =>
      _clients.where((c) => c.status == 'completed').toList();

  // Financial Calculations & Service Days Calculations for a single client
  double getClientTotalPaid(String clientId) {
    return _payments
        .where((p) => p.clientId == clientId)
        .fold(0.0, (sum, p) => sum + p.amount);
  }

  /// قائمة أيام الخدمة الفعلية المسجلة لحالة معينة مرتبة من الأحدث للأقدم (تستبعد علامات الإجازة)
  List<ServiceDayModel> getClientServiceDays(String clientId) {
    final list = _serviceDays.where((d) => d.clientId == clientId && d.shiftType != 'day_off').toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// حساب عدد أيام الخدمة الفعلية للعميل (بالمصدر الموحد يوم بيوم بدون ازدواجية؛ يوم التبديل المشترك يُحسب يوماً واحداً للعميل)
  int getClientServedDaysCount(ClientModel client) {
    return getEffectiveClientServiceDays(client)
        .map((d) => _dateKey(d.date))
        .toSet()
        .length;
  }

  /// إجمالي المستحق على العميل للخدمة (إيرادات العميل الفعلية)
  double getClientAccruedCost(ClientModel client) {
    return getEffectiveClientServiceDays(client).fold(0.0, (sum, d) => sum + d.clientPrice);
  }

  /// إجمالي مستحقات التمريض لهذه الحالة
  double getClientNurseCost(ClientModel client) {
    return getEffectiveClientServiceDays(client).fold(0.0, (sum, d) => sum + d.nursePrice);
  }

  /// إجمالي ربح ومكسب الشركة من فروق الأسعار لهذه الحالة
  double getClientCompanyProfit(ClientModel client) {
    return getClientAccruedCost(client) - getClientNurseCost(client);
  }

  /// تفصيل عدد الأيام لكل ممرض عمل مع هذا العميل (شامل التوزيع اليدوي والأيام التعاقدية بدون ازدواجية)
  Map<String, int> getNurseDaysBreakdownForClient(String clientId) {
    final map = <String, int>{};
    final client = _clients.where((c) => c.id == clientId).firstOrNull;
    final days = client != null
        ? getEffectiveClientServiceDays(client)
        : _serviceDays.where((d) => d.clientId == clientId && d.shiftType != 'day_off').toList();
    for (var d in days) {
      final raw = d.nurseName.trim().isEmpty ? 'ممرض غير محدد' : d.nurseName.trim();
      final name = getCanonicalNurseName(raw);
      map[name] = (map[name] ?? 0) + 1;
    }
    return map;
  }

  /// تفصيل المستحقات المالية لكل ممرض عمل مع هذا العميل (بأجر كل ممرضة الفعلي لكل يوم)
  Map<String, double> getNurseCostBreakdownForClient(String clientId) {
    final map = <String, double>{};
    final client = _clients.where((c) => c.id == clientId).firstOrNull;
    final days = client != null
        ? getEffectiveClientServiceDays(client)
        : _serviceDays.where((d) => d.clientId == clientId && d.shiftType != 'day_off').toList();
    for (var d in days) {
      final raw = d.nurseName.trim().isEmpty ? 'ممرض غير محدد' : d.nurseName.trim();
      final name = getCanonicalNurseName(raw);
      map[name] = (map[name] ?? 0) + d.nursePrice;
    }
    return map;
  }

  /// إرجاع قائمة أسماء جميع العملاء المرتبطين بمقدم الخدمة (الحالي أولاً ثم السابقين من الورديات والحركات)
  List<String> getCaregiverClientNames(String nurseName) {
    final result = <String>[];
    final seen = <String>{};
    void addName(String? raw) {
      final t = (raw ?? '').trim();
      if (t.isEmpty || t == 'زيارة سريعة') return;
      final key = t.toLowerCase();
      if (seen.add(key)) result.add(t);
    }

    // 1. Currently assigned active clients first
    for (final c in _clients) {
      if (c.status == 'active' && c.id != 'cli_quick_visit' && isNurseNameMatch(c.nurseAssigned, nurseName)) {
        addName(c.name);
      }
    }
    // 2. Caregiver profile currentClientName
    final cg = findCaregiverByName(nurseName);
    if (cg != null && (cg.currentClientName ?? '').trim().isNotEmpty) {
      addName(cg.currentClientName);
    }
    // 3. Clients from effective service days
    for (final d in allEffectiveServiceDays) {
      if (isNurseNameMatch(d.nurseName, nurseName)) {
        addName(d.clientName);
      }
    }
    // 4. Clients from nurse transactions (advances / payouts)
    for (final t in _nurseTransactions) {
      if (isNurseNameMatch(t.nurseName, nurseName)) {
        if ((t.clientName ?? '').trim().isNotEmpty) {
          addName(t.clientName);
        } else if ((t.clientId ?? '').trim().isNotEmpty) {
          final c = _clients.where((x) => x.id == t.clientId).firstOrNull;
          if (c != null) addName(c.name);
        }
      }
    }
    return result;
  }

  /// تفصيل حسابات جميع مقدمي الخدمة الذين عملوا عند عميل محدد (كارت لكل مقدم خدمة بحسابه التفصيلي عند هذا العميل)
  List<Map<String, dynamic>> getClientCaregiversFinancialBreakdown(String clientId) {
    final client = _clients.where((c) => c.id == clientId).firstOrNull;
    if (client == null) return [];

    final now = DateTime.now();
    final todayNorm = DateTime(now.year, now.month, now.day);
    final effectiveDays = getEffectiveClientServiceDays(client);
    final elapsedDays = effectiveDays.where((d) {
      final dd = DateTime(d.date.year, d.date.month, d.date.day);
      return !dd.isAfter(todayNorm);
    }).toList();

    final Map<String, Map<String, dynamic>> byNurse = {};

    Map<String, dynamic> ensureNurse(String rawName) {
      final canon = getCanonicalNurseName(rawName.trim().isEmpty ? 'ممرض غير محدد' : rawName.trim());
      return byNurse.putIfAbsent(canon, () => {
            'nurseName': canon,
            'isCurrentAssigned': isNurseNameMatch(client.nurseAssigned, canon),
            'daysCount': 0,
            'earned': 0.0,
            'advances': 0.0,
            'payouts': 0.0,
            'firstDate': null as DateTime?,
            'lastDate': null as DateTime?,
          });
    }

    // Ensure currently assigned caregiver always appears even before first elapsed day
    if ((client.nurseAssigned ?? '').trim().isNotEmpty) {
      ensureNurse(client.nurseAssigned!);
    }

    for (final d in elapsedDays) {
      final rec = ensureNurse(d.nurseName);
      rec['daysCount'] = (rec['daysCount'] as int) + 1;
      rec['earned'] = (rec['earned'] as double) + d.nursePrice;
      final fd = rec['firstDate'] as DateTime?;
      final ld = rec['lastDate'] as DateTime?;
      if (fd == null || d.date.isBefore(fd)) rec['firstDate'] = d.date;
      if (ld == null || d.date.isAfter(ld)) rec['lastDate'] = d.date;
    }

    // Transactions linked to this client
    for (final t in _nurseTransactions) {
      final matchesClient = (t.clientId != null && t.clientId == client.id) ||
          ((t.clientName ?? '').trim().isNotEmpty && t.clientName!.trim() == client.name.trim());
      if (!matchesClient) continue;
      final rec = ensureNurse(t.nurseName);
      if (t.type == 'advance') {
        rec['advances'] = (rec['advances'] as double) + t.amount;
      } else {
        rec['payouts'] = (rec['payouts'] as double) + t.amount;
      }
    }

    final list = byNurse.values.map((rec) {
      final name = rec['nurseName'] as String;
      final earned = rec['earned'] as double;
      final adv = rec['advances'] as double;
      final pay = rec['payouts'] as double;
      final cg = findCaregiverByName(name);
      final allClients = getCaregiverClientNames(name);
      final otherClients = allClients.where((cn) => cn.trim() != client.name.trim()).toList();
      return {
        ...rec,
        'totalPaid': adv + pay,
        'netForClient': earned - (adv + pay),
        'overallRemaining': getNurseElapsedRemainingBalance(name),
        'openingBalance': cg?.openingBalance ?? 0.0,
        'otherClients': otherClients,
        'phone': cg?.phone ?? '',
        'code': cg?.code ?? '',
      };
    }).toList();

    // Sort: currently assigned first, then by lastDate desc, then by earned desc
    list.sort((a, b) {
      final aCur = a['isCurrentAssigned'] == true ? 1 : 0;
      final bCur = b['isCurrentAssigned'] == true ? 1 : 0;
      if (aCur != bCur) return bCur.compareTo(aCur);
      final aLast = a['lastDate'] as DateTime?;
      final bLast = b['lastDate'] as DateTime?;
      if (aLast != null && bLast != null) return bLast.compareTo(aLast);
      return (b['earned'] as double).compareTo(a['earned'] as double);
    });
    return list;
  }

  /// تفصيل حساب مقدم خدمة محدد موزعاً على كل عميل عمل عنده (كارت مستقل لكل عميل)
  List<Map<String, dynamic>> getCaregiverClientsFinancialBreakdown(String nurseName) {
    final now = DateTime.now();
    final todayNorm = DateTime(now.year, now.month, now.day);

    final Map<String, Map<String, dynamic>> byClient = {};

    Map<String, dynamic> ensureClient(String clientId, String clientName) {
      final cid = clientId.trim();
      final cname = clientName.trim().isEmpty ? 'حركات عامة غير مرتبطة بعميل' : clientName.trim();
      final key = cid.isNotEmpty ? cid : 'name_${cname.toLowerCase()}';
      final clientObj = cid.isNotEmpty
          ? _clients.where((c) => c.id == cid).firstOrNull
          : _clients.where((c) => c.name.trim() == cname).firstOrNull;
      final resolvedId = clientObj?.id ?? cid;
      final resolvedName = clientObj?.name ?? cname;
      final isCurrent = clientObj != null &&
          clientObj.status == 'active' &&
          isNurseNameMatch(clientObj.nurseAssigned, nurseName);

      return byClient.putIfAbsent(resolvedId.isNotEmpty ? resolvedId : key, () => {
            'clientId': resolvedId,
            'clientName': resolvedName,
            'isCurrentClient': isCurrent,
            'daysCount': 0,
            'earned': 0.0,
            'advances': 0.0,
            'payouts': 0.0,
            'firstDate': null as DateTime?,
            'lastDate': null as DateTime?,
          });
    }

    // 1. Currently assigned active clients
    for (final c in _clients) {
      if (c.status == 'active' && c.id != 'cli_quick_visit' && isNurseNameMatch(c.nurseAssigned, nurseName)) {
        ensureClient(c.id, c.name);
      }
    }

    // 2. Elapsed service days for this caregiver
    for (final d in allEffectiveServiceDays) {
      if (!isNurseNameMatch(d.nurseName, nurseName)) continue;
      final dd = DateTime(d.date.year, d.date.month, d.date.day);
      if (dd.isAfter(todayNorm)) continue;
      final rec = ensureClient(d.clientId, d.clientName);
      rec['daysCount'] = (rec['daysCount'] as int) + 1;
      rec['earned'] = (rec['earned'] as double) + d.nursePrice;
      final fd = rec['firstDate'] as DateTime?;
      final ld = rec['lastDate'] as DateTime?;
      if (fd == null || d.date.isBefore(fd)) rec['firstDate'] = d.date;
      if (ld == null || d.date.isAfter(ld)) rec['lastDate'] = d.date;
    }

    // 3. Nurse transactions (advances / payouts)
    for (final t in _nurseTransactions) {
      if (!isNurseNameMatch(t.nurseName, nurseName)) continue;
      final rec = ensureClient(t.clientId ?? '', t.clientName ?? '');
      if (t.type == 'advance') {
        rec['advances'] = (rec['advances'] as double) + t.amount;
      } else {
        rec['payouts'] = (rec['payouts'] as double) + t.amount;
      }
    }

    final list = byClient.values.map((rec) {
      final earned = rec['earned'] as double;
      final adv = rec['advances'] as double;
      final pay = rec['payouts'] as double;
      return {
        ...rec,
        'totalPaid': adv + pay,
        'net': earned - (adv + pay),
      };
    }).toList();

    list.sort((a, b) {
      final aCur = a['isCurrentClient'] == true ? 1 : 0;
      final bCur = b['isCurrentClient'] == true ? 1 : 0;
      if (aCur != bCur) return bCur.compareTo(aCur);
      final aLast = a['lastDate'] as DateTime?;
      final bLast = b['lastDate'] as DateTime?;
      if (aLast != null && bLast != null) return bLast.compareTo(aLast);
      return (b['earned'] as double).compareTo(a['earned'] as double);
    });
    return list;
  }

  /// إجمالي أيام عمل كل ممرض على مستوى جميع الحالات
  Map<String, int> get allNursesDaysCount {
    final map = <String, int>{};
    for (var d in allEffectiveServiceDays) {
      final raw = d.nurseName.trim().isEmpty ? 'ممرض غير محدد' : d.nurseName.trim();
      final name = getCanonicalNurseName(raw);
      map[name] = (map[name] ?? 0) + 1;
    }
    return map;
  }

  /// إجمالي مستحقات كل ممرض المالية على مستوى جميع الحالات
  Map<String, double> get allNursesAccruedDues {
    final map = <String, double>{};
    for (var d in allEffectiveServiceDays) {
      final raw = d.nurseName.trim().isEmpty ? 'ممرض غير محدد' : d.nurseName.trim();
      final name = getCanonicalNurseName(raw);
      map[name] = (map[name] ?? 0) + d.nursePrice;
    }
    return map;
  }

  /// قائمة جميع أيام الخدمة مجمعة حسب الممرض
  Map<String, List<ServiceDayModel>> get allNursesServiceDays {
    final map = <String, List<ServiceDayModel>>{};
    for (var d in allEffectiveServiceDays) {
      final raw = d.nurseName.trim().isEmpty ? 'ممرض غير محدد' : d.nurseName.trim();
      final name = getCanonicalNurseName(raw);
      map.putIfAbsent(name, () => []).add(d);
    }
    return map;
  }

  /// Balance with opening balance included:
  /// (Opening Balance) + (Total Paid) - (Total Accrued Cost)
  /// If Negative (< 0): Company dues from client (مستحق على العميل / مديونية)
  /// If Positive (> 0): Client credit with company (مستحق للعميل / رصيد دائن مسبق)
  /// If Zero (= 0): Settled (خالص)
  double getClientBalance(ClientModel client) {
    final paid = getClientTotalPaid(client.id);
    final cost = getClientAccruedCost(client);
    return client.openingBalance + paid - cost;
  }

  // Aggregate Company Financials
  double get totalAccruedRevenues {
    return _clients.fold(0.0, (sum, c) => sum + getClientAccruedCost(c));
  }

  /// إجمالي مستحقات التمريض لجميع الحالات
  double get totalNurseAccruedCosts {
    return _clients.fold(0.0, (sum, c) => sum + getClientNurseCost(c));
  }

  /// إجمالي أرباح ومكاسب الشركة من فروق الأسعار بين اتفاق العميل واتفاق الممرض
  double get totalCompanyGrossProfit {
    return totalAccruedRevenues - totalNurseAccruedCosts;
  }

  double get totalPaymentsCollected {
    return _payments.fold(0.0, (sum, p) => sum + p.amount);
  }

  double get totalExpenses {
    return _expenses.fold(0.0, (sum, e) => sum + e.amount);
  }

  static bool isNonOperatingExpenseCategory(String category) {
    final cat = category.toLowerCase().trim();
    return cat == 'partner_loan' ||
        cat == 'partner_settlement' ||
        cat == 'nurse_dues' ||
        cat == 'nurse_advance' ||
        cat == 'nurse_salary' ||
        cat == 'advances';
  }

  /// إجمالي المصروفات التشغيلية والإدارية الفعلية (بعد استبعاد أجور وسلف التمريض وسلف وتوزيعات الشركاء لمنع الخصم المزدوج)
  double get totalOperatingExpenses {
    return _expenses
        .where((e) => !isNonOperatingExpenseCategory(e.category))
        .fold(0.0, (sum, e) => sum + e.amount);
  }

  /// صافي الربح التشغيلي الحقيقي = (إيرادات العملاء - مستحقات التمريض) - المصروفات التشغيلية فقط
  double get netAccruedProfit => totalCompanyGrossProfit - totalOperatingExpenses;

  /// Net Cash Flow based on actual collected payments
  double get netCashFlow => totalPaymentsCollected - totalExpenses;

  /// Sum of company debts owed by clients (where balance < 0)
  double get totalClientDebtsOwedToCompany {
    _ensureCacheDayFresh();
    if (_cachedTotalClientDebts != null) return _cachedTotalClientDebts!;
    double total = 0.0;
    for (var c in _clients) {
      final bal = getClientBalance(c);
      if (bal < 0) {
        total += bal.abs();
      }
    }
    _cachedTotalClientDebts = total;
    return total;
  }

  /// Sum of client advance balances (where balance > 0, excluding synthetic Quick Visit bucket)
  double get totalClientAdvancesHeldByCompany {
    _ensureCacheDayFresh();
    if (_cachedTotalClientAdvances != null) return _cachedTotalClientAdvances!;
    double total = 0.0;
    for (var c in _clients) {
      if (c.id == 'cli_quick_visit') continue;
      final bal = getClientBalance(c);
      if (bal > 0) {
        total += bal;
      }
    }
    _cachedTotalClientAdvances = total;
    return total;
  }

  /// الرصيد الافتتاحي / الاحتياطي الإجباري المجمد للشركة (افتراضي 36,000 ج.م — قابل للتعديل من أ/ وهدان و أ/ زيزو)
  static const double mandatoryReserve = 36000.0;
  double get effectiveMandatoryReserve => _financialSettings.mandatoryReserve;

  /// هل يُخصم هذا القرض من احتياطي رأس المال؟
  /// القاعدة المعتمدة: كل سلف الشركاء المعلقة تُعتبر قروضاً طويلة الأجل تُخصم من احتياطي رأس المال
  bool isCapitalReserveLoan(PartnerLoanModel l) {
    if (_financialSettings.allPartnerLoansFromReserve) return true;
    if (l.id == 'loan_sh_6000') return true;
    final note = l.notes.trim();
    return l.repaymentType == 'installments' &&
        (note.contains('رأس المال') || note.contains('الرصيد الافتتاحي'));
  }

  /// إجمالي القروض الطويلة الأجل على الشركاء المخصومة من احتياطي رأس المال
  double get capitalLoanOutstanding {
    return _partnerLoans
        .where((l) => !l.isFullyPaid && isCapitalReserveLoan(l))
        .fold(0.0, (sum, l) => sum + l.remainingAmount);
  }

  /// الجزء النقدي المحجوز حالياً داخل الخزينة من الاحتياطي (الاحتياطي − إجمالي قروض الشركاء المعلقة)
  /// يرتفع تلقائياً كل شهر مع كل قسط مسدد حتى يكتمل الاحتياطي نقداً بالكامل
  double get effectiveCashReserveInTreasury {
    final cap = effectiveMandatoryReserve;
    return (cap - capitalLoanOutstanding).clamp(0.0, cap);
  }

  /// إجمالي مستحقات مقدمي الخدمة غير المنصرفة المعلقة لهم طرف الشركة حتى اليوم (موحد عبر كل الشاشات)
  double get totalUnpaidCaregiverDues {
    _ensureCacheDayFresh();
    if (_cachedTotalUnpaidCaregiverDues != null) return _cachedTotalUnpaidCaregiverDues!;
    double total = 0.0;
    for (final name in allNurseNames) {
      final rem = getNurseElapsedRemainingBalance(name);
      if (rem > 0) {
        total += rem;
      }
    }
    _cachedTotalUnpaidCaregiverDues = total;
    return total;
  }

  /// إجمالي السلف/المنصرف الزائد على مقدمي الخدمة حتى اليوم (مديونيات لهم على أنفسهم لصالح الشركة)
  double get totalCaregiverOverpaidAdvances {
    _ensureCacheDayFresh();
    if (_cachedTotalCaregiverOverpaidAdvances != null) return _cachedTotalCaregiverOverpaidAdvances!;
    double total = 0.0;
    for (final name in allNurseNames) {
      final rem = getNurseElapsedRemainingBalance(name);
      if (rem < 0) {
        total += rem.abs();
      }
    }
    _cachedTotalCaregiverOverpaidAdvances = total;
    return total;
  }

  /// إجمالي كافة سلف وقروض الشركاء القائمة حالياً
  double get totalActivePartnerLoans {
    return _partnerLoans
        .where((l) => !l.isFullyPaid)
        .fold(0.0, (sum, l) => sum + l.remainingAmount);
  }

  /// إجمالي سلف الشركاء على حساب الأرباح (كل السلف والأقساط غير الممولة من أصل رأس المال الافتتاحي)
  double get totalPartnerProfitAdvances {
    return _partnerLoans
        .where((l) => !l.isFullyPaid && !isCapitalReserveLoan(l))
        .fold(0.0, (sum, l) => sum + l.remainingAmount);
  }

  /// إجمالي مستحقات وأمانات التمريض المحتجزة عن الدفعات المقدمة للعملاء (عن خدمات مستقبلية لم تنفذ بعد — يستبعد الزيارة السريعة)
  double get totalNurseAdvanceEscrowHeld {
    double total = 0.0;
    for (var c in _clients) {
      if (c.id == 'cli_quick_visit') continue;
      final bal = getClientBalance(c);
      if (bal > 0) {
        final nurseRatio = c.dailyPrice > 0 ? (c.nurseDailyPrice / c.dailyPrice).clamp(0.0, 1.0) : 0.8;
        total += bal * nurseRatio;
      }
    }
    return total;
  }

  /// إجمالي أرباح ومكاسب الشركة المؤجلة عن الدفعات المقدمة للعملاء (يستبعد الزيارة السريعة)
  double get totalCompanyAdvanceMarginHeld {
    double total = 0.0;
    for (var c in _clients) {
      if (c.id == 'cli_quick_visit') continue;
      final bal = getClientBalance(c);
      if (bal > 0) {
        final compRatio = c.dailyPrice > 0 ? ((c.dailyPrice - c.nurseDailyPrice) / c.dailyPrice).clamp(0.0, 1.0) : 0.2;
        total += bal * compRatio;
      }
    }
    return total;
  }

  /// تفصيل معادلة «الربح القابل للتوزيع» (مطابق تماماً لشيت الإكسيل توزيع الأرباح B42:B49):
  /// 1. إجمالي الأصول قبل أي خصم = رصيد الخزائن + سلف الشركاء من آخر توزيع + متأخرات العملاء + سلف التمريض الزائدة
  /// 2. − مستحقات التمريض المتبقية حتى اليوم (بعد خصم سلفهم)
  /// 3. − أجر التمريض المستقبلي عن الأيام المدفوعة مقدماً من العملاء
  /// 4. = صافي الفلوس المتاحة قبل الاحتياطي
  /// 5. − الاحتياطي النقدي المحجوز (36,000 − باقي قرض رأس المال)
  /// 6. = صافي الربح القابل للتوزيع (B49)
  Map<String, double> get distributableProfitBreakdown {
    final treasury = totalTreasuryBalance;
    final partnerAdvances = totalPartnerProfitAdvances;
    final clientDebts = totalClientDebtsOwedToCompany;
    final nurseOverpaid = totalCaregiverOverpaidAdvances;
    final grossBeforeDeductions = treasury + partnerAdvances + clientDebts + nurseOverpaid;

    final unpaidCaregivers = totalUnpaidCaregiverDues;
    final nurseAdvanceEscrow = totalNurseAdvanceEscrowHeld;
    final totalNurseLiability = unpaidCaregivers + nurseAdvanceEscrow;
    final clientAdvancesTotal = totalClientAdvancesHeldByCompany;
    final companyAdvanceMargin = totalCompanyAdvanceMarginHeld;

    final netAvailableBeforeReserve = grossBeforeDeductions - totalNurseLiability;
    final cashReserve = effectiveCashReserveInTreasury;
    final distributableProfit = netAvailableBeforeReserve - cashReserve;
    final conservativeEarnedOnly = distributableProfit - companyAdvanceMargin;

    return {
      'treasury': treasury,
      'partnerAdvances': partnerAdvances,
      'clientDebts': clientDebts,
      'nurseOverpaid': nurseOverpaid,
      'grossBeforeDeductions': grossBeforeDeductions,
      'unpaidCaregivers': unpaidCaregivers,
      'nurseAdvanceEscrow': nurseAdvanceEscrow,
      'totalNurseLiability': totalNurseLiability,
      'clientAdvancesTotal': clientAdvancesTotal,
      'companyAdvanceMargin': companyAdvanceMargin,
      'netAvailableBeforeReserve': netAvailableBeforeReserve,
      'cashReserve': cashReserve,
      'distributableProfit': distributableProfit,
      'conservativeEarnedOnly': conservativeEarnedOnly,
    };
  }

  /// صافي الربح القابل للتوزيع وفق معادلة شيت الإكسيل المعتمدة (توزيع الأرباح B49)
  double get totalDistributableTreasuryCash {
    return distributableProfitBreakdown['distributableProfit'] ?? 0.0;
  }

  /// إجمالي أرباح الشركة التراكمية المتحققة حتى اليوم (النقدي بالخزينة + حقوق الشركة عند العملاء والشركاء والتمريض)
  double get totalCumulativeEquityProfit {
    return (totalTreasuryBalance +
            totalClientDebtsOwedToCompany +
            totalCaregiverOverpaidAdvances +
            totalActivePartnerLoans) -
        (mandatoryReserve +
            totalClientAdvancesHeldByCompany +
            totalUnpaidCaregiverDues);
  }

  /// قائمة الورديات الفعلية المنفذة اليوم (وفق جدول الأيام والتوزيع اليدوي بدون ازدواجية)
  List<ServiceDayModel> get todayEffectiveShifts {
    _ensureCacheDayFresh();
    if (_cachedTodayEffectiveShifts != null) return _cachedTodayEffectiveShifts!;
    final todayKey = _dateKey(DateTime.now());
    _cachedTodayEffectiveShifts = allEffectiveServiceDays.where((d) => _dateKey(d.date) == todayKey).toList();
    return _cachedTodayEffectiveShifts!;
  }

  /// إجمالي ربح الشركة اليوم من فروق أسعار الورديات الفعلية المنفذة اليوم
  double get todayGrossProfit {
    return todayEffectiveShifts.fold(0.0, (sum, d) => sum + d.companyDayProfit);
  }

  /// توقعات الربح الشهري (30 يوماً) بناءً على الحالات النشطة حالياً وجدول أيام كل حالة، مع حساب أنصبة الشركاء المتوقعة
  Map<String, dynamic> getMonthlyProfitForecast() {
    final List<Map<String, dynamic>> breakdown = [];
    double projectedMonthlyRevenue = 0.0;
    double projectedMonthlyNurseCost = 0.0;
    double projectedMonthlyProfit = 0.0;

    for (final c in activeClients) {
      final double monthlyDays = (c.serviceScheduleType == 'custom_days' && c.daysPerWeek > 0 && c.daysPerWeek < 7)
          ? (c.daysPerWeek * (30.0 / 7.0))
          : 30.0;
      final bool isPriced = c.dailyPrice > 0;
      final double dailyMargin = isPriced ? (c.dailyPrice - c.nurseDailyPrice) : 0.0;
      final double clientMonthlyRev = isPriced ? (c.dailyPrice * monthlyDays) : 0.0;
      final double clientMonthlyNurse = isPriced ? (c.nurseDailyPrice * monthlyDays) : 0.0;
      final double clientMonthlyProfit = dailyMargin * monthlyDays;

      projectedMonthlyRevenue += clientMonthlyRev;
      projectedMonthlyNurseCost += clientMonthlyNurse;
      projectedMonthlyProfit += clientMonthlyProfit;

      breakdown.add({
        'client': c,
        'monthlyDays': monthlyDays,
        'dailyMargin': dailyMargin,
        'monthlyRevenue': clientMonthlyRev,
        'monthlyNurseCost': clientMonthlyNurse,
        'monthlyProfit': clientMonthlyProfit,
        'isPriced': isPriced,
      });
    }

    breakdown.sort((a, b) => ((b['monthlyProfit'] as double)).compareTo((a['monthlyProfit'] as double)));

    final double distributableBase = projectedMonthlyProfit > 0 ? projectedMonthlyProfit : 0.0;
    final double wahdanBase = distributableBase * (_financialSettings.wahdanSharePct / 100.0);
    final double shimaaBase = distributableBase * (_financialSettings.shimaaSharePct / 100.0);
    final double zezoBase = distributableBase * (_financialSettings.zezoSharePct / 100.0);

    double shimaaSubsidy = 0.0;
    double wahdanAdminDeduction = 0.0;
    double zezoAdminDeduction = 0.0;
    double wahdanFinal = wahdanBase;
    double shimaaFinal = shimaaBase;
    double zezoFinal = zezoBase;

    if (_financialSettings.shimaaMinGuaranteeEnabled &&
        _financialSettings.shimaaMinGuaranteeAmount > 0 &&
        distributableBase > 0 &&
        shimaaBase < _financialSettings.shimaaMinGuaranteeAmount) {
      shimaaSubsidy = _financialSettings.shimaaMinGuaranteeAmount - shimaaBase;
      shimaaFinal = _financialSettings.shimaaMinGuaranteeAmount;
      wahdanAdminDeduction = shimaaSubsidy * 0.80;
      zezoAdminDeduction = shimaaSubsidy * 0.20;
      wahdanFinal = (wahdanBase - wahdanAdminDeduction).clamp(0.0, double.infinity);
      zezoFinal = (zezoBase - zezoAdminDeduction).clamp(0.0, double.infinity);
    }

    final double wahdanLoan = getPartnerMonthlyLoanDeduction('wahdan').clamp(0.0, wahdanFinal);
    final double shimaaLoan = getPartnerMonthlyLoanDeduction('shimaa').clamp(0.0, shimaaFinal);
    final double zezoLoan = getPartnerMonthlyLoanDeduction('zezo').clamp(0.0, zezoFinal);

    final double wahdanNet = (wahdanFinal - wahdanLoan).clamp(0.0, double.infinity);
    final double shimaaNet = (shimaaFinal - shimaaLoan).clamp(0.0, double.infinity);
    final double zezoNet = (zezoFinal - zezoLoan).clamp(0.0, double.infinity);

    return {
      'activeCount': activeClients.length,
      'projectedMonthlyRevenue': projectedMonthlyRevenue,
      'projectedMonthlyNurseCost': projectedMonthlyNurseCost,
      'projectedMonthlyProfit': projectedMonthlyProfit,
      'breakdown': breakdown,
      'wahdanBase': wahdanBase,
      'wahdanAdminDeduction': wahdanAdminDeduction,
      'wahdanFinal': wahdanFinal,
      'wahdanLoan': wahdanLoan,
      'wahdanNet': wahdanNet,
      'shimaaBase': shimaaBase,
      'shimaaSubsidy': shimaaSubsidy,
      'shimaaFinal': shimaaFinal,
      'shimaaLoan': shimaaLoan,
      'shimaaNet': shimaaNet,
      'zezoBase': zezoBase,
      'zezoAdminDeduction': zezoAdminDeduction,
      'zezoFinal': zezoFinal,
      'zezoLoan': zezoLoan,
      'zezoNet': zezoNet,
    };
  }

  // --- Periodic Net Profit Calculations (Daily, Weekly, Monthly Cycle 23) ---

  /// حساب ملخص مالي دقيق لأي فترة زمنية محددة
  PeriodFinancialSummary getFinancialSummaryForRange({
    required DateTime startDate,
    required DateTime endDate,
    required String periodType,
    required String periodTitle,
    int? daysRemaining,
  }) {
    final sDate = DateTime(startDate.year, startDate.month, startDate.day, 0, 0, 0);
    final eDate = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999);

    double revenues = 0.0;
    double nurseCosts = 0.0;
    int shiftsCount = 0;
    final Set<String> activeClientIds = {};

    final sDay = DateTime(sDate.year, sDate.month, sDate.day);
    final eDay = DateTime(eDate.year, eDate.month, eDate.day);

    // حساب الإيرادات وتكلفة التمريض من المصدر الموحد بدون أي ازدواجية أو احتساب لأيام الإجازة
    for (final day in allEffectiveServiceDays) {
      final dLocal = day.date.toLocal();
      final dDay = DateTime(dLocal.year, dLocal.month, dLocal.day);
      if (!dDay.isBefore(sDay) && !dDay.isAfter(eDay)) {
        revenues += day.clientPrice;
        nurseCosts += day.nursePrice;
        shiftsCount++;
        activeClientIds.add(day.clientId);
      }
    }

    final grossProfit = revenues - nurseCosts;

    // 3. حساب المصروفات التشغيلية الحقيقية خلال الفترة (باستخدام القاعدة الموحدة لمنع الخصم المزدوج)
    double expenses = 0.0;
    for (final exp in _expenses) {
      if (isNonOperatingExpenseCategory(exp.category)) {
        continue;
      }

      final expLocal = exp.expenseDate.toLocal();
      final expDay = DateTime(expLocal.year, expLocal.month, expLocal.day);
      if (!expDay.isBefore(sDay) && !expDay.isAfter(eDay)) {
        expenses += exp.amount;
      }
    }

    final netProfit = grossProfit - expenses;

    // 4. حساب أنصبة الشركاء للدورة
    double wahdanShare = 0.0;
    double shimaaShare = 0.0;
    double zezoShare = 0.0;

    if (netProfit > 0) {
      final wahdanBase = netProfit * (_financialSettings.wahdanSharePct / 100.0);
      final shimaaBase = netProfit * (_financialSettings.shimaaSharePct / 100.0);
      final zezoBase = netProfit * (_financialSettings.zezoSharePct / 100.0);

      if (_financialSettings.shimaaMinGuaranteeEnabled &&
          _financialSettings.shimaaMinGuaranteeAmount > 0 &&
          shimaaBase < _financialSettings.shimaaMinGuaranteeAmount) {
        final subsidy = _financialSettings.shimaaMinGuaranteeAmount - shimaaBase;
        shimaaShare = _financialSettings.shimaaMinGuaranteeAmount;
        final wahdanDed = subsidy * 0.80;
        final zezoDed = subsidy * 0.20;
        wahdanShare = (wahdanBase - wahdanDed).clamp(0.0, double.infinity);
        zezoShare = (zezoBase - zezoDed).clamp(0.0, double.infinity);
      } else {
        wahdanShare = wahdanBase;
        shimaaShare = shimaaBase;
        zezoShare = zezoBase;
      }
    }

    return PeriodFinancialSummary(
      periodType: periodType,
      periodTitle: periodTitle,
      startDate: sDate,
      endDate: eDate,
      revenues: revenues,
      nurseCosts: nurseCosts,
      grossProfit: grossProfit,
      expenses: expenses,
      netProfit: netProfit,
      shiftsCount: shiftsCount,
      activeClientsCount: activeClientIds.length,
      daysRemainingUntil23: daysRemaining,
      wahdanShare: wahdanShare,
      shimaaShare: shimaaShare,
      zezoShare: zezoShare,
    );
  }

  PeriodFinancialSummary? _cachedTodayDailySummary;
  DateTime? _cachedTodayDate;
  PeriodFinancialSummary? _cachedCurrentMonthlySummary;
  int? _cachedMonthlyOffset;

  void invalidateFinancialSummaries() {
    _invalidateDerivedCaches();
    _cachedTodayDailySummary = null;
    _cachedTodayDate = null;
    _cachedCurrentMonthlySummary = null;
    _cachedMonthlyOffset = null;
  }

  @override
  void notifyListeners() {
    invalidateFinancialSummaries();
    super.notifyListeners();
  }

  /// صافي الربح اليومي (ليوم محدد أو اليوم الحالي مع دعم التخزين المؤقت الفائق)
  PeriodFinancialSummary getDailyNetProfitSummary([DateTime? targetDate]) {
    final date = targetDate ?? DateTime.now();
    final now = DateTime.now();
    final isToday = date.year == now.year && date.month == now.month && date.day == now.day;

    if (isToday && _cachedTodayDailySummary != null && _cachedTodayDate != null &&
        _cachedTodayDate!.year == now.year && _cachedTodayDate!.month == now.month && _cachedTodayDate!.day == now.day) {
      return _cachedTodayDailySummary!;
    }

    final sDate = DateTime(date.year, date.month, date.day);
    final eDate = DateTime(date.year, date.month, date.day);
    final title = isToday
        ? 'اليوم (${ArabicDateFmt.date.format(date)})'
        : 'يوم ${ArabicDateFmt.date.format(date)}';

    final res = getFinancialSummaryForRange(
      startDate: sDate,
      endDate: eDate,
      periodType: 'daily',
      periodTitle: title,
    );

    if (isToday) {
      _cachedTodayDailySummary = res;
      _cachedTodayDate = DateTime(now.year, now.month, now.day);
    }
    return res;
  }

  /// صافي الربح الأسبوعي (آخر 7 أيام حتى تاريخ محدد أو اليوم)
  PeriodFinancialSummary getWeeklyNetProfitSummary([DateTime? referenceDate]) {
    final ref = referenceDate ?? DateTime.now();
    final eDate = DateTime(ref.year, ref.month, ref.day);
    final sDate = eDate.subtract(const Duration(days: 6));
    final title = 'آخر 7 أيام (${ArabicDateFmt.shortDate.format(sDate)} - ${ArabicDateFmt.shortDate.format(eDate)})';

    return getFinancialSummaryForRange(
      startDate: sDate,
      endDate: eDate,
      periodType: 'weekly',
      periodTitle: title,
    );
  }

  /// صافي الربح الشهري وفق دورة يوم 23 من كل شهر مع دعم التخزين المؤقت الفائق
  /// الدورة تمتد من يوم 24 من الشهر السابق حتى يوم 23 من الشهر الحالي
  /// يمكن تمرير offsetCycles للتنقل للدورات السابقة (-1، -2) أو القادمة (+1)
  PeriodFinancialSummary getMonthlyNetProfitSummary({DateTime? referenceDate, int offsetCycles = 0}) {
    if (referenceDate == null && offsetCycles == 0 && _cachedCurrentMonthlySummary != null && _cachedMonthlyOffset == 0) {
      return _cachedCurrentMonthlySummary!;
    }

    final ref = referenceDate ?? DateTime.now();

    // تحديد شهر وسنة نهاية الدورة
    int targetMonth = ref.month;
    int targetYear = ref.year;

    // إذا تجاوز اليوم تاريخ 23، فإننا نكون قد بدأنا في الدورة التالية التي تنتهي يوم 23 من الشهر القادم
    if (ref.day > 23) {
      if (targetMonth == 12) {
        targetMonth = 1;
        targetYear++;
      } else {
        targetMonth++;
      }
    }

    // تطبيق إزاحة الدورات (offsetCycles)
    if (offsetCycles != 0) {
      int totalMonths = (targetYear * 12 + (targetMonth - 1)) + offsetCycles;
      targetYear = totalMonths ~/ 12;
      targetMonth = (totalMonths % 12) + 1;
    }

    // تاريخ نهاية الدورة هو يوم 23 من الشهر المستهدف
    final cycleEnd = DateTime(targetYear, targetMonth, 23);

    // تاريخ بداية الدورة هو يوم 24 من الشهر السابق
    final prevMonth = targetMonth == 1 ? 12 : targetMonth - 1;
    final prevYear = targetMonth == 1 ? targetYear - 1 : targetYear;
    final cycleStart = DateTime(prevYear, prevMonth, 24);

    // حساب الأيام المتبقية حتى يوم 23
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int daysRemaining = 0;
    if (cycleEnd.isAfter(today) || cycleEnd.isAtSameMomentAs(today)) {
      daysRemaining = cycleEnd.difference(today).inDays;
    }

    final cycleTitle = 'دورة 23 ${_getMonthName(targetMonth)} $targetYear (${ArabicDateFmt.shortDate.format(cycleStart)} - ${ArabicDateFmt.shortDate.format(cycleEnd)})';

    final res = getFinancialSummaryForRange(
      startDate: cycleStart,
      endDate: cycleEnd,
      periodType: 'monthly_23',
      periodTitle: cycleTitle,
      daysRemaining: daysRemaining,
    );

    if (referenceDate == null && offsetCycles == 0) {
      _cachedCurrentMonthlySummary = res;
      _cachedMonthlyOffset = 0;
    }

    return res;
  }

  // Initialization
  void _initData() {
    _users = storageService.loadUsers();
    _deletedIds = storageService.loadDeletedIds();
    _openingBalances = storageService.loadOpeningBalances();
    _establishmentDebt = storageService.loadEstablishmentDebt();
    _financialSettings = storageService.loadFinancialSettings();
    _duesRequests = storageService.loadDuesRequests();
    _dispatchInvitations = storageService.loadDispatchInvitations();
    _lastSeenGuideVersion = storageService.loadLastSeenGuideVersion();
    _hasPendingOfflineSync = storageService.loadPendingOfflineSync();
    _companyName = storageService.loadCompanyName();
    _companySubtitle = storageService.loadCompanySubtitle();
    _companyLogoUrl = storageService.loadCompanyLogoUrl();
    _fontScale = storageService.loadFontScale();
    final deletedSet = _deletedIds.toSet();

    _clients = storageService.loadClients().where((c) => !deletedSet.contains(c.id)).toList();
    _payments = storageService.loadPayments().where((p) => !deletedSet.contains(p.id) && !deletedSet.contains(p.clientId)).toList();
    _expenses = storageService.loadExpenses().where((e) => !deletedSet.contains(e.id)).toList();
    _serviceDays = storageService.loadServiceDays().where((d) => !deletedSet.contains(d.id) && !deletedSet.contains(d.clientId)).toList();
    _nurseTransactions = storageService.loadNurseTransactions().where((t) => !deletedSet.contains(t.id)).toList();
    _partnerLoans = storageService.loadPartnerLoans().where((l) => !deletedSet.contains(l.id)).toList();
    _partnerSettlements = storageService.loadPartnerSettlements().where((s) => !deletedSet.contains(s.id)).toList();
    _caregivers = storageService.loadCaregivers().where((c) => !deletedSet.contains(c.id)).toList();
    _chatMessages = storageService.loadChatMessages();
    for (final m in _chatMessages) {
      _knownChatMessageIds.add(m.id);
    }
    _caseOffers = storageService.loadCaseOffers();
    for (final o in _caseOffers) {
      _knownCaseOfferIds.add(o.id);
    }
    _notifications = storageService.loadNotifications();
    for (final n in _notifications) {
      _knownNotificationIds.add(n.id);
    }
    _managementInstructions = storageService.loadManagementInstructions();
    for (final i in _managementInstructions) {
      _knownInstructionIds.add(i.id);
    }
    _leakageAlerts = storageService
        .loadLeakageAlerts()
        .where((a) => !deletedSet.contains(a.id))
        .toList();
    for (final a in _leakageAlerts) {
      _knownLeakageAlertIds.add(a.id);
    }

    // تنظيف أي إحداثيات موقع غير صالحة أو صفرية قديمة لجميع الكوادر التمريضية (حفظ فقط عند وجود تعديل فعلي)
    bool caregiversChangedOnInit = false;
    for (var i = 0; i < _caregivers.length; i++) {
      final c = _caregivers[i];
      final bool hasInvalidLat = c.lastLatitude != null && (c.lastLatitude == 0.0 || c.lastLatitude!.abs() < 0.001);
      final bool hasInvalidLoginLat = c.lastLoginLatitude != null && (c.lastLoginLatitude == 0.0 || c.lastLoginLatitude!.abs() < 0.001);
      if (hasInvalidLat || hasInvalidLoginLat) {
        _caregivers[i] = c.clearLocation();
        caregiversChangedOnInit = true;
      } else if (c.lastLatitude != null && c.lastLocationSource == null) {
        final hasRealShiftGps = _serviceDays.any((d) =>
            isNurseNameMatch(d.nurseName, c.name) &&
            d.checkInLatitude != null &&
            d.checkInLatitude != 0.0 &&
            d.checkInLatitude == c.lastLatitude);
        if (!hasRealShiftGps) {
          _caregivers[i] = c.clearLocation();
          caregiversChangedOnInit = true;
        }
      }
    }

    // مزامنة إحداثيات الـ GPS لمقدمي الخدمة من آخر وردية تم تسجيلها جغرافياً من هاتف الممرض
    _syncCaregiverLocationsFromServiceDays();
    if (caregiversChangedOnInit) {
      storageService.saveCaregivers(_caregivers);
    }

    // Ensure administrative default users have 123 as password if not set (save only if changed)
    bool usersChangedOnInit = false;
    for (var u in _users) {
      if (u.roleType != 'nurse' && (u.password.isEmpty || u.password == '123456')) {
        u.password = '123';
        usersChangedOnInit = true;
      }
    }
    if (usersChangedOnInit) {
      storageService.saveUsers(_users);
    }

    // Restore persisted cloud timestamp when local data is already cached so repeat opens
    // skip downloading ~120 KB if nothing changed on Firebase (30-byte check only!).
    // On schema upgrades (v58: gender, normalized specialties, ghost-record purge), force one clean cloud pull!
    const String currentCaregiversSchemaVer = 'v58';
    final bool needsSchemaRefresh =
        storageService.prefs.getString('elite_caregivers_schema_ver') != currentCaregiversSchemaVer;
    cloudSyncService.onRemoteTimestampUpdated = (ts) {
      storageService.saveLastRemoteTimestamp(ts);
      if (needsSchemaRefresh) {
        storageService.prefs.setString('elite_caregivers_schema_ver', currentCaregiversSchemaVer);
      }
    };
    if (!needsSchemaRefresh && (_clients.isNotEmpty || _caregivers.isNotEmpty)) {
      cloudSyncService.setInitialRemoteTimestamp(storageService.loadLastRemoteTimestamp());
    }

    // Ensure every caregiver has a unique non-empty code on startup
    _ensureUniqueCaregiverCodesInternal();

    final savedUserId = storageService.getCurrentUserId();
    if (savedUserId != null) {
      final matches = _users.where((u) => u.id == savedUserId);
      if (matches.isNotEmpty) {
        _currentUser = matches.first;
      } else {
        _currentUser = null;
      }
    } else {
      _currentUser = null;
    }

    // Enforce active nurse session security on startup (blocks / password changes)
    if (_currentUser != null && _currentUser!.roleType == 'nurse') {
      _enforceActiveNurseSessionSync();
    }

    // Defer cloud sync & alert checks until right after the first frame paints for instant startup
    WidgetsBinding.instance.addPostFrameCallback((_) {
      cloudSyncService.startAutoSync(() async {
        await syncWithCloud(silent: true);
      });

      if (_currentUser != null && (isAdmin || isManager || isFollowup || isAccountant)) {
        checkThursdayWeeklySettlementAlert();
      }
    });

    notifyListeners();
  }

  Future<void> updateCompanyInfo({
    required String name,
    required String subtitle,
    String? logoUrl,
  }) async {
    _companyName = name.trim().isEmpty ? 'إيليت هوم كير' : name.trim();
    _companySubtitle = subtitle.trim().isEmpty ? 'تمريض منزلي ورعاية صحية متكاملة' : subtitle.trim();
    _companyLogoUrl = (logoUrl != null && logoUrl.trim().isNotEmpty) ? logoUrl.trim() : null;
    await storageService.saveCompanyInfo(_companyName, _companySubtitle, _companyLogoUrl);
    notifyListeners();
  }

  // ==========================================
  // رادار كشف اشتباه تسريب الحالات (Leakage Radar)
  // ==========================================

  /// رادار فحص اشتباه تسريب الحالات المنهية (Geofence Collision Radar)
  Future<List<LeakageAlertModel>> runLeakageRadarScan() async {
    final now = DateTime.now();
    // يستثني الحالات التي تم إيقاف المراقبة عنها يدوياً بواسطة الإدارة
    final terminatedClients = _clients.where((c) {
      return (c.status == 'stopped_by_accountant' ||
              c.status == 'completed' ||
              (c.endDate != null && c.endDate!.isBefore(now))) &&
          !c.isLeakageMonitoringDisabled;
    }).toList();

    final List<LeakageAlertModel> newAlerts = [];

    for (final caregiver in _caregivers) {
      if (caregiver.lastLatitude == null || caregiver.lastLongitude == null) continue;

      ClientModel? closestClient;
      double? minDistance;
      double? closestClientLat;
      double? closestClientLon;

      for (final client in terminatedClients) {
        double? clientLat;
        double? clientLon;

        final clientShifts = _serviceDays.where((d) => d.clientId == client.id && d.checkInLatitude != null).toList();
        if (clientShifts.isNotEmpty) {
          clientLat = clientShifts.last.checkInLatitude;
          clientLon = clientShifts.last.checkInLongitude;
        }

        if (clientLat == null || clientLon == null) continue;

        final distance = LeakageAlertModel.calculateDistanceMeters(
          clientLat,
          clientLon,
          caregiver.lastLatitude!,
          caregiver.lastLongitude!,
        );

        if (distance <= 1000) {
          if (minDistance == null || distance < minDistance) {
            minDistance = distance;
            closestClient = client;
            closestClientLat = clientLat;
            closestClientLon = clientLon;
          }
        }
      }

      // إذا وُجدت حالة قريبة: يتم ربط الممرض بالحالة الأقرب جغرافياً فقط ومنع التعارض
      if (closestClient != null && minDistance != null) {
        // أرشفة وإغلاق أي إنذار نشط سابق لنفس الممرض عند حالات أخرى لمنع وجوده في مكانين معاً
        for (int i = 0; i < _leakageAlerts.length; i++) {
          if (_leakageAlerts[i].nurseId == caregiver.id &&
              _leakageAlerts[i].clientId != closestClient.id &&
              !_leakageAlerts[i].isDismissed) {
            _leakageAlerts[i] = _leakageAlerts[i].copyWith(
              isDismissed: true,
              notes: 'تحديث تلقائي: تحرك الممرض ورُصد في موقع أقرب لحالة ${closestClient.name}',
            );
          }
        }

        final alertId = 'leak_${closestClient.id}_${caregiver.id}_${now.day}_${now.month}';
        final existing = _leakageAlerts.where((a) => a.id == alertId);
        final suspicion = minDistance <= 300 ? 'critical' : (minDistance <= 600 ? 'high' : 'medium');

        if (existing.isEmpty) {
          final alert = LeakageAlertModel(
            id: alertId,
            clientId: closestClient.id,
            clientName: closestClient.name,
            clientAddress: closestClient.address,
            clientTerminatedAt: closestClient.endDate ?? closestClient.updatedAt,
            nurseId: caregiver.id,
            nurseName: caregiver.name,
            nursePhone: caregiver.phone,
            clientLatitude: closestClientLat!,
            clientLongitude: closestClientLon!,
            nurseLatitude: caregiver.lastLatitude!,
            nurseLongitude: caregiver.lastLongitude!,
            distanceMeters: minDistance,
            detectedAt: now,
            suspicionLevel: suspicion,
          );
          _leakageAlerts.insert(0, alert);
          _knownLeakageAlertIds.add(alertId);
          newAlerts.add(alert);
        }
      }
    }

    if (newAlerts.isNotEmpty) {
      await storageService.saveLeakageAlerts(_leakageAlerts);
      SoundService.showOsNotification(
        title: '🚨 إنذار تسريب محتمل - إيليت جراند',
        body: 'رصد ${newAlerts.first.nurseName} بالقرب من الحالة ${newAlerts.first.clientName} (${newAlerts.first.distanceMeters.toStringAsFixed(0)} م)',
        tag: 'eg-leakage-${newAlerts.first.id}',
        soundType: 'admin_message',
      );
      SoundService.setAppBadge(_unreadNotificationCount + activeLeakageAlertsCount);
      notifyListeners();
    }

    return newAlerts;
  }

  /// أداة محاكاة واختبار الرادار (Simulation & Testing Tool)
  Future<LeakageAlertModel> simulateLeakagePing({
    required ClientModel client,
    required CaregiverModel caregiver,
    required double simulatedDistanceMeters,
  }) async {
    final now = DateTime.now();

    // أرشفة أي إنذار نشط سابق لنفس الممرض عند حالات أخرى منعاً لوجوده في مكانين أثناء الاختبار
    for (int i = 0; i < _leakageAlerts.length; i++) {
      if (_leakageAlerts[i].nurseId == caregiver.id &&
          _leakageAlerts[i].clientId != client.id &&
          !_leakageAlerts[i].isDismissed) {
        _leakageAlerts[i] = _leakageAlerts[i].copyWith(
          isDismissed: true,
          notes: 'محاكاة جديدة: تم تحديث موقع الممرض إلى حالة ${client.name}',
        );
      }
    }

    double clientLat = 30.0500;
    double clientLon = 31.3300;

    final clientShifts = _serviceDays.where((d) => d.clientId == client.id && d.checkInLatitude != null).toList();
    if (clientShifts.isNotEmpty) {
      clientLat = clientShifts.last.checkInLatitude!;
      clientLon = clientShifts.last.checkInLongitude!;
    }

    // 1 degree latitude ≈ 111,000 meters
    final latOffset = (simulatedDistanceMeters / 111000.0);
    final nurseLat = clientLat + latOffset;
    final nurseLon = clientLon;

    final suspicion = simulatedDistanceMeters <= 300 ? 'critical' : (simulatedDistanceMeters <= 600 ? 'high' : 'medium');
    final alertId = 'sim_${DateTime.now().millisecondsSinceEpoch}';

    final alert = LeakageAlertModel(
      id: alertId,
      clientId: client.id,
      clientName: client.name,
      clientAddress: client.address,
      clientTerminatedAt: client.endDate ?? DateTime.now().subtract(const Duration(days: 3)),
      nurseId: caregiver.id,
      nurseName: caregiver.name,
      nursePhone: caregiver.phone,
      clientLatitude: clientLat,
      clientLongitude: clientLon,
      nurseLatitude: nurseLat,
      nurseLongitude: nurseLon,
      distanceMeters: simulatedDistanceMeters,
      detectedAt: now,
      suspicionLevel: suspicion,
      notes: 'تم رصده عبر محاكاة اختبار الرادار التجريبي 🧪',
    );

    _leakageAlerts.insert(0, alert);
    _knownLeakageAlertIds.add(alertId);
    await storageService.saveLeakageAlerts(_leakageAlerts);

    final cIdx = _caregivers.indexWhere((c) => c.id == caregiver.id);
    if (cIdx != -1) {
      _caregivers[cIdx] = _caregivers[cIdx].copyWith(
        lastLatitude: nurseLat,
        lastLongitude: nurseLon,
        lastLocationAccuracy: 10.0,
        lastLocationUpdate: now,
        lastLocationSource: 'simulation_test',
      );
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    }

    SoundService.playNotificationSound('leakage_alarm');
    SoundService.showOsNotification(
      title: '🚨 إنذار تسريب حالة (محاكاة رادار) - إيليت جراند',
      body: 'رصد ${caregiver.name} بالقرب من الحالة ${client.name} على مسافة ${simulatedDistanceMeters.toStringAsFixed(0)} متر!',
      tag: 'eg-leakage-$alertId',
      soundType: 'leakage_alarm',
    );
    SoundService.setAppBadge(_unreadNotificationCount + activeLeakageAlertsCount);
    await _logAction(
      title: '🚨 إنذار رادار تسريب (اختبار محاكاة)',
      description: 'رصد ${caregiver.name} على مسافة ${simulatedDistanceMeters.toStringAsFixed(0)} متر من حالة ${client.name}',
      actionType: 'leakage_alert',
      metadata: {'clientId': client.id, 'nurseName': caregiver.name, 'alertId': alertId},
    );
    await _persistAndSync();
    notifyListeners();
    return alert;
  }

  Future<void> dismissLeakageAlert(String alertId, {String? notes}) async {
    final idx = _leakageAlerts.indexWhere((a) => a.id == alertId);
    if (idx != -1) {
      _leakageAlerts[idx] = _leakageAlerts[idx].copyWith(
        isDismissed: true,
        notes: notes ?? 'تمت المراجعة والتحقق من الإدارة',
      );
      await storageService.saveLeakageAlerts(_leakageAlerts);
      SoundService.setAppBadge(_unreadNotificationCount + activeLeakageAlertsCount);
      await _persistAndSync();
      notifyListeners();
    }
  }

  /// إيقاف أو تفعيل مراقبة وإنذار الرادار لحالة معينة
  Future<void> toggleClientLeakageMonitoring(String clientId, bool disabled) async {
    final idx = _clients.indexWhere((c) => c.id == clientId);
    if (idx != -1) {
      _clients[idx] = _clients[idx].copyWith(isLeakageMonitoringDisabled: disabled);
      // إذا تم إيقاف المراقبة، نقوم بإغلاق وحل أي إنذار نشط حالياً لهذه الحالة
      if (disabled) {
        for (int i = 0; i < _leakageAlerts.length; i++) {
          if (_leakageAlerts[i].clientId == clientId && !_leakageAlerts[i].isDismissed) {
            _leakageAlerts[i] = _leakageAlerts[i].copyWith(
              isDismissed: true,
              notes: 'تم إيقاف المراقبة عن الحالة يدوياً بواسطة الإدارة',
            );
          }
        }
        await storageService.saveLeakageAlerts(_leakageAlerts);
      }
      await _persistAndSync();
      notifyListeners();
    }
  }

  /// إيقاف إنذار الحالة نهائياً بضغطة زر واحدة من كارت الإنذار
  Future<void> dismissLeakageAlertAndDisableMonitoring(String alertId, String clientId) async {
    await dismissLeakageAlert(alertId, notes: 'تم إيقاف إنذار هذه الحالة نهائياً بواسطة الإدارة');
    await toggleClientLeakageMonitoring(clientId, true);
  }

  Future<void> clearAllLeakageAlerts() async {
    for (int i = 0; i < _leakageAlerts.length; i++) {
      final aid = _leakageAlerts[i].id;
      if (!_deletedIds.contains(aid)) _deletedIds.add(aid);
      _leakageAlerts[i] = _leakageAlerts[i].copyWith(
        isDismissed: true,
        notes: 'تم مسح وإغلاق جميع الإنذارات بواسطة الإدارة',
      );
    }
    _leakageAlerts.clear();
    await storageService.saveDeletedIds(_deletedIds);
    await storageService.saveLeakageAlerts(_leakageAlerts);
    SoundService.setAppBadge(_unreadNotificationCount);
    await _persistAndSync();
    notifyListeners();
  }

  String? loginError;

  Future<UserModel?> _resolveLoginUser({
    required String cleanUser,
    required String cleanAlphaNum,
    required int? inputNum,
  }) async {
    UserModel? foundUser;

    // 1. Direct username check (case-insensitive & alpha-num normalized)
    for (var u in _users) {
      final uName = _toWesternDigits(u.username).toLowerCase();
      final uNorm = uName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      if (uName == cleanUser || (cleanAlphaNum.isNotEmpty && uNorm == cleanAlphaNum)) {
        foundUser = u;
        break;
      }
    }

    // 2. Administrative usernames & Arabic aliases
    if (foundUser == null) {
      for (var u in _users) {
        final uName = u.username.toLowerCase();
        final dName = u.displayName.toLowerCase();

        if ((cleanUser == 'وهدان' || cleanUser.contains('وهدان')) && uName == 'wahdan') {
          foundUser = u;
          break;
        }
        if ((cleanUser == 'زيزو' || cleanUser.contains('زيزو')) && uName == 'zezo') {
          foundUser = u;
          break;
        }
        if ((cleanUser == 'شيماء' || cleanUser.contains('شيماء')) && uName == 'shimaa') {
          foundUser = u;
          break;
        }
        if ((cleanUser == '4' || cleanUser.contains('حساب 4') || cleanUser.contains('إضافي 1')) && uName == 'user4') {
          foundUser = u;
          break;
        }
        if ((cleanUser == '5' || cleanUser.contains('حساب 5') || cleanUser.contains('إضافي 2')) && uName == 'user5') {
          foundUser = u;
          break;
        }

        if (u.roleType != 'nurse' && dName.contains(cleanUser)) {
          foundUser = u;
          break;
        }
      }
    }

    // 3. Nurse login by CODE (e.g. CG-014, cg014, 14, 014)
    if (foundUser == null) {
      for (var u in _users) {
        if (u.roleType == 'nurse') {
          CaregiverModel? cg;
          if (u.caregiverId != null) {
            final cgMatch = _caregivers.where((c) => c.id == u.caregiverId).toList();
            if (cgMatch.isNotEmpty) cg = cgMatch.first;
          }
          if (cg == null) {
            final cgMatch = _caregivers.where((c) => isNurseNameMatch(c.name, u.displayName)).toList();
            if (cgMatch.isNotEmpty) cg = cgMatch.first;
          }

          if (cg != null) {
            final cgCodeNorm = _toWesternDigits(cg.code).toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
            final cgDigits = _toWesternDigits(cg.code).replaceAll(RegExp(r'[^0-9]'), '');
            final cgNum = int.tryParse(cgDigits);

            if (cleanAlphaNum.isNotEmpty && (cleanAlphaNum == cgCodeNorm || cleanAlphaNum == 'cg$cgDigits' || (cgNum != null && cleanAlphaNum == 'cg$cgNum'))) {
              foundUser = u;
              break;
            }
            if (inputNum != null && cgNum != null && inputNum == cgNum) {
              foundUser = u;
              break;
            }
          }
        }
      }
    }

    // 4. Check directly in _caregivers by CODE OR REGISTERED PHONE NUMBER
    if (foundUser == null) {
      CaregiverModel? matchedCg;
      final cleanDigitsOnly = _toWesternDigits(cleanUser).replaceAll(RegExp(r'[^0-9]'), '');

      // 4A. Match by exact/normalized caregiver code
      for (var cg in _caregivers) {
        final cgCodeNorm = _toWesternDigits(cg.code).toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
        final cgDigits = _toWesternDigits(cg.code).replaceAll(RegExp(r'[^0-9]'), '');
        final cgNum = int.tryParse(cgDigits);

        if (cleanAlphaNum.isNotEmpty && (cleanAlphaNum == cgCodeNorm || cleanAlphaNum == 'cg$cgDigits' || (cgNum != null && cleanAlphaNum == 'cg$cgNum'))) {
          matchedCg = cg;
          break;
        }
        // Only treat pure short numbers (< 8 digits) as numeric code shorthand so phone numbers don't collide!
        if (cleanDigitsOnly.length < 8 && inputNum != null && cgNum != null && inputNum == cgNum) {
          matchedCg = cg;
          break;
        }
      }

      // 4B. Match by registered caregiver phone number (10+ digits)
      if (matchedCg == null && cleanDigitsOnly.length >= 10) {
        for (var cg in _caregivers) {
          if (cg.phone.trim().isNotEmpty && _isPhoneMatch(cg.phone, cleanDigitsOnly)) {
            matchedCg = cg;
            break;
          }
        }
      }

      if (matchedCg != null) {
        final pass = matchedCg.loginPassword?.isNotEmpty == true ? matchedCg.loginPassword!.trim() : '123456';
        final existingIdx = _users.indexWhere((u) => u.caregiverId == matchedCg!.id);
        if (existingIdx != -1) {
          // Keep user's password synced with authoritative CaregiverModel.loginPassword
          if (matchedCg.loginPassword != null && matchedCg.loginPassword!.trim().isNotEmpty && _users[existingIdx].password.trim() != pass) {
            _users[existingIdx] = _users[existingIdx].copyWith(password: pass);
            await storageService.saveUsers(_users);
          }
          foundUser = _users[existingIdx];
        } else {
          foundUser = UserModel(
            id: 'usr_cg_${matchedCg.id}',
            username: matchedCg.code.toUpperCase(),
            password: pass,
            displayName: matchedCg.name,
            roleTitle: 'طاقم تمريض / مقدم خدمة',
            roleType: 'nurse',
            caregiverId: matchedCg.id,
            phone: matchedCg.phone,
            permissions: const UserPermissions(),
          );
          _users.add(foundUser);
          await storageService.saveUsers(_users);
        }
      }
    }

    return foundUser;
  }

  String? sessionRevokedReason;

  void clearSessionRevokedReason() {
    if (sessionRevokedReason != null) {
      sessionRevokedReason = null;
      notifyListeners();
    }
  }

  /// استخراج كلمة المرور المعتمدة والحالية لمقدم الخدمة (CaregiverModel هو المصدر الأعلى دائماً)
  String _getAuthoritativePassword(UserModel user) {
    if (user.roleType == 'nurse') {
      final cg = _caregivers
          .where((c) => (user.caregiverId != null && c.id == user.caregiverId) || isNurseNameMatch(c.name, user.displayName))
          .firstOrNull;
      if (cg != null && cg.loginPassword != null && cg.loginPassword!.trim().isNotEmpty) {
        return _toWesternDigits(cg.loginPassword!).trim();
      }
    }
    return _toWesternDigits(user.password).trim();
  }

  /// التحقق الفوري من صلاحية جلسة مقدم الخدمة (طرد تلقائي فور تغيير كلمة المرور أو حظر الحساب!)
  bool _enforceActiveNurseSessionSync() {
    if (_currentUser == null || _currentUser!.roleType != 'nurse' || isImpersonating) {
      return false;
    }
    final cur = _currentUser!;
    final cg = _caregivers
        .where((c) => (cur.caregiverId != null && c.id == cur.caregiverId) || isNurseNameMatch(c.name, cur.displayName))
        .firstOrNull;
    final latestUser = _users.where((u) => u.id == cur.id || (cur.caregiverId != null && u.caregiverId == cur.caregiverId)).firstOrNull;

    String? revokeMsg;
    if (cg != null && cg.isBlocked) {
      revokeMsg = '⛔ تم إيقاف هذا الحساب من قِبل الإدارة${(cg.blockReason ?? '').isNotEmpty ? " (${cg.blockReason})" : ""}. يرجى التواصل مع الإدارة.';
    } else if (cg != null && cg.loginPassword == '__DISABLED__') {
      revokeMsg = '🔒 تم تعطيل حساب الدخول الخاص بك من قِبل الإدارة — يرجى التواصل مع الإدارة.';
    } else if (cg == null && latestUser == null) {
      revokeMsg = '🔒 لم يعد هذا الحساب مسجلاً بالنظام — يرجى التواصل مع الإدارة.';
    } else {
      final authoritativePass = (cg != null && cg.loginPassword != null && cg.loginPassword!.trim().isNotEmpty)
          ? _toWesternDigits(cg.loginPassword!).trim()
          : (latestUser != null ? _toWesternDigits(latestUser.password).trim() : _toWesternDigits(cur.password).trim());
      final savedSessionPass = storageService.getSessionPassword();

      if (savedSessionPass != null && savedSessionPass.isNotEmpty) {
        if (_toWesternDigits(savedSessionPass).trim() != authoritativePass) {
          revokeMsg = '🔒 تم تغيير كلمة المرور الخاصة بك من قِبل الإدارة — يرجى تسجيل الدخول مرة أخرى بكلمة المرور الجديدة.';
        }
      } else {
        // جلسة قديمة قبل التحديث: إذا كانت كلمة المرور الحالية مختلفة عن الافتراضية، يتم تسجيل الخروج لضمان الأمان
        final isDefault = authoritativePass == '123456' || authoritativePass == '123' || authoritativePass.isEmpty;
        if (!isDefault) {
          revokeMsg = '🔒 تم تحديث كلمة المرور الخاصة بك من قِبل الإدارة — يرجى تسجيل الدخول بكلمة المرور الجديدة.';
        }
      }
    }

    if (revokeMsg != null) {
      _currentUser = null;
      sessionRevokedReason = revokeMsg;
      storageService.setCurrentUserId(null);
      storageService.setSessionPassword(null);
      return true;
    }
    return false;
  }

  /// ضمان عدم وجود أي كود مكرر أو فارغ بين جميع مقدمي الخدمة
  bool _ensureUniqueCaregiverCodesInternal() {
    final seen = <String>{};
    bool changed = false;
    for (int i = 0; i < _caregivers.length; i++) {
      final cg = _caregivers[i];
      if (cg.isBlockedOffice) continue;
      final normCode = _toWesternDigits(cg.code).trim().toUpperCase();
      if (normCode.isEmpty || seen.contains(normCode)) {
        final freshCode = generateNextCaregiverCode();
        seen.add(freshCode.toUpperCase());
        _caregivers[i] = cg.copyWith(
          code: freshCode,
          loginUsername: (cg.loginUsername == null || cg.loginUsername!.trim().isEmpty || _toWesternDigits(cg.loginUsername!).trim().toUpperCase() == normCode)
              ? freshCode
              : cg.loginUsername,
        );
        final uIdx = _users.indexWhere((u) => u.caregiverId == cg.id);
        if (uIdx != -1 && _toWesternDigits(_users[uIdx].username).trim().toUpperCase() == normCode) {
          _users[uIdx] = _users[uIdx].copyWith(username: freshCode);
        }
        changed = true;
      } else {
        seen.add(normCode);
      }
    }
    return changed;
  }

  bool _verifyUserPassword(UserModel user, String cleanPass) {
    final userPass = _getAuthoritativePassword(user);
    if (userPass.isEmpty) return cleanPass == '123456' || cleanPass == '123';
    if (userPass == '123456' || userPass == '123') {
      return cleanPass == '123456' || cleanPass == '123';
    }
    return cleanPass == userPass;
  }

  void notifyLoginComplete() {
    notifyListeners();
  }

  Future<bool> login(String username, String password, {bool autoNotify = true}) async {
    loginError = null;
    sessionRevokedReason = null;
    final cleanInput = _toWesternDigits(username).trim();
    final cleanPass = _toWesternDigits(password).trim();

    if (cleanInput.isEmpty) {
      loginError = 'يرجى إدخال كود مقدم الخدمة أو رقم التليفون المسجل أو اسم المستخدم';
      notifyListeners();
      return false;
    }

    final cleanUser = cleanInput.toLowerCase();
    final cleanAlphaNum = cleanUser.replaceAll(RegExp(r'[^a-zA-Z0-9]'), ''); // e.g. "cg014" or "14"
    final cleanDigits = cleanUser.replaceAll(RegExp(r'[^0-9]'), '');
    final inputNum = int.tryParse(cleanDigits);

    UserModel? foundUser = await _resolveLoginUser(
      cleanUser: cleanUser,
      cleanAlphaNum: cleanAlphaNum,
      inputNum: inputNum,
    );

    // 5. If user not found in local memory (e.g. mobile opening for first time), force-pull from Cloud Sync
    bool pulledCloud = false;
    if (foundUser == null) {
      pulledCloud = true;
      try {
        await syncWithCloud(silent: true, force: true);
        foundUser = await _resolveLoginUser(
          cleanUser: cleanUser,
          cleanAlphaNum: cleanAlphaNum,
          inputNum: inputNum,
        );
      } catch (_) {}
    }

    if (foundUser == null) {
      loginError = 'كود مقدم الخدمة أو رقم التليفون أو اسم المستخدم غير مسجل بالنظام';
      notifyListeners();
      return false;
    }

    // 6. Check password; pull fresh cloud data ONLY if mismatch (keeps login instant on 4G, while background sync enforces password changes within seconds!)
    bool isPasswordCorrect = _verifyUserPassword(foundUser, cleanPass);
    if (!pulledCloud && !isPasswordCorrect) {
      try {
        await syncWithCloud(silent: true, force: true);
        final refreshed = await _resolveLoginUser(
          cleanUser: cleanUser,
          cleanAlphaNum: cleanAlphaNum,
          inputNum: inputNum,
        );
        if (refreshed != null) {
          foundUser = refreshed;
          isPasswordCorrect = _verifyUserPassword(foundUser, cleanPass);
        }
      } catch (_) {}
    }

    if (!isPasswordCorrect) {
      loginError = 'كلمة المرور غير صحيحة — يرجى إدخال كلمة المرور المعتمدة من الإدارة';
      notifyListeners();
      return false;
    }

    // Check if caregiver is blocked or explicitly disabled by management
    final authenticatedUser = foundUser!;
    if (authenticatedUser.roleType == 'nurse') {
      final cgMatch = _caregivers.where((c) => c.id == authenticatedUser.caregiverId || isNurseNameMatch(c.name, authenticatedUser.displayName)).toList();
      if (cgMatch.isNotEmpty && cgMatch.first.isBlocked) {
        loginError = 'عذراً، هذا الحساب موقوف حالياً من قِبل الإدارة${cgMatch.first.blockReason != null && cgMatch.first.blockReason!.isNotEmpty ? ' (${cgMatch.first.blockReason})' : ''}. يرجى التواصل مع الإدارة.';
        notifyListeners();
        return false;
      }
      if (cgMatch.isNotEmpty && cgMatch.first.loginPassword == '__DISABLED__') {
        loginError = 'عذراً، تم تعطيل حساب الدخول الخاص بك من قِبل الإدارة. يرجى التواصل مع الإدارة.';
        notifyListeners();
        return false;
      }
      final authPass = _getAuthoritativePassword(authenticatedUser);
      await storageService.setSessionPassword(authPass.isNotEmpty ? authPass : cleanPass);
    } else {
      await storageService.setSessionPassword(null);
    }

    _currentUser = authenticatedUser;
    await storageService.setCurrentUserId(authenticatedUser.id);
    if (isAdmin || isManager || isFollowup || isAccountant) {
      checkThursdayWeeklySettlementAlert();
    }
    if (autoNotify) {
      notifyListeners();
    }
    return true;
  }

  Future<void> logout() async {
    _currentUser = null;
    await storageService.setCurrentUserId(null);
    await storageService.setSessionPassword(null);
    notifyListeners();
  }

  Future<void> changePassword(String userId, String newPassword) async {
    final index = _users.indexWhere((u) => u.id == userId);
    if (index != -1) {
      _users[index] = _users[index].copyWith(password: newPassword.trim());
      if (_currentUser?.id == userId) {
        _currentUser = _users[index];
      }
      await storageService.saveUsers(_users);
      await _logAction(
        title: 'تغيير كلمة المرور',
        description: 'تم تحديث كلمة المرور للمستخدم: ${_users[index].displayName}',
        actionType: 'change_password',
        metadata: {'userId': userId, 'username': _users[index].username},
      );
      await _persistAndSync();
      notifyListeners();
    }
  }

  // Switch User
  Future<void> switchUser(String userId) async {
    final found = _users.firstWhere((u) => u.id == userId);
    _currentUser = found;
    await storageService.setCurrentUserId(found.id);
    notifyListeners();
  }

  /// دخول فوري كـ مقدم خدمة دون الحاجة لاسم مستخدم أو كلمة مرور (خاص بالإدارة لمراجعة ومعاينة الشاشة)
  Future<void> loginAsCaregiver(CaregiverModel caregiver) async {
    if (_impersonatorAdminUser == null && _currentUser != null && _currentUser!.roleType != 'nurse') {
      _impersonatorAdminUser = _currentUser;
    }

    UserModel? nurseUser = _users.where((u) =>
        u.roleType == 'nurse' &&
        (u.caregiverId == caregiver.id || isNurseNameMatch(u.displayName, caregiver.name))).firstOrNull;

    if (nurseUser == null) {
      final cleanPhone = caregiver.phone.trim();
      final username = caregiver.loginUsername?.trim().isNotEmpty == true
          ? caregiver.loginUsername!.trim().toUpperCase()
          : caregiver.code.toUpperCase();

      nurseUser = UserModel(
        id: 'u_${caregiver.id}',
        username: username,
        displayName: caregiver.name,
        roleTitle: 'طاقم تمريض / مقدم خدمة',
        roleType: 'nurse',
        password: caregiver.loginPassword ?? '123456',
        phone: cleanPhone,
        caregiverId: caregiver.id,
        permissions: const UserPermissions(),
      );
      _users.add(nurseUser);
      await storageService.saveUsers(_users);
    }

    _currentUser = nurseUser;
    await storageService.setCurrentUserId(nurseUser.id);
    notifyListeners();
  }

  /// الخروج من وضع معاينة شاشة الممرض والعودة الفورية لحساب الإدارة
  Future<void> exitCaregiverImpersonation() async {
    if (_impersonatorAdminUser != null) {
      _currentUser = _impersonatorAdminUser;
      _impersonatorAdminUser = null;
      await storageService.setCurrentUserId(_currentUser?.id);
      notifyListeners();
    }
  }

  // --- Opening Balances Management (Wahdan & Zezo) ---
  Future<void> updateOpeningBalances({
    required double bank,
    required double wallet,
    required double cash,
  }) async {
    final beforeBalances = Map<String, double>.from(_openingBalances);
    _openingBalances = {
      'bank': bank,
      'wallet': wallet,
      'cash': cash,
    };
    await storageService.saveOpeningBalances(_openingBalances);
    await _logAction(
      title: 'تعديل الأرصدة الافتتاحية',
      description: 'تم تحديث أرصدة الخزينة (بنك: ${bank.toStringAsFixed(0)} ج.م | محفظة: ${wallet.toStringAsFixed(0)} ج.م | كاش: ${cash.toStringAsFixed(0)} ج.م)',
      actionType: 'balances',
      metadata: {
        'undo': {'kind': 'opening_balances', 'before': beforeBalances},
      },
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// تصفير النظام من الأرصدة المالية والبدء من جديد مع الحفاظ الكامل على العملاء ومقدمي الخدمة
  Future<void> resetSystemFinancials({
    bool resetClientOpeningBalances = true,
    bool resetServiceDays = true,
    bool resetClientStartDates = true,
    String reason = 'تصفير الحسابات المالية وأرصدة العملاء والتمريض وتواريخ بدء الخدمة',
  }) async {
    if (!canManagePermissions && !canEditAnyData) {
      throw Exception('ليس لديك صلاحية تصفير حسابات النظام');
    }

    // 1. Collect all IDs being wiped to permanently tombstone them in _deletedIds
    final wipedIds = <String>[
      ..._payments.map((p) => p.id),
      ..._expenses.map((e) => e.id),
      ..._nurseTransactions.map((t) => t.id),
      ..._partnerLoans.map((l) => l.id),
      ..._partnerSettlements.map((s) => s.id),
      if (resetServiceDays) ..._serviceDays.map((d) => d.id),
    ];
    for (final wid in wipedIds) {
      if (!_deletedIds.contains(wid)) {
        _deletedIds.add(wid);
      }
    }
    await storageService.saveDeletedIds(_deletedIds);

    // 2. Clear financial transactions collections
    _payments.clear();
    _expenses.clear();
    _nurseTransactions.clear();
    _partnerLoans.clear();
    _partnerSettlements.clear();

    // 3. Reset treasury opening balances to zero
    _openingBalances = {'bank': 0.0, 'wallet': 0.0, 'cash': 0.0};
    await storageService.saveOpeningBalances(_openingBalances);

    // 4. Reset client opening balances & service start dates
    final now = DateTime.now();
    for (int i = 0; i < _clients.length; i++) {
      final c = _clients[i];
      _clients[i] = c.copyWith(
        openingBalance: resetClientOpeningBalances ? 0.0 : c.openingBalance,
        isExistingClient: resetClientOpeningBalances ? false : c.isExistingClient,
        clearStartDate: resetClientStartDates,
        clearEndDate: resetClientStartDates,
        status: resetClientStartDates ? ((c.dailyPrice > 0) ? 'ready_to_start' : 'pending_pricing') : c.status,
        updatedAt: now,
      );
    }
    await storageService.saveClients(_clients);

    // 5. Reset service days if requested
    if (resetServiceDays) {
      _serviceDays.clear();
      await storageService.saveServiceDays(_serviceDays);
    }

    // 6. Reset caregivers opening balances & current client assignment according to selected options
    if (resetClientStartDates || resetClientOpeningBalances) {
      for (int i = 0; i < _caregivers.length; i++) {
        final cg = _caregivers[i];
        _caregivers[i] = cg.copyWith(
          isCurrentlyWorking: resetClientStartDates ? false : cg.isCurrentlyWorking,
          clearCurrentClient: resetClientStartDates,
          openingBalance: resetClientOpeningBalances ? 0.0 : cg.openingBalance,
          updatedAt: now,
        );
      }
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    }

    // 7. Save all cleared collections to local storage
    await storageService.savePayments(_payments);
    await storageService.saveExpenses(_expenses);
    await storageService.saveNurseTransactions(_nurseTransactions);
    await storageService.savePartnerLoans(_partnerLoans);
    await storageService.savePartnerSettlements(_partnerSettlements);

    // 8. Push immediately to Cloud and await confirmation
    await cloudSyncService.pushData(
      clients: _clients,
      payments: _payments,
      expenses: _expenses,
      serviceDays: _serviceDays,
      nurseTransactions: _nurseTransactions,
      partnerLoans: _partnerLoans,
      partnerSettlements: _partnerSettlements,
      users: _users,
      caregivers: _caregivers,
      chatMessages: _chatMessages,
      caseOffers: _caseOffers,
      notifications: _notifications,
      managementInstructions: _managementInstructions,
      leakageAlerts: _leakageAlerts,
      deletedIds: _deletedIds,
      openingBalances: _openingBalances,
      isFinancialReset: true,
      resetServiceDays: resetServiceDays,
    );

    // 9. Log security audit trail
    await _logAction(
      title: 'تصفير الحسابات المالية للعملاء والتمريض',
      description: 'تم تصفير كافة الحسابات المالية وتواريخ بدء الخدمة للعملاء ومستحقات مقدمي الخدمة والورديات السابقة للبدء من جديد مع الحفاظ التام على بيانات العملاء والتمريض. ($reason)',
      actionType: 'financial_reset',
      metadata: {
        'resetClientOpeningBalances': resetClientOpeningBalances,
        'resetServiceDays': resetServiceDays,
        'resetClientStartDates': resetClientStartDates,
        'clientsPreserved': _clients.length,
        'caregiversPreserved': _caregivers.length,
        'usersPreserved': _users.length,
      },
    );

    notifyListeners();
  }

  // --- Client Actions ---

  /// تسجيل عميل جديد أو حالي مع بيان الرصيد الافتتاحي ويومية الممرض
  Future<void> addClient({
    required String name,
    required String phone,
    required String address,
    required String healthCondition,
    String? nurseAssigned,
    String notes = '',
    bool isExistingClient = false,
    double openingBalance = 0.0,
    double dailyPrice = 0.0,
    double nurseDailyPrice = 0.0,
    String serviceType = 'hours12',
    String serviceScheduleType = 'all_week',
    int daysPerWeek = 7,
    List<int> activeWeekdays = const [1, 2, 3, 4, 5, 6, 7],
    String settlementFrequency = 'weekly',
    bool isLeakageMonitoringDisabled = false,
  }) async {
    final hasPricing = dailyPrice > 0;
    final newClient = ClientModel(
      id: 'cli_${_uuid.v4().substring(0, 8)}',
      name: name.trim(),
      phone: phone.trim(),
      address: address.trim(),
      healthCondition: healthCondition.trim(),
      nurseAssigned: nurseAssigned?.trim(),
      notes: notes.trim(),
      isExistingClient: isExistingClient,
      openingBalance: openingBalance,
      dailyPrice: dailyPrice,
      nurseDailyPrice: nurseDailyPrice,
      serviceType: serviceType,
      serviceScheduleType: serviceScheduleType,
      daysPerWeek: daysPerWeek,
      activeWeekdays: activeWeekdays,
      settlementFrequency: settlementFrequency,
      isLeakageMonitoringDisabled: isLeakageMonitoringDisabled,
      status: hasPricing ? 'ready_to_start' : 'pending_pricing',
      createdBy: _currentUser?.username ?? 'shimaa',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _clients.insert(0, newClient);
    await _logAction(
      title: isExistingClient ? 'تسجيل عميل حالي' : 'إضافة عميل جديد',
      description: 'تم تسجيل العميل: ${name.trim()} (السعر اليومي: ${dailyPrice.toStringAsFixed(0)} ج.م - يومية التمريض: ${nurseDailyPrice.toStringAsFixed(0)} ج.م)',
      actionType: 'add_client',
      metadata: {
        'clientId': newClient.id,
        'clientName': name,
        'dailyPrice': dailyPrice,
        'undo': {'kind': 'add_client', 'id': newClient.id},
      },
    );
    await _persistAndSync();
  }

  /// تعديل بيانات العميل الأساسية
  Future<void> editClient(ClientModel updated) async {
    final index = _clients.indexWhere((c) => c.id == updated.id);
    if (index != -1) {
      final beforeClient = _clients[index].toMap();
      _clients[index] = updated.copyWith(
        updatedAt: DateTime.now(),
      );
      await _logAction(
        title: 'تعديل بيانات عميل',
        description: 'تم تعديل بيانات العميل: ${updated.name}',
        actionType: 'edit_client',
        metadata: {
          'clientId': updated.id,
          'clientName': updated.name,
          'undo': {'kind': 'edit_client', 'before': beforeClient},
        },
      );
      await _persistAndSync();
    }
  }

  /// 2. زيزو (أو المدير): تحديد سعر الخدمة اليومي للعميل ويومية الممرض ونوع الوردية
  Future<void> setClientPricing({
    required String clientId,
    required double dailyPrice,
    required double nurseDailyPrice,
    required String serviceType, // 'hours12' or 'hours24'
  }) async {
    final index = _clients.indexWhere((c) => c.id == clientId);
    if (index != -1) {
      final current = _clients[index];
      final beforeClient = current.toMap();
      final newStatus = current.startDate != null ? 'active' : 'ready_to_start';
      
      _clients[index] = current.copyWith(
        dailyPrice: dailyPrice,
        nurseDailyPrice: nurseDailyPrice,
        serviceType: serviceType,
        status: newStatus,
        updatedAt: DateTime.now(),
      );
      await _logAction(
        title: 'تحديد أسعار الخدمة للعميل',
        description: 'تم تحديد سعر العميل: ${current.name} (يومي: ${dailyPrice.toStringAsFixed(0)} ج.م - تمريض: ${nurseDailyPrice.toStringAsFixed(0)} ج.م)',
        actionType: 'pricing',
        metadata: {
          'clientId': clientId,
          'clientName': current.name,
          'undo': {'kind': 'edit_client', 'before': beforeClient},
        },
      );
      await _persistAndSync();
    }
  }

  /// 3. شيماء (أو المدير): تسجيل بدء الخدمة في التطبيق
  Future<void> startClientService({
    required String clientId,
    DateTime? startDate,
    DateTime? endDate,
    bool isOpenEnded = false,
    String? nurseAssigned,
    double? clientOpeningBalance,
    double? nurseOpeningBalance,
    double? nurseOpeningAdvance,
    String nurseAdvanceTreasury = 'bank',
  }) async {
    final index = _clients.indexWhere((c) => c.id == clientId);
    if (index != -1) {
      final current = _clients[index];
      final start = startDate ?? DateTime.now();
      final end = isOpenEnded ? null : endDate;
      final nurse = nurseAssigned ?? current.nurseAssigned;
      final opBalance = clientOpeningBalance ?? current.openingBalance;

      _clients[index] = current.copyWith(
        startDate: start,
        endDate: end,
        clearEndDate: isOpenEnded,
        nurseAssigned: nurse,
        openingBalance: opBalance,
        isExistingClient: opBalance != 0.0,
        status: 'active',
        updatedAt: DateTime.now(),
      );

      // Auto-generate service days if duration is determined and nurse assigned
      if (!isOpenEnded && end != null && nurse != null && nurse.trim().isNotEmpty) {
        final startNorm = DateTime(start.year, start.month, start.day);
        final endNorm = DateTime(end.year, end.month, end.day);
        final List<DateTime> dates = [];
        DateTime cur = startNorm;
        while (!cur.isAfter(endNorm)) {
          bool isActiveDay = true;
          if (current.serviceScheduleType == 'custom_days' && current.activeWeekdays.isNotEmpty) {
            isActiveDay = current.activeWeekdays.contains(cur.weekday);
          }
          if (isActiveDay) {
            dates.add(cur);
          }
          cur = cur.add(const Duration(days: 1));
        }
        if (dates.isNotEmpty) {
          await recordBatchServiceDays(
            clientId: clientId,
            dates: dates,
            nurseName: nurse,
            shiftType: current.serviceType,
            clientPrice: current.dailyPrice,
            nursePrice: current.nurseDailyPrice,
            notes: 'تسجيل آلي للمدة المحددة للتعاقد (${dates.length} يوم - ${current.scheduleDescriptionArabic})',
          );
        }
      }

      // Update Caregiver active working status & opening balance
      if (nurse != null && nurse.trim().isNotEmpty) {
        final cgIdx = _caregivers.indexWhere((cg) => isNurseNameMatch(cg.name, nurse));
        if (cgIdx != -1) {
          final targetCg = _caregivers[cgIdx];
          final newCgBalance = nurseOpeningBalance ?? targetCg.openingBalance;
          _caregivers[cgIdx] = targetCg.copyWith(
            isCurrentlyWorking: true,
            currentClientName: current.name,
            openingBalance: newCgBalance,
            updatedAt: DateTime.now(),
          );
        } else {
          final newCode = generateNextCaregiverCode();
          final newCg = CaregiverModel(
            id: 'cg_${DateTime.now().millisecondsSinceEpoch}',
            name: nurse.trim(),
            code: newCode,
            phone: '',
            dailyPrice: current.nurseDailyPrice > 0 ? current.nurseDailyPrice : 0.0,
            isCurrentlyWorking: true,
            currentClientName: current.name,
            openingBalance: nurseOpeningBalance ?? 0.0,
            createdBy: _currentUser?.username ?? 'wahdan',
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          );
          _caregivers.add(newCg);
        }
        _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);

        // Record opening advance / indebtedness on the caregiver if provided
        if (nurseOpeningAdvance != null && nurseOpeningAdvance > 0) {
          await recordNurseTransaction(
            nurseName: nurse,
            amount: nurseOpeningAdvance,
            date: start,
            type: 'advance',
            paymentChannel: nurseAdvanceTreasury,
            notes: 'سلفة مسجلة عند بدء خدمة العميل (${current.name})',
            clientId: clientId,
            clientName: current.name,
          );
        }
      }

      final durStr = isOpenEnded
          ? 'مدة مفتوحة'
          : 'من ${ArabicDateFmt.date.format(start)} إلى ${end != null ? ArabicDateFmt.date.format(end) : ''}';
      final clientBalStr = opBalance != 0.0 ? ' - رصيد سابق للعميل: ${opBalance.toStringAsFixed(0)} ج.م' : '';
      final nurseBalStr = (nurseOpeningBalance != null && nurseOpeningBalance != 0) ? ' - رصيد سابق للممرض: ${nurseOpeningBalance.toStringAsFixed(0)} ج.م' : '';
      final nurseAdvStr = (nurseOpeningAdvance != null && nurseOpeningAdvance > 0) ? ' - سلفة ممرض: ${nurseOpeningAdvance.toStringAsFixed(0)} ج.م' : '';
      await _logAction(
        title: 'بدء خدمة عميل',
        description: 'تم بدء الخدمة للعميل: ${current.name} ($durStr) - التمريض: ${nurse ?? "غير محدد"}$clientBalStr$nurseBalStr$nurseAdvStr',
        actionType: 'start_service',
        metadata: {'clientId': clientId, 'clientName': current.name},
      );
      await _persistAndSync();
    }
  }

  /// تمديد أو تعديل مدة الخدمة أو فتح المدة للعميل (عند طلب العميل مد الخدمة أو فتحها)
  Future<void> extendOrUpdateServiceDuration({
    required String clientId,
    DateTime? newStartDate,
    DateTime? newEndDate,
    bool makeOpenEnded = false,
    String? note,
  }) async {
    final index = _clients.indexWhere((c) => c.id == clientId);
    if (index != -1) {
      final current = _clients[index];
      String updatedNotes = current.notes;
      if (note != null && note.trim().isNotEmpty) {
        final stamp = ArabicDateFmt.date.format(DateTime.now());
        updatedNotes = updatedNotes.isEmpty
            ? '[$stamp] $note'
            : '$updatedNotes\n[$stamp] $note';
      }

      _clients[index] = current.copyWith(
        startDate: newStartDate ?? current.startDate,
        endDate: makeOpenEnded ? null : (newEndDate ?? current.endDate),
        clearEndDate: makeOpenEnded,
        notes: updatedNotes,
        updatedAt: DateTime.now(),
      );
      final newEndStr = makeOpenEnded
          ? 'مدة مفتوحة'
          : (newEndDate != null ? ArabicDateFmt.date.format(newEndDate) : '');
      await _logAction(
        title: 'تمديد / تعديل مدة الخدمة',
        description: 'تم تعديل/تمديد مدة خدمة العميل: ${current.name} ($newEndStr)',
        actionType: 'extend_service',
        metadata: {
          'clientId': clientId,
          'clientName': current.name,
          'undo': {'kind': 'edit_client', 'before': current.toMap()},
        },
      );
      await _persistAndSync();
    }
  }

  /// 4. زيزو (أو المدير): إنهاء الخدمة لتعثر العميل في السداد أو انتهاء الرعاية
  Future<void> stopClientService({
    required String clientId,
    required String reason,
    required bool isDueToPaymentDefault,
    DateTime? endDate,
  }) async {
    final index = _clients.indexWhere((c) => c.id == clientId);
    if (index != -1) {
      final current = _clients[index];
      _clients[index] = current.copyWith(
        endDate: endDate ?? DateTime.now(),
        status: isDueToPaymentDefault ? 'stopped_by_accountant' : 'completed',
        terminationReason: reason,
        updatedAt: DateTime.now(),
      );
      await _logAction(
        title: 'إنهاء خدمة عميل',
        description: 'تم إنهاء خدمة العميل: ${current.name} (السبب: ${reason.trim()})',
        actionType: 'end_service',
        metadata: {
          'clientId': clientId,
          'clientName': current.name,
          'undo': {'kind': 'edit_client', 'before': current.toMap()},
        },
      );
      await _persistAndSync();
    }
  }

  /// تقفيل مدة خدمة حالية لعميل والبدء بجدول جديد مع حفظ بيانات المدة القديمة وترحيل الرصيد المتبقي تلقائياً
  Future<void> closeClientServicePeriod({
    required String clientId,
    required DateTime periodEndDate,
    String notes = '',
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    final idx = _clients.indexWhere((c) => c.id == clientId);
    if (idx == -1) return;
    final client = _clients[idx];

    final endNorm = DateTime(periodEndDate.year, periodEndDate.month, periodEndDate.day);
    final DateTime startNorm;
    if (client.currentPeriodStartDate != null) {
      final s = client.currentPeriodStartDate!.toLocal();
      startNorm = DateTime(s.year, s.month, s.day);
    } else if (client.startDate != null) {
      final s = client.startDate!.toLocal();
      startNorm = DateTime(s.year, s.month, s.day);
    } else {
      startNorm = endNorm;
    }

    final allDays = getEffectiveClientServiceDays(client);
    final periodDays = allDays.where((d) {
      final dl = d.date.toLocal();
      final dn = DateTime(dl.year, dl.month, dl.day);
      return !dn.isBefore(startNorm) && !dn.isAfter(endNorm);
    }).toList();

    final periodPayments = _payments.where((p) {
      if (p.clientId != clientId) return false;
      final dl = p.paymentDate.toLocal();
      final dn = DateTime(dl.year, dl.month, dl.day);
      return !dn.isBefore(startNorm) && !dn.isAfter(endNorm);
    }).toList();

    final double periodClientCost = periodDays.fold(0.0, (s, d) => s + d.clientPrice);
    final double periodNurseCost = periodDays.fold(0.0, (s, d) => s + d.nursePrice);
    final double periodPaid = periodPayments.fold(0.0, (s, p) => s + p.amount);
    final double closingBalance = getClientElapsedBalance(client, asOfDate: endNorm);

    final fmt = ArabicDateFmt.date;
    final periodNumber = client.archivedPeriods.length + 1;
    final periodRecord = ClientServicePeriod(
      id: 'per_${_uuid.v4().substring(0, 8)}',
      label: 'مدة $periodNumber (${fmt.format(startNorm)} ← ${fmt.format(endNorm)})',
      startDate: startNorm,
      endDate: endNorm,
      daysCount: periodDays.length,
      clientCost: periodClientCost,
      nurseCost: periodNurseCost,
      totalPaid: periodPaid,
      closingBalance: closingBalance,
      companyProfit: periodClientCost - periodNurseCost,
      closedAt: DateTime.now(),
      notes: notes.trim(),
    );

    final nextStart = endNorm.add(const Duration(days: 1));
    _clients[idx] = client.copyWith(
      currentPeriodStartDate: nextStart,
      archivedPeriods: [periodRecord, ...client.archivedPeriods],
      updatedAt: DateTime.now(),
    );

    await _logAction(
      title: 'تقفيل مدة خدمة وفتح جدول جديد',
      description:
          'تم تقفيل ${periodRecord.label} للعميل «${client.name}» (${periodDays.length} يوم • الرصيد المرحّل: ${closingBalance.toStringAsFixed(0)} ج.م)',
      actionType: 'close_period',
      metadata: {
        'clientId': clientId,
        'periodId': periodRecord.id,
        'undo': {'kind': 'edit_client', 'before': client.toMap()},
      },
    );
    await _persistAndSync();
  }

  /// رد المبلغ المتبقي (الرصيد الدائن/المقدم) للعميل عند وقف الخدمة أو التسوية
  /// يُسجّل كدفعة مرتدة سالبة على العميل وقناة الخزينة:
  /// - يخفض رصيد الخزينة بنفس المبلغ بدقة
  /// - يصفّر رصيد العميل الدائن بدون أي ازدواجية أو احتسابه كمصروف تشغيلي!
  Future<void> refundClientRemainingBalance({
    required String clientId,
    required double amount,
    required DateTime date,
    String paymentChannel = 'bank',
    String notes = '',
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager && !canRecordPayment) return;
    if (amount <= 0) return;
    final client = _clients.where((c) => c.id == clientId).firstOrNull;
    if (client == null) return;

    final refundPayment = PaymentModel(
      id: 'ref_${_uuid.v4().substring(0, 8)}',
      clientId: clientId,
      clientName: client.name,
      amount: -amount, // Negative payment = refund out of treasury & reduces client prepaid credit cleanly!
      paymentDate: date,
      paymentChannel: paymentChannel,
      paymentMethod: paymentChannel == 'cash' ? 'cash' : 'transfer',
      notes: notes.trim().isNotEmpty
          ? 'رد باقي رصيد للعميل: ${notes.trim()}'
          : 'رد باقي الرصيد المتبقي للعميل عند وقف/تقفيل الخدمة',
      receivedBy: _currentUser?.username ?? 'zezo',
      createdAt: DateTime.now(),
    );

    _payments.insert(0, refundPayment);
    await _logAction(
      title: 'رد باقي رصيد مقدم للعميل',
      description:
          'تم رد مبلغ ${amount.toStringAsFixed(0)} ج.م للعميل «${client.name}» من (${_getChannelArabic(paymentChannel)})',
      actionType: 'client_refund',
      metadata: {
        'clientId': clientId,
        'paymentId': refundPayment.id,
        'amount': amount,
        'undo': {'kind': 'add_payment', 'id': refundPayment.id},
      },
    );
    await _persistAndSync();
  }

  /// تعديل سلفة أو دفعة صرف لمقدم خدمة مع التزامن الفوري مع حركة الخزينة المرتبطة
  Future<void> updateNurseTransaction({
    required String transactionId,
    required double amount,
    required DateTime date,
    required String paymentChannel,
    required String notes,
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    final idx = _nurseTransactions.indexWhere((t) => t.id == transactionId);
    if (idx == -1) return;
    final old = _nurseTransactions[idx];
    Map<String, dynamic>? beforeExpMap;

    _nurseTransactions[idx] = NurseTransactionModel(
      id: old.id,
      nurseName: old.nurseName,
      amount: amount,
      date: date,
      type: old.type,
      paymentChannel: paymentChannel,
      notes: notes.trim(),
      recordedBy: old.recordedBy,
      clientId: old.clientId,
      clientName: old.clientName,
      createdAt: old.createdAt,
    );

    // Sync linked treasury expense record ('exp_<suffix>') automatically
    if (transactionId.startsWith('ntr_')) {
      final expId = 'exp_${transactionId.substring(4)}';
      final eIdx = _expenses.indexWhere((e) => e.id == expId);
      if (eIdx != -1) {
        final oldExp = _expenses[eIdx];
        beforeExpMap = oldExp.toMap();
        _expenses[eIdx] = ExpenseModel(
          id: oldExp.id,
          title: oldExp.title,
          category: oldExp.category,
          amount: amount,
          expenseDate: date,
          paymentChannel: paymentChannel,
          notes: notes.trim().isNotEmpty ? notes.trim() : oldExp.notes,
          recordedBy: oldExp.recordedBy,
          relatedClientId: oldExp.relatedClientId,
          createdAt: oldExp.createdAt,
        );
      }
    }

    await _logAction(
      title: 'تعديل سلفة/معاملة تمريض',
      description:
          'تم تعديل ${old.typeArabic} للممرض «${old.nurseName}» من ${old.amount.toStringAsFixed(0)} ج إلى ${amount.toStringAsFixed(0)} ج (${_getChannelArabic(paymentChannel)})',
      actionType: 'edit_nurse_trans',
      metadata: {
        'transactionId': transactionId,
        'undo': {
          'kind': 'edit_nurse_tx',
          'before': old.toMap(),
          if (beforeExpMap != null) 'beforeExpense': beforeExpMap,
        },
      },
    );
    await _persistAndSync();
  }

  Future<void> endClientService({
    required String clientId,
    required String reason,
    required bool isDueToPaymentDefault,
    DateTime? endDate,
  }) async {
    await stopClientService(
      clientId: clientId,
      reason: reason,
      isDueToPaymentDefault: isDueToPaymentDefault,
      endDate: endDate,
    );
  }

  /// معاينة الأثر المحاسبي الفوري لتعديل وضع الحالة وتواريخ البدء/الوقف قبل الحفظ
  Map<String, dynamic> previewClientStatusAndDates({
    required ClientModel client,
    required String newStatus,
    required DateTime? newStartDate,
    required DateTime? newEndDate,
    bool removeOutOfRangeShifts = true,
  }) {
    final oldDays = getEffectiveClientServiceDays(client);
    final oldCost = oldDays.fold(0.0, (s, d) => s + d.clientPrice);
    final oldNurseCost = oldDays.fold(0.0, (s, d) => s + d.nursePrice);
    final totalPaid = getClientTotalPaid(client.id);
    final oldBalance = client.openingBalance + totalPaid - oldCost;

    final startNorm = newStartDate != null
        ? DateTime(newStartDate.year, newStartDate.month, newStartDate.day)
        : null;
    final endNorm = newEndDate != null
        ? DateTime(newEndDate.year, newEndDate.month, newEndDate.day)
        : null;

    final simulatedClient = client.copyWith(
      status: newStatus,
      startDate: startNorm,
      clearStartDate: startNorm == null,
      endDate: endNorm,
      clearEndDate: endNorm == null,
    );

    // Filter explicit shifts the same way updateClientStatusAndDates will
    final explicitDays = _serviceDays.where((d) {
      if (d.clientId != client.id) return false;
      if (!removeOutOfRangeShifts) return true;
      final dl = d.date.toLocal();
      final dn = DateTime(dl.year, dl.month, dl.day);
      if (startNorm != null && dn.isBefore(startNorm)) return false;
      if (endNorm != null && dn.isAfter(endNorm)) return false;
      if (startNorm == null && (newStatus == 'stopped_by_accountant' || newStatus == 'ready_to_start' || newStatus == 'pending_pricing')) {
        return false;
      }
      return true;
    }).toList();

    final Map<String, List<ServiceDayModel>> loggedByDate = {};
    for (final d in explicitDays) {
      loggedByDate.putIfAbsent(_dateKey(d.date), () => []).add(d);
    }

    final List<ServiceDayModel> simEffective = [];
    for (final entry in loggedByDate.entries) {
      final daysOnDate = entry.value;
      if (daysOnDate.any((d) => d.shiftType == 'day_off')) continue;
      daysOnDate.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      simEffective.add(daysOnDate.first);
    }

    final eligibleStatus = simulatedClient.status == 'active' ||
        simulatedClient.status == 'completed' ||
        (simulatedClient.status == 'stopped_by_accountant' && simulatedClient.endDate != null);
    if (eligibleStatus && simulatedClient.startDate != null && simulatedClient.dailyPrice > 0) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final DateTime limit = simulatedClient.endDate ?? today;
      if (!simulatedClient.startDate!.isAfter(limit)) {
        DateTime cur = simulatedClient.startDate!;
        final defaultNurse = (simulatedClient.nurseAssigned?.trim().isNotEmpty == true)
            ? simulatedClient.nurseAssigned!.trim()
            : 'ممرض غير محدد';
        while (!cur.isAfter(limit)) {
          if (simulatedClient.isActiveOnWeekday(cur.weekday)) {
            final key = _dateKey(cur);
            if (!loggedByDate.containsKey(key)) {
              simEffective.add(ServiceDayModel(
                id: 'sim_${client.id}_$key',
                clientId: client.id,
                clientName: client.name,
                date: cur,
                nurseName: defaultNurse,
                shiftType: simulatedClient.serviceType,
                clientPrice: simulatedClient.dailyPrice,
                nursePrice: simulatedClient.nurseDailyPrice,
                recordedBy: client.createdBy,
                createdAt: client.createdAt,
              ));
            }
          }
          cur = cur.add(const Duration(days: 1));
        }
      }
    }

    final newCost = simEffective.fold(0.0, (s, d) => s + d.clientPrice);
    final newNurseCost = simEffective.fold(0.0, (s, d) => s + d.nursePrice);
    final newBalance = client.openingBalance + totalPaid - newCost;

    return {
      'daysBefore': oldDays.length,
      'daysAfter': simEffective.length,
      'costBefore': oldCost,
      'costAfter': newCost,
      'nurseCostBefore': oldNurseCost,
      'nurseCostAfter': newNurseCost,
      'balanceBefore': oldBalance,
      'balanceAfter': newBalance,
    };
  }

  /// تعديل وضع الحالة (نشط / غير نشط / منتهي / بانتظار التشغيل) وتواريخ بدء التشغيل أو الإيقاف بأثر رجعي
  /// مع ضبط حسابات العميل ومقدم الخدمة والأرباح لحظياً
  Future<void> updateClientStatusAndDates({
    required String clientId,
    required String newStatus,
    DateTime? startDate,
    DateTime? endDate,
    String? reason,
    bool removeOutOfRangeShifts = true,
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager && !canEditClient && !canStartService) return;
    final idx = _clients.indexWhere((c) => c.id == clientId);
    if (idx == -1) return;
    final current = _clients[idx];
    final beforeClientMap = current.toMap();
    final List<Map<String, dynamic>> beforeRemovedDays = [];

    final startNorm = startDate != null ? DateTime(startDate.year, startDate.month, startDate.day) : null;
    final endNorm = (newStatus == 'active' || newStatus == 'ready_to_start' || newStatus == 'pending_pricing')
        ? null
        : (endDate != null ? DateTime(endDate.year, endDate.month, endDate.day) : null);

    // 1. Clean up out-of-range explicit service days if requested so retroactive stop/start is 100% accurate
    if (removeOutOfRangeShifts) {
      final toRemoveIds = <String>[];
      for (final d in _serviceDays) {
        if (d.clientId != clientId) continue;
        final dl = d.date.toLocal();
        final dn = DateTime(dl.year, dl.month, dl.day);
        final bool beforeStart = startNorm != null && dn.isBefore(startNorm);
        final bool afterEnd = endNorm != null && dn.isAfter(endNorm);
        final bool stoppedWithoutStart = startNorm == null &&
            (newStatus == 'stopped_by_accountant' || newStatus == 'ready_to_start' || newStatus == 'pending_pricing');
        if (beforeStart || afterEnd || stoppedWithoutStart) {
          toRemoveIds.add(d.id);
          beforeRemovedDays.add(d.toMap());
        }
      }
      if (toRemoveIds.isNotEmpty) {
        final remSet = toRemoveIds.toSet();
        _serviceDays.removeWhere((d) => remSet.contains(d.id));
        for (final id in toRemoveIds) {
          if (!_deletedIds.contains(id)) _deletedIds.add(id);
        }
        await storageService.saveDeletedIds(_deletedIds);
      }
    }

    // 2. Update client record
    _clients[idx] = current.copyWith(
      status: newStatus,
      startDate: startNorm,
      clearStartDate: startNorm == null,
      endDate: endNorm,
      clearEndDate: endNorm == null,
      terminationReason: (newStatus == 'active' || newStatus == 'ready_to_start')
          ? ''
          : (reason?.trim().isNotEmpty == true ? reason!.trim() : current.terminationReason),
      updatedAt: DateTime.now(),
    );

    // 3. Synchronize assigned caregiver's working status automatically
    final assignedNurse = (current.nurseAssigned ?? '').trim();
    if (assignedNurse.isNotEmpty) {
      final cgIdx = _caregivers.indexWhere((cg) => isNurseNameMatch(cg.name, assignedNurse));
      if (cgIdx != -1) {
        final cg = _caregivers[cgIdx];
        if (newStatus == 'active') {
          _caregivers[cgIdx] = cg.copyWith(
            isCurrentlyWorking: true,
            currentClientName: current.name,
            workStartDate: startNorm ?? cg.workStartDate ?? DateTime.now(),
            clearWorkStopDate: true,
            hasWorkedWithUs: true,
            updatedAt: DateTime.now(),
          );
        } else if (cg.currentClientName != null && _normalizeArabic(cg.currentClientName!) == _normalizeArabic(current.name)) {
          final stillActiveElsewhere = _clients.any((other) =>
              other.id != clientId &&
              other.status == 'active' &&
              isNurseNameMatch(other.nurseAssigned, cg.name));
          if (!stillActiveElsewhere) {
            _caregivers[cgIdx] = cg.copyWith(
              isCurrentlyWorking: false,
              clearCurrentClient: true,
              workStopDate: endNorm ?? DateTime.now(),
              updatedAt: DateTime.now(),
            );
          }
        }
      }
    }

    final fmt = ArabicDateFmt.date;
    final startStr = startNorm != null ? fmt.format(startNorm) : 'غير محدد';
    final endStr = endNorm != null ? fmt.format(endNorm) : 'مستمر';
    await _logAction(
      title: 'تعديل وضع وتواريخ حالة',
      description:
          'تم تحديث حالة «${current.name}» إلى (${_clients[idx].statusArabic}) • البداية: $startStr • الوقف: $endStr${reason != null && reason.trim().isNotEmpty ? " • السبب: ${reason.trim()}" : ""}',
      actionType: 'client_status_dates',
      metadata: {
        'clientId': clientId,
        'newStatus': newStatus,
        'undo': {
          'kind': 'client_and_shifts',
          'beforeClient': beforeClientMap,
          'beforeServiceDays': beforeRemovedDays,
        },
      },
    );
    await _persistAndSync();
  }

  /// تعديل وضع مقدم الخدمة (نشط يعمل / غير نشط متوقف) وتواريخ البدء أو التوقف بأثر رجعي
  /// مع ضبط حسابات الممرض والحالة المرتبطة به لحظياً بدون أي ازدواجية
  Future<void> updateCaregiverStatusAndDates({
    required String caregiverId,
    required bool isCurrentlyWorking,
    String? assignedClientId,
    DateTime? workStartDate,
    DateTime? workStopDate,
    /// عند إيقاف مقدم الخدمة بأثر رجعي:
    /// 'status_only' | 'mark_days_off' | 'stop_client_too' | 'swap_replacement'
    String stopHandling = 'status_only',
    String? replacementNurseName,
    double? replacementNursePrice,
    String? notes,
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager && !canManageCaregivers) return;
    final cgIdx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (cgIdx == -1) return;
    final cg = _caregivers[cgIdx];

    final startNorm = workStartDate != null ? DateTime(workStartDate.year, workStartDate.month, workStartDate.day) : null;
    final stopNorm = workStopDate != null ? DateTime(workStopDate.year, workStopDate.month, workStopDate.day) : null;

    ClientModel? targetClient;
    if (assignedClientId != null && assignedClientId.isNotEmpty) {
      targetClient = _clients.where((c) => c.id == assignedClientId).firstOrNull;
    } else if (cg.currentClientName != null && cg.currentClientName!.trim().isNotEmpty) {
      targetClient = _clients.where((c) => _normalizeArabic(c.name) == _normalizeArabic(cg.currentClientName!)).firstOrNull;
    }
    targetClient ??= _clients.where((c) => c.status == 'active' && isNurseNameMatch(c.nurseAssigned, cg.name)).firstOrNull;

    if (isCurrentlyWorking) {
      // Activating caregiver on a client from workStartDate
      _caregivers[cgIdx] = cg.copyWith(
        isCurrentlyWorking: true,
        currentClientName: targetClient?.name ?? cg.currentClientName,
        workStartDate: startNorm ?? DateTime.now(),
        clearWorkStopDate: true,
        hasWorkedWithUs: true,
        notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : cg.notes,
        updatedAt: DateTime.now(),
      );

      if (targetClient != null) {
        final cIdx = _clients.indexWhere((c) => c.id == targetClient!.id);
        if (cIdx != -1) {
          final c = _clients[cIdx];
          final effStart = startNorm ?? DateTime.now();
          if (c.status == 'active' && c.nurseAssigned != null && !isNurseNameMatch(c.nurseAssigned, cg.name)) {
            _freezeUnloggedDaysBeforeDate(c, effStart, c.nurseAssigned!, c.nurseDailyPrice);
          }
          _clients[cIdx] = c.copyWith(
            nurseAssigned: cg.name,
            nurseDailyPrice: cg.dailyPrice > 0 ? cg.dailyPrice : c.nurseDailyPrice,
            status: 'active',
            startDate: c.startDate ?? effStart,
            clearEndDate: true,
            updatedAt: DateTime.now(),
          );
        }
      }
    } else {
      // Stopping caregiver (optionally retroactively from workStopDate)
      final effStop = stopNorm ?? DateTime.now();
      _caregivers[cgIdx] = cg.copyWith(
        isCurrentlyWorking: false,
        clearCurrentClient: true,
        workStartDate: startNorm ?? cg.workStartDate,
        workStopDate: effStop,
        notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : cg.notes,
        updatedAt: DateTime.now(),
      );

      if (targetClient != null) {
        if (stopHandling == 'stop_client_too') {
          await updateClientStatusAndDates(
            clientId: targetClient.id,
            newStatus: 'stopped_by_accountant',
            startDate: targetClient.startDate,
            endDate: effStop,
            reason: notes?.trim().isNotEmpty == true ? notes!.trim() : 'إيقاف الحالة مع إيقاف مقدم الخدمة (${cg.name})',
            removeOutOfRangeShifts: true,
          );
          return; // _persistAndSync already executed
        } else if (stopHandling == 'mark_days_off') {
          final now = DateTime.now();
          final todayNorm = DateTime(now.year, now.month, now.day);
          DateTime cur = effStop.add(const Duration(days: 1));
          while (!cur.isAfter(todayNorm)) {
            _upsertSingleShiftForDate(
              ServiceDayModel(
                id: 'day_${_uuid.v4().substring(0, 8)}',
                clientId: targetClient.id,
                clientName: targetClient.name,
                date: cur,
                nurseName: cg.name,
                shiftType: 'day_off',
                clientPrice: 0.0,
                nursePrice: 0.0,
                notes: 'توقف مقدم الخدمة (${cg.name}) من ${ArabicDateFmt.date.format(effStop)}',
                recordedBy: _currentUser?.username ?? 'zezo',
                createdAt: DateTime.now(),
              ),
            );
            cur = cur.add(const Duration(days: 1));
          }
        } else if (stopHandling == 'swap_replacement' && replacementNurseName != null && replacementNurseName.trim().isNotEmpty) {
          final effectiveSwapDate = effStop.add(const Duration(days: 1));
          await swapClientCaregiver(
            clientId: targetClient.id,
            newNurseName: replacementNurseName.trim(),
            newNurseDailyPrice: replacementNursePrice ?? targetClient.nurseDailyPrice,
            effectiveDate: effectiveSwapDate,
            reason: notes?.trim().isNotEmpty == true ? notes!.trim() : 'توقف ${cg.name} بتاريخ ${ArabicDateFmt.date.format(effStop)}',
          );
          return; // _persistAndSync already executed
        }
      }
    }

    final fmt = ArabicDateFmt.date;
    await _logAction(
      title: isCurrentlyWorking ? 'تفعيل مقدم خدمة' : 'إيقاف مقدم خدمة',
      description: isCurrentlyWorking
          ? 'تم تفعيل «${cg.name}» من تاريخ ${fmt.format(startNorm ?? DateTime.now())}${targetClient != null ? " على حالة ${targetClient.name}" : ""}'
          : 'تم إيقاف «${cg.name}» من تاريخ ${fmt.format(stopNorm ?? DateTime.now())}${targetClient != null ? " (حالة ${targetClient.name})" : ""}',
      actionType: 'caregiver_status_dates',
      metadata: {'caregiverId': caregiverId, 'isCurrentlyWorking': isCurrentlyWorking},
    );
    await _persistAndSync();
  }

  /// تبديل مقدم الخدمة لحالة عميل (متاح لـ أ/ وهدان و أ/ زيزو)
  /// يتيح تغيير الممرض المسند، وسعر اليومية الجديد، ونقل الورديات القادمة تلقائياً
  Future<void> swapClientCaregiver({
    required String clientId,
    required String newNurseName,
    required double newNurseDailyPrice,
    required DateTime effectiveDate,
    bool updateUpcomingShifts = true,
    String? reason,
  }) async {
    final clientIdx = _clients.indexWhere((c) => c.id == clientId);
    if (clientIdx == -1) return;
    final client = _clients[clientIdx];
    final oldNurseName = (client.nurseAssigned ?? '').trim().isEmpty ? 'غير محدد' : client.nurseAssigned!.trim();
    final effectiveNorm = DateTime(effectiveDate.year, effectiveDate.month, effectiveDate.day);
    final cleanNewNurse = getCanonicalNurseName(newNurseName.trim());

    // 0. تثبيت الأيام المنقضية قبل تاريخ التبديل على اسم وأجر الممرض القديم حتى لا تُنسب للممرض الجديد أو تتكرر
    _freezeUnloggedDaysBeforeDate(client, effectiveNorm, oldNurseName, client.nurseDailyPrice);

    // 1. تحديث بيانات العميل وملاحظات التبديل
    final swapAudit = '[تبديل ممرض ${ArabicDateFmt.date.format(effectiveDate)}: من ($oldNurseName) إلى ($cleanNewNurse) بيومية ${newNurseDailyPrice.toStringAsFixed(0)} ج.م${reason != null && reason.trim().isNotEmpty ? " - السبب: ${reason.trim()}" : ""}]';
    _clients[clientIdx] = client.copyWith(
      nurseAssigned: cleanNewNurse,
      nurseDailyPrice: newNurseDailyPrice,
      notes: client.notes.isEmpty ? swapAudit : '${client.notes}\n$swapAudit',
      updatedAt: DateTime.now(),
    );

    int updatedShiftsCount = 0;
    // 2. تحديث الورديات المستقبلية من تاريخ السريان فصاعداً
    if (updateUpcomingShifts) {
      for (int i = 0; i < _serviceDays.length; i++) {
        final d = _serviceDays[i];
        if (d.clientId == clientId && d.shiftType != 'day_off') {
          final dayNorm = DateTime(d.date.year, d.date.month, d.date.day);
          if (!dayNorm.isBefore(effectiveNorm)) {
            _serviceDays[i] = d.copyWith(
              nurseName: cleanNewNurse,
              nursePrice: newNurseDailyPrice,
              notes: d.notes.isNotEmpty ? '${d.notes} (تم التبديل من $oldNurseName)' : 'تم التبديل من $oldNurseName',
            );
            updatedShiftsCount++;
          }
        }
      }
    }

    // 3. تحديث حالات مقدمي الخدمة بقاعدة البيانات
    final oldCgIdx = _caregivers.indexWhere((c) => isNurseNameMatch(c.name, oldNurseName) || isNurseNameMatch(c.code, oldNurseName));
    if (oldCgIdx != -1) {
      final otherClients = _clients.where((c) => c.id != clientId && (c.status == 'active' || c.status == 'ready_to_start') && isNurseNameMatch(c.nurseAssigned, _caregivers[oldCgIdx].name));
      if (otherClients.isEmpty) {
        _caregivers[oldCgIdx] = _caregivers[oldCgIdx].copyWith(
          isCurrentlyWorking: false,
          clearCurrentClient: true,
        );
      }
    }

    final newCgIdx = _caregivers.indexWhere((c) => isNurseNameMatch(c.name, cleanNewNurse) || isNurseNameMatch(c.code, cleanNewNurse));
    if (newCgIdx != -1) {
      _caregivers[newCgIdx] = _caregivers[newCgIdx].copyWith(
        isCurrentlyWorking: true,
        currentClientName: client.name,
      );
    }

    // 4. تسجيل الإشعار والعملية في سجل النظام
    await _logAction(
      title: 'تبديل مقدم خدمة للحالة',
      description: 'قام ${_currentUser?.displayName ?? "الإدارة"} بتبديل مقدم الخدمة للعميل: ${client.name} من ($oldNurseName) إلى ($cleanNewNurse) بيومية ${newNurseDailyPrice.toStringAsFixed(0)} ج.م (تاريخ السريان: ${ArabicDateFmt.date.format(effectiveDate)} - تم تحديث $updatedShiftsCount وردية)',
      actionType: 'swap_caregiver',
      metadata: {
        'clientId': clientId,
        'clientName': client.name,
        'oldNurse': oldNurseName,
        'newNurse': cleanNewNurse,
        'effectiveDate': effectiveDate.toIso8601String(),
        'updatedShifts': updatedShiftsCount,
      },
    );

    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    await _persistAndSync();
    notifyListeners();
  }

  /// حذف عميل نهائياً مع تتبع الحذف بسجل Tombstones
  Future<void> deleteClient(String clientId) async {
    if (!canEditAnyData) return;

    if (!_deletedIds.contains(clientId)) {
      _deletedIds.add(clientId);
    }

    final relatedPayments = _payments.where((p) => p.clientId == clientId).map((p) => p.id).toList();
    for (final pid in relatedPayments) {
      if (!_deletedIds.contains(pid)) {
        _deletedIds.add(pid);
      }
    }

    final relatedDays = _serviceDays.where((d) => d.clientId == clientId).map((d) => d.id).toList();
    for (final did in relatedDays) {
      if (!_deletedIds.contains(did)) {
        _deletedIds.add(did);
      }
    }

    String deletedClientName = 'عميل';
    Map<String, dynamic>? beforeClientMap;
    for (final c in _clients) {
      if (c.id == clientId) {
        deletedClientName = c.name;
        beforeClientMap = c.toMap();
        break;
      }
    }
    final beforePaymentsMaps = _payments.where((p) => p.clientId == clientId).map((p) => p.toMap()).toList();
    final beforeDaysMaps = _serviceDays.where((d) => d.clientId == clientId).map((d) => d.toMap()).toList();
    _clients.removeWhere((c) => c.id == clientId);
    _payments.removeWhere((p) => p.clientId == clientId);
    _serviceDays.removeWhere((d) => d.clientId == clientId);

    await _logAction(
      title: 'حذف عميل',
      description: 'تم حذف العميل: $deletedClientName من النظام',
      actionType: 'delete_client',
      metadata: {
        'clientId': clientId,
        'clientName': deletedClientName,
        if (beforeClientMap != null)
          'undo': {
            'kind': 'delete_client',
            'before': beforeClientMap,
            'beforePayments': beforePaymentsMaps,
            'beforeServiceDays': beforeDaysMaps,
          },
      },
    );
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
  }

  // --- Service Days Actions (أيام الخدمة والشفتات للعميل والممرض) ---

  /// تثبيت الأيام المنقضية غير المسجلة يدوياً قبل تاريخ محدد على اسم وأجر الممرض السابق لمنع سرقة أو ازدواجية الأيام عند التبديل
  void _freezeUnloggedDaysBeforeDate(
    ClientModel client,
    DateTime cutoffExclusive,
    String oldNurseName,
    double oldNursePrice,
  ) {
    if (client.startDate == null || client.dailyPrice <= 0) return;
    final startLocal = client.startDate!.toLocal();
    final startNorm = DateTime(startLocal.year, startLocal.month, startLocal.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final endCap = cutoffExclusive.subtract(const Duration(days: 1));
    final limit = endCap.isAfter(today) ? today : endCap;
    if (startNorm.isAfter(limit)) return;

    final existingKeys = _serviceDays
        .where((d) => d.clientId == client.id)
        .map((d) => _dateKey(d.date))
        .toSet();

    DateTime cur = startNorm;
    final cleanOld = getCanonicalNurseName(oldNurseName.trim());
    while (!cur.isAfter(limit)) {
      if (client.isActiveOnWeekday(cur.weekday)) {
        final key = _dateKey(cur);
        if (!existingKeys.contains(key)) {
          _serviceDays.insert(
            0,
            ServiceDayModel(
              id: 'day_${_uuid.v4().substring(0, 8)}',
              clientId: client.id,
              clientName: client.name,
              date: cur,
              nurseName: cleanOld,
              shiftType: client.serviceType,
              clientPrice: client.dailyPrice,
              nursePrice: oldNursePrice,
              notes: 'تثبيت تلقائي قبل تبديل مقدم الخدمة',
              recordedBy: _currentUser?.username ?? 'system',
              createdAt: DateTime.now(),
            ),
          );
          existingKeys.add(key);
        }
      }
      cur = cur.add(const Duration(days: 1));
    }
  }

  /// حساب الساعات القياسية للوردية حسب نوع الخدمة
  static double standardShiftHoursForType(String shiftType) {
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

  /// تحويل نص توقيت عربي أو إنجليزي (مثل 08:00 ص / 08:00 م / 08:00 PM / 20:00) إلى دقائق منذ منتصف الليل
  static int? parseTimeLabelToMinutes(String? raw) {
    if (raw == null) return null;
    final s = _toWesternDigits(raw).trim().toLowerCase();
    if (s.isEmpty) return null;
    final match = RegExp(r'(\d{1,2})\s*:\s*(\d{1,2})').firstMatch(s);
    if (match == null) return null;
    int h = int.tryParse(match.group(1)!) ?? 0;
    final m = int.tryParse(match.group(2)!) ?? 0;
    final isPm = s.contains('م') || s.contains('pm');
    final isAm = s.contains('ص') || s.contains('am');
    if (isPm && h < 12) h += 12;
    if (isAm && h == 12) h = 0;
    if (h < 0 || h > 23 || m < 0 || m > 59) return null;
    return h * 60 + m;
  }

  /// حساب مدة الشغل بالساعات بين وقت البداية والنهاية (مع دعم عبور منتصف الليل)
  static double computeDurationHoursFromLabels(String? startLabel, String? endLabel, {double fallbackHours = 12.0}) {
    final sMin = parseTimeLabelToMinutes(startLabel);
    final eMin = parseTimeLabelToMinutes(endLabel);
    if (sMin == null || eMin == null) return fallbackHours;
    int diff = eMin - sMin;
    if (diff <= 0) diff += 24 * 60;
    return (diff / 60.0).clamp(0.5, 24.0);
  }

  /// إدراج أو تحديث سجل وردية مع دعم يوم التبديل المشترك بين ممرضتين في نفس اليوم
  ServiceDayModel _upsertHandoverShiftForNurse(ServiceDayModel incoming) {
    final targetKey = _dateKey(incoming.date);
    final existingIdx = _serviceDays.indexWhere((d) =>
        d.clientId == incoming.clientId &&
        _dateKey(d.date) == targetKey &&
        isNurseNameMatch(d.nurseName, incoming.nurseName));
    if (existingIdx != -1) {
      final keptId = _serviceDays[existingIdx].id;
      final normalized = incoming.copyWith(id: keptId);
      _serviceDays[existingIdx] = normalized;
      return normalized;
    } else {
      final concrete = incoming.id.startsWith('calc_')
          ? incoming.copyWith(id: 'day_${_uuid.v4().substring(0, 8)}')
          : incoming;
      _serviceDays.insert(0, concrete);
      return concrete;
    }
  }

  /// إعادة حساب يوم تبديل مشترك (سجلين لممرضتين في نفس اليوم) تلقائياً بالساعة بدون مضاعفة سعر العميل
  void _recalculateHandoverSplitPair(String clientId, DateTime date) {
    final client = _clients.where((c) => c.id == clientId).firstOrNull;
    if (client == null) return;
    final key = _dateKey(date);
    final indices = <int>[];
    for (int i = 0; i < _serviceDays.length; i++) {
      final d = _serviceDays[i];
      if (d.clientId == clientId && _dateKey(d.date) == key && d.shiftType != 'day_off') {
        indices.add(i);
      }
    }
    if (indices.length != 2) return;
    final a = _serviceDays[indices[0]];
    final b = _serviceDays[indices[1]];
    if (isNurseNameMatch(a.nurseName, b.nurseName)) return;

    final int outIdx = a.handoverRole == 'outgoing'
        ? indices[0]
        : (b.handoverRole == 'outgoing'
            ? indices[1]
            : (a.createdAt.isBefore(b.createdAt) ? indices[0] : indices[1]));
    final int inIdx = outIdx == indices[0] ? indices[1] : indices[0];
    final outDay = _serviceDays[outIdx];
    final inDay = _serviceDays[inIdx];

    final fullHours = standardShiftHoursForType(client.serviceType);
    double outHours = outDay.hoursCount ??
        computeDurationHoursFromLabels(outDay.startTime, outDay.endTime ?? inDay.startTime, fallbackHours: fullHours / 2);
    outHours = outHours.clamp(0.5, fullHours - 0.5);
    double inHours = inDay.hoursCount ??
        (fullHours - outHours).clamp(0.5, fullHours);
    if ((outHours + inHours) > fullHours + 0.1) {
      inHours = (fullHours - outHours).clamp(0.5, fullHours);
    }

    final outCg = findCaregiverByName(outDay.nurseName);
    final inCg = findCaregiverByName(inDay.nurseName);
    final double fullOutNurseRate = (outCg != null && outCg.dailyPrice > 0) ? outCg.dailyPrice : client.nurseDailyPrice;
    final double fullInNurseRate = client.nurseDailyPrice > 0
        ? client.nurseDailyPrice
        : ((inCg != null && inCg.dailyPrice > 0) ? inCg.dailyPrice : fullOutNurseRate);

    final double outNursePay = (fullOutNurseRate * (outHours / fullHours)).roundToDouble();
    final double inNursePay = (fullInNurseRate * (inHours / fullHours)).roundToDouble();
    final double totalHrs = (outHours + inHours) > 0 ? (outHours + inHours) : fullHours;
    final double outClientShare = (client.dailyPrice * (outHours / totalHrs)).roundToDouble();
    final double inClientShare = (client.dailyPrice - outClientShare).clamp(0.0, client.dailyPrice);

    _serviceDays[outIdx] = outDay.copyWith(
      isHandoverSplit: true,
      handoverRole: 'outgoing',
      endTime: outDay.endTime ?? inDay.startTime,
      hoursCount: double.parse(outHours.toStringAsFixed(1)),
      nursePrice: outNursePay,
      clientPrice: outClientShare,
    );
    _serviceDays[inIdx] = inDay.copyWith(
      isHandoverSplit: true,
      handoverRole: 'incoming',
      hoursCount: double.parse(inHours.toStringAsFixed(1)),
      nursePrice: inNursePay,
      clientPrice: inClientShare,
    );
  }

  /// ضمان وجود سجل واحد فقط لكل (عميل + تاريخ) لمنع الازدواجية المحاسبية نهائياً
  ServiceDayModel _upsertSingleShiftForDate(ServiceDayModel incoming) {
    final targetKey = _dateKey(incoming.date);
    final matchingIndices = <int>[];
    for (int i = 0; i < _serviceDays.length; i++) {
      final d = _serviceDays[i];
      if (d.clientId == incoming.clientId && _dateKey(d.date) == targetKey) {
        matchingIndices.add(i);
      }
    }

    if (matchingIndices.isNotEmpty) {
      final keepIdx = matchingIndices.first;
      final keptId = _serviceDays[keepIdx].id;
      final normalized = incoming.copyWith(id: keptId);
      _serviceDays[keepIdx] = normalized;
      // Remove and tombstone any extra duplicate records on the exact same client & date
      for (int j = matchingIndices.length - 1; j >= 1; j--) {
        final dupIdx = matchingIndices[j];
        final dupId = _serviceDays[dupIdx].id;
        if (!_deletedIds.contains(dupId)) {
          _deletedIds.add(dupId);
        }
        _serviceDays.removeAt(dupIdx);
      }
      return normalized;
    } else {
      final concrete = incoming.id.startsWith('calc_')
          ? incoming.copyWith(id: 'day_${_uuid.v4().substring(0, 8)}')
          : incoming;
      _serviceDays.insert(0, concrete);
      return concrete;
    }
  }

  /// توزيع أو تعديل وردية يوم واحد في «دفتر توزيع الورديات اليومي» (بأي تاريخ قديم أو حالي وبأجر مخصص للممرضة)
  /// - عند continueFollowingDays = true (الافتراضي): يستمر هذا الممرض للأيام التالية لحين تبديله يدوياً ولا يرجع للقديم تلقائياً!
  /// - عند continueFollowingDays = false: يُسجل كـ «سد إجازة ليوم واحد فقط» دون تغيير الممرض المستمر على الحالة.
  Future<void> assignDailyShift({
    required String clientId,
    required DateTime date,
    required String nurseName,
    required double nursePrice,
    double? clientPrice,
    String? shiftType,
    String notes = '',
    bool continueFollowingDays = true,
  }) async {
    final clientIdx = _clients.indexWhere((c) => c.id == clientId);
    if (clientIdx == -1) return;
    final client = _clients[clientIdx];
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final cleanNurse = getCanonicalNurseName(
      nurseName.trim().isEmpty ? (client.nurseAssigned ?? 'ممرض غير محدد') : nurseName.trim(),
    );
    final finalNotes = !continueFollowingDays && !notes.contains('سد إجازة')
        ? (notes.trim().isEmpty ? 'سد إجازة (يوم واحد فقط)' : '${notes.trim()} • سد إجازة (يوم واحد فقط)')
        : notes.trim();

    final day = ServiceDayModel(
      id: 'day_${_uuid.v4().substring(0, 8)}',
      clientId: client.id,
      clientName: client.name,
      date: normalizedDate,
      nurseName: cleanNurse,
      shiftType: (shiftType != null && shiftType.isNotEmpty) ? shiftType : client.serviceType,
      clientPrice: clientPrice ?? client.dailyPrice,
      nursePrice: nursePrice,
      notes: finalNotes,
      recordedBy: _currentUser?.username ?? 'zezo',
      createdAt: DateTime.now(),
    );

    final beforeOnDate = _serviceDays
        .where((d) => d.clientId == client.id && _dateKey(d.date) == _dateKey(normalizedDate))
        .map((d) => d.toMap())
        .toList();
    final savedAssignedDay = _upsertSingleShiftForDate(day);

    // إذا كان تبديل مستمر وهذا التاريخ هو الأحدث أو اليوم، نجمّد الأيام السابقة أولاً باسم الممرض القديم ثم نُثبّت الممرض الجديد لحين تبديله يدوياً
    if (continueFollowingDays) {
      final latestManualDate = _serviceDays
          .where((d) => d.clientId == client.id && d.shiftType != 'day_off' && !d.notes.contains('سد إجازة'))
          .map((d) => DateTime(d.date.year, d.date.month, d.date.day))
          .fold<DateTime?>(null, (prev, d) => (prev == null || d.isAfter(prev)) ? d : prev);
      if (latestManualDate == null || !normalizedDate.isBefore(latestManualDate)) {
        final prevAssigned = (client.nurseAssigned ?? '').trim();
        if (prevAssigned.isNotEmpty && !isNurseNameMatch(prevAssigned, cleanNurse)) {
          _freezeUnloggedDaysBeforeDate(client, normalizedDate, prevAssigned, client.nurseDailyPrice);
        }
        _clients[clientIdx] = client.copyWith(
          nurseAssigned: cleanNurse,
          nurseDailyPrice: nursePrice,
          updatedAt: DateTime.now(),
        );
        _syncCaregiversWorkingStateFromActiveClients();
      }
    }
    await storageService.saveDeletedIds(_deletedIds);

    await _logAction(
      title: 'توزيع وردية يومية',
      description:
          'تم توزيع يوم (${ArabicDateFmt.date.format(normalizedDate)}) للعميل: ${client.name} على الممرضة: $cleanNurse (أجر الممرضة: ${nursePrice.toStringAsFixed(0)} ج.م | سعر العميل: ${day.clientPrice.toStringAsFixed(0)} ج.م)',
      actionType: 'service_days',
      metadata: {
        'clientId': client.id,
        'clientName': client.name,
        'nurseName': cleanNurse,
        'nursePrice': nursePrice,
        'clientPrice': day.clientPrice,
        'date': _dateKey(normalizedDate),
        'undo': {
          'kind': 'service_days_diff',
          'addedIds': [savedAssignedDay.id],
          'beforeDays': beforeOnDate,
        },
      },
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// توزيع سريع لعدة أيام دفعة واحدة لممرضة واحدة بأجر محدد (بدون أي ازدواجية)
  Future<int> assignBatchDailyShifts({
    required String clientId,
    required List<DateTime> dates,
    required String nurseName,
    required double nursePrice,
    double? clientPrice,
    String? shiftType,
    String notes = '',
    bool continueFollowingDays = true,
  }) async {
    final clientIdx = _clients.indexWhere((c) => c.id == clientId);
    if (clientIdx == -1 || dates.isEmpty) return 0;
    final client = _clients[clientIdx];
    final cleanNurse = getCanonicalNurseName(
      nurseName.trim().isEmpty ? (client.nurseAssigned ?? 'ممرض غير محدد') : nurseName.trim(),
    );
    final effectiveClientPrice = clientPrice ?? client.dailyPrice;
    final effectiveShiftType = (shiftType != null && shiftType.isNotEmpty) ? shiftType : client.serviceType;
    final finalNotes = !continueFollowingDays && !notes.contains('سد إجازة')
        ? (notes.trim().isEmpty ? 'سد إجازة (مؤقت)' : '${notes.trim()} • سد إجازة (مؤقت)')
        : notes.trim();

    final Set<String> seenKeys = {};
    int appliedCount = 0;
    DateTime? maxAssignedDate;
    for (final rawDate in dates) {
      final normalizedDate = DateTime(rawDate.year, rawDate.month, rawDate.day);
      final key = _dateKey(normalizedDate);
      if (seenKeys.contains(key)) continue;
      seenKeys.add(key);
      if (maxAssignedDate == null || normalizedDate.isAfter(maxAssignedDate)) {
        maxAssignedDate = normalizedDate;
      }

      final day = ServiceDayModel(
        id: 'day_${_uuid.v4().substring(0, 8)}',
        clientId: client.id,
        clientName: client.name,
        date: normalizedDate,
        nurseName: cleanNurse,
        shiftType: effectiveShiftType,
        clientPrice: effectiveClientPrice,
        nursePrice: nursePrice,
        notes: finalNotes,
        recordedBy: _currentUser?.username ?? 'zezo',
        createdAt: DateTime.now(),
      );
      _upsertSingleShiftForDate(day);
      appliedCount++;
    }

    if (continueFollowingDays && maxAssignedDate != null) {
      final latestManualDate = _serviceDays
          .where((d) => d.clientId == client.id && d.shiftType != 'day_off' && !d.notes.contains('سد إجازة'))
          .map((d) => DateTime(d.date.year, d.date.month, d.date.day))
          .fold<DateTime?>(null, (prev, d) => (prev == null || d.isAfter(prev)) ? d : prev);
      if (latestManualDate == null || !maxAssignedDate.isBefore(latestManualDate)) {
        final minAssignedDate = dates
            .map((d) => DateTime(d.year, d.month, d.day))
            .reduce((a, b) => a.isBefore(b) ? a : b);
        final prevAssigned = (client.nurseAssigned ?? '').trim();
        if (prevAssigned.isNotEmpty && !isNurseNameMatch(prevAssigned, cleanNurse)) {
          _freezeUnloggedDaysBeforeDate(client, minAssignedDate, prevAssigned, client.nurseDailyPrice);
        }
        _clients[clientIdx] = client.copyWith(
          nurseAssigned: cleanNurse,
          nurseDailyPrice: nursePrice,
          updatedAt: DateTime.now(),
        );
        _syncCaregiversWorkingStateFromActiveClients();
      }
    }

    await storageService.saveDeletedIds(_deletedIds);
    await _logAction(
      title: 'توزيع حزمة ورديات يومية',
      description:
          'تم توزيع $appliedCount أيام للعميل: ${client.name} على الممرضة: $cleanNurse (أجر الممرضة: ${nursePrice.toStringAsFixed(0)} ج.م/يوم)',
      actionType: 'service_days',
      metadata: {
        'clientId': client.id,
        'clientName': client.name,
        'nurseName': cleanNurse,
        'nursePrice': nursePrice,
        'daysCount': appliedCount,
      },
    );
    await _persistAndSync();
    notifyListeners();
    return appliedCount;
  }

  /// جلب جميع سجلات الوردية لعميل في تاريخ محدد (تشمل الممرضتين في يوم التبديل المشترك)
  List<ServiceDayModel> getLoggedDaysForClientDate(String clientId, DateTime date) {
    final key = _dateKey(date);
    final list = _serviceDays
        .where((d) => d.clientId == clientId && _dateKey(d.date) == key && d.shiftType != 'day_off')
        .toList();
    list.sort((a, b) {
      final aOrd = a.handoverRole == 'incoming' ? 0 : 1;
      final bOrd = b.handoverRole == 'incoming' ? 0 : 1;
      return aOrd.compareTo(bOrd);
    });
    return list;
  }

  /// حفظ «يوم تبديل مشترك بين ممرضتين» من أي مكان (دفتر الورديات أو تعديل اليوم ✏️)
  /// يظهر الاثنين معاً بوقت تسليم الأولى ووقت استلام الثانية ويحسب أجر كل بنت أوتوماتيك بالساعة دون مضاعفة سعر العميل
  Future<void> saveHandoverSplitDay({
    required String clientId,
    required DateTime date,
    required String outgoingNurseName,
    required String outgoingStartTime,
    required String outgoingEndTime,
    required double outgoingHours,
    required double outgoingNursePrice,
    required String incomingNurseName,
    required String incomingStartTime,
    required String incomingEndTime,
    required double incomingHours,
    required double incomingNursePrice,
    required double clientDailyPrice,
    double? incomingFullDailyRate,
    String? shiftType,
    String notes = '',
    bool continueFollowingDays = true,
  }) async {
    final clientIdx = _clients.indexWhere((c) => c.id == clientId);
    if (clientIdx == -1) return;
    final client = _clients[clientIdx];
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final key = _dateKey(normalizedDate);
    final cleanOut = getCanonicalNurseName(outgoingNurseName.trim());
    final cleanIn = getCanonicalNurseName(incomingNurseName.trim());
    final effShiftType = (shiftType != null && shiftType.isNotEmpty) ? shiftType : client.serviceType;

    // حفظ نسخة قبل التعديل للتراجع
    final beforeDays = _serviceDays
        .where((d) => d.clientId == clientId && _dateKey(d.date) == key)
        .map((d) => d.toMap())
        .toList();

    // حذف السجل القديم الأحادي في نفس اليوم
    for (int i = _serviceDays.length - 1; i >= 0; i--) {
      final d = _serviceDays[i];
      if (d.clientId == clientId && _dateKey(d.date) == key) {
        if (!_deletedIds.contains(d.id)) _deletedIds.add(d.id);
        _serviceDays.removeAt(i);
      }
    }

    final totalHrs = (outgoingHours + incomingHours) > 0 ? (outgoingHours + incomingHours) : standardShiftHoursForType(effShiftType);
    final outClientShare = (clientDailyPrice * (outgoingHours / totalHrs)).roundToDouble();
    final inClientShare = (clientDailyPrice - outClientShare).clamp(0.0, clientDailyPrice);

    final nowStamp = DateTime.now();
    final outHrsTxt = outgoingHours % 1 == 0 ? outgoingHours.toStringAsFixed(0) : outgoingHours.toStringAsFixed(1);
    final inHrsTxt = incomingHours % 1 == 0 ? incomingHours.toStringAsFixed(0) : incomingHours.toStringAsFixed(1);

    final outRecord = ServiceDayModel(
      id: 'day_${_uuid.v4().substring(0, 8)}',
      clientId: clientId,
      clientName: client.name,
      date: normalizedDate,
      nurseName: cleanOut,
      shiftType: effShiftType,
      clientPrice: outClientShare,
      nursePrice: outgoingNursePrice,
      startTime: outgoingStartTime,
      endTime: outgoingEndTime,
      hoursCount: double.parse(outgoingHours.toStringAsFixed(1)),
      isHandoverSplit: true,
      handoverRole: 'outgoing',
      notes: '🔄 يوم تبديل (تسليم إلى $cleanIn) • $outHrsTxt ساعة${notes.trim().isNotEmpty ? ' | ${notes.trim()}' : ''}',
      recordedBy: _currentUser?.username ?? 'wahdan',
      createdAt: nowStamp,
    );
    final inRecord = ServiceDayModel(
      id: 'day_${_uuid.v4().substring(0, 8)}',
      clientId: clientId,
      clientName: client.name,
      date: normalizedDate,
      nurseName: cleanIn,
      shiftType: effShiftType,
      clientPrice: inClientShare,
      nursePrice: incomingNursePrice,
      startTime: incomingStartTime,
      endTime: incomingEndTime,
      hoursCount: double.parse(incomingHours.toStringAsFixed(1)),
      isHandoverSplit: true,
      handoverRole: 'incoming',
      notes: '🔄 يوم تبديل (استلام من $cleanOut) • $inHrsTxt ساعة${notes.trim().isNotEmpty ? ' | ${notes.trim()}' : ''}',
      recordedBy: _currentUser?.username ?? 'wahdan',
      createdAt: nowStamp.add(const Duration(milliseconds: 50)),
    );

    _serviceDays.insert(0, outRecord);
    _serviceDays.insert(0, inRecord);

    if (continueFollowingDays) {
      final latestManualDate = _serviceDays
          .where((d) => d.clientId == client.id && d.shiftType != 'day_off' && !d.notes.contains('سد إجازة'))
          .map((d) => DateTime(d.date.year, d.date.month, d.date.day))
          .fold<DateTime?>(null, (prev, d) => (prev == null || d.isAfter(prev)) ? d : prev);
      if (latestManualDate == null || !normalizedDate.isBefore(latestManualDate)) {
        final prevAssigned = (client.nurseAssigned ?? '').trim();
        if (prevAssigned.isNotEmpty && !isNurseNameMatch(prevAssigned, cleanIn)) {
          _freezeUnloggedDaysBeforeDate(client, normalizedDate, prevAssigned, client.nurseDailyPrice);
        }
        _clients[clientIdx] = client.copyWith(
          nurseAssigned: cleanIn,
          nurseDailyPrice: incomingFullDailyRate ?? client.nurseDailyPrice,
          updatedAt: DateTime.now(),
        );
        _syncCaregiversWorkingStateFromActiveClients();
      }
    }

    await storageService.saveDeletedIds(_deletedIds);
    await _logAction(
      title: '🔄 تسجيل يوم تبديل مشترك بين ممرضتين',
      description:
          'يوم (${ArabicDateFmt.date.format(normalizedDate)}) للعميل ${client.name}: تسليم ($cleanOut: $outgoingStartTime ← $outgoingEndTime = ${outgoingNursePrice.toStringAsFixed(0)} ج) • استلام ($cleanIn: $incomingStartTime ← $incomingEndTime = ${incomingNursePrice.toStringAsFixed(0)} ج)',
      actionType: 'swap_caregiver',
      metadata: {
        'clientId': client.id,
        'clientName': client.name,
        'oldNurse': cleanOut,
        'newNurse': cleanIn,
        'undo': {
          'kind': 'service_days_diff',
          'addedIds': [outRecord.id, inRecord.id],
          'beforeDays': beforeDays,
        },
      },
    );
    _invalidateDerivedCaches();
    await _persistAndSync();
    notifyListeners();
  }

  /// تسجيل يوم إجازة / بدون خدمة للعميل (0 ج.م على العميل و 0 ج.م للممرضة بدون أن يعيد الحساب التلقائي احتسابه)
  Future<void> markClientDayOff({
    required String clientId,
    required DateTime date,
    String notes = 'إجازة / لم تعمل الحالة في هذا اليوم',
  }) async {
    final clientIdx = _clients.indexWhere((c) => c.id == clientId);
    if (clientIdx == -1) return;
    final client = _clients[clientIdx];
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final beforeDaysOff = _serviceDays
        .where((d) => d.clientId == client.id && _dateKey(d.date) == _dateKey(normalizedDate))
        .map((d) => d.toMap())
        .toList();
    final List<String> addedDayOffIds = [];

    if (isDateInClientContractSchedule(client, normalizedDate)) {
      final dayOff = ServiceDayModel(
        id: 'day_${_uuid.v4().substring(0, 8)}',
        clientId: client.id,
        clientName: client.name,
        date: normalizedDate,
        nurseName: '',
        shiftType: 'day_off',
        clientPrice: 0.0,
        nursePrice: 0.0,
        notes: notes.trim(),
        recordedBy: _currentUser?.username ?? 'zezo',
        createdAt: DateTime.now(),
      );
      final savedOff = _upsertSingleShiftForDate(dayOff);
      addedDayOffIds.add(savedOff.id);
    } else {
      // Outside contractual schedule: simply remove & tombstone any explicit logged shift on that date
      final key = _dateKey(normalizedDate);
      final toRemove = _serviceDays.where((d) => d.clientId == client.id && _dateKey(d.date) == key).toList();
      for (final d in toRemove) {
        if (!_deletedIds.contains(d.id)) {
          _deletedIds.add(d.id);
        }
      }
      _serviceDays.removeWhere((d) => d.clientId == client.id && _dateKey(d.date) == key);
    }

    await storageService.saveDeletedIds(_deletedIds);
    await _logAction(
      title: 'تسجيل يوم إجازة / بدون خدمة',
      description: 'تم تسجيل يوم (${ArabicDateFmt.date.format(normalizedDate)}) بدون خدمة (0 ج.م) للعميل: ${client.name}',
      actionType: 'service_days',
      metadata: {
        'clientId': client.id,
        'date': _dateKey(normalizedDate),
        'undo': {
          'kind': 'service_days_diff',
          'addedIds': addedDayOffIds,
          'beforeDays': beforeDaysOff,
        },
      },
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// إلغاء / حذف يوم خدمة بدون زيادة رصيد العميل (صلاحية أ/ وهدان فقط)
  /// يزيل اليوم من حساب الممرض ويُبقي رصيد العميل ثابتاً بنفس القيمة تماماً بدون زيادته وبدون المساس بالخزينة
  Future<void> cancelServiceDayWithoutIncreasingClientBalance({
    required String clientId,
    required DateTime date,
    String notes = 'إلغاء / حذف يوم خدمة بدون زيادة رصيد العميل (صلاحية الإدارة)',
  }) async {
    final clientIdx = _clients.indexWhere((c) => c.id == clientId);
    if (clientIdx == -1) return;
    final beforeClient = _clients[clientIdx];
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final double oldBalance = getClientBalance(beforeClient);

    // 1) إلغاء اليوم من سجل الأيام وحساب الممرض
    await markClientDayOff(
      clientId: clientId,
      date: normalizedDate,
      notes: notes,
    );

    // 2) قياس الفرق الفعلي في رصيد العميل وتثبيته بالمللي حتى لا يزيد رصيد العميل إطلاقاً
    final idxAfter = _clients.indexWhere((c) => c.id == clientId);
    if (idxAfter == -1) return;
    _invalidateDerivedCaches();
    final afterClient = _clients[idxAfter];
    final double newBalanceBeforeLock = getClientBalance(afterClient);
    final double increaseDelta = newBalanceBeforeLock - oldBalance;

    if (increaseDelta.abs() > 0.01) {
      _clients[idxAfter] = afterClient.copyWith(
        openingBalance: afterClient.openingBalance - increaseDelta,
      );
      await storageService.saveClients(_clients);
      _invalidateDerivedCaches();
    }

    await _logAction(
      title: 'حذف / إلغاء يوم بدون زيادة رصيد العميل (وهدان)',
      description: 'تم إلغاء يوم (${ArabicDateFmt.date.format(normalizedDate)}) للعميل: ${beforeClient.name} مع تثبيت رصيد العميل كما هو (${oldBalance.toStringAsFixed(0)} ج.م بدون زيادة)',
      actionType: 'service_days',
      metadata: {
        'clientId': clientId,
        'date': _dateKey(normalizedDate),
        'preservedBalance': oldBalance,
        'lockedDelta': increaseDelta,
      },
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// إعادة يوم للوضع التلقائي من عقد العميل (حذف التعديل اليدوي أو الإجازة لهذا التاريخ)
  Future<void> revertShiftToContractDefault({
    required String clientId,
    required DateTime date,
  }) async {
    final key = _dateKey(date);
    final toRemove = _serviceDays.where((d) => d.clientId == clientId && _dateKey(d.date) == key).toList();
    if (toRemove.isEmpty) return;
    for (final d in toRemove) {
      if (!_deletedIds.contains(d.id)) {
        _deletedIds.add(d.id);
      }
    }
    _serviceDays.removeWhere((d) => d.clientId == clientId && _dateKey(d.date) == key);
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
    notifyListeners();
  }

  /// تعديل وردية مسجلة / تبديل ممرض أو تعديل أوقات وساعات العمل (مع ضمان عدم التكرار في نفس التاريخ)
  Future<void> updateServiceDay(ServiceDayModel updatedDay) async {
    final cleanNurse = updatedDay.shiftType == 'day_off'
        ? ''
        : getCanonicalNurseName(updatedDay.nurseName.trim());
    final effectiveId = updatedDay.id.startsWith('calc_')
        ? 'day_${_uuid.v4().substring(0, 8)}'
        : updatedDay.id;
    final normalized = updatedDay.copyWith(id: effectiveId, nurseName: cleanNurse);

    final beforeDaysOnUpdate = _serviceDays
        .where((d) => d.id == normalized.id || (d.clientId == normalized.clientId && _dateKey(d.date) == _dateKey(normalized.date)))
        .map((d) => d.toMap())
        .toList();
    final index = _serviceDays.indexWhere((d) => d.id == normalized.id);
    if (index != -1) {
      _serviceDays[index] = normalized;
      // Remove any other duplicate on the exact same client & date
      final key = _dateKey(normalized.date);
      final dups = _serviceDays
          .where((d) => d.id != normalized.id && d.clientId == normalized.clientId && _dateKey(d.date) == key)
          .toList();
      for (final dup in dups) {
        if (!_deletedIds.contains(dup.id)) _deletedIds.add(dup.id);
      }
      _serviceDays.removeWhere(
          (d) => d.id != normalized.id && d.clientId == normalized.clientId && _dateKey(d.date) == key);
    } else {
      _upsertSingleShiftForDate(normalized);
    }
    await storageService.saveDeletedIds(_deletedIds);
    final timeStr = normalized.timeRangeDisplay.isNotEmpty ? ' (${normalized.timeRangeDisplay})' : '';
    await _logAction(
      title: 'تعديل وردية / تبديل ممرض',
      description: 'تم تعديل وردية العميل: ${normalized.clientName} - الممرض: ${normalized.nurseName} - ${normalized.shiftTypeArabic}$timeStr',
      actionType: 'service_days',
      metadata: {
        'clientId': normalized.clientId,
        'nurseName': normalized.nurseName,
        'undo': {
          'kind': 'service_days_diff',
          'addedIds': [normalized.id],
          'beforeDays': beforeDaysOnUpdate,
        },
      },
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// تسجيل يوم خدمة فردي (يستبدل أي سجل سابق لنفس العميل في نفس التاريخ لمنع التكرار المحاسبي)
  Future<void> recordServiceDay({
    required String clientId,
    required DateTime date,
    required String nurseName,
    String shiftType = 'hours12',
    required double clientPrice,
    required double nursePrice,
    String notes = '',
    String? startTime,
    String? endTime,
    double? hoursCount,
    double? checkInLatitude,
    double? checkInLongitude,
    double? checkInAccuracy,
    DateTime? checkInAt,
  }) async {
    final client = _clients.firstWhere((c) => c.id == clientId);
    final cleanNurse = getCanonicalNurseName(
      nurseName.trim().isEmpty ? (client.nurseAssigned ?? 'ممرض') : nurseName.trim(),
    );
    final day = ServiceDayModel(
      id: 'day_${_uuid.v4().substring(0, 8)}',
      clientId: clientId,
      clientName: client.name,
      date: DateTime(date.year, date.month, date.day),
      nurseName: cleanNurse,
      shiftType: shiftType,
      clientPrice: clientPrice,
      nursePrice: nursePrice,
      notes: notes.trim(),
      recordedBy: _currentUser?.username ?? 'wahdan',
      createdAt: DateTime.now(),
      startTime: startTime,
      endTime: endTime,
      hoursCount: hoursCount,
      checkInLatitude: checkInLatitude,
      checkInLongitude: checkInLongitude,
      checkInAccuracy: checkInAccuracy,
      checkInAt: checkInAt,
    );

    final beforeDaysOnRec = _serviceDays
        .where((d) => d.clientId == clientId && _dateKey(d.date) == _dateKey(day.date))
        .map((d) => d.toMap())
        .toList();
    final savedDay = _upsertSingleShiftForDate(day);
    await storageService.saveDeletedIds(_deletedIds);
    final timeStr = savedDay.timeRangeDisplay.isNotEmpty ? ' (${savedDay.timeRangeDisplay})' : '';
    final gpsStr = savedDay.hasGpsCheckIn ? ' [موقع جغرافي مثبت 📍]' : '';
    await _logAction(
      title: 'تسجيل يوم خدمة',
      description: 'تم تسجيل يوم خدمة (${ArabicDateFmt.date.format(date)}) للعميل: ${client.name} - التمريض: ${savedDay.nurseName} - ${savedDay.shiftTypeArabic}$timeStr$gpsStr',
      actionType: 'service_days',
      metadata: {
        'clientId': clientId,
        'clientName': client.name,
        'nurseName': savedDay.nurseName,
        'undo': {
          'kind': 'service_days_diff',
          'addedIds': [savedDay.id],
          'beforeDays': beforeDaysOnRec,
        },
      },
    );
    await _persistAndSync();
  }

  /// إثبات انصراف وتسليم الوردية للممرض مع إحداثيات GPS
  Future<void> recordNurseCheckOut({
    String? serviceDayId,
    String? shiftId,
    String? endTime,
    double? checkOutLatitude,
    double? checkOutLongitude,
    DateTime? checkOutAt,
    double? hoursCount,
    String? notes,
  }) async {
    final targetId = serviceDayId ?? shiftId ?? '';
    final effectiveEndTime = endTime ?? DateFormat('hh:mm a').format(DateTime.now());
    final idx = _serviceDays.indexWhere((d) => d.id == targetId);
    if (idx != -1) {
      final old = _serviceDays[idx];
      final nowDt = checkOutAt ?? DateTime.now();
      double? computedHours = hoursCount;
      if (computedHours == null) {
        if (old.checkInAt != null) {
          final mins = nowDt.difference(old.checkInAt!).inMinutes;
          if (mins >= 15) {
            computedHours = double.parse((mins / 60.0).clamp(0.5, 24.0).toStringAsFixed(1));
          }
        } else if (old.startTime != null && old.startTime!.trim().isNotEmpty) {
          computedHours = double.parse(
            computeDurationHoursFromLabels(old.startTime, effectiveEndTime, fallbackHours: old.fullShiftHours)
                .toStringAsFixed(1),
          );
        }
      }
      _serviceDays[idx] = old.copyWith(
        endTime: effectiveEndTime,
        hoursCount: computedHours ?? old.hoursCount,
        checkOutLatitude: checkOutLatitude,
        checkOutLongitude: checkOutLongitude,
        checkOutAt: nowDt,
        notes: notes != null && notes.trim().isNotEmpty
            ? '${old.notes.isNotEmpty ? "${old.notes} • " : ""}$notes'
            : old.notes,
      );
      // إذا كان هناك ممرضة أخرى استلمت في نفس اليوم (يوم تبديل)، نعيد حساب أجر كل ممرضة بالساعة تلقائياً
      _recalculateHandoverSplitPair(old.clientId, old.date);
      if (checkOutLatitude != null && checkOutLongitude != null) {
        final cgIdx = _caregivers.indexWhere((c) => isNurseNameMatch(c.name, old.nurseName));
        if (cgIdx != -1) {
          _caregivers[cgIdx] = _caregivers[cgIdx].copyWith(
            lastLatitude: checkOutLatitude,
            lastLongitude: checkOutLongitude,
            lastLocationUpdate: nowDt,
            lastLocationSource: 'shift_checkout',
          );
          _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
        }
      }
      final gpsStr = checkOutLatitude != null ? ' [موقع جغرافي مثبت 📍]' : '';
      final elapsedHours = old.checkInAt != null
          ? nowDt.difference(old.checkInAt!).inMinutes / 60.0
          : (computedHours ?? old.hoursCount ?? 0.0);
      final exceeded12h = old.shiftType == 'hours12' && elapsedHours >= 12.0;

      final matchedClient = _clients.where((c) => c.id == old.clientId).firstOrNull;

      // القاعدة الموحدة الذكية: لا يُطلق رادار التسريب لحظة الانصراف مباشرة، بل يُجدول تلقائياً بعد ساعتين (+2 ساعة) من إثبات الانصراف!
      final scheduledRadarAt = nowDt.add(const Duration(hours: 2));
      final radarScheduleText = (matchedClient == null || !matchedClient.isLeakageMonitoringDisabled)
          ? ' • 🛡️ رادار تسريب الحالات سيعمل أوتوماتيك بعد ساعتين (${ArabicDateFmt.time.format(scheduledRadarAt)})'
          : '';

      await _logAction(
        title: exceeded12h
            ? '🏁 إثبات انصراف (بعد 12 ساعة) — جدولة الرادار بعد ساعتين'
            : '🏁 إثبات انصراف مقدم خدمة — جدولة الرادار بعد ساعتين',
        description: 'الممرض: ${old.nurseName} أثبت انصرافه من حالة: ${old.clientName} (${ArabicDateFmt.dateTime.format(nowDt)}${exceeded12h ? ' • مدة ${elapsedHours.toStringAsFixed(1)} ساعة' : ''})$gpsStr$radarScheduleText',
        actionType: 'nurse_checkout',
        metadata: {
          'clientId': old.clientId,
          'clientName': old.clientName,
          'nurseName': old.nurseName,
          'exceeded12h': exceeded12h,
          'radarScheduledAt': scheduledRadarAt.toIso8601String(),
        },
      );
      await _persistAndSync();
      notifyListeners();
    }
  }

  /// إطلاق إنذار رادار تسريب قوي للإدارة عند تجاوز وردية الـ 12 ساعة بدون تسجيل انصراف
  Future<void> reportShift12hOverrun(ServiceDayModel shift) async {
    final nowDt = DateTime.now();
    final overrunTag = 'overrun12h_${shift.id}';
    if (_leakageAlerts.any((a) => a.id == overrunTag)) return;

    final matchedClient = _clients.where((c) => c.id == shift.clientId).firstOrNull;
    if (matchedClient != null && matchedClient.isLeakageMonitoringDisabled) return;
    final matchedCg = findCaregiverByName(shift.nurseName);
    final elapsedHrs = shift.checkInAt != null
        ? nowDt.difference(shift.checkInAt!).inMinutes / 60.0
        : 12.0;

    final alert = LeakageAlertModel(
      id: overrunTag,
      clientId: shift.clientId,
      clientName: shift.clientName,
      clientAddress: matchedClient?.address ?? '',
      clientTerminatedAt: nowDt,
      nurseId: matchedCg?.id ?? shift.nurseName,
      nurseName: shift.nurseName,
      nursePhone: matchedCg?.phone ?? '',
      clientLatitude: shift.checkInLatitude ?? 30.0444,
      clientLongitude: shift.checkInLongitude ?? 31.2357,
      nurseLatitude: matchedCg?.lastLatitude ?? shift.checkInLatitude ?? 30.0444,
      nurseLongitude: matchedCg?.lastLongitude ?? shift.checkInLongitude ?? 31.2357,
      distanceMeters: 0.0,
      detectedAt: nowDt,
      suspicionLevel: 'critical',
      notes: 'تحذير تجاوز وردية 12 ساعة (${elapsedHrs.toStringAsFixed(1)} س) بدون تسجيل انصراف — رادار التسريب نشط',
    );
    _leakageAlerts.insert(0, alert);
    _knownLeakageAlertIds.add(overrunTag);
    await storageService.saveLeakageAlerts(_leakageAlerts);

    await _logAction(
      title: '🚨 تحذير رادار تسريب: تجاوز وردية 12 ساعة',
      description: 'الممرض ${shift.nurseName} عند الحالة ${shift.clientName} تجاوز مدة الـ 12 ساعة (${elapsedHrs.toStringAsFixed(1)} س) دون تسجيل إنهاء الخدمة!',
      actionType: 'leakage_alert',
      metadata: {'clientId': shift.clientId, 'nurseName': shift.nurseName, 'shiftId': shift.id},
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// مزامنة حالة التسكين والفرص الجديدة تلقائياً لكل الكوادر وفق الحالات النشطة الحقيقية:
  /// - أي مقدم خدمة مقيم حالياً في حالة نشطة -> محجوب تلقائياً عن الفرص الجديدة
  /// - بمجرد تبديله وخروجه من الحالة (ولا يعمل بحالة نشطة أخرى) -> تتفتح له الفرص تلقائياً فوراً
  /// - أي مقدم خدمة جديد لم يُسكّن بعد -> مفتوح له الفرص تلقائياً فوراً
  void _syncCaregiversWorkingStateFromActiveClients() {
    for (int i = 0; i < _caregivers.length; i++) {
      final cg = _caregivers[i];
      if (cg.isBlocked || cg.isBlockedOffice) continue;
      final activeCase = getCaregiverActiveAssignedCase(cg.name);
      if (activeCase != null) {
        if (!cg.isCurrentlyWorking || cg.currentClientName != activeCase) {
          _caregivers[i] = cg.copyWith(
            isCurrentlyWorking: true,
            currentClientName: activeCase,
            clearWorkStopDate: true,
          );
        }
      } else {
        if (cg.isCurrentlyWorking || (cg.currentClientName != null && cg.currentClientName!.isNotEmpty)) {
          _caregivers[i] = cg.copyWith(
            isCurrentlyWorking: false,
            clearCurrentClient: true,
          );
        }
      }
    }
    storageService.saveCaregivers(_caregivers);
  }

  /// التحقق الحي المباشر: هل مقدم الخدمة مُسكّن ومقيم حالياً على حالة نشطة؟
  /// (يعتمد على التسكين الفعلي للحالات النشطة فقط، فيفتح الفرص فوراً لحظة التبديل ويحجبها فوراً عن البديل الجديد!)
  String? getCaregiverActiveAssignedCase(String caregiverName) {
    final clean = caregiverName.trim();
    if (clean.isEmpty) return null;
    for (final client in _clients) {
      if (client.status == 'active' &&
          client.id != 'cli_quick_visit' &&
          isNurseNameMatch(client.nurseAssigned, clean)) {
        return client.name;
      }
    }
    return null;
  }

  /// هل الكادر محظور حالياً من رؤية واستلام الفرص الجديدة؟
  /// القاعدة العامة:
  /// 1. أي مقدم خدمة مقيم حالياً عند حالة نشطة -> محجوب أوتوماتيك من الفرص الجديدة.
  /// 2. بمجرد تبديله وخروجه من الحالة -> تتفتح له الفرص أوتوماتيك فوراً، وتُحجب عن البديل الجديد فوراً.
  /// 3. أي مقدم خدمة جديد لم يُسكّن بعد -> مفتوح له الفرص تلقائياً (ولا يُحجب إلا لو اختارت الإدارة حظره يدوياً).
  bool isCaregiverBlockedFromOffers(CaregiverModel cg) {
    if (cg.isBlocked || cg.isBlockedOffice) return true;
    if (cg.offersAccessOverride == false) return true; // حظر يدوي من الإدارة
    if (cg.offersAccessOverride == true) return false; // فتح يدوي استثنائي من الإدارة
    return getCaregiverActiveAssignedCase(cg.name) != null;
  }

  /// سبب حظر/فتح الفرص الجديدة للكادر
  String getCaregiverOffersBlockReason(CaregiverModel cg) {
    if (cg.isBlocked || cg.isBlockedOffice) return 'محظور في البلوك العام';
    if (cg.offersAccessOverride == false) return 'حجب يدوي من الفرص الجديدة بواسطة الإدارة';
    if (cg.offersAccessOverride == true) {
      final activeCase = getCaregiverActiveAssignedCase(cg.name);
      return activeCase != null && activeCase.isNotEmpty
          ? 'مفتوح له الفرص يدوياً من الإدارة (مقيم حالياً مع: $activeCase)'
          : 'مفتوح له الفرص يدوياً من الإدارة';
    }
    final activeCase = getCaregiverActiveAssignedCase(cg.name);
    if (activeCase != null && activeCase.isNotEmpty) {
      return 'حجب تلقائي — مقيم حالياً على حالة نشطة: $activeCase';
    }
    return 'متاح — تظهر له الفرص الجديدة تلقائياً';
  }

  /// هل الممرض المسجل دخوله حالياً محجوب عن الفرص الجديدة؟
  bool get isCurrentNurseBlockedFromOffers {
    final cg = currentNurseCaregiver;
    if (cg == null) return false;
    return isCaregiverBlockedFromOffers(cg);
  }

  /// تحديث تصنيف مقدم الخدمة بسرعة (مرشح / مقدم خدمة جديد / غير مرشح / محظور والعكس) مع الأسباب والملاحظات
  /// متاح لـ أ/ شيماء و أ/ وهدان مباشرة من كارت مقدم الخدمة
  Future<void> updateCaregiverClassification({
    required String caregiverId,
    required String status, // 'new_caregiver' | 'recommended' | 'not_recommended' | 'blocked'
    String reason = '',
    String? notes,
  }) async {
    if (!canManageCaregivers) return;
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx == -1) return;
    final cg = _caregivers[idx];
    final cleanReason = reason.trim();

    // تنظيف الوسوم الاحتياطية القديمة في الملاحظات قبل إضافة الوسم الجديد
    String baseNotes = (notes ?? cg.notes ?? '')
        .replaceAll(RegExp(r'\s*\|\s*(⭐ مرشح|مرشح وموثوق|⚠️ غير مرشح|سبب عدم الترشيح:[^|]*)'), '')
        .replaceAll(RegExp(r'^(⭐ مرشح|مرشح وموثوق|⚠️ غير مرشح|سبب عدم الترشيح:[^|]*)\s*\|\s*'), '')
        .replaceAll(RegExp(r'^(⭐ مرشح|مرشح وموثوق|⚠️ غير مرشح|سبب عدم الترشيح:[^|]*)$'), '')
        .trim();

    bool isRec = false;
    bool isNotRec = false;
    bool isBlk = false;
    String? recNote;
    String? notRecReason;
    String? blkReason;

    if (status == 'recommended') {
      isRec = true;
      recNote = cleanReason.isNotEmpty ? cleanReason : null;
      baseNotes = baseNotes.isEmpty ? '⭐ مرشح' : '$baseNotes | ⭐ مرشح';
    } else if (status == 'not_recommended') {
      isNotRec = true;
      notRecReason = cleanReason.isNotEmpty ? cleanReason : null;
      final tag = cleanReason.isNotEmpty ? '⚠️ غير مرشح | سبب عدم الترشيح: $cleanReason' : '⚠️ غير مرشح';
      baseNotes = baseNotes.isEmpty ? tag : '$baseNotes | $tag';
    } else if (status == 'blocked') {
      isBlk = true;
      blkReason = cleanReason.isNotEmpty ? cleanReason : 'تم الحظر بواسطة الإدارة';
    } else {
      // new_caregiver (عادي / فك الحظر / إلغاء الترشيح أو عدم الترشيح)
      if (cleanReason.isNotEmpty && !baseNotes.contains(cleanReason)) {
        baseNotes = baseNotes.isEmpty ? cleanReason : '$baseNotes | $cleanReason';
      }
    }

    _caregivers[idx] = cg.copyWith(
      isRecommended: isRec,
      recommendationNote: recNote ?? '',
      isNotRecommended: isNotRec,
      notRecommendedReason: notRecReason,
      clearNotRecommendedReason: !isNotRec,
      isBlocked: isBlk,
      blockReason: isBlk ? blkReason : '',
      notes: baseNotes,
      updatedAt: DateTime.now(),
    );

    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    final labelAr = switch (status) {
      'recommended' => 'مرشح وموثوق',
      'not_recommended' => 'غير مرشح',
      'blocked' => 'محظور (البلوك العام)',
      _ => 'مقدم خدمة جديد',
    };
    await _logAction(
      title: 'تغيير تصنيف مقدم خدمة',
      description: 'قام ${_currentUser?.displayName ?? "الإدارة"} بتحويل «${cg.name}» إلى ($labelAr)${cleanReason.isNotEmpty ? ' — السبب: $cleanReason' : ''}',
      actionType: 'caregiver_classification',
      metadata: {
        'caregiverId': caregiverId,
        'status': status,
        'reason': cleanReason,
        'undo': {'kind': 'edit_caregiver', 'before': cg.toMap()},
      },
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// فتح أو غلق الفرص الجديدة لكادر محدد (true=فتح، false=غلق، null=تلقائي)
  Future<void> setCaregiverOffersAccess(String caregiverId, bool? override) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx == -1) return;
    final cg = _caregivers[idx];
    String cleanNotes = (cg.notes ?? '')
        .replaceAll(RegExp(r'\s*\|\s*(حظر الفرص: يدوي|فتح الفرص: يدوي)'), '')
        .replaceAll(RegExp(r'^(حظر الفرص: يدوي|فتح الفرص: يدوي)\s*\|\s*'), '')
        .replaceAll(RegExp(r'^(حظر الفرص: يدوي|فتح الفرص: يدوي)$'), '')
        .trim();
    if (override == false) {
      cleanNotes = cleanNotes.isEmpty ? 'حظر الفرص: يدوي' : '$cleanNotes | حظر الفرص: يدوي';
    } else if (override == true) {
      cleanNotes = cleanNotes.isEmpty ? 'فتح الفرص: يدوي' : '$cleanNotes | فتح الفرص: يدوي';
    }
    _caregivers[idx] = cg.copyWith(
      offersAccessOverride: override,
      clearOffersAccessOverride: override == null,
      notes: cleanNotes,
      updatedAt: DateTime.now(),
    );
    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    await _logAction(
      title: override == false ? 'غلق الفرص الجديدة عن كادر' : 'فتح الفرص الجديدة لكادر',
      description: override == false
          ? 'تم حظر «${cg.name}» من استلام الفرص الجديدة'
          : (override == true
              ? 'تم فتح الفرص الجديدة للكادر «${cg.name}» بواسطة الإدارة'
              : 'تم إعادة «${cg.name}» للوضع التلقائي للفرص الجديدة'),
      actionType: 'caregiver_offers_access',
      metadata: {'caregiverId': caregiverId, 'override': override},
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// تسجيل حزمة أيام خدمة دفعة واحدة (مثلاً 4 أيام أو 5 أيام في الأسبوع مع ممرض معين)
  Future<void> recordBatchServiceDays({
    required String clientId,
    required List<DateTime> dates,
    required String nurseName,
    String shiftType = 'hours12',
    required double clientPrice,
    required double nursePrice,
    String notes = '',
    String? startTime,
    String? endTime,
    double? hoursCount,
  }) async {
    final client = _clients.firstWhere((c) => c.id == clientId);
    final cleanNurse = getCanonicalNurseName(
      nurseName.trim().isEmpty ? (client.nurseAssigned ?? 'ممرض') : nurseName.trim(),
    );
    for (final date in dates) {
      final day = ServiceDayModel(
        id: 'day_${_uuid.v4().substring(0, 8)}',
        clientId: clientId,
        clientName: client.name,
        date: DateTime(date.year, date.month, date.day),
        nurseName: cleanNurse,
        shiftType: shiftType,
        clientPrice: clientPrice,
        nursePrice: nursePrice,
        notes: notes.trim(),
        recordedBy: _currentUser?.username ?? 'wahdan',
        createdAt: DateTime.now(),
        startTime: startTime,
        endTime: endTime,
        hoursCount: hoursCount,
      );

      _upsertSingleShiftForDate(day);
    }
    await storageService.saveDeletedIds(_deletedIds);
    final timeStr = (startTime != null && endTime != null) ? ' (من $startTime إلى $endTime)' : '';
    await _logAction(
      title: 'تسجيل أيام الخدمة',
      description: 'تم تسجيل ${dates.length} يوم خدمة للعميل: ${client.name} - التمريض: ${nurseName.trim()} ($shiftType)$timeStr',
      actionType: 'service_days',
      metadata: {'clientId': clientId, 'clientName': client.name, 'daysCount': dates.length},
    );
    await _persistAndSync();
  }

  /// تفعيل الخدمة الأسبوعي لحالة عميل بأيام محددة مسبقاً وتأكيد أسعار العميل ومقدم الخدمة
  Future<int> activateWeeklyClientService({
    required String clientId,
    required List<DateTime> selectedDates,
    required double clientPrice,
    required double nursePrice,
    required String nurseName,
    String? shiftType,
    String notes = '',
    double? nurseOpeningBalance,
    double? clientOpeningBalance,
  }) async {
    final clientIndex = _clients.indexWhere((c) => c.id == clientId);
    if (clientIndex == -1 || selectedDates.isEmpty) return 0;
    final client = _clients[clientIndex];

    final cleanNurseForWeekly = getCanonicalNurseName(
      nurseName.trim().isEmpty ? (client.nurseAssigned ?? 'ممرض') : nurseName.trim(),
    );
    int createdCount = 0;
    for (final date in selectedDates) {
      final normalizedDate = DateTime(date.year, date.month, date.day);
      final existedBefore = _serviceDays.any((d) => d.clientId == clientId && _dateKey(d.date) == _dateKey(normalizedDate));

      final dayModel = ServiceDayModel(
        id: 'day_${_uuid.v4().substring(0, 8)}',
        clientId: clientId,
        clientName: client.name,
        date: normalizedDate,
        nurseName: cleanNurseForWeekly,
        shiftType: shiftType ?? client.serviceType,
        clientPrice: clientPrice,
        nursePrice: nursePrice,
        notes: notes.trim().isNotEmpty ? notes.trim() : 'تفعيل خدمة أسبوعي',
        recordedBy: _currentUser?.username ?? 'wahdan',
        createdAt: DateTime.now(),
      );

      _upsertSingleShiftForDate(dayModel);
      if (!existedBefore) createdCount++;
    }
    await storageService.saveDeletedIds(_deletedIds);

    // Ensure client status is active and nurse is assigned with confirmed rates
    final effectiveStart = client.startDate ?? selectedDates.first;
    final hasStaleInvertedEnd = client.endDate != null && client.endDate!.isBefore(effectiveStart);
    final updatedClient = client.copyWith(
      status: 'active',
      nurseAssigned: nurseName.trim().isNotEmpty ? nurseName.trim() : client.nurseAssigned,
      dailyPrice: clientPrice,
      nurseDailyPrice: nursePrice,
      startDate: effectiveStart,
      clearEndDate: hasStaleInvertedEnd,
      openingBalance: clientOpeningBalance ?? client.openingBalance,
    );
    _clients[clientIndex] = updatedClient;

    // Update Caregiver status & opening balance if specified
    final cleanNurse = nurseName.trim().isNotEmpty ? nurseName.trim() : (client.nurseAssigned ?? '');
    if (cleanNurse.isNotEmpty) {
      final cgIdx = _caregivers.indexWhere((cg) => isNurseNameMatch(cg.name, cleanNurse));
      if (cgIdx != -1) {
        final targetCg = _caregivers[cgIdx];
        final newCgBalance = nurseOpeningBalance ?? targetCg.openingBalance;
        _caregivers[cgIdx] = targetCg.copyWith(
          isCurrentlyWorking: true,
          currentClientName: client.name,
          openingBalance: newCgBalance,
        );
      } else {
        final newCode = generateNextCaregiverCode();
        final newCg = CaregiverModel(
          id: 'cg_${DateTime.now().millisecondsSinceEpoch}',
          name: cleanNurse,
          code: newCode,
          phone: '',
          dailyPrice: nursePrice > 0 ? nursePrice : 0.0,
          isCurrentlyWorking: true,
          currentClientName: client.name,
          openingBalance: nurseOpeningBalance ?? 0.0,
          createdBy: _currentUser?.username ?? 'wahdan',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        _caregivers.add(newCg);
      }
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    }

    await storageService.saveClients(_clients);
    await storageService.saveServiceDays(_serviceDays);

    await _logAction(
      title: 'تفعيل الخدمة الأسبوعي للعميل',
      description: 'تم تفعيل ${selectedDates.length} ورديات أسبوعية للعميل ${client.name} مع التمريض: $nurseName (سعر العميل: $clientPrice ج.م | يومية التمريض: $nursePrice ج.م)',
      actionType: 'activate_weekly_service',
      metadata: {
        'clientId': clientId,
        'clientName': client.name,
        'datesCount': selectedDates.length,
        'newShiftsCount': createdCount,
        'nurseName': nurseName,
        'nurseOpeningBalance': nurseOpeningBalance,
      },
    );

    await _persistAndSync();
    notifyListeners();
    return selectedDates.length;
  }

  /// حذف يوم خدمة محدد
  /// [markAsDayOff] = true (الافتراضي الآمن): يُسجّل اليوم كـ إجازة/ملغي (0 ج.م) لزيادة رصيد العميل وخصم يومية الممرض بدون أن يعيد العقد احتسابه تلقائياً.
  /// [markAsDayOff] = false: يحذف السجل اليدوي فقط ويعود اليوم للحساب التلقائي للعقد دون زيادة الرصيد.
  Future<void> deleteServiceDay(String dayId, {bool markAsDayOff = true}) async {
    ServiceDayModel? targetDay;
    for (final d in _serviceDays) {
      if (d.id == dayId) {
        targetDay = d;
        break;
      }
    }

    if (markAsDayOff && targetDay != null) {
      await markClientDayOff(
        clientId: targetDay.clientId,
        date: targetDay.date,
        notes:
            'إلغاء وحذف يوم خدمة (رد ${targetDay.clientPrice.toStringAsFixed(0)} ج.م لرصيد العميل وخصم ${targetDay.nursePrice.toStringAsFixed(0)} ج.م من ${targetDay.nurseName})',
      );
      return;
    }

    final targetClient = targetDay?.clientName ?? 'عميل';
    final targetNurse = targetDay?.nurseName ?? '';
    final dateStr = targetDay != null ? ArabicDateFmt.date.format(targetDay.date) : '';
    if (!_deletedIds.contains(dayId)) {
      _deletedIds.add(dayId);
    }
    _serviceDays.removeWhere((d) => d.id == dayId);
    await _logAction(
      title: 'حذف التعديل اليدوي ليوم خدمة',
      description:
          'تم حذف السجل اليدوي ليوم $dateStr للعميل: $targetClient (التمريض: $targetNurse) وإرجاعه للحساب التلقائي للعقد',
      actionType: 'service_days',
      metadata: {
        if (targetDay != null)
          'undo': {
            'kind': 'service_days_diff',
            'addedIds': const <String>[],
            'beforeDays': [targetDay.toMap()],
          },
      },
    );
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
    notifyListeners();
  }

  // --- Payment Actions ---

  /// تسجيل دفعة نقدية أو تحويل من العميل مع تحديد مكان التحصيل (محفظة أم بنك أم كاش)
  Future<void> recordPayment({
    required String clientId,
    required double amount,
    required DateTime paymentDate,
    String paymentChannel = 'wallet', // 'wallet' (محفظة), 'bank' (بنك), 'cash' (كاش)
    String notes = '',
  }) async {
    final client = _clients.firstWhere((c) => c.id == clientId);
    final double balanceBefore = getClientBalance(client);
    final newPayment = PaymentModel(
      id: 'pay_${_uuid.v4().substring(0, 8)}',
      clientId: clientId,
      clientName: client.name,
      amount: amount,
      paymentDate: paymentDate,
      paymentChannel: paymentChannel,
      paymentMethod: paymentChannel == 'cash' ? 'cash' : 'transfer',
      notes: notes.trim(),
      receivedBy: _currentUser?.username ?? 'zezo',
      createdAt: DateTime.now(),
    );

    _payments.insert(0, newPayment);
    await _logAction(
      title: 'تسجيل تحصيل نقدية',
      description: 'تم تحصيل مبلغ ${amount.toStringAsFixed(0)} ج.م من العميل: ${client.name} (${_getChannelArabic(paymentChannel)})',
      actionType: 'payment',
      metadata: {
        'clientId': clientId,
        'clientName': client.name,
        'paymentId': newPayment.id,
        'amount': amount,
        'undo': {'kind': 'add_payment', 'id': newPayment.id},
      },
    );
    await _persistAndSync();

    // إرسال تلقائي فوري إلى جروب واتساب «حسابات Elite» بالحركة المالية
    final double balanceAfter = getClientBalance(client);
    unawaited(_sendClientFinancialAutoReportToAccountsGroup(
      client: client,
      balanceBefore: balanceBefore,
      operationTitle: 'استلام دفعة مالية (${_getChannelArabic(paymentChannel)})',
      operationAmount: amount,
      balanceAfter: balanceAfter,
      eventDate: paymentDate,
      notes: notes.trim(),
    ));
  }

  Future<void> updatePayment({
    required String paymentId,
    required double amount,
    required DateTime paymentDate,
    required String paymentChannel,
    required String notes,
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    final idx = _payments.indexWhere((p) => p.id == paymentId);
    if (idx == -1) return;
    final old = _payments[idx];
    final updated = PaymentModel(
      id: old.id,
      clientId: old.clientId,
      clientName: old.clientName,
      amount: amount,
      paymentDate: paymentDate,
      paymentChannel: paymentChannel,
      paymentMethod: paymentChannel == 'cash' ? 'cash' : 'transfer',
      notes: notes.trim(),
      receivedBy: old.receivedBy,
      createdAt: old.createdAt,
    );
    _payments[idx] = updated;
    await _logAction(
      title: 'تعديل حركة وارد خزينة',
      description:
          'تم تعديل دفعة العميل ${old.clientName} من ${old.amount.toStringAsFixed(0)} ج.م (${_getChannelArabic(old.paymentChannel)}) إلى ${amount.toStringAsFixed(0)} ج.م (${_getChannelArabic(paymentChannel)})',
      actionType: 'edit_payment',
      metadata: {
        'paymentId': paymentId,
        'oldAmount': old.amount,
        'newAmount': amount,
        'undo': {'kind': 'edit_payment', 'before': old.toMap()},
      },
    );
    await _persistAndSync();
  }

  Future<void> deletePayment(String paymentId) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    String targetClient = 'عميل';
    double targetAmount = 0.0;
    Map<String, dynamic>? beforePaymentMap;
    for (final p in _payments) {
      if (p.id == paymentId) {
        targetClient = p.clientName;
        targetAmount = p.amount;
        beforePaymentMap = p.toMap();
        break;
      }
    }
    if (!_deletedIds.contains(paymentId)) {
      _deletedIds.add(paymentId);
    }
    _payments.removeWhere((p) => p.id == paymentId);
    await _logAction(
      title: 'حذف دفعة نقدية',
      description: 'تم حذف دفعة بقيمة ${targetAmount.toStringAsFixed(0)} ج.م للعميل: $targetClient',
      actionType: 'delete_payment',
      metadata: {
        'paymentId': paymentId,
        'amount': targetAmount,
        if (beforePaymentMap != null)
          'undo': {'kind': 'delete_payment', 'before': beforePaymentMap},
      },
    );
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
  }

  // --- Expense Actions ---

  /// تسجيل مصروف للشركة مع تحديد وسيلة الصرف (محفظة أم بنك أم كاش)
  Future<void> recordExpense({
    required String title,
    required String category,
    required double amount,
    required DateTime expenseDate,
    String paymentChannel = 'cash', // 'cash', 'wallet', 'bank'
    String notes = '',
    String? relatedClientId,
  }) async {
    final newExpense = ExpenseModel(
      id: 'exp_${_uuid.v4().substring(0, 8)}',
      title: title.trim(),
      category: category,
      amount: amount,
      expenseDate: expenseDate,
      paymentChannel: paymentChannel,
      notes: notes.trim(),
      recordedBy: _currentUser?.username ?? 'zezo',
      relatedClientId: relatedClientId,
      createdAt: DateTime.now(),
    );

    _expenses.insert(0, newExpense);
    await _logAction(
      title: 'تسجيل مصروف جديد',
      description: 'تم تسجيل مصروف: ${title.trim()} بقيمة ${amount.toStringAsFixed(0)} ج.م (${_getChannelArabic(paymentChannel)})',
      actionType: 'expense',
      metadata: {
        'expenseId': newExpense.id,
        'amount': amount,
        'title': title,
        'undo': {'kind': 'add_expense', 'id': newExpense.id},
      },
    );
    await _persistAndSync();
  }

  Future<void> updateExpense({
    required String expenseId,
    required String title,
    required String category,
    required double amount,
    required DateTime expenseDate,
    required String paymentChannel,
    required String notes,
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    final idx = _expenses.indexWhere((e) => e.id == expenseId);
    if (idx == -1) return;
    final old = _expenses[idx];
    Map<String, dynamic>? beforeLinkedNtr;
    Map<String, dynamic>? beforeLinkedLoan;
    final bool isPartnerSettlement = old.category.toLowerCase().trim() == 'partner_settlement';
    // Protect partner settlement split math: keep amount fixed when editing a settlement expense
    final double finalAmount = isPartnerSettlement ? old.amount : amount;
    final String finalCategory = isPartnerSettlement ? old.category : category;

    final updated = ExpenseModel(
      id: old.id,
      title: title.trim().isEmpty ? old.title : title.trim(),
      category: finalCategory,
      amount: finalAmount,
      expenseDate: expenseDate,
      paymentChannel: paymentChannel,
      notes: notes.trim(),
      recordedBy: old.recordedBy,
      relatedClientId: old.relatedClientId,
      createdAt: old.createdAt,
    );
    _expenses[idx] = updated;

    // Keep linked nurse transaction or partner loan 100% synchronized!
    if (expenseId.startsWith('exp_')) {
      final suffix = expenseId.substring(4);
      final oldCat = old.category.toLowerCase().trim();
      if (oldCat == 'nurse_advance' || oldCat == 'nurse_dues') {
        final ntrId = 'ntr_$suffix';
        final nIdx = _nurseTransactions.indexWhere((t) => t.id == ntrId);
        if (nIdx != -1) {
          final oldNtr = _nurseTransactions[nIdx];
          beforeLinkedNtr = oldNtr.toMap();
          _nurseTransactions[nIdx] = NurseTransactionModel(
            id: oldNtr.id,
            nurseName: oldNtr.nurseName,
            amount: finalAmount,
            date: expenseDate,
            type: oldNtr.type,
            paymentChannel: paymentChannel,
            notes: notes.trim().isNotEmpty ? notes.trim() : oldNtr.notes,
            recordedBy: oldNtr.recordedBy,
            clientId: oldNtr.clientId,
            clientName: oldNtr.clientName,
            createdAt: oldNtr.createdAt,
          );
        }
      } else if (oldCat == 'partner_loan') {
        final loanId = 'loan_$suffix';
        final lIdx = _partnerLoans.indexWhere((l) => l.id == loanId);
        if (lIdx != -1) {
          final oldLoan = _partnerLoans[lIdx];
          beforeLinkedLoan = oldLoan.toMap();
          final safePaid = oldLoan.paidAmount.clamp(0.0, finalAmount);
          final double newMonthly = oldLoan.installmentMonths > 1
              ? (finalAmount / oldLoan.installmentMonths)
              : finalAmount;
          _partnerLoans[lIdx] = PartnerLoanModel(
            id: oldLoan.id,
            partnerUsername: oldLoan.partnerUsername,
            partnerName: oldLoan.partnerName,
            totalAmount: finalAmount,
            date: expenseDate,
            repaymentType: oldLoan.repaymentType,
            installmentMonths: oldLoan.installmentMonths,
            monthlyDeduction: newMonthly,
            paidAmount: safePaid,
            paymentChannel: paymentChannel,
            notes: notes.trim().isNotEmpty ? notes.trim() : oldLoan.notes,
            recordedBy: oldLoan.recordedBy,
            createdAt: oldLoan.createdAt,
          );
        }
      }
    }

    await _logAction(
      title: 'تعديل حركة منصرف خزينة',
      description:
          'تم تعديل مصروف «${old.title}» من ${old.amount.toStringAsFixed(0)} ج.م (${_getChannelArabic(old.paymentChannel)}) إلى ${finalAmount.toStringAsFixed(0)} ج.م (${_getChannelArabic(paymentChannel)})',
      actionType: 'edit_expense',
      metadata: {
        'expenseId': expenseId,
        'oldAmount': old.amount,
        'newAmount': finalAmount,
        'undo': {
          'kind': 'edit_expense',
          'before': old.toMap(),
          if (beforeLinkedNtr != null) 'beforeNurseTx': beforeLinkedNtr,
          if (beforeLinkedLoan != null) 'beforePartnerLoan': beforeLinkedLoan,
        },
      },
    );
    await _persistAndSync();
  }

  Future<void> deleteExpense(String expenseId) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    String targetTitle = 'مصروف';
    double targetAmount = 0.0;
    String targetCategory = '';
    Map<String, dynamic>? beforeExpMap;
    Map<String, dynamic>? beforeLinkedNtr;
    Map<String, dynamic>? beforeLinkedLoan;
    for (final e in _expenses) {
      if (e.id == expenseId) {
        targetTitle = e.title;
        targetAmount = e.amount;
        targetCategory = e.category.toLowerCase().trim();
        beforeExpMap = e.toMap();
        break;
      }
    }
    if (!_deletedIds.contains(expenseId)) {
      _deletedIds.add(expenseId);
    }
    _expenses.removeWhere((e) => e.id == expenseId);

    // إذا كان المصروف مرتبطاً بمعاملة ممرض أو سلفة شريك، نحذف السجل المرتبط أيضاً للحفاظ على تطابق الحسابات
    if (expenseId.startsWith('exp_')) {
      final suffix = expenseId.substring(4);
      if (targetCategory == 'nurse_advance' || targetCategory == 'nurse_dues') {
        final ntrId = 'ntr_$suffix';
        final existingNtr = _nurseTransactions.where((t) => t.id == ntrId).firstOrNull;
        if (existingNtr != null) {
          beforeLinkedNtr = existingNtr.toMap();
          _nurseTransactions.removeWhere((t) => t.id == ntrId);
          if (!_deletedIds.contains(ntrId)) _deletedIds.add(ntrId);
        }
      } else if (targetCategory == 'partner_loan') {
        final loanId = 'loan_$suffix';
        final existingLoan = _partnerLoans.where((l) => l.id == loanId).firstOrNull;
        if (existingLoan != null) {
          beforeLinkedLoan = existingLoan.toMap();
          _partnerLoans.removeWhere((l) => l.id == loanId);
          if (!_deletedIds.contains(loanId)) _deletedIds.add(loanId);
        }
      } else if (targetCategory == 'partner_settlement') {
        final settleId = 'settle_$suffix';
        final matchingSettle = _partnerSettlements.where((s) => s.id == settleId).firstOrNull;
        if (matchingSettle != null) {
          // Reverse loan deductions applied during that settlement
          _reverseLoanRepayment('wahdan', matchingSettle.wahdanLoanDeduction);
          _reverseLoanRepayment('shimaa', matchingSettle.shimaaLoanDeduction);
          _reverseLoanRepayment('zezo', matchingSettle.zezoLoanDeduction);
          _partnerSettlements.removeWhere((s) => s.id == settleId);
          if (!_deletedIds.contains(settleId)) _deletedIds.add(settleId);
        }
      }
    }

    await _logAction(
      title: 'حذف مصروف',
      description: 'تم حذف مصروف: $targetTitle بقيمة ${targetAmount.toStringAsFixed(0)} ج.م',
      actionType: 'delete_expense',
      metadata: {
        'expenseId': expenseId,
        'amount': targetAmount,
        if (beforeExpMap != null && targetCategory != 'partner_settlement')
          'undo': {
            'kind': 'delete_expense',
            'before': beforeExpMap,
            if (beforeLinkedNtr != null) 'beforeNurseTx': beforeLinkedNtr,
            if (beforeLinkedLoan != null) 'beforePartnerLoan': beforeLinkedLoan,
          },
      },
    );
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
  }

  // --- User & Permissions Management (wahdan only) ---

  Future<void> updateUserPermissions(String userId, UserPermissions newPermissions) async {
    if (!canManagePermissions) return;
    final index = _users.indexWhere((u) => u.id == userId);
    if (index != -1) {
      _users[index] = _users[index].copyWith(permissions: newPermissions);
      if (_currentUser?.id == userId) {
        _currentUser = _users[index];
      }
      await storageService.saveUsers(_users);
      await _logAction(
        title: 'تعديل صلاحيات مستخدم',
        description: 'تم تعديل صلاحيات المستخدم: ${_users[index].displayName}',
        actionType: 'user_permissions',
      );
      await _persistAndSync();
      notifyListeners();
    }
  }

  Future<void> updateUserDetails({
    required String userId,
    required String displayName,
    required String roleTitle,
  }) async {
    if (!canManagePermissions) return;
    final index = _users.indexWhere((u) => u.id == userId);
    if (index != -1) {
      _users[index].displayName = displayName.trim();
      _users[index].roleTitle = roleTitle.trim();
      if (_currentUser?.id == userId) {
        _currentUser = _users[index];
      }
      await storageService.saveUsers(_users);
      await _logAction(
        title: 'تعديل بيانات مستخدم',
        description: 'تم تعديل بيانات المستخدم: ${displayName.trim()} (${roleTitle.trim()})',
        actionType: 'user_permissions',
      );
      await cloudSyncService.pushData(
        clients: _clients,
        payments: _payments,
        expenses: _expenses,
        serviceDays: _serviceDays,
        users: _users,
        notifications: _notifications,
        deletedIds: _deletedIds,
        openingBalances: _openingBalances,
        establishmentDebt: _establishmentDebt,
        financialSettings: _financialSettings,
        duesRequests: _duesRequests,
        dispatchInvitations: _dispatchInvitations,
      );
      notifyListeners();
    }
  }

  // --- Real-time Audible Notifications & Activity Logging ---

  bool _isHighPriorityNurseEvent(AppNotificationModel notif) {
    final t = notif.actionType.toLowerCase();
    return t == 'nurse_login' ||
        t == 'nurse_checkin' ||
        t == 'shift_attendance' ||
        notif.title.contains('دخول مقدم خدمة') ||
        notif.title.contains('إثبات حضور');
  }

  void _triggerRemoteNotificationAlert(AppNotificationModel notif) {
    final isNursePriority = _isHighPriorityNurseEvent(notif);
    // إشعارات دخول وحضور مقدمي الخدمة تخص طقم الإدارة فقط (وهدان / زيزو / شيماء)
    if (isNursePriority && isNurse) return;

    if (_soundAlertsEnabled || isNursePriority) {
      SoundService.showOsNotification(
        title: isNursePriority ? '📣 ${notif.title}' : '🔔 ${notif.title}',
        body: notif.description,
        tag: 'eg-notif-${notif.id}',
        soundType: isNursePriority ? 'nurse_checkin_loud' : 'general',
      );
      SoundService.setAppBadge(_unreadNotificationCount + _unreadChatCount);
    }

    final messenger = scaffoldMessengerKey.currentState;
    if (messenger != null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isNursePriority ? const Color(0xFF065F46) : const Color(0xFF0A2540),
          elevation: 12,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: isNursePriority ? const Color(0xFFFBBF24) : const Color(0xFF00D09C), width: isNursePriority ? 2.2 : 1.5),
          ),
          duration: Duration(seconds: isNursePriority ? 10 : 6),
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D09C).withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.notifications_active,
                    color: Color(0xFF00D09C),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              notif.title,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              notif.userName,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF00D09C),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        notif.description,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          color: Color(0xFFE2E8F0),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  Future<void> _logAction({
    required String title,
    required String description,
    required String actionType,
    Map<String, dynamic>? metadata,
  }) async {
    final notif = AppNotificationModel(
      id: 'ntf_${_uuid.v4().substring(0, 8)}',
      title: title,
      description: description,
      actionType: actionType,
      userId: _currentUser?.id ?? 'usr_anonymous',
      userName: _currentUser?.displayName ?? _currentUser?.username ?? 'مستخدم',
      userRole: _currentUser?.roleTitle ?? '',
      timestamp: DateTime.now(),
      metadata: metadata,
    );

    _notifications.insert(0, notif);
    if (_notifications.length > 250) {
      _notifications = _notifications.sublist(0, 250);
    }
    _knownNotificationIds.add(notif.id);
    await storageService.saveNotifications(_notifications);
  }

  // =========================================================================
  // --- محرك التراجع وإعادة الشيء لأصله + إرسال ملخص اليوم (حصري لـ أ/ وهدان) ---
  // =========================================================================

  /// هل يمكن إلغاء هذه الحركة وإعادة الشيء لأصله بدقة؟
  bool canRevertAction(AppNotificationModel notif) {
    if (!isManager) return false;
    final meta = notif.metadata;
    if (meta == null) return false;
    if (meta['reverted'] == true) return false;
    final undo = meta['undo'];
    if (undo is Map && undo['kind'] != null) return true;
    // Fallback for recent pre-v67 additions that recorded entity IDs directly
    if (notif.actionType == 'payment' && meta['paymentId'] != null) return true;
    if (notif.actionType == 'expense' && meta['expenseId'] != null) return true;
    if (notif.actionType == 'add_client' && meta['clientId'] != null) return true;
    if (notif.actionType == 'add_caregiver' && meta['caregiverId'] != null) return true;
    return false;
  }

  /// تنفيذ إلغاء أي عمل أو إضافة وإعادة الشيء لأصله بالكامل مع المزامنة اللحظية (أ/ وهدان فقط)
  Future<({bool success, String message})> revertLoggedAction(String notificationId) async {
    if (!isManager) {
      return (success: false, message: 'هذه الصلاحية حصرية لـ أ/ وهدان (المدير العام) فقط.');
    }
    final nIdx = _notifications.indexWhere((n) => n.id == notificationId);
    if (nIdx == -1) {
      return (success: false, message: 'لم يتم العثور على الحركة المطلوبة في السجل.');
    }
    final notif = _notifications[nIdx];
    final meta = notif.metadata != null ? Map<String, dynamic>.from(notif.metadata!) : <String, dynamic>{};
    if (meta['reverted'] == true) {
      return (success: false, message: 'تم إلغاء هذه الحركة وإعادتها لأصلها مسبقاً.');
    }

    final rawUndo = meta['undo'];
    final Map<String, dynamic>? undo = rawUndo is Map ? Map<String, dynamic>.from(rawUndo) : null;
    final String kind = undo?['kind']?.toString() ?? '';

    void markDeleted(String id) {
      if (id.isNotEmpty && !_deletedIds.contains(id)) _deletedIds.add(id);
    }

    void unmarkDeleted(String id) {
      if (id.isNotEmpty) _deletedIds.remove(id);
    }

    String summaryMsg = 'تم إلغاء الحركة وإعادة البيانات لأصلها بنجاح.';

    try {
      if (kind == 'add_payment' || (kind.isEmpty && notif.actionType == 'payment' && meta['paymentId'] != null)) {
        final id = (undo?['id'] ?? meta['paymentId']).toString();
        _payments.removeWhere((p) => p.id == id);
        markDeleted(id);
        summaryMsg = 'تم حذف الدفعة المضافة وإعادة رصيد الخزينة والعميل لأصله.';
      } else if (kind == 'edit_payment' || kind == 'delete_payment') {
        final beforeMap = Map<String, dynamic>.from(undo!['before'] as Map);
        final restored = PaymentModel.fromMap(beforeMap);
        unmarkDeleted(restored.id);
        final idx = _payments.indexWhere((p) => p.id == restored.id);
        if (idx != -1) {
          _payments[idx] = restored;
        } else {
          _payments.insert(0, restored);
        }
        summaryMsg = kind == 'delete_payment'
            ? 'تم استرجاع الدفعة المحذوفة (${restored.amount.toStringAsFixed(0)} ج.م) لأصلها.'
            : 'تم إرجاع الدفعة لقيمتها وبياناتها الأصلية (${restored.amount.toStringAsFixed(0)} ج.م).';
      } else if (kind == 'add_expense' || (kind.isEmpty && notif.actionType == 'expense' && meta['expenseId'] != null)) {
        final id = (undo?['id'] ?? meta['expenseId']).toString();
        _expenses.removeWhere((e) => e.id == id);
        markDeleted(id);
        summaryMsg = 'تم حذف المصروف المضاف وإعادة رصيد الخزينة لأصله.';
      } else if (kind == 'edit_expense' || kind == 'delete_expense') {
        final beforeMap = Map<String, dynamic>.from(undo!['before'] as Map);
        final restored = ExpenseModel.fromMap(beforeMap);
        unmarkDeleted(restored.id);
        final idx = _expenses.indexWhere((e) => e.id == restored.id);
        if (idx != -1) {
          _expenses[idx] = restored;
        } else {
          _expenses.insert(0, restored);
        }
        if (undo['beforeNurseTx'] is Map) {
          final ntr = NurseTransactionModel.fromMap(Map<String, dynamic>.from(undo['beforeNurseTx'] as Map));
          unmarkDeleted(ntr.id);
          final nti = _nurseTransactions.indexWhere((t) => t.id == ntr.id);
          if (nti != -1) {
            _nurseTransactions[nti] = ntr;
          } else {
            _nurseTransactions.insert(0, ntr);
          }
        }
        if (undo['beforePartnerLoan'] is Map) {
          final loan = PartnerLoanModel.fromMap(Map<String, dynamic>.from(undo['beforePartnerLoan'] as Map));
          unmarkDeleted(loan.id);
          final li = _partnerLoans.indexWhere((l) => l.id == loan.id);
          if (li != -1) {
            _partnerLoans[li] = loan;
          } else {
            _partnerLoans.insert(0, loan);
          }
        }
        summaryMsg = 'تم إعادة المصروف والقيود المرتبطة به لأصلها (${restored.amount.toStringAsFixed(0)} ج.م).';
      } else if (kind == 'add_nurse_tx') {
        final id = undo!['id'].toString();
        final expId = undo['expenseId']?.toString() ?? '';
        _nurseTransactions.removeWhere((t) => t.id == id);
        markDeleted(id);
        if (expId.isNotEmpty) {
          _expenses.removeWhere((e) => e.id == expId);
          markDeleted(expId);
        }
        summaryMsg = 'تم إلغاء معاملة التمريض المضافة وإعادة رصيد الممرض والخزينة لأصله.';
      } else if (kind == 'edit_nurse_tx' || kind == 'delete_nurse_tx') {
        final ntr = NurseTransactionModel.fromMap(Map<String, dynamic>.from(undo!['before'] as Map));
        unmarkDeleted(ntr.id);
        final idx = _nurseTransactions.indexWhere((t) => t.id == ntr.id);
        if (idx != -1) {
          _nurseTransactions[idx] = ntr;
        } else {
          _nurseTransactions.insert(0, ntr);
        }
        if (undo['beforeExpense'] is Map) {
          final exp = ExpenseModel.fromMap(Map<String, dynamic>.from(undo['beforeExpense'] as Map));
          unmarkDeleted(exp.id);
          final ei = _expenses.indexWhere((e) => e.id == exp.id);
          if (ei != -1) {
            _expenses[ei] = exp;
          } else {
            _expenses.insert(0, exp);
          }
        }
        summaryMsg = 'تم إعادة معاملة التمريض (${ntr.nurseName} - ${ntr.amount.toStringAsFixed(0)} ج.م) لأصلها.';
      } else if (kind == 'add_partner_loan') {
        final id = undo!['id'].toString();
        final expId = undo['expenseId']?.toString() ?? '';
        _partnerLoans.removeWhere((l) => l.id == id);
        markDeleted(id);
        if (expId.isNotEmpty) {
          _expenses.removeWhere((e) => e.id == expId);
          markDeleted(expId);
        }
        summaryMsg = 'تم حذف سلفة الشريك المضافة وإعادة الخزينة لأصلها.';
      } else if (kind == 'delete_partner_loan') {
        final loan = PartnerLoanModel.fromMap(Map<String, dynamic>.from(undo!['before'] as Map));
        unmarkDeleted(loan.id);
        final idx = _partnerLoans.indexWhere((l) => l.id == loan.id);
        if (idx != -1) {
          _partnerLoans[idx] = loan;
        } else {
          _partnerLoans.insert(0, loan);
        }
        if (undo['beforeExpense'] is Map) {
          final exp = ExpenseModel.fromMap(Map<String, dynamic>.from(undo['beforeExpense'] as Map));
          unmarkDeleted(exp.id);
          final ei = _expenses.indexWhere((e) => e.id == exp.id);
          if (ei != -1) {
            _expenses[ei] = exp;
          } else {
            _expenses.insert(0, exp);
          }
        }
        summaryMsg = 'تم استرجاع سلفة الشريك (${loan.partnerName}) لأصلها.';
      } else if (kind == 'add_client' || (kind.isEmpty && notif.actionType == 'add_client' && meta['clientId'] != null)) {
        final id = (undo?['id'] ?? meta['clientId']).toString();
        _clients.removeWhere((c) => c.id == id);
        markDeleted(id);
        summaryMsg = 'تم حذف العميل المضاف وإعادة قائمة العملاء لأصلها.';
      } else if (kind == 'edit_client') {
        final beforeClient = ClientModel.fromMap(Map<String, dynamic>.from(undo!['before'] as Map))
            .copyWith(updatedAt: DateTime.now());
        unmarkDeleted(beforeClient.id);
        final idx = _clients.indexWhere((c) => c.id == beforeClient.id);
        if (idx != -1) {
          _clients[idx] = beforeClient;
        } else {
          _clients.insert(0, beforeClient);
        }
        summaryMsg = 'تم إرجاع بيانات وأسعار وحالة العميل «${beforeClient.name}» لأصلها بالضبط.';
      } else if (kind == 'delete_client') {
        final restoredClient = ClientModel.fromMap(Map<String, dynamic>.from(undo!['before'] as Map))
            .copyWith(updatedAt: DateTime.now());
        unmarkDeleted(restoredClient.id);
        if (!_clients.any((c) => c.id == restoredClient.id)) {
          _clients.insert(0, restoredClient);
        }
        if (undo['beforePayments'] is List) {
          for (final item in (undo['beforePayments'] as List)) {
            final p = PaymentModel.fromMap(Map<String, dynamic>.from(item as Map));
            unmarkDeleted(p.id);
            if (!_payments.any((x) => x.id == p.id)) _payments.add(p);
          }
        }
        if (undo['beforeServiceDays'] is List) {
          for (final item in (undo['beforeServiceDays'] as List)) {
            final d = ServiceDayModel.fromMap(Map<String, dynamic>.from(item as Map));
            unmarkDeleted(d.id);
            if (!_serviceDays.any((x) => x.id == d.id)) _serviceDays.add(d);
          }
        }
        summaryMsg = 'تم استرجاع العميل المحذوف «${restoredClient.name}» مع كل دفعاته ووردياته لأصلها.';
      } else if (kind == 'client_and_shifts') {
        if (undo!['beforeClient'] is Map) {
          final restoredClient = ClientModel.fromMap(Map<String, dynamic>.from(undo['beforeClient'] as Map))
              .copyWith(updatedAt: DateTime.now());
          unmarkDeleted(restoredClient.id);
          final ci = _clients.indexWhere((c) => c.id == restoredClient.id);
          if (ci != -1) {
            _clients[ci] = restoredClient;
          } else {
            _clients.insert(0, restoredClient);
          }
        }
        if (undo['addedServiceDayIds'] is List) {
          for (final rawId in (undo['addedServiceDayIds'] as List)) {
            final did = rawId.toString();
            _serviceDays.removeWhere((d) => d.id == did);
            markDeleted(did);
          }
        }
        if (undo['beforeServiceDays'] is List) {
          for (final item in (undo['beforeServiceDays'] as List)) {
            final d = ServiceDayModel.fromMap(Map<String, dynamic>.from(item as Map));
            unmarkDeleted(d.id);
            final di = _serviceDays.indexWhere((x) => x.id == d.id);
            if (di != -1) {
              _serviceDays[di] = d;
            } else {
              _serviceDays.add(d);
            }
          }
        }
        if (undo['beforeCaregivers'] is List) {
          for (final item in (undo['beforeCaregivers'] as List)) {
            final cg = CaregiverModel.fromMap(Map<String, dynamic>.from(item as Map))
                .copyWith(updatedAt: DateTime.now());
            unmarkDeleted(cg.id);
            final cgi = _caregivers.indexWhere((x) => x.id == cg.id);
            if (cgi != -1) {
              _caregivers[cgi] = cg;
            } else {
              _caregivers.add(cg);
            }
          }
        }
        if (undo['addedCaregiverIds'] is List) {
          for (final rawId in (undo['addedCaregiverIds'] as List)) {
            final cid = rawId.toString();
            _caregivers.removeWhere((c) => c.id == cid);
            markDeleted(cid);
          }
        }
        summaryMsg = 'تم التراجع الكامل وإعادة الحالة والتمريض والورديات والأسعار لأصلها.';
      } else if (kind == 'service_days_diff') {
        if (undo!['addedIds'] is List) {
          for (final rawId in (undo['addedIds'] as List)) {
            final did = rawId.toString();
            _serviceDays.removeWhere((d) => d.id == did);
            markDeleted(did);
          }
        }
        if (undo['beforeDays'] is List) {
          for (final item in (undo['beforeDays'] as List)) {
            final d = ServiceDayModel.fromMap(Map<String, dynamic>.from(item as Map));
            unmarkDeleted(d.id);
            final di = _serviceDays.indexWhere((x) => x.id == d.id);
            if (di != -1) {
              _serviceDays[di] = d;
            } else {
              _serviceDays.add(d);
            }
          }
        }
        summaryMsg = 'تم إلغاء تعديل/تسجيل الوردية وإعادتها لأصلها.';
      } else if (kind == 'add_caregiver' || (kind.isEmpty && notif.actionType == 'add_caregiver' && meta['caregiverId'] != null)) {
        final id = (undo?['id'] ?? meta['caregiverId']).toString();
        _caregivers.removeWhere((c) => c.id == id);
        markDeleted(id);
        summaryMsg = 'تم حذف مقدم الخدمة المضاف وإعادة سجل الكوادر لأصله.';
      } else if (kind == 'edit_caregiver') {
        final restoredCg = CaregiverModel.fromMap(Map<String, dynamic>.from(undo!['before'] as Map))
            .copyWith(updatedAt: DateTime.now());
        unmarkDeleted(restoredCg.id);
        final idx = _caregivers.indexWhere((c) => c.id == restoredCg.id);
        if (idx != -1) {
          _caregivers[idx] = restoredCg;
        } else {
          _caregivers.add(restoredCg);
        }
        summaryMsg = 'تم إرجاع بيانات وتصنيف «${restoredCg.name}» لأصلها.';
      } else if (kind == 'delete_caregiver') {
        final restoredCg = CaregiverModel.fromMap(Map<String, dynamic>.from(undo!['before'] as Map))
            .copyWith(updatedAt: DateTime.now());
        unmarkDeleted(restoredCg.id);
        if (!_caregivers.any((c) => c.id == restoredCg.id)) {
          _caregivers.add(restoredCg);
        }
        if (undo['beforeUsers'] is List) {
          for (final item in (undo['beforeUsers'] as List)) {
            final u = UserModel.fromMap(Map<String, dynamic>.from(item as Map));
            unmarkDeleted(u.id);
            if (!_users.any((x) => x.id == u.id)) _users.add(u);
          }
        }
        summaryMsg = 'تم استرجاع مقدم الخدمة المحذوف «${restoredCg.name}» لأصله.';
      } else if (kind == 'opening_balances') {
        final beforeMap = Map<String, dynamic>.from(undo!['before'] as Map);
        _openingBalances = {
          'bank': (beforeMap['bank'] as num?)?.toDouble() ?? 0.0,
          'wallet': (beforeMap['wallet'] as num?)?.toDouble() ?? 0.0,
          'cash': (beforeMap['cash'] as num?)?.toDouble() ?? 0.0,
        };
        await storageService.saveOpeningBalances(_openingBalances);
        summaryMsg = 'تم إعادة أرصدة البداية الافتتاحية لأصلها.';
      } else {
        return (success: false, message: 'هذه الحركة مسجلة قبل تفعيل نظام التراجع التفصيلي ولا تحتوي على نسخة أصلية لاسترجاعها.');
      }

      // Mark the original notification as reverted so it can never be undone twice
      meta['reverted'] = true;
      meta['revertedAt'] = DateTime.now().toIso8601String();
      meta['revertedBy'] = _currentUser?.displayName ?? 'أ/ وهدان';
      _notifications[nIdx] = AppNotificationModel(
        id: notif.id,
        title: notif.title,
        description: notif.description,
        actionType: notif.actionType,
        userId: notif.userId,
        userName: notif.userName,
        userRole: notif.userRole,
        timestamp: notif.timestamp,
        metadata: meta,
      );

      // Log Wahdan's revert action in audit trail
      await _logAction(
        title: '↩️ إلغاء حركة وإعادة لأصلها',
        description: 'قام أ/ وهدان بإلغاء: «${notif.title}» (التي نفّذها ${notif.userName}) — $summaryMsg',
        actionType: 'undo_action',
        metadata: {'revertedNotificationId': notif.id},
      );

      _invalidateDerivedCaches();
      await storageService.saveDeletedIds(_deletedIds);
      await storageService.saveCaregivers(_caregivers);
      await storageService.saveUsers(_users);
      await storageService.saveNotifications(_notifications);
      await _persistAndSync();
      notifyListeners();
      return (success: true, message: summaryMsg);
    } catch (e) {
      return (success: false, message: 'تعذر تنفيذ التراجع: $e');
    }
  }

  /// إرسال نص ملخص اليوم مباشرة إلى أحد جروبات واتساب المربوطة (افتراضياً: اداره elit) — لـ أ/ وهدان فقط
  Future<({bool success, String message})> sendDailySummaryToWhatsAppGroup({
    required String summaryText,
    String? roomId,
  }) async {
    if (!isManager) {
      return (success: false, message: 'هذه الميزة متاحة لـ أ/ وهدان فقط.');
    }
    if (_whatsappBridge.groupRooms.isEmpty) {
      await refreshWhatsAppBridgeState();
    }
    final rooms = _whatsappBridge.groupRooms;
    if (rooms.isEmpty) {
      return (success: false, message: 'لا توجد جروبات واتساب مربوطة حالياً.');
    }
    WhatsAppGroupRoom? target;
    if (roomId != null && roomId.isNotEmpty) {
      target = rooms.where((r) => r.id == roomId).firstOrNull;
    }
    target ??= rooms.where((r) => r.name.contains('ادار') || r.name.contains('إدار')).firstOrNull;
    target ??= rooms.first;

    final ok = await cloudSyncService.sendWhatsAppBridgeCommand({
      'id': 'cmd_${_uuid.v4().substring(0, 8)}',
      'action': 'send_group_message',
      'groupJid': target.groupJid,
      'roomId': target.id,
      'roomName': target.name,
      'text': summaryText,
      'senderUsername': _currentUser?.username ?? 'wahdan',
      'senderDisplayName': _currentUser?.displayName ?? 'أ/ وهدان',
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
    if (ok) {
      return (success: true, message: '✅ تم إرسال ملخص اليوم بنجاح إلى جروب واتساب «${target.name}»!');
    }
    return (success: false, message: 'تعذر إرسال ملخص اليوم — تأكد أن جسر واتساب متصل.');
  }

  // =========================================================================
  // الإرسال المالي التلقائي إلى جروب واتساب «حسابات Elite» (الحركات المالية فقط!)
  // =========================================================================
  static String _arDayNameOnly(DateTime d) {
    const days = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    return days[(d.weekday - 1).clamp(0, 6)];
  }

  static String _ymdOnly(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}/$m/$day';
  }

  static String _fmtWaMoney(double v) {
    final f = NumberFormat('#,##0', 'en_US');
    return '${f.format(v.round())} ج.م';
  }

  static String _fmtSignedBalance(double bal, {bool isClient = true}) {
    if (bal.abs() < 0.5) return '0 ج.م (خالص ✓)';
    if (isClient) {
      return bal > 0
          ? '${_fmtWaMoney(bal)} (رصيد دائن مقدم)'
          : '${_fmtWaMoney(bal.abs())} (مديونية على العميل)';
    }
    return bal > 0
        ? '${_fmtWaMoney(bal)} (متبقي للممرض طرف الشركة)'
        : '${_fmtWaMoney(bal.abs())} (سلفة زائدة على الممرض)';
  }

  Future<void> _dispatchToAccountsWhatsAppGroup(String text) async {
    try {
      if (!_financialSettings.autoSendFinancialToWhatsAppAccountsGroup) return;
      if (_whatsappBridge.groupRooms.isEmpty) {
        await refreshWhatsAppBridgeState();
      }
      final rooms = _whatsappBridge.groupRooms;
      if (rooms.isEmpty) return;

      final target = rooms
          .where((r) => _normalizeArabic(r.name).contains('حسابات'))
          .firstOrNull;
      if (target == null) return;

      await cloudSyncService.sendWhatsAppBridgeCommand({
        'id': 'cmd_${_uuid.v4().substring(0, 8)}',
        'action': 'send_group_message',
        'groupJid': target.groupJid,
        'roomId': target.id,
        'roomName': target.name,
        'text': text,
        'senderUsername': _currentUser?.username ?? 'wahdan',
        'senderDisplayName': _currentUser?.displayName ?? 'الإدارة',
        'createdAtMs': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {}
  }

  Future<void> _sendClientFinancialAutoReportToAccountsGroup({
    required ClientModel client,
    required double balanceBefore,
    required String operationTitle,
    required double operationAmount,
    required double balanceAfter,
    required DateTime eventDate,
    String notes = '',
  }) async {
    final allDays = getEffectiveClientServiceDays(client).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final currentNurseRaw = (client.nurseAssigned ?? '').trim();
    final canonicalNurse = currentNurseRaw.isNotEmpty
        ? getCanonicalNurseName(currentNurseRaw)
        : (allDays.isNotEmpty ? getCanonicalNurseName(allDays.last.nurseName) : 'غير محدد');

    final nurseDays = canonicalNurse != 'غير محدد'
        ? allDays.where((d) => isNurseNameMatch(d.nurseName, canonicalNurse)).toList()
        : allDays;
    final rangeDays = nurseDays.isNotEmpty ? nurseDays : allDays;

    String periodLine = 'لم تُسجّل أيام خدمة بعد';
    if (rangeDays.isNotEmpty) {
      final first = rangeDays.first;
      final last = rangeDays.last;
      final fromTime = (first.startTime ?? '').trim().isNotEmpty ? first.startTime!.trim() : '—';
      final toTime = (last.endTime ?? '').trim().isNotEmpty
          ? last.endTime!.trim()
          : ((last.startTime ?? '').trim().isNotEmpty ? last.startTime!.trim() : '—');
      periodLine = 'من يوم ${_arDayNameOnly(first.date)} الساعة $fromTime تاريخ ${_ymdOnly(first.date)}\n'
          'إلى يوم ${_arDayNameOnly(last.date)} الساعة $toTime تاريخ ${_ymdOnly(last.date)}';
    }

    final double nurseBal = canonicalNurse != 'غير محدد'
        ? getNurseElapsedRemainingBalance(canonicalNurse)
        : 0.0;

    final buf = StringBuffer();
    buf.writeln('📋 *حركة مالية — عميل (حسابات Elite)*');
    buf.writeln('• اليوم: ${_arDayNameOnly(eventDate)}');
    buf.writeln('• التاريخ: ${_ymdOnly(eventDate)}');
    buf.writeln('• العميل: *${client.name}*');
    buf.writeln('• الرصيد قبل العملية: ${_fmtSignedBalance(balanceBefore, isClient: true)}');
    buf.writeln('• عدد أيام الخدمة المقدمة: ${allDays.length} يوم');
    buf.writeln('• اسم مقدم الخدمة: $canonicalNurse');
    buf.writeln('• عدد الأيام (لمقدم الخدمة): ${nurseDays.length} يوم');
    buf.writeln(periodLine);
    buf.writeln('• $operationTitle:');
    buf.writeln('  مبلغ: *${_fmtWaMoney(operationAmount)}*');
    buf.writeln('• الرصيد بعد العملية:');
    buf.writeln('  مبلغ: *${_fmtSignedBalance(balanceAfter, isClient: true)}*');
    if (canonicalNurse != 'غير محدد') {
      buf.writeln('• رصيد مقدم الخدمة ($canonicalNurse) الآن: ${_fmtSignedBalance(nurseBal, isClient: false)}');
    }
    if (notes.isNotEmpty) {
      buf.writeln('• ملاحظة: $notes');
    }
    buf.writeln('— مسجّل بواسطة: ${_currentUser?.displayName ?? 'الإدارة'}');

    await _dispatchToAccountsWhatsAppGroup(buf.toString().trim());
  }

  Future<void> _sendNurseFinancialAutoReportToAccountsGroup({
    required String nurseName,
    required String txType, // 'advance' | 'payout' | 'adjustment'
    required double amount,
    required DateTime eventDate,
    String? clientId,
    String? clientName,
    String paymentChannel = 'bank',
    String notes = '',
  }) async {
    final canonicalNurse = getCanonicalNurseName(nurseName);
    ClientModel? resolvedClient;
    if (clientId != null && clientId.isNotEmpty) {
      resolvedClient = _clients.where((c) => c.id == clientId).firstOrNull;
    }
    if (resolvedClient == null && clientName != null && clientName.isNotEmpty) {
      resolvedClient = _clients.where((c) => _normalizeArabic(c.name) == _normalizeArabic(clientName)).firstOrNull;
    }
    if (resolvedClient == null) {
      final activeCaseName = getCaregiverCurrentCase(canonicalNurse);
      if (activeCaseName != null) {
        resolvedClient = _clients.where((c) => _normalizeArabic(c.name) == _normalizeArabic(activeCaseName)).firstOrNull;
      }
    }

    final allNurseShifts = getNurseElapsedShifts(canonicalNurse).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final clientShifts = resolvedClient != null
        ? allNurseShifts.where((s) => s.clientId == resolvedClient!.id).toList()
        : allNurseShifts;
    final usedShifts = clientShifts.isNotEmpty ? clientShifts : allNurseShifts;

    final double dailyRate = usedShifts.isNotEmpty
        ? usedShifts.last.nursePrice
        : (resolvedClient?.nurseDailyPrice ?? findCaregiverByName(canonicalNurse)?.dailyPrice ?? 0.0);

    String periodLine = 'لم تُسجّل ورديات مكتملة بعد';
    if (usedShifts.isNotEmpty) {
      final first = usedShifts.first;
      final last = usedShifts.last;
      final fromTime = (first.startTime ?? '').trim().isNotEmpty ? first.startTime!.trim() : '—';
      final toTime = (last.endTime ?? '').trim().isNotEmpty
          ? last.endTime!.trim()
          : ((last.startTime ?? '').trim().isNotEmpty ? last.startTime!.trim() : '—');
      periodLine = 'من يوم ${_arDayNameOnly(first.date)} الساعة $fromTime تاريخ ${_ymdOnly(first.date)}\n'
          'إلى يوم ${_arDayNameOnly(last.date)} الساعة $toTime تاريخ ${_ymdOnly(last.date)}';
    }

    final double remaining = getNurseElapsedRemainingBalance(canonicalNurse);
    final String remainingLine = remaining.abs() < 0.5
        ? '✅ تصفية حساب الأسبوع (الباقي 0 ج.م)'
        : 'باقي مبلغ: *${_fmtSignedBalance(remaining, isClient: false)}*';

    final String txLabel = txType == 'advance'
        ? 'سلفة (${_getChannelArabic(paymentChannel)})'
        : (txType == 'adjustment' ? 'تسوية / ضبط حساب يدوي' : 'مستحقات الأسبوع (${_getChannelArabic(paymentChannel)})');

    final buf = StringBuffer();
    buf.writeln('🩺 *حركة مالية — مقدم خدمة (حسابات Elite)*');
    buf.writeln('• اليوم: ${_arDayNameOnly(eventDate)}');
    buf.writeln('• التاريخ: ${_ymdOnly(eventDate)}');
    buf.writeln('• مقدم الخدمة: *$canonicalNurse*');
    buf.writeln('• $txLabel:');
    buf.writeln('  مبلغ: *${_fmtWaMoney(amount)}*');
    buf.writeln('• سعر اليومية: ${_fmtWaMoney(dailyRate)}');
    buf.writeln('• عدد الأيام: ${usedShifts.length} يوم');
    buf.writeln(periodLine);
    buf.writeln('• $remainingLine');
    final displayClientName = resolvedClient?.name ?? clientName ?? 'غير محدد';
    buf.writeln('• اسم العميل: *$displayClientName*');
    if (resolvedClient != null) {
      buf.writeln('• رصيد العميل ($displayClientName) الآن: ${_fmtSignedBalance(getClientBalance(resolvedClient), isClient: true)}');
    }
    if (notes.isNotEmpty) {
      buf.writeln('• ملاحظة: $notes');
    }
    buf.writeln('— مسجّل بواسطة: ${_currentUser?.displayName ?? 'الإدارة'}');

    await _dispatchToAccountsWhatsAppGroup(buf.toString().trim());
  }

  Future<void> logSystemAction({
    required String title,
    required String description,
    required String actionType,
    Map<String, dynamic>? metadata,
  }) async {
    await _logAction(
      title: title,
      description: description,
      actionType: actionType,
      metadata: metadata,
    );
  }

  String _getChannelArabic(String channel) {
    switch (channel) {
      case 'wallet': return 'المحفظة الإلكترونية';
      case 'bank': return 'الحساب البنكي';
      case 'cash': return 'الخزينة كاش';
      default: return channel;
    }
  }

  // --- Cloud Sync Actions ---

  Future<void> setCloudEndpoint(String endpoint) async {
    cloudSyncService.cloudEndpoint = endpoint.trim();
    await storageService.setCloudEndpoint(endpoint.trim());
    notifyListeners();
    await syncWithCloud();
  }

  bool _isSyncRunning = false;
  Future<bool>? _activeSyncFuture;

  Future<bool> syncWithCloud({bool silent = false, bool force = false}) async {
    if (_isSyncRunning) {
      bool prevSuccess = false;
      if (_activeSyncFuture != null) {
        prevSuccess = await _activeSyncFuture!;
      }
      if (!force) return prevSuccess;
    }
    _isSyncRunning = true;
    final completer = Completer<bool>();
    _activeSyncFuture = completer.future;
    bool pullSucceeded = false;

    if (!silent) {
      _isLoading = true;
      _statusMessage = 'جاري المزامنة مع السحابة...';
      notifyListeners();
    }

    bool shouldNotify = !silent;

    try {
      // 0. If there are pending offline modifications, push them to the cloud first
      if (_hasPendingOfflineSync) {
        try {
          final pushSuccess = await cloudSyncService.pushData(
            clients: _clients,
            payments: _payments,
            expenses: _expenses,
            serviceDays: _serviceDays,
            nurseTransactions: _nurseTransactions,
            partnerLoans: _partnerLoans,
            partnerSettlements: _partnerSettlements,
            users: _users,
            caregivers: _caregivers,
            chatMessages: _chatMessages,
            caseOffers: _caseOffers,
            notifications: _notifications,
            managementInstructions: _managementInstructions,
            leakageAlerts: _leakageAlerts,
            deletedIds: _deletedIds,
            openingBalances: _openingBalances,
            establishmentDebt: _establishmentDebt,
            financialSettings: _financialSettings,
            duesRequests: _duesRequests,
            dispatchInvitations: _dispatchInvitations,
          );
          if (pushSuccess) {
            _hasPendingOfflineSync = false;
            await storageService.savePendingOfflineSync(false);
          }
        } catch (_) {}
      }

      // 1. Pull remote data first with lightweight timestamp check
      final result = await cloudSyncService.pullData(force: force || !silent);
      if (result.success) {
        pullSucceeded = true;
        if (!result.hasChanges) {
          // Cloud has NOT changed at all! Skip writing to storage and skip rebuilding widgets!
          if (!silent) {
            _statusMessage = _hasPendingOfflineSync
                ? 'وضع محلي (توجد تعديلات معلقة للرفع السحابي)'
                : 'البيانات السحابية محدثة بالفعل';
          }
          return true;
        }

        shouldNotify = true;
        bool hasNewDeletions = false;
        if (result.deletedIds != null && result.deletedIds!.isNotEmpty) {
          for (final did in result.deletedIds!) {
            if (!_deletedIds.contains(did)) {
              _deletedIds.add(did);
              hasNewDeletions = true;
            }
          }
          if (hasNewDeletions) {
            await storageService.saveDeletedIds(_deletedIds);
          }
        }

        final deletedSet = _deletedIds.toSet();

        if (result.openingBalances != null) {
          _openingBalances = result.openingBalances!;
          await storageService.saveOpeningBalances(_openingBalances);
        }

        if (result.clients != null) {
          final remoteClients = result.clients!.where((c) => !deletedSet.contains(c.id)).toList();
          final clientMap = {for (var c in _clients) if (!deletedSet.contains(c.id)) c.id: c};
          for (var c in remoteClients) {
            clientMap[c.id] = c;
          }
          _clients = clientMap.values.toList();
          await storageService.saveClients(_clients);
        }
        if (result.payments != null) {
          final remotePayments = result.payments!.where((p) => !deletedSet.contains(p.id) && !deletedSet.contains(p.clientId)).toList();
          final paymentMap = {for (var p in _payments) if (!deletedSet.contains(p.id) && !deletedSet.contains(p.clientId)) p.id: p};
          for (var p in remotePayments) {
            paymentMap[p.id] = p;
          }
          _payments = paymentMap.values.toList();
          await storageService.savePayments(_payments);
        }
        if (result.expenses != null) {
          final remoteExpenses = result.expenses!.where((e) => !deletedSet.contains(e.id)).toList();
          final expMap = {for (var e in _expenses) if (!deletedSet.contains(e.id)) e.id: e};
          for (var e in remoteExpenses) {
            expMap[e.id] = e;
          }
          _expenses = expMap.values.toList();
          await storageService.saveExpenses(_expenses);
        }
        if (result.serviceDays != null) {
          final remoteDays = result.serviceDays!.where((d) => !deletedSet.contains(d.id) && !deletedSet.contains(d.clientId)).toList();
          final dayMap = {for (var d in _serviceDays) if (!deletedSet.contains(d.id) && !deletedSet.contains(d.clientId)) d.id: d};
          for (var d in remoteDays) {
            dayMap[d.id] = d;
          }
          _serviceDays = dayMap.values.toList();
          await storageService.saveServiceDays(_serviceDays);
        }
        if (result.nurseTransactions != null) {
          final remoteTxs = result.nurseTransactions!.where((t) => !deletedSet.contains(t.id)).toList();
          final txMap = {for (var t in _nurseTransactions) if (!deletedSet.contains(t.id)) t.id: t};
          for (var t in remoteTxs) {
            txMap[t.id] = t;
          }
          _nurseTransactions = txMap.values.toList();
          await storageService.saveNurseTransactions(_nurseTransactions);
        }
        if (result.partnerLoans != null) {
          final remoteLoans = result.partnerLoans!.where((l) => !deletedSet.contains(l.id)).toList();
          final lMap = {for (var l in _partnerLoans) if (!deletedSet.contains(l.id)) l.id: l};
          for (var l in remoteLoans) {
            lMap[l.id] = l;
          }
          _partnerLoans = lMap.values.toList();
          await storageService.savePartnerLoans(_partnerLoans);
        }
        if (result.partnerSettlements != null) {
          final remoteSets = result.partnerSettlements!.where((s) => !deletedSet.contains(s.id)).toList();
          final sMap = {for (var s in _partnerSettlements) if (!deletedSet.contains(s.id)) s.id: s};
          for (var s in remoteSets) {
            sMap[s.id] = s;
          }
          _partnerSettlements = sMap.values.toList();
          await storageService.savePartnerSettlements(_partnerSettlements);
        }
        if (result.caregivers != null) {
          final remoteCgs = result.caregivers!.where((c) => !deletedSet.contains(c.id)).toList();
          if (!_hasPendingOfflineSync && remoteCgs.isNotEmpty) {
            // Cloud is authoritative when no local edits are pending — purges any stale/merged ghost records from localStorage
            _caregivers = List<CaregiverModel>.from(remoteCgs);
          } else {
            final cgMap = {for (var c in _caregivers) if (!deletedSet.contains(c.id)) c.id: c};
            final remoteCodes = {
              for (var c in remoteCgs)
                if (c.code.trim().isNotEmpty) c.code.trim().toUpperCase(),
            };
            cgMap.removeWhere((id, c) =>
                !remoteCgs.any((r) => r.id == id) &&
                c.code.trim().isNotEmpty &&
                remoteCodes.contains(c.code.trim().toUpperCase()));
            for (var c in remoteCgs) {
              cgMap[c.id] = c;
            }
            _caregivers = cgMap.values.toList();
          }
          _syncCaregiverLocationsFromServiceDays();
          _invalidateDerivedCaches();
          await storageService.saveCaregivers(_caregivers);
        }
        if (result.caseOffers != null) {
          final incomingOffers = result.caseOffers!.where((o) => !deletedSet.contains(o.id)).toList();
          bool hasNewOpenOffer = false;
          CaseOfferModel? latestNewOffer;

          for (final o in incomingOffers) {
            if (!_knownCaseOfferIds.contains(o.id)) {
              _knownCaseOfferIds.add(o.id);
              if (o.isOpen) {
                hasNewOpenOffer = true;
                latestNewOffer = o;
              }
            }
          }

          _caseOffers = incomingOffers;
          await storageService.saveCaseOffers(_caseOffers);

          // إشعار بصوت عالي لمقدمي الخدمة في حالة وجود فرصة جديدة (يُحجب تلقائياً عن العاملين بحالات نشطة أو المحظورين من الفرص!)
          if (hasNewOpenOffer && latestNewOffer != null && _currentUser?.roleType == 'nurse' && !isCurrentNurseBlockedFromOffers) {
            _triggerNewCaseOfferAlert(latestNewOffer);
          }
        }
        if (result.managementInstructions != null && result.managementInstructions!.isNotEmpty) {
          _managementInstructions = result.managementInstructions!;
          await storageService.saveManagementInstructions(_managementInstructions);
        }
        if (result.whatsappBridge != null) {
          _whatsappBridge = WhatsAppBridgeState.fromMap(result.whatsappBridge);
        }
        if (result.chatMessages != null && result.chatMessages!.isNotEmpty) {
          final incoming = result.chatMessages!;
          bool hasNewIncomingChatMessage = false;
          ChatMessageModel? latestNewMsg;

          for (final msg in incoming) {
            if (!_knownChatMessageIds.contains(msg.id)) {
              _knownChatMessageIds.add(msg.id);
              final isFromOtherUser = _currentUser == null ||
                  (msg.senderId != _currentUser!.id &&
                   msg.senderUsername.trim() != _currentUser!.username.trim());
              final isForMe = msg.recipientId == _currentUser?.id ||
                  msg.recipientId == _currentUser?.username ||
                  (msg.threadId != null && _currentUser != null && msg.threadId == 'thread_${_currentUser!.id}') ||
                  (_currentUser?.roleType != 'nurse' && msg.recipientId == 'all') ||
                  (canAccessWhatsAppGroups && msg.isWhatsAppGroupMessage) ||
                  (_currentUser?.roleType == 'nurse' && msg.recipientId == 'cases_group');

              if (isFromOtherUser && isForMe) {
                hasNewIncomingChatMessage = true;
                _unreadChatCount++;
                latestNewMsg ??= msg;
              }
            }
          }

          final Map<String, ChatMessageModel> msgMap = {
            for (var m in _chatMessages) m.id: m,
          };
          for (var m in incoming) {
            msgMap[m.id] = m;
          }
          _chatMessages = msgMap.values.toList();
          _chatMessages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
          if (_chatMessages.length > 300) {
            _chatMessages = _chatMessages.sublist(_chatMessages.length - 300);
          }
          await storageService.saveChatMessages(_chatMessages);

          if (hasNewIncomingChatMessage && latestNewMsg != null) {
            _triggerChatMessageAlert(latestNewMsg);
          }
        }
        if (result.users != null && result.users!.isNotEmpty) {
          _users = result.users!;
          await storageService.saveUsers(_users);
          if (_currentUser != null) {
            _currentUser = _users.firstWhere(
              (u) => u.id == _currentUser!.id,
              orElse: () => _currentUser!,
            );
          }
        }
        if (result.notifications != null && result.notifications!.isNotEmpty) {
          final now = DateTime.now();
          final List<AppNotificationModel> incoming = result.notifications!;
          incoming.sort((a, b) => b.timestamp.compareTo(a.timestamp));

          bool hasFreshRemoteEvent = false;
          AppNotificationModel? freshestNotification;

          for (final notif in incoming) {
            if (!_knownNotificationIds.contains(notif.id)) {
              _knownNotificationIds.add(notif.id);

              final isFromOtherUser = _currentUser == null ||
                  (notif.userId != _currentUser!.id &&
                   notif.userName.trim() != _currentUser!.displayName.trim() &&
                   notif.userName.trim() != _currentUser!.username.trim());

              final isPriorityNurse = _isHighPriorityNurseEvent(notif);
              final maxAgeSec = isPriorityNurse ? 180 : 60;
              final isRecent = now.difference(notif.timestamp).inSeconds.abs() <= maxAgeSec;

              if (isFromOtherUser && isRecent) {
                hasFreshRemoteEvent = true;
                _unreadNotificationCount++;
                if (freshestNotification == null || (isPriorityNurse && !_isHighPriorityNurseEvent(freshestNotification))) {
                  freshestNotification = notif;
                }
              }
            }
          }

          final Map<String, AppNotificationModel> notifMap = {
            for (var n in _notifications) n.id: n,
          };
          for (var n in incoming) {
            notifMap[n.id] = n;
          }
          _notifications = notifMap.values.toList();
          _notifications.sort((a, b) => b.timestamp.compareTo(a.timestamp));
          if (_notifications.length > 150) {
            _notifications = _notifications.sublist(0, 150);
          }
          await storageService.saveNotifications(_notifications);

          if (hasFreshRemoteEvent && freshestNotification != null) {
            _triggerRemoteNotificationAlert(freshestNotification);
          }
        }
        if (result.leakageAlerts != null) {
          final nowAlertCheck = DateTime.now();
          final incomingAlerts = result.leakageAlerts!.where((a) => !deletedSet.contains(a.id)).toList();
          final List<LeakageAlertModel> freshAdminAlerts = [];
          for (final a in incomingAlerts) {
            if (!_knownLeakageAlertIds.contains(a.id)) {
              _knownLeakageAlertIds.add(a.id);
              // دقة الإشعار: لا نُطلق صافرة أو إشعار ويندوز إلا لإنذار نشط وطازج خلال آخر 15 دقيقة فقط!
              final isFresh = nowAlertCheck.difference(a.detectedAt).inMinutes.abs() <= 15;
              if (!a.isDismissed && isFresh) {
                freshAdminAlerts.add(a);
              }
            }
          }
          final Map<String, LeakageAlertModel> alertMap = {
            for (var a in _leakageAlerts)
              if (!deletedSet.contains(a.id)) a.id: a,
          };
          for (var a in incomingAlerts) {
            final existing = alertMap[a.id];
            // لا يُعاد تنشيط إنذار تم إغلاقه مسبقاً
            if (existing != null && existing.isDismissed && !a.isDismissed) {
              continue;
            }
            alertMap[a.id] = a;
          }
          _leakageAlerts = alertMap.values.toList()
            ..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
          if (_leakageAlerts.length > 80) {
            _leakageAlerts = _leakageAlerts.sublist(0, 80);
          }
          await storageService.saveLeakageAlerts(_leakageAlerts);

          final isAdminViewer = _currentUser != null && _currentUser!.roleType != 'nurse';
          if (freshAdminAlerts.isNotEmpty && isAdminViewer) {
            final top = freshAdminAlerts.first;
            final isSim = top.id.startsWith('sim_');
            final timeStr = DateFormat('hh:mm a').format(top.detectedAt);
            final distStr = top.distanceMeters > 0 ? ' | المسافة: ${top.distanceMeters.toStringAsFixed(0)} متر' : '';
            SoundService.showOsNotification(
              title: isSim
                  ? '🧪 اختبار رادار التسريب — إيليت جراند'
                  : '🚨 إنذار رادار تسريب حالة — إيليت جراند',
              body: 'الممرض: ${top.nurseName} | الحالة: ${top.clientName} | التوقيت: $timeStr$distStr${top.notes.isNotEmpty ? ' | ${top.notes}' : ''}',
              tag: 'eg-leakage-${top.id}',
              soundType: 'leakage_alarm',
            );
            SoundService.setAppBadge(_unreadNotificationCount + activeLeakageAlertsCount);
          }
        }
        _statusMessage = 'تمت المزامنة بنجاح';
        if (result.establishmentDebt != null) {
          final remoteDelSet = _deletedIds.toSet();
          final mergedEstTx = result.establishmentDebt!.transactions
              .where((t) => !remoteDelSet.contains(t.id))
              .toList();
          _establishmentDebt = result.establishmentDebt!.copyWith(transactions: mergedEstTx);
          await storageService.saveEstablishmentDebt(_establishmentDebt);
        }
        if (result.financialSettings != null) {
          _financialSettings = result.financialSettings!;
          await storageService.saveFinancialSettings(_financialSettings);
        }
        if (result.dispatchInvitations != null) {
          final remoteDelSet = _deletedIds.toSet();
          final prevIds = _dispatchInvitations.map((d) => d.id).toSet();
          _dispatchInvitations = result.dispatchInvitations!
              .where((d) => !remoteDelSet.contains(d.id))
              .toList()
            ..sort((a, b) => b.sentAt.compareTo(a.sentAt));
          await storageService.saveDispatchInvitations(_dispatchInvitations);
          if (isNurse) {
            final cg = currentNurseCaregiver;
            if (cg != null) {
              for (final disp in _dispatchInvitations) {
                final isForMe = (disp.caregiverId.isNotEmpty && disp.caregiverId == cg.id) ||
                    isNurseNameMatch(disp.nurseName, cg.name);
                if (isForMe && disp.isPending && !prevIds.contains(disp.id)) {
                  SoundService.showOsNotification(
                    title: '🚗 دعوة تحرّك جديدة — ${disp.clientName}',
                    body: 'كلّفتك الإدارة بالتحرك لحالة ${disp.clientName}${disp.scheduledTimeLabel.isNotEmpty ? " (${disp.scheduledTimeLabel})" : ""} — افتح التطبيق لمشاهدة لوكيشن الحالة والانطلاق!',
                    tag: 'eg-dispatch-${disp.id}',
                    soundType: 'opportunity',
                  );
                }
              }
            }
          }
        }
        if (result.duesRequests != null) {
          final remoteDelSet = _deletedIds.toSet();
          final prevPendingIds = _duesRequests.where((r) => r.isPending).map((r) => r.id).toSet();
          final filteredReqs = result.duesRequests!.where((r) => !remoteDelSet.contains(r.id)).toList()
            ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
          _duesRequests = filteredReqs;
          await storageService.saveDuesRequests(_duesRequests);
          if (!isNurse) {
            for (final req in _duesRequests) {
              if (req.isPending && !prevPendingIds.contains(req.id)) {
                SoundService.showOsNotification(
                  title: '💰 طلب مستحقات جديد — ${req.nurseName}',
                  body: 'طالب مستحقاته بمبلغ ${req.requestedAmount.toStringAsFixed(0)} ج.م${req.clientName.isNotEmpty ? " (الحالة: ${req.clientName})" : ""}',
                  tag: 'eg-dues-${req.id}',
                  soundType: 'general',
                );
              }
            }
          }
          await processScheduledPostPayoutRadars(silent: true);
        }
        if (result.lastUpdated != null && result.lastUpdated!.isNotEmpty) {
          await storageService.saveLastRemoteTimestamp(result.lastUpdated);
        }
        // ضمان عدم تكرار الأكواد + فحص جلسة مقدم الخدمة الفوري (طرد فوري عند تغيير كلمة المرور أو الحظر!)
        if (_ensureUniqueCaregiverCodesInternal()) {
          await storageService.saveCaregivers(_caregivers);
          await storageService.saveUsers(_users);
        }
        if (_enforceActiveNurseSessionSync()) {
          shouldNotify = true;
        }
        SoundService.syncSwContext(
          role: isNurse ? 'nurse' : (_currentUser != null ? 'admin' : 'unknown'),
          lastUpdated: result.lastUpdated,
          offersBlocked: isNurse && isCurrentNurseBlockedFromOffers,
        );
      } else {
        // NEVER push empty/partial local state when remote pull failed due to network error!
        _statusMessage = result.message;
        if (cloudSyncService.isPermissionError || cloudSyncService.status == SyncStatus.error) {
          shouldNotify = true;
        }
      }
    } catch (e) {
      _statusMessage = 'خطأ في المزامنة: $e';
    } finally {
      _isSyncRunning = false;
      if (!completer.isCompleted) {
        completer.complete(pullSucceeded);
      }
      _activeSyncFuture = null;
      if (!silent) {
        _isLoading = false;
      }
      if (shouldNotify) {
        notifyListeners();
      }
    }
    return pullSucceeded;
  }

  /// هل يوجد تنبيه أو خلل في التزامن السحابي يحتاج انتباه الإدارة؟
  bool get hasSyncWarning =>
      cloudSyncService.isPermissionError ||
      cloudSyncService.status == SyncStatus.error ||
      _hasPendingOfflineSync;

  String get syncWarningMessage {
    if (cloudSyncService.isPermissionError) {
      return cloudSyncService.lastErrorMessage ??
          'توقف التزامن السحابي: رفض صلاحيات قاعدة البيانات (401) — يرجى مراجعة قواعد Firebase';
    }
    if (cloudSyncService.status == SyncStatus.error) {
      return cloudSyncService.lastErrorMessage ?? 'حدث خطأ أثناء الاتصال بالسحابة';
    }
    if (_hasPendingOfflineSync) {
      return 'توجد تعديلات محلية لم تُرفع للسحابة بعد — اضغط «مزامنة الآن» للتأكد من اتصال الإنترنت';
    }
    return '';
  }

  /// سحب قسري كامل من السحابة واستبدال الكاش المحلي على هذا الجهاز بنسخة Firebase السليمة 100%
  /// (مثالي لإصلاح أي موبايل عالق على كاش قديم بدون أن يرفع بياناته الغلط فوق السحابة!)
  Future<bool> forcePullOverwriteLocalFromCloud() async {
    _isLoading = true;
    _statusMessage = 'جاري مسح الكاش المحلي وسحب النسخة السليمة من السحابة...';
    notifyListeners();

    try {
      // 1. Discard pending local offline push so stale data on this device NEVER overwrites Firebase
      _hasPendingOfflineSync = false;
      await storageService.savePendingOfflineSync(false);

      // 2. Pull full authoritative snapshot from Firebase
      final result = await cloudSyncService.pullData(force: true);
      if (!result.success) {
        _statusMessage = result.message;
        _isLoading = false;
        notifyListeners();
        return false;
      }

      // 3. Replace local state completely with cloud truth
      _deletedIds = List<String>.from(result.deletedIds ?? const []);
      final delSet = _deletedIds.toSet();

      if (result.openingBalances != null) {
        _openingBalances = Map<String, double>.from(result.openingBalances!);
      }
      if (result.clients != null) {
        _clients = result.clients!.where((c) => !delSet.contains(c.id)).toList();
      }
      if (result.payments != null) {
        _payments = result.payments!.where((p) => !delSet.contains(p.id) && !delSet.contains(p.clientId)).toList();
      }
      if (result.expenses != null) {
        _expenses = result.expenses!.where((e) => !delSet.contains(e.id)).toList();
      }
      if (result.serviceDays != null) {
        _serviceDays = result.serviceDays!.where((d) => !delSet.contains(d.id) && !delSet.contains(d.clientId)).toList();
      }
      if (result.nurseTransactions != null) {
        _nurseTransactions = result.nurseTransactions!.where((t) => !delSet.contains(t.id)).toList();
      }
      if (result.partnerLoans != null) {
        _partnerLoans = result.partnerLoans!.where((l) => !delSet.contains(l.id)).toList();
      }
      if (result.partnerSettlements != null) {
        _partnerSettlements = result.partnerSettlements!.where((s) => !delSet.contains(s.id)).toList();
      }
      if (result.caregivers != null) {
        _caregivers = result.caregivers!.where((c) => !delSet.contains(c.id)).toList();
        _syncCaregiverLocationsFromServiceDays();
      }
      if (result.users != null && result.users!.isNotEmpty) {
        _users = result.users!.where((u) => !delSet.contains(u.id)).toList();
        if (_currentUser != null) {
          _currentUser = _users.firstWhere((u) => u.id == _currentUser!.id, orElse: () => _currentUser!);
        }
      }
      if (result.chatMessages != null) _chatMessages = result.chatMessages!;
      if (result.caseOffers != null) _caseOffers = result.caseOffers!.where((o) => !delSet.contains(o.id)).toList();
      if (result.notifications != null) _notifications = result.notifications!;
      if (result.managementInstructions != null) _managementInstructions = result.managementInstructions!;
      if (result.establishmentDebt != null) _establishmentDebt = result.establishmentDebt!;
      if (result.financialSettings != null) _financialSettings = result.financialSettings!;
      if (result.duesRequests != null) {
        _duesRequests = result.duesRequests!.where((r) => !delSet.contains(r.id)).toList()
          ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
      }
      if (result.dispatchInvitations != null) {
        _dispatchInvitations = result.dispatchInvitations!.where((d) => !delSet.contains(d.id)).toList()
          ..sort((a, b) => b.sentAt.compareTo(a.sentAt));
      }
      if (result.whatsappBridge != null) {
        _whatsappBridge = WhatsAppBridgeState.fromMap(result.whatsappBridge);
      }

      await Future.wait([
        storageService.saveDeletedIds(_deletedIds),
        storageService.saveOpeningBalances(_openingBalances),
        storageService.saveClients(_clients),
        storageService.savePayments(_payments),
        storageService.saveExpenses(_expenses),
        storageService.saveServiceDays(_serviceDays),
        storageService.saveNurseTransactions(_nurseTransactions),
        storageService.savePartnerLoans(_partnerLoans),
        storageService.savePartnerSettlements(_partnerSettlements),
        storageService.saveCaregivers(_caregivers),
        storageService.saveUsers(_users),
        storageService.saveChatMessages(_chatMessages),
        storageService.saveCaseOffers(_caseOffers),
        storageService.saveNotifications(_notifications),
        storageService.saveManagementInstructions(_managementInstructions),
        storageService.saveEstablishmentDebt(_establishmentDebt),
      storageService.saveFinancialSettings(_financialSettings),
        storageService.saveDuesRequests(_duesRequests),
      storageService.saveDispatchInvitations(_dispatchInvitations),
        storageService.saveDispatchInvitations(_dispatchInvitations),
        if (result.lastUpdated != null && result.lastUpdated!.isNotEmpty)
          storageService.saveLastRemoteTimestamp(result.lastUpdated),
      ]);

      _statusMessage = 'تم سحب النسخة السليمة من السحابة وتحديث الجهاز بالكامل ☁️✅';
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'تعذر سحب البيانات من السحابة: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> _persistAndSync() async {
    _hasPendingOfflineSync = true;
    // Update UI IMMEDIATELY so button clicks feel instant (< 10ms!)
    notifyListeners();

    // Persist locally in parallel (fast < 5ms)
    await Future.wait([
      storageService.saveClients(_clients),
      storageService.savePayments(_payments),
      storageService.saveExpenses(_expenses),
      storageService.saveServiceDays(_serviceDays),
      storageService.saveNurseTransactions(_nurseTransactions),
      storageService.savePartnerLoans(_partnerLoans),
      storageService.savePartnerSettlements(_partnerSettlements),
      storageService.saveCaregivers(_caregivers),
      storageService.saveChatMessages(_chatMessages),
      storageService.saveCaseOffers(_caseOffers),
      storageService.saveOpeningBalances(_openingBalances),
      storageService.saveEstablishmentDebt(_establishmentDebt),
      storageService.saveFinancialSettings(_financialSettings),
      storageService.saveDuesRequests(_duesRequests),
      storageService.saveNotifications(_notifications),
      storageService.saveManagementInstructions(_managementInstructions),
      storageService.savePendingOfflineSync(true),
    ]);

    // Push to Firebase asynchronously in background (NEVER blocks button/dialog!)
    _triggerBackgroundPush();
  }

  // ==========================================
  // --- Nurse Accounts & Advances (حسابات وسلف التمريض) ---
  // ==========================================

  static final RegExp _reTashkeel = RegExp(r'[\u064B-\u0652]');
  static final RegExp _reAlef = RegExp(r'[إأآا]');
  static final RegExp _reSpaces = RegExp(r'\s+');
  static final Map<String, String> _normArabicCache = {};

  /// تنظيف وتوحيد النصوص العربية للبحث والمطابقة الذكية (مخزّنة في الذاكرة لسرعة فائقة)
  static String _normalizeArabic(String text) {
    final cached = _normArabicCache[text];
    if (cached != null) return cached;
    var s = text.trim().toLowerCase();
    s = s.replaceAll(_reTashkeel, ''); // تشكيل
    s = s.replaceAll(_reAlef, 'ا'); // همزات الألف
    s = s.replaceAll('ة', 'ه'); // تاء مربوطة
    s = s.replaceAll('ى', 'ي'); // ألف مقصورة وياء
    s = s.replaceAll(_reSpaces, ' '); // مسافات زائدة
    final res = s.trim();
    if (_normArabicCache.length > 2000) _normArabicCache.clear();
    _normArabicCache[text] = res;
    return res;
  }

  /// مطابقة ذكية ودقيقة بين أسماء وأكواد الممرضين (بسرعة O(1) عبر الكاش الداخلي)
  /// تمنع التطابق الخاطئ بالأسماء الشائعة (مثل "محمد" أو "آية") مع مئات الكوادر الأخرى أو البلوك العام
  bool isNurseNameMatch(String? a, String? b) {
    if (a == null || b == null) return false;
    final s1 = _normalizeArabic(a);
    final s2 = _normalizeArabic(b);
    if (s1.isEmpty || s2.isEmpty) return false;
    if (s1 == s2) return true;

    final pairKey = s1.compareTo(s2) <= 0 ? '$s1|$s2' : '$s2|$s1';
    final cached = _cachedNurseNameMatch[pairKey];
    if (cached != null) return cached;

    bool result = false;

    // 1. تطابق تام عبر الكود أو اسم الدخول لنفس سجل الكادر
    for (var c in _caregivers) {
      final cName = _normalizeArabic(c.name);
      final cCode = _normalizeArabic(c.code);
      final cUser = _normalizeArabic(c.loginUsername ?? '');

      final m1 = (s1 == cCode || s1 == cName || (cUser.isNotEmpty && s1 == cUser));
      final m2 = (s2 == cCode || s2 == cName || (cUser.isNotEmpty && s2 == cUser));
      if (m1 && m2) {
        result = true;
        break;
      }
    }

    // 2. تطابق تام عبر حساب مستخدم التمريض (اسم العرض ↔ اسم الدخول)
    if (!result) {
      for (var u in _users) {
        if (!u.isNurse) continue;
        final uName = _normalizeArabic(u.displayName);
        final uUser = _normalizeArabic(u.username);
        final m1 = (s1 == uName || s1 == uUser);
        final m2 = (s2 == uName || s2 == uUser);
        if (m1 && m2) {
          result = true;
          break;
        }
      }
    }

    // 3. تطابق ذكي وآمن بالبادئة (بداية الاسم فقط — بدون contains العشوائي)
    if (!result) {
      final w1 = s1.split(' ').where((w) => w.isNotEmpty).toList();
      final w2 = s2.split(' ').where((w) => w.isNotEmpty).toList();
      if (w1.isNotEmpty && w2.isNotEmpty) {
        final shorter = w1.length <= w2.length ? w1 : w2;
        final longer = w1.length <= w2.length ? w2 : w1;

        if (shorter.length >= 2 && longer.length > shorter.length) {
          // تطابق اسم ثنائي/ثلاثي في بداية الاسم الكامل (مثلاً "شام عصمت" مع "شام عصمت عبدالمنعم شحاته")
          bool allLeadingMatch = true;
          for (int i = 0; i < shorter.length; i++) {
            if (longer[i] != shorter[i]) {
              allLeadingMatch = false;
              break;
            }
          }
          if (allLeadingMatch) result = true;
        } else if (shorter.length == 1 && longer.length > 1 && shorter.first.length >= 3 && longer.first == shorter.first) {
          // اسم مفرد (مثل "شام" أو "محمود"): لا نربطه بالأسماء المركبة إلا إذا لم يوجد كادر بنفس الاسم المفرد تماماً
          final shortWord = shorter.first;
          final longStr = longer.join(' ');
          final hasExactSingleCaregiver = _caregivers.any((c) => _normalizeArabic(c.name) == shortWord);
          if (!hasExactSingleCaregiver) {
            final longCgList = _caregivers.where((c) => _normalizeArabic(c.name) == longStr).toList();
            if (longCgList.isNotEmpty) {
              final target = longCgList.first;
              if (!target.isBlocked && !target.isBlockedOffice) {
                final sameFirstActive = _caregivers.where((c) {
                  if (c.isBlocked || c.isBlockedOffice) return false;
                  final cw = _normalizeArabic(c.name).split(' ');
                  return cw.isNotEmpty && cw.first == shortWord;
                }).toList();
                if (sameFirstActive.length == 1) {
                  result = true;
                } else if (target.hasWorkedWithUs || target.hasLoginAccount) {
                  // إذا تكرر الاسم الأول بين عدة كوادر، نربط فقط بالكادر الذي له تعامل فعلي أو حساب مسجل معنا
                  result = true;
                }
              }
            }
          }
        }
      }
    }

    _cachedNurseNameMatch[pairKey] = result;
    return result;
  }

  /// جلب الاسم الرسمي المعتمد للممرض المسجل بقاعدة البيانات (مخزّن لسرعة فائقة)
  String getCanonicalNurseName(String rawName) {
    final clean = rawName.trim();
    if (clean.isEmpty || clean == 'ممرض غير محدد' || clean == 'غير محدد') return clean;
    final cached = _cachedCanonicalNurseName[clean];
    if (cached != null) return cached;
    for (var c in _caregivers) {
      if (isNurseNameMatch(clean, c.name) || isNurseNameMatch(clean, c.code)) {
        _cachedCanonicalNurseName[clean] = c.name;
        return c.name;
      }
    }
    for (var u in _users) {
      if (!u.isNurse) continue;
      if (isNurseNameMatch(clean, u.displayName) || isNurseNameMatch(clean, u.username)) {
        _cachedCanonicalNurseName[clean] = u.displayName;
        return u.displayName;
      }
    }
    _cachedCanonicalNurseName[clean] = clean;
    return clean;
  }

  /// قائمة بأسماء كافة الممرضين والممرضات المسجلين في النظام
  /// البحث عن تطابق في القائمة السوداء (البلوك العام أو المكاتب المحظورة) برقم الهاتف أو الرقم القومي
  CaregiverModel? findBlockedCaregiverOrOffice({
    String? phone,
    String? nationalId,
    String? excludeId,
  }) {
    final cleanPhone = phone != null ? CaregiverModel.normalizeEgyptianPhone(phone) : '';
    final cleanNid = nationalId != null ? _toWesternDigits(nationalId).replaceAll(RegExp(r'[^0-9]'), '') : '';
    if (cleanPhone.length < 9 && cleanNid.length < 10) return null;

    for (final c in _caregivers) {
      if (!c.isBlocked) continue;
      if (excludeId != null && c.id == excludeId) continue;

      if (cleanNid.length >= 10) {
        final cNid = _toWesternDigits(c.nationalId).replaceAll(RegExp(r'[^0-9]'), '');
        if (cNid.isNotEmpty && cNid == cleanNid) return c;
      }
      if (cleanPhone.length >= 9) {
        final cPhone = CaregiverModel.normalizeEgyptianPhone(c.phone);
        if (cPhone.isNotEmpty && cPhone == cleanPhone) return c;
        // Also check secondary phone stored in notes
        final notesDigits = _toWesternDigits(c.notes ?? '').replaceAll(RegExp(r'[^0-9]'), ' ');
        if (notesDigits.contains(cleanPhone) ||
            (cleanPhone.startsWith('0') && notesDigits.contains(cleanPhone.substring(1)))) {
          return c;
        }
      }
    }
    return null;
  }

  List<String> get allNurseNames {
    _ensureCacheDayFresh();
    if (_cachedAllNurseNames != null) return _cachedAllNurseNames!;
    final List<String> list = [];
    void addUnique(String raw) {
      final n = getCanonicalNurseName(raw.trim());
      if (n.isEmpty || n == 'ممرض غير محدد' || n == 'غير محدد' || n == 'متغير') return;
      if (!list.any((existing) => isNurseNameMatch(existing, n))) {
        list.add(n);
      }
    }

    // Prioritize full official caregiver names first so canonical names always win over short aliases!
    for (var c in _caregivers) {
      if (c.isBlockedOffice || c.isBlocked) continue;
      final n = c.name.trim();
      if (n.isNotEmpty && !list.any((e) => _normalizeArabic(e) == _normalizeArabic(n))) {
        list.add(n);
      }
    }
    for (var d in _serviceDays) {
      addUnique(d.nurseName);
    }
    for (var c in _clients) {
      addUnique(c.nurseAssigned ?? '');
    }
    for (var t in _nurseTransactions) {
      addUnique(t.nurseName);
    }
    list.sort((a, b) => a.compareTo(b));
    _cachedAllNurseNames = list;
    return list;
  }

  /// قائمة بأسماء مقدمي الخدمة المسجلين في الحالات أو الورديات ولم يتم تكويدهم في قاعدة البيانات
  List<String> get uncodedNurseNames {
    final uncoded = <String>{};
    for (var n in allNurseNames) {
      if (n == 'ممرض غير محدد' || n == 'غير محدد' || n == 'متغير') continue;
      final cg = findCaregiverByName(n);
      if (cg == null || cg.code.trim().isEmpty) {
        uncoded.add(n);
      }
    }
    final list = uncoded.toList();
    list.sort();
    return list;
  }

  /// كشف ورديات ممرض معين مرتبة من الأحدث للأقدم (من المصدر الموحد يوم بيوم بدون أي ازدواجية)
  List<ServiceDayModel> getNurseShifts(String nurseName) {
    _ensureCacheDayFresh();
    final key = _normalizeArabic(nurseName);
    final cached = _cachedNurseShifts[key];
    if (cached != null) return cached;
    final list = allEffectiveServiceDays
        .where((d) => isNurseNameMatch(d.nurseName, nurseName))
        .toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    _cachedNurseShifts[key] = list;
    return list;
  }

  /// عدد أيام العمل المنفذة لهذا الممرض (من المصدر الموحد يوم بيوم بدون أي ازدواجية)
  int getNurseDaysCount(String nurseName) {
    return getNurseShifts(nurseName).length;
  }

  /// إجمالي مستحقات الممرض من واقع أسعار الأيام والورديات الفعلية لكل يوم (بأجر كل ممرضة على حدة)
  double getNurseTotalEarned(String nurseName) {
    double earned = getNurseShifts(nurseName).fold(0.0, (sum, d) => sum + d.nursePrice);

    // رصيد سابق مستحق للممرض (خدمة قديمة سابقة لم يحصلها)
    final cg = _caregivers.where((c) => isNurseNameMatch(c.name, nurseName)).firstOrNull;
    if (cg != null && cg.openingBalance > 0) {
      earned += cg.openingBalance;
    }

    return earned;
  }

  /// كشف المعاملات المالية والسلف والمدفوعات الخاصة بالممرض
  List<NurseTransactionModel> getNurseTransactions(String nurseName) {
    final list = _nurseTransactions.where((t) => isNurseNameMatch(t.nurseName, nurseName)).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// إجمالي السلف التي أخذها الممرض + أي مديونية سابقة مرحلة عليه
  double getNurseTotalAdvances(String nurseName) {
    double advances = _nurseTransactions
        .where((t) => isNurseNameMatch(t.nurseName, nurseName) && t.type == 'advance')
        .fold(0.0, (sum, t) => sum + t.amount);

    final cg = _caregivers.where((c) => isNurseNameMatch(c.name, nurseName)).firstOrNull;
    if (cg != null && cg.openingBalance < 0) {
      advances += cg.openingBalance.abs();
    }

    return advances;
  }

  /// السلفة الحديثة غير المخصومة بعد (السلف المسجلة بعد آخر عملية صرف مستحقات فقط — لمنع خصم نفس السلفة مرتين!)
  double getNurseUnsettledAdvanceSuggestion(String nurseName) {
    final txs = getNurseTransactions(nurseName);
    if (txs.isEmpty) return 0.0;
    DateTime? lastPayoutAt;
    for (final t in txs) {
      if (t.type == 'payout') {
        final ts = t.createdAt.isAfter(t.date) ? t.createdAt : t.date;
        if (lastPayoutAt == null || ts.isAfter(lastPayoutAt)) {
          lastPayoutAt = ts;
        }
      }
    }
    double recentAdvances = 0.0;
    for (final t in txs) {
      if (t.type != 'advance') continue;
      final ts = t.createdAt.isAfter(t.date) ? t.createdAt : t.date;
      if (lastPayoutAt == null || ts.isAfter(lastPayoutAt)) {
        recentAdvances += t.amount;
      }
    }
    return recentAdvances;
  }

  /// إجمالي صرف المستحقات / الأجور التي استلمها الممرض
  double getNurseTotalPayouts(String nurseName) {
    return _nurseTransactions
        .where((t) => isNurseNameMatch(t.nurseName, nurseName) && t.type == 'payout')
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  /// إجمالي الحركات الفعلية المنصرفة للممرض فقط (سلف + دفعات من سجل الحركات بدون إقحام الرصيد الافتتاحي السالب)
  double getNurseActualTransactionsTotal(String nurseName) {
    return _nurseTransactions
        .where((t) => isNurseNameMatch(t.nurseName, nurseName))
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  /// إجمالي ما استلمه الممرض (سلف + مستحقات منصرفة + أي مديونية افتتاحية سابقة)
  double getNurseTotalReceived(String nurseName) {
    return getNurseTotalAdvances(nurseName) + getNurseTotalPayouts(nurseName);
  }

  /// باقي المستحق للممرض (المتبقي له طرف الشركة)
  /// إذا كان موجباً: مستحق للممرض طرف الشركة.
  /// إذا كان سالباً: الممرض أخذ سلف أكثر من مستحقاته وعليه للشركة!
  double getNurseRemainingBalance(String nurseName) {
    return getNurseTotalEarned(nurseName) - getNurseTotalReceived(nurseName);
  }

  /// هل اكتملت الـ 24 ساعة الكاملة لوردية إقامة 24 ساعة ذات وقت استلام محدد؟
  /// - أي وردية 24 ساعة لها وقت بداية (مثل الأربعاء 06:30 م) تكتمل وتستحق الصرف بعد مرور 24 ساعة كاملة (الخميس 06:30 م).
  /// - الورديات التي لها وقت انصراف فعلي مسجل (checkOutAt) أو بدون وقت استلام محدد (عقود قديمة) تُحتسب بالتاريخ مباشرة.
  bool isShift24hMatured(ServiceDayModel d, DateTime now) {
    if (d.shiftType != 'hours24') return true;
    if (d.checkOutAt != null) return true;
    final startMins = parseTimeLabelToMinutes(d.startTime);
    if (startMins == null) return true;
    final dLocal = d.date.toLocal();
    final shiftStart = DateTime(dLocal.year, dLocal.month, dLocal.day, startMins ~/ 60, startMins % 60);
    final shiftEnd24h = shiftStart.add(const Duration(hours: 24));
    return !now.isBefore(shiftEnd24h);
  }

  /// الورديات المنقضية المكتملة (باحترام قاعدة كل 24 ساعة = يوم) حتى الآن أو حتى تاريخ محدد
  List<ServiceDayModel> getNurseElapsedShifts(String nurseName, {DateTime? asOfDate}) {
    final now = DateTime.now();
    final cutoff = asOfDate ?? now;
    final cutoffDate = DateTime(cutoff.year, cutoff.month, cutoff.day);
    return getNurseShifts(nurseName).where((d) {
      final dLocal = d.date.toLocal();
      final dNorm = DateTime(dLocal.year, dLocal.month, dLocal.day);
      if (dNorm.isAfter(cutoffDate)) return false;
      // عند الحساب اللحظي الآن (بدون asOfDate تاريخي): أي وردية 24 ساعة لها وقت بداية لا تدخل المستحق القابل للصرف قبل اكتمال الـ 24 ساعة!
      if (asOfDate == null && !isShift24hMatured(d, now)) return false;
      return true;
    }).toList();
  }

  /// ورديات الـ 24 ساعة الجارية حالياً ولم تكمل 24 ساعة بعد (تظهر كمعلومة «قيد الاكتمال» لمقدم الخدمة والإدارة)
  List<ServiceDayModel> getNurseInProgress24hShifts(String nurseName) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return getNurseShifts(nurseName).where((d) {
      final dLocal = d.date.toLocal();
      final dNorm = DateTime(dLocal.year, dLocal.month, dLocal.day);
      return !dNorm.isAfter(today) && !isShift24hMatured(d, now);
    }).toList();
  }

  double getNurseInProgress24hAmount(String nurseName) =>
      getNurseInProgress24hShifts(nurseName).fold(0.0, (s, d) => s + d.nursePrice);

  /// إجمالي أجر مقدم الخدمة عن الأيام المنقضية المنفذة حتى تاريخ اليوم
  double getNurseElapsedEarned(String nurseName, {DateTime? asOfDate}) {
    final elapsedShifts = getNurseElapsedShifts(nurseName, asOfDate: asOfDate);
    double earned = elapsedShifts.fold(0.0, (sum, d) => sum + d.nursePrice);

    final cg = findCaregiverByName(nurseName);
    if (cg != null && cg.openingBalance > 0) {
      earned += cg.openingBalance;
    }
    return earned;
  }

  /// صافي المستحق لمقدم الخدمة عن الأيام المنقضية حتى اليوم (المستحق للتصفية عند التبديل أو الوقف)
  /// موجباً (+): متبقي له طرف الشركة
  /// سالباً (-): مديونية عليه نتيجة سلف أكثر من الأيام المنقضية
  double getNurseElapsedRemainingBalance(String nurseName, {DateTime? asOfDate}) {
    return getNurseElapsedEarned(nurseName, asOfDate: asOfDate) - getNurseTotalReceived(nurseName);
  }

  /// تكلفة الأيام المنقضية المنفذة على العميل حتى تاريخ اليوم (من المصدر الموحد بدون ازدواجية)
  double getClientElapsedAccruedCost(String clientId, {DateTime? asOfDate}) {
    final cutoff = asOfDate ?? DateTime.now();
    final cutoffNorm = DateTime(cutoff.year, cutoff.month, cutoff.day);

    final clientMatch = _clients.where((c) => c.id == clientId).firstOrNull;
    final allClientDays = clientMatch != null
        ? getEffectiveClientServiceDays(clientMatch)
        : _serviceDays.where((d) => d.clientId == clientId && d.shiftType != 'day_off').toList();

    return allClientDays.where((d) {
      final dLocal = d.date.toLocal();
      final dNorm = DateTime(dLocal.year, dLocal.month, dLocal.day);
      return !dNorm.isAfter(cutoffNorm);
    }).fold(0.0, (sum, d) => sum + d.clientPrice);
  }

  /// رصيد العميل عن الأيام المنقضية حتى تاريخ اليوم
  /// سالباً (-): مديونية مستحقة على العميل عن الأيام المنقضية + مديونيته السابقة
  /// موجباً (+): رصيد دائن للعميل مغطي
  double getClientElapsedBalance(ClientModel client, {DateTime? asOfDate}) {
    final paid = getClientTotalPaid(client.id);
    final elapsedCost = getClientElapsedAccruedCost(client.id, asOfDate: asOfDate);
    return client.openingBalance + paid - elapsedCost;
  }

  /// ضبط وتسوية رصيد العميل يدوياً (تعديل الرصيد الافتتاحي أو المديونية السابقة)
  Future<void> manuallyAdjustClientBalance({
    required String clientId,
    required double newOpeningBalance,
    String reason = 'ضبط يدوي لحساب العميل وتعديل الرصيد السابق',
  }) async {
    final index = _clients.indexWhere((c) => c.id == clientId);
    if (index == -1) return;
    final current = _clients[index];
    final double balanceBefore = getClientBalance(current);
    final oldBalance = current.openingBalance;
    final updated = current.copyWith(
      openingBalance: newOpeningBalance,
      isExistingClient: newOpeningBalance != 0.0,
      updatedAt: DateTime.now(),
    );
    _clients[index] = updated;
    _invalidateDerivedCaches();
    await storageService.saveClients(_clients);

    await _logAction(
      title: 'ضبط يدوي لحساب العميل',
      description: 'تم ضبط حساب العميل: ${current.name} يدوياً - الرصيد السابق: ${oldBalance.toStringAsFixed(0)} ج.م ⬅️ الرصيد الجديد: ${newOpeningBalance.toStringAsFixed(0)} ج.م ($reason)',
      actionType: 'manual_balance_adjustment',
      metadata: {
        'clientId': clientId,
        'clientName': current.name,
        'oldBalance': oldBalance,
        'newBalance': newOpeningBalance,
        'reason': reason,
        'undo': {'kind': 'edit_client', 'before': current.toMap()},
      },
    );

    await _persistAndSync();
    notifyListeners();

    final double balanceAfter = getClientBalance(updated);
    unawaited(_sendClientFinancialAutoReportToAccountsGroup(
      client: updated,
      balanceBefore: balanceBefore,
      operationTitle: 'ضبط وتسوية رصيد العميل يدوياً',
      operationAmount: (balanceAfter - balanceBefore).abs(),
      balanceAfter: balanceAfter,
      eventDate: DateTime.now(),
      notes: reason,
    ));
  }

  /// ضبط وتسوية رصيد مقدم الخدمة / الممرض يدوياً (تعديل الرصيد الافتتاحي أو مستحقات خدمة قديمة)
  Future<void> manuallyAdjustCaregiverBalance({
    required String nurseName,
    required double newOpeningBalance,
    String reason = 'ضبط يدوي لحساب مقدم الخدمة وتعديل الرصيد السابق',
  }) async {
    final cleanNurse = nurseName.trim();
    final cgIdx = _caregivers.indexWhere((c) => isNurseNameMatch(c.name, cleanNurse));
    double oldBalance = 0.0;
    Map<String, dynamic>? beforeCgMap;
    String? addedCgId;
    if (cgIdx != -1) {
      final cg = _caregivers[cgIdx];
      oldBalance = cg.openingBalance;
      beforeCgMap = cg.toMap();
      _caregivers[cgIdx] = cg.copyWith(
        openingBalance: newOpeningBalance,
        updatedAt: DateTime.now(),
      );
    } else {
      final newCode = generateNextCaregiverCode();
      final newCg = CaregiverModel(
        id: 'cg_${DateTime.now().millisecondsSinceEpoch}',
        name: cleanNurse,
        code: newCode,
        phone: '',
        dailyPrice: 0.0,
        isCurrentlyWorking: false,
        openingBalance: newOpeningBalance,
        createdBy: _currentUser?.username ?? 'wahdan',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      addedCgId = newCg.id;
      _caregivers.add(newCg);
    }
    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);

    await _logAction(
      title: 'ضبط يدوي لحساب مقدم الخدمة',
      description: 'تم ضبط حساب مقدم الخدمة: $cleanNurse يدوياً - الرصيد السابق: ${oldBalance.toStringAsFixed(0)} ج.م ⬅️ الرصيد الجديد: ${newOpeningBalance.toStringAsFixed(0)} ج.م ($reason)',
      actionType: 'manual_caregiver_balance_adjustment',
      metadata: {
        'nurseName': cleanNurse,
        'oldBalance': oldBalance,
        'newBalance': newOpeningBalance,
        'reason': reason,
        if (beforeCgMap != null)
          'undo': {'kind': 'edit_caregiver', 'before': beforeCgMap}
        else if (addedCgId != null)
          'undo': {'kind': 'add_caregiver', 'id': addedCgId},
      },
    );

    await _persistAndSync();
    notifyListeners();

    unawaited(_sendNurseFinancialAutoReportToAccountsGroup(
      nurseName: cleanNurse,
      txType: 'adjustment',
      amount: (newOpeningBalance - oldBalance).abs(),
      eventDate: DateTime.now(),
      notes: reason,
    ));
  }

  /// تبديل مقدم الخدمة لحالة في وسط الأسبوع بسلاسة مع تسوية المنقضي وتحويل المتبقي
  /// ويدعم تقسيم يوم التبديل بين الممرضتين (تسليم + استلام) بحساب أوتوماتيك بالساعة دون مضاعفة سعر العميل
  Future<int> swapCaregiverMidWeek({
    required String clientId,
    required String oldNurseName,
    required String newNurseName,
    required DateTime effectiveDate,
    String? swapTimeLabel,
    double? newNurseDailyPrice,
    double? newClientDailyPrice,
    DateTime? clientPriceEffectiveDate,
    String? newNursePhone,
    String? newNurseNationalId,
    String? newNurseQualification,
    bool createCaregiverIfMissing = false,
    String reason = 'تبديل مقدم الخدمة',
    bool splitHandoverDay = false,
    String? outgoingStartTime,
    String? outgoingEndTime,
    String? incomingStartTime,
    String? incomingEndTime,
    double? outgoingHours,
    double? incomingHours,
    double? outgoingNursePriceOverride,
    double? incomingNursePriceOverride,
  }) async {
    final clientIndex = _clients.indexWhere((c) => c.id == clientId);
    if (clientIndex == -1) return 0;
    final client = _clients[clientIndex];
    final swapBeforeClientMap = client.toMap();
    final swapBeforeClientDays = _serviceDays.where((d) => d.clientId == clientId).map((d) => d.toMap()).toList();
    final swapBeforeDayIds = _serviceDays.where((d) => d.clientId == clientId).map((d) => d.id).toSet();
    final swapBeforeCaregiversMaps = <Map<String, dynamic>>[];
    final swapAddedCaregiverIds = <String>[];
    final oldCgSnapshot = findCaregiverByName(oldNurseName.trim());
    if (oldCgSnapshot != null) swapBeforeCaregiversMaps.add(oldCgSnapshot.toMap());
    final newCgSnapshot = findCaregiverByName(newNurseName.trim());
    if (newCgSnapshot != null && newCgSnapshot.id != oldCgSnapshot?.id) {
      swapBeforeCaregiversMaps.add(newCgSnapshot.toMap());
    }

    final effectiveNorm = DateTime(effectiveDate.year, effectiveDate.month, effectiveDate.day);
    final effectiveClientPriceNorm = clientPriceEffectiveDate != null
        ? DateTime(clientPriceEffectiveDate.year, clientPriceEffectiveDate.month, clientPriceEffectiveDate.day)
        : effectiveNorm;
    final cleanSwapTime = (swapTimeLabel ?? '').trim();
    final trimmedNewName = newNurseName.trim();
    if (trimmedNewName.isEmpty) return 0;

    // 0. إنشاء ملف كادر جديد تلقائياً إذا طلب المستخدم وكان غير مكود
    CaregiverModel? existingNewCg = findCaregiverByName(trimmedNewName);
    if (existingNewCg == null && createCaregiverIfMissing) {
      final cleanPhone = newNursePhone != null ? CaregiverModel.normalizeEgyptianPhone(newNursePhone) : '';
      final cleanNid = newNurseNationalId != null ? _toWesternDigits(newNurseNationalId).replaceAll(RegExp(r'[^0-9]'), '') : '';
      final nextCode = generateNextCaregiverCode();
      final created = CaregiverModel(
        id: 'cg_${DateTime.now().millisecondsSinceEpoch}',
        code: nextCode,
        name: trimmedNewName,
        nationalId: cleanNid,
        phone: cleanPhone,
        qualification: (newNurseQualification ?? '').trim(),
        dailyPrice: newNurseDailyPrice ?? client.nurseDailyPrice,
        hasWorkedWithUs: true,
        pastClients: [client.name],
        isCurrentlyWorking: true,
        currentClientName: client.name,
        workStartDate: effectiveNorm,
        createdBy: _currentUser?.username ?? 'wahdan',
      );
      _caregivers.add(created);
      swapAddedCaregiverIds.add(created.id);
      existingNewCg = created;
      _invalidateDerivedCaches();
    }

    final cleanNewNurse = existingNewCg != null ? existingNewCg.name : getCanonicalNurseName(trimmedNewName);
    final effectiveNewNursePrice = newNurseDailyPrice ?? client.nurseDailyPrice;
    final effectiveNewClientPrice = newClientDailyPrice ?? client.dailyPrice;
    final bool clientPriceChanged = newClientDailyPrice != null && (newClientDailyPrice - client.dailyPrice).abs() > 0.01;
    final cleanOldNurse = oldNurseName.trim().isEmpty ? 'غير محدد' : oldNurseName.trim();

    // 1. تثبيت الأيام المنقضية قبل تاريخ التبديل (وقبل تاريخ سعر العميل إن كان أقدم) على الممرض القديم والأسعار القديمة
    final earliestFreezeCutoff = (clientPriceChanged && effectiveClientPriceNorm.isBefore(effectiveNorm))
        ? effectiveClientPriceNorm
        : effectiveNorm;
    _freezeUnloggedDaysBeforeDate(client, earliestFreezeCutoff, cleanOldNurse, client.nurseDailyPrice);
    // إذا كان تاريخ سعر العميل بعد تاريخ التبديل، نثبت أيام الفترة الوسطى بسعر العميل القديم والممرض الجديد
    if (clientPriceChanged && effectiveClientPriceNorm.isAfter(effectiveNorm)) {
      _freezeUnloggedDaysBeforeDate(client, effectiveClientPriceNorm, cleanNewNurse, effectiveNewNursePrice);
    }

    // 2. تحديث الورديات المسجلة من تاريخ التبديل فصاعداً (الممرض + أجر الممرض + التوقيت) وتحديث سعر العميل من تاريخه المحدد
    int modifiedDaysCount = 0;
    final dateFmt = ArabicDateFmt.date;
    final bool oldWasUnassigned = cleanOldNurse == 'غير محدد' || cleanOldNurse == 'متغير';
    final bool shouldSplitToday = splitHandoverDay && !oldWasUnassigned && !isNurseNameMatch(cleanOldNurse, cleanNewNurse);

    for (int i = 0; i < _serviceDays.length; i++) {
      final day = _serviceDays[i];
      if (day.clientId == clientId && day.shiftType != 'day_off') {
        final dNorm = DateTime(day.date.year, day.date.month, day.date.day);
        if (shouldSplitToday && dNorm == effectiveNorm) {
          continue; // سيتم إنشاء سجلي التسليم والاستلام المشتركين ليوم التبديل بالأسفل
        }
        final bool applyNurse = !dNorm.isBefore(effectiveNorm) &&
            (oldWasUnassigned || day.nurseName.trim().isEmpty || isNurseNameMatch(day.nurseName, cleanOldNurse));
        final bool applyClientPrice = clientPriceChanged && !dNorm.isBefore(effectiveClientPriceNorm);
        if (applyNurse || applyClientPrice) {
          final timeSuffix = cleanSwapTime.isNotEmpty ? ' الساعة $cleanSwapTime' : '';
          final noteExtra = 'تبديل تمريض ${dateFmt.format(effectiveDate)}$timeSuffix: من $cleanOldNurse إلى $cleanNewNurse'
              '${applyClientPrice ? ' (سعر العميل: ${effectiveNewClientPrice.toStringAsFixed(0)} ج من ${dateFmt.format(effectiveClientPriceNorm)})' : ''}'
              '${reason.trim().isNotEmpty ? ' ($reason)' : ''}';
          _serviceDays[i] = day.copyWith(
            nurseName: applyNurse ? cleanNewNurse : day.nurseName,
            nursePrice: applyNurse ? effectiveNewNursePrice : day.nursePrice,
            clientPrice: applyClientPrice ? effectiveNewClientPrice : day.clientPrice,
            startTime: (applyNurse && cleanSwapTime.isNotEmpty && dNorm == effectiveNorm) ? cleanSwapTime : day.startTime,
            notes: day.notes.isNotEmpty ? '${day.notes} | $noteExtra' : noteExtra,
          );
          modifiedDaysCount++;
        }
      }
    }

    // 2.5. في حالة «يوم تبديل مشترك بين ممرضتين»: إنشاء سجلين في نفس اليوم (تسليم المغادرة + استلام الجديدة) بحساب أوتوماتيك بالساعة
    if (shouldSplitToday) {
      // إزالة أي سجلات قديمة غير مقسّمة في نفس يوم التبديل لمنع التضارب
      for (int i = _serviceDays.length - 1; i >= 0; i--) {
        final d = _serviceDays[i];
        if (d.clientId == clientId && _dateKey(d.date) == _dateKey(effectiveNorm)) {
          if (!_deletedIds.contains(d.id)) _deletedIds.add(d.id);
          _serviceDays.removeAt(i);
        }
      }
      final double fullHours = standardShiftHoursForType(client.serviceType);
      final String outStart = (outgoingStartTime ?? '').trim().isNotEmpty ? outgoingStartTime!.trim() : '08:00 ص';
      final String outEnd = (outgoingEndTime ?? '').trim().isNotEmpty
          ? outgoingEndTime!.trim()
          : (cleanSwapTime.isNotEmpty ? cleanSwapTime : '08:00 م');
      final String inStart = (incomingStartTime ?? '').trim().isNotEmpty ? incomingStartTime!.trim() : outEnd;
      final String inEnd = (incomingEndTime ?? '').trim().isNotEmpty ? incomingEndTime!.trim() : outStart;

      final double calcOutHrs = (outgoingHours != null && outgoingHours > 0)
          ? outgoingHours.clamp(0.5, fullHours)
          : computeDurationHoursFromLabels(outStart, outEnd, fallbackHours: fullHours / 2);
      final double calcInHrs = (incomingHours != null && incomingHours > 0)
          ? incomingHours.clamp(0.5, fullHours)
          : (fullHours - calcOutHrs).clamp(0.5, fullHours);

      final double dayClientPrice = (clientPriceChanged && !effectiveNorm.isBefore(effectiveClientPriceNorm))
          ? effectiveNewClientPrice
          : client.dailyPrice;
      final double totalSplitHrs = (calcOutHrs + calcInHrs) > 0 ? (calcOutHrs + calcInHrs) : fullHours;
      final double outClientShare = (dayClientPrice * (calcOutHrs / totalSplitHrs)).roundToDouble();
      final double inClientShare = (dayClientPrice - outClientShare).clamp(0.0, dayClientPrice);

      final double outNursePay = outgoingNursePriceOverride ??
          (client.nurseDailyPrice * (calcOutHrs / fullHours)).roundToDouble();
      final double inNursePay = incomingNursePriceOverride ??
          (effectiveNewNursePrice * (calcInHrs / fullHours)).roundToDouble();

      final nowStamp = DateTime.now();
      final outgoingRecord = ServiceDayModel(
        id: 'day_${_uuid.v4().substring(0, 8)}',
        clientId: clientId,
        clientName: client.name,
        date: effectiveNorm,
        nurseName: getCanonicalNurseName(cleanOldNurse),
        shiftType: client.serviceType,
        clientPrice: outClientShare,
        nursePrice: outNursePay,
        startTime: outStart,
        endTime: outEnd,
        hoursCount: double.parse(calcOutHrs.toStringAsFixed(1)),
        isHandoverSplit: true,
        handoverRole: 'outgoing',
        notes: '🔄 يوم تبديل (تسليم إلى $cleanNewNurse) • ${calcOutHrs.toStringAsFixed(calcOutHrs % 1 == 0 ? 0 : 1)} ساعة${reason.trim().isNotEmpty ? ' | $reason' : ''}',
        recordedBy: _currentUser?.username ?? 'wahdan',
        createdAt: nowStamp,
      );
      final incomingRecord = ServiceDayModel(
        id: 'day_${_uuid.v4().substring(0, 8)}',
        clientId: clientId,
        clientName: client.name,
        date: effectiveNorm,
        nurseName: cleanNewNurse,
        shiftType: client.serviceType,
        clientPrice: inClientShare,
        nursePrice: inNursePay,
        startTime: inStart,
        endTime: inEnd,
        hoursCount: double.parse(calcInHrs.toStringAsFixed(1)),
        isHandoverSplit: true,
        handoverRole: 'incoming',
        notes: '🔄 يوم تبديل (استلام من $cleanOldNurse) • ${calcInHrs.toStringAsFixed(calcInHrs % 1 == 0 ? 0 : 1)} ساعة${reason.trim().isNotEmpty ? ' | $reason' : ''}',
        recordedBy: _currentUser?.username ?? 'wahdan',
        createdAt: nowStamp.add(const Duration(milliseconds: 50)),
      );
      _serviceDays.insert(0, outgoingRecord);
      _serviceDays.insert(0, incomingRecord);
      modifiedDaysCount += 2;
      await storageService.saveDeletedIds(_deletedIds);
    }

    // 3. تحديث بيانات عقد الحالة اعتباراً من التبديل
    final today = DateTime.now();
    final todayNorm = DateTime(today.year, today.month, today.day);
    final timeAudit = cleanSwapTime.isNotEmpty ? ' الساعة $cleanSwapTime' : '';
    final priceNote = clientPriceChanged
        ? ' | سعر العميل: من ${client.dailyPrice.toStringAsFixed(0)} إلى ${effectiveNewClientPrice.toStringAsFixed(0)} ج اعتباراً من ${dateFmt.format(effectiveClientPriceNorm)}'
        : ' | سعر العميل ثابت (${client.dailyPrice.toStringAsFixed(0)} ج)';
    final swapAudit = '[تبديل تمريض ${dateFmt.format(effectiveDate)}$timeAudit: من ($cleanOldNurse) إلى ($cleanNewNurse) بأجر تمريض ${effectiveNewNursePrice.toStringAsFixed(0)} ج$priceNote'
        '${reason.trim().isNotEmpty ? ' - $reason' : ''}]';

    _clients[clientIndex] = client.copyWith(
      nurseAssigned: !effectiveNorm.isAfter(todayNorm.add(const Duration(days: 1))) ? cleanNewNurse : client.nurseAssigned,
      nurseDailyPrice: !effectiveNorm.isAfter(todayNorm.add(const Duration(days: 1))) ? effectiveNewNursePrice : client.nurseDailyPrice,
      dailyPrice: (clientPriceChanged && !effectiveClientPriceNorm.isAfter(todayNorm.add(const Duration(days: 1))))
          ? effectiveNewClientPrice
          : client.dailyPrice,
      notes: client.notes.isEmpty ? swapAudit : '${client.notes}\n$swapAudit',
      updatedAt: DateTime.now(),
    );

    // 4. تحديث حالة الممرض القديم والجديد في سجل الكوادر تلقائياً
    final oldCg = findCaregiverByName(cleanOldNurse);
    if (oldCg != null) {
      final oldCgIdx = _caregivers.indexWhere((c) => c.id == oldCg.id);
      if (oldCgIdx != -1) {
        final otherActive = _clients.where((c) =>
            c.id != clientId &&
            (c.status == 'active' || c.status == 'ready_to_start') &&
            isNurseNameMatch(c.nurseAssigned, oldCg.name)).toList();
        final updatedPast = List<String>.from(oldCg.pastClients);
        if (!updatedPast.contains(client.name)) updatedPast.add(client.name);
        _caregivers[oldCgIdx] = oldCg.copyWith(
          hasWorkedWithUs: true,
          pastClients: updatedPast,
          isCurrentlyWorking: otherActive.isNotEmpty,
          currentClientName: otherActive.isNotEmpty ? otherActive.first.name : null,
          clearCurrentClient: otherActive.isEmpty,
          workStopDate: otherActive.isEmpty ? effectiveNorm : oldCg.workStopDate,
          updatedAt: DateTime.now(),
        );
      }
    }

    final newCg = existingNewCg ?? findCaregiverByName(cleanNewNurse);
    if (newCg != null) {
      final newCgIdx = _caregivers.indexWhere((c) => c.id == newCg.id);
      if (newCgIdx != -1) {
        final updatedPast = List<String>.from(newCg.pastClients);
        if (!updatedPast.contains(client.name)) updatedPast.add(client.name);
        _caregivers[newCgIdx] = newCg.copyWith(
          hasWorkedWithUs: true,
          pastClients: updatedPast,
          isCurrentlyWorking: true,
          currentClientName: client.name,
          workStartDate: effectiveNorm,
          clearWorkStopDate: true,
          dailyPrice: newCg.dailyPrice <= 0 ? effectiveNewNursePrice : newCg.dailyPrice,
          updatedAt: DateTime.now(),
        );
      }
    }

    await storageService.saveServiceDays(_serviceDays);
    await storageService.saveClients(_clients);
    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);

    final swapAddedDayIds = _serviceDays
        .where((d) => d.clientId == clientId && !swapBeforeDayIds.contains(d.id))
        .map((d) => d.id)
        .toList();

    await _logAction(
      title: 'تبديل التمريض للحالة',
      description: 'تم تبديل التمريض لحالة ${client.name} من ($cleanOldNurse) إلى ($cleanNewNurse) بسعر تمريض ${effectiveNewNursePrice.toStringAsFixed(0)} ج$priceNote اعتباراً من ${dateFmt.format(effectiveDate)}',
      actionType: 'swap_caregiver',
      metadata: {
        'clientId': clientId,
        'clientName': client.name,
        'oldNurse': cleanOldNurse,
        'newNurse': cleanNewNurse,
        'newNurseDailyPrice': effectiveNewNursePrice,
        'newClientDailyPrice': effectiveNewClientPrice,
        'clientPriceChanged': clientPriceChanged,
        'effectiveDate': effectiveDate.toIso8601String(),
        'modifiedDaysCount': modifiedDaysCount,
        'undo': {
          'kind': 'client_and_shifts',
          'beforeClient': swapBeforeClientMap,
          'beforeServiceDays': swapBeforeClientDays,
          'addedServiceDayIds': swapAddedDayIds,
          'beforeCaregivers': swapBeforeCaregiversMaps,
          'addedCaregiverIds': swapAddedCaregiverIds,
        },
      },
    );

    await _persistAndSync();
    notifyListeners();
    return modifiedDaysCount;
  }

  /// تقرير كشف تقفيل الحسابات الأسبوعي أو الشهري لمقدمي الخدمة والعملاء
  WeeklyMonthlySettlementReport getSettlementReportData({
    required DateTime startDate,
    required DateTime endDate,
    String periodType = 'weekly',
    String? customTitle,
  }) {
    final startNorm = DateTime(startDate.year, startDate.month, startDate.day);
    final endNorm = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);

    final dateFormat = ArabicDateFmt.date;
    final title = customTitle ??
        (periodType == 'weekly'
            ? 'كشف التقفيل الأسبوعي لمقدمي الخدمة والعملاء (المنتهي بالخميس ${dateFormat.format(endDate)})'
            : 'كشف التقفيل الشهري لمقدمي الخدمة والعملاء (${dateFormat.format(startNorm)} - ${dateFormat.format(endDate)})');

    // 1. أطقم التمريض
    final List<CaregiverSettlementItem> caregiverItems = [];
    final allNurses = allNurseNames;

    for (var nurse in allNurses) {
      final allShifts = getNurseShifts(nurse);
      final periodShifts = allShifts.where((s) {
        final d = DateTime(s.date.year, s.date.month, s.date.day);
        return !d.isBefore(startNorm) && !d.isAfter(endNorm);
      }).toList();

      final allTrans = getNurseTransactions(nurse);
      final periodTrans = allTrans.where((t) {
        final d = DateTime(t.date.year, t.date.month, t.date.day);
        return !d.isBefore(startNorm) && !d.isAfter(endNorm);
      }).toList();

      final cg = findCaregiverByName(nurse);
      // الفترة تحسب ورديات وسلف ومنصرفات الفترة فقط لمنع تكرار الرصيد الافتتاحي في كل أسبوع وتشويه ربح الأسبوع
      // أما الرصيد التراكمي (allTimeRem) فيشمل الرصيد الافتتاحي وكامل الحساب التاريخي بدقة
      final earned = periodShifts.fold(0.0, (sum, s) => sum + s.nursePrice);
      final advances = periodTrans.where((t) => t.type == 'advance').fold(0.0, (sum, t) => sum + t.amount);
      final payouts = periodTrans.where((t) => t.type == 'payout').fold(0.0, (sum, t) => sum + t.amount);
      final periodNetDue = earned - advances - payouts;
      final allTimeRem = getNurseRemainingBalance(nurse);

      final clientNames = periodShifts.map((s) => s.clientName).toSet().toList();

      if (periodShifts.isNotEmpty || advances > 0 || payouts > 0 || allTimeRem.abs() > 0.01) {
        caregiverItems.add(CaregiverSettlementItem(
          nurseName: nurse,
          nurseCode: cg?.code,
          nursePhone: cg?.phone,
          clientNames: clientNames,
          shiftsCount: periodShifts.length,
          dailyRate: periodShifts.isNotEmpty ? periodShifts.first.nursePrice : (cg?.dailyPrice ?? 0.0),
          totalEarned: earned,
          advances: advances,
          payouts: payouts,
          periodNetDue: periodNetDue,
          allTimeRemaining: allTimeRem,
          shifts: periodShifts,
        ));
      }
    }

    // 2. العملاء والحالات
    final List<ClientSettlementItem> clientItems = [];

    for (var client in _clients) {
      final effectiveClientDays = getEffectiveClientServiceDays(client);
      final periodDays = effectiveClientDays.where((d) {
        final dLocal = d.date.toLocal();
        final dt = DateTime(dLocal.year, dLocal.month, dLocal.day);
        return !dt.isBefore(startNorm) && !dt.isAfter(endNorm);
      }).toList();

      final int daysInPeriod = periodDays.length;
      final double periodAccrued = periodDays.fold(0.0, (sum, d) => sum + d.clientPrice);

      final periodPayments = _payments.where((p) {
        final d = DateTime(p.paymentDate.year, p.paymentDate.month, p.paymentDate.day);
        return p.clientId == client.id && !d.isBefore(startNorm) && !d.isAfter(endNorm);
      }).fold(0.0, (sum, p) => sum + p.amount);

      final periodRemaining = periodAccrued - periodPayments;
      final allTimeBalance = getClientBalance(client);

      if (daysInPeriod > 0 || periodPayments > 0 || client.status == 'active' || allTimeBalance.abs() > 0.01) {
        clientItems.add(ClientSettlementItem(
          client: client,
          daysServedInPeriod: daysInPeriod,
          dailyPrice: client.dailyPrice,
          periodAccruedCost: periodAccrued,
          periodCollected: periodPayments,
          periodRemaining: periodRemaining,
          allTimeBalance: allTimeBalance,
        ));
      }
    }

    return WeeklyMonthlySettlementReport(
      startDate: startNorm,
      endDate: endNorm,
      periodType: periodType,
      title: title,
      caregivers: caregiverItems,
      clients: clientItems,
    );
  }

  /// تسجيل سلفة أو دفعة مستحقات للممرض مع ربط العميل المسجل في النظام تلقائياً
  Future<void> recordNurseTransaction({
    required String nurseName,
    required double amount,
    required DateTime date,
    required String type, // 'advance' (سلفة) | 'payout' (صرف مستحقات)
    String paymentChannel = 'bank', // الخزنة التلقائية الحساب البنكي
    String notes = '',
    String? clientId,
    String? clientName,
  }) async {
    // حارس حماية: منع حفظ أي حركة تمريض فارغة أو بدون مبلغ صحيح إطلاقاً
    if (nurseName.trim().isEmpty || amount <= 0) {
      return;
    }
    // Integrity guard: ensure clientId and clientName ALWAYS match each other accurately!
    String? resolvedClientId = (clientId != null && clientId.trim().isNotEmpty) ? clientId.trim() : null;
    String? resolvedClientName = (clientName != null && clientName.trim().isNotEmpty) ? clientName.trim() : null;
    if (resolvedClientId != null) {
      final byId = _clients.where((c) => c.id == resolvedClientId).firstOrNull;
      if (byId != null) {
        resolvedClientName = byId.name;
      }
    } else if (resolvedClientName != null) {
      final byName = _clients.where((c) => _normalizeArabic(c.name) == _normalizeArabic(resolvedClientName!)).firstOrNull;
      if (byName != null) {
        resolvedClientId = byName.id;
        resolvedClientName = byName.name;
      }
    }

    final canonicalNurse = getCanonicalNurseName(nurseName.trim());
    final transId = 'ntr_${_uuid.v4().substring(0, 8)}';
    final newTrans = NurseTransactionModel(
      id: transId,
      nurseName: canonicalNurse,
      amount: amount,
      date: date,
      type: type,
      paymentChannel: paymentChannel,
      notes: notes.trim(),
      recordedBy: _currentUser?.username ?? 'wahdan',
      clientId: resolvedClientId,
      clientName: resolvedClientName,
      createdAt: DateTime.now(),
    );

    _nurseTransactions.insert(0, newTrans);

    // Record as company expense to maintain accurate treasury cash flow
    final clientPart = (resolvedClientName != null && resolvedClientName.isNotEmpty) ? ' (العميل: $resolvedClientName)' : '';
    final expenseTitle = type == 'advance'
        ? 'سلفة تمريض: $canonicalNurse$clientPart'
        : 'صرف مستحقات تمريض: $canonicalNurse$clientPart';

    final expNotes = [
      if (notes.trim().isNotEmpty) notes.trim(),
      if (resolvedClientName != null && resolvedClientName.isNotEmpty) 'العميل: $resolvedClientName',
    ].join(' | ');

    final newExpense = ExpenseModel(
      id: 'exp_${transId.substring(4)}',
      title: expenseTitle,
      category: type == 'advance' ? 'nurse_advance' : 'nurse_dues',
      amount: amount,
      expenseDate: date,
      paymentChannel: paymentChannel,
      notes: expNotes,
      recordedBy: _currentUser?.username ?? 'wahdan',
      relatedClientId: resolvedClientId,
      createdAt: DateTime.now(),
    );

    _expenses.insert(0, newExpense);
    final actTitle = type == 'advance' ? 'تسجيل سلفة تمريض' : 'صرف مستحقات تمريض';
    await _logAction(
      title: actTitle,
      description: 'تم $actTitle للممرض: $canonicalNurse بمبلغ ${amount.toStringAsFixed(0)} ج.م (${_getChannelArabic(paymentChannel)})$clientPart',
      actionType: type == 'advance' ? 'nurse_advance' : 'nurse_payout',
      metadata: {
        'nurseName': canonicalNurse,
        'amount': amount,
        'clientId': resolvedClientId,
        'clientName': resolvedClientName,
        'undo': {'kind': 'add_nurse_tx', 'id': transId, 'expenseId': newExpense.id},
      },
    );
    await _persistAndSync();

    // إرسال تلقائي فوري إلى جروب واتساب «حسابات Elite» بحركة مقدم الخدمة المالية
    unawaited(_sendNurseFinancialAutoReportToAccountsGroup(
      nurseName: canonicalNurse,
      txType: type,
      amount: amount,
      eventDate: date,
      clientId: resolvedClientId,
      clientName: resolvedClientName,
      paymentChannel: paymentChannel,
      notes: notes.trim(),
    ));
  }

  /// صرف حساب تمريض بنفس بساطة شيت الإكسيل:
  /// يُدخل المستخدم (إجمالي المستحق) و(خصم السلفة)، فيخرج من الخزينة الصافي فقط (المبلغ − خصم السلفة)
  /// مع تسجيل التفاصيل الكاملة للفترة (من/إلى تاريخ + عدد الأيام) بدون أي ازدواجية محاسبية.
  Future<void> recordNursePayoutWithAdvanceDeduction({
    required String nurseName,
    required double grossAmount,
    double advanceDeducted = 0.0,
    required DateTime date,
    String paymentChannel = 'bank',
    String notes = '',
    String? clientId,
    String? clientName,
    DateTime? periodFrom,
    DateTime? periodTo,
    int? daysCount,
  }) async {
    final safeAdvance = advanceDeducted.clamp(0.0, grossAmount);
    final netCashOut = (grossAmount - safeAdvance).clamp(0.0, double.infinity);

    final fmt = ArabicDateFmt.date;
    final parts = <String>[];
    if (periodFrom != null && periodTo != null) {
      parts.add('الفترة: ${fmt.format(periodFrom)} ← ${fmt.format(periodTo)}');
    } else if (periodTo != null) {
      parts.add('حتى: ${fmt.format(periodTo)}');
    }
    if (daysCount != null && daysCount > 0) {
      parts.add('$daysCount يوم');
    }
    if (safeAdvance > 0) {
      parts.add('إجمالي مستحق ${grossAmount.toStringAsFixed(0)} ج − خصم سلفة ${safeAdvance.toStringAsFixed(0)} ج = صافي منصرف ${netCashOut.toStringAsFixed(0)} ج');
    }
    if (notes.trim().isNotEmpty) {
      parts.add(notes.trim());
    }

    await recordNurseTransaction(
      nurseName: nurseName,
      amount: netCashOut,
      date: date,
      type: 'payout',
      paymentChannel: paymentChannel,
      notes: parts.join(' | '),
      clientId: clientId,
      clientName: clientName,
    );
  }

  // ==========================================
  // --- Establishment Debt Ledger (مديونية مصاريف التأسيس) ---
  // ==========================================

  Future<void> addEstablishmentDebtTransaction({
    required DateTime date,
    required String partnerUsername, // 'shimaa' | 'zezo'
    required double amount,
    String type = 'payment', // 'payment' | 'addition'
    String method = 'from_distribution', // 'from_distribution' | 'direct_transfer'
    String monthLabel = '',
    String notes = '',
  }) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    final pName = partnerUsername == 'shimaa' ? 'أ/ شيماء' : 'أ/ محمد عبدالعزيز';
    final tx = EstablishmentDebtTransaction(
      id: 'est_${_uuid.v4().substring(0, 8)}',
      date: date,
      partnerUsername: partnerUsername,
      partnerName: pName,
      type: type,
      amount: amount,
      method: method,
      monthLabel: monthLabel.trim(),
      notes: notes.trim(),
    );
    final updatedList = [tx, ..._establishmentDebt.transactions];
    updatedList.sort((a, b) => b.date.compareTo(a.date));
    _establishmentDebt = _establishmentDebt.copyWith(transactions: updatedList);
    await _logAction(
      title: type == 'payment' ? 'سداد مديونية التأسيس' : 'إضافة على مديونية التأسيس',
      description: 'تم تسجيل ${tx.typeArabic} على $pName بقيمة ${amount.toStringAsFixed(0)} ج.م (${tx.methodArabic})',
      actionType: 'establishment_debt',
    );
    await _persistAndSync();
  }

  Future<void> deleteEstablishmentDebtTransaction(String txId) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    if (!_deletedIds.contains(txId)) _deletedIds.add(txId);
    final updatedList = _establishmentDebt.transactions.where((t) => t.id != txId).toList();
    _establishmentDebt = _establishmentDebt.copyWith(transactions: updatedList);
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
  }

  Future<void> deleteNurseTransaction(String id) async {
    if (!canEditAnyData && !isAccountant && !isManager) return;
    String targetNurse = 'ممرض';
    double targetAmount = 0.0;
    Map<String, dynamic>? beforeNtrMap;
    for (final t in _nurseTransactions) {
      if (t.id == id) {
        targetNurse = t.nurseName;
        targetAmount = t.amount;
        beforeNtrMap = t.toMap();
        break;
      }
    }
    if (!_deletedIds.contains(id)) {
      _deletedIds.add(id);
    }
    final expId = 'exp_${id.substring(4)}';
    final beforeExp = _expenses.where((e) => e.id == expId).firstOrNull?.toMap();
    if (!_deletedIds.contains(expId)) {
      _deletedIds.add(expId);
    }
    _nurseTransactions.removeWhere((t) => t.id == id);
    _expenses.removeWhere((e) => e.id == expId);
    await _logAction(
      title: 'حذف معاملة تمريض',
      description: 'تم حذف معاملة للممرض: $targetNurse بقيمة ${targetAmount.toStringAsFixed(0)} ج.م',
      actionType: 'nurse_trans',
      metadata: {
        'amount': targetAmount,
        if (beforeNtrMap != null)
          'undo': {
            'kind': 'delete_nurse_tx',
            'before': beforeNtrMap,
            if (beforeExp != null) 'beforeExpense': beforeExp,
          },
      },
    );
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
  }

  /// إلغاء وتصفير حساب مقدم خدمة من حسابات وسلف التمريض بالكامل
  /// [refundToTreasury]: إذا كان صحيحاً يتم رد المبالغ المنصرفة إلى رصيد الخزينة/البنك بحذف المصروفات المرتبطة
  /// إذا كان خطأ يتم إبقاء المصروفات مقيدة في الخزينة كمصروف فعلي دون ردها
  Future<void> cancelNurseAccount({
    required String nurseName,
    required bool refundToTreasury,
    bool resetOpeningBalance = true,
    bool unassignFromClients = true,
  }) async {
    if (!canEditAnyData) return;
    final cleanNurse = nurseName.trim();
    if (cleanNurse.isEmpty) return;

    // 1. المعاملات المالية والسلف والمدفوعات
    final matchingTrans = _nurseTransactions
        .where((t) => isNurseNameMatch(t.nurseName, cleanNurse))
        .toList();

    double totalAdvances = 0.0;
    double totalPayouts = 0.0;

    for (final t in matchingTrans) {
      if (t.type == 'advance') totalAdvances += t.amount;
      if (t.type == 'payout') totalPayouts += t.amount;

      if (!_deletedIds.contains(t.id)) {
        _deletedIds.add(t.id);
      }

      final expId = 'exp_${t.id.substring(4)}';
      if (refundToTreasury) {
        // رد المبالغ إلى الخزينة/البنك بحذف المصروف المترتب عليها
        _expenses.removeWhere((e) => e.id == expId);
        if (!_deletedIds.contains(expId)) {
          _deletedIds.add(expId);
        }
      }
    }

    _nurseTransactions.removeWhere((t) => isNurseNameMatch(t.nurseName, cleanNurse));

    // 2. تصفير الرصيد الافتتاحي للممرض إن وُجد وطُلب
    final cgIdx = _caregivers.indexWhere((cg) => isNurseNameMatch(cg.name, cleanNurse));
    double oldOpening = 0.0;
    if (cgIdx != -1) {
      oldOpening = _caregivers[cgIdx].openingBalance;
      if (resetOpeningBalance) {
        _caregivers[cgIdx] = _caregivers[cgIdx].copyWith(
          openingBalance: 0.0,
          clearCurrentClient: unassignFromClients,
          isCurrentlyWorking: unassignFromClients ? false : _caregivers[cgIdx].isCurrentlyWorking,
          updatedAt: DateTime.now(),
        );
      }
    }

    // 3. فك ارتباط الحالات إن طُلب
    if (unassignFromClients) {
      for (int i = 0; i < _clients.length; i++) {
        if (isNurseNameMatch(_clients[i].nurseAssigned, cleanNurse)) {
          _clients[i] = _clients[i].copyWith(
            clearNurseAssigned: true,
            updatedAt: DateTime.now(),
          );
        }
      }
      await storageService.saveClients(_clients);
    }

    final refundText = refundToTreasury
        ? 'تم رد إجمالي المنصرف (${(totalAdvances + totalPayouts).toStringAsFixed(0)} ج.م) إلى رصيد الخزينة/البنك'
        : 'تم الإبقاء على خصم المنصرف (${(totalAdvances + totalPayouts).toStringAsFixed(0)} ج.م) في الخزينة دون رد';

    await _logAction(
      title: 'إلغاء وتصفير حساب مقدم خدمة',
      description: 'تم إلغاء حسابات الممرض: $cleanNurse - $refundText' +
          (oldOpening != 0.0 ? ' - تصفير رصيد افتتاحي: ${oldOpening.toStringAsFixed(0)} ج.م' : ''),
      actionType: 'cancel_nurse_account',
      metadata: {
        'nurseName': cleanNurse,
        'refundToTreasury': refundToTreasury,
        'totalAdvances': totalAdvances,
        'totalPayouts': totalPayouts,
        'oldOpeningBalance': oldOpening,
      },
    );

    await storageService.saveNurseTransactions(_nurseTransactions);
    await storageService.saveExpenses(_expenses);
    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
  }

  // ==========================================
  // --- Partner Profit Settlements & Loans (تصفية أرباح الشركاء وسلف الشركاء) ---
  // ==========================================

  /// الشركاء ونسبهم الرسمية المتفق عليها
  static const List<Map<String, dynamic>> partnerConfigs = [
    {
      'username': 'wahdan',
      'displayName': 'أ/ وهدان (المدير العام)',
      'percentage': 0.40,
    },
    {
      'username': 'shimaa',
      'displayName': 'أ/ شيماء (المتابعة والتشغيل)',
      'percentage': 0.40,
    },
    {
      'username': 'zezo',
      'displayName': 'أ/ زيزو (الحسابات والمالية)',
      'percentage': 0.20,
    },
  ];

  /// إجمالي سلف شريك محدد المتبقية
  double getPartnerActiveLoansTotal(String username) {
    return _partnerLoans
        .where((l) => l.partnerUsername == username && !l.isFullyPaid)
        .fold(0.0, (sum, l) => sum + l.remainingAmount);
  }

  /// قائمة سلف شريك محدد مرتبة من الأحدث للأقدم
  List<PartnerLoanModel> getPartnerLoansList(String username) {
    final list = _partnerLoans.where((l) => l.partnerUsername == username).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// القسط الشهري المستحق استقطاعه من أرباح الشريك في التصفية الحالية
  /// عند تفعيل «قسط واحد لكل شريك»: حتى لو كان على الشريك أكثر من قرض، يُخصم قسط قرض واحد فقط في الشهر
  double getPartnerMonthlyLoanDeduction(String username) {
    final activeLoans = _partnerLoans
        .where((l) => l.partnerUsername == username && !l.isFullyPaid)
        .toList();
    if (activeLoans.isEmpty) return 0.0;

    if (_financialSettings.singleInstallmentPerPartner) {
      final totalRem = activeLoans.fold(0.0, (s, l) => s + l.remainingAmount);
      activeLoans.sort((a, b) => a.date.compareTo(b.date));
      final primary = activeLoans.firstWhere(
        (l) => l.repaymentType == 'installments' && l.monthlyDeduction > 0,
        orElse: () => activeLoans.first,
      );
      final singleInst = primary.monthlyDeduction > 0 ? primary.monthlyDeduction : primary.remainingAmount;
      return singleInst.clamp(0.0, totalRem);
    }

    double totalDeduction = 0.0;
    for (var loan in activeLoans) {
      if (loan.repaymentType == 'single') {
        totalDeduction += loan.remainingAmount;
      } else {
        totalDeduction += loan.monthlyDeduction.clamp(0.0, loan.remainingAmount);
      }
    }
    return totalDeduction;
  }

  // =========================================================================
  // --- صلاحيات ضبط القواعد المالية وإدارة القروض وتصفير الأرصدة (وهدان + زيزو) ---
  // =========================================================================

  Future<void> updateFinancialSettings(FinancialSettingsModel updated) async {
    if (!canManageFinancialRules) return;
    _financialSettings = updated.copyWith(
      updatedAt: DateTime.now().toIso8601String(),
      updatedBy: _currentUser?.displayName ?? _currentUser?.username ?? 'الإدارة',
    );
    await storageService.saveFinancialSettings(_financialSettings);
    await _logAction(
      title: 'تعديل القواعد المالية وتوزيع الأرباح',
      description:
          'تم تحديث القواعد بواسطة ${_financialSettings.updatedBy}: احتياطي ${_financialSettings.mandatoryReserve.toStringAsFixed(0)} ج • نسب (${_financialSettings.wahdanSharePct.toStringAsFixed(0)}/${_financialSettings.shimaaSharePct.toStringAsFixed(0)}/${_financialSettings.zezoSharePct.toStringAsFixed(0)}) • الحد الأدنى لشيماء: ${_financialSettings.shimaaMinGuaranteeEnabled ? "${_financialSettings.shimaaMinGuaranteeAmount.toStringAsFixed(0)} ج" : "ملغى"}',
      actionType: 'financial_settings',
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// تعديل تفاصيل أي قرض شريك (قيمة القسط الشهري، المبلغ المسدّد، نوع السداد، الملاحظات) بدون التأثير على الخزينة
  Future<void> updatePartnerLoan({
    required String loanId,
    required double totalAmount,
    required double paidAmount,
    required double monthlyDeduction,
    required String repaymentType,
    String notes = '',
  }) async {
    if (!canManageFinancialRules) return;
    final idx = _partnerLoans.indexWhere((l) => l.id == loanId);
    if (idx == -1) return;
    final old = _partnerLoans[idx];
    final safeTotal = totalAmount.clamp(0.0, double.infinity);
    final safePaid = paidAmount.clamp(0.0, safeTotal);
    final rem = (safeTotal - safePaid).clamp(0.0, double.infinity);
    final safeMonthly = repaymentType == 'single'
        ? rem
        : (monthlyDeduction > 0 ? monthlyDeduction : rem);
    final months = safeMonthly > 0 ? (rem / safeMonthly).ceil().clamp(1, 120) : 1;

    _partnerLoans[idx] = PartnerLoanModel(
      id: old.id,
      partnerUsername: old.partnerUsername,
      partnerName: old.partnerName,
      totalAmount: safeTotal,
      date: old.date,
      repaymentType: repaymentType,
      installmentMonths: months,
      monthlyDeduction: safeMonthly,
      paidAmount: safePaid,
      paymentChannel: old.paymentChannel,
      notes: notes.trim(),
      recordedBy: old.recordedBy,
      createdAt: old.createdAt,
    );
    await _logAction(
      title: 'تعديل قرض/قسط شريك',
      description:
          'تم تعديل قرض ${old.partnerName}: المتبقي ${rem.toStringAsFixed(0)} ج • القسط الشهري ${safeMonthly.toStringAsFixed(0)} ج (بدون تأثير على الخزينة)',
      actionType: 'partner_loan',
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// دمج جميع قروض شريك معين المعلقة في قرض واحد طويل الأجل بقسط شهري موحّد (بدون التأثير على الخزينة!)
  Future<bool> mergePartnerLoansForPartner({
    required String partnerUsername,
    required double unifiedMonthlyDeduction,
  }) async {
    if (!canManageFinancialRules) return false;
    final active = _partnerLoans
        .where((l) => l.partnerUsername == partnerUsername && !l.isFullyPaid)
        .toList();
    if (active.length <= 1) return false;

    active.sort((a, b) => a.date.compareTo(b.date));
    final primary = active.first;
    final totalRem = active.fold(0.0, (s, l) => s + l.remainingAmount);
    final safeMonthly = unifiedMonthlyDeduction > 0 ? unifiedMonthlyDeduction : 1000.0;
    final months = (totalRem / safeMonthly).ceil().clamp(1, 120);

    final extraIds = active.skip(1).map((l) => l.id).toSet();
    for (final eid in extraIds) {
      if (!_deletedIds.contains(eid)) _deletedIds.add(eid);
    }
    _partnerLoans.removeWhere((l) => extraIds.contains(l.id));

    final pIdx = _partnerLoans.indexWhere((l) => l.id == primary.id);
    if (pIdx != -1) {
      _partnerLoans[pIdx] = PartnerLoanModel(
        id: primary.id,
        partnerUsername: primary.partnerUsername,
        partnerName: primary.partnerName,
        totalAmount: primary.paidAmount + totalRem,
        date: primary.date,
        repaymentType: 'installments',
        installmentMonths: months,
        monthlyDeduction: safeMonthly,
        paidAmount: primary.paidAmount,
        paymentChannel: primary.paymentChannel,
        notes: 'قروض ${primary.partnerName} الموحّدة طويلة الأجل (${totalRem.toStringAsFixed(0)} ج) — قسط واحد ${safeMonthly.toStringAsFixed(0)} ج/شهر',
        recordedBy: primary.recordedBy,
        createdAt: primary.createdAt,
      );
    }

    await storageService.saveDeletedIds(_deletedIds);
    await _logAction(
      title: 'دمج قروض شريك في قرض موحّد',
      description:
          'تم دمج ${active.length} قروض على ${primary.partnerName} بإجمالي متبقي ${totalRem.toStringAsFixed(0)} ج وقسط شهري واحد ${safeMonthly.toStringAsFixed(0)} ج (بدون تأثير على الخزينة)',
      actionType: 'partner_loan',
    );
    await _persistAndSync();
    notifyListeners();
    return true;
  }

  /// تصفير رصيد عميل ليصبح 0 ج.م تماماً عبر تعديل الرصيد الافتتاحي فقط (بدون لمس الخزينة!)
  Future<void> zeroClientBalance(String clientId, {String reason = 'تصفير رصيد العميل بواسطة الإدارة (بدون تأثير على الخزينة)'}) async {
    if (!canManageFinancialRules) return;
    final client = _clients.where((c) => c.id == clientId).firstOrNull;
    if (client == null) return;
    final currentBal = getClientBalance(client);
    final targetOpening = client.openingBalance - currentBal;
    await manuallyAdjustClientBalance(
      clientId: clientId,
      newOpeningBalance: targetOpening,
      reason: reason,
    );
  }

  /// تصفير رصيد مقدم خدمة ليصبح 0 ج.م تماماً عبر تعديل الرصيد الافتتاحي فقط (بدون لمس الخزينة!)
  Future<void> zeroCaregiverBalance(String nurseName, {String reason = 'تصفير رصيد مقدم الخدمة بواسطة الإدارة (بدون تأثير على الخزينة)'}) async {
    if (!canManageFinancialRules) return;
    final currentBal = getNurseElapsedRemainingBalance(nurseName);
    final cg = findCaregiverByName(nurseName);
    final curOpen = cg?.openingBalance ?? 0.0;
    final targetOpening = curOpen - currentBal;
    await manuallyAdjustCaregiverBalance(
      nurseName: nurseName,
      newOpeningBalance: targetOpening,
      reason: reason,
    );
  }

  /// تسجيل سلفة جديدة لأحد الشركاء
  Future<void> recordPartnerLoan({
    required String partnerUsername,
    required String partnerName,
    required double totalAmount,
    required DateTime date,
    String repaymentType = 'single', // 'single' or 'installments'
    int installmentMonths = 1,
    String paymentChannel = 'cash',
    String notes = '',
  }) async {
    final loanId = 'loan_${_uuid.v4().substring(0, 8)}';
    final months = repaymentType == 'single' ? 1 : (installmentMonths > 0 ? installmentMonths : 1);
    final monthlyDeduction = totalAmount / months;

    final newLoan = PartnerLoanModel(
      id: loanId,
      partnerUsername: partnerUsername,
      partnerName: partnerName,
      totalAmount: totalAmount,
      date: date,
      repaymentType: repaymentType,
      installmentMonths: months,
      monthlyDeduction: monthlyDeduction,
      paidAmount: 0.0,
      paymentChannel: paymentChannel,
      notes: notes.trim(),
      recordedBy: _currentUser?.username ?? 'wahdan',
      createdAt: DateTime.now(),
    );

    _partnerLoans.insert(0, newLoan);

    // Outflow from treasury
    final newExpense = ExpenseModel(
      id: 'exp_${loanId.substring(5)}',
      title: 'سلفة شريك: $partnerName',
      category: 'partner_loan',
      amount: totalAmount,
      expenseDate: date,
      paymentChannel: paymentChannel,
      notes: notes.trim(),
      recordedBy: _currentUser?.username ?? 'wahdan',
      createdAt: DateTime.now(),
    );

    _expenses.insert(0, newExpense);
    await _logAction(
      title: 'تسجيل سلفة شريك',
      description: 'تم تسجيل سلفة للشريك: $partnerName بمبلغ ${totalAmount.toStringAsFixed(0)} ج.م (${_getChannelArabic(paymentChannel)})',
      actionType: 'partner_loan',
      metadata: {
        'partnerName': partnerName,
        'amount': totalAmount,
        'undo': {'kind': 'add_partner_loan', 'id': loanId, 'expenseId': newExpense.id},
      },
    );
    await _persistAndSync();
  }

  /// حذف سلفة شريك
  Future<void> deletePartnerLoan(String loanId) async {
    if (!canEditAnyData) return;
    String targetPartner = 'شريك';
    double targetAmount = 0.0;
    Map<String, dynamic>? beforeLoanMap;
    for (final l in _partnerLoans) {
      if (l.id == loanId) {
        targetPartner = l.partnerName;
        targetAmount = l.totalAmount;
        beforeLoanMap = l.toMap();
        break;
      }
    }
    if (!_deletedIds.contains(loanId)) {
      _deletedIds.add(loanId);
    }
    final expId = 'exp_${loanId.substring(5)}';
    final beforeExp = _expenses.where((e) => e.id == expId).firstOrNull?.toMap();
    if (!_deletedIds.contains(expId)) {
      _deletedIds.add(expId);
    }
    _partnerLoans.removeWhere((l) => l.id == loanId);
    _expenses.removeWhere((e) => e.id == expId);
    await _logAction(
      title: 'حذف سلفة شريك',
      description: 'تم حذف سلفة الشريك: $targetPartner بقيمة ${targetAmount.toStringAsFixed(0)} ج.م',
      actionType: 'partner_loan',
      metadata: {
        'amount': targetAmount,
        if (beforeLoanMap != null)
          'undo': {
            'kind': 'delete_partner_loan',
            'before': beforeLoanMap,
            if (beforeExp != null) 'beforeExpense': beforeExp,
          },
      },
    );
    await storageService.saveDeletedIds(_deletedIds);
    await _persistAndSync();
  }

  /// القيمة الافتراضية المقررة للخصم لهذا الشهر من سلفة/قسط شريك محدد
  double getDefaultMonthlyDeductionForLoan(PartnerLoanModel loan) {
    if (loan.isFullyPaid) return 0.0;
    if (loan.repaymentType == 'installments') {
      return loan.monthlyDeduction < loan.remainingAmount
          ? loan.monthlyDeduction
          : loan.remainingAmount;
    }
    return loan.remainingAmount;
  }

  /// التحقق من وجود حركة صرف أو سلفة مماثلة لنفس الممرضة بنفس المبلغ في نفس اليوم لمنع التكرار بالخطأ
  NurseTransactionModel? findDuplicateSameDayNurseTx({
    required String nurseName,
    required double amount,
    required DateTime date,
    required String type,
  }) {
    final targetKey = _dateKey(date);
    for (final tx in _nurseTransactions) {
      if (tx.type == type &&
          _dateKey(tx.date) == targetKey &&
          (tx.amount - amount).abs() < 0.5 &&
          isNurseNameMatch(tx.nurseName, nurseName)) {
        return tx;
      }
    }
    return null;
  }

  /// حساب أرباح دورة 23 الشهرية وقواعد التوزيع
  /// يدعم [customLoanDeductionsByLoanId] لتحديد المبلغ المخصوم من كل سلفة/قسط على حدة (0 = مؤجل للشهر القادم دون خصمه من الربح)
  Map<String, dynamic> calculateCycle23Settlement({
    required DateTime settlementDate,
    double? customNetProfit,
    Map<String, double>? customLoanDeductionsByLoanId,
  }) {
    // Start date is 23rd of previous month
    final previousMonth = settlementDate.month == 1 ? 12 : settlementDate.month - 1;
    final previousYear = settlementDate.month == 1 ? settlementDate.year - 1 : settlementDate.year;
    final startDate = DateTime(previousYear, previousMonth, 23);
    final endDate = DateTime(settlementDate.year, settlementDate.month, 22, 23, 59, 59);

    double profit;
    double grossProfit = 0.0;
    double totalExpenses = 0.0;

    // 1. Always compute period accrued service profit for informational transparency
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final endDay = DateTime(endDate.year, endDate.month, endDate.day);
    final periodDays = allEffectiveServiceDays.where((d) {
      final dLocal = d.date.toLocal();
      final dDay = DateTime(dLocal.year, dLocal.month, dLocal.day);
      return !dDay.isBefore(startDay) && !dDay.isAfter(endDay);
    }).toList();
    grossProfit = periodDays.fold(0.0, (s, d) => s + d.companyDayProfit);

    final periodExpenses = _expenses.where((e) =>
        !isNonOperatingExpenseCategory(e.category) &&
        e.expenseDate.isAfter(startDate.subtract(const Duration(seconds: 1))) &&
        e.expenseDate.isBefore(endDate.add(const Duration(seconds: 1))));
    totalExpenses = periodExpenses.fold(0.0, (s, e) => s + e.amount);

    final breakdown = distributableProfitBreakdown;
    final double excelDistributable = (breakdown['distributableProfit'] ?? 0.0);

    if (customNetProfit != null) {
      profit = customNetProfit;
    } else {
      // Exact Excel B49 distributable profit (reconciled with treasury + client debts + partner advances - nurse liabilities - cash reserve)
      profit = excelDistributable > 0 ? excelDistributable : 0.0;
    }

    // 1. Base percentages from live FinancialSettings (default: Wahdan 40%, Shimaa 40%, Zezo 20%)
    final wahdanBase = profit * (_financialSettings.wahdanSharePct / 100.0);
    final shimaaBase = profit * (_financialSettings.shimaaSharePct / 100.0);
    final zezoBase = profit * (_financialSettings.zezoSharePct / 100.0);

    // 2. Minimum guarantee for Shimaa (CANCELLED by default — controllable from Financial Rules panel)
    double shimaaSubsidy = 0.0;
    double wahdanAdminDeduction = 0.0;
    double zezoAdminDeduction = 0.0;
    double shimaaFinal = shimaaBase;
    double wahdanFinal = wahdanBase;
    double zezoFinal = zezoBase;

    if (_financialSettings.shimaaMinGuaranteeEnabled &&
        _financialSettings.shimaaMinGuaranteeAmount > 0 &&
        profit > 0 &&
        shimaaBase < _financialSettings.shimaaMinGuaranteeAmount) {
      shimaaSubsidy = _financialSettings.shimaaMinGuaranteeAmount - shimaaBase;
      shimaaFinal = _financialSettings.shimaaMinGuaranteeAmount;
      wahdanAdminDeduction = shimaaSubsidy * 0.80;
      zezoAdminDeduction = shimaaSubsidy * 0.20;
      wahdanFinal = (wahdanBase - wahdanAdminDeduction).clamp(0.0, double.infinity);
      zezoFinal = (zezoBase - zezoAdminDeduction).clamp(0.0, double.infinity);
    }

    // 3. Partner Loans deduction (supports per-loan deduct / partial / postpone to next month)
    double computeRequestedForPartner(String username) {
      if (customLoanDeductionsByLoanId == null) {
        return getPartnerMonthlyLoanDeduction(username);
      }
      double sum = 0.0;
      for (final l in _partnerLoans) {
        if (l.partnerUsername == username && !l.isFullyPaid) {
          final raw = customLoanDeductionsByLoanId.containsKey(l.id)
              ? customLoanDeductionsByLoanId[l.id]!
              : getDefaultMonthlyDeductionForLoan(l);
          sum += raw.clamp(0.0, l.remainingAmount);
        }
      }
      return sum;
    }

    double computePostponedForPartner(String username, double actualDeducted) {
      final totalDue = getPartnerMonthlyLoanDeduction(username);
      return (totalDue - actualDeducted).clamp(0.0, double.infinity);
    }

    final wahdanLoan = computeRequestedForPartner('wahdan').clamp(0.0, wahdanFinal);
    final shimaaLoan = computeRequestedForPartner('shimaa').clamp(0.0, shimaaFinal);
    final zezoLoan = computeRequestedForPartner('zezo').clamp(0.0, zezoFinal);

    final wahdanPostponed = computePostponedForPartner('wahdan', wahdanLoan);
    final shimaaPostponed = computePostponedForPartner('shimaa', shimaaLoan);
    final zezoPostponed = computePostponedForPartner('zezo', zezoLoan);

    final wahdanBeforeEst = (wahdanFinal - wahdanLoan).clamp(0.0, double.infinity);
    final shimaaBeforeEst = (shimaaFinal - shimaaLoan).clamp(0.0, double.infinity);
    final zezoBeforeEst = (zezoFinal - zezoLoan).clamp(0.0, double.infinity);

    // 4. Establishment Debt auto-deduction for payments logged as 'from_distribution' on settlementDate
    final shimaaEstDed = _establishmentDebt
        .distributionDeductionOnDate('shimaa', settlementDate)
        .clamp(0.0, shimaaBeforeEst);
    final zezoEstDed = _establishmentDebt
        .distributionDeductionOnDate('zezo', settlementDate)
        .clamp(0.0, zezoBeforeEst);
    final wahdanEstBonus = shimaaEstDed + zezoEstDed;

    final wahdanNet = wahdanBeforeEst + wahdanEstBonus;
    final shimaaNet = (shimaaBeforeEst - shimaaEstDed).clamp(0.0, double.infinity);
    final zezoNet = (zezoBeforeEst - zezoEstDed).clamp(0.0, double.infinity);

    final totalDisbursed = wahdanNet + shimaaNet + zezoNet;
    final treasuryBefore = totalTreasuryBalance;
    final remainingTreasury = treasuryBefore - totalDisbursed;

    final reserve = effectiveCashReserveInTreasury;
    final double capitalInstallmentThisCycle = _financialSettings.allPartnerLoansFromReserve
        ? (wahdanLoan + shimaaLoan + zezoLoan)
        : shimaaLoan;
    final nextMonthCashReserve = (reserve + capitalInstallmentThisCycle).clamp(0.0, effectiveMandatoryReserve);
    final clientAdvances = totalClientAdvancesHeldByCompany;
    final unpaidCaregiverDues = totalUnpaidCaregiverDues;
    final nurseAdvanceEscrow = totalNurseAdvanceEscrowHeld;
    final companyAdvanceMargin = totalCompanyAdvanceMarginHeld;
    final totalNurseLiability = unpaidCaregiverDues + nurseAdvanceEscrow;
    // صافي الربح القابل للتوزيع وفق معادلة شيت الإكسيل (B49):
    // الخزينة + سلف الشركاء + متأخرات العملاء + سلف التمريض الزائدة − التزامات التمريض (المتبقي + المقدم) − الاحتياطي النقدي
    final safeTreasuryCash = excelDistributable;
    final isTreasurySufficient = safeTreasuryCash >= totalDisbursed;
    final safeRemainingTreasury = (treasuryBefore - totalDisbursed) +
        totalClientDebtsOwedToCompany +
        totalCaregiverOverpaidAdvances -
        totalNurseLiability -
        nextMonthCashReserve;

    return {
      'startDate': startDate,
      'endDate': endDate,
      'profit': profit,
      'grossProfit': grossProfit,
      'totalExpenses': totalExpenses,
      'totalClientDebts': totalClientDebtsOwedToCompany,
      'totalClientAdvances': clientAdvances,
      'unpaidCaregiverDues': unpaidCaregiverDues,
      'mandatoryReserve': reserve,
      'nextMonthCashReserve': nextMonthCashReserve,
      'capitalInstallmentThisCycle': capitalInstallmentThisCycle,
      'totalOpeningCapital': effectiveMandatoryReserve,
      'capitalLoanOutstanding': capitalLoanOutstanding,
      'nurseAdvanceEscrow': nurseAdvanceEscrow,
      'companyAdvanceMargin': companyAdvanceMargin,
      'safeTreasuryCash': safeTreasuryCash,
      'safeRemainingTreasury': safeRemainingTreasury,
      'isTreasurySufficient': isTreasurySufficient,
      'wahdanBase': wahdanBase,
      'wahdanAdminDeduction': wahdanAdminDeduction,
      'wahdanFinal': wahdanFinal,
      'wahdanLoan': wahdanLoan,
      'wahdanPostponed': wahdanPostponed,
      'wahdanBeforeEst': wahdanBeforeEst,
      'wahdanEstBonus': wahdanEstBonus,
      'wahdanNet': wahdanNet,
      'shimaaBase': shimaaBase,
      'shimaaSubsidy': shimaaSubsidy,
      'shimaaFinal': shimaaFinal,
      'shimaaLoan': shimaaLoan,
      'shimaaPostponed': shimaaPostponed,
      'shimaaBeforeEst': shimaaBeforeEst,
      'shimaaEstDed': shimaaEstDed,
      'shimaaNet': shimaaNet,
      'zezoBase': zezoBase,
      'zezoAdminDeduction': zezoAdminDeduction,
      'zezoFinal': zezoFinal,
      'zezoLoan': zezoLoan,
      'zezoPostponed': zezoPostponed,
      'zezoBeforeEst': zezoBeforeEst,
      'zezoEstDed': zezoEstDed,
      'zezoNet': zezoNet,
      'totalDisbursed': totalDisbursed,
      'treasuryBefore': treasuryBefore,
      'remainingTreasury': remainingTreasury,
    };
  }

  /// تنفيذ وصرف تصفية أرباح دورة 23 وتحديث الخزينة وسداد أو تأجيل أقساط وسلف الشركاء
  Future<void> executePartnerSettlement({
    required DateTime settlementDate,
    required double customNetProfit,
    String paymentChannel = 'bank', // الخزنة التلقائية الحساب البنكي
    String notes = '',
    Map<String, double>? customLoanDeductionsByLoanId,
  }) async {
    final calc = calculateCycle23Settlement(
      settlementDate: settlementDate,
      customNetProfit: customNetProfit,
      customLoanDeductionsByLoanId: customLoanDeductionsByLoanId,
    );

    final settlementId = 'settle_${_uuid.v4().substring(0, 8)}';
    final cycleTitle = 'تصفية دورة 23 ${_getMonthName(settlementDate.month)} ${settlementDate.year}';

    final List<String> postponedSummaryParts = [];
    if ((calc['wahdanPostponed'] as double? ?? 0) > 0) {
      postponedSummaryParts.add('تأجيل سلف وهدان: ${(calc['wahdanPostponed'] as double).toStringAsFixed(0)} ج');
    }
    if ((calc['shimaaPostponed'] as double? ?? 0) > 0) {
      postponedSummaryParts.add('تأجيل سلف/أقساط شيماء: ${(calc['shimaaPostponed'] as double).toStringAsFixed(0)} ج');
    }
    if ((calc['zezoPostponed'] as double? ?? 0) > 0) {
      postponedSummaryParts.add('تأجيل سلف زيزو: ${(calc['zezoPostponed'] as double).toStringAsFixed(0)} ج');
    }
    final combinedNotes = [
      if (notes.trim().isNotEmpty) notes.trim(),
      if (postponedSummaryParts.isNotEmpty) 'مؤجل للشهر القادم (${postponedSummaryParts.join(' | ')})',
    ].join(' • ');

    final settlement = PartnerSettlementModel(
      id: settlementId,
      cycleTitle: cycleTitle,
      settlementDate: settlementDate,
      startDate: calc['startDate'] as DateTime,
      endDate: calc['endDate'] as DateTime,
      companyNetProfit: calc['profit'] as double,
      wahdanBaseProfit: calc['wahdanBase'] as double,
      wahdanAdminDeduction: calc['wahdanAdminDeduction'] as double,
      wahdanLoanDeduction: calc['wahdanLoan'] as double,
      wahdanNetPayout: calc['wahdanNet'] as double,
      shimaaBaseProfit: calc['shimaaBase'] as double,
      shimaaAdminSubsidy: calc['shimaaSubsidy'] as double,
      shimaaLoanDeduction: calc['shimaaLoan'] as double,
      shimaaNetPayout: calc['shimaaNet'] as double,
      zezoBaseProfit: calc['zezoBase'] as double,
      zezoAdminDeduction: calc['zezoAdminDeduction'] as double,
      zezoLoanDeduction: calc['zezoLoan'] as double,
      zezoNetPayout: calc['zezoNet'] as double,
      totalDisbursed: calc['totalDisbursed'] as double,
      treasuryBeforePayout: calc['treasuryBefore'] as double,
      remainingTreasuryCash: calc['remainingTreasury'] as double,
      mandatoryReserve: calc['mandatoryReserve'] as double,
      clientAdvancesHeld: calc['totalClientAdvances'] as double,
      nurseAdvanceEscrow: calc['nurseAdvanceEscrow'] as double,
      safeTreasuryCash: calc['safeTreasuryCash'] as double,
      isDisbursed: true,
      notes: combinedNotes,
      recordedBy: _currentUser?.username ?? 'wahdan',
      createdAt: DateTime.now(),
    );

    _partnerSettlements.insert(0, settlement);

    // Apply loan repayments (respecting exact per-loan deduct / partial / postpone decisions)
    if (customLoanDeductionsByLoanId != null) {
      _applyLoanRepaymentByMap(
        customLoanDeductionsByLoanId,
        {
          'wahdan': calc['wahdanLoan'] as double,
          'shimaa': calc['shimaaLoan'] as double,
          'zezo': calc['zezoLoan'] as double,
        },
      );
    } else {
      _applyLoanRepayment('wahdan', calc['wahdanLoan'] as double);
      _applyLoanRepayment('shimaa', calc['shimaaLoan'] as double);
      _applyLoanRepayment('zezo', calc['zezoLoan'] as double);
    }

    // Record expense for disbursed profits
    if (settlement.totalDisbursed > 0) {
      final newExpense = ExpenseModel(
        id: 'exp_${settlementId.substring(7)}',
        title: 'صرف أرباح الشركاء ($cycleTitle)',
        category: 'partner_settlement',
        amount: settlement.totalDisbursed,
        expenseDate: settlementDate,
        paymentChannel: paymentChannel,
        notes:
            'وهدان: ${settlement.wahdanNetPayout.toStringAsFixed(0)} ج.م | شيماء: ${settlement.shimaaNetPayout.toStringAsFixed(0)} ج.م | زيزو: ${settlement.zezoNetPayout.toStringAsFixed(0)} ج.م${postponedSummaryParts.isNotEmpty ? ' • ${postponedSummaryParts.join(' | ')}' : ''}',
        recordedBy: _currentUser?.username ?? 'wahdan',
        createdAt: DateTime.now(),
      );
      _expenses.insert(0, newExpense);
    }

    await _logAction(
      title: 'اعتماد تصفية أرباح الشركاء',
      description:
          'تم اعتماد وصرف $cycleTitle - إجمالي المنصرف: ${settlement.totalDisbursed.toStringAsFixed(0)} ج.م (متبقي الخزينة: ${settlement.remainingTreasuryCash.toStringAsFixed(0)} ج.م)${postponedSummaryParts.isNotEmpty ? ' • ${postponedSummaryParts.join(' | ')}' : ''}',
      actionType: 'partner_settlement',
    );
    await _persistAndSync();
    notifyListeners();
  }

  void _applyLoanRepaymentByMap(
    Map<String, double> requestedByLoanId,
    Map<String, double> partnerMaxCap,
  ) {
    final Map<String, double> partnerRemainingCap = Map<String, double>.from(partnerMaxCap);
    for (int i = 0; i < _partnerLoans.length; i++) {
      final loan = _partnerLoans[i];
      if (loan.isFullyPaid) continue;
      final capLeft = partnerRemainingCap[loan.partnerUsername] ?? 0.0;
      if (capLeft <= 0) continue;
      final requested = requestedByLoanId.containsKey(loan.id)
          ? requestedByLoanId[loan.id]!
          : getDefaultMonthlyDeductionForLoan(loan);
      if (requested <= 0) continue; // مؤجل للشهر القادم بدون أي خصم
      final allowed = requested.clamp(0.0, loan.remainingAmount).clamp(0.0, capLeft);
      if (allowed > 0) {
        _partnerLoans[i] = loan.copyWith(paidAmount: loan.paidAmount + allowed);
        partnerRemainingCap[loan.partnerUsername] = (capLeft - allowed).clamp(0.0, double.infinity);
      }
    }
  }

  void _applyLoanRepayment(String username, double amountToDeduct) {
    if (amountToDeduct <= 0) return;
    double remainingToDeduct = amountToDeduct;
    for (int i = 0; i < _partnerLoans.length; i++) {
      if (_partnerLoans[i].partnerUsername == username && !_partnerLoans[i].isFullyPaid) {
        final currentLoan = _partnerLoans[i];
        final canDeduct = currentLoan.remainingAmount;
        final deduction = remainingToDeduct > canDeduct ? canDeduct : remainingToDeduct;
        _partnerLoans[i] = currentLoan.copyWith(
          paidAmount: currentLoan.paidAmount + deduction,
        );
        remainingToDeduct -= deduction;
        if (remainingToDeduct <= 0) break;
      }
    }
  }

  void _reverseLoanRepayment(String username, double amountToRestore) {
    if (amountToRestore <= 0) return;
    double remaining = amountToRestore;
    for (int i = _partnerLoans.length - 1; i >= 0; i--) {
      if (_partnerLoans[i].partnerUsername == username && _partnerLoans[i].paidAmount > 0) {
        final currentLoan = _partnerLoans[i];
        final restore = remaining > currentLoan.paidAmount ? currentLoan.paidAmount : remaining;
        _partnerLoans[i] = currentLoan.copyWith(
          paidAmount: (currentLoan.paidAmount - restore).clamp(0.0, currentLoan.totalAmount),
        );
        remaining -= restore;
        if (remaining <= 0) break;
      }
    }
  }

  String _getMonthName(int month) {
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
    ];
    if (month >= 1 && month <= 12) return months[month - 1];
    return '';
  }

  // ==========================================
  // --- Real-time Chat Alert & Methods (شات وتواصل أفراد الشركة) ---
  // ==========================================

  void _triggerChatMessageAlert(ChatMessageModel msg) {
    final isNurse = _currentUser?.roleType == 'nurse';

    if (_soundAlertsEnabled) {
      final osTitle = isNurse
          ? '✉️ رسالة جديدة من الإدارة (${msg.senderDisplayName})'
          : (msg.isGroupMessage ? '💬 رسالة جديدة في شات الإدارة (${msg.senderDisplayName})' : '💬 رسالة جديدة من ${msg.senderDisplayName}');
      final osBody = isNurse
          ? 'اضغط لفتح التطبيق وقراءة الرسالة'
          : 'اضغط لفتح الشات الداخلي وقراءة الرسالة';
      SoundService.showOsNotification(
        title: osTitle,
        body: osBody,
        tag: 'eg-chat-${msg.id}',
        soundType: isNurse ? 'admin_message' : 'admin_chat',
      );
      SoundService.setAppBadge(_unreadNotificationCount + _unreadChatCount);
    }

    final messenger = scaffoldMessengerKey.currentState;
    if (messenger != null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isNurse ? const Color(0xFF0F172A) : const Color(0xFF1E1B4B),
          elevation: 10,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isNurse ? const Color(0xFF10B981) : const Color(0xFF818CF8),
              width: 1.5,
            ),
          ),
          duration: const Duration(seconds: 5),
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (isNurse ? const Color(0xFF10B981) : const Color(0xFF818CF8)).withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isNurse ? Icons.lock_outline_rounded : Icons.mark_chat_unread_rounded,
                    color: isNurse ? const Color(0xFF34D399) : const Color(0xFFA5B4FC),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            isNurse
                                ? '✉️ رسالة خاصة جديدة من الإدارة'
                                : (msg.isGroupMessage ? '💬 رسالة في شات الإدارة الداخلي' : '💬 رسالة خاصة جديدة'),
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'من: ${msg.senderDisplayName}',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isNurse ? const Color(0xFF34D399) : const Color(0xFFA5B4FC),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      // لا تظهر محتويات الرسالة في الإشعار إلا في حالة فتحها (حماية الخصوصية)
                      Text(
                        isNurse
                            ? '🔒 محتوى الرسالة محمي بالخصوصية • اضغط هنا لفتح المحادثة وقراءتها'
                            : 'اضغط لفتح الشات الداخلي وقراءة الرسالة 💬',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: isNurse ? Colors.amber.shade200 : const Color(0xFFCBD5E1),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  /// إشعار بصوت عالي لمقدمي الخدمة عند نزول فرصة حالة جديدة
  void _triggerNewCaseOfferAlert(CaseOfferModel offer) {
    if (_soundAlertsEnabled) {
      // صوت عالي احتفالي + إشعار نظام على شاشة القفل لفرصة حالة تمريض جديدة
      SoundService.showOsNotification(
        title: '📢 فرصة حالة تمريض جديدة - ${offer.nurseDailyPrice.toStringAsFixed(0)} ج/يوم',
        body: '${offer.title} • ${offer.city} ${offer.area} (${offer.shiftTypeArabic})',
        tag: 'eg-offer-${offer.id}',
        soundType: 'opportunity',
      );
      SoundService.setAppBadge(openCaseOffersCount + _unreadChatCount);
    }

    final messenger = scaffoldMessengerKey.currentState;
    if (messenger != null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF064E3B),
          elevation: 10,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF34D399), width: 1.5),
          ),
          duration: const Duration(seconds: 6),
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.campaign_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '📢 فرصة وحالة تمريض جديدة متاحة لدى الشركة!',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'حالة: ${offer.title} (${offer.code}) • يومية: ${offer.nurseDailyPrice.toStringAsFixed(0)} ج • ${offer.cityRegion}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: Color(0xFFA7F3D0),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  /// جلب رسائل شات الفريق العام
  List<ChatMessageModel> get groupChatMessages {
    return _chatMessages.where((m) => m.isGroupMessage).toList();
  }

  /// جلب رسائل جروب واتساب مربوط معين (لـ وهدان وشيماء وزيزو فقط)
  List<ChatMessageModel> getWhatsAppGroupMessages(String roomId) {
    if (!canAccessWhatsAppGroups) return const [];
    return _chatMessages.where((m) => m.recipientId == roomId).toList();
  }

  // =========================================================================
  // --- إدارة جسر جروبات واتساب المستقل (وهدان • شيماء • زيزو فقط) ---
  // =========================================================================

  Future<void> refreshWhatsAppBridgeState() async {
    if (!canAccessWhatsAppGroups) return;
    final raw = await cloudSyncService.fetchWhatsAppBridgeState();
    if (raw != null) {
      _whatsappBridge = WhatsAppBridgeState.fromMap(raw);
      notifyListeners();
    }
  }

  Future<bool> connectWhatsAppSession(String username, {bool forceReconnect = false}) async {
    if (!canAccessWhatsAppGroups) return false;
    final cleanUser = username.toLowerCase().trim();
    if (cleanUser != 'wahdan' && cleanUser != 'shimaa' && cleanUser != 'zezo') return false;
    final ok = await cloudSyncService.sendWhatsAppBridgeCommand({
      'id': 'cmd_${_uuid.v4().substring(0, 8)}',
      'action': forceReconnect ? 'reconnect' : 'connect',
      'userId': cleanUser,
      'requestedBy': _currentUser?.username ?? cleanUser,
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
    if (ok) {
      Future.delayed(const Duration(seconds: 2), refreshWhatsAppBridgeState);
    }
    return ok;
  }

  Future<bool> disconnectWhatsAppSession(String username) async {
    if (!canAccessWhatsAppGroups) return false;
    final cleanUser = username.toLowerCase().trim();
    if (cleanUser != 'wahdan' && cleanUser != 'shimaa' && cleanUser != 'zezo') return false;
    final ok = await cloudSyncService.sendWhatsAppBridgeCommand({
      'id': 'cmd_${_uuid.v4().substring(0, 8)}',
      'action': 'disconnect',
      'userId': cleanUser,
      'requestedBy': _currentUser?.username ?? cleanUser,
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
    if (ok) {
      Future.delayed(const Duration(seconds: 2), refreshWhatsAppBridgeState);
    }
    return ok;
  }

  Future<bool> fetchWhatsAppGroups({String? preferredUsername}) async {
    if (!canAccessWhatsAppGroups) return false;
    final ok = await cloudSyncService.sendWhatsAppBridgeCommand({
      'id': 'cmd_${_uuid.v4().substring(0, 8)}',
      'action': 'fetch_groups',
      'userId': preferredUsername ?? _currentUser?.username ?? 'wahdan',
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
    if (ok) {
      Future.delayed(const Duration(seconds: 3), refreshWhatsAppBridgeState);
    }
    return ok;
  }

  Future<bool> addWhatsAppGroupRoom({
    required String groupJid,
    required String name,
    bool twoWaySync = true,
  }) async {
    if (!canAccessWhatsAppGroups) return false;
    final cleanJid = groupJid.trim();
    final cleanName = name.trim();
    if (cleanJid.isEmpty || cleanName.isEmpty) return false;

    final existing = List<WhatsAppGroupRoom>.from(_whatsappBridge.groupRooms);
    final idx = existing.indexWhere((r) => r.groupJid == cleanJid);
    if (idx != -1) {
      existing[idx] = existing[idx].copyWith(name: cleanName, twoWaySync: twoWaySync);
    } else {
      existing.add(
        WhatsAppGroupRoom(
          id: 'wag_${_uuid.v4().substring(0, 8)}',
          name: cleanName,
          groupJid: cleanJid,
          twoWaySync: twoWaySync,
          addedBy: _currentUser?.displayName ?? _currentUser?.username ?? 'الإدارة',
          createdAt: DateTime.now().toIso8601String(),
        ),
      );
    }

    final ok = await cloudSyncService.saveWhatsAppGroupRooms(
      existing.map((r) => r.toMap()).toList(),
    );
    if (ok) {
      _whatsappBridge = WhatsAppBridgeState(
        bridgeHeartbeatAt: _whatsappBridge.bridgeHeartbeatAt,
        whitelistOnly: _whatsappBridge.whitelistOnly,
        sessions: _whatsappBridge.sessions,
        availableGroups: _whatsappBridge.availableGroups,
        groupRooms: existing,
      );
      notifyListeners();
    }
    return ok;
  }

  Future<bool> updateWhatsAppGroupRoom(WhatsAppGroupRoom updated) async {
    if (!canAccessWhatsAppGroups) return false;
    final existing = List<WhatsAppGroupRoom>.from(_whatsappBridge.groupRooms);
    final idx = existing.indexWhere((r) => r.id == updated.id);
    if (idx == -1) return false;
    existing[idx] = updated;

    final ok = await cloudSyncService.saveWhatsAppGroupRooms(
      existing.map((r) => r.toMap()).toList(),
    );
    if (ok) {
      _whatsappBridge = WhatsAppBridgeState(
        bridgeHeartbeatAt: _whatsappBridge.bridgeHeartbeatAt,
        whitelistOnly: _whatsappBridge.whitelistOnly,
        sessions: _whatsappBridge.sessions,
        availableGroups: _whatsappBridge.availableGroups,
        groupRooms: existing,
      );
      notifyListeners();
    }
    return ok;
  }

  Future<bool> removeWhatsAppGroupRoom(String roomId) async {
    if (!canAccessWhatsAppGroups) return false;
    final existing = _whatsappBridge.groupRooms.where((r) => r.id != roomId).toList();
    final ok = await cloudSyncService.saveWhatsAppGroupRooms(
      existing.map((r) => r.toMap()).toList(),
    );
    if (ok) {
      _whatsappBridge = WhatsAppBridgeState(
        bridgeHeartbeatAt: _whatsappBridge.bridgeHeartbeatAt,
        whitelistOnly: _whatsappBridge.whitelistOnly,
        sessions: _whatsappBridge.sessions,
        availableGroups: _whatsappBridge.availableGroups,
        groupRooms: existing,
      );
      notifyListeners();
    }
    return ok;
  }

  Future<bool> testWhatsAppGroupRoom(WhatsAppGroupRoom room) async {
    if (!canAccessWhatsAppGroups) return false;
    return cloudSyncService.sendWhatsAppBridgeCommand({
      'id': 'cmd_${_uuid.v4().substring(0, 8)}',
      'action': 'test_group',
      'groupJid': room.groupJid,
      'roomName': room.name,
      'userId': _currentUser?.username ?? 'wahdan',
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// جلب رسائل جروب عرض الحالات والفرص الجديدة
  List<ChatMessageModel> get casesGroupMessages {
    return _chatMessages.where((m) => m.isCasesGroupMessage).toList();
  }

  /// جلب الرسائل الخاصة مع مستخدم معين
  List<ChatMessageModel> getDirectMessagesWith(String otherUserId, [String? otherUsername]) {
    final myId = _currentUser?.id ?? '';
    final myUser = _currentUser?.username ?? '';
    return _chatMessages.where((m) {
      if (m.isGroupMessage || m.isCasesGroupMessage) return false;
      final sentByMeToOther = (m.senderId == myId || m.senderUsername == myUser) &&
          (m.recipientId == otherUserId || (otherUsername != null && m.recipientId == otherUsername));
      final sentByOtherToMe = (m.senderId == otherUserId || (otherUsername != null && m.senderUsername == otherUsername)) &&
          (m.recipientId == myId || m.recipientId == myUser);
      return sentByMeToOther || sentByOtherToMe;
    }).toList();
  }

  /// جلب كامل سجل محادثة الممرض مع الإدارة (أ/ شيماء وأ/ وهدان)
  List<ChatMessageModel> getNurseDirectMessages(String nurseUserId) {
    return _chatMessages.where((m) {
      if (m.isGroupMessage || m.isCasesGroupMessage) return false;
      if (m.threadId == 'thread_$nurseUserId') return true;
      final involvedWithNurse = m.senderId == nurseUserId || m.recipientId == nurseUserId;
      if (!involvedWithNurse) return false;
      final involvedWithManagement = m.senderId == 'usr_shimaa' ||
          m.recipientId == 'usr_shimaa' ||
          m.senderId == 'usr_wahdan' ||
          m.recipientId == 'usr_wahdan' ||
          m.senderUsername == 'shimaa' ||
          m.recipientId == 'shimaa' ||
          m.senderUsername == 'wahdan' ||
          m.recipientId == 'wahdan' ||
          m.senderRole.contains('مدير') ||
          m.senderRole.contains('متابعة');
      return involvedWithManagement;
    }).toList();
  }

  /// جلب قائمة بكافة غرف المحادثات الخاصة مع التمريض (لـ أ/ شيماء ولـ أ/ وهدان المدير العام)
  List<Map<String, dynamic>> getAllNurseChatThreads() {
    final Map<String, Map<String, dynamic>> threads = {};

    for (var u in _users.where((u) => u.isNurse)) {
      final cg = _caregivers.where((c) => c.id == u.caregiverId || c.phone.trim() == u.phone?.trim() || c.name.trim() == u.displayName.trim()).firstOrNull;
      threads[u.id] = {
        'nurseUserId': u.id,
        'nurseName': u.displayName,
        'nursePhone': u.phone ?? cg?.phone ?? u.username,
        'caregiverCode': cg?.code ?? '',
        'caregiverId': cg?.id ?? '',
        'lastMessage': '',
        'lastMessageTime': DateTime.fromMillisecondsSinceEpoch(0),
        'unreadCount': 0,
      };
    }

    for (var c in _caregivers) {
      final user = _users.where((u) => u.caregiverId == c.id || u.phone?.trim() == c.phone.trim()).firstOrNull;
      final uid = user?.id ?? 'usr_cg_${c.id}';
      if (!threads.containsKey(uid)) {
        threads[uid] = {
          'nurseUserId': uid,
          'nurseName': c.name,
          'nursePhone': c.phone,
          'caregiverCode': c.code,
          'caregiverId': c.id,
          'lastMessage': '',
          'lastMessageTime': c.createdAt,
          'unreadCount': 0,
        };
      }
    }

    for (var m in _chatMessages) {
      if (m.isGroupMessage || m.isCasesGroupMessage) continue;
      String? nurseId;
      if (threads.containsKey(m.senderId)) {
        nurseId = m.senderId;
      } else if (threads.containsKey(m.recipientId)) {
        nurseId = m.recipientId;
      } else if (m.threadId != null && m.threadId!.startsWith('thread_')) {
        nurseId = m.threadId!.replaceFirst('thread_', '');
      }

      if (nurseId != null && threads.containsKey(nurseId)) {
        final t = threads[nurseId]!;
        final curTime = t['lastMessageTime'] as DateTime;
        if (m.timestamp.isAfter(curTime)) {
          t['lastMessage'] = m.text;
          t['lastMessageTime'] = m.timestamp;
        }
      }
    }

    final list = threads.values.toList();
    list.sort((a, b) => (b['lastMessageTime'] as DateTime).compareTo(a['lastMessageTime'] as DateTime));
    return list;
  }

  /// إرسال رسالة جديدة
  Future<void> sendChatMessage({
    required String text,
    String recipientId = 'all',
    String recipientName = 'الجميع',
    String? tag,
    String? relatedClientName,
    String? caseOfferId,
    String? threadId,
    bool isSupervisorAction = false,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;

    final isWahdan = _currentUser?.username == 'wahdan' || _currentUser?.roleType == 'manager';

    final newMsg = ChatMessageModel(
      id: 'msg_${_uuid.v4().substring(0, 8)}',
      senderId: _currentUser?.id ?? 'usr_guest',
      senderUsername: _currentUser?.username ?? 'user',
      senderDisplayName: isWahdan && isSupervisorAction
          ? 'أ/ وهدان (المدير العام) 🛡️'
          : (_currentUser?.displayName ?? 'مستخدم'),
      senderRole: _currentUser?.roleTitle ?? '',
      recipientId: recipientId,
      recipientName: recipientName,
      text: cleanText,
      tag: tag,
      relatedClientName: relatedClientName,
      caseOfferId: caseOfferId,
      threadId: threadId,
      isSupervisorAction: isSupervisorAction || (isWahdan && recipientId != 'all' && recipientId != 'cases_group'),
      timestamp: DateTime.now(),
      isRead: false,
    );

    _knownChatMessageIds.add(newMsg.id);
    _chatMessages.add(newMsg);
    if (_chatMessages.length > 300) {
      _chatMessages = _chatMessages.sublist(_chatMessages.length - 300);
    }

    await storageService.saveChatMessages(_chatMessages);
    notifyListeners();

    // If sending into a linked WhatsApp group room, also dispatch immediately to WhatsApp Bridge!
    if (canAccessWhatsAppGroups && recipientId.startsWith('wag_')) {
      final matchedRoom = _whatsappBridge.groupRooms
          .where((r) => r.id == recipientId)
          .firstOrNull;
      if (matchedRoom != null && matchedRoom.groupJid.isNotEmpty) {
        cloudSyncService.sendWhatsAppBridgeCommand({
          'id': 'cmd_${_uuid.v4().substring(0, 8)}',
          'action': 'send_group_message',
          'groupJid': matchedRoom.groupJid,
          'roomId': matchedRoom.id,
          'roomName': matchedRoom.name,
          'chatMsgId': newMsg.id,
          'text': cleanText,
          'senderUsername': _currentUser?.username ?? '',
          'senderDisplayName': _currentUser?.displayName ?? 'الإدارة',
          'createdAtMs': DateTime.now().millisecondsSinceEpoch,
        });
      }
    }

    // Push to cloud instantly
    cloudSyncService.pushData(
      clients: _clients,
      payments: _payments,
      expenses: _expenses,
      serviceDays: _serviceDays,
      nurseTransactions: _nurseTransactions,
      partnerLoans: _partnerLoans,
      partnerSettlements: _partnerSettlements,
      users: _users,
      caregivers: _caregivers,
      chatMessages: _chatMessages,
      caseOffers: _caseOffers,
      notifications: _notifications,
      managementInstructions: _managementInstructions,
      leakageAlerts: _leakageAlerts,
      deletedIds: _deletedIds,
      openingBalances: _openingBalances,
      establishmentDebt: _establishmentDebt,
    );
  }

  /// تحديد الرسائل كمقروءة
  void markChatAsRead([String? recipientId]) {
    _unreadChatCount = 0;
    notifyListeners();
  }

  // ==========================================
  // --- جروب الحالات والفرص الجديدة لمقدمي الخدمة والتمريض ---
  // ==========================================

  /// توليد كود تلقائي للحالة المعروضة (e.g. CASE-001, CASE-002...)
  String generateNextCaseOfferCode() {
    int maxNum = 0;
    for (var o in _caseOffers) {
      final digits = o.code.replaceAll(RegExp(r'[^0-9]'), '');
      final n = int.tryParse(digits);
      if (n != null && n > maxNum) {
        maxNum = n;
      }
    }
    final nextNum = maxNum + 1;
    return 'CASE-${nextNum.toString().padLeft(3, '0')}';
  }

  /// نشر حالة جديدة في جروب الفرص بواسطة أ/ شيماء أو الإدارة
  Future<void> addCaseOffer({
    required String title,
    required String patientDescription,
    required String city,
    required String area,
    String shiftType = 'hours12',
    required double nurseDailyPrice,
    String genderPreference = 'any',
    String requirements = '',
    String clientName = '',
    String clientPhone = '',
    double clientDailyPrice = 0.0,
    String? notes,
  }) async {
    final nextCode = generateNextCaseOfferCode();
    final newOffer = CaseOfferModel(
      id: 'case_${_uuid.v4().substring(0, 8)}',
      code: nextCode,
      title: title.trim(),
      patientDescription: patientDescription.trim(),
      city: city.trim(),
      area: area.trim(),
      shiftType: shiftType,
      nurseDailyPrice: nurseDailyPrice,
      genderPreference: genderPreference,
      requirements: requirements.trim(),
      clientName: clientName.trim(),
      clientPhone: clientPhone.trim(),
      clientDailyPrice: clientDailyPrice,
      status: 'open',
      postedByUserId: _currentUser?.id ?? 'usr_shimaa',
      postedByUserName: _currentUser?.displayName ?? 'أ/ شيماء',
      createdAt: DateTime.now(),
      notes: notes?.trim(),
    );

    _knownCaseOfferIds.add(newOffer.id);
    _caseOffers.insert(0, newOffer);

    // بث رسالة إعلان تلقائية في جروب الحالات المتاح للتمريض
    final announcementText = '📢 فرصة وحالة تمريض جديدة متاحة:\n'
        '• الحالة: ${newOffer.title} ($nextCode)\n'
        '• المنطقة: ${newOffer.city} - ${newOffer.area}\n'
        '• نوع الوردية: ${newOffer.shiftTypeArabic}\n'
        '• سعر التمريض اليومي: ${newOffer.nurseDailyPrice.toStringAsFixed(0)} ج.م\n'
        '• وصف الحالة: ${newOffer.patientDescription}\n'
        '👉 لمن يناسبه السعر والقدرة على التنفيذ، اضغط تقديم أو راسل أ/ شيماء على الخاص 💬';

    final announceMsg = ChatMessageModel(
      id: 'msg_${_uuid.v4().substring(0, 8)}',
      senderId: _currentUser?.id ?? 'usr_shimaa',
      senderUsername: _currentUser?.username ?? 'shimaa',
      senderDisplayName: _currentUser?.displayName ?? 'أ/ شيماء',
      senderRole: _currentUser?.roleTitle ?? 'مديرة المتابعة والتشغيل',
      recipientId: 'cases_group',
      recipientName: 'جروب الحالات والفرص',
      text: announcementText,
      tag: 'case_offer',
      caseOfferId: newOffer.id,
      timestamp: DateTime.now(),
    );
    _knownChatMessageIds.add(announceMsg.id);
    _chatMessages.add(announceMsg);

    await _logAction(
      title: 'نشر حالة جديدة في جروب الفرص',
      description: '${_currentUser?.displayName ?? "الإدارة"} قامت بنشر حالة: ${newOffer.title} ($nextCode) بسعر تمريض: ${newOffer.nurseDailyPrice.toStringAsFixed(0)} ج',
      actionType: 'case_offer_post',
      metadata: {'caseOfferId': newOffer.id, 'title': newOffer.title},
    );

    await _persistAndSync();
  }

  /// تعديل بيانات حالة معروضة
  Future<void> updateCaseOffer(CaseOfferModel updated) async {
    final idx = _caseOffers.indexWhere((o) => o.id == updated.id);
    if (idx != -1) {
      _caseOffers[idx] = updated.copyWith(updatedAt: DateTime.now());
      await _logAction(
        title: 'تعديل حالة في جروب الفرص',
        description: 'تم تعديل بيانات الحالة: ${updated.title} (${updated.code})',
        actionType: 'case_offer_edit',
        metadata: {'caseOfferId': updated.id},
      );
      await _persistAndSync();
    }
  }

  /// حذف حالة معروضة
  Future<void> deleteCaseOffer(String id) async {
    final removed = _caseOffers.where((o) => o.id == id).firstOrNull;
    if (removed != null) {
      _caseOffers.removeWhere((o) => o.id == id);
      _deletedIds.add(id);
      await _logAction(
        title: 'حذف حالة من جروب الفرص',
        description: 'تم حذف الحالة: ${removed.title} (${removed.code})',
        actionType: 'case_offer_delete',
        metadata: {'caseOfferId': id},
      );
      await _persistAndSync();
    }
  }

  /// تقديم مقدم الخدمة على الحالة وإرسال رسالة خاصة فورية لـ أ/ شيماء
  Future<void> applyForCaseOffer({
    required String caseOfferId,
    required String notes,
  }) async {
    final idx = _caseOffers.indexWhere((o) => o.id == caseOfferId);
    if (idx == -1) throw 'الحالة المعروضة غير موجودة أو تم حذفها';

    final offer = _caseOffers[idx];
    final cg = currentNurseCaregiver;
    final nurseUser = _currentUser;
    final nurseName = cg?.name ?? nurseUser?.displayName ?? 'مقدم خدمة';
    final nurseId = cg?.id ?? nurseUser?.caregiverId ?? nurseUser?.id ?? 'cg_temp';
    final nursePhone = cg?.phone ?? nurseUser?.phone ?? nurseUser?.username ?? '';
    final nurseUserId = nurseUser?.id ?? 'usr_cg_$nurseId';

    if (offer.applicants.any((a) => a.caregiverId == nurseId || a.nurseUserId == nurseUserId)) {
      throw 'لقد تقدمت بالفعل لهذه الحالة من قبل';
    }

    final newApplicant = CaseApplicantModel(
      caregiverId: nurseId,
      caregiverName: nurseName,
      caregiverCode: cg?.code ?? '',
      phone: nursePhone,
      nurseUserId: nurseUserId,
      appliedAt: DateTime.now(),
      notes: notes.trim(),
      status: 'applied',
    );

    final updatedApplicants = List<CaseApplicantModel>.from(offer.applicants)..add(newApplicant);
    _caseOffers[idx] = offer.copyWith(
      applicants: updatedApplicants,
      status: offer.status == 'open' ? 'open' : offer.status,
      updatedAt: DateTime.now(),
    );

    // إرسال رسالة شات خاص تلقائية ومباشرة لـ أ/ شيماء
    final directMessageText = 'السلام عليكم أ/ شيماء، أنا موافق وجاهز لتنفيذ حالة: [${offer.title} - ${offer.area}] بسعر ${offer.nurseDailyPrice.toStringAsFixed(0)} ج.م/يوم.'
        '${notes.trim().isNotEmpty ? '\nملاحظاتي: ${notes.trim()}' : ''}';

    final privateMsg = ChatMessageModel(
      id: 'msg_${_uuid.v4().substring(0, 8)}',
      senderId: nurseUserId,
      senderUsername: nurseUser?.username ?? nursePhone,
      senderDisplayName: nurseName,
      senderRole: 'طاقم تمريض / مقدم خدمة',
      recipientId: 'usr_shimaa',
      recipientName: 'أ/ شيماء',
      text: directMessageText,
      tag: 'case_offer',
      caseOfferId: offer.id,
      threadId: 'thread_$nurseUserId',
      timestamp: DateTime.now(),
    );
    _knownChatMessageIds.add(privateMsg.id);
    _chatMessages.add(privateMsg);

    await _logAction(
      title: 'طلب تنفيذ حالة (شات خاص)',
      description: 'الممرض $nurseName تقدم لتنفيذ حالة: ${offer.title} (${offer.code}) وراسل أ/ شيماء على الخاص',
      actionType: 'case_applicant',
      metadata: {'caseOfferId': offer.id, 'caregiverName': nurseName, 'caregiverId': nurseId},
    );

    await _persistAndSync();
  }

  /// إتمام الحالة هاتفياً بواسطة أ/ زيزو وتسكين الممرض المختار وتحويلها لعميل نشط
  Future<void> finalizeCaseWithZezo({
    required String caseOfferId,
    required String selectedCaregiverId,
    required double clientDailyPrice,
    required double nurseDailyPrice,
    DateTime? startDate,
    String? agreementNotes,
  }) async {
    final idx = _caseOffers.indexWhere((o) => o.id == caseOfferId);
    if (idx == -1) throw 'الحالة غير موجودة';

    final offer = _caseOffers[idx];
    CaregiverModel? selectedCaregiver = _caregivers.where((c) => c.id == selectedCaregiverId).firstOrNull;
    if (selectedCaregiver == null) {
      final app = offer.applicants.where((a) => a.caregiverId == selectedCaregiverId || a.nurseUserId == selectedCaregiverId).firstOrNull;
      if (app != null) {
        selectedCaregiver = findCaregiverByName(app.caregiverName);
      }
    }
    final caregiverName = selectedCaregiver?.name ?? 'مقدم الخدمة';

    final effectiveClientPrice = clientDailyPrice > 0 ? clientDailyPrice : offer.clientDailyPrice;
    final effectiveNursePrice = nurseDailyPrice > 0 ? nurseDailyPrice : (selectedCaregiver?.dailyPrice ?? offer.nurseDailyPrice);
    final effectiveStartDate = startDate ?? DateTime.now();

    // 1. إنشاء العميل الجديد في قاعدة العملاء
    final newClient = ClientModel(
      id: 'cli_${_uuid.v4().substring(0, 8)}',
      name: offer.clientName.trim().isNotEmpty ? offer.clientName.trim() : offer.title,
      phone: offer.clientPhone.trim(),
      address: '${offer.city} - ${offer.area}'.trim(),
      healthCondition: offer.patientDescription,
      serviceType: offer.shiftType,
      dailyPrice: effectiveClientPrice,
      nurseDailyPrice: effectiveNursePrice,
      nurseAssigned: caregiverName,
      startDate: effectiveStartDate,
      status: 'active',
      notes: 'تم إتمام الحالة تليفونياً بواسطة أ/ زيزو وتسكين الممرض: $caregiverName. ${agreementNotes ?? ''}'.trim(),
      createdBy: _currentUser?.username ?? 'zezo',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _clients.insert(0, newClient);

    // 2. تحديث حالة الممرض في قاعدة مقدمي الخدمة
    if (selectedCaregiver != null) {
      final cgIdx = _caregivers.indexWhere((c) => c.id == selectedCaregiver!.id);
      if (cgIdx != -1) {
        final past = List<String>.from(_caregivers[cgIdx].pastClients);
        if (!past.contains(newClient.name)) past.add(newClient.name);
        _caregivers[cgIdx] = _caregivers[cgIdx].copyWith(
          isCurrentlyWorking: true,
          currentClientName: newClient.name,
          pastClients: past,
          hasWorkedWithUs: true,
          updatedAt: DateTime.now(),
        );
      }
    }

    // 3. تحديث حالة عرض الحالة إلى تم التسكين والإتمام
    final updatedApplicants = offer.applicants.map((a) {
      if (a.caregiverId == selectedCaregiverId || a.nurseUserId == selectedCaregiverId || a.caregiverName == caregiverName) {
        return a.copyWith(status: 'approved');
      }
      return a.copyWith(status: 'contacted');
    }).toList();

    _caseOffers[idx] = offer.copyWith(
      status: 'assigned',
      assignedCaregiverId: selectedCaregiver?.id ?? selectedCaregiverId,
      assignedCaregiverName: caregiverName,
      assignedAt: DateTime.now(),
      clientDailyPrice: effectiveClientPrice,
      nurseDailyPrice: effectiveNursePrice,
      applicants: updatedApplicants,
      updatedAt: DateTime.now(),
    );

    // 4. إرسال رسالة شات تهنئة وتأكيد للممرض في شاته الخاص
    final applicantUser = _users.where((u) => u.caregiverId == selectedCaregiver?.id || u.displayName.trim() == caregiverName.trim() || u.id == selectedCaregiverId).firstOrNull;
    final nurseTargetId = applicantUser?.id ?? 'usr_cg_${selectedCaregiver?.id ?? selectedCaregiverId}';

    final confirmChatMsg = ChatMessageModel(
      id: 'msg_${_uuid.v4().substring(0, 8)}',
      senderId: _currentUser?.id ?? 'usr_zezo',
      senderUsername: _currentUser?.username ?? 'zezo',
      senderDisplayName: 'أ/ زيزو (مدير الحسابات والمالية)',
      senderRole: 'مدير الحسابات والمالية',
      recipientId: nurseTargetId,
      recipientName: caregiverName,
      text: '🎉 مبروك يا $caregiverName! تم إتمام الاتفاق تليفونياً مع العميل وتسكينك رسمياً لحالة: ${newClient.name} (${newClient.address}) بسعر يومية ${effectiveNursePrice.toStringAsFixed(0)} ج.م. يمكنك الآن متابعة تفاصيل الحالة وبدء تسجيل حضور الوردية من بوابتك.',
      tag: 'case_offer',
      caseOfferId: offer.id,
      threadId: 'thread_$nurseTargetId',
      timestamp: DateTime.now(),
    );
    _knownChatMessageIds.add(confirmChatMsg.id);
    _chatMessages.add(confirmChatMsg);

    await _logAction(
      title: 'إتمام حالة وتسكين ممرض',
      description: 'أ/ زيزو قام بإتمام الاتفاق هاتفياً مع عميل حالة: ${newClient.name} وتسكين الممرض: $caregiverName بنجاح',
      actionType: 'finalize_case',
      metadata: {'clientId': newClient.id, 'clientName': newClient.name, 'nurseName': caregiverName},
    );

    await _persistAndSync();
  }

  // ==========================================
  // --- Management Instructions (لوحة تعليمات وتوجيهات الإدارة لمقدمي الخدمة) ---
  // ==========================================

  /// إضافة لائحة تعليمات وتوجيهات جديدة من الإدارة
  Future<void> addManagementInstruction({
    required String title,
    required String content,
    String priority = 'important',
  }) async {
    final author = _currentUser?.displayName ?? 'الإدارة';
    final role = _currentUser?.roleTitle ?? 'المدير العام';
    final newInst = ManagementInstructionModel(
      id: 'inst_${_uuid.v4().substring(0, 8)}',
      title: title.trim(),
      content: content.trim(),
      authorName: author,
      authorRole: role,
      priority: priority,
      createdAt: DateTime.now(),
    );

    _knownInstructionIds.add(newInst.id);
    _managementInstructions.insert(0, newInst);
    await storageService.saveManagementInstructions(_managementInstructions);

    await _logAction(
      title: 'إصدار لائحة تعليمات إدارية',
      description: '$author قام بنشر لائحة تعليمات جديدة: $title',
      actionType: 'instruction_publish',
      metadata: {'instructionId': newInst.id, 'title': title},
    );

    await _persistAndSync();
  }

  /// تعديل لائحة تعليمات
  Future<void> updateManagementInstruction(ManagementInstructionModel updated) async {
    final idx = _managementInstructions.indexWhere((i) => i.id == updated.id);
    if (idx != -1) {
      _managementInstructions[idx] = updated.copyWith(updatedAt: DateTime.now());
      await storageService.saveManagementInstructions(_managementInstructions);
      await _persistAndSync();
    }
  }

  /// تفعيل أو تعطيل لائحة تعليمات
  Future<void> toggleManagementInstructionActive(String id, bool isActive) async {
    final idx = _managementInstructions.indexWhere((i) => i.id == id);
    if (idx != -1) {
      _managementInstructions[idx] = _managementInstructions[idx].copyWith(
        isActive: isActive,
        updatedAt: DateTime.now(),
      );
      await storageService.saveManagementInstructions(_managementInstructions);
      await _persistAndSync();
    }
  }

  /// حذف لائحة تعليمات
  Future<void> deleteManagementInstruction(String id) async {
    final removed = _managementInstructions.where((i) => i.id == id).firstOrNull;
    if (removed != null) {
      _managementInstructions.removeWhere((i) => i.id == id);
      _deletedIds.add(id);
      await storageService.saveDeletedIds(_deletedIds);
      await storageService.saveManagementInstructions(_managementInstructions);
      await _logAction(
        title: 'حذف لائحة تعليمات',
        description: '${_currentUser?.displayName ?? "الإدارة"} قام بحذف لائحة: ${removed.title}',
        actionType: 'instruction_delete',
        metadata: {'instructionId': id},
      );
      await _persistAndSync();
    }
  }

  // ==========================================
  // --- Caregivers & Staff Database (قاعدة بيانات وسجل مقدمي الخدمة) ---

  /// توليد كود تلقائي لمقدم الخدمة (e.g. CG-001, CG-002...)
  /// يفحص كل من سجل مقدمي الخدمة وحسابات التمريض لمنع أي تكرار للأكواد
  String generateNextCaregiverCode() {
    int maxNum = 0;
    for (var c in _caregivers) {
      if (c.isBlockedOffice) continue;
      final upper = _toWesternDigits(c.code).toUpperCase();
      if (!upper.startsWith('CG')) continue;
      final digits = upper.replaceAll(RegExp(r'[^0-9]'), '');
      final n = int.tryParse(digits);
      if (n != null && n > maxNum) {
        maxNum = n;
      }
    }
    for (var u in _users) {
      if (u.roleType == 'nurse') {
        final uUpper = _toWesternDigits(u.username).toUpperCase();
        if (uUpper.startsWith('CG')) {
          final digits = uUpper.replaceAll(RegExp(r'[^0-9]'), '');
          final n = int.tryParse(digits);
          if (n != null && n > maxNum) {
            maxNum = n;
          }
        }
      }
    }
    final nextNum = maxNum + 1;
    return 'CG-${nextNum.toString().padLeft(3, '0')}';
  }

  /// البحث عن مقدم خدمة بالاسم (مع دعم البحث الذكي والتطابق الجزئي والكود)
  CaregiverModel? findCaregiverByName(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return null;
    try {
      return _caregivers.firstWhere(
        (c) => isNurseNameMatch(c.name, clean) || isNurseNameMatch(c.code, clean),
      );
    } catch (_) {
      return null;
    }
  }

  /// البحث عن مقدم خدمة بالكود
  CaregiverModel? findCaregiverByCode(String code) {
    final clean = code.trim().toLowerCase();
    if (clean.isEmpty) return null;
    try {
      return _caregivers.firstWhere(
        (c) => c.code.trim().toLowerCase() == clean || isNurseNameMatch(c.name, clean),
      );
    } catch (_) {
      return null;
    }
  }

  /// الحالة الحالية التي يعمل بها مقدم الخدمة الآن
  String? getCaregiverCurrentCase(String caregiverName) {
    final clean = caregiverName.trim();
    if (clean.isEmpty) return null;

    // إذا كان الكادر محظوراً أو مكتباً محظوراً فلا يُحسب ضمن العاملين بحالات حالياً
    final normClean = _normalizeArabic(clean);
    CaregiverModel? exactRegistered;
    for (final c in _caregivers) {
      if (_normalizeArabic(c.name) == normClean) {
        exactRegistered = c;
        break;
      }
    }
    if (exactRegistered != null && (exactRegistered.isBlocked || exactRegistered.isBlockedOffice)) {
      return null;
    }

    // 1. أولاً نبحث في العملاء النشطين (active أو ready_to_start)
    for (var client in _clients) {
      if ((client.status == 'active' || client.status == 'ready_to_start') &&
          isNurseNameMatch(client.nurseAssigned, clean)) {
        return client.name;
      }
    }

    // 2. التحقق من الورديات المسجلة خلال آخر 3 أيام لعملاء نشطين
    for (var client in activeClients) {
      final shifts = getClientServiceDays(client.id);
      if (shifts.isNotEmpty) {
        final recentShift = shifts.first;
        if (isNurseNameMatch(recentShift.nurseName, clean) &&
            DateTime.now().difference(recentShift.date).inDays.abs() <= 3) {
          return client.name;
        }
      }
    }

    // 3. التحقق من السجل المحفوظ في ملف مقدم الخدمة
    final registered = exactRegistered ?? findCaregiverByName(caregiverName);
    if (registered != null &&
        !registered.isBlocked &&
        !registered.isBlockedOffice &&
        registered.isCurrentlyWorking &&
        registered.currentClientName != null &&
        registered.currentClientName!.trim().isNotEmpty) {
      return registered.currentClientName!.trim();
    }

    return null;
  }

  /// جلب قائمة بكافة العملاء الذين اشتغل معهم مقدم الخدمة
  List<String> getCaregiverPastClients(String caregiverName) {
    final set = <String>{};
    final clean = caregiverName.trim();
    if (clean.isEmpty) return [];

    // من الورديات المسجلة فعلياً في النظام
    for (var d in _serviceDays) {
      if (isNurseNameMatch(d.nurseName, clean)) {
        try {
          final client = _clients.firstWhere((c) => c.id == d.clientId);
          if (client.name.trim().isNotEmpty) {
            set.add(client.name.trim());
          }
        } catch (_) {}
      }
    }

    // من ملف مقدم الخدمة المحفوظ
    final registered = findCaregiverByName(caregiverName);
    if (registered != null) {
      for (var p in registered.pastClients) {
        if (p.trim().isNotEmpty) set.add(p.trim());
      }
    }

    final list = set.toList();
    list.sort((a, b) => a.compareTo(b));
    return list;
  }

  /// إضافة مقدم خدمة جديد إلى قاعدة البيانات (مع ضمان عدم تكرار الكود أبداً)
  Future<void> addCaregiver(CaregiverModel caregiver) async {
    final normCode = _toWesternDigits(caregiver.code).trim().toUpperCase();
    final isTaken = normCode.isEmpty ||
        (!caregiver.isBlockedOffice &&
            _caregivers.any((c) => !c.isBlockedOffice && _toWesternDigits(c.code).trim().toUpperCase() == normCode));
    final finalCg = isTaken ? caregiver.copyWith(code: generateNextCaregiverCode()) : caregiver;
    _caregivers.add(finalCg);
    await _logAction(
      title: 'إضافة مقدم خدمة بقاعدة البيانات',
      description: '${_currentUser?.displayName ?? 'المستخدم'} قام بإضافة: ${finalCg.name} (كود: ${finalCg.code}) - السعر: ${finalCg.dailyPrice.toStringAsFixed(0)} ج',
      actionType: 'add_caregiver',
      metadata: {
        'caregiverId': finalCg.id,
        'name': finalCg.name,
        'undo': {'kind': 'add_caregiver', 'id': finalCg.id},
      },
    );
    await _persistAndSync();
  }

  /// تحويل الأرقام العربية والهندية إلى أرقام إنجليزية وتنظيفها
  static String _toWesternDigits(String input) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const persianIndic = '۰۱۲۳۴۵۶۷۸۹';
    final buf = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      final aIdx = arabicIndic.indexOf(ch);
      if (aIdx != -1) {
        buf.write(aIdx);
        continue;
      }
      final pIdx = persianIndic.indexOf(ch);
      if (pIdx != -1) {
        buf.write(pIdx);
        continue;
      }
      buf.write(ch);
    }
    return buf.toString();
  }

  /// توحيد صيغة رقم الهاتف المصري للمقارنة ومنع التكرار
  static String _normalizePhoneDigits(String rawPhone) {
    String digits = _toWesternDigits(rawPhone).replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0020') && digits.length >= 14) {
      digits = digits.substring(3); // -> 01xxxxxxxxx
    } else if (digits.startsWith('20') && digits.length == 12) {
      digits = digits.substring(1); // -> 01xxxxxxxxx
    } else if (digits.startsWith('1') && digits.length == 10) {
      digits = '0$digits'; // -> 01xxxxxxxxx
    }
    return digits;
  }

  /// التحقق هل رقما هاتف متطابقان فعلياً
  static bool _isPhoneMatch(String p1, String p2) {
    final n1 = _normalizePhoneDigits(p1);
    final n2 = _normalizePhoneDigits(p2);
    if (n1.length < 8 || n2.length < 8) return false;
    if (n1 == n2) return true;
    if (n1.length >= 10 && n2.length >= 10) {
      return n1.substring(n1.length - 10) == n2.substring(n2.length - 10);
    }
    return false;
  }

  /// التسجيل الذاتي لمقدم خدمة جديد (تكويد فوري + تفعيل حساب الدخول بدون تحديد سعر اليومية + منع تكرار المتكودين)
  Future<CaregiverRegistrationResult> selfRegisterCaregiver({
    required String name,
    required String nationalId,
    required String phone,
    required String qualification,
    required String residenceArea,
    String address = '',
    String shiftPreference = 'both',
    double? weight,
    double? height,
    String? notes,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanNationalId = _toWesternDigits(nationalId).replaceAll(RegExp(r'[^0-9]'), '');
    final cleanPhone = _normalizePhoneDigits(phone);
    final cleanQualification = qualification.trim();
    final cleanArea = residenceArea.trim();
    final cleanAddress = address.trim();
    final cleanPass = _toWesternDigits(password).trim();

    if (cleanName.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length < 2) {
      return const CaregiverRegistrationResult(
        success: false,
        message: 'يرجى إدخال الاسم الثلاثي أو الرباعي بشكل صحيح',
      );
    }
    if (cleanNationalId.length != 14) {
      return const CaregiverRegistrationResult(
        success: false,
        message: 'الرقم القومي يجب أن يتكون من 14 رقماً صحيحاً',
      );
    }
    if (cleanPhone.length < 10) {
      return const CaregiverRegistrationResult(
        success: false,
        message: 'يرجى إدخال رقم هاتف صحيح (11 رقماً يبدأ بـ 01)',
      );
    }
    if (cleanPass.length < 4) {
      return const CaregiverRegistrationResult(
        success: false,
        message: 'يرجى اختيار كلمة مرور لا تقل عن 4 أرقام أو أحرف',
      );
    }

    // 1. سحب أحدث قاعدة بيانات من السحابة قبل الفحص والتكويد لمنع التكرار وتضارب الأكواد
    // مهم جداً: لا يُسمح بإصدار كود بدون اتصال حي بالسحابة حتى نضمن عدم تكرار الكود وظهور المسجل فوراً لدى الإدارة
    bool cloudConnected = false;
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        cloudConnected = await syncWithCloud(silent: true, force: true);
        if (cloudConnected) break;
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 600));
    }

    if (!cloudConnected) {
      return const CaregiverRegistrationResult(
        success: false,
        message: 'تعذر الاتصال بالخادم السحابي لإتمام التسجيل والتكويد.\nيرجى التأكد من اتصال الإنترنت في هاتفك والمحاولة مرة أخرى.',
      );
    }

    // 2. فحص صارم لمنع إعادة تسجيل مقدمي الخدمة المتكودين بالفعل
    for (final existing in _caregivers) {
      final existingNatId = _toWesternDigits(existing.nationalId).replaceAll(RegExp(r'[^0-9]'), '');
      if (existingNatId.isNotEmpty && existingNatId == cleanNationalId) {
        return const CaregiverRegistrationResult(
          success: false,
          isDuplicate: true,
          message: 'هذا الرقم القومي مسجل ومتكود بالفعل في نظام إيليت جراند، ولا يمكن التسجيل مرة أخرى.\nيرجى تسجيل الدخول بكودك الحالي أو التواصل مع إدارة الشركة.',
        );
      }

      if (existing.phone.trim().isNotEmpty && _isPhoneMatch(existing.phone, cleanPhone)) {
        return const CaregiverRegistrationResult(
          success: false,
          isDuplicate: true,
          message: 'رقم الهاتف هذا مسجل ومتكود بالفعل في نظام إيليت جراند، ولا يمكن التسجيل مرة أخرى.\nيرجى تسجيل الدخول بكودك الحالي أو التواصل مع إدارة الشركة.',
        );
      }

      // حماية إضافية للمتكودين القدامى المسجلين بالاسم الكامل فقط بدون رقم هاتف أو رقم قومي
      if (existingNatId.isEmpty && existing.phone.trim().isEmpty) {
        final existingNormName = _normalizeArabic(existing.name);
        final inputNormName = _normalizeArabic(cleanName);
        if (existingNormName.isNotEmpty && existingNormName == inputNormName) {
          return const CaregiverRegistrationResult(
            success: false,
            isDuplicate: true,
            message: 'اسمك مسجل ومتكود بالفعل في قاعدة بيانات إيليت جراند.\nيرجى التواصل مع الإدارة لاستلام كود الدخول الخاص بك بدلاً من إعادة التسجيل.',
          );
        }
      }
    }

    // فحص أرقام الهواتف المسجلة في جدول المستخدمين أيضاً
    for (final u in _users) {
      if (u.roleType == 'nurse' && (u.phone ?? '').trim().isNotEmpty && _isPhoneMatch(u.phone!, cleanPhone)) {
        return const CaregiverRegistrationResult(
          success: false,
          isDuplicate: true,
          message: 'رقم الهاتف هذا مرتبط بالفعل بحساب مقدم خدمة في نظام إيليت جراند.\nيرجى تسجيل الدخول بكودك الحالي أو التواصل مع الإدارة.',
        );
      }
    }

    // 3. توليد الكود التلقائي التالي بالترتيب (بدون سعر يومية — السعر للإدارة فقط)
    final newCode = generateNextCaregiverCode();
    final newId = 'cg_${DateTime.now().millisecondsSinceEpoch}_${_uuid.v4().substring(0, 4)}';
    final now = DateTime.now();

    final newCaregiver = CaregiverModel(
      id: newId,
      code: newCode,
      name: cleanName,
      nationalId: cleanNationalId,
      phone: cleanPhone,
      qualification: cleanQualification.isEmpty ? 'مقدم خدمة تمريض' : cleanQualification,
      address: cleanAddress,
      residenceArea: cleanArea,
      weight: weight,
      height: height,
      shiftPreference: shiftPreference,
      dailyPrice: 0.0, // السعر غير مسموح لمقدم الخدمة بإدخاله — تحدده الإدارة لاحقاً
      rating: 5.0,
      notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      createdAt: now,
      updatedAt: now,
      createdBy: 'self_registration',
      hasLoginAccount: true,
      loginUsername: newCode,
      loginPassword: cleanPass,
    );

    final newUser = UserModel(
      id: 'usr_cg_$newId',
      username: newCode,
      password: cleanPass,
      displayName: cleanName,
      roleTitle: 'طاقم تمريض / مقدم خدمة',
      roleType: 'nurse',
      caregiverId: newId,
      phone: cleanPhone,
      permissions: const UserPermissions(),
    );

    _caregivers.add(newCaregiver);
    _users.add(newUser);

    await _logAction(
      title: '🆕 تسجيل مقدم خدمة جديد بنفسه ($newCode)',
      description: 'سجّل $cleanName ($cleanQualification - $cleanArea) بياناته ذاتياً وحصل على الكود $newCode • بانتظار تحديد اليومية من الإدارة.',
      actionType: 'self_register_caregiver',
      metadata: {
        'caregiverId': newId,
        'code': newCode,
        'name': cleanName,
        'phone': cleanPhone,
        'area': cleanArea,
      },
    );

    // 4. رفع فوري مؤكد إلى السحابة (مع محاولة إعادة في حال بطء الشبكة) + تأكيد وجود السجل فعلياً على الخادم
    bool pushedToCloud = false;
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        pushedToCloud = await cloudSyncService.pushData(
          clients: _clients,
          payments: _payments,
          expenses: _expenses,
          serviceDays: _serviceDays,
          nurseTransactions: _nurseTransactions,
          partnerLoans: _partnerLoans,
          partnerSettlements: _partnerSettlements,
          users: _users,
          caregivers: _caregivers,
          chatMessages: _chatMessages,
          caseOffers: _caseOffers,
          notifications: _notifications,
          managementInstructions: _managementInstructions,
          leakageAlerts: _leakageAlerts,
          deletedIds: _deletedIds,
          openingBalances: _openingBalances,
        );
        if (pushedToCloud) break;
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 700));
    }

    // التحقق الفعلي من وصول الكود والحساب لقاعدة البيانات السحابية حتى يظهر حتماً لدى الإدارة
    bool verifiedInCloud = false;
    if (pushedToCloud) {
      try {
        final verifyRes = await cloudSyncService.pullData(force: true);
        if (verifyRes.success) {
          final hasCg = (verifyRes.caregivers ?? []).any((c) => c.id == newId);
          final hasUsr = (verifyRes.users ?? []).any((u) => u.id == newUser.id);
          verifiedInCloud = hasCg && hasUsr;
        }
      } catch (_) {}
    }

    if (!pushedToCloud || !verifiedInCloud) {
      // التراجع النظيف عن الإضافة المحلية حتى لا يظهر لمقدم الخدمة كود وهمي لم يصل للإدارة
      _caregivers.removeWhere((c) => c.id == newId);
      _users.removeWhere((u) => u.id == newUser.id);
      if (_notifications.isNotEmpty && _notifications.first.metadata?['caregiverId'] == newId) {
        _notifications.removeAt(0);
      }
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
      await storageService.saveUsers(_users);
      await storageService.saveNotifications(_notifications);
      notifyListeners();

      return const CaregiverRegistrationResult(
        success: false,
        message: 'لم يتم تأكيد حفظ تسجيلك على السحابة بسبب ضعف أو انقطاع الإنترنت.\nيرجى التأكد من الشبكة والمحاولة مرة أخرى لضمان ظهور كودك لدى الإدارة فوراً.',
      );
    }

    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    await storageService.saveUsers(_users);
    _hasPendingOfflineSync = false;
    await storageService.savePendingOfflineSync(false);
    notifyListeners();

    return CaregiverRegistrationResult(
      success: true,
      message: 'تم تسجيلك وتكويدك بنجاح في شركة إيليت جراند 🎉',
      caregiver: newCaregiver,
      username: newCode,
      password: cleanPass,
    );
  }

  /// تعديل بيانات مقدم خدمة (مع منع تكرار الكود ومزامنة كلمة المرور مع حساب الدخول)
  Future<void> updateCaregiver(CaregiverModel caregiver) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiver.id);
    if (idx != -1) {
      final normCode = _toWesternDigits(caregiver.code).trim().toUpperCase();
      if (normCode.isNotEmpty && !caregiver.isBlockedOffice) {
        final conflict = _caregivers
            .where((c) => c.id != caregiver.id && !c.isBlockedOffice && _toWesternDigits(c.code).trim().toUpperCase() == normCode)
            .firstOrNull;
        if (conflict != null) {
          throw 'الكود ($normCode) مستخدم بالفعل لمقدم خدمة آخر (${conflict.name}) — يرجى اختيار كود غير مكرر.';
        }
      }
      final beforeCg = _caregivers[idx].toMap();
      _caregivers[idx] = caregiver;
      // مزامنة كلمة المرور مع UserModel إن وُجدت
      if (caregiver.hasLoginAccount && (caregiver.loginPassword ?? '').trim().isNotEmpty) {
        for (int i = 0; i < _users.length; i++) {
          if (_users[i].caregiverId == caregiver.id) {
            _users[i] = _users[i].copyWith(
              password: caregiver.loginPassword!.trim(),
              phone: caregiver.phone,
              displayName: caregiver.name,
            );
          }
        }
        await storageService.saveUsers(_users);
      }
      await _logAction(
        title: 'تعديل ملف مقدم خدمة',
        description: '${_currentUser?.displayName ?? 'المستخدم'} قام بتعديل بيانات: ${caregiver.name} (كود: ${caregiver.code})',
        actionType: 'edit_caregiver',
        metadata: {
          'caregiverId': caregiver.id,
          'name': caregiver.name,
          'undo': {'kind': 'edit_caregiver', 'before': beforeCg},
        },
      );
      await _persistAndSync();
    }
  }

  /// حظر أو فك حظر مقدم خدمة بسبب مشاكل
  Future<void> toggleCaregiverBlock(
    String caregiverId, {
    required bool isBlocked,
    String? reason,
  }) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx != -1) {
      final old = _caregivers[idx];
      _caregivers[idx] = old.copyWith(
        isBlocked: isBlocked,
        blockReason: isBlocked ? reason : null,
      );
      await _logAction(
        title: isBlocked ? 'حظر مقدم خدمة لمشاكل' : 'إلغاء حظر مقدم خدمة',
        description: isBlocked
            ? '${_currentUser?.displayName ?? 'المستخدم'} قام بحظر: ${old.name} - السبب: ${reason ?? "غير محدد"}'
            : '${_currentUser?.displayName ?? 'المستخدم'} قام بإلغاء حظر: ${old.name}',
        actionType: isBlocked ? 'block_caregiver' : 'unblock_caregiver',
        metadata: {
          'caregiverId': old.id,
          'name': old.name,
          'reason': reason,
          'undo': {'kind': 'edit_caregiver', 'before': old.toMap()},
        },
      );
      await _persistAndSync();
    }
  }

  /// حذف مقدم خدمة (مع حذف حساب الدخول المرتبط به لمنع بقاء حسابات معلقة)
  Future<void> deleteCaregiver(String caregiverId) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx != -1) {
      final removed = _caregivers[idx];
      _caregivers.removeAt(idx);
      if (!_deletedIds.contains(caregiverId)) {
        _deletedIds.add(caregiverId);
      }

      // حذف حسابات الدخول المرتبطة بهذا الكادر التمريضي
      final linkedUsers = _users.where((u) => u.roleType == 'nurse' && u.caregiverId == caregiverId).toList();
      final beforeUsersMaps = linkedUsers.map((u) => u.toMap()).toList();
      for (final lu in linkedUsers) {
        if (!_deletedIds.contains(lu.id)) {
          _deletedIds.add(lu.id);
        }
      }
      _users.removeWhere((u) => u.roleType == 'nurse' && u.caregiverId == caregiverId);
      await storageService.saveUsers(_users);
      await storageService.saveDeletedIds(_deletedIds);

      await _logAction(
        title: 'حذف مقدم خدمة',
        description: '${_currentUser?.displayName ?? 'المستخدم'} قام بحذف: ${removed.name} (كود: ${removed.code})',
        actionType: 'delete_caregiver',
        metadata: {
          'caregiverId': caregiverId,
          'name': removed.name,
          'undo': {
            'kind': 'delete_caregiver',
            'before': removed.toMap(),
            'beforeUsers': beforeUsersMaps,
          },
        },
      );
      await _persistAndSync();
    }
  }

  /// تحديث الموقع الجغرافي الحي لمقدم الخدمة (يُستدعى تلقائياً عند فتح البوابة وبشكل دوري)
  Future<void> updateCaregiverLiveLocation({
    required String caregiverId,
    required double latitude,
    required double longitude,
    double? accuracy,
    String source = 'nurse_phone',
  }) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx != -1) {
      _caregivers[idx] = _caregivers[idx].copyWith(
        lastLatitude: latitude,
        lastLongitude: longitude,
        lastLocationAccuracy: accuracy,
        lastLocationUpdate: DateTime.now(),
        lastLocationSource: source,
      );
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
      await _persistAndSync();
      notifyListeners();
    }
  }

  /// تسجيل نبض التواجد الحي وتسجيل الدخول وموقع مقدم الخدمة
  Future<void> recordCaregiverOnlinePing({
    required String caregiverId,
    double? latitude,
    double? longitude,
    double? accuracy,
    bool isLoginEvent = false,
  }) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx != -1) {
      final now = DateTime.now();
      final current = _caregivers[idx];

      final bool hasValidGps = latitude != null &&
          longitude != null &&
          latitude != 0.0 &&
          longitude != 0.0 &&
          latitude.abs() > 0.001 &&
          longitude.abs() > 0.001;

      final prevLat = (current.lastLatitude != null && current.lastLatitude != 0.0 && current.lastLatitude!.abs() > 0.001) ? current.lastLatitude : null;
      final prevLng = (current.lastLongitude != null && current.lastLongitude != 0.0 && current.lastLongitude!.abs() > 0.001) ? current.lastLongitude : null;
      final prevLoginLat = (current.lastLoginLatitude != null && current.lastLoginLatitude != 0.0 && current.lastLoginLatitude!.abs() > 0.001) ? current.lastLoginLatitude : null;
      final prevLoginLng = (current.lastLoginLongitude != null && current.lastLoginLongitude != 0.0 && current.lastLoginLongitude!.abs() > 0.001) ? current.lastLoginLongitude : null;

      _caregivers[idx] = current.copyWith(
        lastSeenOnline: now,
        lastLatitude: hasValidGps ? latitude : prevLat,
        lastLongitude: hasValidGps ? longitude : prevLng,
        lastLocationAccuracy: hasValidGps ? accuracy : (prevLat != null ? current.lastLocationAccuracy : null),
        lastLocationUpdate: hasValidGps ? now : (prevLat != null ? current.lastLocationUpdate : null),
        lastLocationSource: hasValidGps ? 'nurse_phone' : (prevLat != null ? current.lastLocationSource : null),
        lastLoginAt: isLoginEvent ? now : (current.lastLoginAt ?? now),
        lastLoginLatitude: (isLoginEvent && hasValidGps) ? latitude : prevLoginLat,
        lastLoginLongitude: (isLoginEvent && hasValidGps) ? longitude : prevLoginLng,
        lastLoginAccuracy: (isLoginEvent && hasValidGps) ? accuracy : (prevLoginLat != null ? current.lastLoginAccuracy : null),
      );

      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);

      if (isLoginEvent) {
        await _logAction(
          title: hasValidGps ? 'دخول مقدم خدمة للنظام 📲' : 'دخول مقدم خدمة (بدون إذن GPS) 📱',
          description: hasValidGps
              ? 'قام مقدم الخدمة (${current.name} - كود: ${current.code}) بالدخول على النظام وتوثيق موقعه الجغرافي 📍'
              : 'قام مقدم الخدمة (${current.name} - كود: ${current.code}) بالدخول على النظام من هاتفه دون السماح بالتقاط إحداثيات GPS ⚠️',
          actionType: 'nurse_login',
          metadata: {
            'caregiverId': caregiverId,
            'caregiverName': current.name,
            'caregiverCode': current.code,
            'hasGps': hasValidGps,
            if (hasValidGps) 'latitude': latitude,
            if (hasValidGps) 'longitude': longitude,
            if (hasValidGps) 'accuracy': accuracy,
            'loginAt': now.toIso8601String(),
          },
        );
      }

      await _persistAndSync();
      notifyListeners();
    }
  }

  /// قائمة مقدمي الخدمة المتواجدين على النظام الآن (خلال آخر 15 دقيقة)
  List<CaregiverModel> get onlineCaregivers =>
      _caregivers.where((c) => c.isOnline).toList();

  /// عدد مقدمي الخدمة المتواجدين الآن
  int get onlineCaregiversCount => onlineCaregivers.length;

  /// الحصول على بيانات مقدم الخدمة مدمجة مع آخر إحداثيات GPS مسجلة له من الورديات
  CaregiverModel getEffectiveCaregiver(CaregiverModel caregiver) {
    if (caregiver.hasLocation && caregiver.lastLocationSource != null) return caregiver;
    final withLoc = _serviceDays
        .where((d) => isNurseNameMatch(d.nurseName, caregiver.name) && d.hasGpsCheckIn)
        .toList()
      ..sort((a, b) => (b.checkInAt ?? b.date).compareTo(a.checkInAt ?? a.date));

    if (withLoc.isNotEmpty) {
      final latest = withLoc.first;
      return caregiver.copyWith(
        lastLatitude: caregiver.lastLatitude ?? latest.checkInLatitude,
        lastLongitude: caregiver.lastLongitude ?? latest.checkInLongitude,
        lastLocationAccuracy: caregiver.lastLocationAccuracy ?? latest.checkInAccuracy,
        lastLocationUpdate: caregiver.lastLocationUpdate ?? (latest.checkInAt ?? latest.createdAt),
        lastLocationSource: caregiver.lastLocationSource ?? 'shift_checkin',
      );
    }
    return caregiver;
  }

  /// مزامنة إحداثيات الـ GPS لمقدمي الخدمة من آخر وردية تم تسجيلها جغرافياً من هاتف الممرض
  void _syncCaregiverLocationsFromServiceDays() {
    bool changed = false;
    for (var i = 0; i < _caregivers.length; i++) {
      // إزالة أي إحداثيات صفرية غير صالحة
      if ((_caregivers[i].lastLatitude != null && (_caregivers[i].lastLatitude == 0.0 || _caregivers[i].lastLatitude!.abs() < 0.001)) ||
          (_caregivers[i].lastLoginLatitude != null && (_caregivers[i].lastLoginLatitude == 0.0 || _caregivers[i].lastLoginLatitude!.abs() < 0.001))) {
        _caregivers[i] = _caregivers[i].clearLocation();
        changed = true;
      }

      final withLoc = _serviceDays
          .where((d) => isNurseNameMatch(d.nurseName, _caregivers[i].name) && d.hasGpsCheckIn)
          .toList()
        ..sort((a, b) => (b.checkInAt ?? b.date).compareTo(a.checkInAt ?? a.date));

      if (withLoc.isNotEmpty) {
        final latest = withLoc.first;
        final shouldUpdate = _caregivers[i].lastLatitude == null ||
            _caregivers[i].lastLocationUpdate == null ||
            (latest.checkInAt != null && latest.checkInAt!.isAfter(_caregivers[i].lastLocationUpdate!));

        if (shouldUpdate && latest.checkInLatitude != null && latest.checkInLatitude != 0.0 && latest.checkInLatitude!.abs() > 0.001) {
          _caregivers[i] = _caregivers[i].copyWith(
            lastLatitude: latest.checkInLatitude,
            lastLongitude: latest.checkInLongitude,
            lastLocationAccuracy: latest.checkInAccuracy,
            lastLocationUpdate: latest.checkInAt ?? latest.createdAt,
            lastLocationSource: 'shift_checkin',
          );
          changed = true;
        }
      }
    }
    if (changed) {
      storageService.saveCaregivers(_caregivers);
    }
  }

  /// مسح جميع إحداثيات المواقع القديمة التي قد تكون سُجلت من أجهزة الإدارة لجميع الممرضين
  Future<void> clearAllUnverifiedCaregiverLocations() async {
    bool changed = false;
    for (var i = 0; i < _caregivers.length; i++) {
      if (_caregivers[i].hasLocation && _caregivers[i].lastLocationSource != 'shift_checkin' && _caregivers[i].lastLocationSource != 'shift_checkout') {
        _caregivers[i] = _caregivers[i].clearLocation();
        changed = true;
      }
    }
    if (changed) {
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
      notifyListeners();
    }
  }

  /// مسح وإلغاء إحداثيات الـ GPS لمقدم الخدمة (لحذف أي إحداثيات تم تسجيلها بالخطأ أو من كمبيوتر الإدارة)
  Future<void> clearCaregiverLocation(String caregiverId) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx != -1) {
      _caregivers[idx] = _caregivers[idx].clearLocation();
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
      notifyListeners();
    }
  }

  /// تعيين موقع جغرافي يدوياً لمقدم الخدمة (من قبل الإدارة)
  Future<void> setCaregiverManualLocation({
    required String caregiverId,
    required double latitude,
    required double longitude,
    double accuracy = 10.0,
  }) async {
    final idx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (idx != -1) {
      _caregivers[idx] = _caregivers[idx].copyWith(
        lastLatitude: latitude,
        lastLongitude: longitude,
        lastLocationAccuracy: accuracy,
        lastLocationUpdate: DateTime.now(),
      );
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
      notifyListeners();
    }
  }

  // ==========================================
  // إمكانات وبوابة التمريض ورسائل الـ SMS
  // ==========================================

  /// هل المستخدم الحالي هو ممرض / مقدم خدمة
  bool get isNurse => _currentUser?.roleType == 'nurse';

  /// سجل الممرض المرتبط بالمستخدم الحالي
  CaregiverModel? get currentNurseCaregiver {
    if (!isNurse || _currentUser == null) return null;
    if (_currentUser!.caregiverId != null) {
      final cg = _caregivers.where((c) => c.id == _currentUser!.caregiverId).toList();
      if (cg.isNotEmpty) return cg.first;
    }
    // Match by code
    final byCode = _caregivers.where((c) => c.code.toLowerCase().replaceAll('-', '') == _currentUser!.username.toLowerCase().replaceAll('-', '')).toList();
    if (byCode.isNotEmpty) return byCode.first;

    final byName = _caregivers.where((c) => isNurseNameMatch(c.name, _currentUser!.displayName)).toList();
    if (byName.isNotEmpty) return byName.first;

    // Fallback ديناميكي لضمان عمل البوابة بسلاسة حتى لو لم يتم تحميل قائمة الكوادر بعد
    return CaregiverModel(
      id: _currentUser!.caregiverId ?? 'cg_${_currentUser!.id}',
      code: _currentUser!.username.toUpperCase(),
      name: _currentUser!.displayName,
      phone: _currentUser!.phone ?? '',
      dailyPrice: 700.0,
      hasLoginAccount: true,
      loginUsername: _currentUser!.username,
      isCurrentlyWorking: true,
    );
  }

  /// الحالة النشطة المكلف بها الممرض حالياً
  ClientModel? get currentNurseActiveClient {
    final cg = currentNurseCaregiver;
    if (cg == null) return null;
    final assigned = _clients.where((c) {
      final isAssigned = isNurseNameMatch(c.nurseAssigned, cg.name) ||
          isNurseNameMatch(c.nurseAssigned, cg.code);
      final isActive = c.status == 'active' || c.status == 'ready_to_start';
      return isAssigned && isActive;
    }).toList();
    if (assigned.isNotEmpty) return assigned.first;
    return null;
  }

  /// جميع الحالات المسندة للممرض الحالي (الحالية والسابقة)
  List<ClientModel> get currentNurseAllAssignedClients {
    final cg = currentNurseCaregiver;
    if (cg == null) return [];
    return _clients.where((c) {
      return isNurseNameMatch(c.nurseAssigned, cg.name) ||
          isNurseNameMatch(c.nurseAssigned, cg.code);
    }).toList();
  }

  /// كشف ورديات الممرض الحالي
  List<ServiceDayModel> get currentNurseShifts {
    final cg = currentNurseCaregiver;
    if (cg == null) return [];
    return getNurseShifts(cg.name);
  }

  /// كشف سلف ومعاملات الممرض الحالي
  List<NurseTransactionModel> get currentNurseTransactions {
    final cg = currentNurseCaregiver;
    if (cg == null) return [];
    return getNurseTransactions(cg.name);
  }

  /// إجمالي المستحقات المكتسبة للممرض الحالي
  double get currentNurseTotalEarned {
    final cg = currentNurseCaregiver;
    if (cg == null) return 0.0;
    return getNurseTotalEarned(cg.name);
  }

  /// إجمالي السلف التي استلمها الممرض الحالي
  double get currentNurseTotalAdvances {
    final cg = currentNurseCaregiver;
    if (cg == null) return 0.0;
    return getNurseTotalAdvances(cg.name);
  }

  /// إجمالي المبالغ المنصرفة للممرض الحالي
  double get currentNurseTotalPayouts {
    final cg = currentNurseCaregiver;
    if (cg == null) return 0.0;
    return getNurseTotalPayouts(cg.name);
  }

  /// الرصيد الصافي المتبقي للممرض الحالي طرف الشركة
  double get currentNurseRemainingBalance {
    final cg = currentNurseCaregiver;
    if (cg == null) return 0.0;
    return getNurseRemainingBalance(cg.name);
  }

  /// إعدادات بوابة SMS
  String? get smsGatewayEndpoint => storageService.getSmsGatewayEndpoint();
  Future<void> setSmsGatewayEndpoint(String? endpoint) async {
    await storageService.setSmsGatewayEndpoint(endpoint);
    notifyListeners();
  }

  /// البحث عن حساب المستخدم المرتبط بمقدم خدمة معين
  UserModel? getNurseUserForCaregiver(String caregiverId) {
    final users = _users.where((u) => u.caregiverId == caregiverId).toList();
    return users.isNotEmpty ? users.first : null;
  }

  /// إنشاء أو تحديث حساب دخول للممرض مع إرسال SMS
  Future<bool> createOrUpdateNurseAccount({
    required CaregiverModel caregiver,
    required String username,
    required String password,
    bool sendSms = true,
  }) async {
    final cleanUsername = username.trim();
    final cleanPassword = password.trim();

    if (cleanUsername.isEmpty || cleanPassword.isEmpty) {
      return false;
    }

    // فحص ما إذا كان اسم المستخدم مستخدم لشخص آخر
    final existingUserIndex = _users.indexWhere(
      (u) => u.username.toLowerCase() == cleanUsername.toLowerCase() && u.caregiverId != caregiver.id,
    );
    if (existingUserIndex != -1) {
      throw 'اسم المستخدم مستخدم بالفعل لحساب آخر، يرجى اختيار اسم مستخدم مختلف.';
    }

    // العثور على كافة حسابات الممرض وتحديثها أو إنشاء حساب جديد (لمنع بقاء أي حساب قديم بكلمة مرور قديمة)
    bool updatedExisting = false;
    for (int i = 0; i < _users.length; i++) {
      final u = _users[i];
      if (u.caregiverId == caregiver.id ||
          (u.roleType == 'nurse' && u.username.toLowerCase() == cleanUsername.toLowerCase())) {
        _users[i] = u.copyWith(
          username: cleanUsername,
          password: cleanPassword,
          displayName: caregiver.name,
          roleTitle: 'طاقم تمريض / مقدم خدمة',
          roleType: 'nurse',
          caregiverId: caregiver.id,
          phone: caregiver.phone,
        );
        updatedExisting = true;
      }
    }
    if (!updatedExisting) {
      final newUserId = 'usr_cg_${caregiver.id}';
      final newUser = UserModel(
        id: newUserId,
        username: cleanUsername,
        password: cleanPassword,
        displayName: caregiver.name,
        roleTitle: 'طاقم تمريض / مقدم خدمة',
        roleType: 'nurse',
        caregiverId: caregiver.id,
        phone: caregiver.phone,
        permissions: const UserPermissions(),
      );
      _users.add(newUser);
    }

    // تحديث ملف مقدم الخدمة
    final cgIdx = _caregivers.indexWhere((c) => c.id == caregiver.id);
    if (cgIdx != -1) {
      _caregivers[cgIdx] = _caregivers[cgIdx].copyWith(
        hasLoginAccount: true,
        loginUsername: cleanUsername,
        loginPassword: cleanPassword,
        lastSmsSentAt: sendSms ? DateTime.now() : _caregivers[cgIdx].lastSmsSentAt,
      );
    }

    await storageService.saveUsers(_users);
    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);

    // إرسال SMS تلقائي للممرض
    if (sendSms && caregiver.phone.trim().isNotEmpty) {
      await SmsService.sendNurseCredentials(
        phone: caregiver.phone.trim(),
        nurseName: caregiver.name,
        username: cleanUsername,
        password: cleanPassword,
        customGatewayUrl: storageService.getSmsGatewayEndpoint(),
      );
    }

    await _logAction(
      title: 'حساب تمريض ورسالة SMS',
      description: 'تم تفعيل حساب النظام للممرض: ${caregiver.name} (اسم المستخدم: $cleanUsername) ${sendSms ? "وإرسال رسالة SMS" : ""}',
      actionType: 'nurse_account',
    );

    SoundService.playNotificationSound();
    await _persistAndSync();
    notifyListeners();
    return true;
  }

  /// إعادة إرسال رسالة SMS ببيانات الدخول للممرض
  Future<SmsResult> resendNurseCredentialsSms(CaregiverModel caregiver) async {
    final username = caregiver.loginUsername?.isNotEmpty == true
        ? caregiver.loginUsername!.toUpperCase()
        : caregiver.code.toUpperCase();
    final password = caregiver.loginPassword ?? '123456';

    final result = await SmsService.sendNurseCredentials(
      phone: caregiver.phone.trim(),
      nurseName: caregiver.name,
      username: username,
      password: password,
      customGatewayUrl: storageService.getSmsGatewayEndpoint(),
    );

    final cgIdx = _caregivers.indexWhere((c) => c.id == caregiver.id);
    if (cgIdx != -1) {
      _caregivers[cgIdx] = _caregivers[cgIdx].copyWith(
        lastSmsSentAt: DateTime.now(),
      );
      _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    }

    await _logAction(
      title: 'إرسال SMS للممرض',
      description: 'تم إرسال رسالة SMS ببيانات الدخول للممرض: ${caregiver.name} على الهاتف: ${caregiver.phone}',
      actionType: 'nurse_sms',
    );

    SoundService.playNotificationSound();
    notifyListeners();
    return result;
  }

  /// تعطيل أو حذف حساب الممرض (يطرد الممرض تلقائياً من موبايله فوراً)
  Future<void> deleteNurseAccount(String caregiverId) async {
    _users.removeWhere((u) => u.caregiverId == caregiverId);
    final cgIdx = _caregivers.indexWhere((c) => c.id == caregiverId);
    if (cgIdx != -1) {
      _caregivers[cgIdx] = _caregivers[cgIdx].copyWith(
        hasLoginAccount: false,
        loginUsername: null,
        loginPassword: '__DISABLED__',
      );
    }
    await storageService.saveUsers(_users);
    _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
    await _persistAndSync();
    notifyListeners();
  }

  /// تسجيل الممرض لحضور ورديته من خلال بوابته الخاصة
  Future<void> nurseRecordShiftAttendance({
    required String clientId,
    required DateTime date,
    required String shiftType,
    required String startTime,
    required String endTime,
    double? hoursCount,
    required String notes,
    double? checkInLatitude,
    double? checkInLongitude,
    double? checkInAccuracy,
    DateTime? checkInAt,
  }) async {
    final cg = currentNurseCaregiver;
    if (cg == null) throw 'لا يمكن التعرف على حساب الممرض الحالي';

    final client = _clients.firstWhere(
      (c) => c.id == clientId,
      orElse: () => throw 'الحالة غير مسجلة بالنظام',
    );

    // اليومية المستحقة للممرض
    final double nurseRate = client.nurseDailyPrice > 0 ? client.nurseDailyPrice : cg.dailyPrice;
    // سعر العميل يحفظ داخلياً للشركة ولا يظهر للممرض نهائياً
    final double clientRate = client.dailyPrice;

    // التحقق الصارم من التواجد الفعلي عند مقر العميل (<= 500 متر) إذا كان للعميل لوكيشن محفوظ على البرنامج
    if (!isImpersonating && client.hasLocationCoordinates) {
      if (checkInLatitude == null || checkInLongitude == null || checkInLatitude.abs() <= 0.001) {
        throw '🛑 لا يمكن إثبات الحضور بدون تفعيل الموقع الدقيق (Precise GPS)!';
      }
      final distToClient = DispatchInvitationModel.distanceMeters(
        client.locationLatitude!,
        client.locationLongitude!,
        checkInLatitude,
        checkInLongitude,
      );
      if (distToClient > DispatchInvitationModel.maxCheckInDistanceMeters) {
        final distLabel = distToClient >= 1000
            ? '${(distToClient / 1000).toStringAsFixed(1)} كم'
            : '${distToClient.toStringAsFixed(0)} متر';
        throw '🛑 ممنوع إثبات الحضور من بعيد! موقعك الحالي يبعد عن لوكيشن حالة (${client.name}) بمسافة $distLabel — يجب الوصول عند العميل أولاً (أقل من 500 متر)، أو التواصل مع الإدارة لإثبات الحضور يدوياً.';
      }
    }

    // تحديث إحداثيات وموقع الممرض فورياً في السجل
    final bool hasValidCheckIn = checkInLatitude != null &&
        checkInLongitude != null &&
        checkInLatitude != 0.0 &&
        checkInLongitude != 0.0 &&
        checkInLatitude.abs() > 0.001 &&
        checkInLongitude.abs() > 0.001;

    if (hasValidCheckIn) {
      final idx = _caregivers.indexWhere((c) => c.id == cg.id);
      if (idx != -1) {
        _caregivers[idx] = _caregivers[idx].copyWith(
          lastLatitude: checkInLatitude,
          lastLongitude: checkInLongitude,
          lastLocationAccuracy: checkInAccuracy,
          lastLocationUpdate: checkInAt ?? DateTime.now(),
          lastLocationSource: 'shift_checkin',
        );
        _invalidateDerivedCaches();
    await storageService.saveCaregivers(_caregivers);
      }
    }

    // فحص ذكي ليوم التبديل التلقائي: هل يوجد ممرض آخر مسجل على نفس الحالة في نفس اليوم؟
    final dateKey = _dateKey(date);
    final existingOtherIdx = _serviceDays.indexWhere((d) =>
        d.clientId == clientId &&
        _dateKey(d.date) == dateKey &&
        d.shiftType != 'day_off' &&
        !isNurseNameMatch(d.nurseName, cg.name));

    if (existingOtherIdx != -1) {
      // يوم تبديل تلقائي بالحضور والانصراف: لا نمسح سجل الممرضة الأولى بل نقسم اليوم بينهما أوتوماتيك بالساعة!
      final other = _serviceDays[existingOtherIdx];
      final fullHours = standardShiftHoursForType(client.serviceType);
      final cleanStart = startTime.trim().isNotEmpty ? startTime.trim() : DateFormat('hh:mm a').format(checkInAt ?? DateTime.now());
      final cleanEnd = endTime.trim().isNotEmpty ? endTime.trim() : (other.startTime ?? '08:00 ص');
      final otherStart = (other.startTime ?? '').trim().isNotEmpty ? other.startTime!.trim() : '08:00 ص';
      final otherEnd = (other.endTime ?? '').trim().isNotEmpty ? other.endTime!.trim() : cleanStart;
      final outHours = other.hoursCount ??
          computeDurationHoursFromLabels(otherStart, otherEnd, fallbackHours: fullHours / 2);
      final inHours = hoursCount ??
          (fullHours - outHours).clamp(0.5, fullHours);

      _serviceDays[existingOtherIdx] = other.copyWith(
        startTime: otherStart,
        endTime: otherEnd,
        hoursCount: double.parse(outHours.clamp(0.5, fullHours).toStringAsFixed(1)),
        isHandoverSplit: true,
        handoverRole: 'outgoing',
        notes: other.notes.contains('يوم تبديل')
            ? other.notes
            : '${other.notes.isNotEmpty ? "${other.notes} | " : ""}🔄 يوم تبديل تلقائي (تسليم إلى ${cg.name})',
      );

      final incomingDay = ServiceDayModel(
        id: 'day_${_uuid.v4().substring(0, 8)}',
        clientId: clientId,
        clientName: client.name,
        date: DateTime(date.year, date.month, date.day),
        nurseName: getCanonicalNurseName(cg.name),
        shiftType: shiftType,
        clientPrice: clientRate,
        nursePrice: nurseRate,
        notes: '${notes.trim().isNotEmpty ? "${notes.trim()} | " : ""}🔄 يوم تبديل تلقائي (استلام من ${other.nurseName})',
        recordedBy: cg.name,
        createdAt: DateTime.now(),
        startTime: cleanStart,
        endTime: cleanEnd,
        hoursCount: double.parse(inHours.clamp(0.5, fullHours).toStringAsFixed(1)),
        checkInLatitude: hasValidCheckIn ? checkInLatitude : null,
        checkInLongitude: hasValidCheckIn ? checkInLongitude : null,
        checkInAccuracy: hasValidCheckIn ? checkInAccuracy : null,
        checkInAt: hasValidCheckIn ? checkInAt : null,
        isHandoverSplit: true,
        handoverRole: 'incoming',
      );
      _upsertHandoverShiftForNurse(incomingDay);
      _recalculateHandoverSplitPair(clientId, date);

      await _logAction(
        title: '🔄 تبديل وردية تلقائي بالحضور والانصراف',
        description: 'تم إثبات حضور (${cg.name}) الساعة $cleanStart بعد (${other.nurseName}) على حالة ${client.name} — وتم تقسيم أجر اليوم بينهما تلقائياً بالساعة دون مضاعفة سعر العميل',
        actionType: 'swap_caregiver',
        metadata: {'clientId': clientId, 'clientName': client.name, 'oldNurse': other.nurseName, 'newNurse': cg.name},
      );
      await _logAction(
        title: hasValidCheckIn ? '📍 إثبات حضور مقدم خدمة (يوم تبديل)' : '✅ إثبات حضور مقدم خدمة (يوم تبديل)',
        description: 'قام مقدم الخدمة (${cg.name}) بإثبات حضوره واستلام حالة (${client.name}) يوم ${ArabicDateFmt.dateTime.format(checkInAt ?? DateTime.now())}${hasValidCheckIn ? " [GPS مثبت 📍]" : ""}',
        actionType: 'nurse_checkin',
        metadata: {
          'caregiverId': cg.id,
          'caregiverName': cg.name,
          'clientId': clientId,
          'clientName': client.name,
          'hasGps': hasValidCheckIn,
        },
      );
      _invalidateDerivedCaches();
      await _persistAndSync();
      return;
    }

    await recordServiceDay(
      clientId: clientId,
      date: date,
      nurseName: cg.name,
      shiftType: shiftType,
      clientPrice: clientRate,
      nursePrice: nurseRate,
      notes: notes,
      startTime: startTime,
      endTime: endTime,
      hoursCount: hoursCount,
      checkInLatitude: hasValidCheckIn ? checkInLatitude : null,
      checkInLongitude: hasValidCheckIn ? checkInLongitude : null,
      checkInAccuracy: hasValidCheckIn ? checkInAccuracy : null,
      checkInAt: checkInAt ?? DateTime.now(),
    );

    await _logAction(
      title: hasValidCheckIn ? '📍 إثبات حضور مقدم خدمة عند الحالة' : '✅ إثبات حضور مقدم خدمة عند الحالة',
      description: 'قام مقدم الخدمة (${cg.name}) بإثبات حضوره عند حالة (${client.name}) يوم ${ArabicDateFmt.dateTime.format(checkInAt ?? DateTime.now())}${hasValidCheckIn ? " [موقع GPS مثبت 📍]" : " [بدون GPS]"}',
      actionType: 'nurse_checkin',
      metadata: {
        'caregiverId': cg.id,
        'caregiverName': cg.name,
        'clientId': clientId,
        'clientName': client.name,
        'hasGps': hasValidCheckIn,
      },
    );
    await _persistAndSync();
  }

  // =========================================================================
  // --- Caregiver Dues Requests & Smart 2-Hour Post-Payout Leakage Radar ---
  // =========================================================================

  /// التشغيل الذكي: هل نفعّل رادار التسريب بعد ساعتين افتراضياً وقت صرف المستحقات؟
  bool shouldDefaultEnablePostPayoutRadar(String nurseName, String clientId) {
    if (clientId.isEmpty) return true;
    final client = _clients.where((c) => c.id == clientId).firstOrNull;
    if (client == null) return true;
    if (client.status != 'active') return true;
    return !isNurseNameMatch(client.nurseAssigned, nurseName);
  }

  /// إرسال طلب صرف مستحقات من شاشة مقدم الخدمة (مع إشعار فوري لكل مستخدمي الإدارة)
  Future<DuesRequestModel> submitCaregiverDuesRequest({
    String transferMethod = 'wallet',
    String transferPhone = '',
    String walletOrNotes = '',
  }) async {
    final cg = currentNurseCaregiver;
    if (cg == null) {
      throw 'لا يمكن التعرف على حساب مقدم الخدمة الحالي';
    }
    final canonicalName = getCanonicalNurseName(cg.name);
    final elapsedShifts = getNurseElapsedShifts(canonicalName);
    final earned = getNurseElapsedEarned(canonicalName);
    final advances = getNurseTotalAdvances(canonicalName);
    final payouts = getNurseTotalPayouts(canonicalName);
    final remaining = getNurseElapsedRemainingBalance(canonicalName);
    final requestedAmt = remaining > 0 ? remaining : 0.0;

    // توحيد الأرقام العربية إلى إنجليزية وتنظيف المسافات لسهولة النسخ المباشر
    const arDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    String cleanPhone = transferPhone.trim();
    for (int i = 0; i < 10; i++) {
      cleanPhone = cleanPhone.replaceAll(arDigits[i], i.toString());
    }
    cleanPhone = cleanPhone.replaceAll(RegExp(r'[\s\-]'), '');
    if (cleanPhone.isEmpty) cleanPhone = cg.phone.trim();

    final cleanMethod = (transferMethod == 'instapay' || transferMethod == 'wallet') ? transferMethod : 'wallet';
    final methodLabel = cleanMethod == 'instapay' ? 'إنستاباي' : 'محفظة إلكترونية';

    String clientId = '';
    String clientName = '';
    final activeAssigned = _clients
        .where((c) => c.status == 'active' && c.id != 'cli_quick_visit' && isNurseNameMatch(c.nurseAssigned, canonicalName))
        .firstOrNull;
    if (activeAssigned != null) {
      clientId = activeAssigned.id;
      clientName = activeAssigned.name;
    } else if (elapsedShifts.isNotEmpty) {
      clientId = elapsedShifts.first.clientId;
      clientName = elapsedShifts.first.clientName;
    } else if ((cg.currentClientName ?? '').trim().isNotEmpty) {
      clientName = cg.currentClientName!.trim();
      final byName = _clients.where((c) => c.name.trim() == clientName).firstOrNull;
      if (byName != null) clientId = byName.id;
    }

    final req = DuesRequestModel(
      id: 'dreq_${_uuid.v4().substring(0, 8)}',
      caregiverId: cg.id,
      nurseName: canonicalName,
      phone: cg.phone,
      clientId: clientId,
      clientName: clientName,
      requestedAmount: requestedAmt,
      earnedAmount: earned,
      advancesAmount: advances,
      payoutsAmount: payouts,
      daysCount: elapsedShifts.length,
      transferMethod: cleanMethod,
      transferPhone: cleanPhone,
      walletOrNotes: walletOrNotes.trim(),
      status: 'pending',
      requestedAt: DateTime.now(),
    );

    _duesRequests.insert(0, req);
    await storageService.saveDuesRequests(_duesRequests);

    await _logAction(
      title: '💰 طلب صرف مستحقات — $canonicalName',
      description: 'مقدم الخدمة ($canonicalName) طالب مستحقاته بمبلغ ${requestedAmt.toStringAsFixed(0)} ج.م'
          '${clientName.isNotEmpty ? " • الحالة: $clientName" : ""}'
          ' • الاستلام: $methodLabel ($cleanPhone)'
          '${walletOrNotes.trim().isNotEmpty ? " • ملاحظة: ${walletOrNotes.trim()}" : ""}',
      actionType: 'dues_request',
      metadata: {
        'requestId': req.id,
        'nurseName': canonicalName,
        'clientId': clientId,
        'clientName': clientName,
        'requestedAmount': requestedAmt,
        'transferMethod': cleanMethod,
        'transferPhone': cleanPhone,
      },
    );

    await _persistAndSync();
    return req;
  }

  /// اعتماد وإرسال مستحقات مقدم الخدمة + جدولة رادار التسريب الذكي بعد ساعتين
  Future<void> approveAndSendDuesRequest({
    required String requestId,
    required double amount,
    required String paymentChannel,
    required bool enableTwoHourRadar,
    String notes = '',
  }) async {
    final idx = _duesRequests.indexWhere((r) => r.id == requestId);
    if (idx == -1) return;
    final req = _duesRequests[idx];
    final now = DateTime.now();

    if (amount > 0) {
      await recordNurseTransaction(
        nurseName: req.nurseName,
        amount: amount,
        date: now,
        type: 'payout',
        paymentChannel: paymentChannel,
        notes: 'صرف طلب مستحقات (${req.id})${notes.trim().isNotEmpty ? " • ${notes.trim()}" : ""}',
        clientId: req.clientId.isNotEmpty ? req.clientId : null,
        clientName: req.clientName.isNotEmpty ? req.clientName : null,
      );
    }

    final scheduledRadarAt = enableTwoHourRadar ? now.add(const Duration(hours: 2)) : null;
    _duesRequests[idx] = req.copyWith(
      status: 'paid',
      paidAmount: amount,
      paymentChannel: paymentChannel,
      processedAt: now,
      processedBy: _currentUser?.displayName ?? 'الإدارة',
      radarEnabled: enableTwoHourRadar,
      radarScheduledAt: scheduledRadarAt,
      radarActivated: false,
    );

    await storageService.saveDuesRequests(_duesRequests);

    final radarTxt = enableTwoHourRadar && scheduledRadarAt != null
        ? ' • 🛡️ رادار تسريب الحالات سيعمل تلقائياً بعد ساعتين (${DateFormat('hh:mm a').format(scheduledRadarAt)})'
        : ' • (رادار الساعتين موقوف — استمرار طبيعي بالخدمة)';
    await _logAction(
      title: '✅ تم إرسال مستحقات — ${req.nurseName}',
      description: 'تم صرف ${amount.toStringAsFixed(0)} ج.م لمقدم الخدمة (${req.nurseName}) بواسطة ${_currentUser?.displayName ?? "الإدارة"}$radarTxt',
      actionType: 'dues_payout_approved',
      metadata: {
        'requestId': req.id,
        'nurseName': req.nurseName,
        'amount': amount,
        'radarEnabled': enableTwoHourRadar,
        if (scheduledRadarAt != null) 'radarScheduledAt': scheduledRadarAt.toIso8601String(),
      },
    );

    await _persistAndSync();
  }

  /// رفض أو إغلاق طلب مستحقات مع تسجيل السبب
  Future<void> rejectDuesRequest(String requestId, {String reason = ''}) async {
    final idx = _duesRequests.indexWhere((r) => r.id == requestId);
    if (idx == -1) return;
    final req = _duesRequests[idx];
    _duesRequests[idx] = req.copyWith(
      status: 'rejected',
      processedAt: DateTime.now(),
      processedBy: _currentUser?.displayName ?? 'الإدارة',
      walletOrNotes: reason.trim().isNotEmpty
          ? '${req.walletOrNotes.isNotEmpty ? "${req.walletOrNotes} | " : ""}سبب الرفض: ${reason.trim()}'
          : req.walletOrNotes,
    );
    await storageService.saveDuesRequests(_duesRequests);
    await _persistAndSync();
  }

  // =========================================================================
  // --- Client WhatsApp Location & Caregiver Dispatch Invitations System ---
  // =========================================================================

  /// حفظ أو تحديث رابط لوكيشن الحالة (المبعوت من العميل على واتساب) مع استخراج الإحداثيات تلقائياً
  Future<void> updateClientLocation({
    required String clientId,
    required String locationUrl,
    double? latitude,
    double? longitude,
  }) async {
    final idx = _clients.indexWhere((c) => c.id == clientId);
    if (idx == -1) return;
    final cleanUrl = locationUrl.trim();
    final parsed = DispatchInvitationModel.parseCoordinatesFromText(cleanUrl);
    final effLat = latitude ?? parsed?.lat;
    final effLng = longitude ?? parsed?.lng;

    _clients[idx] = _clients[idx].copyWith(
      locationUrl: cleanUrl,
      locationLatitude: effLat,
      locationLongitude: effLng,
      clearLocationCoords: effLat == null && effLng == null && cleanUrl.isEmpty,
      updatedAt: DateTime.now(),
    );
    await storageService.saveClients(_clients);
    await _persistAndSync();
    notifyListeners();
  }

  /// إرسال دعوة / تكليف تحرّك لمقدم خدمة (جديد أو اشتغل عند الحالة قبل كده) على البرنامج
  /// بدون إظهار رقم تليفون العميل نهائياً — ومع لوكيشن الحالة المبعوت من العميل!
  Future<DispatchInvitationModel> sendDispatchInvitation({
    required String clientId,
    required String nurseName,
    String? locationUrl,
    double? clientLatitude,
    double? clientLongitude,
    DateTime? scheduledDate,
    String scheduledTimeLabel = '',
    double? nurseDailyPrice,
    String? shiftType,
    String notes = '',
  }) async {
    final clientIdx = _clients.indexWhere((c) => c.id == clientId);
    if (clientIdx == -1) throw 'الحالة غير موجودة في النظام';
    var client = _clients[clientIdx];

    // 1. إذا أرفقت الإدارة رابط لوكيشن جديد، نحفظه تلقائياً في ملف العميل أيضاً
    final cleanUrl = (locationUrl != null && locationUrl.trim().isNotEmpty)
        ? locationUrl.trim()
        : client.locationUrl.trim();
    final parsed = DispatchInvitationModel.parseCoordinatesFromText(cleanUrl);
    final effLat = clientLatitude ?? parsed?.lat ?? client.locationLatitude;
    final effLng = clientLongitude ?? parsed?.lng ?? client.locationLongitude;

    if (cleanUrl.isNotEmpty &&
        (cleanUrl != client.locationUrl || effLat != client.locationLatitude || effLng != client.locationLongitude)) {
      client = client.copyWith(
        locationUrl: cleanUrl,
        locationLatitude: effLat,
        locationLongitude: effLng,
        updatedAt: DateTime.now(),
      );
      _clients[clientIdx] = client;
      await storageService.saveClients(_clients);
    }

    final canonicalNurse = getCanonicalNurseName(nurseName.trim());
    final cg = findCaregiverByName(canonicalNurse);
    final now = DateTime.now();

    // إلغاء أي دعوة سابقة معلّقة لنفس العميل ونفس الممرض لمنع التكرار
    for (int i = 0; i < _dispatchInvitations.length; i++) {
      final old = _dispatchInvitations[i];
      if (old.isActive && old.clientId == client.id && isNurseNameMatch(old.nurseName, canonicalNurse)) {
        _dispatchInvitations[i] = old.copyWith(status: 'cancelled');
      }
    }

    final inv = DispatchInvitationModel(
      id: 'disp_${_uuid.v4().substring(0, 8)}',
      clientId: client.id,
      clientName: client.name,
      clientAddress: client.address,
      locationUrl: cleanUrl,
      clientLatitude: effLat,
      clientLongitude: effLng,
      caregiverId: cg?.id ?? '',
      nurseName: canonicalNurse,
      nursePhone: cg?.phone ?? '',
      shiftType: shiftType ?? client.serviceType,
      nurseDailyPrice: nurseDailyPrice ?? (client.nurseDailyPrice > 0 ? client.nurseDailyPrice : (cg?.dailyPrice ?? 0.0)),
      scheduledDate: scheduledDate ?? DateTime(now.year, now.month, now.day),
      scheduledTimeLabel: scheduledTimeLabel.trim(),
      notes: notes.trim(),
      sentBy: _currentUser?.displayName ?? 'الإدارة',
      sentAt: now,
      status: 'pending',
    );

    _dispatchInvitations.insert(0, inv);
    await storageService.saveDispatchInvitations(_dispatchInvitations);

    await _logAction(
      title: '🚗 إرسال دعوة تحرّك لمقدم خدمة',
      description: 'أرسل ${inv.sentBy} دعوة تحرّك إلى (${inv.nurseName}) للتوجه لحالة (${client.name})${inv.scheduledTimeLabel.isNotEmpty ? " — معاد الاستلام: ${inv.scheduledTimeLabel}" : ""}${cleanUrl.isNotEmpty ? " [مع لوكيشن الحالة 📍]" : ""}',
      actionType: 'dispatch_sent',
      metadata: {
        'dispatchId': inv.id,
        'clientId': client.id,
        'clientName': client.name,
        'nurseName': inv.nurseName,
      },
    );
    await _persistAndSync();
    return inv;
  }

  /// قبول مقدم الخدمة لدعوة التحرّك («أنا في الطريق الآن») مع إشعار وصوت قوي للإدارة
  Future<void> acceptDispatchInvitation(String dispatchId) async {
    final idx = _dispatchInvitations.indexWhere((d) => d.id == dispatchId);
    if (idx == -1) return;
    final old = _dispatchInvitations[idx];
    final now = DateTime.now();
    _dispatchInvitations[idx] = old.copyWith(
      status: 'en_route',
      acceptedAt: now,
    );
    await storageService.saveDispatchInvitations(_dispatchInvitations);
    await _logAction(
      title: '🚗 إثبات تحرّك مقدم خدمة في الطريق للحالة',
      description: 'قبل مقدم الخدمة (${old.nurseName}) دعوة التحرّك وهو في الطريق الآن إلى حالة (${old.clientName}) — ${ArabicDateFmt.dateTime.format(now)}',
      actionType: 'nurse_checkin',
      metadata: {
        'dispatchId': old.id,
        'clientId': old.clientId,
        'nurseName': old.nurseName,
      },
    );
    await _persistAndSync();
  }

  /// إثبات وصول مقدم الخدمة من موبايله — ممنوع إلا داخل نطاق <= 500 متر من لوكيشن الحالة + GPS دقيق <= 150 متر!
  Future<double?> completeDispatchCheckIn({
    required String dispatchId,
    required double latitude,
    required double longitude,
    required double accuracy,
    String notes = '',
  }) async {
    final idx = _dispatchInvitations.indexWhere((d) => d.id == dispatchId);
    if (idx == -1) throw 'الدعوة غير موجودة';
    final inv = _dispatchInvitations[idx];
    if (accuracy <= 0 || accuracy > 150.0) {
      throw '🛑 هاتفك يرسل موقعاً تقريبياً (±${accuracy.toStringAsFixed(0)} م) — يجب تفعيل «الموقع الدقيق / Precise Location» أولاً!';
    }

    final client = _clients.where((c) => c.id == inv.clientId).firstOrNull;
    final double? targetLat = inv.clientLatitude ?? client?.locationLatitude;
    final double? targetLng = inv.clientLongitude ?? client?.locationLongitude;
    double? dist;

    if (targetLat != null && targetLng != null && targetLat.abs() > 0.001 && targetLng.abs() > 0.001) {
      dist = DispatchInvitationModel.distanceMeters(targetLat, targetLng, latitude, longitude);
      if (dist > DispatchInvitationModel.maxCheckInDistanceMeters) {
        final distLabel = dist >= 1000
            ? '${(dist / 1000).toStringAsFixed(1)} كم'
            : '${dist.toStringAsFixed(0)} متر';
        throw '🛑 لا يمكنك إثبات الحضور الآن! موقعك يبعد عن لوكيشن حالة (${inv.clientName}) بمسافة $distLabel — يجب الوصول عند العميل أولاً (أقل من 500 متر)، أو التواصل مع الإدارة لإثبات الحضور يدوياً.';
      }
    }

    final now = DateTime.now();
    final startLabel = ArabicDateFmt.time.format(now);
    final stdHrs = standardShiftHoursForType(inv.shiftType);
    final endDt = now.add(Duration(hours: stdHrs.toInt()));
    final endLabel = ArabicDateFmt.time.format(endDt);
    final distNote = dist != null ? ' [وصول موثق على بُعد ${dist.toStringAsFixed(0)} متر من لوكيشن الحالة ✓]' : '';

    await nurseRecordShiftAttendance(
      clientId: inv.clientId,
      date: DateTime(now.year, now.month, now.day),
      shiftType: inv.shiftType,
      startTime: startLabel,
      endTime: endLabel,
      hoursCount: stdHrs,
      notes: '${notes.trim().isNotEmpty ? "${notes.trim()} • " : ""}استلام عبر دعوة التحرّك$distNote',
      checkInLatitude: latitude,
      checkInLongitude: longitude,
      checkInAccuracy: accuracy,
      checkInAt: now,
    );

    final reIdx = _dispatchInvitations.indexWhere((d) => d.id == dispatchId);
    if (reIdx != -1) {
      _dispatchInvitations[reIdx] = _dispatchInvitations[reIdx].copyWith(
        status: 'arrived_checked_in',
        arrivedAt: now,
        arrivalLatitude: latitude,
        arrivalLongitude: longitude,
        arrivalAccuracy: accuracy,
        arrivalDistanceMeters: dist,
      );
      await storageService.saveDispatchInvitations(_dispatchInvitations);
    }

    // تحديث اسم الممرض المعيّن على العميل تلقائياً إذا لم يكن مُعيّناً بعد
    final cIdx = _clients.indexWhere((c) => c.id == inv.clientId);
    if (cIdx != -1 && !isNurseNameMatch(_clients[cIdx].nurseAssigned, inv.nurseName)) {
      final prevN = (_clients[cIdx].nurseAssigned ?? '').trim();
      if (prevN.isNotEmpty) {
        _freezeUnloggedDaysBeforeDate(_clients[cIdx], DateTime(now.year, now.month, now.day), prevN, _clients[cIdx].nurseDailyPrice);
      }
      _clients[cIdx] = _clients[cIdx].copyWith(
        nurseAssigned: inv.nurseName,
        nurseDailyPrice: inv.nurseDailyPrice > 0 ? inv.nurseDailyPrice : _clients[cIdx].nurseDailyPrice,
        updatedAt: now,
      );
      _syncCaregiversWorkingStateFromActiveClients();
      await storageService.saveClients(_clients);
      await storageService.saveCaregivers(_caregivers);
    }

    await _persistAndSync();
    return dist;
  }

  /// إثبات الحضور يدوياً من الإدارة (وهدان / شيماء / زيزو) لأي دعوة تحرّك أو حالة عند تعذّر الـ GPS
  Future<void> adminManualCheckInDispatch({
    required String dispatchId,
    String reason = '',
    DateTime? checkInTime,
  }) async {
    final idx = _dispatchInvitations.indexWhere((d) => d.id == dispatchId);
    if (idx == -1) return;
    final inv = _dispatchInvitations[idx];
    final client = _clients.where((c) => c.id == inv.clientId).firstOrNull;
    final now = checkInTime ?? DateTime.now();
    final adminName = _currentUser?.displayName ?? 'الإدارة';
    final startLabel = ArabicDateFmt.time.format(now);
    final stdHrs = standardShiftHoursForType(inv.shiftType);
    final endLabel = ArabicDateFmt.time.format(now.add(Duration(hours: stdHrs.toInt())));

    if (client != null) {
      await recordServiceDay(
        clientId: client.id,
        date: DateTime(now.year, now.month, now.day),
        nurseName: inv.nurseName,
        shiftType: inv.shiftType,
        clientPrice: client.dailyPrice,
        nursePrice: inv.nurseDailyPrice > 0 ? inv.nurseDailyPrice : client.nurseDailyPrice,
        notes: '✅ إثبات حضور يدوي بواسطة ($adminName)${reason.trim().isNotEmpty ? " — السبب: ${reason.trim()}" : ""}',
        startTime: startLabel,
        endTime: endLabel,
        hoursCount: stdHrs,
        checkInAt: now,
      );
    }

    final reIdx = _dispatchInvitations.indexWhere((d) => d.id == dispatchId);
    if (reIdx != -1) {
      _dispatchInvitations[reIdx] = _dispatchInvitations[reIdx].copyWith(
        status: 'manual_checked_in',
        arrivedAt: now,
        manualCheckInBy: adminName,
        manualCheckInReason: reason.trim(),
      );
      await storageService.saveDispatchInvitations(_dispatchInvitations);
    }

    await _logAction(
      title: '✅ إثبات حضور يدوي من الإدارة',
      description: 'قام ($adminName) بإثبات حضور (${inv.nurseName}) يدوياً عند حالة (${inv.clientName}) يوم ${ArabicDateFmt.dateTime.format(now)}${reason.trim().isNotEmpty ? " — السبب: ${reason.trim()}" : ""}',
      actionType: 'service_days',
      metadata: {
        'dispatchId': inv.id,
        'clientId': inv.clientId,
        'nurseName': inv.nurseName,
      },
    );
    await _persistAndSync();
  }

  /// إلغاء دعوة تحرّك من الإدارة
  Future<void> cancelDispatchInvitation(String dispatchId) async {
    final idx = _dispatchInvitations.indexWhere((d) => d.id == dispatchId);
    if (idx == -1) return;
    _dispatchInvitations[idx] = _dispatchInvitations[idx].copyWith(status: 'cancelled');
    await storageService.saveDispatchInvitations(_dispatchInvitations);
    await _persistAndSync();
  }

  /// فحص وتفعيل رادار تسريب الحالات أوتوماتيك بعد مرور ساعتين من إرسال المستحقات
  Future<int> processScheduledPostPayoutRadars({bool silent = false}) async {
    final now = DateTime.now();
    int activatedCount = 0;

    for (int i = 0; i < _duesRequests.length; i++) {
      final req = _duesRequests[i];
      if (!req.isPaid || !req.radarEnabled || req.radarActivated || req.radarScheduledAt == null) {
        continue;
      }
      if (now.isBefore(req.radarScheduledAt!)) {
        continue;
      }

      final matchedClient = req.clientId.isNotEmpty
          ? _clients.where((c) => c.id == req.clientId).firstOrNull
          : _clients.where((c) => c.name.trim() == req.clientName.trim()).firstOrNull;
      final matchedCg = findCaregiverByName(req.nurseName);

      if (matchedClient == null || !matchedClient.isLeakageMonitoringDisabled) {
        double cLat = 30.0444;
        double cLon = 31.2357;
        if (matchedClient != null) {
          final clientShifts = _serviceDays
              .where((d) => d.clientId == matchedClient.id && d.checkInLatitude != null && d.checkInLatitude != 0.0)
              .toList();
          if (clientShifts.isNotEmpty) {
            cLat = clientShifts.last.checkInLatitude!;
            cLon = clientShifts.last.checkInLongitude!;
          }
        }
        final double nLat = matchedCg?.lastLatitude ?? cLat;
        final double nLon = matchedCg?.lastLongitude ?? cLon;
        final double dist = (matchedCg != null && matchedCg.hasLocation)
            ? LeakageAlertModel.calculateDistanceMeters(cLat, cLon, nLat, nLon)
            : 0.0;

        final alertId = 'payout_radar_${req.id}';
        final alreadyExists = _leakageAlerts.any((a) => a.id == alertId);
        if (!alreadyExists) {
          final alert = LeakageAlertModel(
            id: alertId,
            clientId: matchedClient?.id ?? req.clientId,
            clientName: matchedClient?.name ?? (req.clientName.isNotEmpty ? req.clientName : 'حالة سابقة'),
            clientAddress: matchedClient?.address ?? '',
            clientTerminatedAt: req.processedAt ?? now,
            nurseId: matchedCg?.id ?? req.nurseName,
            nurseName: req.nurseName,
            nursePhone: matchedCg?.phone ?? req.phone,
            clientLatitude: cLat,
            clientLongitude: cLon,
            nurseLatitude: nLat,
            nurseLongitude: nLon,
            distanceMeters: dist,
            detectedAt: now,
            suspicionLevel: dist <= 300 ? 'critical' : (dist <= 600 ? 'high' : 'medium'),
            notes: '🛡️ رادار ما بعد صرف المستحقات (بعد مرور ساعتين من الصرف): تفعيل المراقبة التلقائية للتأكد من مغادرة (${req.nurseName}) لمقر الحالة',
          );
          _leakageAlerts.insert(0, alert);
          _knownLeakageAlertIds.add(alertId);

          if (!isNurse) {
            SoundService.showOsNotification(
              title: '🚨 تفعيل رادار تسريب الحالات (بعد ساعتين من الصرف)',
              body: 'مقدم الخدمة: ${req.nurseName} • الحالة: ${alert.clientName} — رادار GPS نشط الآن للتأكد من مغادرته الحالة',
              tag: 'eg-radar-$alertId',
              soundType: 'leakage_alarm',
            );
          }
        }
      }

      _duesRequests[i] = req.copyWith(radarActivated: true);
      activatedCount++;
    }

    // القاعدة الثانية: فحص وتفعيل رادار تسريب الحالات أوتوماتيك بعد مرور ساعتين (+2 ساعة) من إثبات الانصراف!
    final deletedSet = _deletedIds.toSet();
    for (final shift in _serviceDays) {
      if (shift.checkOutAt == null || shift.shiftType == 'day_off') continue;
      final outAt = shift.checkOutAt!;
      final minsSinceOut = now.difference(outAt).inMinutes;
      // يعمل فقط بعد مرور ساعتين (120 دقيقة) وحتى 48 ساعة من الانصراف (حتى لا تعود ورديات قديمة)
      if (minsSinceOut < 120 || minsSinceOut > 2880) continue;

      final alertId = 'chkout_radar_${shift.id}';
      if (deletedSet.contains(alertId) || _leakageAlerts.any((a) => a.id == alertId)) continue;

      final matchedClient = _clients.where((c) => c.id == shift.clientId).firstOrNull;
      if (matchedClient != null && matchedClient.isLeakageMonitoringDisabled) continue;

      // منع التكرار لو رادار صرف المستحقات اشتغل لنفس الممرضة ونفس الحالة في آخر 4 ساعات
      final hasRecentSameAlert = _leakageAlerts.any((a) =>
          !a.isDismissed &&
          a.clientId == shift.clientId &&
          isNurseNameMatch(a.nurseName, shift.nurseName) &&
          now.difference(a.detectedAt).inHours.abs() < 4);
      if (hasRecentSameAlert) continue;

      final matchedCg = findCaregiverByName(shift.nurseName);
      double cLat = shift.checkInLatitude ?? shift.checkOutLatitude ?? 30.0444;
      double cLon = shift.checkInLongitude ?? shift.checkOutLongitude ?? 31.2357;
      if ((cLat == 30.0444 && cLon == 31.2357) && matchedClient != null) {
        final clientShifts = _serviceDays
            .where((d) => d.clientId == matchedClient.id && d.checkInLatitude != null && d.checkInLatitude != 0.0)
            .toList();
        if (clientShifts.isNotEmpty) {
          cLat = clientShifts.last.checkInLatitude!;
          cLon = clientShifts.last.checkInLongitude!;
        }
      }
      final double nLat = (matchedCg != null && matchedCg.hasLocation)
          ? matchedCg.lastLatitude!
          : (shift.checkOutLatitude ?? cLat);
      final double nLon = (matchedCg != null && matchedCg.hasLocation)
          ? matchedCg.lastLongitude!
          : (shift.checkOutLongitude ?? cLon);
      final double dist = LeakageAlertModel.calculateDistanceMeters(cLat, cLon, nLat, nLon);

      final alert = LeakageAlertModel(
        id: alertId,
        clientId: shift.clientId,
        clientName: shift.clientName,
        clientAddress: matchedClient?.address ?? '',
        clientTerminatedAt: outAt,
        nurseId: matchedCg?.id ?? shift.nurseName,
        nurseName: shift.nurseName,
        nursePhone: matchedCg?.phone ?? '',
        clientLatitude: cLat,
        clientLongitude: cLon,
        nurseLatitude: nLat,
        nurseLongitude: nLon,
        distanceMeters: dist,
        detectedAt: now,
        suspicionLevel: dist <= 300 ? 'critical' : (dist <= 600 ? 'high' : 'medium'),
        notes: '🛡️ رادار ما بعد الانصراف (بعد مرور ساعتين من انصراف ${ArabicDateFmt.dateTime.format(outAt)}): تفعيل المراقبة التلقائية للتأكد من مغادرة (${shift.nurseName}) لمقر حالة (${shift.clientName})',
      );
      _leakageAlerts.insert(0, alert);
      _knownLeakageAlertIds.add(alertId);
      activatedCount++;

      if (!isNurse) {
        SoundService.showOsNotification(
          title: '🚨 تفعيل رادار تسريب الحالات (بعد ساعتين من الانصراف)',
          body: 'مقدم الخدمة: ${shift.nurseName} • الحالة: ${shift.clientName} — رادار GPS نشط الآن للتأكد من مغادرته الحالة',
          tag: 'eg-radar-$alertId',
          soundType: 'leakage_alarm',
        );
      }
    }

    if (activatedCount > 0) {
      await storageService.saveDuesRequests(_duesRequests);
      await storageService.saveLeakageAlerts(_leakageAlerts);
      if (!silent) {
        await _persistAndSync();
      } else {
        _triggerBackgroundPush();
        notifyListeners();
      }
    }
    return activatedCount;
  }
}
