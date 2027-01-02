import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../screens/caregivers_screen.dart';
import '../screens/case_offers_screen.dart';
import '../screens/client_detail_screen.dart';
import '../screens/clients_list_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/expenses_screen.dart';
import '../screens/financial_reports_screen.dart';
import '../screens/nurse_accounts_screen.dart';
import '../screens/partner_settlement_screen.dart';
import '../screens/revenues_screen.dart';
import '../screens/shift_distribution_screen.dart';
import '../screens/team_chat_screen.dart';
import '../screens/users_permissions_screen.dart';
import '../theme/app_theme.dart';
import '../services/sound_service.dart';
import '../services/location_service.dart';
import 'add_edit_client_dialog.dart';
import 'caregiver_matrix_ledger_dialog.dart';
import 'client_matrix_ledger_dialog.dart';
import 'client_status_dates_dialog.dart';
import 'daily_profit_table_dialog.dart';
import 'daily_reconciliation_dialog.dart';
import 'distributable_profit_dialog.dart';
import 'expense_dialog.dart';
import 'leakage_radar_dialog.dart';
import 'manual_adjust_caregiver_balance_dialog.dart';
import 'quick_excel_transaction_dialog.dart';
import 'treasury_movements_dialog.dart';
import 'whatsapp_groups_dialog.dart';
import 'daily_summary_dialog.dart';
import 'financial_control_panel_dialog.dart';
import 'dues_requests_dialog.dart';
import 'smart_user_guide_dialog.dart';
import 'send_dispatch_dialog.dart';
import 'searchable_entity_picker.dart';
import '../utils/arabic_date_format.dart';

/// وحدة تحكم تتيح للشريط الجانبي في HomeScreen فتح أي قسم كشباك يملأ الشاشة بالكامل
class DesktopWindowsController extends ChangeNotifier {
  void Function(String kind, {String? entityId, String? title})? _opener;

  void attach(void Function(String kind, {String? entityId, String? title}) opener) {
    _opener = opener;
  }

  void detach() {
    _opener = null;
  }

  void open(String kind, {String? entityId, String? title}) {
    _opener?.call(kind, entityId: entityId, title: title);
  }
}

class _OpenWindowTab {
  final String id;
  final String kind;
  final String? entityId;
  final String title;
  final IconData icon;
  final Color accent;

  _OpenWindowTab({
    required this.id,
    required this.kind,
    this.entityId,
    required this.title,
    required this.icon,
    required this.accent,
  });
}

/// نظام النوافذ الكاملة (Full-Screen Multi-Window Workspace):
/// - الواجهة الرئيسية (سطح المكتب): تعرض كروت النتائج الحية وكل شبابيك النظام الرئيسية بوضوح كامل.
/// - بمجرد فتح أي شباك (أو شباك فرعي جوه شباك): يأخذ الشباك 100% من كامل الشاشة بالكامل (من أول الشاشة لآخرها)
///   مع شريط علوي رفيع واحد فقط للتنقل بضغطة واحدة بين الشبابيك المفتوحة والرجوع لكروت النتائج الرئيسية!
class DesktopWindowsWorkspace extends StatefulWidget {
  final DesktopWindowsController controller;
  final VoidCallback onSwitchToClassic;
  final ValueChanged<bool> onFullScreenWindowChanged;

  const DesktopWindowsWorkspace({
    super.key,
    required this.controller,
    required this.onSwitchToClassic,
    required this.onFullScreenWindowChanged,
  });

  @override
  State<DesktopWindowsWorkspace> createState() => _DesktopWindowsWorkspaceState();
}

class _DesktopWindowsWorkspaceState extends State<DesktopWindowsWorkspace> {
  final List<_OpenWindowTab> _tabs = [];
  String? _activeTabId; // null => شاشة كروت النتائج الرئيسية، non-null => شباك يغطي 100% من كامل الشاشة!

  String _clientsSearch = '';
  bool _clientsActiveOnly = true;
  String _nursesSearch = '';

  final _moneyFmt = NumberFormat('#,##0', 'en_US');
  String _fmtMoney(double v) => '${_moneyFmt.format(v.round())} ج.م';

  @override
  void initState() {
    super.initState();
    widget.controller.attach(_openWindow);
  }

  @override
  void dispose() {
    widget.controller.detach();
    super.dispose();
  }

