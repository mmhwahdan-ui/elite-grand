import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../providers/app_provider.dart';
import '../models/client_model.dart';
import '../models/service_day_model.dart';
import '../services/whatsapp_service.dart';
import '../widgets/daily_reconciliation_dialog.dart';
import '../widgets/treasury_movements_dialog.dart';
import '../widgets/edit_company_dialog.dart';
import '../widgets/add_edit_client_dialog.dart';
import 'shift_distribution_screen.dart';
import 'client_detail_screen.dart';
import 'case_offers_screen.dart';
import 'team_chat_screen.dart';
import 'caregivers_screen.dart';
import 'weekly_monthly_settlement_screen.dart';
import '../widgets/leakage_radar_dialog.dart';
import '../widgets/leakage_radar_test_dialog.dart';
import '../widgets/live_presence_dialog.dart';

class DashboardScreen extends StatelessWidget {
  final void Function(int tabIndex)? onNavigateTab;

  const DashboardScreen({super.key, this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final isMobile = MediaQuery.of(context).size.width < 600;

    final now = DateTime.now();
    final todayFormatted = DateFormat('EEEE d MMMM yyyy', 'ar').format(now);

    // Active & all clients
    final allClients = provider.clients;
    final activeClients = allClients.where((c) => c.status == 'active').toList();
    final pendingPricingClients = allClients.where((c) => c.status == 'pending_pricing' || c.status == 'pending').toList();

    // Today's effective shifts (auto-confirmed for active cases unless marked day_off or modified by accountant)
    final todayNorm = DateTime(now.year, now.month, now.day);
    final todayEffectiveShifts = provider.todayEffectiveShifts;
    final todayExplicitDays = provider.serviceDays.where((d) {
      final dl = d.date.toLocal();
      return dl.year == now.year && dl.month == now.month && dl.day == now.day;
    }).toList();

    final Map<String, ServiceDayModel> todayEffectiveByClient = {
      for (final d in todayEffectiveShifts) d.clientId: d,
    };
    final Map<String, ServiceDayModel> todayExplicitByClient = {};
    for (final d in todayExplicitDays) {
      final prev = todayExplicitByClient[d.clientId];
      if (prev == null || d.createdAt.isAfter(prev.createdAt)) {
        todayExplicitByClient[d.clientId] = d;
      }
    }

    final int dayOffTodayCount = todayExplicitByClient.values.where((d) => d.shiftType == 'day_off').length;
    final int modifiedTodayCount = todayExplicitByClient.values.where((d) => d.shiftType != 'day_off').length;

    // Live financial balances (NOT static opening balances!)
    final drawerCash = provider.currentCashBalance;
    final bankBalance = provider.currentBankBalance;
    final walletBalance = provider.currentWalletBalance;
    final totalTreasury = provider.totalTreasuryBalance;

    double totalDebtsOwed = 0.0;
    for (final c in allClients) {
      final b = provider.getClientBalance(c);
      if (b < 0) totalDebtsOwed += b.abs();
    }

    final dailySummary = provider.getDailyNetProfitSummary();
    final monthlySummary = provider.getMonthlyNetProfitSummary();

    // Caregivers actually working on today's effective shifts
    final activeNursesToday = todayEffectiveShifts
        .map((d) => d.nurseName.trim())
        .where((n) => n.isNotEmpty && n != 'ممرض غير محدد')
        .toSet();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Executive Welcome & Branding Hero Card
              _buildBrandingHeroCard(context, provider, todayFormatted, isMobile),
              const SizedBox(height: 16),

              // Radar Threat Banner if any active alerts detected
              if (provider.activeLeakageAlerts.isNotEmpty) ...[
                _buildLeakageRadarAlertBanner(context, provider, isMobile),
                const SizedBox(height: 16),
              ],

              // 2. Windows Grid (شبابيك موقف العمل كاملاً)
              _buildWindowsGrid(
                context,
                provider,
                isDesktop: isDesktop,
                isMobile: isMobile,
                activeCount: activeClients.length,
                pendingPricingCount: pendingPricingClients.length,
                effectiveShiftsCount: todayEffectiveShifts.length,
                dayOffTodayCount: dayOffTodayCount,
                modifiedTodayCount: modifiedTodayCount,
                drawerCash: drawerCash,
                bankBalance: bankBalance,
                walletBalance: walletBalance,
                totalTreasury: totalTreasury,
                totalDebtsOwed: totalDebtsOwed,
                todayProfit: dailySummary.netProfit,
                cycleProfit: monthlySummary.netProfit,
                activeNursesCount: activeNursesToday.length,
                totalCaregivers: provider.caregivers.length,
              ),
              const SizedBox(height: 16),

              // 3. Operational Attention & Urgent Shifts Window
              _buildOperationalDailyMonitor(
                context,
                provider,
                activeClients: activeClients,
                todayEffectiveByClient: todayEffectiveByClient,
                todayExplicitByClient: todayExplicitByClient,
                todayNorm: todayNorm,
                isMobile: isMobile,
              ),
              const SizedBox(height: 16),

              // 4. Quick Actions Launchpad
              _buildQuickActionsLaunchpad(context, provider, isMobile),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  // 1. Executive Welcome & Branding Hero Card
  Widget _buildBrandingHeroCard(BuildContext context, AppProvider provider, String todayFormatted, bool isMobile) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F1E36), Color(0xFF1E3A5F)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F1E36).withOpacity(0.18),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Company Logo Box (Clickable to edit)
              Tooltip(
                message: 'اضغط لتعديل اللوجو واسم الشركة ✏️',
                child: InkWell(
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (_) => const EditCompanyDialog(),
                    );
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: isMobile ? 54 : 64,
                    height: isMobile ? 54 : 64,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFC59B6D), width: 1.8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: provider.companyLogoUrl != null && provider.companyLogoUrl!.isNotEmpty
                              ? Image.network(
                                  provider.companyLogoUrl!,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                                )
                              : Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            color: Colors.black.withOpacity(0.55),
                            padding: const EdgeInsets.symmetric(vertical: 1),
                            child: const Text(
                              'تعديل ✏️',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 8, color: Colors.white, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Company Info & Greeting
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            provider.companyName,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: isMobile ? 17 : 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFFC59B6D)),
                          tooltip: 'تعديل اسم وشعار الشركة',
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => const EditCompanyDialog(),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      provider.companySubtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: Color(0xFFC59B6D),
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.calendar_today_rounded, size: 11, color: Colors.white70),
                              const SizedBox(width: 4),
                              Text(
                                todayFormatted,
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00D09C).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF00D09C).withOpacity(0.5), width: 0.8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.cloud_done_rounded, size: 11, color: Color(0xFF00D09C)),
                              SizedBox(width: 4),
                              Text(
                                'سحابي متصل',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF00D09C)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Action buttons on desktop
              if (!isMobile) ...[
                ElevatedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const AddEditClientDialog(),
                    );
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                  label: const Text('تسجيل حالة جديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ],
          ),

          if (isMobile) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => const AddEditClientDialog(),
                      );
                    },
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                    label: const Text('تسجيل حالة جديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const DailyReconciliationDialog(),
                    );
                  },
                  icon: const Icon(Icons.lock_clock_rounded, size: 15),
                  label: const Text('تقفيل الخزينة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC59B6D),
                    foregroundColor: const Color(0xFF0F1E36),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // 2. Windows Grid (شبابيك موقف العمل كاملاً)
  Widget _buildWindowsGrid(
    BuildContext context,
    AppProvider provider, {
    required bool isDesktop,
    required bool isMobile,
    required int activeCount,
    required int pendingPricingCount,
    required int effectiveShiftsCount,
    required int dayOffTodayCount,
    required int modifiedTodayCount,
    required double drawerCash,
    required double bankBalance,
    required double walletBalance,
    required double totalTreasury,
    required double totalDebtsOwed,
    required double todayProfit,
    required double cycleProfit,
    required int activeNursesCount,
    required int totalCaregivers,
  }) {
    final currencyFormat = NumberFormat('#,##0', 'ar');

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 1000
            ? 3
            : constraints.maxWidth >= 600
                ? 2
                : 1;

        return GridView.count(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: isMobile ? 1.55 : 1.50,
          children: [
            // Window 1: موقف ورديات اليوم (مؤكدة تلقائياً للحالات النشطة — التعديل عند التغيير فقط)
            _buildWindowCard(
              title: 'شباك ورديات اليوم والتشغيل ☀️',
              badge: effectiveShiftsCount > 0 ? 'مؤكدة تلقائياً ✓' : 'لا توجد ورديات اليوم',
              badgeColor: effectiveShiftsCount > 0 ? const Color(0xFF059669) : const Color(0xFF64748B),
              icon: Icons.wb_sunny_rounded,
              iconColor: const Color(0xFF059669),
              primaryStat: '$effectiveShiftsCount وردية',
              primaryLabel: 'ورديات نشطة ومؤكدة تلقائياً اليوم',
              subStats: [
                (dayOffTodayCount > 0 || modifiedTodayCount > 0)
                    ? 'تعديلات اليوم: $modifiedTodayCount معدّلة • $dayOffTodayCount إجازة'
                    : 'تُحتسب تلقائياً — التعديل عند التغيير فقط',
                'الكوادر العاملة: $activeNursesCount كادر',
              ],
              actionLabel: '📅 دفتر تغيير وتوزيع الورديات',
              actionColor: const Color(0xFF0D9488),
              onAction: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ShiftDistributionScreen()),
                );
              },
            ),

            // Window 2: نبض الخزينة والسيولة النقدية 💵 (مع عرض وتعديل حركة الخزينة)
            _buildWindowCard(
              title: 'شباك الخزينة والسيولة النقدية 💵',
              badge: '${provider.payments.length + provider.expenses.length} حركة • حي ✓',
              badgeColor: const Color(0xFF0F766E),
              icon: Icons.account_balance_wallet_rounded,
              iconColor: const Color(0xFF0F766E),
              primaryStat: '${currencyFormat.format(totalTreasury)} ج',
              primaryLabel: 'إجمالي السيولة الفعلية (اضغط لحركة الخزينة والتعديل)',
              subStats: [
                'بنك: ${currencyFormat.format(bankBalance)} • محفظة: ${currencyFormat.format(walletBalance)} • كاش: ${currencyFormat.format(drawerCash)}',
                'وارد: +${currencyFormat.format(provider.bankCollections + provider.walletCollections + provider.cashCollections)} • منصرف: -${currencyFormat.format(provider.bankExpenses + provider.walletExpenses + provider.cashExpenses)}',
              ],
              actionLabel: '📋 حركة الخزينة والسيولة (عرض وتعديل ✏️)',
              actionColor: const Color(0xFF0F766E),
              onAction: () {
                showDialog(
                  context: context,
                  builder: (_) => const TreasuryMovementsDialog(),
                );
              },
            ),

            // Window 3: المديونيات المعلقة للتحصيل ⚠️
            _buildWindowCard(
              title: 'شباك المديونيات والتحصيل المطلوب ⚠️',
              badge: '${currencyFormat.format(totalDebtsOwed)} ج مستحق',
              badgeColor: totalDebtsOwed > 0 ? const Color(0xFFDC2626) : const Color(0xFF059669),
              icon: Icons.hourglass_top_rounded,
              iconColor: const Color(0xFFDC2626),
              primaryStat: '${currencyFormat.format(totalDebtsOwed)} ج',
              primaryLabel: 'مستحقات معلقة على العملاء',
              subStats: [
                'حالات بها مديونية نشطة',
                'أرباح دورة الخميس: ${currencyFormat.format(cycleProfit)} ج',
              ],
              actionLabel: '💵 جدول التحصيلات والإيرادات',
              actionColor: const Color(0xFF2563EB),
              onAction: () {
                if (onNavigateTab != null) {
                  onNavigateTab!(5); // Revenues tab
                }
              },
            ),

            // Window 4: حالات المرضى والرعاية 👥
            _buildWindowCard(
              title: 'شباك الحالات والرعاية الطبية 👥',
              badge: '$activeCount حالة نشطة',
              badgeColor: const Color(0xFF2563EB),
              icon: Icons.people_alt_rounded,
              iconColor: const Color(0xFF2563EB),
              primaryStat: '$activeCount حالة',
              primaryLabel: 'إجمالي الحالات الجارية الآن',
              subStats: [
                'بانتظار التسعير/البدء: $pendingPricingCount حالة',
                'إجمالي قاعدة البيانات: ${provider.clients.length} عميل',
              ],
              actionLabel: '👥 فتح ملفات الحالات',
              actionColor: const Color(0xFF2563EB),
              onAction: () {
                if (onNavigateTab != null) {
                  onNavigateTab!(1); // Clients tab
                }
              },
            ),

            // Window 5: أطقم التمريض والكوادر 🩺
            _buildWindowCard(
              title: 'شباك التمريض ومقدمي الخدمة 🩺',
              badge: '$totalCaregivers كادر مسجل',
              badgeColor: const Color(0xFF7C3AED),
              icon: Icons.badge_rounded,
              iconColor: const Color(0xFF7C3AED),
              primaryStat: '$activeNursesCount كادر',
              primaryLabel: 'في خدمة الحالات اليوم',
              subStats: [
                'الكوادر الجاهزة للتكليف: ${totalCaregivers - activeNursesCount}',
                'إجمالي سجل الكوادر: $totalCaregivers ممرض',
              ],
              actionLabel: '🩺 استعراض سجل الكوادر',
              actionColor: const Color(0xFF7C3AED),
              onAction: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const CaregiversScreen()));
              },
            ),

            // Window 6: أرباح دورة الخميس والشركاء 📊
            _buildWindowCard(
              title: 'شباك أرباح دورة الخميس (الشركاء) 📊',
              badge: 'دورة 23',
              badgeColor: const Color(0xFFC59B6D),
              icon: Icons.trending_up_rounded,
              iconColor: const Color(0xFF9A7444),
              primaryStat: '${currencyFormat.format(cycleProfit)} ج',
              primaryLabel: 'صافي أرباح الدورة الحالية',
              subStats: [
                'صافي ربح اليوم: ${currencyFormat.format(todayProfit)} ج',
                'موعد التصفية: يوم 23 من الشهر',
              ],
              actionLabel: '📊 كشف تقفيل الأسبوع والشركاء',
              actionColor: const Color(0xFF9A7444),
              onAction: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly')),
                );
              },
            ),

            // Window 7: رادار كشف تسريب الحالات 🛰️
            _buildWindowCard(
              title: 'رادار كشف تسريب الحالات 🛰️',
              badge: provider.activeLeakageAlerts.isNotEmpty
                  ? '${provider.activeLeakageAlerts.length} اشتباه نشط ⚠️'
                  : 'الحماية فعالة ✓',
              badgeColor: provider.activeLeakageAlerts.isNotEmpty
                  ? const Color(0xFFDC2626)
                  : const Color(0xFF059669),
              icon: Icons.radar_rounded,
              iconColor: provider.activeLeakageAlerts.isNotEmpty
                  ? const Color(0xFFDC2626)
                  : const Color(0xFF0D9488),
              primaryStat: provider.activeLeakageAlerts.isNotEmpty
                  ? '${provider.activeLeakageAlerts.length} إنذار'
                  : '0 تسريب',
              primaryLabel: 'مراقبة جغرافية للحالات المنهية',
              subStats: [
                'المراقب: ${provider.clients.where((c) => c.status == "stopped").length} حالة منهية',
                'مختبر المحاكاة: جاهز 🧪',
              ],
              actionLabel: '🛰️ فحص الرادار ومختبر الاختبار',
              actionColor: provider.activeLeakageAlerts.isNotEmpty
                  ? const Color(0xFFDC2626)
                  : const Color(0xFF0D9488),
              onAction: () {
                showDialog(
                  context: context,
                  builder: (_) => const LeakageRadarDialog(),
                );
              },
            ),

            // Window 8: المتواجدون على النظام الآن واللوكيشن 🟢
            _buildWindowCard(
              title: 'شباك المتواجدين على النظام الآن 🟢',
              badge: provider.onlineCaregiversCount > 0
                  ? '${provider.onlineCaregiversCount} كادر أونلاين الآن'
                  : 'لا يوجد دخول نشط حالياً',
              badgeColor: provider.onlineCaregiversCount > 0
                  ? const Color(0xFF059669)
                  : const Color(0xFF64748B),
              icon: Icons.sensors_rounded,
              iconColor: const Color(0xFF059669),
              primaryStat: '${provider.onlineCaregiversCount}',
              primaryLabel: 'كادر متواجد على النظام حالياً',
              subStats: [
                'تسجيل فوري للموقع عند تسجيل الدخول 📍',
                'تحديث حي وتنبيهات صوتية للدخول 🔔',
              ],
              actionLabel: '🟢 فحص المتواجدين ومواقع الدخول',
              actionColor: const Color(0xFF059669),
              onAction: () {
                showDialog(
                  context: context,
                  builder: (_) => const LivePresenceDialog(),
                );
              },
            ),
          ],
        );
      },
    );
  }

  // Generic Window Card Widget
  Widget _buildWindowCard({
    required String title,
    required String badge,
    required Color badgeColor,
    required IconData icon,
    required Color iconColor,
    required String primaryStat,
    required String primaryLabel,
    required List<String> subStats,
    required String actionLabel,
    required Color actionColor,
    required VoidCallback onAction,
  }) {
    return InkWell(
      onTap: onAction,
      borderRadius: BorderRadius.circular(16),
      child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Primary Stat
          Text(
            primaryStat,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
              height: 1.1,
            ),
          ),
          Text(
            primaryLabel,
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
          ),
          const Spacer(),

          // Sub stats
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: subStats
                .map(
                  (s) => Flexible(
                    child: Text(
                      s,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),

          // Action button
          Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: BoxDecoration(
                color: actionColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: actionColor.withOpacity(0.2)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      actionLabel,
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: actionColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_forward_ios_rounded, size: 10, color: actionColor),
                ],
              ),
            ),
        ],
      ),
    ),
    );
  }

  // 3. Operational Attention & Urgent Shifts Window
  Widget _buildOperationalDailyMonitor(
    BuildContext context,
    AppProvider provider, {
    required List<ClientModel> activeClients,
    required Map<String, ServiceDayModel> todayEffectiveByClient,
    required Map<String, ServiceDayModel> todayExplicitByClient,
    required DateTime todayNorm,
    required bool isMobile,
  }) {
    final canEditShift = provider.canDistributeShifts || provider.isAccountant || provider.isManager;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F766E).withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.flash_on_rounded, color: Color(0xFF0F766E), size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'شباك المتابعة الفورية لحالات اليوم (إجراءات سريعة)',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                    Text(
                      'ورديات الحالات النشطة مؤكدة وتُحتسب تلقائياً — عدّل أو سجّل إجازة فقط عند حدوث تغيير',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              if (canEditShift) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ShiftDistributionScreen()),
                    );
                  },
                  icon: const Icon(Icons.edit_calendar_rounded, size: 14),
                  label: const Text('دفتر الورديات', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0F766E),
                    side: const BorderSide(color: Color(0xFF0F766E)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          if (activeClients.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('لا توجد حالات جارية حالياً', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: activeClients.length > 6 ? 6 : activeClients.length,
              separatorBuilder: (_, __) => const Divider(height: 14, color: Color(0xFFF1F5F9)),
              itemBuilder: (ctx, idx) {
                final client = activeClients[idx];
                final effectiveShift = todayEffectiveByClient[client.id];
                final explicitShift = todayExplicitByClient[client.id];
                final bool isDayOffToday = explicitShift != null && explicitShift.shiftType == 'day_off';
                final bool isModifiedToday = explicitShift != null && explicitShift.shiftType != 'day_off';
                final bool isScheduledToday = effectiveShift != null;

                final String todayNurseName = effectiveShift?.nurseName.isNotEmpty == true
                    ? effectiveShift!.nurseName
                    : ((client.nurseAssigned?.isNotEmpty == true) ? client.nurseAssigned! : 'لم يحدد');
                final double todayClientPrice = effectiveShift?.clientPrice ?? client.dailyPrice;

                final balance = provider.getClientBalance(client);
                final isDebt = balance < 0;

                final Color dotColor;
                final Color badgeBg;
                final Color badgeText;
                final String badgeLabel;

                if (isDayOffToday) {
                  dotColor = const Color(0xFF64748B);
                  badgeBg = const Color(0xFFF1F5F9);
                  badgeText = const Color(0xFF475569);
                  badgeLabel = 'إجازة اليوم (0 ج)';
                } else if (!isScheduledToday) {
                  dotColor = const Color(0xFF94A3B8);
                  badgeBg = const Color(0xFFF1F5F9);
                  badgeText = const Color(0xFF475569);
                  badgeLabel = 'يوم راحة مجدول';
                } else if (isModifiedToday) {
                  dotColor = const Color(0xFF0284C7);
                  badgeBg = const Color(0xFFE0F2FE);
                  badgeText = const Color(0xFF0369A1);
                  badgeLabel = 'معدّلة ومؤكدة ✓';
                } else {
                  dotColor = const Color(0xFF059669);
                  badgeBg = const Color(0xFFDCFCE7);
                  badgeText = const Color(0xFF166534);
                  badgeLabel = 'مؤكدة تلقائياً ✓';
                }

                return InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ClientDetailScreen(clientId: client.id)),
                    );
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),

                            // Client details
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
                                        client.name,
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: badgeBg,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          badgeLabel,
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                            color: badgeText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isDayOffToday
                                        ? 'لا توجد وردية اليوم • تم تسجيلها كإجازة'
                                        : 'الممرض: $todayNurseName • ${todayClientPrice.toStringAsFixed(0)} ج/يوم',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),

                            if (!isMobile) ...[
                              _buildClientRowActions(
                                context: context,
                                provider: provider,
                                client: client,
                                balance: balance,
                                isDebt: isDebt,
                                isDayOffToday: isDayOffToday,
                                canEditShift: canEditShift,
                                todayNorm: todayNorm,
                              ),
                            ],
                          ],
                        ),
                        if (isMobile) ...[
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.only(right: 18),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: _buildClientRowActionWidgets(
                                context: context,
                                provider: provider,
                                client: client,
                                balance: balance,
                                isDebt: isDebt,
                                isDayOffToday: isDayOffToday,
                                canEditShift: canEditShift,
                                todayNorm: todayNorm,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),

          if (activeClients.length > 6) ...[
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () {
                  if (onNavigateTab != null) onNavigateTab!(1);
                },
                child: Text('عرض جميع الحالات الجارية (${activeClients.length} حالة) ←', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildClientRowActions({
    required BuildContext context,
    required AppProvider provider,
    required ClientModel client,
    required double balance,
    required bool isDebt,
    required bool isDayOffToday,
    required bool canEditShift,
    required DateTime todayNorm,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: _buildClientRowActionWidgets(
        context: context,
        provider: provider,
        client: client,
        balance: balance,
        isDebt: isDebt,
        isDayOffToday: isDayOffToday,
        canEditShift: canEditShift,
        todayNorm: todayNorm,
      ),
    );
  }

  List<Widget> _buildClientRowActionWidgets({
    required BuildContext context,
    required AppProvider provider,
    required ClientModel client,
    required double balance,
    required bool isDebt,
    required bool isDayOffToday,
    required bool canEditShift,
    required DateTime todayNorm,
  }) {
    return [
      // Financial balance pill
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: isDebt ? const Color(0xFFFEE2E2) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          isDebt
              ? '${balance.abs().toInt()} ج مستحق'
              : (balance > 0 ? 'له ${balance.toInt()} ج مقدم' : 'خالص (0 ج)'),
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: isDebt ? const Color(0xFFDC2626) : (balance > 0 ? const Color(0xFF047857) : const Color(0xFF475569)),
          ),
        ),
      ),

      // WhatsApp 1-Click Button
      IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        icon: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF25D366).withOpacity(0.14),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.chat_bubble_rounded, size: 15, color: Color(0xFF15803D)),
        ),
        tooltip: 'إرسال كشف حساب بالواتساب',
        onPressed: () {
          WhatsAppService.shareAccountStatement(
            context: context,
            phone: client.phone,
            clientName: client.name,
            serviceType: client.serviceType,
            dailyPrice: client.dailyPrice,
            daysCount: provider.getClientServedDaysCount(client),
            totalDue: provider.getClientAccruedCost(client),
            totalPaid: provider.getClientTotalPaid(client.id),
            remainingBalance: balance,
          );
        },
      ),
      const SizedBox(width: 4),

      // Optional change / day-off actions (ONLY if accountant needs to modify today's auto-confirmed shift)
      if (canEditShift) ...[
        OutlinedButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ShiftDistributionScreen(initialClientId: client.id),
              ),
            );
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF0F766E),
            side: const BorderSide(color: Color(0xFF0F766E)),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: const Text('تغيير', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 4),
        TextButton(
          onPressed: () => _toggleDayOffToday(context, provider, client, todayNorm, isDayOffToday),
          style: TextButton.styleFrom(
            foregroundColor: isDayOffToday ? const Color(0xFF059669) : const Color(0xFF64748B),
            backgroundColor: isDayOffToday ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Text(
            isDayOffToday ? 'استعادة' : 'إجازة',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ];
  }

  void _toggleDayOffToday(
    BuildContext context,
    AppProvider provider,
    ClientModel client,
    DateTime todayNorm,
    bool isCurrentlyDayOff,
  ) {
    final todayStr = DateFormat('yyyy/MM/dd').format(todayNorm);
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            isCurrentlyDayOff ? 'استعادة وردية اليوم' : 'تسجيل إجازة لليوم (0 ج.م)',
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15),
          ),
          content: Text(
            isCurrentlyDayOff
                ? 'هل تريد إلغاء إجازة اليوم ($todayStr) لحالة «${client.name}» وإعادة احتساب الوردية تلقائياً حسب العقد؟'
                : 'هل لم تعمل وردية اليوم ($todayStr) لحالة «${client.name}»؟\nسيتم استبعاد اليوم من حساب العميل والممرض (0 ج.م).',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                if (isCurrentlyDayOff) {
                  await provider.revertShiftToContractDefault(clientId: client.id, date: todayNorm);
                } else {
                  await provider.markClientDayOff(clientId: client.id, date: todayNorm, notes: 'إجازة مسجلة من شباك المتابعة اليومية');
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isCurrentlyDayOff
                            ? 'تمت استعادة وردية اليوم لحالة «${client.name}» تلقائياً ✓'
                            : 'تم تسجيل اليوم كإجازة (0 ج.م) لحالة «${client.name}» ✓',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                      backgroundColor: const Color(0xFF0F766E),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: isCurrentlyDayOff ? const Color(0xFF059669) : const Color(0xFF475569),
                foregroundColor: Colors.white,
              ),
              child: Text(
                isCurrentlyDayOff ? 'استعادة الوردية' : 'تأكيد الإجازة',
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 4. Quick Actions Launchpad
  Widget _buildQuickActionsLaunchpad(BuildContext context, AppProvider provider, bool isMobile) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'روابط الوصول السريع',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildLaunchpadPill(
                icon: Icons.person_add_alt_1_rounded,
                label: 'تسجيل حالة جديدة',
                color: const Color(0xFF0D9488),
                onTap: () => showDialog(context: context, builder: (_) => const AddEditClientDialog()),
              ),
              _buildLaunchpadPill(
                icon: Icons.lock_clock_rounded,
                label: 'تقفيل ومطابقة الخزينة',
                color: const Color(0xFF0F766E),
                onTap: () => showDialog(context: context, builder: (_) => const DailyReconciliationDialog()),
              ),
              _buildLaunchpadPill(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'شات وتنبيهات الشركة',
                color: const Color(0xFF10B981),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeamChatScreen())),
              ),
              _buildLaunchpadPill(
                icon: Icons.campaign_outlined,
                label: 'جروب الحالات والفرص',
                color: const Color(0xFFF59E0B),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaseOffersScreen())),
              ),
              _buildLaunchpadPill(
                icon: Icons.business_rounded,
                label: 'تخصيص اللوجو واسم الشركة',
                color: const Color(0xFF9A7444),
                onTap: () => showDialog(context: context, builder: (_) => const EditCompanyDialog()),
              ),
              _buildLaunchpadPill(
                icon: Icons.radar_rounded,
                label: 'رادار كشف التسريب 🛰️',
                color: const Color(0xFFDC2626),
                onTap: () => showDialog(context: context, builder: (_) => const LeakageRadarDialog()),
              ),
              _buildLaunchpadPill(
                icon: Icons.science_outlined,
                label: 'مختبر اختبار الرادار 🧪',
                color: const Color(0xFF7C3AED),
                onTap: () => showDialog(context: context, builder: (_) => const LeakageRadarTestDialog()),
              ),
              _buildLaunchpadPill(
                icon: Icons.sensors_rounded,
                label: 'المتواجدون الآن (${provider.onlineCaregiversCount}) 🟢',
                color: const Color(0xFF059669),
                onTap: () => showDialog(context: context, builder: (_) => const LivePresenceDialog()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLaunchpadPill({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  // Leakage Radar Alert Banner
  Widget _buildLeakageRadarAlertBanner(BuildContext context, AppProvider provider, bool isMobile) {
    final count = provider.activeLeakageAlerts.length;
    final firstAlert = provider.activeLeakageAlerts.first;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF991B1B), Color(0xFFDC2626)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.red.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.radar_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'رادار الأمان: اشتباه تسريب حالة ($count)',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${firstAlert.distanceMeters.toStringAsFixed(0)} متر',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.amberAccent,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'تم رصد تواجد الممرض (${firstAlert.nurseName}) بالقرب من العميل (${firstAlert.clientName}) المنتهي حسابه!',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: Colors.white,
                   fontWeight: FontWeight.bold,),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => const LeakageRadarDialog(),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF991B1B),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text(
              'فتح الرادار 🛰️',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
