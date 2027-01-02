import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../providers/app_provider.dart';
import '../models/client_model.dart';
import '../models/caregiver_model.dart';
import '../models/service_day_model.dart';
import '../models/nurse_transaction_model.dart';
import '../models/case_offer_model.dart';
import '../models/dispatch_invitation_model.dart';
import '../services/location_service.dart';
import '../services/sound_service.dart';
import '../widgets/management_instructions_dialog.dart';
import '../widgets/font_size_dialog.dart';
import '../widgets/smart_user_guide_dialog.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';
import 'home_screen.dart';
import '../services/pwa_install_service.dart';
import '../utils/arabic_date_format.dart';

class NursePortalScreen extends StatefulWidget {
  final bool hasInitialGps;
  const NursePortalScreen({super.key, this.hasInitialGps = false});

  @override
  State<NursePortalScreen> createState() => _NursePortalScreenState();
}

class _NursePortalScreenState extends State<NursePortalScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _chatTextCtrl = TextEditingController();
  final ScrollController _chatScrollCtrl = ScrollController();
  bool _dismissedNotifBanner = false;
  Timer? _locationTimer;
  Timer? _shiftWatchTimer;
  final Set<String> _warned12hShiftIds = {};
  bool _hasRecordedLoginPresence = false;
  late bool _hasGpsAccess;
  bool _isBlockedByWifi = false;
  bool _isCheckingGps = false;
  String? _gpsErrorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    final provider = context.read<AppProvider>();
    if (provider.isCurrentNurseBlockedFromOffers || provider.currentNurseActiveClient != null) {
      _tabController.index = 2; // ابدأ مباشرة بشاشة «حالتي الحالية» لتسهيل الاستخدام على الممرض العامل بحالة نشطة
    }
    _isBlockedByWifi = !provider.isImpersonating && LocationService.isUsingWifi();
    _hasGpsAccess = widget.hasInitialGps || provider.isImpersonating;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hasGpsAccess) {
        _verifyAndPingGps();
      } else {
        _pingNurseLocation();
      }
      _checkAndShowManagementInstructions();
      if (mounted) {
        PwaInstallService.promptNotificationsOnFirstStandaloneOpen(context);
      }
    });
    // Periodic light ping every 10 minutes to maintain location without battery drain
    _locationTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (_hasGpsAccess) {
        _pingNurseLocation();
      }
    });
    // Live 1-minute timer for 12-hour shift warning & auto Leakage Radar trigger
    _shiftWatchTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
        _check12HourShiftOverrun();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _check12HourShiftOverrun());
  }

  void _check12HourShiftOverrun() {
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    final cg = provider.currentNurseCaregiver;
    if (cg == null) return;
    final openShifts = provider.serviceDays.where((d) =>
        d.shiftType == 'hours12' &&
        d.checkInAt != null &&
        d.checkOutAt == null &&
        provider.isNurseNameMatch(d.nurseName, cg.name)).toList();
    final now = DateTime.now();
    for (final s in openShifts) {
      final elapsedMins = now.difference(s.checkInAt!).inMinutes;
      if (elapsedMins >= 720 && !_warned12hShiftIds.contains(s.id)) {
        _warned12hShiftIds.add(s.id);
        SoundService.playNotificationSound('leakage_alarm');
        SoundService.showOsNotification(
          title: '⚠️ انتهت مدة ورديتك (12 ساعة) - إيليت جراند',
          body: 'يرجى الضغط على «إنهاء الخدمة» وتسجيل الانصراف من حالة ${s.clientName} الآن فوراً.',
          tag: 'eg-12h-end-${s.id}',
          soundType: 'leakage_alarm',
        );
        if (!provider.isImpersonating) {
          provider.reportShift12hOverrun(s);
        }
      }
    }
  }

  Future<void> _verifyAndPingGps() async {
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    if (provider.isImpersonating) {
      if (mounted) setState(() { _isCheckingGps = false; _isBlockedByWifi = false; _hasGpsAccess = true; });
      return;
    }

    if (LocationService.isUsingWifi()) {
      if (mounted) {
        setState(() {
          _isCheckingGps = false;
          _isBlockedByWifi = true;
        });
      }
      return;
    }

    setState(() {
      _isBlockedByWifi = false;
      _isCheckingGps = true;
    });

    final caregiver = provider.currentNurseCaregiver;
    if (caregiver == null) {
      if (mounted) setState(() { _isCheckingGps = false; _hasGpsAccess = false; });
      return;
    }

    final loc = await LocationService.getCurrentLocation(
      maxAccuracyMeters: GeoLocationResult.maxAllowedLoginAccuracyMeters,
    );
    final hasValidGps = loc != null && loc.isAcceptableForLogin;

    if (mounted) {
      if (hasValidGps) {
        setState(() {
          _isCheckingGps = false;
          _hasGpsAccess = true;
          _gpsErrorMessage = null;
        });
        await provider.recordCaregiverOnlinePing(
          caregiverId: caregiver.id,
          latitude: loc.latitude,
          longitude: loc.longitude,
          accuracy: loc.accuracy,
          isLoginEvent: !_hasRecordedLoginPresence,
        );
        _hasRecordedLoginPresence = true;
      } else {
        setState(() {
          _isCheckingGps = false;
          _hasGpsAccess = false;
          _gpsErrorMessage = loc?.errorMessage ?? 'يرجى تفعيل «الموقع الدقيق / Precise Location» في هاتفك';
        });
      }
    }
  }

  void _checkAndShowManagementInstructions() {
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    if (provider.activeManagementInstructions.isNotEmpty) {
      showDialog(
        context: context,
        builder: (_) => const ManagementInstructionsDialog(isCaregiverView: true),
      );
    }
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _shiftWatchTimer?.cancel();
    _tabController.dispose();
    _chatTextCtrl.dispose();
    _chatScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _pingNurseLocation() async {
    if (!mounted) return;
    try {
      final provider = context.read<AppProvider>();
      // هام جداً: لا تقم برصد الموقع إذا كان المستخدم الحالي مديراً يقوم بالمعاينة (Impersonating)
      // لمنع حفظ موقع كمبيوتر الإدارة كـ موقع للممرض!
      if (provider.isImpersonating) return;

      if (LocationService.isUsingWifi()) {
        if (mounted) {
          setState(() => _isBlockedByWifi = true);
        }
        return;
      } else if (_isBlockedByWifi && mounted) {
        setState(() => _isBlockedByWifi = false);
      }

      final caregiver = provider.currentNurseCaregiver;
      if (caregiver == null) return;
      final isFirstEntrance = !_hasRecordedLoginPresence;
      _hasRecordedLoginPresence = true;

      final loc = await LocationService.getCurrentLocation(
        maxAccuracyMeters: GeoLocationResult.maxAllowedLoginAccuracyMeters,
      );
      final hasValidLoc = loc != null && loc.isAcceptableForLogin;
      if (!hasValidLoc && mounted && loc != null && loc.isApproximateLocation) {
        setState(() {
          _hasGpsAccess = false;
          _gpsErrorMessage = loc.errorMessage;
        });
        return;
      }

      if (hasValidLoc && mounted) {
        await provider.recordCaregiverOnlinePing(
          caregiverId: caregiver.id,
          latitude: loc.latitude,
          longitude: loc.longitude,
          accuracy: loc.accuracy,
          isLoginEvent: isFirstEntrance,
        );
      } else if (mounted) {
        // عند فقدان إشارة الـ GPS مؤقتاً أثناء التواجد، نسجل نبض التواجد بالوقت مع الحفاظ على الموقع الصحيح السابق
        await provider.recordCaregiverOnlinePing(
          caregiverId: caregiver.id,
          latitude: null,
          longitude: null,
          isLoginEvent: isFirstEntrance,
        );
      }
    } catch (_) {
      // Quietly ignore any location ping failure to avoid disturbing the nurse
    }
  }

  void _showRequestDuesDialog(BuildContext context, AppProvider provider) {
    final cg = provider.currentNurseCaregiver;
    if (cg == null) return;
    final nurseName = provider.getCanonicalNurseName(cg.name);
    final elapsedShifts = provider.getNurseElapsedShifts(nurseName);
    final earned = provider.getNurseElapsedEarned(nurseName);
    final advances = provider.getNurseTotalAdvances(nurseName);
    final payouts = provider.getNurseTotalPayouts(nurseName);
    final remaining = provider.getNurseElapsedRemainingBalance(nurseName);
    final inProgress24h = provider.getNurseInProgress24hShifts(nurseName);
    final inProgress24hAmt = provider.getNurseInProgress24hAmount(nurseName);
    final existingPending = provider.duesRequests
        .where((r) => r.isPending && provider.isNurseNameMatch(r.nurseName, nurseName))
        .firstOrNull;
    String transferMethod = 'wallet'; // 'wallet' | 'instapay'
    final phoneCtrl = TextEditingController(text: cg.phone.trim());
    final noteCtrl = TextEditingController();
    bool sending = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.payments_rounded, color: Color(0xFFD97706), size: 24),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '💰 طلب صرف مستحقاتي',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (existingPending != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFF59E0B)),
                      ),
                      child: Text(
                        '⏳ لديك طلب قيد المراجعة بتاريخ ${ArabicDateFmt.dateTime.format(existingPending.requestedAt)} بمبلغ ${existingPending.requestedAmount.toStringAsFixed(0)} ج.م — تم إشعار الإدارة والحسابات.',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF6EE7B7)),
                    ),
                    child: Column(
                      children: [
                        const Text('صافي مستحقاتك المتاحة للصرف الآن:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                        const SizedBox(height: 4),
                        Text(
                          remaining > 0.5 ? '${remaining.toStringAsFixed(0)} ج.م' : '0 ج.م (لا يوجد رصيد مستحق حالياً)',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: remaining > 0.5 ? 26 : 15,
                            fontWeight: FontWeight.w900,
                            color: remaining > 0.5 ? const Color(0xFF047857) : const Color(0xFF64748B),
                          ),
                        ),
                        if (inProgress24h.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFF59E0B)),
                            ),
                            child: Text(
                              '⏳ لديك ${inProgress24h.length} وردية 24 ساعة جارية الآن (${inProgress24hAmt.toStringAsFixed(0)} ج.م) — تضاف تلقائياً لمستحقاتك فور اكتمال الـ 24 ساعة (${inProgress24h.first.endTime ?? inProgress24h.first.startTime ?? ""}).',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF92400E)),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                        const Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('عدد الورديات: ${elapsedShifts.length}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                            Text('إجمالي الأجر: ${earned.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('السلف المخصومة: ${advances.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                            Text('المنصرف السابق: ${payouts.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF6D28D9))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '1️⃣ اختر طريقة استلام المستحقات:',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setDlgState(() => transferMethod = 'wallet'),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                            decoration: BoxDecoration(
                              color: transferMethod == 'wallet' ? const Color(0xFF0F766E) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: transferMethod == 'wallet' ? const Color(0xFF0F766E) : const Color(0xFFCBD5E1),
                                width: transferMethod == 'wallet' ? 2 : 1.2,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.account_balance_wallet_rounded,
                                  color: transferMethod == 'wallet' ? Colors.white : const Color(0xFF475569),
                                  size: 22,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '📱 محفظة إلكترونية',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: transferMethod == 'wallet' ? Colors.white : const Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => setDlgState(() => transferMethod = 'instapay'),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                            decoration: BoxDecoration(
                              color: transferMethod == 'instapay' ? const Color(0xFF1D4ED8) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: transferMethod == 'instapay' ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1),
                                width: transferMethod == 'instapay' ? 2 : 1.2,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.account_balance_rounded,
                                  color: transferMethod == 'instapay' ? Colors.white : const Color(0xFF475569),
                                  size: 22,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '🏦 إنستاباي (InstaPay)',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: transferMethod == 'instapay' ? Colors.white : const Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    transferMethod == 'instapay'
                        ? '2️⃣ رقم التليفون المرتبط بإنستاباي (في سطر مستقل):'
                        : '2️⃣ رقم تليفون المحفظة (في سطر مستقل):',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 0.8),
                          decoration: InputDecoration(
                            hintText: '010XXXXXXXX',
                            prefixIcon: const Icon(Icons.phone_android_rounded, color: Color(0xFF0F766E)),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'نسخ رقم التليفون',
                        child: InkWell(
                          onTap: () {
                            final numText = phoneCtrl.text.trim();
                            if (numText.isEmpty) return;
                            Clipboard.setData(ClipboardData(text: numText));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('✅ تم نسخ الرقم: $numText', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: const Color(0xFF0F766E),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFF10B981)),
                            ),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.copy_rounded, size: 18, color: Color(0xFF047857)),
                                SizedBox(height: 2),
                                Text('نسخ', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF047857))),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: InputDecoration(
                      labelText: transferMethod == 'instapay'
                          ? 'ملاحظة أو عنوان إنستاباي (اختياري)'
                          : 'اسم صاحب المحفظة أو ملاحظة (اختياري)',
                      hintText: transferMethod == 'instapay'
                          ? 'مثال: name@instapay أو اسم صاحب الحساب'
                          : 'مثال: فودافون كاش / اتصالات كاش...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: sending ? null : () => Navigator.pop(ctx),
                child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                onPressed: sending || remaining <= 0.5
                    ? null
                    : () async {
                        final digitsOnly = phoneCtrl.text
                            .trim()
                            .replaceAll('٠', '0')
                            .replaceAll('١', '1')
                            .replaceAll('٢', '2')
                            .replaceAll('٣', '3')
                            .replaceAll('٤', '4')
                            .replaceAll('٥', '5')
                            .replaceAll('٦', '6')
                            .replaceAll('٧', '7')
                            .replaceAll('٨', '8')
                            .replaceAll('٩', '9')
                            .replaceAll(RegExp(r'[^0-9]'), '');
                        if (digitsOnly.length < 11) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('⚠️ يرجى كتابة رقم التليفون بشكل صحيح (11 رقم) قبل التأكيد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: Color(0xFFDC2626),
                            ),
                          );
                          return;
                        }
                        setDlgState(() => sending = true);
                        try {
                          await provider.submitCaregiverDuesRequest(
                            transferMethod: transferMethod,
                            transferPhone: digitsOnly,
                            walletOrNotes: noteCtrl.text.trim(),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('✅ تم إرسال طلب مستحقاتك بنجاح — وصل إشعار فوري للإدارة والحسابات!', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: Color(0xFF059669),
                                duration: Duration(seconds: 4),
                              ),
                            );
                          }
                        } catch (e) {
                          setDlgState(() => sending = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('خطأ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)), backgroundColor: Colors.red),
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                icon: sending
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.check_circle_rounded, size: 18),
                label: const Text('✅ تأكيد طلب المستحقات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showChangePasswordDialog(BuildContext context, AppProvider provider) {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscure = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.lock_reset, color: AppTheme.primary),
                SizedBox(width: 8),
                Text('تغيير كلمة المرور', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: passCtrl,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور الجديدة',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setDlgState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: obscure,
                    decoration: const InputDecoration(
                      labelText: 'تأكيد كلمة المرور الجديدة',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                onPressed: () async {
                  final newPass = passCtrl.text.trim();
                  if (newPass.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('يرجى إدخال كلمة المرور الجديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    );
                    return;
                  }
                  if (newPass != confirmCtrl.text.trim()) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('كلمتا المرور غير متطابقتين', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    );
                    return;
                  }
                  final currentUserId = provider.currentUser?.id;
                  if (currentUserId != null) {
                    await provider.changePassword(currentUserId, newPass);
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم تغيير كلمة المرور بنجاح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                child: const Text('حفظ', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRecordShiftDialog(BuildContext context, AppProvider provider, ClientModel client, CaregiverModel caregiver) {
    DateTime selectedDate = DateTime.now();
    String shiftType = client.serviceType;
    final startCtrl = TextEditingController(text: DateFormat('hh:mm a').format(DateTime.now()));
    final endCtrl = TextEditingController(text: '08:00 م');
    final hoursCtrl = TextEditingController(text: '12');
    final notesCtrl = TextEditingController();
    bool isSaving = false;

    GeoLocationResult? currentLocation;
    bool isFetchingLocation = true;
    String locationStatusText = 'جاري التحقق من الموقع الجغرافي عبر الأقمار الصناعية (GPS)...';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          // Trigger location fetch once
          if (isFetchingLocation && currentLocation == null && locationStatusText.startsWith('جاري')) {
            LocationService.getCurrentLocation().then((loc) {
              setDlgState(() {
                isFetchingLocation = false;
                if (loc != null && loc.isPreciseEnough) {
                  currentLocation = loc;
                  locationStatusText = loc.accuracyDescriptionArabic;
                } else {
                  currentLocation = null;
                  locationStatusText = loc?.errorMessage ?? '🛑 يلزم تفعيل «الموقع الدقيق / Precise GPS» (الموقع التقريبي مرفوض)';
                }
              });
            }).catchError((_) {
              setDlgState(() {
                currentLocation = null;
                isFetchingLocation = false;
                locationStatusText = 'تعذر الوصول للموقع الجغرافي (تأكد من تفعيل إذن الموقع)';
              });
            });
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.timer_outlined, color: Colors.teal),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'تسجيل حضور واستلام وردية (GPS 📍)',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          'للحالة: ${client.name}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // GPS Verification Box
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isFetchingLocation
                            ? Colors.amber.shade50
                            : (currentLocation != null ? Colors.green.shade50 : Colors.orange.shade50),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isFetchingLocation
                              ? Colors.amber.shade300
                              : (currentLocation != null ? Colors.green.shade400 : Colors.orange.shade300),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (isFetchingLocation)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.amber),
                            )
                          else
                            Icon(
                              currentLocation != null ? Icons.my_location_rounded : Icons.location_off_outlined,
                              color: currentLocation != null ? Colors.green.shade700 : Colors.orange.shade700,
                              size: 20,
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  currentLocation != null ? 'إثبات حضور جغرافي موثق (GPS)' : 'الموقع الجغرافي للوردية',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: currentLocation != null ? Colors.green.shade900 : Colors.grey.shade900,
                                  ),
                                ),
                                Text(
                                  locationStatusText,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    color: currentLocation != null ? Colors.green.shade800 : Colors.grey.shade700,
                                   fontWeight: FontWeight.bold,),
                                ),
                              ],
                            ),
                          ),
                          if (!isFetchingLocation && currentLocation == null)
                            IconButton(
                              icon: const Icon(Icons.refresh, size: 18),
                              tooltip: 'إعادة محاولة GPS',
                              onPressed: () {
                                setDlgState(() {
                                  isFetchingLocation = true;
                                  locationStatusText = 'جاري إعادة فحص موقعك الجغرافي...';
                                });
                                LocationService.getCurrentLocation().then((loc) {
                                  setDlgState(() {
                                    isFetchingLocation = false;
                                    if (loc != null && loc.isPreciseEnough) {
                                      currentLocation = loc;
                                      locationStatusText = loc.accuracyDescriptionArabic;
                                    } else {
                                      currentLocation = null;
                                      locationStatusText = loc?.errorMessage ?? '🛑 يلزم تفعيل «الموقع الدقيق / Precise GPS» (الموقع التقريبي مرفوض)';
                                    }
                                  });
                                });
                              },
                            ),
                        ],
                      ),
                    ),

                    // التوقيت والتاريخ مقفولان تلقائياً باللحظة الحالية (تعديل التوقيت صلاحية الإدارة فقط!)
                    Builder(builder: (_) {
                      final nowLive = DateTime.now();
                      final stdHrs = AppProvider.standardShiftHoursForType(client.serviceType);
                      final expectedEnd = nowLive.add(Duration(hours: stdHrs.toInt()));
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.lock_clock_rounded, color: AppTheme.primary, size: 19),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'التاريخ: ${ArabicDateFmt.date.format(nowLive)}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: AppTheme.primary),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 10,
                              runSpacing: 4,
                              children: [
                                Text(
                                  '🕒 وقت الاستلام: ${ArabicDateFmt.time.format(nowLive)}',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                ),
                                Text(
                                  '🏁 نهاية متوقعة: ${ArabicDateFmt.time.format(expectedEnd)} (${stdHrs.toStringAsFixed(0)} س)',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              '🔒 التاريخ وتوقيت الحضور مسجّلان تلقائياً بالوقت الفعلي — أي تعديل للتوقيت يكون من خلال الإدارة فقط.',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 12),

                    // Notes / Patient Health Report
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'التقرير التمريضي وملاحظات الحالة (اختياري)',
                        hintText: 'العلامات الحيوية، الأدوية، الإجراءات المنفذة...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Privacy Note
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, size: 16, color: Colors.blue),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'يوميتك المستحقة: ${(client.nurseDailyPrice > 0 ? client.nurseDailyPrice : caregiver.dailyPrice).toStringAsFixed(0)} ج.م تضاف فوراً لرصيدك.',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blue.shade900, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
                ElevatedButton.icon(
                  onPressed: (isSaving || (!provider.isImpersonating && (currentLocation == null || !currentLocation!.isPreciseEnough)))
                      ? null
                      : () async {
                          setDlgState(() => isSaving = true);
                          try {
                            final liveNow = DateTime.now();
                            final stdHrs = AppProvider.standardShiftHoursForType(client.serviceType);
                            final liveStart = ArabicDateFmt.time.format(liveNow);
                            final liveEnd = ArabicDateFmt.time.format(liveNow.add(Duration(hours: stdHrs.toInt())));
                            await provider.nurseRecordShiftAttendance(
                              clientId: client.id,
                              date: DateTime(liveNow.year, liveNow.month, liveNow.day),
                              shiftType: client.serviceType.isNotEmpty ? client.serviceType : 'hours24',
                              startTime: liveStart,
                              endTime: liveEnd,
                              hoursCount: stdHrs,
                              notes: notesCtrl.text.trim(),
                              checkInLatitude: currentLocation?.latitude,
                              checkInLongitude: currentLocation?.longitude,
                              checkInAccuracy: currentLocation?.accuracy,
                              checkInAt: liveNow,
                            );
                            if (context.mounted) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم تسجيل حضور الوردية وتوثيق موقعك الجغرافي بنجاح 📍', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            }
                          } catch (e) {
                            setDlgState(() => isSaving = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('خطأ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        },
                  icon: isSaving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check, size: 18),
                  label: const Text('تأكيد حضور الوردية (GPS 📍)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showCheckOutDialog(BuildContext context, AppProvider provider, ServiceDayModel shift) {
    final handoverCtrl = TextEditingController();
    bool isSaving = false;

    GeoLocationResult? currentLocation;
    bool isFetchingLocation = true;
    bool confirmedCheckOut = false;
    String locationStatusText = 'جاري التحقق من موقع الانصراف عبر الأقمار الصناعية (GPS)...';
    final int? elapsedMinsSinceCheckIn = shift.checkInAt != null
        ? DateTime.now().difference(shift.checkInAt!).inMinutes
        : null;
    final bool isVeryEarlyCheckOut = elapsedMinsSinceCheckIn != null && elapsedMinsSinceCheckIn < 60;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          if (isFetchingLocation && currentLocation == null && locationStatusText.startsWith('جاري')) {
            LocationService.getCurrentLocation().then((loc) {
              setDlgState(() {
                isFetchingLocation = false;
                if (loc != null && loc.isPreciseEnough) {
                  currentLocation = loc;
                  locationStatusText = loc.accuracyDescriptionArabic;
                } else {
                  currentLocation = null;
                  locationStatusText = loc?.errorMessage ?? '🛑 يلزم تفعيل «الموقع الدقيق / Precise GPS» (الموقع التقريبي مرفوض)';
                }
              });
            }).catchError((_) {
              setDlgState(() {
                isFetchingLocation = false;
                locationStatusText = 'تعذر الوصول للموقع الجغرافي';
              });
            });
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.flag_rounded, color: Colors.blue),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'إثبات انصراف وتسليم الوردية (GPS 🏁)',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          'للحالة: ${shift.clientName}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Summary of current shift
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تاريخ الوردية: ${ArabicDateFmt.date.format(shift.date)}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'وقت الحضور المسجل: ${shift.startTime?.isNotEmpty == true ? shift.startTime! : "مسجل"}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.teal, fontWeight: FontWeight.bold),
                          ),
                          if (shift.hasGpsCheckIn)
                            const Text(
                              '✓ تم إثبات الحضور مسبقاً بمقر الحالة عبر الـ GPS',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.green, fontWeight: FontWeight.bold),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // GPS Status Banner
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isFetchingLocation
                            ? Colors.amber.shade50
                            : (currentLocation != null ? Colors.green.shade50 : Colors.orange.shade50),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isFetchingLocation
                              ? Colors.amber.shade300
                              : (currentLocation != null ? Colors.green.shade400 : Colors.orange.shade300),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (isFetchingLocation)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.amber),
                            )
                          else
                            Icon(
                              currentLocation != null ? Icons.my_location_rounded : Icons.location_off_outlined,
                              color: currentLocation != null ? Colors.green.shade700 : Colors.orange.shade700,
                              size: 20,
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  currentLocation != null ? 'إثبات انصراف موثق جغرافياً (GPS)' : 'الموقع الجغرافي للانصراف',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: currentLocation != null ? Colors.green.shade900 : Colors.grey.shade900,
                                  ),
                                ),
                                Text(
                                  locationStatusText,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    color: currentLocation != null ? Colors.green.shade800 : Colors.grey.shade700,
                                   fontWeight: FontWeight.bold,),
                                ),
                              ],
                            ),
                          ),
                          if (!isFetchingLocation && currentLocation == null)
                            IconButton(
                              icon: const Icon(Icons.refresh, size: 18),
                              tooltip: 'إعادة محاولة GPS',
                              onPressed: () {
                                setDlgState(() {
                                  isFetchingLocation = true;
                                  locationStatusText = 'جاري إعادة فحص موقعك الجغرافي...';
                                });
                                LocationService.getCurrentLocation().then((loc) {
                                  setDlgState(() {
                                    isFetchingLocation = false;
                                    if (loc != null && loc.isPreciseEnough) {
                                      currentLocation = loc;
                                      locationStatusText = loc.accuracyDescriptionArabic;
                                    } else {
                                      currentLocation = null;
                                      locationStatusText = loc?.errorMessage ?? '🛑 يلزم تفعيل «الموقع الدقيق / Precise GPS» (الموقع التقريبي مرفوض)';
                                    }
                                  });
                                });
                              },
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (isVeryEarlyCheckOut) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFDC2626), width: 1.6),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 24),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '⚠️ تنبيه هام جداً: أنت سجّلت حضورك منذ $elapsedMinsSinceCheckIn دقيقة فقط!\nلو كنت تقصد إثبات الحضور فهو متسجّل بالفعل ✅ — اضغط «إلغاء» فوراً عشان متسجّلش انصراف بالغلط!',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF991B1B), height: 1.45),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Handover notes
                    TextField(
                      controller: handoverCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'تقرير تسليم الوردية وملاحظات الانصراف (اختياري)',
                        hintText: 'حالة المريض عند التسليم، الزميل المستلم، الملاحظات العاجلة...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Mandatory explicit confirmation checkbox to prevent accidental check-out!
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: confirmedCheckOut ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: confirmedCheckOut ? const Color(0xFF059669) : const Color(0xFFF59E0B),
                          width: 1.5,
                        ),
                      ),
                      child: CheckboxListTile(
                        value: confirmedCheckOut,
                        activeColor: const Color(0xFF059669),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: isSaving ? null : (v) => setDlgState(() => confirmedCheckOut = v ?? false),
                        title: const Text(
                          '✅ أؤكد بوضوح أنني أنهيت ورديتي بالفعل وسأغادر الحالة الآن (وليس ضغطاً بالخطأ)',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '🛡️ تنبيه نظامي: بعد ساعتين من تأكيد الانصراف يبدأ رادار المتابعة التلقائي للتحقق من مغادرة مقر الحالة.',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text('إلغاء والرجوع', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
                ElevatedButton.icon(
                  onPressed: (isSaving || !confirmedCheckOut || (!provider.isImpersonating && (currentLocation == null || !currentLocation!.isPreciseEnough)))
                      ? null
                      : () async {
                          setDlgState(() => isSaving = true);
                          try {
                            final handoverText = handoverCtrl.text.trim();
                            final finalNotes = handoverText.isNotEmpty
                                ? (shift.notes.isNotEmpty ? '${shift.notes} | تقرير التسليم: $handoverText' : 'تقرير التسليم: $handoverText')
                                : null;

                            await provider.recordNurseCheckOut(
                              serviceDayId: shift.id,
                              endTime: DateFormat('hh:mm a').format(DateTime.now()),
                              checkOutLatitude: currentLocation?.latitude,
                              checkOutLongitude: currentLocation?.longitude,
                              checkOutAt: DateTime.now(),
                              notes: finalNotes,
                            );
                            if (context.mounted) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم توثيق الانصراف وتسليم الوردية بنجاح 🏁', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            }
                          } catch (e) {
                            setDlgState(() => isSaving = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('خطأ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        },
                  icon: isSaving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('تأكيد الانصراف وتسليم الوردية (GPS 🏁)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700, foregroundColor: Colors.white),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    // طرد فوري لشاشة الدخول عند تسجيل الخروج القسري (تغيير كلمة المرور أو حظر الحساب من الإدارة)
    if (provider.currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (_) => false,
          );
        }
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final caregiver = provider.currentNurseCaregiver;
    final activeClient = provider.currentNurseActiveClient;
    final allClients = provider.currentNurseAllAssignedClients;
    final shifts = provider.currentNurseShifts;
    final transactions = provider.currentNurseTransactions;

    final double dailyRate = caregiver?.dailyPrice ?? 0.0;
    final int shiftsCount = shifts.length;
    final double totalEarned = provider.currentNurseTotalEarned;
    final double totalAdvances = provider.currentNurseTotalAdvances;
    final double totalPayouts = provider.currentNurseTotalPayouts;
    final double totalReceived = totalAdvances + totalPayouts;
    final double remainingBalance = provider.currentNurseRemainingBalance;

    // حجب الوصول بالكامل إذا كان مقدم الخدمة متصلاً بشبكة واي فاي (Wi-Fi) بدلاً من داتا الموبايل
    if (!provider.isImpersonating && _isBlockedByWifi) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0xFFF87171), width: 2),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: Colors.red.shade50, shape: BoxShape.circle),
                            child: const Icon(Icons.wifi_off_rounded, color: Color(0xFFDC2626), size: 46),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          '🛑 ممنوع العمل من الواي فاي (Wi-Fi)',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF991B1B)),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                          ),
                          child: const Text(
                            'الدخول وإثبات الحضور لمقدمي الخدمة مسموح من خلال داتا الموبايل (بيانات الشبكة 4G) فقط — يرجى غلق الواي فاي الآن لضمان دقة موقعك الحقيقي.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF991B1B)),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          '1) أغلق الواي فاي (Wi-Fi) من شريط الهاتف.\n'
                          '2) افتح بيانات الموبايل (4G / Mobile Data).\n'
                          '3) اضغط الزر الأخضر بالأسفل للمتابعة فوراً.',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B), height: 1.7),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: () {
                            if (LocationService.isUsingWifi()) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('🛑 الواي فاي ما زال مفتوحاً! أغلقه وافتح داتا الموبايل ثم أعد المحاولة.', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                  backgroundColor: Color(0xFFDC2626),
                                ),
                              );
                              return;
                            }
                            setState(() => _isBlockedByWifi = false);
                            _verifyAndPingGps();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.signal_cellular_alt_rounded, size: 20),
                          label: const Text('أغلقت الواي فاي وفتحت الداتا — متابعة الآن', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900)),
                        ),
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: () async {
                            await provider.logout();
                            if (context.mounted) {
                              Navigator.of(context).pushAndRemoveUntil(
                                MaterialPageRoute(builder: (_) => const LoginScreen()),
                                (_) => false,
                              );
                            }
                          },
                          icon: const Icon(Icons.logout_rounded, size: 17, color: Color(0xFF64748B)),
                          label: const Text('تسجيل الخروج', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // حجب الوصول بالكامل إذا كان المستخدم ممرضاً ولم يتم تفعيل الـ GPS
    if (!provider.isImpersonating && !_hasGpsAccess) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: _buildGpsRequiredBlockingView(context, provider, caregiver),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 640;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF1F5F9),
        appBar: AppBar(
          backgroundColor: AppTheme.primary,
          elevation: 2,
          titleSpacing: isMobile ? 10 : 16,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.medical_services_rounded, color: AppTheme.accentBright, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isMobile
                          ? (caregiver?.name ?? provider.currentUser?.displayName ?? 'مقدم الخدمة')
                          : 'بوابة التمريض | ${caregiver?.name ?? provider.currentUser?.displayName ?? "مقدم الخدمة"}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: isMobile ? 14 : 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.white),
                    ),
                    Text(
                      caregiver?.code.isNotEmpty == true ? 'الكود: ${caregiver!.code}' : 'طاقم التمريض المنزلي',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFFE2E8F0), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            // Font Size Quick Control for Caregivers
            IconButton(
              icon: const Icon(Icons.format_size_rounded, color: Colors.white, size: 21),
              tooltip: 'التحكم في حجم الخط 🅰️',
              onPressed: () {
                showDialog(context: context, builder: (_) => const FontSizeDialog());
              },
            ),
            // Admin Impersonation Controls (Quick Return & Live Map)
            if (provider.isImpersonating) ...[
              if (caregiver != null && caregiver.hasLocation && !isMobile)
                IconButton(
                  icon: const Icon(Icons.location_on, color: Colors.greenAccent),
                  tooltip: 'تحديد موقع مقدم الخدمة على الخريطة',
                  onPressed: () => LocationService.openMapUrl(caregiver.locationMapsUrl!),
                ),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                child: ElevatedButton.icon(
                  onPressed: () async {
                    await provider.exitCaregiverImpersonation();
                    if (context.mounted) {
                      if (Navigator.canPop(context)) {
                        Navigator.pop(context);
                      } else {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (_) => const HomeScreen()),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.admin_panel_settings, size: 15),
                  label: Text(
                    isMobile ? 'الإدارة' : 'العودة للإدارة (${provider.impersonatorAdminUser?.displayName ?? "وهدان"})',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber.shade800,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 10, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],

            // Rating badge
            if (caregiver != null) ...[
              Container(
                margin: const EdgeInsets.symmetric(vertical: 13),
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 6 : 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star, color: Colors.amber, size: 13),
                    const SizedBox(width: 3),
                    Text(
                      caregiver.rating.toStringAsFixed(1),
                      style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'Cairo'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
            ],

            // Video Tutorial Button (on desktop; mobile accesses via ⋮ menu to keep AppBar clean!)
            if (!isMobile) ...[
              IconButton(
                icon: const Icon(Icons.assignment_outlined, color: Colors.white),
                tooltip: 'لوحة تعليمات وتوجيهات الإدارة 📋',
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => ManagementInstructionsDialog(isCaregiverView: !provider.isAdmin),
                  );
                },
              ),
              InkWell(
                onTap: () => LocationService.openMapUrl('https://mmhwahdan-ui.github.io/elite-grand/tutorial.html'),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.amber, width: 1.3),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_circle_fill_rounded, size: 16, color: Colors.amber),
                      SizedBox(width: 4),
                      Text('فيديو الشرح 🎥', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.amber)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (!PwaInstallService.isStandalone())
                InkWell(
                  onTap: () => PwaInstallService.handleInstallClick(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.accentBright.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.accentBright, width: 1.3),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.install_mobile_rounded, size: 16, color: AppTheme.accentBright),
                        SizedBox(width: 5),
                        Text('تثبيت التطبيق 📲', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.white)),
                      ],
                    ),
                  ),
                ),
              const SizedBox(width: 6),
            ],

            // User Menu: Instructions, Install, Video, Password & Logout
            // Quick visible "📖 الدليل" button in Caregiver AppBar (compact on mobile)
            InkWell(
              onTap: () => showDialog(
                context: context,
                builder: (_) => const SmartUserGuideDialog(initialRole: 'nurse'),
              ),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 6 : 9, vertical: 6),
                margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF5EEAD4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.menu_book_rounded, size: 14, color: Color(0xFF5EEAD4)),
                    if (!isMobile || MediaQuery.of(context).size.width >= 390) ...[
                      const SizedBox(width: 3),
                      Text(
                        'الدليل',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: isMobile ? 10 : 11, fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Quick "طلب مستحقات" button always visible in Caregiver AppBar (compact on mobile)
            InkWell(
              onTap: () => _showRequestDuesDialog(context, provider),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 7 : 10, vertical: 6),
                margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.payments_rounded, size: 14, color: Color(0xFF060B14)),
                    const SizedBox(width: 3),
                    Text(
                      isMobile ? 'مستحقاتي' : 'طلب مستحقات',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: isMobile ? 10 : 11, fontWeight: FontWeight.w900, color: const Color(0xFF060B14)),
                    ),
                  ],
                ),
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.white),
              onSelected: (val) async {
                if (val == 'smart_guide') {
                  showDialog(
                    context: context,
                    builder: (_) => const SmartUserGuideDialog(initialRole: 'nurse'),
                  );
                } else if (val == 'instructions') {
                  showDialog(
                    context: context,
                    builder: (_) => ManagementInstructionsDialog(isCaregiverView: !provider.isAdmin),
                  );
                } else if (val == 'install') {
                  PwaInstallService.handleInstallClick(context);
                } else if (val == 'tutorial') {
                  LocationService.openMapUrl('https://mmhwahdan-ui.github.io/elite-grand/tutorial.html');
                } else if (val == 'password') {
                  _showChangePasswordDialog(context, provider);
                } else if (val == 'logout') {
                  await provider.logout();
                  if (context.mounted) {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  }
                }
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(
                  value: 'smart_guide',
                  child: Row(
                    children: [
                      Icon(Icons.menu_book_rounded, color: Color(0xFF0F766E), size: 18),
                      SizedBox(width: 8),
                      Text('📖 دليل الاستخدام الذكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                if (isMobile) ...[
                  const PopupMenuItem(
                    value: 'instructions',
                    child: Row(
                      children: [
                        Icon(Icons.assignment_outlined, color: Colors.indigo, size: 18),
                        SizedBox(width: 8),
                        Text('لوحة تعليمات الإدارة 📋', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  if (!PwaInstallService.isStandalone())
                    const PopupMenuItem(
                      value: 'install',
                      child: Row(
                        children: [
                          Icon(Icons.install_mobile_rounded, color: Color(0xFF0F766E), size: 18),
                          SizedBox(width: 8),
                          Text('تثبيت التطبيق على الموبايل 📲', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'tutorial',
                    child: Row(
                      children: [
                        Icon(Icons.play_circle_fill_rounded, color: Color(0xFFD97706), size: 18),
                        SizedBox(width: 8),
                        Text('فيديو شرح التطبيق 🎥', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                ],
                const PopupMenuItem(
                  value: 'password',
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline, color: Colors.blue, size: 18),
                      SizedBox(width: 8),
                      Text('تغيير كلمة المرور', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout, color: Colors.red, size: 18),
                      SizedBox(width: 8),
                      Text('تسجيل الخروج', style: TextStyle(fontFamily: 'Cairo', color: Colors.red, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
          ],
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 12),
            indicatorColor: AppTheme.accentBright,
            indicatorWeight: 3,
            labelColor: AppTheme.accentBright,
            unselectedLabelColor: Color(0xFFE2E8F0),
            labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
            unselectedLabelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
            tabs: [
              Tab(
                icon: Badge(
                  isLabelVisible: !provider.isCurrentNurseBlockedFromOffers && provider.openCaseOffersCount > 0,
                  label: Text('${provider.openCaseOffersCount}'),
                  child: const Icon(Icons.campaign_outlined, size: 19),
                ),
                text: 'الفرص المتاحة',
              ),
              const Tab(icon: Icon(Icons.chat_outlined, size: 19), text: 'محادثة الإدارة'),
              const Tab(icon: Icon(Icons.personal_injury_outlined, size: 19), text: 'حالتي الحالية'),
              const Tab(icon: Icon(Icons.account_balance_wallet_outlined, size: 19), text: 'حسابي ومستحقاتي'),
              const Tab(icon: Icon(Icons.badge_outlined, size: 19), text: 'بياناتي'),
            ],
          ),
        ),
        body: Column(
          children: [
            // Admin Impersonation Banner
            if (provider.isImpersonating) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  border: Border(bottom: BorderSide(color: Colors.amber.shade400, width: 1.5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.remove_red_eye_rounded, color: Color(0xFFB45309), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'أنت الآن تتصفح شاشة وبوابة مقدم الخدمة (${caregiver?.name ?? "الممرض"}) كإدارة (معاينة كاملة بدون باسوورد)',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                      ),
                    ),
                    if (caregiver?.hasLocation == true) ...[
                      InkWell(
                        onTap: () => LocationService.openMapUrl(caregiver!.locationMapsUrl!),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.green.shade700,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.location_on, size: 12, color: Colors.white),
                              SizedBox(width: 4),
                              Text('موقع GPS الميداني 📍', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    ElevatedButton.icon(
                      onPressed: () async {
                        await provider.exitCaregiverImpersonation();
                        if (context.mounted) {
                          if (Navigator.canPop(context)) {
                            Navigator.pop(context);
                          } else {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (_) => const HomeScreen()),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.exit_to_app, size: 14),
                      label: Text(
                        'العودة للإدارة (${provider.impersonatorAdminUser?.displayName ?? "وهدان"})',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF92400E),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // GPS Guidance Banner for Nurse if GPS is not detected yet
            if (!provider.isImpersonating && (caregiver != null && !caregiver.hasLocation))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFFFFFBEB),
                  border: Border(bottom: BorderSide(color: Color(0xFFFDE68A), width: 1)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_off_rounded, color: Color(0xFFD97706), size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '💡 لم يتم تفعيل الـ GPS بعد. يُرجى السماح للمتصفح بالوصول لموقعك لتوثيق حضورك للإدارة بدقة.',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _pingNurseLocation(),
                      icon: const Icon(Icons.my_location_rounded, size: 14, color: Color(0xFFD97706)),
                      label: const Text('تفعيل وتحديث الموقع 📍', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
                    ),
                  ],
                ),
              ),

            // Pending Offline Sync Alert
            if (provider.hasPendingOfflineSync)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Colors.amber.shade100,
                child: Row(
                  children: const [
                    Icon(Icons.cloud_upload_outlined, color: Color(0xFFB45309), size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'وضع محلي: تم تسجيل حضورك وبياناتك بنجاح على هاتفك، وسيتم رفعها للسحابة تلقائياً فور توفر الإنترنت.',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                      ),
                    ),
                  ],
                ),
              ),

            // 1-Tap OS Sound & Lock-Screen Notification Permission Banner
            if (!_dismissedNotifBanner && SoundService.getNotificationPermission() == 'default')
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF3C7),
                  border: Border(bottom: BorderSide(color: Color(0xFFF59E0B), width: 1)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active_rounded, color: Color(0xFFB45309), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'فعّل إشعارات الهاتف بالصوت لتصلك فرص الحالات الجديدة ورسائل الإدارة حتى والبرنامج في الخلفية 🔔',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF78350F)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      onPressed: () async {
                        final perm = await SoundService.requestNotificationPermission();
                        if (mounted) {
                          setState(() {
                            if (perm == 'granted' || perm == 'denied') {
                              _dismissedNotifBanner = true;
                            }
                          });
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        minimumSize: const Size(0, 28),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('تفعيل الآن', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _dismissedNotifBanner = true),
                      icon: const Icon(Icons.close, size: 16, color: Color(0xFF92400E)),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                    ),
                  ],
                ),
              ),

            // In-app Install banner for mobile nurses who haven't installed it as an app yet
            if (isMobile && !PwaInstallService.isStandalone())
              InkWell(
                onTap: () => PwaInstallService.handleInstallClick(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0A2540),
                    border: Border(bottom: BorderSide(color: Color(0xFF1E3A5F))),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.download_for_offline_rounded, color: AppTheme.accentBright, size: 17),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تثبيت تطبيق إيليت جراند على شاشة موبايلك 📲',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Icon(Icons.arrow_forward_ios_rounded, color: AppTheme.accentBright, size: 12),
                    ],
                  ),
                ),
              ),

            // Active Dispatch Movement Invitations (Google Maps location + NO client phone + Strict <=500m arrival check-in!)
            if (provider.currentNurseActiveDispatches.isNotEmpty)
              _buildActiveDispatchesBanner(context, provider),

            // Easy 1-Tap Quick Shift Card (Check-In / Live 12h Timer & Warning / 1-Tap Check-Out + Leakage Radar)
            if (activeClient != null && caregiver != null)
              _buildEasyQuickShiftBar(context, provider, activeClient, caregiver),

            // Top Nurse Financial Summary Cards (Strictly nurse's own finances!)
            _buildTopNurseKpis(
              dailyRate: dailyRate,
              shiftsCount: shiftsCount,
              totalEarned: totalEarned,
              totalReceived: totalReceived,
              remainingBalance: remainingBalance,
            ),

            // Management Instructions Bar / Banner (لوحة تعليمات وتوجيهات الإدارة)
            if (provider.activeManagementInstructions.isNotEmpty)
              _buildManagementInstructionsBanner(context, provider),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 0: Available Cases & Opportunities Board
                  _buildAvailableCasesTab(context, provider, caregiver),

                  // Tab 1: Live Direct Chat with Management (Shimaa & Wahdan)
                  _buildNurseChatTab(context, provider, caregiver),

                  // Tab 2: Current Assigned Case & Medical Data
                  _buildCurrentCaseTab(context, provider, activeClient, caregiver, allClients),

                  // Tab 3: Nurse's Financial Ledger
                  _buildFinancialLedgerTab(shifts, transactions, totalEarned, totalReceived, remainingBalance),

                  // Tab 4: Nurse Profile & Past Cases
                  _buildNurseProfileTab(caregiver, allClients),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Top KPI Bar for Nurse
  Widget _buildTopNurseKpis({
    required double dailyRate,
    required int shiftsCount,
    required double totalEarned,
    required double totalReceived,
    required double remainingBalance,
  }) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 600;
          if (isNarrow) {
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _kpiItem('اليومية المعتمدة', '${dailyRate.toStringAsFixed(0)} ج', Colors.blue, Icons.payments_outlined)),
                    const SizedBox(width: 8),
                    Expanded(child: _kpiItem('الورديات المنفذة', '$shiftsCount وردية', Colors.purple, Icons.event_available)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _kpiItem('إجمالي المستحق', '${totalEarned.toStringAsFixed(0)} ج', Colors.teal, Icons.savings_outlined)),
                    const SizedBox(width: 8),
                    Expanded(child: _kpiItem('المتبقي الصافي لك', '${remainingBalance.toStringAsFixed(0)} ج', Colors.green, Icons.account_balance_wallet, isHighlighted: true)),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: _kpiItem('اليومية المعتمدة', '${dailyRate.toStringAsFixed(0)} ج', Colors.blue, Icons.payments_outlined)),
              const SizedBox(width: 8),
              Expanded(child: _kpiItem('الورديات المنفذة', '$shiftsCount وردية', Colors.purple, Icons.event_available)),
              const SizedBox(width: 8),
              Expanded(child: _kpiItem('إجمالي المكتسب', '${totalEarned.toStringAsFixed(0)} ج', Colors.teal, Icons.savings_outlined)),
              const SizedBox(width: 8),
              Expanded(child: _kpiItem('المنصرف والسلف', '${totalReceived.toStringAsFixed(0)} ج', Colors.amber.shade800, Icons.money_off)),
              const SizedBox(width: 8),
              Expanded(child: _kpiItem('المتبقي الصافي لك', '${remainingBalance.toStringAsFixed(0)} ج', Colors.green, Icons.account_balance_wallet, isHighlighted: true)),
            ],
          );
        },
      ),
    );
  }

  Widget _kpiItem(String title, String val, Color color, IconData icon, {bool isHighlighted = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isHighlighted ? color.withOpacity(0.12) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isHighlighted ? color : Colors.grey.shade200, width: isHighlighted ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    val,
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: isHighlighted ? color : const Color(0xFF0F172A)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// كارت دعوات التحرّك النشطة لمقدم الخدمة: يظهر لوكيشن الحالة (بدون رقم العميل) + أنا في الطريق + إثبات الحضور عند الوصول فقط (≤ 500 متر)
  Widget _buildActiveDispatchesBanner(BuildContext context, AppProvider provider) {
    final dispatches = provider.currentNurseActiveDispatches;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      color: const Color(0xFF0A2540),
      child: Column(
        children: dispatches.map((disp) {
          final mapsUrl = disp.effectiveMapsUrl;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F766E), Color(0xFF065F46)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF5EEAD4), width: 1.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.directions_car_filled_rounded, color: Color(0xFFFDE047), size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '🚗 دعوة تحرّك لاستلام حالة: ${disp.clientName}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          Text(
                            '${disp.statusArabic} • ${ArabicDateFmt.date.format(disp.scheduledDate)}${disp.scheduledTimeLabel.isNotEmpty ? " الساعة ${disp.scheduledTimeLabel}" : ""}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFCCFBF1)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (disp.clientAddress.trim().isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
                        child: Text('📍 العنوان: ${disp.clientAddress}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
                      child: Text('⏰ ${disp.shiftTypeArabic}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                    if (disp.nurseDailyPrice > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFF59E0B), borderRadius: BorderRadius.circular(8)),
                        child: Text('💵 يوميتك: ${disp.nurseDailyPrice.toStringAsFixed(0)} ج.م', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF060B14))),
                      ),
                  ],
                ),
                if (disp.notes.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '📝 توجيهات الإدارة: ${disp.notes}',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFFEF08A)),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (mapsUrl.isNotEmpty)
                      ElevatedButton.icon(
                        onPressed: () => LocationService.openMapUrl(mapsUrl),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.map_rounded, size: 18),
                        label: const Text('📍 فتح لوكيشن الحالة (خرائط جوجل)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
                      ),
                    if (disp.isPending)
                      ElevatedButton.icon(
                        onPressed: () async {
                          await provider.acceptDispatchInvitation(disp.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('🚗 تم إبلاغ الإدارة إنك في الطريق للحالة الآن — بالتوفيق!', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: Color(0xFF0F766E),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF59E0B),
                          foregroundColor: const Color(0xFF060B14),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.directions_run_rounded, size: 18),
                        label: const Text('🚗 قبول الدعوة — أنا في الطريق', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
                      ),
                    ElevatedButton.icon(
                      onPressed: () => _showDispatchArrivalCheckInDialog(context, provider, disp),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF047857),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.my_location_rounded, size: 18),
                      label: const Text('📍 وصلت الآن — إثبات الحضور (GPS)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  void _showDispatchArrivalCheckInDialog(
    BuildContext context,
    AppProvider provider,
    DispatchInvitationModel disp,
  ) {
    bool checking = true;
    bool saving = false;
    GeoLocationResult? loc;
    double? distanceMeters;
    String statusMsg = 'جاري التحقق من موقعك الدقيق (GPS) ومقارنته بلوكيشن الحالة...';

    void runCheck(void Function(void Function()) setDlg) {
      setDlg(() {
        checking = true;
        loc = null;
        distanceMeters = null;
        statusMsg = 'جاري التحقق من موقعك الدقيق (GPS) ومقارنته بلوكيشن الحالة...';
      });
      LocationService.getCurrentLocation().then((res) {
        setDlg(() {
          checking = false;
          if (res != null && res.isPreciseEnough) {
            loc = res;
            if (disp.hasClientCoordinates) {
              distanceMeters = DispatchInvitationModel.distanceMeters(
                disp.clientLatitude!,
                disp.clientLongitude!,
                res.latitude,
                res.longitude,
              );
              if (distanceMeters! <= DispatchInvitationModel.maxCheckInDistanceMeters) {
                statusMsg = '✅ ممتاز! أنت متواجد داخل نطاق الحالة على بُعد ${distanceMeters!.toStringAsFixed(0)} متر فقط (دقة ±${res.accuracy!.toStringAsFixed(0)} م).';
              } else {
                final distLabel = distanceMeters! >= 1000
                    ? '${(distanceMeters! / 1000).toStringAsFixed(1)} كم'
                    : '${distanceMeters!.toStringAsFixed(0)} متر';
                statusMsg = '🛑 لا يمكنك إثبات الحضور الآن! موقعك الحالي يبعد عن لوكيشن الحالة بمسافة $distLabel — تأكد من غلق الواي فاي (Wi-Fi) وتشغيل داتا الموبايل (4G) والوصول عند العميل أولاً (أقل من 500 متر)، أو التواصل مع الإدارة لإثبات الحضور يدوياً.';
              }
            } else {
              statusMsg = res.accuracyDescriptionArabic;
            }
          } else {
            loc = null;
            statusMsg = res?.errorMessage ?? '🛑 يلزم تفعيل «الموقع الدقيق / Precise GPS» لإثبات الوصول!';
          }
        });
      });
    }

    bool started = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setDlg) {
          if (!started) {
            started = true;
            runCheck(setDlg);
          }
          final bool isTooFar = distanceMeters != null &&
              distanceMeters! > DispatchInvitationModel.maxCheckInDistanceMeters;
          final bool canSubmit = !checking &&
              !saving &&
              ((loc != null && loc!.isPreciseEnough && !isTooFar) || provider.isImpersonating);

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Icon(
                    isTooFar ? Icons.location_off_rounded : Icons.my_location_rounded,
                    color: isTooFar ? const Color(0xFFDC2626) : const Color(0xFF047857),
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'إثبات الوصول والحضور — ${disp.clientName}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 15.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: checking
                          ? const Color(0xFFFFFBEB)
                          : (canSubmit ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2)),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: checking
                            ? const Color(0xFFF59E0B)
                            : (canSubmit ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (checking)
                          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                        else
                          Icon(
                            canSubmit ? Icons.verified_rounded : Icons.block_rounded,
                            color: canSubmit ? const Color(0xFF047857) : const Color(0xFFDC2626),
                            size: 24,
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            statusMsg,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              height: 1.5,
                              color: checking
                                  ? const Color(0xFF92400E)
                                  : (canSubmit ? const Color(0xFF065F46) : const Color(0xFF991B1B)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!checking && !canSubmit) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => runCheck(setDlg),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('إعادة فحص موقعي الآن (بعد الوصول)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
                ElevatedButton.icon(
                  onPressed: !canSubmit
                      ? null
                      : () async {
                          setDlg(() => saving = true);
                          try {
                            final dist = await provider.completeDispatchCheckIn(
                              dispatchId: disp.id,
                              latitude: loc?.latitude ?? disp.clientLatitude ?? 30.0444,
                              longitude: loc?.longitude ?? disp.clientLongitude ?? 31.2357,
                              accuracy: loc?.accuracy ?? 15.0,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    dist != null
                                        ? '✅ تم إثبات حضورك بنجاح داخل نطاق الحالة (${dist.toStringAsFixed(0)} متر) ووصل إشعار فوري للإدارة!'
                                        : '✅ تم إثبات حضورك بنجاح ووصل إشعار فوري للإدارة!',
                                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                  ),
                                  backgroundColor: const Color(0xFF059669),
                                ),
                              );
                            }
                          } catch (e) {
                            setDlg(() {
                              saving = false;
                              statusMsg = e.toString();
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                  icon: saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.check_circle_rounded, size: 18),
                  label: const Text('✅ تأكيد إثبات الحضور الآن', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// شريط الاستخدام السهل لمقدم الخدمة: تسجيل الحضور بضغطة، مؤقت الـ 12 ساعة والتحذير، وإنهاء الخدمة مع رادار التسريب
  Widget _buildEasyQuickShiftBar(
    BuildContext context,
    AppProvider provider,
    ClientModel activeClient,
    CaregiverModel caregiver,
  ) {
    final openShifts = provider.serviceDays.where((d) =>
        d.clientId == activeClient.id &&
        d.shiftType != 'day_off' &&
        d.checkInAt != null &&
        d.checkOutAt == null &&
        provider.isNurseNameMatch(d.nurseName, caregiver.name)).toList()
      ..sort((a, b) => b.checkInAt!.compareTo(a.checkInAt!));
    final openShift = openShifts.isNotEmpty ? openShifts.first : null;
    final elapsed = openShift?.checkInAt != null ? DateTime.now().difference(openShift!.checkInAt!) : null;
    final is12hEnded = openShift != null &&
        openShift.shiftType == 'hours12' &&
        elapsed != null &&
        elapsed.inMinutes >= 720;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: is12hEnded
            ? const Color(0xFFFEF2F2)
            : (openShift != null ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF)),
        border: Border(
          bottom: BorderSide(
            color: is12hEnded
                ? const Color(0xFFEF4444)
                : (openShift != null ? const Color(0xFF10B981) : const Color(0xFF93C5FD)),
            width: is12hEnded ? 2.0 : 1.0,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (is12hEnded) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'تحذير هام: انتهت مدة ورديتك (12 ساعة)! يرجى الضغط على «إنهاء الخدمة» وتسجيل الانصراف الآن فوراً.',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final stackOnMobile = constraints.maxWidth < 520;
              final actionBtn = openShift == null
                  ? ElevatedButton.icon(
                      onPressed: () => _showRecordShiftDialog(context, provider, activeClient, caregiver),
                      icon: const Icon(Icons.login_rounded, size: 18),
                      label: const Text('تسجيل الحضور الآن', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    )
                  : OutlinedButton.icon(
                      onPressed: () => _showCheckOutDialog(context, provider, openShift),
                      icon: Icon(Icons.logout_rounded, size: 17, color: is12hEnded ? Colors.white : const Color(0xFFB45309)),
                      label: Text(
                        'إثبات انصراف (بتأكيد)',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: is12hEnded ? Colors.white : const Color(0xFFB45309),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: is12hEnded ? const Color(0xFFDC2626) : Colors.white,
                        side: BorderSide(color: is12hEnded ? const Color(0xFFDC2626) : const Color(0xFFD97706), width: 1.6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    );

              final statusRow = Row(
                children: [
                  Icon(
                    openShift != null ? Icons.timer_rounded : Icons.touch_app_rounded,
                    color: is12hEnded
                        ? const Color(0xFFB91C1C)
                        : (openShift != null ? const Color(0xFF047857) : const Color(0xFF1D4ED8)),
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          openShift != null
                              ? '✅ تم إثبات حضورك بنجاح عند: ${activeClient.name}'
                              : 'حالتك الحالية: ${activeClient.name}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: openShift != null ? const Color(0xFF065F46) : const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          openShift != null && elapsed != null
                              ? 'الوردية شغالة حالياً • منذ ${elapsed.inHours} ساعة و ${elapsed.inMinutes % 60} دقيقة${openShift.shiftType == 'hours12' ? ' (وردية 12 ساعة)' : ''}'
                              : 'اضغط على الزر الأخضر لتسجيل حضورك بسهولة وبضغطة واحدة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: is12hEnded ? const Color(0xFFB91C1C) : Colors.blueGrey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!stackOnMobile) ...[
                    const SizedBox(width: 8),
                    actionBtn,
                  ],
                ],
              );

              if (stackOnMobile) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    statusRow,
                    const SizedBox(height: 8),
                    actionBtn,
                  ],
                );
              }
              return statusRow;
            },
          ),
        ],
      ),
    );
  }

  /// Tab 0: Available Cases & Opportunities Board (الحالات والفرص المتاحة للتمريض)
  Widget _buildAvailableCasesTab(BuildContext context, AppProvider provider, CaregiverModel? caregiver) {
    if (provider.isCurrentNurseBlockedFromOffers) {
      final reason = caregiver != null
          ? provider.getCaregiverOffersBlockReason(caregiver)
          : 'أنت تعمل حالياً على حالة نشطة';
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFFB923C), width: 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_clock_rounded, size: 52, color: Color(0xFFC2410C)),
                const SizedBox(height: 12),
                const Text(
                  'الفرص الجديدة غير متاحة حالياً',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF9A3412)),
                ),
                const SizedBox(height: 8),
                Text(
                  '$reason.\nتُفتح لك الفرص الجديدة تلقائياً فور إنهاء الخدمة مع الحالة الحالية وإبلاغ الإدارة.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF7C2D12), height: 1.5),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final openOffers = provider.openCaseOffers;
    final nurseUserId = provider.currentUser?.id ?? '';
    final caregiverId = caregiver?.id ?? '';
    final caregiverPhone = caregiver?.phone ?? provider.currentUser?.phone ?? '';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Informative Header Banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.teal.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.teal.shade200),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(color: Colors.teal, shape: BoxShape.circle),
                child: const Icon(Icons.campaign, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ساحة الحالات والفرص المتاحة للتمريض 📢',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal),
                    ),
                    Text(
                      'الحالات المعروضة محدثة لحظياً مع يوميتك المحددة. إذا ناسبتك الحالة اضغط (أنا موافق) لبدء المحادثة مع أ/ شيماء.',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.grey.shade800, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (openOffers.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  Icon(Icons.check_circle_outline, size: 56, color: Colors.grey.shade400),
                  const SizedBox(height: 12),
                  const Text('لا توجد حالات جديدة معروضة حالياً', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                  const SizedBox(height: 4),
                  const Text('سيصلك إشعار فوري عند قيام الإدارة بنشر أي فرصة أو وردية جديدة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          )
        else
          ...openOffers.map((offer) {
            final hasApplied = offer.applicants.any((a) =>
                a.caregiverId == caregiverId ||
                (caregiverPhone.isNotEmpty && a.phone.contains(caregiverPhone)) ||
                a.nurseUserId == nurseUserId);

            return Card(
              margin: const EdgeInsets.only(bottom: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top: Code & Title & Date
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Text(
                            offer.code,
                            style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            offer.title,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, fontFamily: 'Cairo'),
                          ),
                        ),
                        Text(
                          ArabicDateFmt.date.format(offer.createdAt),
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Area & Shift & Rate
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(Icons.place, size: 16, color: Colors.redAccent),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${offer.city} - ${offer.area}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(4)),
                            child: Text(
                              offer.shiftTypeArabic,
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blue.shade800, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.teal.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.payments_outlined, size: 14, color: Colors.teal),
                                const SizedBox(width: 4),
                                Text(
                                  '${offer.nurseDailyPrice.toStringAsFixed(0)} ج / يوم',
                                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Colors.teal.shade900),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Medical details
                    Text(
                      '📋 الحالة المرضية: ${offer.patientDescription}',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.grey.shade800, height: 1.4, fontWeight: FontWeight.bold),
                    ),
                    if (offer.requirements.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '⚡ متطلبات خاصة: ${offer.requirements}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold),
                      ),
                    ],
                    const SizedBox(height: 12),

                    // Application Action
                    if (hasApplied) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.green.shade300),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle, color: Colors.green, size: 18),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'تم إرسال موافقتك لـ أ/ شيماء - قيد التنسيق والاتفاق',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green),
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: () => _tabController.animateTo(1),
                              icon: const Icon(Icons.chat, size: 14),
                              label: const Text('شات أ/ شيماء', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.teal,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      ElevatedButton.icon(
                        onPressed: () => _showApplyDialog(context, provider, offer, caregiver),
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text('أنا موافق على التنفيذ / شات مع أ/ شيماء 💬', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _showApplyDialog(BuildContext context, AppProvider provider, CaseOfferModel offer, CaregiverModel? caregiver) {
    final notesCtrl = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تأكيد الموافقة على حالة: ${offer.title}',
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(8)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('• المنطقة: ${offer.city} - ${offer.area}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                        Text('• نوع الوردية: ${offer.shiftTypeArabic}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                        Text('• اليومية المحددة: ${offer.nurseDailyPrice.toStringAsFixed(0)} ج.م', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظتك لـ أ/ شيماء (اختياري)',
                      hintText: 'مثال: جاهز فوراً للتنفيذ، متفرغ تماماً...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setDlgState(() => isSubmitting = true);
                        try {
                          await provider.applyForCaseOffer(
                            caseOfferId: offer.id,
                            notes: notesCtrl.text.trim(),
                          );
                          if (context.mounted) {
                            Navigator.pop(ctx);
                            _tabController.animateTo(1);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'تم إرسال موافقتك ورسالتك بنجاح إلى أ/ شيماء على الخاص 💬',
                                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );
                          }
                        } catch (e) {
                          setDlgState(() => isSubmitting = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('$e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      },
                icon: isSubmitting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send, size: 16),
                label: const Text('إرسال الموافقة لـ أ/ شيماء 💬', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tab 1: Live Chat with Management (محادثة الإدارة: أ/ شيماء وأ/ وهدان)
  Widget _buildNurseChatTab(BuildContext context, AppProvider provider, CaregiverModel? caregiver) {
    final nurseUserId = provider.currentUser?.id ?? '';
    final messages = provider.getNurseDirectMessages(nurseUserId);

    return Column(
      children: [
        // Top Header Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          color: Colors.white,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.teal.shade50, shape: BoxShape.circle),
                child: const Icon(Icons.support_agent, color: Colors.teal, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'محادثة مباشرة مع مديرة المتابعة والتشغيل (أ/ شيماء) 💬',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Row(
                      children: [
                        const Icon(Icons.shield, size: 12, color: Colors.amber),
                        const SizedBox(width: 4),
                        Text(
                          'تحت إشراف ومتابعة المدير العام (أ/ وهدان) 🛡️',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.amber.shade900, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),

        // Message List
        Expanded(
          child: messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.chat_bubble_outline, size: 56, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      const Text(
                        'لا توجد رسائل سابقة مع الإدارة',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'اكتب رسالتك لـ أ/ شيماء أو قدم على أي حالة وسيبدأ الشات تلقائياً',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _chatScrollCtrl,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length,
                  itemBuilder: (context, idx) {
                    final msg = messages[idx];
                    final isMe = msg.senderId == nurseUserId ||
                        msg.senderUsername == provider.currentUser?.username;
                    final isWahdan = msg.isSupervisorAction ||
                        msg.senderRole.contains('مدير عام') ||
                        msg.senderDisplayName.contains('وهدان');

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.8,
                        ),
                        decoration: BoxDecoration(
                          color: isMe
                              ? Colors.teal
                              : (isWahdan ? const Color(0xFFFEF3C7) : Colors.white),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(14),
                            topRight: const Radius.circular(14),
                            bottomLeft: Radius.circular(isMe ? 14 : 3),
                            bottomRight: Radius.circular(isMe ? 3 : 14),
                          ),
                          border: Border.all(
                            color: isWahdan ? Colors.amber.shade700 : (isMe ? Colors.teal : Colors.grey.shade300),
                            width: isWahdan ? 1.5 : 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 4, offset: const Offset(0, 1)),
                          ],
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMe) ...[
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isWahdan) const Icon(Icons.shield, size: 12, color: Colors.amber),
                                  const SizedBox(width: 4),
                                  Text(
                                    isWahdan ? '👑 أ/ وهدان (المدير العام)' : msg.senderDisplayName,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: isWahdan ? Colors.brown.shade900 : Colors.teal.shade900,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                            ],
                            SelectableText(
                              msg.text,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                color: isMe ? Colors.white : (isWahdan ? Colors.brown.shade900 : const Color(0xFF0F172A)),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Align(
                              alignment: Alignment.bottomLeft,
                              child: Text(
                                DateFormat('hh:mm a').format(msg.timestamp),
                                style: TextStyle(
                                  fontSize: 9,
                                  color: isMe ? Colors.white70 : Colors.grey.shade500,
                                  fontFamily: 'Cairo',
                                 fontWeight: FontWeight.bold,),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),

        // Bottom Input Row
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _chatTextCtrl,
                  decoration: const InputDecoration(
                    hintText: 'اكتب رسالتك لـ أ/ شيماء والإدارة...',
                    hintStyle: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () async {
                  final text = _chatTextCtrl.text.trim();
                  if (text.isEmpty) return;
                  _chatTextCtrl.clear();
                  await provider.sendChatMessage(
                    text: text,
                    recipientId: 'usr_shimaa',
                    recipientName: 'أ/ شيماء',
                    threadId: 'thread_$nurseUserId',
                  );
                  Future.delayed(const Duration(milliseconds: 100), () {
                    if (_chatScrollCtrl.hasClients) {
                      _chatScrollCtrl.animateTo(
                        _chatScrollCtrl.position.maxScrollExtent + 60,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    }
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(12),
                ),
                child: const Icon(Icons.send, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Tab 2: Current Assigned Case
  Widget _buildCurrentCaseTab(
    BuildContext context,
    AppProvider provider,
    ClientModel? client,
    CaregiverModel? caregiver,
    List<ClientModel> allClients,
  ) {
    if (client == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  Icon(Icons.event_available_rounded, size: 56, color: Colors.teal.shade300),
                  const SizedBox(height: 12),
                  const Text(
                    'أنت الآن في وضع الاستعداد (متاح لاستلام حالات جديدة)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'لا توجد حالة نشطة مسندة إليك في الوقت الحالي. عندما تقوم الإدارة بإسناد حالة جديدة لك، ستظهر جميع بيانات المريض ومكان العمل هنا فوراً.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final todayShift = provider.currentNurseShifts.cast<ServiceDayModel?>().firstWhere(
      (s) =>
          s != null &&
          s.clientId == client.id &&
          s.date.year == DateTime.now().year &&
          s.date.month == DateTime.now().month &&
          s.date.day == DateTime.now().day,
      orElse: () => null,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner with Action
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 4)),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompactCase = constraints.maxWidth < 520;
                final actionWidget = todayShift == null
                    ? ElevatedButton.icon(
                        onPressed: caregiver != null
                            ? () => _showRecordShiftDialog(context, provider, client, caregiver)
                            : null,
                        icon: const Icon(Icons.how_to_reg, size: 18),
                        label: const Text('تسجيل حضور (GPS 📍)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.tealAccent.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      )
                    : !todayShift.hasGpsCheckOut
                        ? Column(
                            crossAxisAlignment: isCompactCase ? CrossAxisAlignment.stretch : CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () => _showCheckOutDialog(context, provider, todayShift),
                                icon: const Icon(Icons.flag_rounded, size: 18),
                                label: const Text('إثبات انصراف (GPS 🏁)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blueAccent.shade400,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Center(
                                child: InkWell(
                                  onTap: caregiver != null ? () => _showRecordShiftDialog(context, provider, client, caregiver) : null,
                                  child: const Text(
                                    '+ تسجيل وردية إضافية',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.tealAccent, decoration: TextDecoration.underline, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: isCompactCase ? CrossAxisAlignment.center : CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.green.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.greenAccent),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.check_circle, color: Colors.greenAccent, size: 14),
                                    SizedBox(width: 4),
                                    Text(
                                      'تم إثبات الوردية بالـ GPS ✓',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: caregiver != null ? () => _showRecordShiftDialog(context, provider, client, caregiver) : null,
                                child: const Text(
                                  '+ تسجيل وردية أخرى',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.tealAccent, decoration: TextDecoration.underline, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          );

                final infoRow = Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(isCompactCase ? 9 : 12),
                      decoration: BoxDecoration(
                        color: Colors.teal.withOpacity(0.2),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.tealAccent, width: 1.5),
                      ),
                      child: Icon(Icons.personal_injury_rounded, color: Colors.tealAccent, size: isCompactCase ? 22 : 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'الحالة المكلف بها: ${client.name}',
                                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: isCompactCase ? 14.5 : 16, color: Colors.white),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.teal,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text('جاري تقديم الخدمة', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'نوع الخدمة: ${_formatServiceType(client.serviceType)} • تاريخ البدء: ${client.startDate != null ? ArabicDateFmt.date.format(client.startDate!) : "محدد"}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFCBD5E1), fontWeight: FontWeight.bold),
                          ),
                          if (todayShift != null) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withOpacity(0.3),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: Colors.tealAccent),
                                  ),
                                  child: Text(
                                    'حضور اليوم: ${todayShift.startTime?.isNotEmpty == true ? todayShift.startTime! : "مسجل"} ${todayShift.hasGpsCheckIn ? "📍 GPS" : ""}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.tealAccent, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                if (todayShift.hasGpsCheckOut)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: Colors.lightBlueAccent),
                                    ),
                                    child: const Text(
                                      'انصراف: موثق GPS 🏁',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.lightBlueAccent, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!isCompactCase) ...[
                      const SizedBox(width: 10),
                      actionWidget,
                    ],
                  ],
                );

                if (isCompactCase) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      infoRow,
                      const SizedBox(height: 10),
                      actionWidget,
                    ],
                  );
                }
                return infoRow;
              },
            ),
          ),
          const SizedBox(height: 16),

          // Client Details Cards (NO CLIENT FINANCIAL DATA)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.contact_phone_outlined, color: AppTheme.primary, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'بيانات التواصل ومكان تقديم الخدمة للمريض',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
                const Divider(height: 20),

                // Client Name
                _infoRow(
                  icon: Icons.person_outline,
                  label: 'اسم الحالة / المريض',
                  val: client.name,
                ),
                const SizedBox(height: 12),

                // Phone
                _infoRow(
                  icon: Icons.phone_outlined,
                  label: 'هاتف التواصل مع الأسرة',
                  val: client.phone.isNotEmpty ? client.phone : 'غير مسجل',
                  actionWidget: client.phone.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.copy, size: 18, color: Colors.grey),
                          tooltip: 'نسخ رقم الهاتف',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: client.phone));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم نسخ رقم الهاتف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            );
                          },
                        )
                      : null,
                ),
                const SizedBox(height: 12),

                // Address
                _infoRow(
                  icon: Icons.location_on_outlined,
                  label: 'عنوان المريض بالتفصيل',
                  val: client.address.isNotEmpty ? client.address : 'غير مسجل',
                  actionWidget: client.address.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.copy, size: 18, color: Colors.grey),
                          tooltip: 'نسخ العنوان',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: client.address));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم نسخ العنوان', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            );
                          },
                        )
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Medical & Care Details Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.healing_outlined, color: Colors.teal, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'التشخيص الطبي والتعليمات التمريضية للحالة',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
                const Divider(height: 20),

                // Health Condition
                _infoRow(
                  icon: Icons.monitor_heart_outlined,
                  label: 'الحالة الصحية والتشخيص',
                  val: client.healthCondition.isNotEmpty ? client.healthCondition : 'لا توجد ملاحظات طبية خاصة مسجلة',
                ),
                const SizedBox(height: 12),

                // Service Shift
                _infoRow(
                  icon: Icons.schedule,
                  label: 'نظام ومواعيد الوردية',
                  val: _formatServiceType(client.serviceType),
                ),
                const SizedBox(height: 12),

                // Notes / Admin instructions
                if (client.notes.isNotEmpty) ...[
                  _infoRow(
                    icon: Icons.notes_outlined,
                    label: 'تعليمات الإدارة لمقدم الخدمة',
                    val: client.notes,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Strict Privacy Notice Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(Icons.shield_outlined, color: Color(0xFF1D4ED8), size: 24),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'سياسة الخصوصية وسرية التعاملات المالية',
                        style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF1E3A8A)),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'طبقاً للسياسة المالية للشركة، أسعار التعاقد والمطالبات المالية مع العميل خاصة بإدارة الشركة فقط ولا تظهر لمقدم الخدمة. يظهر في حسابك فقط يوميتك ومستحقاتك المعتمدة وسلفك.',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF1E40AF), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tab 2: Nurse's Financial Ledger
  Widget _buildFinancialLedgerTab(
    List<ServiceDayModel> shifts,
    List<NurseTransactionModel> transactions,
    double totalEarned,
    double totalReceived,
    double remainingBalance,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Financial Summary Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF047857), Color(0xFF065F46)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                const Text(
                  'صافي الرصيد المستحق لك طرف الشركة',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.white, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '${remainingBalance.toStringAsFixed(0)} ج.م',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        const Text('إجمالي المكتسب', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                        Text('${totalEarned.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
                      ],
                    ),
                    Container(height: 30, width: 1, color: Colors.white24),
                    Column(
                      children: [
                        const Text('المنصرف والسلف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                        Text('${totalReceived.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.amberAccent)),
                      ],
                    ),
                    Container(height: 30, width: 1, color: Colors.white24),
                    Column(
                      children: [
                        const Text('عدد الورديات', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                        Text('${shifts.length} وردية', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _showRequestDuesDialog(context, context.read<AppProvider>()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: const Color(0xFF060B14),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.request_quote_rounded, size: 19),
                    label: const Text(
                      '💰 طلب صرف مستحقاتي الآن',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Shifts Table Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.calendar_month, color: AppTheme.primary, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'سجل الورديات المنفذة والمستحقة',
                        style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                    ),
                    Text(
                      '${shifts.length} وردية',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const Divider(height: 20),
                if (shifts.isEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('لا توجد ورديات مسجلة حتى الآن', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                    ),
                  ),
                ] else ...[
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: shifts.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final s = shifts[idx];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 18,
                          backgroundColor: Colors.teal.shade50,
                          child: Text('${idx + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.teal)),
                        ),
                        title: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(
                              ArabicDateFmt.date.format(s.date),
                              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(s.shiftTypeArabic, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                            ),
                            if (s.hasGpsCheckIn)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.green.shade200),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.location_on, size: 10, color: Colors.green),
                                    SizedBox(width: 2),
                                    Text('حضور GPS', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, color: Colors.green, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            if (s.hasGpsCheckOut)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.blue.shade200),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.flag_rounded, size: 10, color: Colors.blue),
                                    SizedBox(width: 2),
                                    Text('انصراف GPS', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, color: Colors.blue, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('الحالة: ${s.clientName}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                            if (s.timeRangeDisplay.isNotEmpty)
                              Text(s.timeRangeDisplay, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.indigo, fontWeight: FontWeight.bold)),
                            if (s.notes.isNotEmpty)
                              Text('ملاحظات: ${s.notes}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                          ],
                        ),
                        trailing: Text(
                          '+${s.nursePrice.toStringAsFixed(0)} ج',
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 14, color: Colors.teal),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Advances & Payouts Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.payments_outlined, color: Colors.amber, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'سجل السلف والدفعات المستلمة',
                        style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                    ),
                    Text(
                      '${transactions.length} عمليات',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const Divider(height: 20),
                if (transactions.isEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('لا توجد سلف أو دفعات مسجلة لك حتى الآن', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                    ),
                  ),
                ] else ...[
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: transactions.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final t = transactions[idx];
                      final isAdvance = t.type == 'advance';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 18,
                          backgroundColor: isAdvance ? Colors.amber.shade50 : Colors.blue.shade50,
                          child: Icon(
                            isAdvance ? Icons.handshake_outlined : Icons.check_circle_outline,
                            size: 18,
                            color: isAdvance ? Colors.amber.shade800 : Colors.blue,
                          ),
                        ),
                        title: Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              t.typeArabic,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isAdvance ? Colors.amber.shade900 : Colors.blue.shade900,
                              ),
                            ),
                            Text(
                              ArabicDateFmt.date.format(t.date),
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          'طريقة الصرف: ${t.channelArabic}${t.notes.isNotEmpty ? " • " + t.notes : ""}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                        ),
                        trailing: Text(
                          '-${t.amount.toStringAsFixed(0)} ج',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isAdvance ? Colors.amber.shade800 : Colors.blue,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tab 3: Nurse's Profile & Experience
  Widget _buildNurseProfileTab(CaregiverModel? caregiver, List<ClientModel> allClients) {
    if (caregiver == null) {
      return const Center(
        child: Text('بيانات الملف غير متوفرة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Profile Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: AppTheme.primary.withOpacity(0.12),
                  child: const Icon(Icons.person, color: AppTheme.primary, size: 40),
                ),
                const SizedBox(height: 10),
                Text(
                  caregiver.name,
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 18),
                ),
                Text(
                  caregiver.qualification.isNotEmpty ? caregiver.qualification : 'طاقم تمريض ورعاية صحية',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.indigo.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('كود: ${caregiver.code}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.indigo, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      children: List.generate(5, (starIdx) {
                        return Icon(
                          starIdx < caregiver.rating.floor() ? Icons.star : Icons.star_border,
                          color: Colors.amber.shade700,
                          size: 16,
                        );
                      }),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // Details List
                _infoRow(icon: Icons.phone, label: 'رقم التليفون', val: caregiver.phone),
                const SizedBox(height: 12),
                _infoRow(icon: Icons.badge, label: 'الرقم القومي', val: caregiver.nationalId.isNotEmpty ? caregiver.nationalId : 'غير مسجل'),
                const SizedBox(height: 12),
                _infoRow(icon: Icons.location_on, label: 'العنوان ومكان السكن', val: '${caregiver.residenceArea} - ${caregiver.address}'),
                const SizedBox(height: 12),
                _infoRow(icon: Icons.schedule, label: 'نظام العمل المفضل', val: caregiver.shiftPreferenceArabic),
                const SizedBox(height: 12),
                _infoRow(
                  icon: Icons.fitness_center,
                  label: 'الوزن والطول',
                  val: '${caregiver.weight != null ? caregiver.weight!.toStringAsFixed(0) + " كجم" : "غير مسجل"} • ${caregiver.height != null ? caregiver.height!.toStringAsFixed(0) + " سم" : ""}',
                ),
                if (caregiver.hasLocation) ...[
                  const SizedBox(height: 12),
                  _infoRow(
                    icon: Icons.my_location_rounded,
                    label: 'إثبات الموقع الجغرافي (GPS)',
                    val: 'متصل ومحدث ${caregiver.lastLocationUpdate != null ? "(" + ArabicDateFmt.dateTime.format(caregiver.lastLocationUpdate!) + ")" : ""}',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Past Cases History (NO CLIENT FINANCIAL DATA!)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.history_edu_outlined, color: Colors.indigo, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'سجل الحالات التي عملت معها بالشركة',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ],
                ),
                const Divider(height: 20),
                if (caregiver.pastClients.isEmpty && allClients.isEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text('لا يوجد سجل حالات سابقة مسجلة', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                    ),
                  ),
                ] else ...[
                  ...caregiver.pastClients.map((clientName) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.check_circle_outline, color: Colors.teal, size: 18),
                        title: Text(clientName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                      )),
                  ...allClients.map((c) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_pin, color: Colors.blue, size: 18),
                        title: Text('الحالة: ${c.name}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          'تاريخ البدء: ${c.startDate != null ? ArabicDateFmt.date.format(c.startDate!) : "محدد"} • الحالة: ${_formatClientStatus(c.status)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        ),
                      )),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String label,
    required String val,
    Widget? actionWidget,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
              Text(
                val,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
            ],
          ),
        ),
        if (actionWidget != null) actionWidget,
      ],
    );
  }

  String _formatServiceType(String type) {
    switch (type) {
      case 'hours24':
        return 'إقامة 24 ساعة';
      case 'hours12':
        return 'وردية 12 ساعة';
      case 'hours10':
        return 'وردية 10 ساعات';
      case 'hours8':
        return 'وردية 8 ساعات';
      case 'custom':
        return 'ساعات مخصصة';
      default:
        return 'وردية 12 ساعة';
    }
  }

  String _formatClientStatus(String status) {
    switch (status) {
      case 'active':
        return 'نشطة حالياً';
      case 'ready_to_start':
        return 'جاهزة للبدء';
      case 'completed':
        return 'مكتملة';
      case 'stopped_by_accountant':
        return 'متوقفة';
      default:
        return status;
    }
  }

  Widget _buildManagementInstructionsBanner(BuildContext context, AppProvider provider) {
    final instructions = provider.activeManagementInstructions;
    final urgentCount = instructions.where((i) => i.priority == 'urgent').length;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: urgentCount > 0
              ? [const Color(0xFFFEF2F2), const Color(0xFFFFFBEB)]
              : [const Color(0xFFEEF2FF), const Color(0xFFF0FDF4)],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: urgentCount > 0 ? const Color(0xFFFCA5A5) : const Color(0xFFC7D2FE),
          width: 1.2,
        ),
      ),
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final isCompact = constraints.maxWidth < 520;
          final headerWidget = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: (urgentCount > 0 ? Colors.red : Colors.indigo).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  urgentCount > 0 ? Icons.gavel_rounded : Icons.assignment_outlined,
                  color: urgentCount > 0 ? Colors.red.shade800 : Colors.indigo.shade800,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'تعليمات وتوجيهات الإدارة 📋',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        if (urgentCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.red.shade300),
                            ),
                            child: Text(
                              '$urgentCount بنود ملزمة',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red.shade900),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'أحدث بند: "${instructions.first.title}"',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          );

          final actionBtn = ElevatedButton.icon(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => const ManagementInstructionsDialog(isCaregiverView: true),
              );
            },
            icon: const Icon(Icons.menu_book, size: 14),
            label: Text(
              'عرض اللائحة (${instructions.length})',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E1B4B),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                headerWidget,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerLeft, child: actionBtn),
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: headerWidget),
              const SizedBox(width: 8),
              actionBtn,
            ],
          );
        },
      ),
    );
  }

  /// شاشة الحجب الإلزامية حتى يتم تفعيل الـ GPS
  Widget _buildGpsRequiredBlockingView(BuildContext context, AppProvider provider, CaregiverModel? caregiver) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.redAccent.withValues(alpha: 0.15),
            blurRadius: 24,
            spreadRadius: 4,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Icon
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.redAccent, width: 2),
              ),
              child: _isCheckingGps
                  ? const Center(child: CircularProgressIndicator(color: Colors.redAccent, strokeWidth: 3))
                  : const Icon(Icons.location_off_rounded, color: Colors.redAccent, size: 42),
            ),
          ),
          const SizedBox(height: 20),

          // Title
          Text(
            _isCheckingGps
                ? 'جاري التقاط إشارة الـ GPS... 🛰️'
                : 'يلزم تفعيل الموقع الجغرافي (GPS) 🛑',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),

          // Explanation
          if (!_isCheckingGps && _gpsErrorMessage != null && _gpsErrorMessage!.trim().isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF450A0A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFEF4444), width: 1.5),
              ),
              child: Text(
                _gpsErrorMessage!,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  height: 1.55,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFECACA),
                ),
                textAlign: TextAlign.right,
              ),
            ),
          ],
          Text(
            _isCheckingGps
                ? 'يرجى الانتظار ثوانٍ معدودة للاتصال بالأقمار الصناعية وتوثيق موقعك الدقيق (GPS).'
                : 'تنبيه إداري إلزامي: لا يُسمح بفتح البرنامج أو إثبات الحضور إلا بتفعيل «الموقع الدقيق (Precise GPS)» بالظبط — الموقع التقريبي مرفوض نهائياً.',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: Color(0xFFCBD5E1),
              height: 1.6,
             fontWeight: FontWeight.bold,),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          // Steps Container
          if (!_isCheckingGps) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Color(0xFF38BDF8)),
                      SizedBox(width: 6),
                      Text('خطوات تفعيل الموقع في هاتفك:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF38BDF8))),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text('1️⃣ اسحب شاشة هاتفك من الأعلى وتأكد من تشغيل أيقونة "الموقع / Location / GPS".', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFE2E8F0), fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('2️⃣ اضغط على زر "تفعيل الـ GPS والسماح بالوصول للموقع" بالأسفل.', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFE2E8F0), fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('3️⃣ عندما يسألك المتصفح: "هل تسمح بالوصول لموقعك؟" اختر (سماح / Allow).', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFE2E8F0), fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Retry / Grant Button
            ElevatedButton.icon(
              onPressed: () => _verifyAndPingGps(),
              icon: const Icon(Icons.my_location_rounded, size: 18),
              label: const Text(
                'تفعيل الـ GPS والسماح بالوصول للموقع 📍',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),

            // Video Tutorial Button in Blocking View
            OutlinedButton.icon(
              onPressed: () => LocationService.openMapUrl('https://mmhwahdan-ui.github.io/elite-grand/tutorial.html'),
              icon: const Icon(Icons.play_circle_fill_rounded, size: 18, color: Colors.amber),
              label: const Text(
                'مشاهدة فيديو شرح البرنامج وتثبيته 🎥',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.amber),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),

            // Logout Button
            OutlinedButton.icon(
              onPressed: () async {
                await provider.logout();
                if (context.mounted) {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  );
                }
              },
              icon: const Icon(Icons.logout, size: 16, color: Colors.grey),
              label: const Text('تسجيل الخروج', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFF475569)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
