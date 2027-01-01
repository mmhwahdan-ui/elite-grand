import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;
import '../models/user_model.dart';
import '../models/client_model.dart';
import '../models/payment_model.dart';
import '../models/expense_model.dart';
import '../models/service_day_model.dart';
import '../models/nurse_transaction_model.dart';
import '../models/partner_loan_model.dart';
import '../models/partner_settlement_model.dart';
import '../models/app_notification_model.dart';
import '../models/caregiver_model.dart';
import '../models/chat_message_model.dart';
import '../models/case_offer_model.dart';
import '../models/management_instruction_model.dart';
import '../models/leakage_alert_model.dart';
import '../models/establishment_debt_model.dart';
import '../models/financial_settings_model.dart';
import '../models/dues_request_model.dart';
import '../models/dispatch_invitation_model.dart';

enum SyncStatus {
  idle,
  syncing,
  success,
  error,
  offline,
}

class SyncResult {
  final bool success;
  final String message;
  final bool hasChanges;
  final String? lastUpdated;
  final List<ClientModel>? clients;
  final List<PaymentModel>? payments;
  final List<ExpenseModel>? expenses;
  final List<ServiceDayModel>? serviceDays;
  final List<NurseTransactionModel>? nurseTransactions;
  final List<PartnerLoanModel>? partnerLoans;
  final List<PartnerSettlementModel>? partnerSettlements;
  final List<UserModel>? users;
  final List<CaregiverModel>? caregivers;
  final List<ChatMessageModel>? chatMessages;
  final List<CaseOfferModel>? caseOffers;
  final List<AppNotificationModel>? notifications;
  final List<ManagementInstructionModel>? managementInstructions;
  final List<LeakageAlertModel>? leakageAlerts;
  final List<String>? deletedIds;
  final Map<String, double>? openingBalances;
  final EstablishmentDebtLedger? establishmentDebt;
  final FinancialSettingsModel? financialSettings;
  final List<DuesRequestModel>? duesRequests;
  final List<DispatchInvitationModel>? dispatchInvitations;
  final Map<String, dynamic>? whatsappBridge;

  SyncResult({
    required this.success,
    required this.message,
    this.hasChanges = true,
    this.lastUpdated,
    this.clients,
    this.payments,
    this.expenses,
    this.serviceDays,
    this.nurseTransactions,
    this.partnerLoans,
    this.partnerSettlements,
    this.users,
    this.caregivers,
    this.chatMessages,
    this.caseOffers,
    this.notifications,
    this.managementInstructions,
    this.leakageAlerts,
    this.deletedIds,
    this.openingBalances,
    this.establishmentDebt,
    this.financialSettings,
    this.duesRequests,
    this.dispatchInvitations,
    this.whatsappBridge,
  });
}

class CloudSyncService {
  /// Primary 24/7 Dedicated Cloud Database on Google Firebase (elite-grand-nursing — 100% isolated!)
  static const String defaultFirebaseEndpoint =
      'https://elite-grand-nursing-default-rtdb.firebaseio.com/elite_grand.json';

  /// Official Firebase Web API Key for permanent Anonymous Auth on elite-grand-nursing (rules: auth != null)
  static const String firebaseWebApiKey = 'AIzaSyDY45ivuH8KAnsozvdJhjkGqVYqDMJTTXU';

  String? _firebaseIdToken;
  String? _firebaseRefreshToken;
  DateTime? _firebaseTokenExpiry;
  DateTime? _signUpBackoffUntil;
  Future<String?>? _inFlightTokenFuture;

  void _loadPersistedFirebaseAuth() {
    if (!kIsWeb) return;
    if (_firebaseIdToken != null || _firebaseRefreshToken != null) return;
    try {
      final idTok = web.window.localStorage.getItem('eg_fb_id_tok');
      final refTok = web.window.localStorage.getItem('eg_fb_ref_tok');
      final expMsStr = web.window.localStorage.getItem('eg_fb_exp_ms');
      if (idTok != null && idTok.isNotEmpty) _firebaseIdToken = idTok;
      if (refTok != null && refTok.isNotEmpty) _firebaseRefreshToken = refTok;
      final expMs = int.tryParse(expMsStr ?? '');
      if (expMs != null && expMs > 0) {
        _firebaseTokenExpiry = DateTime.fromMillisecondsSinceEpoch(expMs);
      }
    } catch (_) {}
  }

  void _persistFirebaseAuth() {
    if (!kIsWeb) return;
    try {
      if (_firebaseIdToken != null && _firebaseIdToken!.isNotEmpty) {
        web.window.localStorage.setItem('eg_fb_id_tok', _firebaseIdToken!);
      }
      if (_firebaseRefreshToken != null && _firebaseRefreshToken!.isNotEmpty) {
        web.window.localStorage.setItem('eg_fb_ref_tok', _firebaseRefreshToken!);
      }
      if (_firebaseTokenExpiry != null) {
        web.window.localStorage.setItem('eg_fb_exp_ms', _firebaseTokenExpiry!.millisecondsSinceEpoch.toString());
      }
    } catch (_) {}
  }

  Future<String?> _getValidFirebaseIdToken({bool forceRefresh = false}) async {
    _loadPersistedFirebaseAuth();
    final now = DateTime.now();
    if (!forceRefresh &&
        _firebaseIdToken != null &&
        _firebaseTokenExpiry != null &&
        now.isBefore(_firebaseTokenExpiry!)) {
      return _firebaseIdToken;
    }
    if (_inFlightTokenFuture != null && !forceRefresh) {
      return _inFlightTokenFuture!;
    }
    final fut = _fetchOrRefreshFirebaseToken(forceRefresh: forceRefresh);
    _inFlightTokenFuture = fut;
    try {
      return await fut;
    } finally {
      if (_inFlightTokenFuture == fut) _inFlightTokenFuture = null;
    }
  }