  void _notifyParentFullScreen() {
    final active = _activeTabId != null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onFullScreenWindowChanged(active);
      }
    });
  }

  void _openWindow(String kind, {String? entityId, String? title}) {
    final tabId = entityId != null && entityId.isNotEmpty ? '${kind}_$entityId' : kind;
    final existingIdx = _tabs.indexWhere((t) => t.id == tabId);
    if (existingIdx != -1) {
      setState(() => _activeTabId = tabId);
      _notifyParentFullScreen();
      return;
    }

    final meta = _tabMeta(kind, customTitle: title);
    setState(() {
      _tabs.add(_OpenWindowTab(
        id: tabId,
        kind: kind,
        entityId: entityId,
        title: meta.title,
        icon: meta.icon,
        accent: meta.accent,
      ));
      _activeTabId = tabId;
    });
    _notifyParentFullScreen();
  }

  void _showHomeCards() {
    setState(() => _activeTabId = null);
    _notifyParentFullScreen();
  }

  void _closeTab(String id) {
    final idx = _tabs.indexWhere((t) => t.id == id);
    if (idx == -1) return;
    setState(() {
      _tabs.removeAt(idx);
      if (_activeTabId == id) {
        if (_tabs.isEmpty) {
          _activeTabId = null;
        } else {
          final nextIdx = (idx - 1).clamp(0, _tabs.length - 1);
          _activeTabId = _tabs[nextIdx].id;
        }
      }
    });
    _notifyParentFullScreen();
  }

  ({String title, IconData icon, Color accent}) _tabMeta(String kind, {String? customTitle}) {
    switch (kind) {
      case 'clients':
        return (title: 'الحالات النشطة والعملاء', icon: Icons.people_alt_rounded, accent: const Color(0xFF0F766E));
      case 'client_detail':
        return (title: customTitle ?? 'ملف الحالة', icon: Icons.person_pin_rounded, accent: const Color(0xFF1D4ED8));
      case 'client_payment':
        return (title: customTitle ?? 'تسجيل دفعة تحصيل', icon: Icons.payments_rounded, accent: const Color(0xFF059669));
      case 'client_full':
        return (title: customTitle ?? 'الملف التفصيلي الكامل', icon: Icons.folder_shared_rounded, accent: const Color(0xFF0A2540));
      case 'nurses':
        return (title: 'حسابات الكوادر والتمريض', icon: Icons.medical_services_rounded, accent: const Color(0xFFD97706));
      case 'nurse_detail':
        return (title: customTitle ?? 'حساب مقدم الخدمة', icon: Icons.badge_rounded, accent: const Color(0xFFB45309));
      case 'nurse_payout':
        return (title: customTitle ?? 'صرف مستحقات / سلفة', icon: Icons.volunteer_activism_rounded, accent: const Color(0xFFEA580C));
      case 'treasury':
        return (title: 'الخزينة وحركة البنك والمطابقة', icon: Icons.account_balance_wallet_rounded, accent: const Color(0xFF0A2540));
      case 'profit':
        return (title: 'تقفيل يوم 23 وسلف الشركاء', icon: Icons.pie_chart_rounded, accent: const Color(0xFF6D28D9));
      case 'daily_profit':
        return (title: 'الربح اليومي والورديات المنفذة', icon: Icons.trending_up_rounded, accent: const Color(0xFF047857));
      case 'radar':
        return (title: 'رادار الحالات وإنذارات التسريب', icon: Icons.radar_rounded, accent: const Color(0xFFDC2626));
      case 'shifts':
        return (title: customTitle ?? 'دفتر توزيع الورديات اليومي', icon: Icons.edit_calendar_rounded, accent: const Color(0xFF0F766E));
      case 'nurse_accounts_full':
        return (title: 'شاشة حسابات التمريض الكاملة', icon: Icons.assignment_ind_rounded, accent: const Color(0xFFD97706));
      case 'clients_full':
        return (title: 'قائمة العملاء الكاملة', icon: Icons.groups_rounded, accent: const Color(0xFF0F766E));
      case 'caregivers_dir':
        return (title: 'سجل الكوادر ومقدمي الخدمة', icon: Icons.badge_outlined, accent: const Color(0xFF0284C7));
      case 'case_offers':
        return (title: 'جروب الفرص والحالات المتاحة', icon: Icons.campaign_rounded, accent: const Color(0xFF7C3AED));
      case 'team_chat':
        return (title: 'غرفة محادثة الإدارة', icon: Icons.forum_rounded, accent: const Color(0xFF0D9488));
      case 'revenues':
        return (title: 'الإيرادات والتحصيلات', icon: Icons.trending_up_rounded, accent: const Color(0xFF059669));
      case 'expenses':
        return (title: 'المصروفات والسلفيات', icon: Icons.receipt_long_rounded, accent: const Color(0xFFB91C1C));
      case 'reports':
        return (title: 'التقارير المالية والأرباح', icon: Icons.analytics_rounded, accent: const Color(0xFF1E3A8A));
      case 'permissions':
        return (title: 'إدارة المستخدمين والصلاحيات', icon: Icons.admin_panel_settings_rounded, accent: const Color(0xFF334155));
      case 'classic_dashboard':
        return (title: 'لوحة القيادة التفصيلية', icon: Icons.dashboard_rounded, accent: const Color(0xFF0A2540));
      default:
        return (title: customTitle ?? 'شباك', icon: Icons.window_rounded, accent: AppTheme.primary);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final activeIdx = _activeTabId == null ? -1 : _tabs.indexWhere((t) => t.id == _activeTabId);

    // =========================================================================
    // FULL-SCREEN WINDOW MODE: Active window takes 100% OF THE ENTIRE SCREEN!
    // =========================================================================
    if (activeIdx != -1) {
      final activeTab = _tabs[activeIdx];
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: const Color(0xFFF1F5F9),
          child: Column(
            children: [
              // ONE slim 40px top Windows/Browser-style Tab Bar (zero double headers!)
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFF0B192C),
                  border: Border(bottom: BorderSide(color: Color(0xFF1E3A5F), width: 1)),
                ),
                child: Row(
                  children: [
                    // Back to Home KPI Cards Desktop in 1 click (keeps open tabs alive!)
                    InkWell(
                      onTap: _showHomeCards,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00D09C),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.home_rounded, size: 15, color: Color(0xFF060B14)),
                            SizedBox(width: 5),
                            Text(
                              'الرئيسية (الكروت)',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF060B14)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(width: 1, height: 22, color: const Color(0xFF334155)),
                    const SizedBox(width: 6),

                    // All Open Full-Screen Window Tabs
                    Expanded(
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _tabs.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 5),
                        itemBuilder: (_, idx) {
                          final tab = _tabs[idx];
                          final isCurrent = tab.id == activeTab.id;
                          return Center(
                            child: InkWell(
                              onTap: () => setState(() => _activeTabId = tab.id),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isCurrent ? tab.accent : const Color(0xFF1E293B),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isCurrent ? Colors.white.withValues(alpha: 0.75) : const Color(0xFF334155),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(tab.icon, size: 13, color: Colors.white),
                                    const SizedBox(width: 5),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 190),
                                      child: Text(
                                        tab.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 11.5,
                                          fontWeight: isCurrent ? FontWeight.w900 : FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    InkWell(
                                      onTap: () => _closeTab(tab.id),
                                      child: const Icon(Icons.close_rounded, size: 14, color: Colors.white70),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Open Another Window Quick Menu
                    PopupMenuButton<String>(
                      tooltip: 'فتح شباك جديد بملء الشاشة',
                      onSelected: (kind) => _openWindow(kind),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'clients', child: Text('📁 الحالات النشطة والعملاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'nurses', child: Text('👩‍⚕️ حسابات الكوادر والتمريض', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'treasury', child: Text('🏦 الخزينة وحركة البنك والمطابقة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'shifts', child: Text('📅 دفتر توزيع الورديات اليومي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'profit', child: Text('📊 تقفيل يوم 23 وسلف الشركاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'daily_profit', child: Text('📈 جدول الربح اليومي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'radar', child: Text('📡 رادار الحالات والتسريب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'case_offers', child: Text('📢 جروب الفرص الجديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                        PopupMenuItem(value: 'reports', child: Text('📑 التقارير المالية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white30),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_rounded, size: 15, color: Colors.white),
                            SizedBox(width: 3),
                            Text('شباك جديد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Always-live Treasury mini-badge on far left
                    InkWell(
                      onTap: () => _openWindow('treasury'),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF065F46),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '🏦 ${_fmtMoney(provider.totalTreasuryBalance)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 100% FULL-SCREEN ACTIVE WINDOW BODY (edge-to-edge!)
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey('fullscreen_tab_${activeTab.id}'),
                  child: _buildWindowContent(context, provider, activeTab),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // =========================================================================
    // HOME DESKTOP MODE: Live Results KPI Cards + Full Windows Launcher Grid
    // =========================================================================
    final activeClientsCount = provider.activeClients.length;
    final radarAlerts = provider.activeLeakageAlertsCount;
    final currentCycleSummary = provider.getMonthlyNetProfitSummary();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          Expanded(
            child: Container(
              color: const Color(0xFFF1F5F9),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Top Quick Actions Row (wraps cleanly on smaller 1366px laptops so no button is ever clipped!)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.desktop_windows_rounded, color: Color(0xFF0A2540), size: 22),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'كروت النتائج الحية — اضغط أي كارت أو شباك لفتحه بملء الشاشة بالكامل:',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => showDialog(context: context, builder: (_) => const QuickExcelTransactionDialog()),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00A87E),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.bolt_rounded, size: 16),
                            label: const Text('تسجيل حركة سريعة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800)),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await provider.forcePullOverwriteLocalFromCloud();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('تم تحديث البيانات من السحابة بنجاح ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                    backgroundColor: Color(0xFF059669),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.cloud_download_rounded, size: 16),
                            label: const Text('سحب السحابة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 7 Large Live Results KPI Cards
                  GridView.count(
                    crossAxisCount: MediaQuery.of(context).size.width >= 1250
                        ? 4
                        : (MediaQuery.of(context).size.width >= 820 ? 2 : 1),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: MediaQuery.of(context).size.width >= 1250 ? 2.05 : 2.55,
                    children: [
                      _buildBigKpiCard(
                        icon: Icons.account_balance_wallet_rounded,
                        title: 'رصيد الخزينة والبنك',
                        value: _fmtMoney(provider.totalTreasuryBalance),
                        sub: 'بنك: ${_fmtMoney(provider.currentBankBalance)} • اضغط لفتح شباك الخزينة والمطابقة',
                        accent: const Color(0xFF0A2540),
                        onTap: () => _openWindow('treasury'),
                      ),
                      _buildBigKpiCard(
                        icon: Icons.people_alt_rounded,
                        title: 'الحالات النشطة والعملاء',
                        value: '$activeClientsCount حالة نشطة',
                        sub: 'إجمالي ${provider.clients.where((c) => c.id != 'cli_quick_visit').length} عميل • اضغط لاختيار حالة وإدخال بياناتها',
                        accent: const Color(0xFF0F766E),
                        onTap: () => _openWindow('clients'),
                      ),
                      _buildBigKpiCard(
                        icon: Icons.medical_services_rounded,
                        title: 'مستحقات الكوادر والتمريض',
                        value: _fmtMoney(provider.totalUnpaidCaregiverDues),
                        sub: '${provider.allNurseNames.length} ممرض/ة • اضغط لفتح شباك الكوادر والسلف',
                        accent: const Color(0xFFD97706),
                        onTap: () => _openWindow('nurses'),
                      ),
                      _buildBigKpiCard(
                        icon: Icons.trending_up_rounded,
                        title: 'الربح اليومي (جدول)',
                        value: _fmtMoney(provider.todayGrossProfit),
                        sub: '${provider.todayEffectiveShifts.length} وردية منفذة اليوم • اضغط للتفصيل',
                        accent: const Color(0xFF059669),
                        onTap: () => _openWindow('daily_profit'),
                      ),
                      _buildBigKpiCard(
                        icon: Icons.analytics_rounded,
                        title: 'صافي ربح الدورة الحالية (دورة 23)',
                        value: _fmtMoney(currentCycleSummary.netProfit),
                        sub: '${currentCycleSummary.shiftsCount} وردية فعلية بالدورة • التراكمي: ${_fmtMoney(provider.netAccruedProfit)}',
                        accent: const Color(0xFF047857),
                        onTap: () => _openWindow('reports'),
                      ),
                      _buildBigKpiCard(
                        icon: Icons.pie_chart_rounded,
                        title: 'الربح القابل للتوزيع (نقداً بالخزينة)',
                        value: _fmtMoney(provider.totalDistributableTreasuryCash),
                        sub: 'كاش حر بعد الاحتياطي وأمانات التمريض • تقفيل يوم 23',
                        accent: const Color(0xFF6D28D9),
                        onTap: () => _openWindow('profit'),
                      ),
                      _buildBigKpiCard(
                        icon: Icons.radar_rounded,
                        title: 'رادار الحالات والتسريب',
                        value: radarAlerts > 0 ? '$radarAlerts إنذار نشط!' : 'آمن 100% ✓',
                        sub: radarAlerts > 0 ? 'اضغط للمراجعة الفورية بالخريطة' : 'مراقبة GPS نشطة لحظياً لكل الحالات',
                        accent: radarAlerts > 0 ? const Color(0xFFDC2626) : const Color(0xFF047857),
                        highlight: radarAlerts > 0,
                        onTap: () => _openWindow('radar'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Quick Launcher Grid for All System Windows
                  const Text(
                    'شبابيك وأقسام النظام (كل شباك يفتح بملء الشاشة بالكامل):',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _buildModuleTile(Icons.edit_calendar_rounded, 'دفتر توزيع الورديات اليومي', const Color(0xFF0F766E), () => _openWindow('shifts')),
                      _buildModuleTile(Icons.badge_outlined, 'سجل الكوادر ومقدمي الخدمة', const Color(0xFF0284C7), () => _openWindow('caregivers_dir')),
                      _buildModuleTile(Icons.campaign_rounded, 'جروب الفرص الجديدة', const Color(0xFF7C3AED), () => _openWindow('case_offers')),
                      _buildModuleTile(Icons.forum_rounded, 'غرفة محادثة الإدارة', const Color(0xFF0D9488), () => _openWindow('team_chat')),
                      _buildModuleTile(
                        Icons.request_quote_rounded,
                        provider.pendingDuesRequestsCount > 0
                            ? '💰 طلبات مستحقات التمريض (${provider.pendingDuesRequestsCount} جديد!)'
                            : '💰 طلبات مستحقات التمريض',
                        const Color(0xFFD97706),
                        () {
                          showDialog(
                            context: context,
                            builder: (_) => const DuesRequestsDialog(),
                          );
                        },
                      ),
                      _buildModuleTile(
                        Icons.menu_book_rounded,
                        '📖 دليل الاستخدام المصوّر بالعامية',
                        const Color(0xFF0A2540),
                        () {
                          showDialog(
                            context: context,
                            builder: (_) => const SmartUserGuideDialog(),
                          );
                        },
                      ),
                      if (provider.canManageFinancialRules)
                        _buildModuleTile(
                          Icons.tune_rounded,
                          '⚙️ ضبط القواعد المالية والأقساط',
                          const Color(0xFF0F766E),
                          () {
                            showDialog(
                              context: context,
                              builder: (_) => const FinancialControlPanelDialog(),
                            );
                          },
                        ),
                      if (provider.isManager)
                        _buildModuleTile(
                          Icons.fact_check_rounded,
                          '📋 ملخص اليوم والتراجع (وهدان)',
                          const Color(0xFFB45309),
                          () {
                            showDialog(
                              context: context,
                              builder: (_) => const DailySummaryDialog(),
                            );
                          },
                        ),
                      if (provider.canAccessWhatsAppGroups)
                        _buildModuleTile(
                          Icons.groups_2_rounded,
                          'ربط جروبات واتساب${provider.whatsappBridge.groupRooms.isNotEmpty ? " (${provider.whatsappBridge.groupRooms.length})" : ""}',
                          const Color(0xFF075E54),
                          () {
                            showDialog(
                              context: context,
                              builder: (_) => WhatsAppGroupsDialog(
                                onOpenGroupChat: (_) => _openWindow('team_chat'),
                              ),
                            );
                          },
                        ),
                      _buildModuleTile(Icons.trending_up_rounded, 'الإيرادات والتحصيلات', const Color(0xFF059669), () => _openWindow('revenues')),
                      _buildModuleTile(Icons.receipt_long_rounded, 'المصروفات والسلفيات', const Color(0xFFB91C1C), () => _openWindow('expenses')),
                      _buildModuleTile(Icons.analytics_rounded, 'التقارير المالية والأرباح', const Color(0xFF1E3A8A), () => _openWindow('reports')),
                      _buildModuleTile(Icons.admin_panel_settings_rounded, 'المستخدمين والصلاحيات', const Color(0xFF334155), () => _openWindow('permissions')),
                      _buildModuleTile(Icons.dashboard_rounded, 'لوحة القيادة الكاملة', const Color(0xFF0A2540), () => _openWindow('classic_dashboard')),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Bottom Open Windows Strip (shown on Home only if there are open background windows)
          if (_tabs.isNotEmpty)
            Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF0F1E36),
                border: Border(top: BorderSide(color: Color(0xFF1E3A5F))),
              ),
              child: Row(
                children: [
                  const Text('الشبابيك المفتوحة:', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white70)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _tabs.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, idx) {
                        final tab = _tabs[idx];
                        return Center(
                          child: InkWell(
                            onTap: () {
                              setState(() => _activeTabId = tab.id);
                              _notifyParentFullScreen();
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: tab.accent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(tab.icon, size: 13, color: Colors.white),
                                  const SizedBox(width: 5),
                                  Text(tab.title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () => _closeTab(tab.id),
                                    child: const Icon(Icons.close_rounded, size: 13, color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBigKpiCard({
    required IconData icon,
    required String title,
    required String value,
    required String sub,
    required Color accent,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: highlight ? const Color(0xFFFEF2F2) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlight ? const Color(0xFFEF4444) : accent.withValues(alpha: 0.25),
            width: highlight ? 1.8 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: accent, size: 29),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.grey.shade800)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(value, maxLines: 1, style: TextStyle(fontFamily: 'Cairo', fontSize: 23, fontWeight: FontWeight.w900, color: accent)),
                  ),
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.grey.shade600)),
                ],
              ),
            ),
            Icon(Icons.open_in_full_rounded, size: 18, color: accent.withValues(alpha: 0.65)),
          ],
        ),
      ),
    );
  }

  Widget _buildModuleTile(IconData icon, String title, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 255,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 23),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWindowContent(BuildContext context, AppProvider provider, _OpenWindowTab tab) {
    switch (tab.kind) {
      case 'clients':
        return _buildClientsWindow(context, provider);
      case 'client_detail':
        return _buildClientDetailSubWindow(context, provider, tab.entityId ?? '');
      case 'client_payment':
        return _EmbeddedClientPaymentForm(clientId: tab.entityId ?? '');
      case 'client_full':
        return _NestedWindowScreen(child: ClientDetailScreen(clientId: tab.entityId ?? ''));
      case 'nurses':
        return _buildNursesWindow(context, provider);
      case 'nurse_detail':
        return _buildNurseDetailSubWindow(context, provider, tab.entityId ?? '');
      case 'nurse_payout':
        return _EmbeddedNursePayoutForm(nurseName: tab.entityId ?? '');
      case 'treasury':
        return _buildTreasuryWindow(context, provider);
      case 'daily_profit':
        return _buildDailyProfitWindow(context, provider);
      case 'profit':
        return const _NestedWindowScreen(child: PartnerSettlementScreen());
      case 'radar':
        return _buildRadarWindow(context, provider);
      case 'shifts':
        return _NestedWindowScreen(child: ShiftDistributionScreen(initialClientId: tab.entityId, embedded: true));
      case 'nurse_accounts_full':
        return const _NestedWindowScreen(child: NurseAccountsScreen());
      case 'clients_full':
        return const _NestedWindowScreen(child: ClientsListScreen());
      case 'caregivers_dir':
        return const _NestedWindowScreen(child: CaregiversScreen());
      case 'case_offers':
        return const _NestedWindowScreen(child: CaseOffersScreen());
      case 'team_chat':
        return const _NestedWindowScreen(child: TeamChatScreen());
      case 'revenues':
        return const _NestedWindowScreen(child: RevenuesScreen());
      case 'expenses':
        return const _NestedWindowScreen(child: ExpensesScreen());
      case 'reports':
        return const _NestedWindowScreen(child: FinancialReportsScreen());
      case 'permissions':
        return const _NestedWindowScreen(child: UsersPermissionsScreen());
      case 'classic_dashboard':
        return _NestedWindowScreen(
          child: DashboardScreen(
            onNavigateTab: (idx) {
              const tabKinds = [
                'classic_dashboard',
                'clients',
                'caregivers_dir',
                'case_offers',
                'team_chat',
                'revenues',
                'expenses',
                'reports',
                'permissions',
              ];
              if (idx >= 0 && idx < tabKinds.length) _openWindow(tabKinds[idx]);
            },
          ),
        );
      default:
        return const Center(child: Text('شباك فارغ', style: TextStyle(fontFamily: 'Cairo')));
    }
  }

  // ==================== FULL-SCREEN CLIENTS WINDOW ====================
  Widget _buildClientsWindow(BuildContext context, AppProvider provider) {
    final list = provider.clients.where((c) {
      if (_clientsActiveOnly && c.status != 'active') return false;
      if (_clientsSearch.trim().isNotEmpty) {
        final assignedCg = (c.nurseAssigned ?? '').isNotEmpty
            ? provider.findCaregiverByName(c.nurseAssigned!)
            : null;
        if (!matchesClientQuery(
          query: _clientsSearch,
          client: c,
          assignedCaregiver: assignedCg,
        )) {
          return false;
        }
      }
      return true;
    }).toList();

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _clientsSearch = v),
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    hintText: 'بحث باسم العميل أو رقم التليفون أو اسم/قومي الممرض...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ChoiceChip(
                label: const Text('النشطين فقط', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                selected: _clientsActiveOnly,
                onSelected: (_) => setState(() => _clientsActiveOnly = true),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text('الكل (${provider.clients.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                selected: !_clientsActiveOnly,
                onSelected: (_) => setState(() => _clientsActiveOnly = false),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: () => showDialog(context: context, builder: (_) => const AddEditClientDialog()),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                label: const Text('عميل جديد', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => _openWindow('clients_full'),
                child: const Text('القائمة التفصيلية ↗', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('لا توجد حالات مطابقة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
              : GridView.builder(
                  padding: const EdgeInsets.all(14),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: MediaQuery.of(context).size.width >= 1150 ? 3 : 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 2.7,
                  ),
                  itemCount: list.length,
                  itemBuilder: (_, idx) {
                    final c = list[idx];
                    final bal = provider.getClientBalance(c);
                    final days = provider.getClientServedDaysCount(c);
                    final isActive = c.status == 'active';

                    return InkWell(
                      onTap: () => _openWindow('client_detail', entityId: c.id, title: 'ملف الحالة: ${c.name}'),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: isActive ? const Color(0xFF5EEAD4) : const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: isActive ? const Color(0xFF0F766E) : Colors.blueGrey,
                              child: Text(
                                c.name.isNotEmpty ? c.name[0] : 'ع',
                                style: const TextStyle(color: Colors.white, fontSize: 16, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${c.nurseAssigned ?? "بدون ممرض"} • $days يوم • ${c.dailyPrice.toStringAsFixed(0)} ج/يوم',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  bal > 0.5 ? 'له ${_fmtMoney(bal)}' : (bal < -0.5 ? 'عليه ${_fmtMoney(bal.abs())}' : 'خالص 0 ج'),
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: bal > 0.5 ? const Color(0xFF059669) : (bal < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF334155)),
                                  ),
                                ),
                                const Text('فتح شباك الحالة ↙', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ==================== FULL-SCREEN CLIENT DETAIL SUB-WINDOW ====================
  Widget _buildClientDetailSubWindow(BuildContext context, AppProvider provider, String clientId) {
    final idx = provider.clients.indexWhere((c) => c.id == clientId);
    if (idx == -1) return const Center(child: Text('الحالة غير موجودة', style: TextStyle(fontFamily: 'Cairo')));
    final ClientModel client = provider.clients[idx];
    final bal = provider.getClientBalance(client);
    final days = provider.getClientServedDaysCount(client);
    final paid = provider.getClientTotalPaid(client.id);
    final accrued = provider.getClientAccruedCost(client);
    final nurseName = (client.nurseAssigned ?? '').trim();
    final caregiversBreakdown = provider.getClientCaregiversFinancialBreakdown(client.id);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFBAE6FD)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('ملف الحالة: ${client.name}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: client.status == 'active' ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      client.status == 'active' ? 'نشط الآن ✓' : client.statusArabic,
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: client.status == 'active' ? const Color(0xFF166534) : const Color(0xFF475569)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _miniStat('الرصيد الحالي', bal > 0.5 ? 'له ${_fmtMoney(bal)}' : (bal < -0.5 ? 'عليه ${_fmtMoney(bal.abs())}' : 'خالص 0 ج'), bal >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('أيام الخدمة (${client.dailyPrice.toStringAsFixed(0)} ج)', '$days يوم', const Color(0xFF1D4ED8))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('إجمالي المدفوع', _fmtMoney(paid), const Color(0xFF0F766E))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('قيمة الخدمة', _fmtMoney(accrued), const Color(0xFF334155))),
                ],
              ),
            ],
          ),
        ),
        if (caregiversBreakdown.isNotEmpty) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(Icons.medical_services_rounded, color: Color(0xFFB45309), size: 20),
              const SizedBox(width: 8),
              Text(
                'كروت مقدمي الخدمة على حالة (${client.name}) — ${caregiversBreakdown.length} كادر:',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: caregiversBreakdown.map((rec) {
              final nName = rec['nurseName'] as String;
              final isCur = rec['isCurrentAssigned'] == true;
              final nDays = rec['daysCount'] as int;
              final nEarned = rec['earned'] as double;
              final nAdv = rec['advances'] as double;
              final nPay = rec['payouts'] as double;
              final nOverall = rec['overallRemaining'] as double;
              final otherClients = (rec['otherClients'] as List<String>);

              return Container(
                width: 390,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isCur ? const Color(0xFF10B981) : const Color(0xFFFCD34D),
                    width: isCur ? 1.8 : 1.2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            nName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: isCur ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isCur ? 'الحالي على الحالة ✓' : 'مقدم خدمة سابق',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: isCur ? const Color(0xFF166534) : const Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _smallBadge('📅 $nDays يوم هنا', const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
                        _smallBadge('أجر هنا: ${_fmtMoney(nEarned)}', const Color(0xFF0F766E), const Color(0xFFF0FDFA)),
                        if (nAdv > 0) _smallBadge('سلف هنا: ${_fmtMoney(nAdv)}', const Color(0xFFB45309), const Color(0xFFFFFBEB)),
                        if (nPay > 0) _smallBadge('منصرف هنا: ${_fmtMoney(nPay)}', const Color(0xFF6D28D9), const Color(0xFFF5F3FF)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: nOverall > 0.5
                            ? const Color(0xFFFFFBEB)
                            : (nOverall < -0.5 ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('صافي رصيد الكادر الآن:', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          Text(
                            nOverall > 0.5
                                ? 'له ${_fmtMoney(nOverall)}'
                                : (nOverall < -0.5 ? 'عليه ${_fmtMoney(nOverall.abs())}' : 'خالص 0 ج ✓'),
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: nOverall > 0.5
                                  ? const Color(0xFFB45309)
                                  : (nOverall < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF047857)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (otherClients.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '🏥 عمل أيضاً عند: ${otherClients.join(' • ')}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _openWindow('nurse_detail', entityId: nName, title: 'حساب الممرضة: $nName'),
                            icon: const Icon(Icons.badge_rounded, size: 14),
                            label: const Text('فتح حسابه بكل عملائه', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () => _openWindow('nurse_payout', entityId: nName, title: 'صرف / سلفة — $nName'),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEA580C), foregroundColor: Colors.white),
                          icon: const Icon(Icons.payments_rounded, size: 14),
                          label: const Text('صرف / سلفة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 18),
        const Text('اختر الشباك الفرعي (يفتح بملء الشاشة بالكامل):', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF334155))),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _subCardBtn(Icons.payments_rounded, 'تسجيل دفعة تحصيل (${client.name})', const Color(0xFF059669), () => _openWindow('client_payment', entityId: client.id, title: 'تحصيل دفعة — ${client.name}')),
            _subCardBtn(Icons.edit_calendar_rounded, 'دفتر توزيع الورديات (${client.name})', const Color(0xFF1D4ED8), () => _openWindow('shifts', entityId: client.id, title: 'دفتر الورديات — ${client.name}')),
            _subCardBtn(Icons.table_chart_rounded, 'جدول حسابات الحالة التفاعلي', const Color(0xFF0F766E), () => showDialog(context: context, builder: (_) => ClientMatrixLedgerDialog(clientId: client.id))),
            if (nurseName.isNotEmpty)
              _subCardBtn(Icons.badge_rounded, 'شباك الممرضة: $nurseName', const Color(0xFFD97706), () => _openWindow('nurse_detail', entityId: nurseName, title: 'حساب الممرضة: $nurseName')),
            _subCardBtn(Icons.tune_rounded, 'تعديل وضع الحالة والتواريخ', const Color(0xFF6D28D9), () => showDialog(context: context, builder: (_) => ClientStatusDatesDialog(client: client))),
            _subCardBtn(Icons.directions_car_filled_rounded, '🚗 دعوة تحرّك ولوكيشن (${client.name})', const Color(0xFF0F766E), () => showDialog(context: context, builder: (_) => SendDispatchDialog(client: client))),
            _subCardBtn(Icons.folder_open_rounded, 'الملف التفصيلي الكامل للحالة', const Color(0xFF0A2540), () => _openWindow('client_full', entityId: client.id, title: 'الملف الكامل — ${client.name}')),
          ],
        ),
      ],
    );
  }

  // ==================== FULL-SCREEN NURSES WINDOW ====================
  Widget _buildNursesWindow(BuildContext context, AppProvider provider) {
    final nurses = provider.allNurseNames.where((name) {
      if (_nursesSearch.trim().isEmpty) return true;
      final cg = provider.findCaregiverByName(name);
      final activeCase = provider.getCaregiverCurrentCase(name);
      return matchesCaregiverQuery(
        query: _nursesSearch,
        nurseName: name,
        caregiver: cg,
        activeClientName: activeCase,
      );
    }).toList()
      ..sort((a, b) => provider.getNurseElapsedRemainingBalance(b).compareTo(provider.getNurseElapsedRemainingBalance(a)));

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _nursesSearch = v),
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    hintText: 'بحث باسم الممرض/ة أو رقم التليفون أو الرقم القومي أو الكود...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () => _openWindow('nurse_accounts_full'),
                child: const Text('شاشة حسابات التمريض الكاملة ↗', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: nurses.isEmpty
              ? const Center(child: Text('لا يوجد كوادر مطابقة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
              : GridView.builder(
                  padding: const EdgeInsets.all(14),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: MediaQuery.of(context).size.width >= 1150 ? 3 : 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 2.3,
                  ),
                  itemCount: nurses.length,
                  itemBuilder: (_, idx) {
                    final name = nurses[idx];
                    final rem = provider.getNurseElapsedRemainingBalance(name);
                    final earned = provider.getNurseElapsedEarned(name);
                    final adv = provider.getNurseTotalAdvances(name);
                    final clientNames = provider.getCaregiverClientNames(name);

                    return InkWell(
                      onTap: () => _openWindow('nurse_detail', entityId: name, title: 'حساب الممرضة: $name'),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFFCD34D)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15.5, fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: clientNames.isNotEmpty ? const Color(0xFFF0FDFA) : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(7),
                                      border: Border.all(color: clientNames.isNotEmpty ? const Color(0xFF5EEAD4) : const Color(0xFFCBD5E1)),
                                    ),
                                    child: Text(
                                      clientNames.isNotEmpty
                                          ? '👤 العميل: ${clientNames.join(' • ')}'
                                          : 'بدون عميل مرتبط حالياً',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: clientNames.isNotEmpty ? const Color(0xFF0F766E) : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text('أجر: ${_fmtMoney(earned)} • سلف: ${_fmtMoney(adv)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF78350F))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  rem > 0.5 ? 'له ${_fmtMoney(rem)}' : (rem < -0.5 ? 'عليه ${_fmtMoney(rem.abs())}' : 'خالص 0 ج'),
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: rem > 0.5 ? const Color(0xFFB45309) : (rem < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF059669)),
                                  ),
                                ),
                                const Text('فتح شباك الممرضة ↙', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ==================== FULL-SCREEN NURSE DETAIL SUB-WINDOW ====================
  Widget _buildNurseDetailSubWindow(BuildContext context, AppProvider provider, String nurseName) {
    final earned = provider.getNurseElapsedEarned(nurseName);
    final paid = provider.getNurseTotalPayouts(nurseName);
    final adv = provider.getNurseTotalAdvances(nurseName);
    final rem = provider.getNurseElapsedRemainingBalance(nurseName);
    final cg = provider.findCaregiverByName(nurseName);
    final openingBal = cg?.openingBalance ?? 0.0;
    final clientsBreakdown = provider.getCaregiverClientsFinancialBreakdown(nurseName);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFCD34D)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('حساب الممرض/ة: $nurseName', style: const TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _miniStat('صافي الحساب الكلي', rem > 0.5 ? 'له ${_fmtMoney(rem)}' : (rem < -0.5 ? 'عليه ${_fmtMoney(rem.abs())}' : 'خالص 0 ج'), rem > 0.5 ? const Color(0xFFB45309) : (rem < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF059669)))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('إجمالي الأجر', _fmtMoney(earned), const Color(0xFF0F172A))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('المنصرف', _fmtMoney(paid), const Color(0xFF0F766E))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('السلف', _fmtMoney(adv), const Color(0xFFDC2626))),
                ],
              ),
              if (openingBal.abs() > 0.5) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: openingBal > 0 ? const Color(0xFFF0FDF4) : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: openingBal > 0 ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5)),
                  ),
                  child: Text(
                    openingBal > 0
                        ? '📌 رصيد افتتاحي/تسوية سابقة مرحلة له: +${_fmtMoney(openingBal)}'
                        : '📌 رصيد افتتاحي/مديونية سابقة مرحلة عليه: -${_fmtMoney(openingBal.abs())}',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: openingBal > 0 ? const Color(0xFF166534) : const Color(0xFF991B1B),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (clientsBreakdown.isNotEmpty) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(Icons.groups_rounded, color: Color(0xFF0F766E), size: 20),
              const SizedBox(width: 8),
              Text(
                'تفاصيل حساب ($nurseName) عند كل عميل (${clientsBreakdown.length} عميل):',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: clientsBreakdown.map((rec) {
              final cid = rec['clientId'] as String;
              final cname = rec['clientName'] as String;
              final isCur = rec['isCurrentClient'] == true;
              final cDays = rec['daysCount'] as int;
              final cEarned = rec['earned'] as double;
              final cAdv = rec['advances'] as double;
              final cPay = rec['payouts'] as double;
              final cNet = rec['net'] as double;

              return Container(
                width: 380,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isCur ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                    width: isCur ? 1.8 : 1.1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '👤 العميل: $cname',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                          ),
                        ),
                        if (isCur)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                            child: const Text('حالي ✓', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF166534))),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _smallBadge('📅 $cDays يوم', const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
                        _smallBadge('أجر: ${_fmtMoney(cEarned)}', const Color(0xFF0F766E), const Color(0xFFF0FDFA)),
                        _smallBadge('سلف: ${_fmtMoney(cAdv)}', const Color(0xFFB45309), const Color(0xFFFFFBEB)),
                        _smallBadge('منصرف: ${_fmtMoney(cPay)}', const Color(0xFF6D28D9), const Color(0xFFF5F3FF)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'الصافي على هذا العميل: ${cNet > 0.5 ? "له ${_fmtMoney(cNet)}" : (cNet < -0.5 ? "منصرف/سلف زائد ${_fmtMoney(cNet.abs())}" : "خالص 0 ج")}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: cNet > 0.5 ? const Color(0xFFB45309) : (cNet < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF047857)),
                          ),
                        ),
                        if (cid.isNotEmpty)
                          TextButton(
                            onPressed: () => _openWindow('client_detail', entityId: cid, title: 'ملف الحالة: $cname'),
                            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), minimumSize: Size.zero),
                            child: const Text('فتح الحالة ↙', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _subCardBtn(Icons.volunteer_activism_rounded, 'صرف مستحقات أو سلفة ($nurseName)', const Color(0xFFEA580C), () => _openWindow('nurse_payout', entityId: nurseName, title: 'صرف / سلفة — $nurseName')),
            _subCardBtn(Icons.table_chart_rounded, 'جدول حسابات الممرضة التفاعلي', const Color(0xFF0F766E), () => showDialog(context: context, builder: (_) => CaregiverMatrixLedgerDialog(nurseName: nurseName))),
            _subCardBtn(Icons.scale_rounded, 'ضبط وتسوية الحساب يدوياً', const Color(0xFF1D4ED8), () => showDialog(context: context, builder: (_) => ManualAdjustCaregiverBalanceDialog(nurseName: nurseName))),
            _subCardBtn(Icons.assignment_ind_rounded, 'شاشة حسابات التمريض الكاملة', const Color(0xFF334155), () => _openWindow('nurse_accounts_full')),
          ],
        ),
      ],
    );
  }

  Widget _smallBadge(String text, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  // ==================== FULL-SCREEN TREASURY WINDOW ====================
  Widget _buildTreasuryWindow(BuildContext context, AppProvider provider) {
    final dateFmt = ArabicDateFmt.date;
    final recentItems = <({DateTime date, String title, double amount, bool isIncome})>[
      ...provider.payments.map((p) => (date: p.paymentDate, title: p.amount < 0 ? 'رد رصيد: ${p.clientName}' : 'تحصيل: ${p.clientName}', amount: p.amount.abs(), isIncome: p.amount >= 0)),
      ...provider.expenses.map((e) => (date: e.expenseDate, title: e.title, amount: e.amount, isIncome: false)),
    ]..sort((a, b) => b.date.compareTo(a.date));

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: _miniStat('💰 إجمالي السيولة', _fmtMoney(provider.totalTreasuryBalance), const Color(0xFF0A2540))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('🏦 البنك', _fmtMoney(provider.currentBankBalance), const Color(0xFF1E3A8A))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('📱 المحفظة', _fmtMoney(provider.currentWalletBalance), const Color(0xFF0F766E))),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStat('💵 الكاش', _fmtMoney(provider.currentCashBalance), const Color(0xFF059669))),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const TreasuryMovementsDialog()),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540), foregroundColor: Colors.white),
                    icon: const Icon(Icons.balance_rounded, size: 16),
                    label: const Text('سجل وتعديل الخزينة ومطابقة البنك ⚖️', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const DailyReconciliationDialog()),
                    icon: const Icon(Icons.lock_clock_rounded, size: 16),
                    label: const Text('تقفيل الدرج اليومي', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const ExpenseDialog()),
                    icon: const Icon(Icons.add_card_rounded, size: 16),
                    label: const Text('+ تسجيل مصروف', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: recentItems.take(40).length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (_, idx) {
              final item = recentItems[idx];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: item.isIncome ? const Color(0xFFBBF7D0) : const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    Icon(item.isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, size: 18, color: item.isIncome ? const Color(0xFF15803D) : const Color(0xFFDC2626)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${item.title}  •  ${dateFmt.format(item.date)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold))),
                    Text('${item.isIncome ? '+' : '-'}${_fmtMoney(item.amount)}', style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: item.isIncome ? const Color(0xFF15803D) : const Color(0xFFDC2626))),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ==================== FULL-SCREEN DAILY PROFIT WINDOW ====================
  Widget _buildDailyProfitWindow(BuildContext context, AppProvider provider) {
    final shifts = provider.todayEffectiveShifts;
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(child: _miniStat('صافي ربح ورديات اليوم', _fmtMoney(provider.todayGrossProfit), const Color(0xFF059669))),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: () => showDialog(context: context, builder: (_) => const DailyProfitTableDialog()),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                icon: const Icon(Icons.table_chart_rounded, size: 16),
                label: const Text('جدول التفصيل الكامل', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => showDialog(context: context, builder: (_) => const DistributableProfitDialog()),
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: const Text('شباك الربح القابل للتوزيع (B49)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: shifts.isEmpty
              ? const Center(child: Text('لا توجد ورديات مسجلة اليوم', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: shifts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final s = shifts[idx];
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${s.clientName}  •  ${s.nurseName}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900)),
                                Text('سعر العميل: ${s.clientPrice.toStringAsFixed(0)} ج − أجر الممرض: ${s.nursePrice.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                              ],
                            ),
                          ),
                          Text('+${_fmtMoney(s.companyDayProfit)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF059669))),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ==================== FULL-SCREEN RADAR WINDOW ====================
  Widget _buildRadarWindow(BuildContext context, AppProvider provider) {
    final alerts = provider.activeLeakageAlerts;
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: alerts.isEmpty ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: alerts.isEmpty ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5)),
            ),
            child: Row(
              children: [
                Icon(Icons.radar_rounded, color: alerts.isEmpty ? const Color(0xFF059669) : const Color(0xFFDC2626), size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    alerts.isEmpty
                        ? 'رادار حماية الحالات نشط بالكامل — لا توجد أي إنذارات تسريب حالياً ✓'
                        : 'يوجد ${alerts.length} إنذار تسريب/مخالفة نشط يتطلب مراجعة فورية!',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: alerts.isEmpty ? const Color(0xFF065F46) : const Color(0xFF991B1B)),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        SoundService.playNotificationSound('leakage_alarm');
                        SoundService.showOsNotification(
                          title: '🔊 اختبار صوت إنذار رادار التسريب - إيليت جراند',
                          body: 'هذا صوت إنذار التسريب الفعلي — يعمل بقوة على هذا الجهاز!',
                          tag: 'eg-test-siren-${DateTime.now().millisecondsSinceEpoch}',
                          soundType: 'leakage_alarm',
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFB91C1C),
                        side: const BorderSide(color: Color(0xFFDC2626)),
                      ),
                      icon: const Icon(Icons.volume_up_rounded, size: 16),
                      label: const Text('اختبار صوت الإنذار', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                    ),
                    if (alerts.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () async {
                          await provider.clearAllLeakageAlerts();
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF047857),
                          side: const BorderSide(color: Color(0xFF10B981)),
                        ),
                        icon: const Icon(Icons.done_all_rounded, size: 16),
                        label: const Text('إغلاق الكل', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                      ),
                    ElevatedButton.icon(
                      onPressed: () => showDialog(context: context, builder: (_) => const LeakageRadarDialog()),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('فتح لوحة الرادار والخريطة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: alerts.isEmpty
                ? const Center(
                    child: Text(
                      'كل الحالات المتوقفة والنشطة تحت المراقبة التلقائية بالـ GPS والإشعارات الفورية 🛡️',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    ),
                  )
                : ListView.separated(
                    itemCount: alerts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final a = alerts[idx];
                      final rawCg = provider.findCaregiverByName(a.nurseName);
                      final effCg = rawCg != null ? provider.getEffectiveCaregiver(rawCg) : null;
                      final bool hasLiveOrLast = (effCg != null && (effCg.hasLocation || effCg.hasLoginLocation)) ||
                          (a.nurseLatitude != 0.0 && a.nurseLongitude != 0.0);
                      final double? targetLat = effCg != null && effCg.hasLocation
                          ? effCg.lastLatitude
                          : (effCg != null && effCg.hasLoginLocation
                              ? effCg.lastLoginLatitude
                              : (a.nurseLatitude != 0.0 ? a.nurseLatitude : null));
                      final double? targetLng = effCg != null && effCg.hasLocation
                          ? effCg.lastLongitude
                          : (effCg != null && effCg.hasLoginLocation
                              ? effCg.lastLoginLongitude
                              : (a.nurseLongitude != 0.0 ? a.nurseLongitude : null));
                      final bool isOnlineNow = effCg?.isOnline == true;
                      final DateTime? lastLocAt = effCg?.lastLocationUpdate ?? effCg?.lastLoginAt;
                      final double? lastAcc = effCg?.lastLocationAccuracy ?? effCg?.lastLoginAccuracy;

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFCA5A5))),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${a.nurseName} ← ${a.clientName}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF991B1B))),
                                  Text('المسافة: ${a.distanceMeters.toStringAsFixed(0)} متر • ${ArabicDateFmt.dateTime.format(a.detectedAt)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF7F1D1D))),
                                  if (lastLocAt != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        '${isOnlineNow ? "🟢 متصل الآن" : "🕒 آخر موقع GPS"}: ${ArabicDateFmt.dateTime.format(lastLocAt)}${lastAcc != null ? " (±${lastAcc.round()}م)" : ""}',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          color: isOnlineNow ? const Color(0xFF047857) : const Color(0xFF1D4ED8),
                                        ),
                                      ),
                                    ),
                                  if (a.notes.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(a.notes, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Color(0xFF475569), fontWeight: FontWeight.bold)),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              children: [
                                if (hasLiveOrLast && targetLat != null && targetLng != null)
                                  ElevatedButton.icon(
                                    onPressed: () => LocationService.openCoordinatesOnMap(targetLat, targetLng),
                                    icon: Icon(isOnlineNow ? Icons.my_location_rounded : Icons.location_on_rounded, size: 15),
                                    label: Text(
                                      isOnlineNow ? '📍 موقع مقدم الخدمة الآن' : '📍 آخر موقع لمقدم الخدمة',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isOnlineNow ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                ElevatedButton.icon(
                                  onPressed: () => provider.dismissLeakageAlert(a.id),
                                  icon: const Icon(Icons.check_rounded, size: 15),
                                  label: const Text('إغلاق الإنذار', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF047857),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(value, maxLines: 1, style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w900, color: color)),
          ),
        ],
      ),
    );
  }

  Widget _subCardBtn(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 300,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.4), width: 1.3),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)))),
            Icon(Icons.arrow_forward_ios_rounded, size: 15, color: color),
          ],
        ),
      ),
    );
  }
}

