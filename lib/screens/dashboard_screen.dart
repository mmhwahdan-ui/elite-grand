import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../providers/app_provider.dart';
import '../models/client_model.dart';
import '../models/expense_model.dart';
import '../models/payment_model.dart';
import '../models/service_day_model.dart';
import '../services/whatsapp_service.dart';
import '../widgets/daily_reconciliation_dialog.dart';
import '../widgets/treasury_movements_dialog.dart';
import '../widgets/quick_excel_transaction_dialog.dart';
import '../widgets/establishment_debt_dialog.dart';
import '../widgets/client_status_dates_dialog.dart';
import '../widgets/caregiver_status_dates_dialog.dart';
import '../widgets/client_matrix_ledger_dialog.dart';
import '../widgets/caregiver_matrix_ledger_dialog.dart';
import '../widgets/daily_profit_table_dialog.dart';
import '../widgets/distributable_profit_dialog.dart';
import '../widgets/edit_company_dialog.dart';
import '../widgets/add_edit_client_dialog.dart';
import '../widgets/leakage_radar_dialog.dart';
import '../widgets/live_presence_dialog.dart';
import '../widgets/searchable_entity_picker.dart';
import 'shift_distribution_screen.dart';
import 'case_offers_screen.dart';
import 'team_chat_screen.dart';
import 'caregivers_screen.dart';
import 'partner_settlement_screen.dart';
import 'weekly_monthly_settlement_screen.dart';
import '../utils/arabic_date_format.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int tabIndex)? onNavigateTab;

  const DashboardScreen({super.key, this.onNavigateTab});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // 0: جميع المعاملات | 1: كشف موقف العملاء | 2: حسابات وسلف التمريض | 3: التحليلات اليومية والشهرية والتوزيع
  int _selectedPanelTab = 0;
  bool _showInactiveClients = false;
  String _txChannelFilter = 'all'; // 'all' | 'bank' | 'wallet' | 'cash'
  String _txTypeFilter = 'all'; // 'all' | 'in' | 'out'
  final TextEditingController _txSearchCtrl = TextEditingController();
  String _txSearchQuery = '';
  String _clientsTabSearchQuery = '';
  String _nursesTabSearchQuery = '';
  DateTime _selectedAnalyticsMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);

  @override
  void dispose() {
    _txSearchCtrl.dispose();
    super.dispose();
  }

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final mq = MediaQuery.of(context);
    final isMobile = mq.size.width < 650;
    final canEdit = provider.canEditAnyData || provider.isAccountant || provider.isManager;

    final now = DateTime.now();
    final todayNorm = DateTime(now.year, now.month, now.day);
    final todayFormatted = DateFormat('EEEE d MMMM yyyy', 'ar').format(now);

    // Core Excel-aligned metrics
    final recurringClients = provider.recurringActiveClients;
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

    final totalTreasury = provider.totalTreasuryBalance;
    final totalClientDebts = provider.totalClientDebtsOwedToCompany;
    final totalUnpaidNurses = provider.totalUnpaidCaregiverDues;
    final activeNurseAdvances = provider.activeNurseAdvancesTotal;
    final cashReserve = provider.effectiveCashReserveInTreasury;
    final capitalLoan = provider.capitalLoanOutstanding;
    final partnerShortAdvances = provider.partnerShortTermAdvancesTotal;
    final distributableCash = provider.totalDistributableTreasuryCash;
    final estDebtRemaining = provider.establishmentDebt.totalRemaining;

    // Expected daily profit from active recurring cases (matches Excel's daily expected profit!)
    final forecast = provider.getMonthlyProfitForecast();
    final double expectedMonthlyProfit = (forecast['projectedMonthlyProfit'] as num?)?.toDouble() ?? 0.0;
    final double expectedDailyProfit = expectedMonthlyProfit / 30.0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7FA),
        body: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 22, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Clean Executive Header + Fast Action Buttons
              _buildHeroHeader(context, provider, todayFormatted, isMobile, canEdit),
              const SizedBox(height: 12),

              // Cloud Sync Warning Banner (impossible to miss if Firebase returns 401 or device is offline!)
              if (provider.hasSyncWarning) ...[
                _buildSyncWarningBanner(context, provider),
                const SizedBox(height: 12),
              ],

              // Security Radar Alert Banner (only if triggered)
              if (provider.activeLeakageAlerts.isNotEmpty) ...[
                _buildLeakageRadarAlertBanner(context, provider),
                const SizedBox(height: 12),
              ],

              // 2. Excel Cover Executive KPI Grid (8 Crisp Tappable Indicators)
              _buildExcelKpiGrid(
                context: context,
                provider: provider,
                isMobile: isMobile,
                totalTreasury: totalTreasury,
                activeClientsCount: recurringClients.length,
                todayShiftsCount: todayEffectiveShifts.length,
                expectedDailyProfit: expectedDailyProfit,
                expectedMonthlyProfit: expectedMonthlyProfit,
                totalClientDebts: totalClientDebts,
                totalUnpaidNurses: totalUnpaidNurses,
                activeNurseAdvances: activeNurseAdvances,
                cashReserve: cashReserve,
                capitalLoan: capitalLoan,
                distributableCash: distributableCash,
                partnerShortAdvances: partnerShortAdvances,
                estDebtRemaining: estDebtRemaining,
              ),
              const SizedBox(height: 14),

              // 3. Unified Tabbed Workspace (All Excel Sheets & Editable Transactions in ONE Place!)
              _buildUnifiedAnalyticsPanel(
                context: context,
                provider: provider,
                recurringClients: recurringClients,
                todayEffectiveByClient: todayEffectiveByClient,
                todayExplicitByClient: todayExplicitByClient,
                todayNorm: todayNorm,
                isMobile: isMobile,
                canEdit: canEdit,
              ),
              const SizedBox(height: 14),

              // 4. Compact Navigation Strip for Secondary Operational Tools
              _buildCompactToolsBar(context, provider),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // 1. Executive Header Card
  // =========================================================================
  Widget _buildHeroHeader(
    BuildContext context,
    AppProvider provider,
    String todayFormatted,
    bool isMobile,
    bool canEdit,
  ) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0A2540), Color(0xFF153E63)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A2540).withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Clickable Company Logo
              InkWell(
                onTap: () => showDialog(context: context, builder: (_) => const EditCompanyDialog()),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: isMobile ? 46 : 54,
                  height: isMobile ? 46 : 54,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFC59B6D), width: 1.6),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: provider.companyLogoUrl != null && provider.companyLogoUrl!.isNotEmpty
                      ? Image.network(
                          provider.companyLogoUrl!,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                        )
                      : Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                ),
              ),
              const SizedBox(width: 12),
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
                              fontSize: isMobile ? 16 : 20,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Builder(builder: (_) {
                          final isErr = provider.cloudSyncService.isPermissionError ||
                              provider.cloudSyncService.status.name == 'error';
                          final isPending = provider.hasPendingOfflineSync;
                          final badgeColor = isErr
                              ? const Color(0xFFF87171)
                              : (isPending ? const Color(0xFFFBBF24) : const Color(0xFF00D09C));
                          final badgeLabel = isErr
                              ? 'السحابة متوقفة ✕'
                              : (isPending ? 'جاري المزامنة ⏳' : 'سحابي متصل ✓');
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: badgeColor.withValues(alpha: 0.55)),
                            ),
                            child: Text(
                              badgeLabel,
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: badgeColor),
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'موقف المكتب اليوم • $todayFormatted',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFE2E8F0), fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Primary Fast Action Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canEdit || provider.canRecordPayment || provider.canRecordExpense)
                ElevatedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const QuickExcelTransactionDialog(),
                    );
                  },
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('تسجيل حركة جديدة (تحصيل / صرف / سلفة)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00C49A),
                    foregroundColor: const Color(0xFF06202A),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const TreasuryMovementsDialog(),
                  );
                },
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 16),
                label: const Text('سجل وتعديل الخزينة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const DailyReconciliationDialog(),
                  );
                },
                icon: const Icon(Icons.lock_clock_rounded, size: 16, color: Color(0xFFFCD34D)),
                label: const Text('تقفيل الدرج', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.amber.withValues(alpha: 0.55)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
              ),
              if (provider.canAddClient || canEdit)
                OutlinedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const AddEditClientDialog(),
                    );
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                  label: const Text('عميل جديد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => _confirmForcePullFromCloud(context, provider),
                icon: const Icon(Icons.cloud_download_rounded, size: 16, color: Color(0xFF7DD3FC)),
                label: const Text('سحب نسخة السحابة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: const Color(0xFF7DD3FC).withValues(alpha: 0.55)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSyncWarningBanner(BuildContext context, AppProvider provider) {
    final isErr = provider.cloudSyncService.isPermissionError ||
        provider.cloudSyncService.status.name == 'error';
    final bg = isErr ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB);
    final border = isErr ? const Color(0xFFFCA5A5) : const Color(0xFFFCD34D);
    final fg = isErr ? const Color(0xFFB91C1C) : const Color(0xFF92400E);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 1.4),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(isErr ? Icons.cloud_off_rounded : Icons.sync_problem_rounded, color: fg, size: 20),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Text(
                  '⚠️ ${provider.syncWarningMessage}',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: fg),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              ElevatedButton.icon(
                onPressed: () async {
                  final ok = await provider.syncWithCloud(silent: false, force: true);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok ? '✅ تمت المزامنة مع السحابة بنجاح' : '❌ ${provider.statusMessage}',
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                        backgroundColor: ok ? const Color(0xFF047857) : Colors.red.shade700,
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.sync_rounded, size: 15),
                label: const Text('مزامنة الآن', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: fg,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _confirmForcePullFromCloud(context, provider),
                icon: const Icon(Icons.cloud_download_rounded, size: 15),
                label: const Text('سحب السحابة ☁️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: fg),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmForcePullFromCloud(BuildContext context, AppProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.cloud_download_rounded, color: Color(0xFF0A2540)),
              SizedBox(width: 8),
              Text('سحب النسخة السليمة من السحابة ☁️', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
            ],
          ),
          content: const Text(
            'سيتم مسح الكاش المحلي على هذا الجهاز فقط وسحب أحدث نسخة كاملة من السحابة (Firebase) بدون رفع أي بيانات قديمة.\n\nمفيد جداً لتوحيد الموبايل مع الكمبيوتر فوراً.',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white),
              icon: const Icon(Icons.cloud_download_rounded, size: 16),
              label: const Text('سحب وتحديث الآن', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              onPressed: () async {
                Navigator.pop(ctx);
                final ok = await provider.forcePullOverwriteLocalFromCloud();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok ? '✅ تم سحب النسخة السليمة من السحابة وتطابق الجهاز 100%' : '❌ ${provider.statusMessage}',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                      backgroundColor: ok ? const Color(0xFF047857) : Colors.red.shade700,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // 2. 8 Executive Excel-Cover KPI Cards
  // =========================================================================
  Widget _buildExcelKpiGrid({
    required BuildContext context,
    required AppProvider provider,
    required bool isMobile,
    required double totalTreasury,
    required int activeClientsCount,
    required int todayShiftsCount,
    required double expectedDailyProfit,
    required double expectedMonthlyProfit,
    required double totalClientDebts,
    required double totalUnpaidNurses,
    required double activeNurseAdvances,
    required double cashReserve,
    required double capitalLoan,
    required double distributableCash,
    required double partnerShortAdvances,
    required double estDebtRemaining,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final int cols = constraints.maxWidth >= 1050
            ? 4
            : constraints.maxWidth >= 600
                ? 2
                : 2;
        final double aspect = constraints.maxWidth >= 1050
            ? 1.95
            : isMobile
                ? 1.38
                : 1.85;

        return GridView.count(
          crossAxisCount: cols,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: aspect,
          children: [
            _kpiTile(
              title: 'رصيد الخزينة والسيولة 💵',
              value: _fmtMoney(totalTreasury),
              subtitle: 'بنك ${_fmtMoney(provider.currentBankBalance)} • اضغط للتعديل',
              icon: Icons.account_balance_wallet_rounded,
              color: const Color(0xFF0F766E),
              onTap: () => showDialog(context: context, builder: (_) => const TreasuryMovementsDialog()),
            ),
            _kpiTile(
              title: 'العملاء النشطين 👥',
              value: '$activeClientsCount عميل',
              subtitle: '$todayShiftsCount وردية مؤكدة تلقائياً اليوم ✓',
              icon: Icons.people_alt_rounded,
              color: const Color(0xFF2563EB),
              onTap: () => setState(() => _selectedPanelTab = 1),
            ),
            _kpiTile(
              title: 'الربح اليومي (جدول) 📈',
              value: _fmtMoney(provider.todayGrossProfit),
              subtitle: 'متوقع اليوم ${_fmtMoney(expectedDailyProfit)} • اضغط للجدول',
              icon: Icons.trending_up_rounded,
              color: const Color(0xFF059669),
              onTap: () => showDialog(context: context, builder: (_) => const DailyProfitTableDialog()),
            ),
            _kpiTile(
              title: 'متأخرات على العملاء ⚠️',
              value: _fmtMoney(totalClientDebts),
              subtitle: 'مستحق للتحصيل حتى اليوم',
              icon: Icons.hourglass_top_rounded,
              color: totalClientDebts > 0 ? const Color(0xFFDC2626) : const Color(0xFF059669),
              onTap: () => setState(() => _selectedPanelTab = 1),
            ),
            _kpiTile(
              title: 'مستحق وسلف التمريض 👩‍⚕️',
              value: _fmtMoney(totalUnpaidNurses),
              subtitle: 'سلف قائمة: ${_fmtMoney(activeNurseAdvances)}',
              icon: Icons.medical_services_rounded,
              color: const Color(0xFFD97706),
              onTap: () => setState(() => _selectedPanelTab = 2),
            ),
            _kpiTile(
              title: 'الاحتياطي وقرض شيماء 🛡️',
              value: _fmtMoney(cashReserve),
              subtitle: 'أصل ${_fmtMoney(provider.effectiveMandatoryReserve)} • قروض الشركاء ${_fmtMoney(capitalLoan)}',
              icon: Icons.shield_rounded,
              color: const Color(0xFF7C3AED),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PartnerSettlementScreen())),
            ),
            _kpiTile(
              title: 'الربح القابل للتوزيع ✨',
              value: _fmtMoney(distributableCash),
              subtitle: 'قبل الخصم ${_fmtMoney(provider.distributableProfitBreakdown['grossBeforeDeductions'] ?? 0)} • اضغط للتفصيل',
              icon: Icons.pie_chart_rounded,
              color: distributableCash >= 0 ? const Color(0xFF047857) : const Color(0xFFB91C1C),
              onTap: () => showDialog(context: context, builder: (_) => const DistributableProfitDialog()),
            ),
            _kpiTile(
              title: 'مديونية مصاريف التأسيس 🏛️',
              value: _fmtMoney(estDebtRemaining),
              subtitle: 'شيماء ${_fmtMoney(provider.establishmentDebt.remainingFor('shimaa'))} • زيزو ${_fmtMoney(provider.establishmentDebt.remainingFor('zezo'))}',
              icon: Icons.account_balance_rounded,
              color: const Color(0xFF0A2540),
              onTap: () => showDialog(context: context, builder: (_) => const EstablishmentDebtDialog()),
            ),
          ],
        );
      },
    );
  }

  Widget _kpiTile({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 15, color: color),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w900, color: color, height: 1.15),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              subtitle,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.8, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // 3. Unified Tabbed Analytics & Live Editable Transactions Panel
  // =========================================================================
  Widget _buildUnifiedAnalyticsPanel({
    required BuildContext context,
    required AppProvider provider,
    required List<ClientModel> recurringClients,
    required Map<String, ServiceDayModel> todayEffectiveByClient,
    required Map<String, ServiceDayModel> todayExplicitByClient,
    required DateTime todayNorm,
    required bool isMobile,
    required bool canEdit,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean 4-Tab Bar
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _panelTabButton(0, '💸 جميع المعاملات (${provider.payments.length + provider.expenses.length})'),
                  const SizedBox(width: 6),
                  _panelTabButton(1, '👥 كشف موقف العملاء (${recurringClients.length})'),
                  const SizedBox(width: 6),
                  _panelTabButton(2, '👩‍⚕️ حسابات وسلف التمريض'),
                  const SizedBox(width: 6),
                  _panelTabButton(3, '📊 الحركة اليومية والشهرية والتوزيع'),
                ],
              ),
            ),
          ),

          // Active Tab Body
          Padding(
            padding: EdgeInsets.all(isMobile ? 10 : 14),
            child: _selectedPanelTab == 0
                ? _buildTransactionsTab(context, provider, isMobile, canEdit)
                : _selectedPanelTab == 1
                    ? _buildClientsStatusTab(
                        context,
                        provider,
                        recurringClients,
                        todayEffectiveByClient,
                        todayExplicitByClient,
                        todayNorm,
                        isMobile,
                        canEdit,
                      )
                    : _selectedPanelTab == 2
                        ? _buildNursesAccountsTab(context, provider, isMobile, canEdit)
                        : _buildMonthlyAnalyticsAndDistributionTab(context, provider, isMobile),
          ),
        ],
      ),
    );
  }

  Widget _panelTabButton(int index, String label) {
    final active = _selectedPanelTab == index;
    return InkWell(
      onTap: () => setState(() => _selectedPanelTab = index),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0A2540) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? const Color(0xFF0A2540) : const Color(0xFFCBD5E1)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 0: All Transactions (Live Search, Filter, Running Balance, Edit/Delete)
  // -------------------------------------------------------------------------
  Widget _buildTransactionsTab(BuildContext context, AppProvider provider, bool isMobile, bool canEdit) {
    final dateFmt = ArabicDateFmt.date;
    final double openingBase = _txChannelFilter == 'bank'
        ? provider.bankOpeningBalance
        : _txChannelFilter == 'wallet'
            ? provider.walletOpeningBalance
            : _txChannelFilter == 'cash'
                ? provider.cashOpeningBalance
                : (provider.bankOpeningBalance + provider.walletOpeningBalance + provider.cashOpeningBalance);

    final List<_DashTxItem> allEntries = [];
    for (final p in provider.payments) {
      if (_txChannelFilter != 'all' && p.paymentChannel != _txChannelFilter) continue;
      final isRefund = p.amount < 0;
      allEntries.add(_DashTxItem(
        id: p.id,
        isIncome: !isRefund,
        title: isRefund ? 'رد رصيد للعميل: ${p.clientName}' : 'تحصيل عميل: ${p.clientName}',
        badge: isRefund ? 'رد رصيد (−)' : 'وارد (+)',
        amount: p.amount.abs(),
        date: p.paymentDate,
        createdAt: p.createdAt,
        channel: p.paymentChannel,
        notes: p.notes,
        payment: p,
      ));
    }
    for (final e in provider.expenses) {
      if (_txChannelFilter != 'all' && e.paymentChannel != _txChannelFilter) continue;
      allEntries.add(_DashTxItem(
        id: e.id,
        isIncome: false,
        title: e.title,
        badge: e.categoryArabic,
        amount: e.amount,
        date: e.expenseDate,
        createdAt: e.createdAt,
        channel: e.paymentChannel,
        notes: e.notes,
        expense: e,
      ));
    }

    allEntries.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      return cmp != 0 ? cmp : a.createdAt.compareTo(b.createdAt);
    });
    double running = openingBase;
    for (final item in allEntries) {
      running += item.isIncome ? item.amount : -item.amount;
      item.balanceAfter = running;
    }

    final q = _txSearchQuery.trim().toLowerCase();
    final filtered = allEntries.reversed.where((item) {
      if (_txTypeFilter == 'in' && !item.isIncome) return false;
      if (_txTypeFilter == 'out' && item.isIncome) return false;
      if (q.isNotEmpty) {
        final hay = '${item.title} ${item.badge} ${item.notes}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter & Action Bar
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _miniFilterChip('الكل', _txChannelFilter == 'all', () => setState(() => _txChannelFilter = 'all')),
            _miniFilterChip('🏦 بنك', _txChannelFilter == 'bank', () => setState(() => _txChannelFilter = 'bank')),
            _miniFilterChip('📱 محفظة', _txChannelFilter == 'wallet', () => setState(() => _txChannelFilter = 'wallet')),
            _miniFilterChip('💵 كاش', _txChannelFilter == 'cash', () => setState(() => _txChannelFilter = 'cash')),
            const SizedBox(width: 6),
            _miniFilterChip('وارد +', _txTypeFilter == 'in', () => setState(() => _txTypeFilter = _txTypeFilter == 'in' ? 'all' : 'in'), activeColor: const Color(0xFF059669)),
            _miniFilterChip('منصرف −', _txTypeFilter == 'out', () => setState(() => _txTypeFilter = _txTypeFilter == 'out' ? 'all' : 'out'), activeColor: const Color(0xFFDC2626)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _txSearchCtrl,
                onChanged: (v) => setState(() => _txSearchQuery = v),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  hintText: 'ابحث في المعاملات بالاسم أو الملاحظة...',
                  hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: () => showDialog(context: context, builder: (_) => const TreasuryMovementsDialog()),
              icon: const Icon(Icons.open_in_full_rounded, size: 15),
              label: Text(isMobile ? 'الكشف' : 'الكشف الكامل والتعديل', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (filtered.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text('لا توجد معاملات مطابقة حالياً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
            ),
          )
        else
          ...filtered.take(25).map((item) {
            final accent = item.isIncome ? const Color(0xFF059669) : const Color(0xFFDC2626);
            final chLabel = item.channel == 'bank' ? '🏦 بنك' : (item.channel == 'wallet' ? '📱 محفظة' : '💵 كاش');
            return Container(
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFBFD),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: accent.withValues(alpha: 0.12),
                    child: Icon(item.isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, color: accent, size: 16),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            Text(item.badge, style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: accent)),
                            Text('• $chLabel', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                            Text('• ${dateFmt.format(item.date)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                          ],
                        ),
                        if (item.notes.isNotEmpty)
                          Text(item.notes, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${item.isIncome ? "+" : "-"}${_fmtMoney(item.amount)}',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: accent),
                      ),
                      Text(
                        'الرصيد: ${_fmtMoney(item.balanceAfter)}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.8, fontWeight: FontWeight.bold, color: Color(0xFF0A2540)),
                      ),
                    ],
                  ),
                  if (canEdit) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      icon: const Icon(Icons.edit_rounded, size: 17, color: Color(0xFF0F766E)),
                      tooltip: 'تعديل الحركة',
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => TreasuryMovementsDialog(initialChannel: _txChannelFilter),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // TAB 1: Clients Status Sheet (كشف موقف العملاء + تعديل الوردية + تحصيل فوري)
  // -------------------------------------------------------------------------
  Widget _buildClientsStatusTab(
    BuildContext context,
    AppProvider provider,
    List<ClientModel> recurringClients,
    Map<String, ServiceDayModel> todayEffectiveByClient,
    Map<String, ServiceDayModel> todayExplicitByClient,
    DateTime todayNorm,
    bool isMobile,
    bool canEdit,
  ) {
    final rawDisplayClients = _showInactiveClients
        ? provider.clients.where((c) => c.id != 'cli_quick_visit').toList()
        : recurringClients;
    final displayClients = rawDisplayClients.where((c) {
      if (_clientsTabSearchQuery.trim().isEmpty) return true;
      final assignedCg = (c.nurseAssigned ?? '').isNotEmpty
          ? provider.findCaregiverByName(c.nurseAssigned!)
          : null;
      return matchesClientQuery(
        query: _clientsTabSearchQuery,
        client: c,
        assignedCaregiver: assignedCg,
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            onChanged: (v) => setState(() => _clientsTabSearchQuery = v),
            decoration: InputDecoration(
              hintText: 'بحث باسم العميل / رقم التليفون / العنوان / اسم أو قومي الممرض...',
              hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF0F766E)),
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            const Text(
              'ورديات الحالات النشطة مؤكدة تلقائياً — اضغط «وضع الحالة» لتعديل التشغيل/الوقف بأثر رجعي.',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
            ),
            FilterChip(
              label: Text(
                _showInactiveClients ? 'إخفاء غير النشطين' : 'عرض المتوقفين/غير النشطين',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold),
              ),
              selected: _showInactiveClients,
              onSelected: (v) => setState(() => _showInactiveClients = v),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (displayClients.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('لا توجد حالات مطابقة حالياً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
          ),
        ...displayClients.map((client) {
          final effShift = todayEffectiveByClient[client.id];
          final expShift = todayExplicitByClient[client.id];
          final isDayOff = expShift != null && expShift.shiftType == 'day_off';
          final isScheduledToday = effShift != null;
          final isActive = client.status == 'active';
          final balance = provider.getClientBalance(client);
          final isDebt = balance < 0;
          final isPrepaid = balance > 0;
          final dailyMargin = client.dailyPrice - client.nurseDailyPrice;

          final String statusBadge;
          final Color statusBg;
          final Color statusFg;
          if (!isActive) {
            statusBadge = client.statusArabic;
            statusBg = const Color(0xFFFEE2E2);
            statusFg = const Color(0xFFB91C1C);
          } else if (isDayOff) {
            statusBadge = 'إجازة اليوم (0 ج)';
            statusBg = const Color(0xFFF1F5F9);
            statusFg = const Color(0xFF475569);
          } else if (!isScheduledToday) {
            statusBadge = 'يوم راحة مجدول';
            statusBg = const Color(0xFFF1F5F9);
            statusFg = const Color(0xFF475569);
          } else {
            statusBadge = 'وردية اليوم مؤكدة ✓';
            statusBg = const Color(0xFFDCFCE7);
            statusFg = const Color(0xFF166534);
          }

          return InkWell(
            onTap: () => showDialog(
              context: context,
              builder: (_) => ClientMatrixLedgerDialog(clientId: client.id),
            ),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isActive ? const Color(0xFFFAFBFD) : const Color(0xFFFFF5F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: isDebt ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(client.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(6)),
                              child: Text(statusBadge, style: TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: statusFg)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isDebt ? const Color(0xFFFEE2E2) : (isPrepaid ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isDebt
                              ? 'عليه للشركة: ${_fmtMoney(balance.abs())}'
                              : (isPrepaid ? 'له رصيد مقدم: ${_fmtMoney(balance)}' : 'خالص (0 ج)'),
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: isDebt ? const Color(0xFFDC2626) : (isPrepaid ? const Color(0xFF047857) : const Color(0xFF475569)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'الممرض: ${(effShift?.nurseName.isNotEmpty == true) ? effShift!.nurseName : (client.nurseAssigned ?? "غير محدد")} • عميل ${client.dailyPrice.toStringAsFixed(0)} / تمريض ${client.nurseDailyPrice.toStringAsFixed(0)} • ربح ${dailyMargin.toStringAsFixed(0)} ج/يوم',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (canEdit || provider.canEditClient || provider.canStartService)
                        _smallActionBtn(
                          label: '⚙️ وضع الحالة/التواريخ',
                          color: const Color(0xFF0A2540),
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => ClientStatusDatesDialog(client: client),
                          ),
                        ),
                      if (canEdit || provider.canRecordPayment)
                        _smallActionBtn(
                          label: '💰 تحصيل',
                          color: const Color(0xFF059669),
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => QuickExcelTransactionDialog(
                              initialType: 'client_payment',
                              preSelectedClientId: client.id,
                            ),
                          ),
                        ),
                      if (isActive && (canEdit || provider.canDistributeShifts)) ...[
                        _smallActionBtn(
                          label: '✏️ تغيير وردية',
                          color: const Color(0xFF0F766E),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => ShiftDistributionScreen(initialClientId: client.id)),
                          ),
                        ),
                        _smallActionBtn(
                          label: isDayOff ? 'استعادة اليوم' : 'إجازة اليوم',
                          color: isDayOff ? const Color(0xFF047857) : const Color(0xFF64748B),
                          onTap: () => _toggleDayOffToday(context, provider, client, todayNorm, isDayOff),
                        ),
                      ],
                      _smallActionBtn(
                        label: '💬 واتساب',
                        color: const Color(0xFF15803D),
                        onTap: () => WhatsAppService.shareAccountStatement(
                          context: context,
                          phone: client.phone,
                          clientName: client.name,
                          serviceType: client.serviceType,
                          dailyPrice: client.dailyPrice,
                          daysCount: provider.getClientServedDaysCount(client),
                          totalDue: provider.getClientAccruedCost(client),
                          totalPaid: provider.getClientTotalPaid(client.id),
                          remainingBalance: balance,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // TAB 2: Caregivers Accounts & Advances (حسابات وسلف التمريض مع صرف بخصم سلفة)
  // -------------------------------------------------------------------------
  Widget _buildNursesAccountsTab(BuildContext context, AppProvider provider, bool isMobile, bool canEdit) {
    final rawSet = <String>{
      ...provider.recurringActiveClients.map((c) => (c.nurseAssigned ?? '').trim()).where((n) => n.isNotEmpty && n != 'متغير'),
      ...provider.caregivers.where((cg) => cg.openingBalance > 0).map((cg) => cg.name.trim()),
      ...provider.nurseTransactions.map((t) => t.nurseName.trim()),
    };
    // Deduplicate canonically so the same nurse NEVER appears twice (e.g. 'نهى' + 'نهى احمد شوقي...')!
    final List<String> dedupedNames = [];
    for (final raw in rawSet) {
      final canon = provider.getCanonicalNurseName(raw);
      if (!dedupedNames.any((e) => provider.isNurseNameMatch(e, canon))) {
        dedupedNames.add(canon);
      }
    }
    final nurseNames = dedupedNames.where((name) {
      if (_nursesTabSearchQuery.trim().isEmpty) return true;
      final cg = provider.findCaregiverByName(name);
      final activeCase = provider.getCaregiverCurrentCase(name);
      return matchesCaregiverQuery(
        query: _nursesTabSearchQuery,
        nurseName: name,
        caregiver: cg,
        activeClientName: activeCase,
      );
    }).toList()
      ..sort((a, b) => provider.getNurseElapsedRemainingBalance(b).compareTo(provider.getNurseElapsedRemainingBalance(a)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            onChanged: (v) => setState(() => _nursesTabSearchQuery = v),
            decoration: InputDecoration(
              hintText: 'بحث باسم الممرض / رقم التليفون / الرقم القومي / الكود / الحالة...',
              hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              prefixIcon: const Icon(Icons.person_search_rounded, size: 20, color: Color(0xFF0F766E)),
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
          ),
        ),
        if (nurseNames.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: Text('لا توجد حسابات تمريض مطابقة للبحث حالياً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
          )
        else
          ...nurseNames.map((name) {
            final earned = provider.getNurseElapsedEarned(name);
            final advances = provider.getNurseTotalAdvances(name);
            final payouts = provider.getNurseTotalPayouts(name);
            final netDue = provider.getNurseElapsedRemainingBalance(name);
            final negLabel = advances > 0
                ? 'عليه سلف: ${_fmtMoney(netDue.abs())}'
                : 'منصرف بالزيادة: ${_fmtMoney(netDue.abs())}';

            return InkWell(
              onTap: () => showDialog(
                context: context,
                builder: (_) => CaregiverMatrixLedgerDialog(nurseName: name),
              ),
              borderRadius: BorderRadius.circular(12),
              child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFBFD),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 15,
                        backgroundColor: Color(0xFFCCFBF1),
                        child: Icon(Icons.medical_services_rounded, color: Color(0xFF0F766E), size: 16),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), decoration: TextDecoration.underline)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: netDue > 0.01
                              ? const Color(0xFFFEF3C7)
                              : (netDue < -0.01 ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          netDue > 0.01
                              ? 'له طرفنا: ${_fmtMoney(netDue)}'
                              : (netDue < -0.01 ? negLabel : 'حسابه خالص (0 ج)'),
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: netDue > 0.01
                                ? const Color(0xFFB45309)
                                : (netDue < -0.01 ? const Color(0xFFDC2626) : const Color(0xFF15803D)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text('أجر شغله: ${_fmtMoney(earned)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                      Text('سلف عليه: ${_fmtMoney(advances)}', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: advances > 0 ? const Color(0xFFD97706) : const Color(0xFF64748B))),
                      Text('تم صرفه له: ${_fmtMoney(payouts)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                    ],
                  ),
                  if (canEdit || provider.canRecordExpense) ...[
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (provider.findCaregiverByName(name) != null)
                          _smallActionBtn(
                            label: '⚙️ وضع الممرض/التواريخ',
                            color: const Color(0xFF0A2540),
                            onTap: () {
                              final cg = provider.findCaregiverByName(name);
                              if (cg != null) {
                                showDialog(
                                  context: context,
                                  builder: (_) => CaregiverStatusDatesDialog(caregiver: cg),
                                );
                              }
                            },
                          ),
                        _smallActionBtn(
                          label: '💸 صرف حساب (مع خصم سلفة)',
                          color: const Color(0xFF0F766E),
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => QuickExcelTransactionDialog(
                              initialType: 'nurse_payout',
                              preSelectedNurseName: name,
                            ),
                          ),
                        ),
                        _smallActionBtn(
                          label: '💵 تسجيل سلفة',
                          color: const Color(0xFFD97706),
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => QuickExcelTransactionDialog(
                              initialType: 'nurse_advance',
                              preSelectedNurseName: name,
                            ),
                          ),
                        ),
                      ],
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

  // -------------------------------------------------------------------------
  // TAB 3: Daily & Monthly Cashflow Table + Profit Distribution Preview
  // -------------------------------------------------------------------------
  Widget _buildMonthlyAnalyticsAndDistributionTab(BuildContext context, AppProvider provider, bool isMobile) {
    final mStart = DateTime(_selectedAnalyticsMonth.year, _selectedAnalyticsMonth.month, 1);
    final daysInMonth = DateTime(mStart.year, mStart.month + 1, 0).day;
    final monthLabel = DateFormat('MMMM yyyy', 'ar').format(mStart);

    // Balance right before the selected month
    final double openingAll = provider.bankOpeningBalance + provider.walletOpeningBalance + provider.cashOpeningBalance;
    double balanceBeforeMonth = openingAll;
    for (final p in provider.payments) {
      final d = p.paymentDate.toLocal();
      if (DateTime(d.year, d.month, d.day).isBefore(mStart)) {
        balanceBeforeMonth += p.amount;
      }
    }
    for (final e in provider.expenses) {
      final d = e.expenseDate.toLocal();
      if (DateTime(d.year, d.month, d.day).isBefore(mStart)) {
        balanceBeforeMonth -= e.amount;
      }
    }

    // Build day-by-day rows for the month (only showing days with activity + today, with option for full summary)
    double running = balanceBeforeMonth;
    double monthIn = 0;
    double monthOut = 0;
    final List<Map<String, dynamic>> dayRows = [];
    final now = DateTime.now();

    for (int day = 1; day <= daysInMonth; day++) {
      final cur = DateTime(mStart.year, mStart.month, day);
      final dayIn = provider.payments.where((p) {
        final d = p.paymentDate.toLocal();
        return d.year == cur.year && d.month == cur.month && d.day == cur.day;
      }).fold(0.0, (s, p) => s + p.amount);

      final dayExps = provider.expenses.where((e) {
        final d = e.expenseDate.toLocal();
        return d.year == cur.year && d.month == cur.month && d.day == cur.day;
      }).toList();

      final nursePay = dayExps.where((e) => e.category == 'nurse_dues' || e.category == 'nurse_salary').fold(0.0, (s, e) => s + e.amount);
      final nurseAdv = dayExps.where((e) => e.category == 'nurse_advance' || e.category == 'advances').fold(0.0, (s, e) => s + e.amount);
      final partnerOut = dayExps.where((e) => e.category == 'partner_loan' || e.category == 'partner_settlement').fold(0.0, (s, e) => s + e.amount);
      final otherExp = dayExps.where((e) => !{'nurse_dues', 'nurse_salary', 'nurse_advance', 'advances', 'partner_loan', 'partner_settlement'}.contains(e.category)).fold(0.0, (s, e) => s + e.amount);
      final dayOut = nursePay + nurseAdv + partnerOut + otherExp;

      running += (dayIn - dayOut);
      monthIn += dayIn;
      monthOut += dayOut;

      final isToday = cur.year == now.year && cur.month == now.month && cur.day == now.day;
      if (dayIn > 0 || dayOut > 0 || isToday) {
        dayRows.add({
          'date': cur,
          'in': dayIn,
          'nursePay': nursePay,
          'nurseAdv': nurseAdv,
          'partnerOut': partnerOut,
          'otherExp': otherExp,
          'out': dayOut,
          'net': dayIn - dayOut,
          'balance': running,
          'isToday': isToday,
        });
      }
    }

    // Preview Cycle 23 Distribution with 80/20 minimum guarantee
    final cycleCalc = provider.calculateCycle23Settlement(
      settlementDate: DateTime(now.year, now.month, 23),
      customNetProfit: provider.totalDistributableTreasuryCash > 0 ? provider.totalDistributableTreasuryCash : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Month Switcher
        Row(
          children: [
            const Icon(Icons.calendar_month_rounded, color: Color(0xFF0A2540), size: 18),
            const SizedBox(width: 6),
            Text('الحركة اليومية لشهر $monthLabel', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w800)),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => setState(() => _selectedAnalyticsMonth = DateTime(mStart.year, mStart.month - 1, 1)),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => setState(() => _selectedAnalyticsMonth = DateTime(mStart.year, mStart.month + 1, 1)),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text('وارد الشهر: +${_fmtMoney(monthIn)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
              Text('منصرف الشهر: -${_fmtMoney(monthOut)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFDC2626))),
              Text('صافي الشهر: ${_fmtMoney(monthIn - monthOut)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0A2540))),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Scrollable Day-by-Day Table
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
            columnSpacing: 16,
            dataRowMinHeight: 34,
            dataRowMaxHeight: 40,
            columns: const [
              DataColumn(label: Text('اليوم', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800))),
              DataColumn(label: Text('الوارد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF059669)))),
              DataColumn(label: Text('تمريض', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800))),
              DataColumn(label: Text('سلف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800))),
              DataColumn(label: Text('شركاء/مصاريف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800))),
              DataColumn(label: Text('الصافي', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800))),
              DataColumn(label: Text('الرصيد آخر اليوم', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0A2540)))),
            ],
            rows: dayRows.map((r) {
              final d = r['date'] as DateTime;
              final isToday = r['isToday'] as bool;
              return DataRow(
                color: isToday ? WidgetStateProperty.all(const Color(0xFFECFDF5)) : null,
                cells: [
                  DataCell(Text('${ArabicDateFmt.shortDate.format(d)}${isToday ? " (اليوم)" : ""}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))),
                  DataCell(Text(_fmtMoney(r['in'] as double), style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF059669)))),
                  DataCell(Text(_fmtMoney(r['nursePay'] as double), style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))),
                  DataCell(Text(_fmtMoney(r['nurseAdv'] as double), style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))),
                  DataCell(Text(_fmtMoney((r['partnerOut'] as double) + (r['otherExp'] as double)), style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))),
                  DataCell(Text(_fmtMoney(r['net'] as double), style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800, color: (r['net'] as double) >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626)))),
                  DataCell(Text(_fmtMoney(r['balance'] as double), style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF0A2540)))),
                ],
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),

        // Partner Distribution Quick Preview Card (Excel rules: 40/40/20 + 6,000 min 80/20 + Establishment Debt)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.pie_chart_rounded, color: Color(0xFF0A2540), size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'معاينة توزيع الأرباح (دورة 23 • نسب ${provider.financialSettings.wahdanSharePct.toStringAsFixed(0)}% / ${provider.financialSettings.shimaaSharePct.toStringAsFixed(0)}% / ${provider.financialSettings.zezoSharePct.toStringAsFixed(0)}%)',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0A2540)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  Text('م. محمد وهدان: ${_fmtMoney((cycleCalc['wahdanNet'] as num?)?.toDouble() ?? 0)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A))),
                  Text('أ/ شيماء: ${_fmtMoney((cycleCalc['shimaaNet'] as num?)?.toDouble() ?? 0)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF7C3AED))),
                  Text('أ/ محمد عبدالعزيز: ${_fmtMoney((cycleCalc['zezoNet'] as num?)?.toDouble() ?? 0)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF0F766E))),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PartnerSettlementScreen())),
                    icon: const Icon(Icons.calculate_rounded, size: 16),
                    label: const Text('فتح شاشة توزيع الأرباح (23)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540), foregroundColor: Colors.white),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const EstablishmentDebtDialog()),
                    icon: const Icon(Icons.account_balance_rounded, size: 16),
                    label: Text('مديونية التأسيس (${_fmtMoney(provider.establishmentDebt.totalRemaining)})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // 4. Compact Tools Strip
  // =========================================================================
  Widget _buildCompactToolsBar(BuildContext context, AppProvider provider) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _toolPill(Icons.edit_calendar_rounded, 'دفتر الورديات', const Color(0xFF0F766E),
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShiftDistributionScreen()))),
          _toolPill(Icons.badge_rounded, 'سجل الكوادر (${provider.caregivers.length})', const Color(0xFF7C3AED),
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaregiversScreen()))),
          _toolPill(Icons.calendar_view_week_rounded, 'تقفيل الأسبوع (الخميس)', const Color(0xFF9A7444),
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly')))),
          _toolPill(Icons.campaign_rounded, 'عروض الحالات (${provider.openCaseOffersCount})', const Color(0xFF2563EB),
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaseOffersScreen()))),
          _toolPill(Icons.sensors_rounded, 'المتواجدون (${provider.onlineCaregiversCount})', const Color(0xFF059669),
              () => showDialog(context: context, builder: (_) => const LivePresenceDialog())),
          _toolPill(Icons.radar_rounded, 'رادار الأمان', const Color(0xFFDC2626),
              () => showDialog(context: context, builder: (_) => const LeakageRadarDialog())),
          _toolPill(Icons.forum_rounded, 'غرفة الشات', const Color(0xFF475569),
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeamChatScreen()))),
        ],
      ),
    );
  }

  Widget _toolPill(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _miniFilterChip(String label, bool active, VoidCallback onTap, {Color activeColor = const Color(0xFF0A2540)}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? activeColor : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: active ? Colors.white : const Color(0xFF334155)),
        ),
      ),
    );
  }

  Widget _smallActionBtn({required String label, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
      ),
    );
  }

  void _toggleDayOffToday(
    BuildContext context,
    AppProvider provider,
    ClientModel client,
    DateTime todayNorm,
    bool isCurrentlyDayOff,
  ) {
    final todayStr = ArabicDateFmt.date.format(todayNorm);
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
                ? 'هل تريد إلغاء إجازة اليوم ($todayStr) لحالة «${client.name}» وإعادة احتساب الوردية تلقائياً؟'
                : 'هل لم تعمل وردية اليوم ($todayStr) لحالة «${client.name}»؟ سيتم استبعاد اليوم من حساب العميل والممرض (0 ج.م).',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                if (isCurrentlyDayOff) {
                  await provider.revertShiftToContractDefault(clientId: client.id, date: todayNorm);
                } else {
                  await provider.markClientDayOff(clientId: client.id, date: todayNorm, notes: 'إجازة مسجلة من لوحة القيادة');
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: isCurrentlyDayOff ? const Color(0xFF059669) : const Color(0xFF475569), foregroundColor: Colors.white),
              child: Text(isCurrentlyDayOff ? 'استعادة الوردية' : 'تأكيد الإجازة', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeakageRadarAlertBanner(BuildContext context, AppProvider provider) {
    final count = provider.activeLeakageAlerts.length;
    final firstAlert = provider.activeLeakageAlerts.first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFDC2626), Color(0xFF991B1B)]),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.radar_rounded, color: Colors.white, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('رادار الأمان: اشتباه تسريب حالة ($count)', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white)),
                Text('تواجد (${firstAlert.nurseName}) بالقرب من (${firstAlert.clientName}) — ${firstAlert.distanceMeters.toStringAsFixed(0)} متر', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => showDialog(context: context, builder: (_) => const LeakageRadarDialog()),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF991B1B)),
            child: const Text('فتح الرادار', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class _DashTxItem {
  final String id;
  final bool isIncome;
  final String title;
  final String badge;
  final double amount;
  final DateTime date;
  final DateTime createdAt;
  final String channel;
  final String notes;
  final PaymentModel? payment;
  final ExpenseModel? expense;
  double balanceAfter = 0.0;

  _DashTxItem({
    required this.id,
    required this.isIncome,
    required this.title,
    required this.badge,
    required this.amount,
    required this.date,
    required this.createdAt,
    required this.channel,
    required this.notes,
    this.payment,
    this.expense,
  });
}