  Future<String?> _fetchOrRefreshFirebaseToken({bool forceRefresh = false}) async {
    _loadPersistedFirebaseAuth();
    // 1. ALWAYS try refreshing existing anonymous session first (never hits accounts:signUp IP limit!)
    if (_firebaseRefreshToken != null && _firebaseRefreshToken!.isNotEmpty) {
      try {
        final res = await http.post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=$firebaseWebApiKey'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: 'grant_type=refresh_token&refresh_token=${Uri.encodeComponent(_firebaseRefreshToken!)}',
        ).timeout(const Duration(seconds: 10));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final map = jsonDecode(res.body) as Map<String, dynamic>;
          final idTok = map['id_token']?.toString();
          final refTok = map['refresh_token']?.toString();
          final expSec = int.tryParse(map['expires_in']?.toString() ?? '3600') ?? 3600;
          if (idTok != null && idTok.isNotEmpty) {
            _firebaseIdToken = idTok;
            if (refTok != null && refTok.isNotEmpty) _firebaseRefreshToken = refTok;
            _firebaseTokenExpiry = DateTime.now().add(Duration(seconds: (expSec - 300).clamp(60, 3300)));
            _persistFirebaseAuth();
            return _firebaseIdToken;
          }
        }
      } catch (_) {}
    }

    // Respect brief backoff if Firebase returned TOO_MANY_ATTEMPTS_TRY_LATER
    if (_signUpBackoffUntil != null && DateTime.now().isBefore(_signUpBackoffUntil!)) {
      return _firebaseIdToken;
    }

    // 2. Sign up once for a fresh Firebase Anonymous Auth token and persist to localStorage
    try {
      final res = await http.post(
        Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$firebaseWebApiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'returnSecureToken': true}),
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final map = jsonDecode(res.body) as Map<String, dynamic>;
        final idTok = map['idToken']?.toString();
        final refTok = map['refreshToken']?.toString();
        final expSec = int.tryParse(map['expiresIn']?.toString() ?? '3600') ?? 3600;
        if (idTok != null && idTok.isNotEmpty) {
          _firebaseIdToken = idTok;
          _firebaseRefreshToken = refTok;
          _firebaseTokenExpiry = DateTime.now().add(Duration(seconds: (expSec - 300).clamp(60, 3300)));
          _signUpBackoffUntil = null;
          _persistFirebaseAuth();
          return _firebaseIdToken;
        }
      } else if (res.body.contains('TOO_MANY_ATTEMPTS')) {
        _signUpBackoffUntil = DateTime.now().add(const Duration(minutes: 2));
      }
    } catch (_) {}
    return _firebaseIdToken;
  }

  Future<Uri> _authedUri(String rawUrl, {bool forceRefresh = false}) async {
    final baseUri = Uri.parse(rawUrl);
    if (!rawUrl.contains('firebaseio.com')) return baseUri;
    final token = await _getValidFirebaseIdToken(forceRefresh: forceRefresh);
    if (token == null || token.isEmpty) return baseUri;
    final qp = Map<String, String>.from(baseUri.queryParameters);
    qp['auth'] = token;
    return baseUri.replace(queryParameters: qp);
  }

  Future<http.Response> _authedGet(String rawUrl, {Duration timeout = const Duration(seconds: 12)}) async {
    var uri = await _authedUri(rawUrl);
    var res = await http.get(uri, headers: {'Accept': 'application/json'}).timeout(timeout);
    if ((res.statusCode == 401 || res.statusCode == 403) && rawUrl.contains('firebaseio.com')) {
      uri = await _authedUri(rawUrl, forceRefresh: true);
      res = await http.get(uri, headers: {'Accept': 'application/json'}).timeout(timeout);
    }
    return res;
  }

  Future<http.Response> _authedPut(String rawUrl, List<int> bodyBytes, {Duration timeout = const Duration(seconds: 15)}) async {
    var uri = await _authedUri(rawUrl);
    var res = await http.put(
      uri,
      headers: {'Content-Type': 'application/json; charset=utf-8', 'Accept': 'application/json'},
      body: bodyBytes,
    ).timeout(timeout);
    if ((res.statusCode == 401 || res.statusCode == 403) && rawUrl.contains('firebaseio.com')) {
      uri = await _authedUri(rawUrl, forceRefresh: true);
      res = await http.put(
        uri,
        headers: {'Content-Type': 'application/json; charset=utf-8', 'Accept': 'application/json'},
        body: bodyBytes,
      ).timeout(timeout);
    }
    return res;
  }

  String? cloudEndpoint;
  SyncStatus status = SyncStatus.idle;
  DateTime? lastSyncTime;
  String? lastErrorMessage;
  bool isPermissionError = false;
  Timer? _periodicTimer;
  String? _lastKnownRemoteTimestamp;
  void Function(String ts)? onRemoteTimestampUpdated;
  String? get lastKnownRemoteTimestamp => _lastKnownRemoteTimestamp;
  void setInitialRemoteTimestamp(String? ts) {
    if (ts != null && ts.isNotEmpty) {
      _lastKnownRemoteTimestamp = ts;
    }
  }
  void _updateRemoteTimestamp(String ts) {
    if (ts.isEmpty) return;
    _lastKnownRemoteTimestamp = ts;
    onRemoteTimestampUpdated?.call(ts);
  }
  bool _isAutoSyncRunning = false;
  bool _hasAttachedVisibilityListener = false;

  CloudSyncService({this.cloudEndpoint});

  String get effectiveEndpoint {
    if (cloudEndpoint != null && cloudEndpoint!.trim().isNotEmpty) {
      final custom = cloudEndpoint!.trim();
      // Auto-migrate any device still pointing at the old shared elite-grand-8a6c3 DB to the dedicated DB!
      if (!custom.contains('elite-grand-8a6c3-default-rtdb.firebaseio.com')) {
        return custom;
      }
    }
    // If running on local developer/office machine, can connect to localhost
    if (kIsWeb) {
      try {
        final origin = Uri.base.origin;
        if (origin.contains('localhost') || origin.contains('127.0.0.1')) {
          return 'http://localhost:8080/api/data';
        }
      } catch (_) {}
    }
    // Default to the 24/7 Dedicated Firebase Cloud Database
    return defaultFirebaseEndpoint;
  }

  // Start background auto sync with smart 8s lightweight checking and tab visibility awareness
  void startAutoSync(Future<void> Function() onSyncTriggered) {
    _periodicTimer?.cancel();
    onSyncTriggered();

    if (kIsWeb && !_hasAttachedVisibilityListener) {
      _hasAttachedVisibilityListener = true;
      try {
        web.document.addEventListener('visibilitychange', (web.Event e) {
          if (!web.document.hidden) {
            onSyncTriggered();
          }
        }.toJS);
      } catch (_) {}
    }

    int hiddenTickCounter = 0;
    _periodicTimer = Timer.periodic(const Duration(seconds: 8), (_) async {
      if (_isAutoSyncRunning) return;
      if (kIsWeb) {
        try {
          if (web.document.hidden) {
            // While app is minimized/in background, check every 16s using lightweight 30-byte timestamp check
            // so OS notifications & sound alerts still fire for new cases, chat, and admin events!
            hiddenTickCounter++;
            if (hiddenTickCounter % 2 != 0) return;
          } else {
            hiddenTickCounter = 0;
          }
        } catch (_) {}
      }

      _isAutoSyncRunning = true;
      try {
        await onSyncTriggered();
      } finally {
        _isAutoSyncRunning = false;
      }
    });
  }

  void stopAutoSync() {
    _periodicTimer?.cancel();
  }

  // Push all local data to Cloud with deletedIds, openingBalances and notifications
  Future<bool> pushData({
    required List<ClientModel> clients,
    required List<PaymentModel> payments,
    required List<ExpenseModel> expenses,
    List<ServiceDayModel> serviceDays = const [],
    List<NurseTransactionModel> nurseTransactions = const [],
    List<PartnerLoanModel> partnerLoans = const [],
    List<PartnerSettlementModel> partnerSettlements = const [],
    required List<UserModel> users,
    List<CaregiverModel> caregivers = const [],
    List<ChatMessageModel> chatMessages = const [],
    List<CaseOfferModel> caseOffers = const [],
    List<AppNotificationModel> notifications = const [],
    List<ManagementInstructionModel> managementInstructions = const [],
    List<LeakageAlertModel> leakageAlerts = const [],
    List<String> deletedIds = const [],
    Map<String, double>? openingBalances,
    EstablishmentDebtLedger? establishmentDebt,
    FinancialSettingsModel? financialSettings,
    List<DuesRequestModel> duesRequests = const [],
    List<DispatchInvitationModel> dispatchInvitations = const [],
    bool isFinancialReset = false,
    bool resetServiceDays = false,
  }) async {
    final endpoint = effectiveEndpoint;

    try {
      status = SyncStatus.syncing;

      List<ClientModel> mergedClients = List.from(clients);
      List<CaregiverModel> mergedCaregivers = List.from(caregivers);
      List<UserModel> mergedUsers = List.from(users);
      List<PaymentModel> mergedPayments = List.from(payments);
      List<ExpenseModel> mergedExpenses = List.from(expenses);
      List<ServiceDayModel> mergedServiceDays = List.from(serviceDays);
      List<NurseTransactionModel> mergedNurseTransactions = List.from(nurseTransactions);
      List<PartnerLoanModel> mergedPartnerLoans = List.from(partnerLoans);
      List<PartnerSettlementModel> mergedPartnerSettlements = List.from(partnerSettlements);
      List<ChatMessageModel> mergedChatMessages = List.from(chatMessages);
      List<CaseOfferModel> mergedCaseOffers = List.from(caseOffers);
      List<AppNotificationModel> mergedNotifications = List.from(notifications);
      List<ManagementInstructionModel> mergedInstructions = List.from(managementInstructions);
      List<LeakageAlertModel> mergedLeakageAlerts = List.from(leakageAlerts);
      List<DuesRequestModel> mergedDuesRequests = List.from(duesRequests);
      List<DispatchInvitationModel> mergedDispatchInvitations = List.from(dispatchInvitations);
      List<String> combinedDeletedIds = List.from(deletedIds);

      // Fetch remote first to prevent an old device with partial data from wiping cloud records.
      // CRITICAL: Never execute PUT if the pre-merge GET fails, otherwise a slow 4G connection
      // on a new device could overwrite the entire cloud database with empty/partial local state!
      bool remoteFetchOk = false;
      Map<String, double>? effectiveOpeningBalances = openingBalances;
      EstablishmentDebtLedger? effectiveEstDebt = establishmentDebt;
      FinancialSettingsModel? effectiveFinSettings = financialSettings;
      Map<String, dynamic>? preservedWhatsAppBridge;
      try {
        final checkRes = await _authedGet(endpoint, timeout: const Duration(seconds: 12));
        if (checkRes.statusCode == 401 || checkRes.statusCode == 403) {
          status = SyncStatus.error;
          isPermissionError = true;
          lastErrorMessage = 'رفض صلاحية السحابة (${checkRes.statusCode}) — يرجى التحقق من قواعد Firebase';
          return false;
        }
        if (checkRes.statusCode >= 200 && checkRes.statusCode < 300) {
          remoteFetchOk = true;
          isPermissionError = false;
          lastErrorMessage = null;
        }
        if (remoteFetchOk && checkRes.body.isNotEmpty && checkRes.body != 'null') {
          final Map<String, dynamic> remote = jsonDecode(utf8.decode(checkRes.bodyBytes));
          // Always preserve live WhatsApp bridge node untouched by regular financial/ops PUTs!
          if (remote['whatsappBridge'] is Map) {
            preservedWhatsAppBridge = Map<String, dynamic>.from(remote['whatsappBridge'] as Map);
          }
          // Protect non-zero remote openingBalances from being overwritten by an uninitialized/zero local device
          if (!isFinancialReset && remote['openingBalances'] is Map) {
            final rob = remote['openingBalances'] as Map;
            final rBank = (rob['bank'] as num?)?.toDouble() ?? 0.0;
            final rWallet = (rob['wallet'] as num?)?.toDouble() ?? 0.0;
            final rCash = (rob['cash'] as num?)?.toDouble() ?? 0.0;
            final localSum = ((effectiveOpeningBalances?['bank'] ?? 0.0).abs() +
                (effectiveOpeningBalances?['wallet'] ?? 0.0).abs() +
                (effectiveOpeningBalances?['cash'] ?? 0.0).abs());
            if (localSum < 0.01 && (rBank != 0.0 || rWallet != 0.0 || rCash != 0.0)) {
              effectiveOpeningBalances = {'bank': rBank, 'wallet': rWallet, 'cash': rCash};
            }
          }
          if (remote['financialSettings'] is Map) {
            final remoteFin = FinancialSettingsModel.fromMap(Map<String, dynamic>.from(remote['financialSettings'] as Map));
            if (effectiveFinSettings == null ||
                (remoteFin.updatedAt.isNotEmpty &&
                    (effectiveFinSettings.updatedAt.isEmpty ||
                        remoteFin.updatedAt.compareTo(effectiveFinSettings.updatedAt) > 0))) {
              effectiveFinSettings = remoteFin;
            }
          }
          if (!isFinancialReset && remote['establishmentDebt'] is Map) {
            final remoteEst = EstablishmentDebtLedger.fromMap(Map<String, dynamic>.from(remote['establishmentDebt'] as Map));
            if (effectiveEstDebt == null || (effectiveEstDebt.transactions.isEmpty && remoteEst.transactions.isNotEmpty)) {
              effectiveEstDebt = remoteEst;
            }
          }
          final delSet = deletedIds.toSet();
          if (remote['deletedIds'] is List) {
            for (var did in (remote['deletedIds'] as List)) {
              final didStr = did.toString();
              delSet.add(didStr);
              if (!combinedDeletedIds.contains(didStr)) {
                combinedDeletedIds.add(didStr);
              }
            }
          }

          if (remote['caregivers'] is List) {
            final remoteCgs = (remote['caregivers'] as List)
                .map((e) => CaregiverModel.fromMap(Map<String, dynamic>.from(e)))
                .where((c) => !delSet.contains(c.id))
                .toList();
            final cgMap = {for (var c in remoteCgs) c.id: c};
            for (var c in caregivers) {
              if (!delSet.contains(c.id)) {
                final existing = cgMap[c.id];
                if (existing == null || !existing.updatedAt.isAfter(c.updatedAt)) {
                  cgMap[c.id] = c;
                }
              }
            }
            mergedCaregivers = cgMap.values.toList();
          }

          if (remote['clients'] is List) {
            final remoteCls = (remote['clients'] as List)
                .map((e) => ClientModel.fromMap(Map<String, dynamic>.from(e)))
                .where((c) => !delSet.contains(c.id))
                .toList();
            final clMap = {for (var c in remoteCls) c.id: c};
            for (var c in clients) {
              if (!delSet.contains(c.id)) {
                final existing = clMap[c.id];
                if (existing == null || !existing.updatedAt.isAfter(c.updatedAt)) {
                  clMap[c.id] = c;
                }
              }
            }
            mergedClients = clMap.values.toList();
          }

          if (remote['users'] is List) {
            final remoteUsrs = (remote['users'] as List)
                .map((e) => UserModel.fromMap(Map<String, dynamic>.from(e)))
                .where((u) => !delSet.contains(u.id) && (u.caregiverId == null || !delSet.contains(u.caregiverId!)))
                .toList();
            final uMap = {for (var u in remoteUsrs) u.id: u};
            for (var u in users) {
              if (!delSet.contains(u.id) && (u.caregiverId == null || !delSet.contains(u.caregiverId!))) {
                uMap[u.id] = u;
              }
            }
            mergedUsers = uMap.values.toList();
          }

          if (!isFinancialReset) {
            if (remote['payments'] is List) {
              final remotePays = (remote['payments'] as List)
                  .map((e) => PaymentModel.fromMap(Map<String, dynamic>.from(e)))
                  .where((p) => !delSet.contains(p.id) && !delSet.contains(p.clientId))
                  .toList();
              final payMap = {for (var p in remotePays) p.id: p};
              for (var p in payments) {
                if (!delSet.contains(p.id) && !delSet.contains(p.clientId)) payMap[p.id] = p;
              }
              mergedPayments = payMap.values.toList();
            }

            if (remote['expenses'] is List) {
              final remoteExps = (remote['expenses'] as List)
                  .map((e) => ExpenseModel.fromMap(Map<String, dynamic>.from(e)))
                  .where((e) => !delSet.contains(e.id))
                  .toList();
              final expMap = {for (var e in remoteExps) e.id: e};
              for (var e in expenses) {
                if (!delSet.contains(e.id)) expMap[e.id] = e;
              }
              mergedExpenses = expMap.values.toList();
            }

            if (!resetServiceDays && remote['serviceDays'] is List) {
              final remoteDays = (remote['serviceDays'] as List)
                  .map((e) => ServiceDayModel.fromMap(Map<String, dynamic>.from(e)))
                  .where((d) => !delSet.contains(d.id) && !delSet.contains(d.clientId))
                  .toList();
              final dayMap = {for (var d in remoteDays) d.id: d};
              for (var d in serviceDays) {
                if (!delSet.contains(d.id) && !delSet.contains(d.clientId)) dayMap[d.id] = d;
              }
              mergedServiceDays = dayMap.values.toList();
            }

            if (remote['nurseTransactions'] is List) {
              final remoteTxs = (remote['nurseTransactions'] as List)
                  .map((e) => NurseTransactionModel.fromMap(Map<String, dynamic>.from(e)))
                  .where((t) => !delSet.contains(t.id))
                  .toList();
              final txMap = {for (var t in remoteTxs) t.id: t};
              for (var t in nurseTransactions) {
                if (!delSet.contains(t.id)) txMap[t.id] = t;
              }
              mergedNurseTransactions = txMap.values.toList();
            }

            if (remote['partnerLoans'] is List) {
              final remoteLoans = (remote['partnerLoans'] as List)
                  .map((e) => PartnerLoanModel.fromMap(Map<String, dynamic>.from(e)))
                  .where((l) => !delSet.contains(l.id))
                  .toList();
              final lMap = {for (var l in remoteLoans) l.id: l};
              for (var l in partnerLoans) {
                if (!delSet.contains(l.id)) lMap[l.id] = l;
              }
              mergedPartnerLoans = lMap.values.toList();
            }

            if (remote['partnerSettlements'] is List) {
              final remoteSets = (remote['partnerSettlements'] as List)
                  .map((e) => PartnerSettlementModel.fromMap(Map<String, dynamic>.from(e)))
                  .where((s) => !delSet.contains(s.id))
                  .toList();
              final sMap = {for (var s in remoteSets) s.id: s};
              for (var s in partnerSettlements) {
                if (!delSet.contains(s.id)) sMap[s.id] = s;
              }
              mergedPartnerSettlements = sMap.values.toList();
            }
          }

          if (remote['chatMessages'] is List) {
            final remoteMsgs = (remote['chatMessages'] as List)
                .map((e) => ChatMessageModel.fromMap(Map<String, dynamic>.from(e)))
                .toList();
            final msgMap = {for (var m in remoteMsgs) m.id: m};
            for (var m in chatMessages) {
              msgMap[m.id] = m;
            }
            final sorted = msgMap.values.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
            mergedChatMessages = sorted.take(300).toList();
          }

          if (remote['caseOffers'] is List) {
            final remoteOffers = (remote['caseOffers'] as List)
                .map((e) => CaseOfferModel.fromMap(Map<String, dynamic>.from(e)))
                .where((o) => !delSet.contains(o.id))
                .toList();
            final oMap = {for (var o in remoteOffers) o.id: o};
            for (var o in caseOffers) {
              if (!delSet.contains(o.id)) oMap[o.id] = o;
            }
            mergedCaseOffers = oMap.values.toList();
          }

          if (remote['managementInstructions'] is List) {
            final remoteIns = (remote['managementInstructions'] as List)
                .map((e) => ManagementInstructionModel.fromMap(Map<String, dynamic>.from(e)))
                .toList();
            final insMap = {for (var i in remoteIns) i.id: i};
            for (var i in managementInstructions) {
              insMap[i.id] = i;
            }
            mergedInstructions = insMap.values.toList();
          }

          if (remote['notifications'] is List) {
            final remoteNotifs = (remote['notifications'] as List)
                .map((e) => AppNotificationModel.fromMap(Map<String, dynamic>.from(e)))
                .toList();
            final nMap = {for (var n in remoteNotifs) n.id: n};
            for (var n in notifications) {
              final existing = nMap[n.id];
              // Keep reverted=true sticky so an older device never clears Wahdan's undo badge!
              if (existing != null &&
                  existing.metadata?['reverted'] == true &&
                  n.metadata?['reverted'] != true) {
                continue;
              }
              nMap[n.id] = n;
            }
            final sortedN = nMap.values.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
            mergedNotifications = sortedN.take(250).toList();
          }

          if (remote['leakageAlerts'] is List) {
            final remoteAlerts = (remote['leakageAlerts'] as List)
                .map((e) => LeakageAlertModel.fromJson(Map<String, dynamic>.from(e)))
                .where((a) => !delSet.contains(a.id))
                .toList();
            final lMap = {for (var a in remoteAlerts) a.id: a};
            for (var a in leakageAlerts) {
              if (delSet.contains(a.id)) continue;
              final existing = lMap[a.id];
              // Never allow a stale device to resurrect an already-dismissed alert!
              if (existing != null && existing.isDismissed && !a.isDismissed) {
                continue;
              }
              lMap[a.id] = a;
            }
            final sortedL = lMap.values.toList()..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
            mergedLeakageAlerts = sortedL.take(80).toList();
          } else {
            mergedLeakageAlerts = leakageAlerts.where((a) => !delSet.contains(a.id)).toList();
          }

          if (remote['duesRequests'] is List) {
            final remoteReqs = (remote['duesRequests'] as List)
                .whereType<Map>()
                .map((e) => DuesRequestModel.fromMap(Map<String, dynamic>.from(e)))
                .where((r) => !delSet.contains(r.id))
                .toList();
            final rMap = {for (var r in remoteReqs) r.id: r};
            for (var r in duesRequests) {
              if (delSet.contains(r.id)) continue;
              final existing = rMap[r.id];
              // Never revert an already processed (paid/rejected) or radar-activated request back to stale pending!
              if (existing != null && !existing.isPending && r.isPending) continue;
              if (existing != null && existing.radarActivated && !r.radarActivated) continue;
              rMap[r.id] = r;
            }
            final sortedR = rMap.values.toList()..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
            mergedDuesRequests = sortedR.take(120).toList();
          } else {
            mergedDuesRequests = duesRequests.where((r) => !delSet.contains(r.id)).toList();
          }
          if (remote['dispatchInvitations'] is List) {
            final remoteDisps = (remote['dispatchInvitations'] as List)
                .whereType<Map>()
                .map((e) => DispatchInvitationModel.fromMap(Map<String, dynamic>.from(e)))
                .where((d) => !delSet.contains(d.id))
                .toList();
            final dMap = {for (var d in remoteDisps) d.id: d};
            int rank(String st) {
              switch (st) {
                case 'cancelled': return 4;
                case 'arrived_checked_in':
                case 'manual_checked_in': return 3;
                case 'en_route': return 2;
                default: return 1;
              }
            }
            for (var d in dispatchInvitations) {
              if (delSet.contains(d.id)) continue;
              final existing = dMap[d.id];
              if (existing != null && rank(existing.status) > rank(d.status)) continue;
              dMap[d.id] = d;
            }
            final sortedD = dMap.values.toList()..sort((a, b) => b.sentAt.compareTo(a.sentAt));
            mergedDispatchInvitations = sortedD.take(150).toList();
          } else {
            mergedDispatchInvitations = dispatchInvitations.where((d) => !delSet.contains(d.id)).toList();
          }
        }
      } catch (_) {}

      if (!remoteFetchOk) {
        status = SyncStatus.offline;
        return false;
      }

      final nowIso = DateTime.now().toIso8601String();
      final payload = {
        'lastUpdated': nowIso,
        'isFinancialReset': isFinancialReset,
        'resetServiceDays': resetServiceDays,
        'deletedIds': combinedDeletedIds,
        'openingBalances':
            effectiveOpeningBalances ?? {'bank': 0.0, 'wallet': 0.0, 'cash': 0.0},
        'clients': mergedClients.map((c) => c.toMap()).toList(),
        'payments': mergedPayments.map((p) => p.toMap()).toList(),
        'expenses': mergedExpenses.map((e) => e.toMap()).toList(),
        'serviceDays': mergedServiceDays.map((d) => d.toMap()).toList(),
        'nurseTransactions': mergedNurseTransactions.map((t) => t.toMap()).toList(),
        'partnerLoans': mergedPartnerLoans.map((l) => l.toMap()).toList(),
        'partnerSettlements': mergedPartnerSettlements.map((s) => s.toMap()).toList(),
        'users': mergedUsers.map((u) => u.toMap()).toList(),
        'caregivers': mergedCaregivers.map((c) => c.toMap()).toList(),
        'chatMessages': mergedChatMessages.take(300).map((m) => m.toMap()).toList(),
        'caseOffers': mergedCaseOffers.map((o) => o.toMap()).toList(),
        'notifications': mergedNotifications.take(250).map((n) => n.toMap()).toList(),
        'managementInstructions': mergedInstructions.map((i) => i.toMap()).toList(),
        'leakageAlerts': mergedLeakageAlerts.take(80).map((a) => a.toJson()).toList(),
        'duesRequests': mergedDuesRequests.take(120).map((r) => r.toMap()).toList(),
        'dispatchInvitations': mergedDispatchInvitations.take(150).map((d) => d.toMap()).toList(),
        if (effectiveEstDebt != null) 'establishmentDebt': effectiveEstDebt.toMap(),
        if (effectiveFinSettings != null) 'financialSettings': effectiveFinSettings.toMap(),
        if (preservedWhatsAppBridge != null) 'whatsappBridge': preservedWhatsAppBridge,
      };

      final response = await _authedPut(
        endpoint,
        utf8.encode(jsonEncode(payload)),
        timeout: const Duration(seconds: 15),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        status = SyncStatus.success;
        isPermissionError = false;
        lastErrorMessage = null;
        lastSyncTime = DateTime.now();
        _updateRemoteTimestamp(nowIso);
        return true;
      } else {
        status = SyncStatus.error;
        if (response.statusCode == 401 || response.statusCode == 403) {
          isPermissionError = true;
          lastErrorMessage = 'رفض صلاحية السحابة (${response.statusCode}) — يرجى التحقق من قواعد Firebase';
        } else {
          lastErrorMessage = 'فشل رفع البيانات: رمز ${response.statusCode}';
        }
        return false;
      }
    } catch (e) {
      status = SyncStatus.offline;
      return false;
    }
  }

  // Pull latest data from Cloud with smart lightweight timestamp check
  Future<SyncResult> pullData({bool force = false}) async {
    final endpoint = effectiveEndpoint;

    try {
      // 1. Lightweight subkey check on Firebase (30 bytes instead of ~120KB) ONLY when we already
      //    have a cached timestamp locally; on a brand-new device (_lastKnownRemoteTimestamp == null),
      //    skip the extra roundtrip and fetch the full payload directly in one single request!
      if (!force && _lastKnownRemoteTimestamp != null && endpoint.contains('firebaseio.com')) {
        final tsUrl = endpoint.endsWith('.json')
            ? endpoint.replaceAll('.json', '/lastUpdated.json')
            : '$endpoint/lastUpdated.json';
        try {
          final tsRes = await _authedGet(tsUrl, timeout: const Duration(seconds: 6));

          if (tsRes.statusCode == 401 || tsRes.statusCode == 403) {
            status = SyncStatus.error;
            isPermissionError = true;
            lastErrorMessage = 'رفض صلاحية السحابة (${tsRes.statusCode}) — يرجى فتح قواعد Firebase';
            return SyncResult(
              success: false,
              message: lastErrorMessage!,
            );
          }
          if (tsRes.statusCode >= 200 && tsRes.statusCode < 300 && tsRes.body.isNotEmpty && tsRes.body != 'null') {
            isPermissionError = false;
            lastErrorMessage = null;
            final remoteTs = tsRes.body.trim().replaceAll('"', '');
            if (_lastKnownRemoteTimestamp != null && _lastKnownRemoteTimestamp == remoteTs) {
              // Remote cloud data has NOT changed! No need to download 150KB or rebuild UI!
              status = SyncStatus.success;
              return SyncResult(
                success: true,
                hasChanges: false,
                lastUpdated: remoteTs,
                message: 'قاعدة البيانات السحابية محدثة (لا توجد تغييرات)',
              );
            }
          }
        } catch (_) {}
      }

      status = SyncStatus.syncing;
      final response = await _authedGet(endpoint, timeout: const Duration(seconds: 12));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty || response.body == 'null') {
          status = SyncStatus.success;
          return SyncResult(success: true, hasChanges: false, message: 'قاعدة البيانات فارغة');
        }

        final Map<String, dynamic> data = jsonDecode(utf8.decode(response.bodyBytes));

        final remoteTs = data['lastUpdated']?.toString();
        if (remoteTs != null && remoteTs.isNotEmpty) {
          _updateRemoteTimestamp(remoteTs);
        }

        List<String>? remoteDeletedIds;
        if (data['deletedIds'] is List) {
          remoteDeletedIds = (data['deletedIds'] as List)
              .map((e) => e.toString())
              .toList();
        }

        Map<String, double>? remoteOpeningBalances;
        if (data['openingBalances'] is Map) {
          final ob = data['openingBalances'] as Map;
          remoteOpeningBalances = {
            'bank': (ob['bank'] as num?)?.toDouble() ?? 0.0,
            'wallet': (ob['wallet'] as num?)?.toDouble() ?? 0.0,
            'cash': (ob['cash'] as num?)?.toDouble() ?? 0.0,
          };
        }

        List<ClientModel>? remoteClients;
        if (data['clients'] is List) {
          remoteClients = (data['clients'] as List)
              .map((e) => ClientModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        }

        List<PaymentModel>? remotePayments;
        if (data['payments'] is List) {
          remotePayments = (data['payments'] as List)
              .map((e) => PaymentModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        } else if (data['payments'] == null) {
          remotePayments = [];
        }

        List<ExpenseModel>? remoteExpenses;
        if (data['expenses'] is List) {
          remoteExpenses = (data['expenses'] as List)
              .map((e) => ExpenseModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        } else if (data['expenses'] == null) {
          remoteExpenses = [];
        }

        List<ServiceDayModel>? remoteServiceDays;
        if (data['serviceDays'] is List) {
          remoteServiceDays = (data['serviceDays'] as List)
              .map((e) => ServiceDayModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        } else if (data['serviceDays'] == null && data['deletedIds'] is List) {
          remoteServiceDays = [];
        }

        List<NurseTransactionModel>? remoteNurseTransactions;
        if (data['nurseTransactions'] is List) {
          remoteNurseTransactions = (data['nurseTransactions'] as List)
              .map((e) => NurseTransactionModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        } else if (data['nurseTransactions'] == null) {
          remoteNurseTransactions = [];
        }

        List<PartnerLoanModel>? remotePartnerLoans;
        if (data['partnerLoans'] is List) {
          remotePartnerLoans = (data['partnerLoans'] as List)
              .map((e) => PartnerLoanModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        } else if (data['partnerLoans'] == null) {
          remotePartnerLoans = [];
        }

        List<PartnerSettlementModel>? remotePartnerSettlements;
        if (data['partnerSettlements'] is List) {
          remotePartnerSettlements = (data['partnerSettlements'] as List)
              .map((e) => PartnerSettlementModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        } else if (data['partnerSettlements'] == null) {
          remotePartnerSettlements = [];
        }

        List<UserModel>? remoteUsers;
        if (data['users'] is List) {
          remoteUsers = (data['users'] as List)
              .map((e) => UserModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        }

        List<CaregiverModel>? remoteCaregivers;
        if (data['caregivers'] is List) {
          remoteCaregivers = (data['caregivers'] as List)
              .map((c) => CaregiverModel.fromMap(Map<String, dynamic>.from(c)))
              .toList();
        }

        List<ChatMessageModel>? remoteChatMessages;
        if (data['chatMessages'] is List) {
          remoteChatMessages = (data['chatMessages'] as List)
              .map((m) => ChatMessageModel.fromMap(Map<String, dynamic>.from(m)))
              .toList();
        }

        List<CaseOfferModel>? remoteCaseOffers;
        if (data['caseOffers'] is List) {
          remoteCaseOffers = (data['caseOffers'] as List)
              .map((o) => CaseOfferModel.fromMap(Map<String, dynamic>.from(o)))
              .toList();
        }

        List<AppNotificationModel>? remoteNotifications;
        if (data['notifications'] is List) {
          remoteNotifications = (data['notifications'] as List)
              .map((n) => AppNotificationModel.fromMap(Map<String, dynamic>.from(n)))
              .toList();
        }

        List<LeakageAlertModel>? remoteLeakageAlerts;
        if (data['leakageAlerts'] is List) {
          remoteLeakageAlerts = (data['leakageAlerts'] as List)
              .map((a) => LeakageAlertModel.fromJson(Map<String, dynamic>.from(a)))
              .toList();
        }

        List<ManagementInstructionModel>? remoteInstructions;
        if (data['managementInstructions'] is List) {
          remoteInstructions = (data['managementInstructions'] as List)
              .map((i) => ManagementInstructionModel.fromMap(Map<String, dynamic>.from(i)))
              .toList();
        }

        EstablishmentDebtLedger? remoteEstablishmentDebt;
        if (data['establishmentDebt'] is Map) {
          remoteEstablishmentDebt = EstablishmentDebtLedger.fromMap(
            Map<String, dynamic>.from(data['establishmentDebt'] as Map),
          );
        }

        FinancialSettingsModel? remoteFinancialSettings;
        if (data['financialSettings'] is Map) {
          remoteFinancialSettings = FinancialSettingsModel.fromMap(
            Map<String, dynamic>.from(data['financialSettings'] as Map),
          );
        }

        List<DuesRequestModel>? remoteDuesRequests;
        if (data['duesRequests'] is List) {
          remoteDuesRequests = (data['duesRequests'] as List)
              .whereType<Map>()
              .map((e) => DuesRequestModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        }

        List<DispatchInvitationModel>? remoteDispatchInvitations;
        if (data['dispatchInvitations'] is List) {
          remoteDispatchInvitations = (data['dispatchInvitations'] as List)
              .whereType<Map>()
              .map((e) => DispatchInvitationModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        }

        Map<String, dynamic>? remoteWhatsAppBridge;
        if (data['whatsappBridge'] is Map) {
          remoteWhatsAppBridge = Map<String, dynamic>.from(data['whatsappBridge'] as Map);
        }

        status = SyncStatus.success;
        isPermissionError = false;
        lastErrorMessage = null;
        lastSyncTime = DateTime.now();

        return SyncResult(
          success: true,
          hasChanges: true,
          lastUpdated: remoteTs,
          message: 'تمت المزامنة اللحظية بنجاح 24/7',
          clients: remoteClients,
          payments: remotePayments,
          expenses: remoteExpenses,
          serviceDays: remoteServiceDays,
          nurseTransactions: remoteNurseTransactions,
          partnerLoans: remotePartnerLoans,
          partnerSettlements: remotePartnerSettlements,
          users: remoteUsers,
          caregivers: remoteCaregivers,
          chatMessages: remoteChatMessages,
          caseOffers: remoteCaseOffers,
          notifications: remoteNotifications,
          managementInstructions: remoteInstructions,
          leakageAlerts: remoteLeakageAlerts,
          deletedIds: remoteDeletedIds,
          openingBalances: remoteOpeningBalances,
          establishmentDebt: remoteEstablishmentDebt,
          financialSettings: remoteFinancialSettings,
          duesRequests: remoteDuesRequests,
          dispatchInvitations: remoteDispatchInvitations,
          whatsappBridge: remoteWhatsAppBridge,
        );
      } else {
        status = SyncStatus.error;
        if (response.statusCode == 401 || response.statusCode == 403) {
          isPermissionError = true;
          lastErrorMessage = 'رفض صلاحية السحابة (${response.statusCode}) — يرجى فتح قواعد Firebase';
        } else {
          lastErrorMessage = 'فشل الاتصال بالسحابة: رمز ${response.statusCode}';
        }
        return SyncResult(
          success: false,
          message: lastErrorMessage!,
        );
      }
    } catch (e) {
      status = SyncStatus.offline;
      return SyncResult(
        success: false,
        message: 'وضع عدم الاتصال: $e',
      );
    }
  }

  // =========================================================================
  // Surgical WhatsApp Groups Bridge Sub-Node Helpers (elite_grand/whatsappBridge)
  // Fast, isolated, never overwrites financial or case data!
  // =========================================================================

  String get _firebaseRootBase {
    final ep = effectiveEndpoint;
    if (ep.contains('firebaseio.com')) {
      return ep.endsWith('.json') ? ep.substring(0, ep.length - 5) : ep;
    }
    return defaultFirebaseEndpoint.substring(0, defaultFirebaseEndpoint.length - 5);
  }

  Future<Map<String, dynamic>?> fetchWhatsAppBridgeState() async {
    try {
      final url = '$_firebaseRootBase/whatsappBridge.json';
      final res = await _authedGet(url, timeout: const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty && res.body != 'null') {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> sendWhatsAppBridgeCommand(Map<String, dynamic> command) async {
    try {
      final cmdsUrl = '$_firebaseRootBase/whatsappBridge/commands.json';
      final existingRes = await _authedGet(cmdsUrl, timeout: const Duration(seconds: 8));
      final List<Map<String, dynamic>> list = [];
      final cutoff = DateTime.now().millisecondsSinceEpoch - 15 * 60 * 1000;
      if (existingRes.statusCode >= 200 &&
          existingRes.statusCode < 300 &&
          existingRes.body.isNotEmpty &&
          existingRes.body != 'null') {
        final decoded = jsonDecode(utf8.decode(existingRes.bodyBytes));
        final iter = decoded is List ? decoded : (decoded is Map ? decoded.values.toList() : const []);
        for (final item in iter) {
          if (item is Map) {
            final m = Map<String, dynamic>.from(item);
            if (((m['createdAtMs'] as num?)?.toInt() ?? 0) >= cutoff) {
              list.add(m);
            }
          }
        }
      }
      list.add(command);
      final trimmed = list.length > 25 ? list.sublist(list.length - 25) : list;
      final putRes = await _authedPut(
        cmdsUrl,
        utf8.encode(jsonEncode(trimmed)),
        timeout: const Duration(seconds: 10),
      );
      return putRes.statusCode >= 200 && putRes.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> saveWhatsAppGroupRooms(List<Map<String, dynamic>> rooms) async {
    try {
      final roomsUrl = '$_firebaseRootBase/whatsappBridge/groupRooms.json';
      final putRes = await _authedPut(
        roomsUrl,
        utf8.encode(jsonEncode(rooms)),
        timeout: const Duration(seconds: 10),
      );
      if (putRes.statusCode >= 200 && putRes.statusCode < 300) {
        final tsUrl = '$_firebaseRootBase/whatsappBridge/groupRoomsUpdatedAt.json';
        await _authedPut(
          tsUrl,
          utf8.encode(DateTime.now().millisecondsSinceEpoch.toString()),
          timeout: const Duration(seconds: 6),
        );
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
