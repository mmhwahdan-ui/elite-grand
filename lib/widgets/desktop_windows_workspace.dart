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

/// وحدة تحكم خارجية تتيح للشريط الجانبي في HomeScreen فتح أي قسم كشباك مستقل داخل نظام النوافذ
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

class _DesktopWindow {
  final String id;
  final String kind;
  final String? entityId;
  final String title;
  final String levelLabel;
  final IconData icon;
  final Color accent;
  double x;
  double y;
  double width;
  double height;
  bool minimized = false;
  bool maximized;
  int zIndex;

  _DesktopWindow({
    required this.id,
    required this.kind,
    this.entityId,
    required this.title,
    required this.levelLabel,
    required this.icon,
    required this.accent,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.maximized = true,
    required this.zIndex,
  });
}

/// مساحة عمل متعددة النوافذ (Windows ERP) لإيليت جراند على الكمبيوتر:
/// - كروت النتائج الحية ثابتة في الأعلى وتتحدّث لحظياً مع أي إدخال في أي نافذة.
/// - نوافذ متدرجة وقابلة للسحب والتحجيم والتصغير والتكبير والترتيب (متدرج / جنب بعض).
/// - شريط مهام سفلي (Taskbar) للتبديل السريع بين النوافذ المفتوحة.
/// - كل الدوال والحسابات ورادار الحالات تعمل مباشرة على نفس AppProvider والسحابة.
class DesktopWindowsWorkspace extends StatefulWidget {
  final DesktopWindowsController controller;
  final VoidCallback onSwitchToClassic;

  const DesktopWindowsWorkspace({
    super.key,
    required this.controller,
    required this.onSwitchToClassic,
  });

  @override
  State<DesktopWindowsWorkspace> createState() => _DesktopWindowsWorkspaceState();
}

class _DesktopWindowsWorkspaceState extends State<DesktopWindowsWorkspace> {
  final List<_DesktopWindow> _windows = [];
  int _topZ = 10;
  Size _canvasSize = const Size(1100, 620);
  bool _initializedDefaultWindows = false;
  bool _hideKpiBar = false;

  // Quick filter states inside Level-1 list windows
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