class _NestedWindowScreen extends StatelessWidget {
  final Widget child;
  const _NestedWindowScreen({required this.child});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => child),
      ),
    );
  }
}

class _EmbeddedClientPaymentForm extends StatefulWidget {
  final String clientId;
  const _EmbeddedClientPaymentForm({required this.clientId});

  @override
  State<_EmbeddedClientPaymentForm> createState() => _EmbeddedClientPaymentFormState();
}

class _EmbeddedClientPaymentFormState extends State<_EmbeddedClientPaymentForm> {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _channel = 'bank';
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final idx = provider.clients.indexWhere((c) => c.id == widget.clientId);
    if (idx == -1) return const Center(child: Text('الحالة غير موجودة', style: TextStyle(fontFamily: 'Cairo')));
    final client = provider.clients[idx];
    final bal = provider.getClientBalance(client);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          margin: const EdgeInsets.all(20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFA7F3D0))),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('تسجيل دفعة للعميل: ${client.name}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900)),
                    Text(
                      bal >= 0 ? 'له ${bal.toStringAsFixed(0)} ج' : 'عليه ${bal.abs().toStringAsFixed(0)} ج',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: bal >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w900),
                decoration: InputDecoration(labelText: 'المبلغ المحصّل (ج.م)', suffixText: 'ج.م', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _channel,
                decoration: InputDecoration(labelText: 'قناة التحصيل (الخزينة)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                items: const [
                  DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  DropdownMenuItem(value: 'wallet', child: Text('📱 المحفظة الإلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  DropdownMenuItem(value: 'cash', child: Text('💵 الخزينة النقدية (كاش)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                ],
                onChanged: (v) => setState(() => _channel = v ?? 'bank'),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2024), lastDate: DateTime(2030));
                  if (picked != null) setState(() => _date = picked);
                },
                child: InputDecorator(
                  decoration: InputDecoration(labelText: 'تاريخ التحصيل', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), suffixIcon: const Icon(Icons.calendar_today_rounded)),
                  child: Text(ArabicDateFmt.date.format(_date), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                decoration: InputDecoration(labelText: 'ملاحظات (اختياري)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final amt = double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
                        if (amt <= 0) return;
                        setState(() => _saving = true);
                        await provider.recordPayment(clientId: client.id, amount: amt, paymentDate: _date, paymentChannel: _channel, notes: _notesCtrl.text.trim());
                        if (mounted) {
                          _amountCtrl.clear();
                          _notesCtrl.clear();
                          setState(() => _saving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('تم تسجيل تحصيل +${amt.toStringAsFixed(0)} ج.م من ${client.name} وتحديث الخزينة لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        }
                      },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: const Icon(Icons.check_circle_rounded),
                label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الدفعة وتحديث الكروت لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmbeddedNursePayoutForm extends StatefulWidget {
  final String nurseName;
  const _EmbeddedNursePayoutForm({required this.nurseName});

  @override
  State<_EmbeddedNursePayoutForm> createState() => _EmbeddedNursePayoutFormState();
}

class _EmbeddedNursePayoutFormState extends State<_EmbeddedNursePayoutForm> {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _type = 'payout';
  String _channel = 'bank';
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final rem = provider.getNurseRemainingBalance(widget.nurseName);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          margin: const EdgeInsets.all(20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(widget.nurseName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900))),
                    Text(
                      rem >= 0 ? 'له ${rem.toStringAsFixed(0)} ج' : 'عليه ${rem.abs().toStringAsFixed(0)} ج',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: rem >= 0 ? const Color(0xFFB45309) : const Color(0xFFDC2626)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: ChoiceChip(label: const Center(child: Text('صرف مستحقات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))), selected: _type == 'payout', onSelected: (_) => setState(() => _type = 'payout'))),
                  const SizedBox(width: 8),
                  Expanded(child: ChoiceChip(label: const Center(child: Text('سلفة تمريض', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))), selected: _type == 'advance', onSelected: (_) => setState(() => _type = 'advance'))),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w900),
                decoration: InputDecoration(labelText: 'المبلغ المنصرف (ج.م)', suffixText: 'ج.م', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _channel,
                decoration: InputDecoration(labelText: 'قناة الصرف', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                items: const [
                  DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  DropdownMenuItem(value: 'wallet', child: Text('📱 المحفظة الإلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  DropdownMenuItem(value: 'cash', child: Text('💵 الخزينة النقدية (كاش)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                ],
                onChanged: (v) => setState(() => _channel = v ?? 'bank'),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2024), lastDate: DateTime(2030));
                  if (picked != null) setState(() => _date = picked);
                },
                child: InputDecorator(
                  decoration: InputDecoration(labelText: 'تاريخ الصرف', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), suffixIcon: const Icon(Icons.calendar_today_rounded)),
                  child: Text(ArabicDateFmt.date.format(_date), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                decoration: InputDecoration(labelText: 'ملاحظات (اختياري)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final amt = double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
                        if (amt <= 0) return;
                        final dup = provider.findDuplicateSameDayNurseTx(nurseName: widget.nurseName, amount: amt, date: _date, type: _type);
                        if (dup != null && mounted) {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => Directionality(
                              textDirection: TextDirection.rtl,
                              child: AlertDialog(
                                title: const Text('تنبيه: احتمال صرف مكرر اليوم!', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                                content: Text('تم تسجيل نفس المبلغ (${dup.amount.toStringAsFixed(0)} ج.م) لـ "${widget.nurseName}" في نفس اليوم بالفعل!', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo'))),
                                  ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white), onPressed: () => Navigator.pop(c, true), child: const Text('نعم، سجلها', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                ],
                              ),
                            ),
                          );
                          if (ok != true) return;
                        }
                        setState(() => _saving = true);
                        await provider.recordNurseTransaction(nurseName: widget.nurseName, amount: amt, date: _date, type: _type, paymentChannel: _channel, notes: _notesCtrl.text.trim());
                        if (mounted) {
                          _amountCtrl.clear();
                          _notesCtrl.clear();
                          setState(() => _saving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('تم تسجيل الصرف (${amt.toStringAsFixed(0)} ج.م) لـ ${widget.nurseName} وتحديث الخزينة لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: const Color(0xFFEA580C),
                            ),
                          );
                        }
                      },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEA580C), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: const Icon(Icons.check_circle_rounded),
                label: Text(_saving ? 'جارٍ الصرف...' : 'تأكيد الصرف وتحديث الخزينة لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
