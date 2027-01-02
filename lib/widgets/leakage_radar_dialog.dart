import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:web/web.dart' as web;
import '../models/leakage_alert_model.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../services/whatsapp_service.dart';
import 'leakage_radar_test_dialog.dart';
import '../utils/arabic_date_format.dart';

class LeakageRadarDialog extends StatefulWidget {
  const LeakageRadarDialog({super.key});

  @override
  State<LeakageRadarDialog> createState() => _LeakageRadarDialogState();
}

class _LeakageRadarDialogState extends State<LeakageRadarDialog> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final activeAlerts = provider.activeLeakageAlerts;

    final now = DateTime.now();
    final terminatedClients = provider.clients.where((c) {
      return c.status == 'stopped_by_accountant' ||
          c.status == 'completed' ||
          (c.endDate != null && c.endDate!.isBefore(now));
    }).toList();
    final activeMonitoredClients = terminatedClients.where((c) => !c.isLeakageMonitoringDisabled).toList();
    final disabledMonitoredClients = terminatedClients.where((c) => c.isLeakageMonitoringDisabled).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Container(
          width: 720,
          constraints: const BoxConstraints(maxHeight: 700),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Radar Header with HUD Styling
              Container(
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.18),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.redAccent, width: 1.5),
                          ),
                          child: const Icon(Icons.radar_rounded, color: Colors.redAccent, size: 24),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'رادار كشف اشتباه تسريب الحالات المنهية 🛰️',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'منظومة الرقابة الجغرافية لرصد تواجد التمريض في محيط منازل الحالات الملغاة',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFE2E8F0), fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white70),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Quick Stats & Action buttons
                    Row(
                      children: [
                        // Stat 1: Active Alerts
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: activeAlerts.isNotEmpty ? Colors.red.withOpacity(0.25) : Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: activeAlerts.isNotEmpty ? Colors.redAccent : Colors.white12,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.warning_amber_rounded, size: 15, color: activeAlerts.isNotEmpty ? Colors.redAccent : Colors.white60),
                              const SizedBox(width: 6),
                              Text(
                                'إنذارات الاشتباه: ${activeAlerts.length}',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: activeAlerts.isNotEmpty ? Colors.redAccent : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Stat 2: Monitored Cases
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.shield_outlined, size: 15, color: Color(0xFF38BDF8)),
                              const SizedBox(width: 6),
                              Text(
                                'نشط بالرادار: ${activeMonitoredClients.length}',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        if (disabledMonitoredClients.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.block_rounded, size: 13, color: Colors.orangeAccent),
                                const SizedBox(width: 5),
                                Text(
                                  'موقوف: ${disabledMonitoredClients.length}',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.orangeAccent, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const Spacer(),

                        // Test Simulator Button
                        ElevatedButton.icon(
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => const LeakageRadarTestDialog(),
                            );
                          },
                          icon: const Icon(Icons.science_rounded, size: 15),
                          label: const Text('🧪 اختبار ومحاكاة الرادار', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFC59B6D),
                            foregroundColor: const Color(0xFF0F172A),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        const SizedBox(width: 6),

                        // Instant Scan Button
                        IconButton(
                          icon: _isScanning
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.refresh_rounded, color: Colors.white),
                          tooltip: 'فحص ومسح فوري الآن',
                          onPressed: _isScanning
                              ? null
                              : () async {
                                  setState(() => _isScanning = true);
                                  final found = await provider.runLeakageRadarScan();
                                  setState(() => _isScanning = false);

                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          found.isNotEmpty
                                              ? '🚨 تم العثور على ${found.length} إنذارات اشتباه جديدة!'
                                              : '✓ الفحص مكتمل: لا يوجد أي اشتباه تسريب حالياً',
                                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                        ),
                                        backgroundColor: found.isNotEmpty ? Colors.red : Colors.green,
                                      ),
                                    );
                                  }
                                },
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Tab Bar
              Container(
                color: Colors.white,
                child: TabBar(
                  controller: _tabController,
                  labelColor: const Color(0xFF0F172A),
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: Colors.redAccent,
                  indicatorWeight: 3,
                  labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                  unselectedLabelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                  tabs: [
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.notification_important_rounded, size: 16),
                          const SizedBox(width: 6),
                          Text('إنذارات الاشتباه المرصودة (${activeAlerts.length})'),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.domain_disabled_rounded, size: 16),
                          const SizedBox(width: 6),
                          Text('سجل الحالات المنهية تحت الرقابة (${terminatedClients.length})'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Tab Content View
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Active Leakage Alerts List
                    _buildAlertsTab(context, provider, activeAlerts),

                    // Tab 2: Monitored Terminated Clients List
                    _buildMonitoredClientsTab(context, provider, terminatedClients),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Tab 1: Alerts List
  Widget _buildAlertsTab(BuildContext context, AppProvider provider, List<LeakageAlertModel> alerts) {
    if (alerts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.green.shade50, shape: BoxShape.circle),
                child: const Icon(Icons.verified_user_rounded, color: Colors.green, size: 48),
              ),
              const SizedBox(height: 14),
              const Text(
                'الرادار في وضع الأمان الكامل ✓',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 6),
              const Text(
                'لم يتم رصد أي تواجد جغرافي مشبوه لأي ممرض في محيط منازل الحالات الملغاة.\nيمكنك الضغط على زر "🧪 اختبار ومحاكاة الرادار" بالأعلى لتجربة المنظومة.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: alerts.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (ctx, idx) {
        final alert = alerts[idx];
        final isCritical = alert.distanceMeters <= 300;
        final isHigh = alert.distanceMeters <= 600;

        final badgeColor = isCritical
            ? const Color(0xFFDC2626)
            : isHigh
                ? const Color(0xFFEA580C)
                : const Color(0xFFD97706);

        final badgeText = isCritical
            ? 'خطر داهم: رصد في منزل الحالة 🔴'
            : isHigh
                ? 'اشتباه عالي: في نفس الشارع 🟠'
                : 'اشتباه متوسط: في محيط الحي 🟡';

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: badgeColor.withOpacity(0.35), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: badgeColor.withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Row: Badge & Detected Time
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                    ),
                  ),
                  Text(
                    ArabicDateFmt.dateTime.format(alert.detectedAt),
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Details Grid
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Nurse Info
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('الممرض المرصود:', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                          Text(alert.nurseName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                          if (alert.nursePhone.isNotEmpty)
                            Text('📞 ${alert.nursePhone}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF475569), fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Client Info
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('الحالة المنهية المستهدفة:', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                          Text(alert.clientName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                          Text('📍 ${alert.clientAddress}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF475569), fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Distance Highlight
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.near_me_rounded, size: 16, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'المسافة المرصودة: ${alert.distanceMeters >= 1000 ? "${(alert.distanceMeters / 1000).toStringAsFixed(1)} كم" : "${alert.distanceMeters.toInt()} متر"} فقط من منزل العميل!',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.red),
                      ),
                    ),
                    if (alert.notes.isNotEmpty)
                      Text(alert.notes, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.redAccent, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Actions Row
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  // 1. WhatsApp Warning to Nurse
                  ElevatedButton.icon(
                    onPressed: () {
                      WhatsAppService.shareNurseLeakageWarning(
                        context: context,
                        phone: alert.nursePhone,
                        nurseName: alert.nurseName,
                        clientName: alert.clientName,
                        distanceMeters: alert.distanceMeters.toInt(),
                        companyName: provider.companyName,
                      );
                    },
                    icon: const Icon(Icons.chat_bubble_rounded, size: 14),
                    label: const Text('إنذار الممرض رسمياً 📲', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),

                  // 2. WhatsApp Notice to Client
                  OutlinedButton.icon(
                    onPressed: () {
                      final clientMatches = provider.clients.where((c) => c.id == alert.clientId);
                      final phone = clientMatches.isNotEmpty ? clientMatches.first.phone : '';
                      WhatsAppService.shareLegalTerminationNotice(
                        context: context,
                        phone: phone,
                        clientName: alert.clientName,
                        companyName: provider.companyName,
                      );
                    },
                    icon: const Icon(Icons.gavel_rounded, size: 14),
                    label: const Text('إخطار إخلاء المسؤولية للعميل 📄', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0F172A),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),

                  // 3. Open Map
                  TextButton.icon(
                    onPressed: () {
                      final rawCg = provider.findCaregiverByName(alert.nurseName);
                      final effCg = rawCg != null ? provider.getEffectiveCaregiver(rawCg) : null;
                      final lat = (effCg != null && effCg.hasLocation) ? effCg.lastLatitude! : ((effCg != null && effCg.hasLoginLocation) ? effCg.lastLoginLatitude! : alert.nurseLatitude);
                      final lng = (effCg != null && effCg.hasLocation) ? effCg.lastLongitude! : ((effCg != null && effCg.hasLoginLocation) ? effCg.lastLoginLongitude! : alert.nurseLongitude);
                      final mapUrl = 'https://www.google.com/maps?q=$lat,$lng';
                      if (kIsWeb) {
                        web.window.open(mapUrl, '_blank');
                      }
                    },
                    icon: const Icon(Icons.map_rounded, size: 14),
                    label: const Text('📍 موقع مقدم الخدمة الآن / آخر موقع', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8))),
                  ),

                  // 4. Dismiss
                  TextButton.icon(
                    onPressed: () => provider.dismissLeakageAlert(alert.id),
                    icon: const Icon(Icons.check_circle_outline, size: 14, color: Colors.grey),
                    label: const Text('تم التحقق ✓', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                  ),

                  // 5. Stop Leakage Alert for this Client
                  ElevatedButton.icon(
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          title: const Row(
                            children: [
                              Icon(Icons.block_rounded, color: Colors.red),
                              SizedBox(width: 8),
                              Text('إيقاف إنذار الرادار عن الحالة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15)),
                            ],
                          ),
                          content: Text(
                            'هل تريد إيقاف مراقبة وإنذار الرادار عن حالة "${alert.clientName}" نهائياً؟\n\nلن يظهر أي إنذار تسريب لهذه الحالة مستقبلاً، وسيتم إغلاق هذا الإنذار فوراً.',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(c, true),
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                              child: const Text('إيقاف الإنذار 🛑', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );

                      if (confirm == true) {
                        await provider.dismissLeakageAlertAndDisableMonitoring(alert.id, alert.clientId);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('تم إيقاف إنذار الرادار عن حالة "${alert.clientName}" بنجاح 🛑', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: Colors.blueGrey,
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.block_rounded, size: 13),
                    label: const Text('إيقاف إنذار الحالة نهائياً 🛑', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // Tab 2: Monitored Terminated Clients List
  Widget _buildMonitoredClientsTab(BuildContext context, AppProvider provider, List<ClientModel> clients) {
    if (clients.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'لا توجد حالات منهية أو ملغاة حالياً في سجل الرقابة',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Color(0xFF334155), fontWeight: FontWeight.bold),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: clients.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final client = clients[idx];
        final isMonitoringDisabled = client.isLeakageMonitoringDisabled;

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isMonitoringDisabled ? const Color(0xFFF1F5F9) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isMonitoringDisabled ? const Color(0xFFCBD5E1) : const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isMonitoringDisabled ? Colors.grey.shade200 : Colors.amber.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isMonitoringDisabled ? Icons.block_rounded : Icons.shield_outlined,
                  color: isMonitoringDisabled ? Colors.grey : Colors.amber,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          client.name,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isMonitoringDisabled ? const Color(0xFF64748B) : const Color(0xFF0F172A),
                            decoration: isMonitoringDisabled ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: isMonitoringDisabled ? Colors.grey.shade100 : Colors.red.shade50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: isMonitoringDisabled ? Colors.grey.shade300 : Colors.red.shade200),
                          ),
                          child: Text(
                            isMonitoringDisabled ? 'موقوف الإنذار عنها 🛑' : 'تحت الرقابة 🛡️',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: isMonitoringDisabled ? Colors.grey.shade700 : Colors.red,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'العنوان: ${client.address} • التمريض السابق: ${(client.nurseAssigned?.isNotEmpty == true) ? client.nurseAssigned : "غير محدد"}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                    ),
                    if (client.terminationReason != null && client.terminationReason!.isNotEmpty)
                      Text(
                        'سبب الإنهاء: ${client.terminationReason}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.redAccent, fontWeight: FontWeight.bold),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Toggle Monitoring Button
              OutlinedButton.icon(
                onPressed: () async {
                  await provider.toggleClientLeakageMonitoring(client.id, !isMonitoringDisabled);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          !isMonitoringDisabled
                              ? 'تم إيقاف إنذار الرادار عن حالة "${client.name}" 🛑'
                              : 'تم تفعيل رقابة الرادار لحالة "${client.name}" بنجاح 🛡️',
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                        backgroundColor: !isMonitoringDisabled ? Colors.blueGrey : const Color(0xFF0F766E),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
                icon: Icon(
                  isMonitoringDisabled ? Icons.shield_rounded : Icons.block_rounded,
                  size: 13,
                  color: isMonitoringDisabled ? const Color(0xFF0D9488) : Colors.red.shade700,
                ),
                label: Text(
                  isMonitoringDisabled ? 'تفعيل الرادار 🛡️' : 'إيقاف الإنذار 🛑',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isMonitoringDisabled ? const Color(0xFF0D9488) : Colors.red.shade700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: isMonitoringDisabled ? const Color(0xFF0D9488) : Colors.red.shade300),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 6),

              ElevatedButton.icon(
                onPressed: () {
                  WhatsAppService.shareLegalTerminationNotice(
                    context: context,
                    phone: client.phone,
                    clientName: client.name,
                    companyName: provider.companyName,
                  );
                },
                icon: const Icon(Icons.send_rounded, size: 13),
                label: const Text('إرسال إخلاء مسؤولية 📄', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