  void _ensureInitialWindows() {
    if (_initializedDefaultWindows) return;
    _initializedDefaultWindows = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openWindow('treasury');
      _openWindow('clients');
      // Keep treasury ready in taskbar while clients opens full-screen cleanly
      if (_windows.isNotEmpty) {
        setState(() {
          _windows.first.minimized = true;
        });
      }
    });
  }

  void _openWindow(String kind, {String? entityId, String? title}) {
    final winId = entityId != null && entityId.isNotEmpty ? '${kind}_$entityId' : kind;
    final existingIdx = _windows.indexWhere((w) => w.id == winId);
    if (existingIdx != -1) {
      setState(() {
        _windows[existingIdx].minimized = false;
        _windows[existingIdx].zIndex = ++_topZ;
      });
      return;
    }

    final meta = _windowMeta(kind, entityId: entityId, customTitle: title);
    final count = _windows.length;
    final canvasW = _canvasSize.width.clamp(640.0, 4000.0);
    final canvasH = _canvasSize.height.clamp(420.0, 2400.0);
    final wWidth = meta.width.clamp(340.0, canvasW - 24);
    final wHeight = meta.height.clamp(320.0, canvasH - 24);
    final step = (count % 6) * 34.0;
    // RTL cascading from right edge to left (used when user restores from maximized)
    final startX = (canvasW - wWidth - 18 - step * 1.4).clamp(12.0, (canvasW - wWidth).clamp(12.0, canvasW));
    final startY = (12.0 + step).clamp(10.0, (canvasH - wHeight).clamp(10.0, canvasH));

    // Open every new window MAXIMIZED (full-screen) by default so it uses 100% of the screen!
    setState(() {
      _windows.add(_DesktopWindow(
        id: winId,
        kind: kind,
        entityId: entityId,
        title: meta.title,
        levelLabel: meta.levelLabel,
        icon: meta.icon,
        accent: meta.accent,
        x: startX,
        y: startY,
        width: wWidth,
        height: wHeight,
        maximized: true,
        zIndex: ++_topZ,
      ));
    });
  }

  ({String title, String levelLabel, IconData icon, Color accent, double width, double height}) _windowMeta(
    String kind, {
    String? entityId,
    String? customTitle,
  }) {
    switch (kind) {
      case 'clients':
        return (
          title: 'الحالات النشطة والعملاء',
          levelLabel: 'شباك رئيسي (1)',
          icon: Icons.people_alt_rounded,
          accent: const Color(0xFF0F766E),
          width: 440,
          height: 520,
        );
      case 'client_detail':
        return (
          title: customTitle ?? 'ملف الحالة',
          levelLabel: 'شباك فرعي (2)',
          icon: Icons.person_pin_rounded,
          accent: const Color(0xFF1D4ED8),
          width: 430,
          height: 510,
        );
      case 'client_payment':
        return (
          title: customTitle ?? 'تسجيل دفعة تحصيل',
          levelLabel: 'إدخال بيانات (3)',
          icon: Icons.payments_rounded,
          accent: const Color(0xFF059669),
          width: 400,
          height: 470,
        );
      case 'client_full':
        return (
          title: customTitle ?? 'الملف التفصيلي الكامل',
          levelLabel: 'ملف كامل',
          icon: Icons.folder_shared_rounded,
          accent: const Color(0xFF0A2540),
          width: 740,
          height: 560,
        );
      case 'nurses':
        return (
          title: 'حسابات الكوادر والتمريض',
          levelLabel: 'شباك رئيسي (1)',
          icon: Icons.medical_services_rounded,
          accent: const Color(0xFFD97706),
          width: 440,
          height: 520,
        );
      case 'nurse_detail':
        return (
          title: customTitle ?? 'حساب مقدم الخدمة',
          levelLabel: 'شباك فرعي (2)',
          icon: Icons.badge_rounded,
          accent: const Color(0xFFB45309),
          width: 430,
          height: 500,
        );
      case 'nurse_payout':
        return (
          title: customTitle ?? 'صرف مستحقات / سلفة',
          levelLabel: 'إدخال بيانات (3)',
          icon: Icons.volunteer_activism_rounded,
          accent: const Color(0xFFEA580C),
          width: 410,
          height: 500,
        );
      case 'treasury':
        return (
          title: 'الخزينة وحركة البنك والمطابقة',
          levelLabel: 'شباك رئيسي (1)',
          icon: Icons.account_balance_wallet_rounded,
          accent: const Color(0xFF0A2540),
          width: 480,
          height: 520,
        );
      case 'profit':
        return (
          title: 'تقفيل يوم 23 وسلف الشركاء',
          levelLabel: 'شباك التوزيع',
          icon: Icons.pie_chart_rounded,
          accent: const Color(0xFF6D28D9),
          width: 820,
          height: 560,
        );
      case 'daily_profit':
        return (
          title: 'الربح اليومي والورديات المنفذة',
          levelLabel: 'شباك تحليلي',
          icon: Icons.trending_up_rounded,
          accent: const Color(0xFF047857),
          width: 480,
          height: 490,
        );
      case 'radar':
        return (
          title: 'رادار الحالات وإنذارات التسريب',
          levelLabel: 'رادار الحماية',
          icon: Icons.radar_rounded,
          accent: const Color(0xFFDC2626),
          width: 680,
          height: 540,
        );
      case 'shifts':
        return (
          title: customTitle ?? 'دفتر توزيع الورديات اليومي',
          levelLabel: 'دفتر الورديات',
          icon: Icons.edit_calendar_rounded,
          accent: const Color(0xFF0F766E),
          width: 780,
          height: 560,
        );
      case 'nurse_accounts_full':
        return (
          title: 'شاشة حسابات التمريض الكاملة',
          levelLabel: 'حسابات التمريض',
          icon: Icons.assignment_ind_rounded,
          accent: const Color(0xFFD97706),
          width: 820,
          height: 560,
        );
      case 'clients_full':
        return (
          title: 'قائمة العملاء والحالات الكاملة',
          levelLabel: 'العملاء',
          icon: Icons.groups_rounded,
          accent: const Color(0xFF0F766E),
          width: 820,
          height: 560,
        );
      case 'caregivers_dir':
        return (
          title: 'سجل الكوادر ومقدمي الخدمة',
          levelLabel: 'الكوادر',
          icon: Icons.badge_outlined,
          accent: const Color(0xFF0284C7),
          width: 820,
          height: 560,
        );
      case 'case_offers':
        return (
          title: 'جروب الفرص والحالات المتاحة',
          levelLabel: 'الفرص',
          icon: Icons.campaign_rounded,
          accent: const Color(0xFF7C3AED),
          width: 780,
          height: 560,
        );
      case 'team_chat':
        return (
          title: 'غرفة محادثة الإدارة',
          levelLabel: 'المحادثة',
          icon: Icons.forum_rounded,
          accent: const Color(0xFF0D9488),
          width: 680,
          height: 540,
        );
      case 'revenues':
        return (
          title: 'الإيرادات والتحصيلات',
          levelLabel: 'المالية',
          icon: Icons.trending_up_rounded,
          accent: const Color(0xFF059669),
          width: 780,
          height: 550,
        );
      case 'expenses':
        return (
          title: 'المصروفات والسلفيات',
          levelLabel: 'المالية',
          icon: Icons.receipt_long_rounded,
          accent: const Color(0xFFB91C1C),
          width: 780,
          height: 550,
        );
      case 'reports':
        return (
          title: 'التقارير المالية والأرباح',
          levelLabel: 'التقارير',
          icon: Icons.analytics_rounded,
          accent: const Color(0xFF1E3A8A),
          width: 820,
          height: 560,
        );
      case 'permissions':
        return (
          title: 'إدارة المستخدمين والصلاحيات',
          levelLabel: 'الإدارة',
          icon: Icons.admin_panel_settings_rounded,
          accent: const Color(0xFF334155),
          width: 780,
          height: 550,
        );
      case 'classic_dashboard':
        return (
          title: 'لوحة القيادة التفصيلية',
          levelLabel: 'الداشبورد',
          icon: Icons.dashboard_rounded,
          accent: const Color(0xFF0A2540),
          width: 860,
          height: 560,
        );
      default:
        return (
          title: customTitle ?? 'نافذة',
          levelLabel: 'شباك',
          icon: Icons.window_rounded,
          accent: AppTheme.primary,
          width: 520,
          height: 480,
        );
    }
  }

  void _focusWindow(String id) {
    final idx = _windows.indexWhere((w) => w.id == id);
    if (idx == -1) return;
    setState(() {
      _windows[idx].minimized = false;
      _windows[idx].zIndex = ++_topZ;
    });
  }

  void _closeWindow(String id) {
    setState(() {
      _windows.removeWhere((w) => w.id == id);
    });
  }

  void _toggleMinimize(String id) {
    final idx = _windows.indexWhere((w) => w.id == id);
    if (idx == -1) return;
    setState(() {
      _windows[idx].minimized = !_windows[idx].minimized;
      if (!_windows[idx].minimized) {
        _windows[idx].zIndex = ++_topZ;
      }
    });
  }

  void _toggleMaximize(String id) {
    final idx = _windows.indexWhere((w) => w.id == id);
    if (idx == -1) return;
    setState(() {
      _windows[idx].maximized = !_windows[idx].maximized;
      _windows[idx].minimized = false;
      _windows[idx].zIndex = ++_topZ;
    });
  }

  void _cascadeWindows() {
    if (_windows.isEmpty) return;
    final canvasW = _canvasSize.width.clamp(640.0, 4000.0);
    final canvasH = _canvasSize.height.clamp(420.0, 2400.0);
    setState(() {
      for (int i = 0; i < _windows.length; i++) {
        final w = _windows[i];
        w.minimized = false;
        w.maximized = false;
        w.width = w.width.clamp(380.0, (canvasW * 0.62).clamp(380.0, 760.0));
        w.height = w.height.clamp(380.0, (canvasH - 40).clamp(380.0, 560.0));
        final step = (i % 6) * 38.0;
        w.x = (canvasW - w.width - 18 - step * 1.4).clamp(10.0, (canvasW - w.width).clamp(10.0, canvasW));
        w.y = (10.0 + step).clamp(10.0, (canvasH - w.height).clamp(10.0, canvasH));
        w.zIndex = ++_topZ;
      }
    });
  }

  void _tileWindows() {
    final visible = _windows.where((w) => !w.minimized).toList();
    if (visible.isEmpty) return;
    final canvasW = _canvasSize.width.clamp(640.0, 4000.0);
    final canvasH = _canvasSize.height.clamp(420.0, 2400.0);
    const gap = 10.0;
    final cols = visible.length == 1 ? 1 : (visible.length == 2 ? 2 : (canvasW >= 1220 ? 3 : 2));
    final rows = (visible.length / cols).ceil();
    final cellW = ((canvasW - gap * (cols + 1)) / cols).clamp(300.0, canvasW);
    final cellH = ((canvasH - gap * (rows + 1)) / rows).clamp(280.0, canvasH);

    setState(() {
      for (int i = 0; i < visible.length; i++) {
        final w = visible[i];
        final col = i % cols;
        final row = i ~/ cols;
        w.maximized = false;
        w.width = cellW;
        w.height = cellH;
        // RTL placement: col 0 on the right
        w.x = (canvasW - (col + 1) * (cellW + gap)).clamp(gap, canvasW);
        w.y = gap + row * (cellH + gap);
        w.zIndex = ++_topZ;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    _ensureInitialWindows();

    final activeClientsCount = provider.clients.where((c) => c.status == 'active').length;
    final radarAlerts = provider.activeLeakageAlertsCount;

    final sortedVisible = _windows.where((w) => !w.minimized).toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    final activeWinId = sortedVisible.isNotEmpty ? sortedVisible.last.id : null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          // 1. COMPACT SINGLE-ROW LIVE KPI STRIP (Sleek ~50px bar, collapsible to 100% full-screen!)
          if (!_hideKpiBar)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(bottom: BorderSide(color: Color(0xFFCBD5E1), width: 1)),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildCompactKpiPill(
                      icon: Icons.account_balance_wallet_rounded,
                      title: 'الخزينة',
                      value: _fmtMoney(provider.totalTreasuryBalance),
                      accent: const Color(0xFF0A2540),
                      onTap: () => _openWindow('treasury'),
                    ),
                    const SizedBox(width: 6),
                    _buildCompactKpiPill(
                      icon: Icons.people_alt_rounded,
                      title: 'النشطة',
                      value: '$activeClientsCount حالة',
                      accent: const Color(0xFF0F766E),
                      onTap: () => _openWindow('clients'),
                    ),
                    const SizedBox(width: 6),
                    _buildCompactKpiPill(
                      icon: Icons.medical_services_rounded,
                      title: 'التمريض',
                      value: _fmtMoney(provider.totalUnpaidCaregiverDues),
                      accent: const Color(0xFFD97706),
                      onTap: () => _openWindow('nurses'),
                    ),
                    const SizedBox(width: 6),
                    _buildCompactKpiPill(
                      icon: Icons.trending_up_rounded,
                      title: 'ربح اليوم',
                      value: _fmtMoney(provider.todayGrossProfit),
                      accent: const Color(0xFF059669),
                      onTap: () => _openWindow('daily_profit'),
                    ),
                    const SizedBox(width: 6),
                    _buildCompactKpiPill(
                      icon: Icons.pie_chart_rounded,
                      title: 'التوزيع (23)',
                      value: _fmtMoney(provider.totalDistributableTreasuryCash),
                      accent: const Color(0xFF6D28D9),
                      onTap: () => _openWindow('profit'),
                    ),
                    const SizedBox(width: 6),
                    _buildCompactKpiPill(
                      icon: Icons.radar_rounded,
                      title: 'الرادار',
                      value: radarAlerts > 0 ? '$radarAlerts إنذار!' : 'آمن ✓',
                      accent: radarAlerts > 0 ? const Color(0xFFDC2626) : const Color(0xFF047857),
                      highlight: radarAlerts > 0,
                      onTap: () => _openWindow('radar'),
                    ),
                    const SizedBox(width: 10),
                    Container(width: 1, height: 26, color: const Color(0xFFCBD5E1)),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => const QuickExcelTransactionDialog(),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00A87E),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.bolt_rounded, size: 14),
                      label: const Text('حركة سريعة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 5),
                    OutlinedButton.icon(
                      onPressed: () => _openWindow('shifts'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F766E),
                        side: const BorderSide(color: Color(0xFF0F766E)),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.edit_calendar_rounded, size: 14),
                      label: const Text('الورديات', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 5),
                    Tooltip(
                      message: 'سحب أحدث نسخة من السحابة',
                      child: IconButton(
                        onPressed: () async {
                          await provider.forcePullOverwriteLocalFromCloud();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم سحب أحدث نسخة من السحابة وتحديث كل النوافذ ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: Color(0xFF059669),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.cloud_download_rounded, size: 18, color: Color(0xFF1D4ED8)),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      ),
                    ),
                    Tooltip(
                      message: 'رصّ النوافذ المفتوحة جنب بعض (مقارنة شباكين)',
                      child: IconButton(
                        onPressed: _tileWindows,
                        icon: const Icon(Icons.grid_view_rounded, size: 18, color: Color(0xFF334155)),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      ),
                    ),
                    Tooltip(
                      message: 'ترتيب متدرج عائم',
                      child: IconButton(
                        onPressed: _cascadeWindows,
                        icon: const Icon(Icons.layers_rounded, size: 18, color: Color(0xFF334155)),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      ),
                    ),
                    Tooltip(
                      message: 'إخفاء شريط الكروت لتكبير مساحة العمل 100%',
                      child: IconButton(
                        onPressed: () => setState(() => _hideKpiBar = true),
                        icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: Color(0xFF475569)),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 2. MULTI-WINDOW DESKTOP CANVAS
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                _canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
                return Container(
                  width: double.infinity,
                  height: double.infinity,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEFF3F8),
                  ),
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      // Subtle empty desktop launcher when all windows are closed/minimized
                      if (sortedVisible.isEmpty)
                        Center(
                          child: Container(
                            width: 480,
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.desktop_windows_rounded, size: 42, color: Color(0xFF0A2540)),
                                const SizedBox(height: 10),
                                const Text(
                                  'سطح مكتب إيليت — نظام النوافذ المتعددة',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'اضغط على أي كارت من كروت النتائج فوق أو من القائمة الجانبية لفتح شباك مستقل، ومن جواه تفتح شبابيك فرعية لإدخال البيانات والتعديل اللحظي.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                                const SizedBox(height: 16),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    ElevatedButton.icon(
                                      onPressed: () => _openWindow('clients'),
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                                      icon: const Icon(Icons.people_alt_rounded, size: 16),
                                      label: const Text('شباك الحالات النشطة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () => _openWindow('nurses'),
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white),
                                      icon: const Icon(Icons.medical_services_rounded, size: 16),
                                      label: const Text('شباك الكوادر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () => _openWindow('treasury'),
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540), foregroundColor: Colors.white),
                                      icon: const Icon(Icons.account_balance_wallet_rounded, size: 16),
                                      label: const Text('شباك الخزينة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Render every open non-minimized window in zIndex order
                      ...sortedVisible.map((w) => _buildFloatingWindow(context, provider, w, isActive: w.id == activeWinId)),
                    ],
                  ),
                );
              },
            ),
          ),

          // 3. WINDOWS-STYLE BOTTOM TASKBAR
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(
              color: Color(0xFF0F1E36),
              border: Border(top: BorderSide(color: Color(0xFF1E3A5F), width: 1)),
            ),
            child: Row(
              children: [
                PopupMenuButton<String>(
                  tooltip: 'فتح شباك جديد',
                  onSelected: (kind) => _openWindow(kind),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'clients', child: Text('📁 شباك الحالات النشطة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    PopupMenuItem(value: 'nurses', child: Text('👩‍⚕️ شباك حسابات الكوادر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    PopupMenuItem(value: 'treasury', child: Text('🏦 شباك الخزينة والمطابقة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    PopupMenuItem(value: 'shifts', child: Text('📅 شباك دفتر الورديات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    PopupMenuItem(value: 'profit', child: Text('📊 شباك تقفيل يوم 23 والشركاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    PopupMenuItem(value: 'daily_profit', child: Text('📈 شباك الربح اليومي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    PopupMenuItem(value: 'radar', child: Text('📡 شباك رادار الحالات والتسريب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    PopupMenuItem(value: 'classic_dashboard', child: Text('📋 شباك لوحة القيادة الكاملة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00D09C),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.window_rounded, size: 15, color: Color(0xFF060B14)),
                        SizedBox(width: 5),
                        Text(
                          '+ فتح شباك',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF060B14)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(width: 1, height: 22, color: const Color(0xFF334155)),
                const SizedBox(width: 8),
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _windows.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final w = _windows[idx];
                      final isFocused = !w.minimized && w.id == activeWinId;
                      return Center(
                        child: InkWell(
                          onTap: () {
                            if (isFocused) {
                              _toggleMinimize(w.id);
                            } else {
                              _focusWindow(w.id);
                            }
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isFocused
                                  ? w.accent
                                  : (w.minimized ? const Color(0xFF1E293B) : const Color(0xFF1E3A5F)),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isFocused
                                    ? Colors.white.withValues(alpha: 0.7)
                                    : (w.minimized ? const Color(0xFF475569) : const Color(0xFF3B82F6).withValues(alpha: 0.4)),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(w.icon, size: 13, color: Colors.white),
                                const SizedBox(width: 5),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 160),
                                  child: Text(
                                    w.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      fontWeight: isFocused ? FontWeight.w900 : FontWeight.bold,
                                      color: w.minimized ? Colors.white70 : Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                InkWell(
                                  onTap: () => _closeWindow(w.id),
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
                const SizedBox(width: 8),
                if (_hideKpiBar) ...[
                  InkWell(
                    onTap: () => setState(() => _hideKpiBar = false),
                    borderRadius: BorderRadius.circular(7),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1D4ED8),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bar_chart_rounded, size: 13, color: Colors.white),
                          SizedBox(width: 4),
                          Text('إظهار الكروت', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  '${_windows.length} شباك مفتوح',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactKpiPill({
    required IconData icon,
    required String title,
    required String value,
    required Color accent,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: highlight ? const Color(0xFFFEF2F2) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: highlight ? const Color(0xFFEF4444) : accent.withValues(alpha: 0.28),
            width: highlight ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: accent),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Colors.grey.shade600, height: 1.1),
                ),
                Text(
                  value,
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: accent, height: 1.2),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingWindow(
    BuildContext context,
    AppProvider provider,
    _DesktopWindow w, {
    required bool isActive,
  }) {
    // Maximized windows fill 100% of the canvas edge-to-edge with zero wasted padding!
    final double left = w.maximized ? 0 : w.x;
    final double top = w.maximized ? 0 : w.y;
    final double width = w.maximized ? _canvasSize.width.clamp(360.0, 4000.0) : w.width;
    final double height = w.maximized ? _canvasSize.height.clamp(300.0, 3000.0) : w.height;
    final double radius = w.maximized ? 0.0 : 14.0;
    final double titleBarH = w.maximized ? 34.0 : 38.0;

    return Positioned(
      key: ValueKey('win_${w.id}'),
      left: left,
      top: top,
      width: width,
      height: height,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown: (_) {
          if (!isActive) _focusWindow(w.id);
        },
        child: Material(
          elevation: w.maximized ? 0 : (isActive ? 14 : 4),
          shadowColor: Colors.black.withValues(alpha: isActive ? 0.28 : 0.14),
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: Clip.antiAlias,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(radius),
              border: w.maximized
                  ? null
                  : Border.all(
                      color: isActive ? w.accent : const Color(0xFFCBD5E1),
                      width: isActive ? 1.8 : 1,
                    ),
            ),
            child: Column(
              children: [
                // Draggable Window Title Bar
                GestureDetector(
                  onDoubleTap: () => _toggleMaximize(w.id),
                  onPanStart: (_) {
                    if (!isActive) _focusWindow(w.id);
                  },
                  onPanUpdate: (details) {
                    if (w.maximized) return;
                    setState(() {
                      w.x = (w.x + details.delta.dx).clamp(0.0, (_canvasSize.width - 120).clamp(0.0, 4000.0));
                      w.y = (w.y + details.delta.dy).clamp(0.0, (_canvasSize.height - 48).clamp(0.0, 3000.0));
                    });
                  },
                  child: Container(
                    height: titleBarH,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isActive
                            ? [w.accent, w.accent.withValues(alpha: 0.85)]
                            : [const Color(0xFF334155), const Color(0xFF475569)],
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(w.icon, size: 15, color: Colors.white),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  w.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  w.levelLabel,
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _winCtrlBtn(
                          _hideKpiBar ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                          _hideKpiBar ? 'إظهار شريط الكروت العلوي' : 'ملء الشاشة الكامل (إخفاء الكروت مؤقتاً)',
                          () => setState(() {
                            w.maximized = true;
                            _hideKpiBar = !_hideKpiBar;
                          }),
                        ),
                        const SizedBox(width: 4),
                        _winCtrlBtn(Icons.remove_rounded, 'تصغير للشريط', () => _toggleMinimize(w.id)),
                        const SizedBox(width: 4),
                        _winCtrlBtn(
                          w.maximized ? Icons.filter_none_rounded : Icons.crop_square_rounded,
                          w.maximized ? 'تصغير لشباك عائم (للمقارنة جنب شباك تاني)' : 'تكبير الشباك ملء الشاشة',
                          () => _toggleMaximize(w.id),
                        ),
                        const SizedBox(width: 4),
                        _winCtrlBtn(Icons.close_rounded, 'إغلاق', () => _closeWindow(w.id), isClose: true),
                      ],
                    ),
                  ),
                ),

                // Window Body + bottom-left RTL resize handle
                Expanded(
                  child: Stack(
                    children: [
                      MediaQuery(
                        data: MediaQuery.of(context).copyWith(size: Size(width, (height - titleBarH).clamp(200.0, 3000.0))),
                        child: _buildWindowContent(context, provider, w),
                      ),
                      if (!w.maximized)
                        Positioned(
                          left: 0,
                          bottom: 0,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.resizeUpLeftDownRight,
                            child: GestureDetector(
                              onPanUpdate: (details) {
                                setState(() {
                                  // Bottom-left handle in RTL: dragging left widens, dragging down heightens
                                  final newW = (w.width - details.delta.dx).clamp(320.0, _canvasSize.width - 12);
                                  final dxApplied = w.width - newW;
                                  w.x = (w.x + dxApplied).clamp(0.0, _canvasSize.width - 120);
                                  w.width = newW;
                                  w.height = (w.height + details.delta.dy).clamp(260.0, _canvasSize.height - 12);
                                });
                              },
                              child: Container(
                                width: 18,
                                height: 18,
                                alignment: Alignment.bottomLeft,
                                padding: const EdgeInsets.all(2),
                                child: Icon(Icons.drag_handle_rounded, size: 13, color: Colors.grey.shade400),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _winCtrlBtn(IconData icon, String tip, VoidCallback onTap, {bool isClose = false}) {
    return Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: isClose ? Colors.red.withValues(alpha: 0.75) : Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 14, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildWindowContent(BuildContext context, AppProvider provider, _DesktopWindow w) {
    switch (w.kind) {
      case 'clients':
        return _buildClientsWindow(context, provider);
      case 'client_detail':
        return _buildClientDetailSubWindow(context, provider, w.entityId ?? '');
      case 'client_payment':
        return _EmbeddedClientPaymentForm(
          clientId: w.entityId ?? '',
          onSaved: () {},
        );
      case 'client_full':
        return _NestedWindowScreen(child: ClientDetailScreen(clientId: w.entityId ?? ''));
      case 'nurses':
        return _buildNursesWindow(context, provider);
      case 'nurse_detail':
        return _buildNurseDetailSubWindow(context, provider, w.entityId ?? '');
      case 'nurse_payout':
        return _EmbeddedNursePayoutForm(
          nurseName: w.entityId ?? '',
          onSaved: () {},
        );
      case 'treasury':
        return _buildTreasuryWindow(context, provider);
      case 'daily_profit':
        return _buildDailyProfitWindow(context, provider);
      case 'profit':
        return const _NestedWindowScreen(child: PartnerSettlementScreen());
      case 'radar':
        return _buildRadarWindow(context, provider);
      case 'shifts':
        return _NestedWindowScreen(child: ShiftDistributionScreen(initialClientId: w.entityId, embedded: true));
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
              if (idx >= 0 && idx < tabKinds.length) {
                _openWindow(tabKinds[idx]);
              }
            },
          ),
        );
      default:
        return const Center(child: Text('نافذة فارغة', style: TextStyle(fontFamily: 'Cairo')));
    }
  }

  // ==================== LEVEL 1: CLIENTS WINDOW ====================
  Widget _buildClientsWindow(BuildContext context, AppProvider provider) {
    final q = _clientsSearch.trim().toLowerCase();
    final list = provider.clients.where((c) {
      if (_clientsActiveOnly && c.status != 'active') return false;
      if (q.isNotEmpty && !c.name.toLowerCase().contains(q) && !(c.nurseAssigned ?? '').toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _clientsSearch = v),
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      decoration: InputDecoration(
                        hintText: 'بحث باسم العميل أو الممرض...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const AddEditClientDialog()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                    label: const Text('جديد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('النشطين فقط', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    selected: _clientsActiveOnly,
                    onSelected: (_) => setState(() => _clientsActiveOnly = true),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text('الكل (${provider.clients.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    selected: !_clientsActiveOnly,
                    onSelected: (_) => setState(() => _clientsActiveOnly = false),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => _openWindow('clients_full'),
                    child: const Text('الشاشة الكاملة ↗', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('لا توجد حالات مطابقة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
              : ListView.separated(
                  padding: const EdgeInsets.all(8),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final c = list[idx];
                    final bal = provider.getClientBalance(c);
                    final days = provider.getClientServedDaysCount(c);
                    final isActive = c.status == 'active';

                    return InkWell(
                      onTap: () => _openWindow('client_detail', entityId: c.id, title: 'ملف الحالة: ${c.name}'),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isActive ? const Color(0xFFCCFBF1) : const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: isActive ? const Color(0xFF0F766E) : Colors.blueGrey,
                              child: Text(
                                c.name.isNotEmpty ? c.name[0] : 'ع',
                                style: const TextStyle(color: Colors.white, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(c.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900)),
                                  Text(
                                    '${c.nurseAssigned ?? "بدون ممرض"} • $days يوم • ${c.dailyPrice.toStringAsFixed(0)} ج/يوم',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  bal > 0.5
                                      ? 'له ${_fmtMoney(bal)}'
                                      : (bal < -0.5 ? 'عليه ${_fmtMoney(bal.abs())}' : 'خالص 0 ج'),
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: bal > 0.5
                                        ? const Color(0xFF059669)
                                        : (bal < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF334155)),
                                  ),
                                ),
                                const Text(
                                  'فتح شباك ↙',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8)),
                                ),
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

  // ==================== LEVEL 2: CLIENT DETAIL SUB-WINDOW ====================
  Widget _buildClientDetailSubWindow(BuildContext context, AppProvider provider, String clientId) {
    final idx = provider.clients.indexWhere((c) => c.id == clientId);
    if (idx == -1) {
      return const Center(child: Text('الحالة غير موجودة', style: TextStyle(fontFamily: 'Cairo')));
    }
    final ClientModel client = provider.clients[idx];
    final bal = provider.getClientBalance(client);
    final days = provider.getClientServedDaysCount(client);
    final paid = provider.getClientTotalPaid(client.id);
    final accrued = provider.getClientAccruedCost(client);
    final nurseName = (client.nurseAssigned ?? '').trim();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // Live Client Balance Summary
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F9FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBAE6FD)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(client.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: client.status == 'active' ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      client.status == 'active' ? 'نشط الآن ✓' : client.statusArabic,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: client.status == 'active' ? const Color(0xFF166534) : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _miniStat(
                      'الرصيد الحالي',
                      bal > 0.5 ? 'له ${_fmtMoney(bal)}' : (bal < -0.5 ? 'عليه ${_fmtMoney(bal.abs())}' : 'خالص 0 ج'),
                      bal >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _miniStat('الأيام (${client.dailyPrice.toStringAsFixed(0)} ج)', '$days يوم', const Color(0xFF1D4ED8)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: _miniStat('إجمالي المدفوع', _fmtMoney(paid), const Color(0xFF0F766E))),
                  const SizedBox(width: 6),
                  Expanded(child: _miniStat('قيمة الخدمة', _fmtMoney(accrued), const Color(0xFF334155))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'افتح شباك فرعي لإدخال البيانات أو المراجعة:',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF334155)),
        ),
        const SizedBox(height: 8),
        _subWindowLauncherBtn(
          icon: Icons.payments_rounded,
          label: 'فتح شباك تسجيل دفعة تحصيل (${client.name})',
          color: const Color(0xFF059669),
          isPrimary: true,
          onTap: () => _openWindow('client_payment', entityId: client.id, title: 'تحصيل دفعة — ${client.name}'),
        ),
        const SizedBox(height: 7),
        _subWindowLauncherBtn(
          icon: Icons.table_chart_rounded,
          label: 'فتح جدول حسابات الحالة التفاعلي (أيام + دفعات)',
          color: const Color(0xFF0F766E),
          onTap: () => showDialog(context: context, builder: (_) => ClientMatrixLedgerDialog(clientId: client.id)),
        ),
        const SizedBox(height: 7),
        _subWindowLauncherBtn(
          icon: Icons.edit_calendar_rounded,
          label: 'فتح شباك دفتر توزيع الورديات (${client.name})',
          color: const Color(0xFF1D4ED8),
          onTap: () => _openWindow('shifts', entityId: client.id, title: 'دفتر الورديات — ${client.name}'),
        ),
        if (nurseName.isNotEmpty) ...[
          const SizedBox(height: 7),
          _subWindowLauncherBtn(
            icon: Icons.badge_rounded,
            label: 'فتح شباك الممرضة المكلّفة: $nurseName',
            color: const Color(0xFFD97706),
            onTap: () => _openWindow('nurse_detail', entityId: nurseName, title: 'حساب الممرضة: $nurseName'),
          ),
        ],
        const SizedBox(height: 7),
        _subWindowLauncherBtn(
          icon: Icons.tune_rounded,
          label: 'تعديل وضع الحالة وتواريخ التشغيل/الوقف',
          color: const Color(0xFF6D28D9),
          onTap: () => showDialog(context: context, builder: (_) => ClientStatusDatesDialog(client: client)),
        ),
        const SizedBox(height: 7),
        _subWindowLauncherBtn(
          icon: Icons.folder_open_rounded,
          label: 'فتح الملف التفصيلي الكامل في شباك مستقل',
          color: const Color(0xFF0A2540),
          onTap: () => _openWindow('client_full', entityId: client.id, title: 'الملف الكامل — ${client.name}'),
        ),
      ],
    );
  }

  // ==================== LEVEL 1: NURSES WINDOW ====================
  Widget _buildNursesWindow(BuildContext context, AppProvider provider) {
    final q = _nursesSearch.trim().toLowerCase();
    final nurses = provider.allNurseNames
        .where((name) => q.isEmpty || name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => provider.getNurseRemainingBalance(b).compareTo(provider.getNurseRemainingBalance(a)));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _nursesSearch = v),
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    hintText: 'بحث باسم الممرض/ة...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: () => _openWindow('nurse_accounts_full'),
                child: const Text('الشاشة الكاملة ↗', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: nurses.isEmpty
              ? const Center(child: Text('لا يوجد كوادر مطابقة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
              : ListView.separated(
                  padding: const EdgeInsets.all(8),
                  itemCount: nurses.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final name = nurses[idx];
                    final rem = provider.getNurseRemainingBalance(name);
                    final earned = provider.getNurseTotalEarned(name);
                    final adv = provider.getNurseTotalAdvances(name);

                    return InkWell(
                      onTap: () => _openWindow('nurse_detail', entityId: name, title: 'حساب الممرضة: $name'),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
                                  Text(
                                    'أجر: ${_fmtMoney(earned)} • سلف: ${_fmtMoney(adv)}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF78350F)),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  rem > 0.5
                                      ? 'له ${_fmtMoney(rem)}'
                                      : (rem < -0.5 ? 'عليه ${_fmtMoney(rem.abs())}' : 'خالص 0 ج'),
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: rem > 0.5
                                        ? const Color(0xFFB45309)
                                        : (rem < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF059669)),
                                  ),
                                ),
                                const Text('فتح شباك ↙', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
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

  // ==================== LEVEL 2: NURSE DETAIL SUB-WINDOW ====================
  Widget _buildNurseDetailSubWindow(BuildContext context, AppProvider provider, String nurseName) {
    final earned = provider.getNurseTotalEarned(nurseName);
    final paid = provider.getNurseTotalPayouts(nurseName);
    final adv = provider.getNurseTotalAdvances(nurseName);
    final rem = provider.getNurseRemainingBalance(nurseName);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFCD34D)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nurseName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _miniStat(
                      'صافي الحساب',
                      rem > 0.5 ? 'له ${_fmtMoney(rem)}' : (rem < -0.5 ? 'عليه ${_fmtMoney(rem.abs())}' : 'خالص 0 ج'),
                      rem > 0.5 ? const Color(0xFFB45309) : (rem < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF059669)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: _miniStat('إجمالي الأجر', _fmtMoney(earned), const Color(0xFF0F172A))),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: _miniStat('المنصرف', _fmtMoney(paid), const Color(0xFF0F766E))),
                  const SizedBox(width: 6),
                  Expanded(child: _miniStat('السلف', _fmtMoney(adv), const Color(0xFFDC2626))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _subWindowLauncherBtn(
          icon: Icons.volunteer_activism_rounded,
          label: 'فتح شباك صرف مستحقات أو سلفة ($nurseName)',
          color: const Color(0xFFEA580C),
          isPrimary: true,
          onTap: () => _openWindow('nurse_payout', entityId: nurseName, title: 'صرف / سلفة — $nurseName'),
        ),
        const SizedBox(height: 7),
        _subWindowLauncherBtn(
          icon: Icons.table_chart_rounded,
          label: 'فتح جدول حسابات الممرضة التفاعلي',
          color: const Color(0xFF0F766E),
          onTap: () => showDialog(context: context, builder: (_) => CaregiverMatrixLedgerDialog(nurseName: nurseName)),
        ),
        const SizedBox(height: 7),
        _subWindowLauncherBtn(
          icon: Icons.scale_rounded,
          label: 'ضبط وتسوية حساب الممرضة يدوياً',
          color: const Color(0xFF1D4ED8),
          onTap: () => showDialog(context: context, builder: (_) => ManualAdjustCaregiverBalanceDialog(nurseName: nurseName)),
        ),
        const SizedBox(height: 7),
        _subWindowLauncherBtn(
          icon: Icons.assignment_ind_rounded,
          label: 'فتح شاشة حسابات التمريض الكاملة',
          color: const Color(0xFF334155),
          onTap: () => _openWindow('nurse_accounts_full'),
        ),
      ],
    );
  }

  // ==================== LEVEL 1: TREASURY WINDOW ====================
  Widget _buildTreasuryWindow(BuildContext context, AppProvider provider) {
    final dateFmt = DateFormat('MM/dd');
    final recentItems = <({DateTime date, String title, double amount, bool isIncome})>[
      ...provider.payments.map((p) => (
            date: p.paymentDate,
            title: p.amount < 0 ? 'رد رصيد: ${p.clientName}' : 'تحصيل: ${p.clientName}',
            amount: p.amount.abs(),
            isIncome: p.amount >= 0,
          )),
      ...provider.expenses.map((e) => (
            date: e.expenseDate,
            title: e.title,
            amount: e.amount,
            isIncome: false,
          )),
    ]..sort((a, b) => b.date.compareTo(a.date));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: _miniStat('🏦 البنك', _fmtMoney(provider.currentBankBalance), const Color(0xFF1E3A8A))),
                  const SizedBox(width: 6),
                  Expanded(child: _miniStat('📱 المحفظة', _fmtMoney(provider.currentWalletBalance), const Color(0xFF0F766E))),
                  const SizedBox(width: 6),
                  Expanded(child: _miniStat('💵 الكاش', _fmtMoney(provider.currentCashBalance), const Color(0xFF059669))),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const TreasuryMovementsDialog()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0A2540),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    icon: const Icon(Icons.balance_rounded, size: 15),
                    label: const Text('سجل الخزينة ومطابقة البنك ⚖️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const DailyReconciliationDialog()),
                    icon: const Icon(Icons.lock_clock_rounded, size: 15),
                    label: const Text('تقفيل الدرج', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showDialog(context: context, builder: (_) => const ExpenseDialog()),
                    icon: const Icon(Icons.add_card_rounded, size: 15),
                    label: const Text('+ مصروف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(8),
            itemCount: recentItems.take(25).length,
            separatorBuilder: (_, __) => const SizedBox(height: 5),
            itemBuilder: (_, idx) {
              final item = recentItems[idx];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: item.isIncome ? const Color(0xFFF0FDF4) : const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: item.isIncome ? const Color(0xFFBBF7D0) : const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    Icon(
                      item.isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                      size: 15,
                      color: item.isIncome ? const Color(0xFF15803D) : const Color(0xFFDC2626),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${item.title} (${dateFmt.format(item.date)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${item.isIncome ? '+' : '-'}${_fmtMoney(item.amount)}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: item.isIncome ? const Color(0xFF15803D) : const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ==================== LEVEL 1: DAILY PROFIT WINDOW ====================
  Widget _buildDailyProfitWindow(BuildContext context, AppProvider provider) {
    final shifts = provider.todayEffectiveShifts;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: _miniStat('صافي ربح ورديات اليوم', _fmtMoney(provider.todayGrossProfit), const Color(0xFF059669)),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => showDialog(context: context, builder: (_) => const DailyProfitTableDialog()),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                icon: const Icon(Icons.table_chart_rounded, size: 15),
                label: const Text('جدول التفصيل ↗', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: () => showDialog(context: context, builder: (_) => const DistributableProfitDialog()),
                icon: const Icon(Icons.fact_check_outlined, size: 15),
                label: const Text('تفصيل الربح (B49)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: shifts.isEmpty
              ? const Center(child: Text('لا توجد ورديات اليوم', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
              : ListView.separated(
                  padding: const EdgeInsets.all(8),
                  itemCount: shifts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 5),
                  itemBuilder: (_, idx) {
                    final s = shifts[idx];
                    return Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${s.clientName} • ${s.nurseName}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                                Text(
                                  'عميل: ${s.clientPrice.toStringAsFixed(0)} ج − ممرض: ${s.nursePrice.toStringAsFixed(0)} ج',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '+${_fmtMoney(s.companyDayProfit)}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF059669)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ==================== LEVEL 1: RADAR WINDOW ====================
  Widget _buildRadarWindow(BuildContext context, AppProvider provider) {
    final alerts = provider.activeLeakageAlerts;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: alerts.isEmpty ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: alerts.isEmpty ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5)),
            ),
            child: Row(
              children: [
                Icon(Icons.radar_rounded, color: alerts.isEmpty ? const Color(0xFF059669) : const Color(0xFFDC2626), size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    alerts.isEmpty
                        ? 'رادار حماية الحالات نشط بالكامل — لا توجد أي إنذارات تسريب حالياً ✓'
                        : 'يوجد ${alerts.length} إنذار تسريب/مخالفة نشط يتطلب مراجعة فورية!',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: alerts.isEmpty ? const Color(0xFF065F46) : const Color(0xFF991B1B),
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => showDialog(context: context, builder: (_) => const LeakageRadarDialog()),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('لوحة الرادار الكاملة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: alerts.isEmpty
                ? const Center(
                    child: Text(
                      'كل الحالات المتوقفة والنشطة تحت المراقبة التلقائية بالـ GPS والإشعارات الفورية 🛡️',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    ),
                  )
                : ListView.separated(
                    itemCount: alerts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final a = alerts[idx];
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${a.nurseName} ← ${a.clientName}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF991B1B))),
                            Text(
                              'المسافة: ${a.distanceMeters.toStringAsFixed(0)} متر • ${DateFormat('yyyy/MM/dd HH:mm').format(a.detectedAt)}',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7F1D1D)),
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
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
          const SizedBox(height: 2),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }

  Widget _subWindowLauncherBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    if (isPrimary) {
      return ElevatedButton.icon(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800)),
      );
    }
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.45)),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      icon: Icon(icon, size: 17),
      label: Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
    );
  }
}

/// غلاف آمن لعرض أي شاشة Flutter كاملة داخل نافذة مستقلة بدون أن يغلق زر الرجوع HomeScreen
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

/// شباك إدخال بيانات حقيقي (المستوى 3): تسجيل دفعة تحصيل لعميل مع تسميع لحظي في كل النوافذ والخزينة
class _EmbeddedClientPaymentForm extends StatefulWidget {
  final String clientId;
  final VoidCallback onSaved;

  const _EmbeddedClientPaymentForm({required this.clientId, required this.onSaved});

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
    if (idx == -1) {
      return const Center(child: Text('الحالة غير موجودة', style: TextStyle(fontFamily: 'Cairo')));
    }
    final client = provider.clients[idx];
    final bal = provider.getClientBalance(client);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFA7F3D0)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('العميل: ${client.name}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
              Text(
                bal >= 0 ? 'له ${bal.toStringAsFixed(0)} ج' : 'عليه ${bal.abs().toStringAsFixed(0)} ج',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: bal >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amountCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900),
          decoration: InputDecoration(
            labelText: 'المبلغ المحصّل (ج.م)',
            labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            suffixText: 'ج.م',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _channel,
          decoration: InputDecoration(
            labelText: 'قناة التحصيل (الخزينة)',
            labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          items: const [
            DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            DropdownMenuItem(value: 'wallet', child: Text('📱 المحفظة الإلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            DropdownMenuItem(value: 'cash', child: Text('💵 الخزينة النقدية (كاش)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
          ],
          onChanged: (v) => setState(() => _channel = v ?? 'bank'),
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2024),
              lastDate: DateTime(2030),
            );
            if (picked != null) setState(() => _date = picked);
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'تاريخ التحصيل',
              labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              suffixIcon: const Icon(Icons.calendar_today_rounded, size: 18),
            ),
            child: Text(DateFormat('yyyy/MM/dd').format(_date), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _notesCtrl,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            labelText: 'ملاحظات (اختياري)',
            labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: _saving
              ? null
              : () async {
                  final amt = double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
                  if (amt <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('يرجى كتابة مبلغ صحيح أكبر من الصفر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    );
                    return;
                  }
                  setState(() => _saving = true);
                  await provider.recordPayment(
                    clientId: client.id,
                    amount: amt,
                    paymentDate: _date,
                    paymentChannel: _channel,
                    notes: _notesCtrl.text.trim(),
                  );
                  if (mounted) {
                    _amountCtrl.clear();
                    _notesCtrl.clear();
                    setState(() => _saving = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('تم تسجيل تحصيل +${amt.toStringAsFixed(0)} ج.م من ${client.name} وتحديث كل النوافذ والخزينة لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: const Color(0xFF059669),
                      ),
                    );
                    widget.onSaved();
                  }
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(Icons.check_circle_rounded),
          label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الدفعة وتحديث الكروت لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}

/// شباك إدخال بيانات حقيقي (المستوى 3): صرف مستحقات أو سلفة لمقدم خدمة مع حماية التكرار وتحديث لحظي
class _EmbeddedNursePayoutForm extends StatefulWidget {
  final String nurseName;
  final VoidCallback onSaved;

  const _EmbeddedNursePayoutForm({required this.nurseName, required this.onSaved});

  @override
  State<_EmbeddedNursePayoutForm> createState() => _EmbeddedNursePayoutFormState();
}

class _EmbeddedNursePayoutFormState extends State<_EmbeddedNursePayoutForm> {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _type = 'payout'; // 'payout' or 'advance'
  String _channel = 'bank';
  final DateTime _date = DateTime.now();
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

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(widget.nurseName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900))),
              Text(
                rem >= 0 ? 'له ${rem.toStringAsFixed(0)} ج' : 'عليه ${rem.abs().toStringAsFixed(0)} ج',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: rem >= 0 ? const Color(0xFFB45309) : const Color(0xFFDC2626)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                label: const Center(child: Text('صرف مستحقات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                selected: _type == 'payout',
                onSelected: (_) => setState(() => _type = 'payout'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                label: const Center(child: Text('سلفة تمريض', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                selected: _type == 'advance',
                onSelected: (_) => setState(() => _type = 'advance'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amountCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900),
          decoration: InputDecoration(
            labelText: 'المبلغ المنصرف (ج.م)',
            labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            suffixText: 'ج.م',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _channel,
          decoration: InputDecoration(
            labelText: 'قناة الصرف',
            labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          items: const [
            DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            DropdownMenuItem(value: 'wallet', child: Text('📱 المحفظة الإلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            DropdownMenuItem(value: 'cash', child: Text('💵 الخزينة النقدية (كاش)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
          ],
          onChanged: (v) => setState(() => _channel = v ?? 'bank'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _notesCtrl,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            labelText: 'ملاحظات (اختياري)',
            labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: _saving
              ? null
              : () async {
                  final amt = double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
                  if (amt <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('يرجى كتابة مبلغ صحيح أكبر من الصفر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    );
                    return;
                  }
                  final dup = provider.findDuplicateSameDayNurseTx(
                    nurseName: widget.nurseName,
                    amount: amt,
                    date: _date,
                    type: _type,
                  );
                  if (dup != null && mounted) {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => Directionality(
                        textDirection: TextDirection.rtl,
                        child: AlertDialog(
                          title: const Text('تنبيه: احتمال صرف مكرر اليوم!', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                          content: Text(
                            'تم تسجيل نفس المبلغ (${dup.amount.toStringAsFixed(0)} ج.م) لـ "${widget.nurseName}" اليوم بالفعل! هل أنت متأكد من تسجيل حركة جديدة؟',
                            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo'))),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white),
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('نعم، سجلها', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (ok != true) return;
                  }

                  setState(() => _saving = true);
                  await provider.recordNurseTransaction(
                    nurseName: widget.nurseName,
                    amount: amt,
                    date: _date,
                    type: _type,
                    paymentChannel: _channel,
                    notes: _notesCtrl.text.trim(),
                  );
                  if (mounted) {
                    _amountCtrl.clear();
                    _notesCtrl.clear();
                    setState(() => _saving = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('تم تسجيل الصرف (${amt.toStringAsFixed(0)} ج.م) لـ ${widget.nurseName} وتحديث الخزينة والمستحقات لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: const Color(0xFFEA580C),
                      ),
                    );
                    widget.onSaved();
                  }
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEA580C),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(Icons.check_circle_rounded),
          label: Text(_saving ? 'جارٍ الصرف...' : 'تأكيد الصرف وتحديث الخزينة لحظياً ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}
