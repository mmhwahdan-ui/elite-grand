import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/user_model.dart';
import '../providers/app_provider.dart';
import '../services/cloud_sync_service.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cloud_settings_dialog.dart';
import '../widgets/notifications_dialog.dart';
import 'dashboard_screen.dart';
import 'clients_list_screen.dart';
import 'revenues_screen.dart';
import 'expenses_screen.dart';
import 'financial_reports_screen.dart';
import 'users_permissions_screen.dart';
import 'weekly_monthly_settlement_screen.dart';
import 'login_screen.dart';
import 'nurse_accounts_screen.dart';
import 'partner_settlement_screen.dart';
import 'caregivers_screen.dart';
import 'team_chat_screen.dart';
import 'nurse_portal_screen.dart';
import 'case_offers_screen.dart';
import 'shift_distribution_screen.dart';
import '../widgets/quick_access_hub_dialog.dart';
import '../widgets/font_size_dialog.dart';
import '../widgets/management_instructions_dialog.dart';
import '../widgets/all_users_passwords_dialog.dart';
import '../widgets/daily_reconciliation_dialog.dart';
import '../widgets/edit_company_dialog.dart';
import '../widgets/leakage_radar_dialog.dart';
import '../widgets/leakage_radar_test_dialog.dart';
import '../widgets/live_presence_dialog.dart';
import '../widgets/desktop_windows_workspace.dart';
import '../widgets/daily_summary_dialog.dart';
import '../widgets/financial_control_panel_dialog.dart';
import '../widgets/dues_requests_dialog.dart';
import '../widgets/smart_user_guide_dialog.dart';
import '../widgets/smart_assistant_dialog.dart';
import '../widgets/draggable_floating_button.dart';
import '../data/app_guide_data.dart';
import '../services/pwa_install_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _dismissedNotifBanner = false;
  bool _windowsMode = true;
  bool _showDesktopSidebarInWindowsMode = false;
  bool _hasFullScreenWindow = false;
  final DesktopWindowsController _windowsController = DesktopWindowsController();
  Timer? _onlineBadgeTimer;

  @override
  void dispose() {
    _onlineBadgeTimer?.cancel();
    _windowsController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // تحديث عداد «أونلاين» كل 30 ثانية ليبقى الشريط العلوي مطابقاً 100% لنافذة المتواجدين الآن
    _onlineBadgeTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        PwaInstallService.promptNotificationsOnFirstStandaloneOpen(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    if (provider.isNurse) {
      return const NursePortalScreen();
    }
    final currentUser = provider.currentUser;

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 850;
    final isDesktopWindowsActive = !isMobile && screenWidth >= 900 && _windowsMode;
    final hideChromeForFullScreenWindow = isDesktopWindowsActive && _hasFullScreenWindow;

    // Lazy active screen builder: renders ONLY the currently visible tab
    // instead of building/rebuilding all 9 heavy screens simultaneously on every tap!
    const int totalTabs = 9;
    if (_currentIndex >= totalTabs) {
      _currentIndex = 0;
    }

    Widget buildCurrentScreen() {
      switch (_currentIndex) {
        case 0:
          return DashboardScreen(onNavigateTab: (idx) => setState(() => _currentIndex = idx));
        case 1:
          return const ClientsListScreen();
        case 2:
          return const CaregiversScreen();
        case 3:
          return const CaseOffersScreen();
        case 4:
          return const TeamChatScreen();
        case 5:
          return _buildAuthorizedScreen(
            isAuthorized: provider.canRecordPayment || provider.canViewFinancialReports || provider.isManager,
            screen: const RevenuesScreen(),
            title: 'الإيرادات والتحصيلات',
          );
        case 6:
          return _buildAuthorizedScreen(
            isAuthorized: provider.canRecordExpense || provider.isManager,
            screen: const ExpensesScreen(),
            title: 'المصروفات والسلفيات',
          );
        case 7:
          return _buildAuthorizedScreen(
            isAuthorized: provider.canViewFinancialReports || provider.isManager,
            screen: const FinancialReportsScreen(),
            title: 'التقارير والأرباح',
          );
        case 8:
          return _buildAuthorizedScreen(
            isAuthorized: provider.canManagePermissions || provider.isManager,
            screen: const UsersPermissionsScreen(),
            title: 'إدارة الصلاحيات',
          );
        default:
          return DashboardScreen(onNavigateTab: (idx) => setState(() => _currentIndex = idx));
      }
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        key: _scaffoldKey,
        drawer: isMobile ? Drawer(backgroundColor: const Color(0xFF0F1E36), child: _buildSidebarContent(context, provider, isDrawer: true)) : null,
        appBar: hideChromeForFullScreenWindow
            ? null
            : AppBar(
          titleSpacing: isMobile ? 8 : 16,
          leading: isMobile
              ? IconButton(
                  icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 24),
                  tooltip: 'القائمة الرئيسية',
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                )
              : (isDesktopWindowsActive
                  ? IconButton(
                      icon: Icon(
                        _showDesktopSidebarInWindowsMode ? Icons.menu_open_rounded : Icons.menu_rounded,
                        color: Colors.white,
                        size: 23,
                      ),
                      tooltip: _showDesktopSidebarInWindowsMode ? 'إخفاء القائمة الجانبية (توسيع الشاشة)' : 'إظهار القائمة الجانبية',
                      onPressed: () => setState(() => _showDesktopSidebarInWindowsMode = !_showDesktopSidebarInWindowsMode),
                    )
                  : null),
          title: InkWell(
            onTap: () {
              showDialog(
                context: context,
                builder: (_) => const EditCompanyDialog(),
              );
            },
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFC59B6D), width: 1.2),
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                provider.companyName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: isMobile ? 13.5 : 15, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.white),
                              ),
                            ),
                            if (!isMobile) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.edit_outlined, size: 12, color: Color(0xFFC59B6D)),
                            ],
                          ],
                        ),
                        if (!isMobile)
                          Text(
                            provider.companySubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: Color(0xFFC59B6D), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            // Desktop Multi-Window Mode Toggle (Windows ERP <-> Classic Mode)
            if (!isMobile && screenWidth >= 900) ...[
              Tooltip(
                message: _windowsMode
                    ? 'أنت الآن في وضع النوافذ المتعددة (Windows) — اضغط للرجوع للوضع الكلاسيكي'
                    : 'تفعيل وضع النوافذ المتعددة (Windows ERP) لفتح كذا شباك جنب بعض',
                child: InkWell(
                  onTap: () => setState(() => _windowsMode = !_windowsMode),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _windowsMode
                          ? const Color(0xFF00D09C).withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _windowsMode ? const Color(0xFF00D09C) : Colors.white54,
                        width: 1.3,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _windowsMode ? Icons.desktop_windows_rounded : Icons.view_agenda_rounded,
                          size: 15,
                          color: _windowsMode ? const Color(0xFF00D09C) : Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _windowsMode ? 'وضع النوافذ ✓' : 'وضع النوافذ',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],

            // Caregiver Dues Requests Alert Pill (Visible to ALL management users whenever pending requests exist!)
            if (provider.pendingDuesRequestsCount > 0) ...[
              Tooltip(
                message: 'طلبات صرف مستحقات مرسلة من مقدمي الخدمة — اضغط للمراجعة والاعتماد',
                child: InkWell(
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (_) => const DuesRequestsDialog(),
                    );
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 10, vertical: 6),
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white, width: 1.3),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.request_quote_rounded, size: 15, color: Color(0xFF060B14)),
                        const SizedBox(width: 4),
                        Text(
                          isMobile ? '${provider.pendingDuesRequestsCount} طلب' : '💰 ${provider.pendingDuesRequestsCount} طلب مستحقات',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFF060B14)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(width: isMobile ? 4 : 6),
            ],

            // Radar Alert Badge in AppBar (always visible if active alerts exist)
            if (provider.activeLeakageAlertsCount > 0) ...[
              InkWell(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (_) => const LeakageRadarDialog(),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: isMobile ? 7 : 10, vertical: 5),
                  margin: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.redAccent, width: 1.3),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.radar_rounded, size: 15, color: Colors.redAccent),
                      const SizedBox(width: 4),
                      Text(
                        isMobile ? '${provider.activeLeakageAlertsCount}' : '${provider.activeLeakageAlertsCount} إنذار تسريب!',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: isMobile ? 4 : 8),
            ],

            if (isMobile) ...[
              // Mobile: clean, uncrowded Quick Tools Menu (keeps company name 100% legible!)
              PopupMenuButton<String>(
                tooltip: 'أدوات النظام السريعة ⚡',
                onSelected: (val) async {
                  if (val == 'guide') {
                    showDialog(context: context, builder: (_) => const SmartUserGuideDialog());
                  } else if (val == 'rules') {
                    showDialog(context: context, builder: (_) => const FinancialControlPanelDialog());
                  } else if (val == 'daily_summary') {
                    showDialog(context: context, builder: (_) => const DailySummaryDialog());
                  } else if (val == 'quick_hub') {
                    showDialog(context: context, builder: (_) => const QuickAccessHubDialog(initialTab: 0));
                  } else if (val == 'online') {
                    showDialog(context: context, builder: (_) => const LivePresenceDialog());
                  } else if (val == 'cloud') {
                    showDialog(context: context, builder: (_) => const CloudSettingsDialog());
                  } else if (val == 'sync_now') {
                    await provider.syncWithCloud();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم تحديث البيانات من السحابة فوراً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          duration: Duration(seconds: 1),
                          backgroundColor: AppTheme.accent,
                        ),
                      );
                    }
                  } else if (val == 'font') {
                    showDialog(context: context, builder: (_) => const FontSizeDialog());
                  } else if (val == 'install') {
                    PwaInstallService.handleInstallClick(context);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D09C),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.grid_view_rounded, size: 15, color: Color(0xFF060B14)),
                      SizedBox(width: 4),
                      Text('أدوات', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF060B14))),
                    ],
                  ),
                ),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'quick_hub',
                    child: Row(children: [Icon(Icons.bolt_rounded, color: Color(0xFF0F766E), size: 18), SizedBox(width: 8), Text('⚡ وصول سريع وPDF وواتساب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                  ),
                  const PopupMenuItem(
                    value: 'guide',
                    child: Row(children: [Icon(Icons.menu_book_rounded, color: Color(0xFF0D9488), size: 18), SizedBox(width: 8), Text('📖 دليل الاستخدام المصوّر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                  ),
                  if (provider.isManager)
                    const PopupMenuItem(
                      value: 'daily_summary',
                      child: Row(children: [Icon(Icons.fact_check_rounded, color: Color(0xFFB45309), size: 18), SizedBox(width: 8), Text('📋 ملخص اليوم والتراجع (وهدان)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                    ),
                  if (provider.canManageFinancialRules)
                    const PopupMenuItem(
                      value: 'rules',
                      child: Row(children: [Icon(Icons.tune_rounded, color: Color(0xFF0F766E), size: 18), SizedBox(width: 8), Text('⚙️ القواعد المالية والأقساط', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                    ),
                  PopupMenuItem(
                    value: 'online',
                    child: Row(children: [const Icon(Icons.circle, color: Color(0xFF10B981), size: 14), const SizedBox(width: 10), Text('🟢 المتواجدون أونلاين (${provider.onlineCaregiversCount})', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                  ),
                  PopupMenuItem(
                    value: 'cloud',
                    child: Row(children: [Icon(_getSyncIcon(provider.syncStatus, hasPending: provider.hasPendingOfflineSync), color: const Color(0xFF0284C7), size: 18), const SizedBox(width: 8), Text('☁️ السحابة: ${_getSyncTitle(provider.syncStatus, hasPending: provider.hasPendingOfflineSync)}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                  ),
                  const PopupMenuItem(
                    value: 'sync_now',
                    child: Row(children: [Icon(Icons.sync_rounded, color: Color(0xFF1D4ED8), size: 18), SizedBox(width: 8), Text('🔄 تحديث فوري من السحابة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                  ),
                  PopupMenuItem(
                    value: 'font',
                    child: Row(children: [const Icon(Icons.format_size_rounded, color: Color(0xFF334155), size: 18), const SizedBox(width: 8), Text('🅰️ حجم الخط (${provider.fontScaleLabel})', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                  ),
                  if (!PwaInstallService.isStandalone())
                    const PopupMenuItem(
                      value: 'install',
                      child: Row(children: [Icon(Icons.install_mobile_rounded, color: Color(0xFF059669), size: 18), SizedBox(width: 8), Text('📲 تثبيت البرنامج على الهاتف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))]),
                    ),
                ],
              ),
              const SizedBox(width: 2),
            ] else ...[
              // Desktop full toolbar
              Tooltip(
                message: 'دليل الاستخدام المصوّر بالعامية (شامل كل الشاشات وطرق التعديل)',
                child: InkWell(
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (_) => const SmartUserGuideDialog(),
                    );
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: provider.hasUnseenGuideUpdate ? const Color(0xFF00D09C) : Colors.white38,
                        width: provider.hasUnseenGuideUpdate ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.menu_book_rounded, size: 15, color: Color(0xFF5EEAD4)),
                        const SizedBox(width: 4),
                        const Text(
                          '📖 الدليل',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Colors.white),
                        ),
                        if (provider.hasUnseenGuideUpdate) ...[
                          const SizedBox(width: 4),
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(color: Color(0xFF00D09C), shape: BoxShape.circle),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              if (provider.canManageFinancialRules) ...[
                Tooltip(
                  message: 'لوحة ضبط القواعد المالية، قروض وأقساط الشركاء، وتصفير الأرصدة (وهدان + زيزو)',
                  child: InkWell(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (_) => const FinancialControlPanelDialog(),
                      );
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F766E).withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF5EEAD4), width: 1.3),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tune_rounded, size: 15, color: Color(0xFF5EEAD4)),
                          SizedBox(width: 5),
                          Text(
                            '⚙️ القواعد المالية',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],

              if (provider.isManager) ...[
                Tooltip(
                  message: 'ملخص اليوم — مين عمل إيه وإمتى + إلغاء وإعادة لأصله (حصري لـ أ/ وهدان)',
                  child: InkWell(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (_) => const DailySummaryDialog(),
                      );
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFC59B6D).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFFDE68A), width: 1.3),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.fact_check_rounded, size: 15, color: Color(0xFFFDE68A)),
                          SizedBox(width: 5),
                          Text(
                            '📋 ملخص اليوم',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],

              if (!PwaInstallService.isStandalone()) ...[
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
                        Text(
                          'تثبيت البرنامج',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],

              IconButton(
                icon: const Icon(Icons.format_size_rounded, color: Colors.white, size: 21),
                tooltip: 'التحكم في حجم الخط 🅰️ (${provider.fontScaleLabel})',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const FontSizeDialog(),
                  );
                },
              ),
              const SizedBox(width: 4),

              InkWell(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (_) => const QuickAccessHubDialog(initialTab: 0),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D09C),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, size: 16, color: Color(0xFF060B14)),
                      SizedBox(width: 4),
                      Text(
                        'وصول سريع وPDF',
                        style: TextStyle(fontSize: 11, fontFamily: 'Cairo', color: Color(0xFF060B14), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              InkWell(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (_) => const CloudSettingsDialog(),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _getSyncBorderColor(provider.syncStatus, hasPending: provider.hasPendingOfflineSync),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _getSyncIcon(provider.syncStatus, hasPending: provider.hasPendingOfflineSync),
                        size: 16,
                        color: _getSyncBorderColor(provider.syncStatus, hasPending: provider.hasPendingOfflineSync),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _getSyncTitle(provider.syncStatus, hasPending: provider.hasPendingOfflineSync),
                        style: const TextStyle(fontSize: 11, fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              IconButton(
                icon: const Icon(Icons.sync, color: Colors.white),
                tooltip: 'تحديث فوري للبيانات من السحابة',
                onPressed: () async {
                  await provider.syncWithCloud();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تحديث البيانات من السحابة فوراً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        duration: Duration(seconds: 1),
                        backgroundColor: AppTheme.accent,
                      ),
                    );
                  }
                },
              ),

              InkWell(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (_) => const LivePresenceDialog(),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: provider.onlineCaregiversCount > 0
                        ? const Color(0xFF059669).withOpacity(0.25)
                        : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: provider.onlineCaregiversCount > 0
                          ? const Color(0xFF10B981)
                          : Colors.white24,
                      width: 1.3,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: provider.onlineCaregiversCount > 0
                              ? const Color(0xFF10B981)
                              : Colors.grey,
                          shape: BoxShape.circle,
                          boxShadow: provider.onlineCaregiversCount > 0
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFF10B981).withOpacity(0.8),
                                    blurRadius: 6,
                                    spreadRadius: 2,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        provider.onlineCaregiversCount > 0 ? '${provider.onlineCaregiversCount} أونلاين 🟢' : 'لا يوجد أونلاين',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Cairo',
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],

            // Notifications Bell Button
            IconButton(
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.notifications_rounded, color: Colors.white, size: 22),
                  if (provider.unreadNotificationsCount > 0)
                    Positioned(
                      top: -4,
                      right: -4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '${provider.unreadNotificationsCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Cairo',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
              tooltip: 'الإشعارات وتنبيهات الدخول',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => const NotificationsDialog(),
                );
              },
            ),
            const SizedBox(width: 6),

            // User Profile / Settings Menu
            PopupMenuButton<String>(
              onSelected: (val) async {
                if (val == 'company') {
                  showDialog(
                    context: context,
                    builder: (_) => const EditCompanyDialog(),
                  );
                } else if (val == 'password') {
                  _showChangePasswordDialog(context, provider, currentUser);
                } else if (val == 'switch') {
                  await provider.logout();
                  if (context.mounted) {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  }
                } else if (val == 'all_passwords') {
                  showDialog(
                    context: context,
                    builder: (_) => const AllUsersPasswordsDialog(),
                  );
                } else if (val == 'cloud') {
                  showDialog(
                    context: context,
                    builder: (_) => const CloudSettingsDialog(),
                  );
                } else if (val == 'reconciliation') {
                  showDialog(
                    context: context,
                    builder: (_) => const DailyReconciliationDialog(),
                  );
                } else if (val == 'weekly_settlement') {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly')));
                }
              },
              tooltip: 'الحساب والإعدادات',
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 7 : 10, vertical: 6),
                margin: EdgeInsets.only(left: isMobile ? 6 : 12),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.account_circle, color: AppTheme.accentBright, size: 20),
                    if (!isMobile) ...[
                      const SizedBox(width: 6),
                      Text(
                        currentUser?.displayName ?? 'المستخدم',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.white),
                      ),
                    ],
                  ],
                ),
              ),
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  enabled: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentUser?.displayName ?? '',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Color(0xFF1E293B)),
                      ),
                      Text(
                        currentUser?.roleTitle ?? '',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'company',
                  child: Row(
                    children: [
                      Icon(Icons.business_rounded, color: Color(0xFF9A7444), size: 20),
                      SizedBox(width: 8),
                      Text('تخصيص اللوجو واسم الشركة ✏️', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF9A7444))),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'reconciliation',
                  child: Row(
                    children: [
                      Icon(Icons.balance_rounded, color: Color(0xFF0F766E), size: 20),
                      SizedBox(width: 8),
                      Text('مطابقة وتقفيل الخزينة اليومي 🔒', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'weekly_settlement',
                  child: Row(
                    children: [
                      Icon(Icons.event_available_rounded, color: Colors.amber, size: 20),
                      SizedBox(width: 8),
                      Text('تقفيل الحساب الأسبوعي (دورة الخميس)', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'password',
                  child: Row(
                    children: [
                      Icon(Icons.lock_reset, color: AppTheme.primary, size: 20),
                      SizedBox(width: 8),
                      Text('تغيير كلمة المرور', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                if (provider.isManager || provider.canManagePermissions)
                  PopupMenuItem(
                    value: 'all_passwords',
                    child: Row(
                      children: [
                        Icon(Icons.vpn_key_rounded, color: Colors.amber.shade800, size: 20),
                        SizedBox(width: 8),
                        Text('كشف كلمات مرور المستخدمين 🔑', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: 'cloud',
                  child: Row(
                    children: [
                      Icon(Icons.cloud_sync, color: AppTheme.accent, size: 20),
                      SizedBox(width: 8),
                      Text('إعدادات السحابة والمزامنة', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'switch',
                  child: Row(
                    children: [
                      Icon(Icons.swap_horiz, color: AppTheme.primary, size: 20),
                      SizedBox(width: 8),
                      Text('تسجيل خروج / تبديل الحساب', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: DraggableFabOverlay(
          showButton: provider.isManager ||
              (provider.isAccountant && provider.financialSettings.assistantEnabledForZezo) ||
              (!provider.isManager && !provider.isAccountant && provider.canManageCaregivers && provider.financialSettings.assistantEnabledForShimaa),
          storageKey: 'smart_ai_assistant',
          defaultRelX: 1.0,
          defaultRelY: 0.84,
          backgroundColor: const Color(0xFF0F766E),
          foregroundColor: Colors.white,
          icon: Icons.bolt_rounded,
          label: isMobile ? 'المساعد الذكي' : 'المساعد الذكي ✨',
          onPressed: () {
            showDialog(
              context: context,
              builder: (_) => const SmartAssistantDialog(),
            );
          },
          child: Row(
          children: [
            // 1. Right Sidebar on Desktop (completely hidden when a full-screen window is active!)
            if (!isMobile && !hideChromeForFullScreenWindow && (!isDesktopWindowsActive || _showDesktopSidebarInWindowsMode))
              Container(
                width: 240,
                decoration: const BoxDecoration(
                  color: Color(0xFF0F1E36),
                  border: Border(left: BorderSide(color: Color(0xFF1E3A5F), width: 1)),
                ),
                child: _buildSidebarContent(context, provider, isDrawer: false),
              ),

            // 2. Main Active Screen
            Expanded(
              child: Column(
                children: [
                  if (!hideChromeForFullScreenWindow && !_dismissedNotifBanner && SoundService.getNotificationPermission() == 'default')
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEF3C7),
                        border: Border(bottom: BorderSide(color: Color(0xFFF59E0B), width: 1)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_active_rounded, color: Color(0xFFB45309), size: 20),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'فعّل إشعارات الجهاز بالصوت لتصلك تنبيهات الحالات والتمريض حتى والبرنامج في الخلفية 🔔',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF78350F)),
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
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: const Size(0, 30),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('تفعيل الآن', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          IconButton(
                            onPressed: () => setState(() => _dismissedNotifBanner = true),
                            icon: const Icon(Icons.close, size: 16, color: Color(0xFF92400E)),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          ),
                        ],
                      ),
                    ),
                  if (!hideChromeForFullScreenWindow && provider.showThursdayBanner)
                    _buildThursdaySettlementBanner(context, provider),
                  Expanded(
                    child: isDesktopWindowsActive
                        ? DesktopWindowsWorkspace(
                            controller: _windowsController,
                            onSwitchToClassic: () => setState(() {
                              _windowsMode = false;
                              _hasFullScreenWindow = false;
                            }),
                            onFullScreenWindowChanged: (active) {
                              if (_hasFullScreenWindow != active && mounted) {
                                setState(() => _hasFullScreenWindow = active);
                              }
                            },
                          )
                        : buildCurrentScreen(),
                  ),
                ],
              ),
            ),
          ],
        ),
        ),

        // Clean Mobile Bottom Navigation (only 4 primary comfortable targets)
        bottomNavigationBar: isMobile ? _buildMobileBottomBar(context, provider) : null,
      ),
    );
  }

  // Sidebar content (shared by Desktop permanent Sidebar and Mobile slide-out Drawer)
  Widget _buildSidebarContent(BuildContext context, AppProvider provider, {required bool isDrawer}) {
    final currentUser = provider.currentUser;

    return Column(
      children: [
        // Top Brand Header
        Container(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
          decoration: const BoxDecoration(
            color: Color(0xFF0B192C),
            border: Border(bottom: BorderSide(color: Color(0xFF1E3A5F), width: 1)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFC59B6D), width: 1.5),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          provider.companyName,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          provider.companySubtitle,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            color: Color(0xFFC59B6D),
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFFC59B6D)),
                    tooltip: 'تعديل اسم وشعار الشركة',
                    onPressed: () {
                      if (isDrawer) Navigator.pop(context);
                      showDialog(
                        context: context,
                        builder: (_) => const EditCompanyDialog(),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // User Info Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: const Color(0xFF0D9488),
                      child: Text(
                        (currentUser?.displayName.isNotEmpty ?? false) ? currentUser!.displayName.substring(0, 1) : 'م',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'Cairo'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentUser?.displayName ?? 'المستخدم',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          Text(
                            currentUser?.roleTitle ?? '',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFE2E8F0)),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(color: Color(0xFF00D09C), shape: BoxShape.circle),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Scrollable Navigation Items
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            children: [
              // Group 1: الرئيسية والتشغيل
              _buildCategoryHeader('الرئيسية والتشغيل'),
              _buildNavTile(
                index: 0,
                icon: Icons.dashboard_rounded,
                title: 'لوحة القيادة والتحكم',
                badgeText: 'الرئيسية',
                badgeColor: const Color(0xFF0D9488),
                isDrawer: isDrawer,
              ),
              _buildNavTile(
                index: 1,
                icon: Icons.people_alt_rounded,
                title: 'الحالات والعملاء',
                badgeText: '${provider.clients.where((c) => c.status == "active").length} نشطة',
                badgeColor: const Color(0xFF2563EB),
                isDrawer: isDrawer,
              ),
              _buildNavTile(
                index: 2,
                icon: Icons.badge_rounded,
                title: 'سجل الكوادر والتمريض',
                badgeText: '${provider.caregivers.length} كادر',
                badgeColor: const Color(0xFF7C3AED),
                isDrawer: isDrawer,
              ),
              _buildNavTile(
                index: 3,
                icon: Icons.campaign_rounded,
                title: 'جروب الفرص الجديدة',
                badgeText: provider.openCaseOffersCount > 0 ? '${provider.openCaseOffersCount}' : null,
                badgeColor: const Color(0xFFF59E0B),
                isDrawer: isDrawer,
              ),
              if (provider.canDistributeShifts)
                _buildActionTile(
                  icon: Icons.edit_calendar_rounded,
                  title: 'دفتر توزيع الورديات 📅',
                  color: const Color(0xFF2DD4BF),
                  badgeText: 'يوم بيوم',
                  badgeColor: const Color(0xFF0F766E),
                  onTap: () {
                    if (isDrawer) Navigator.pop(context);
                    if (!isDrawer && _windowsMode && MediaQuery.of(context).size.width >= 900) {
                      _windowsController.open('shifts');
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ShiftDistributionScreen()),
                      );
                    }
                  },
                ),
              _buildActionTile(
                icon: Icons.bolt_rounded,
                title: 'الوصول السريع ⚡',
                color: const Color(0xFF00D09C),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const QuickAccessHubDialog(initialTab: 0));
                },
              ),
              _buildActionTile(
                icon: Icons.format_size_rounded,
                title: 'التحكم في حجم الخط 🅰️',
                color: const Color(0xFF38BDF8),
                badgeText: '${(provider.fontScale * 100).round()}%',
                badgeColor: const Color(0xFF0284C7),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const FontSizeDialog());
                },
              ),
              _buildActionTile(
                icon: Icons.picture_as_pdf_rounded,
                title: 'PDF الطوارئ وطباعة التقارير 🛡️',
                color: const Color(0xFFF87171),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const QuickAccessHubDialog(initialTab: 1));
                },
              ),
              _buildActionTile(
                icon: Icons.send_to_mobile_rounded,
                title: 'إرسال تقارير واتساب للإدارة 📲',
                color: const Color(0xFF4ADE80),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const QuickAccessHubDialog(initialTab: 2));
                },
              ),

              const SizedBox(height: 8),

              // Group 2: القطاع المالي والحسابات
              _buildCategoryHeader('القطاع المالي والحسابات'),
              if (provider.canRecordPayment || provider.canViewFinancialReports || provider.isManager)
                _buildNavTile(
                  index: 5,
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'الإيرادات والتحصيلات',
                  isDrawer: isDrawer,
                ),
              if (provider.canRecordExpense || provider.isManager)
                _buildNavTile(
                  index: 6,
                  icon: Icons.receipt_long_rounded,
                  title: 'المصروفات والسلفيات',
                  isDrawer: isDrawer,
                ),
              _buildActionTile(
                icon: Icons.lock_clock_rounded,
                title: 'تقفيل الخزينة والدرج 🔒',
                color: const Color(0xFF0F766E),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const DailyReconciliationDialog());
                },
              ),
              _buildActionTile(
                icon: Icons.event_available_rounded,
                title: 'دورة الخميس (الشركاء) 🔔',
                color: const Color(0xFFC59B6D),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly')));
                },
              ),
              if (provider.canViewFinancialReports || provider.isManager)
                _buildNavTile(
                  index: 7,
                  icon: Icons.analytics_rounded,
                  title: 'التقارير وصافي الأرباح',
                  isDrawer: isDrawer,
                ),

              const SizedBox(height: 8),

              // Group 3: التواصل والإدارة
              _buildCategoryHeader('التواصل والإدارة'),
              _buildNavTile(
                index: 4,
                icon: Icons.chat_bubble_rounded,
                title: 'شات أفراد الشركة',
                badgeText: provider.unreadChatCount > 0 ? '${provider.unreadChatCount}' : null,
                badgeColor: Colors.redAccent,
                isDrawer: isDrawer,
              ),
              _buildActionTile(
                icon: Icons.sensors_rounded,
                title: 'المتواجدون على النظام 🟢',
                color: const Color(0xFF10B981),
                badgeText: provider.onlineCaregiversCount > 0 ? '${provider.onlineCaregiversCount} متواجد' : '0',
                badgeColor: provider.onlineCaregiversCount > 0 ? const Color(0xFF059669) : const Color(0xFF64748B),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const LivePresenceDialog());
                },
              ),
              _buildActionTile(
                icon: Icons.assignment_outlined,
                title: 'لوحة توجيهات الإدارة 📋',
                color: const Color(0xFF38BDF8),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const ManagementInstructionsDialog(isCaregiverView: false));
                },
              ),
              _buildActionTile(
                icon: Icons.radar_rounded,
                title: 'رادار كشف تسريب الحالات 🛰️',
                color: provider.activeLeakageAlertsCount > 0 ? Colors.redAccent : const Color(0xFF38BDF8),
                badgeText: provider.activeLeakageAlertsCount > 0 ? '${provider.activeLeakageAlertsCount} إنذار' : 'نشط ✓',
                badgeColor: provider.activeLeakageAlertsCount > 0 ? Colors.redAccent : const Color(0xFF00D09C),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const LeakageRadarDialog());
                },
              ),
              _buildActionTile(
                icon: Icons.science_outlined,
                title: 'مختبر اختبار الرادار 🧪',
                color: const Color(0xFFA855F7),
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const LeakageRadarTestDialog());
                },
              ),
              if (provider.canManagePermissions || provider.isManager) ...[
                _buildNavTile(
                  index: 8,
                  icon: Icons.admin_panel_settings_rounded,
                  title: 'إدارة الصلاحيات',
                  isDrawer: isDrawer,
                ),
                _buildActionTile(
                  icon: Icons.vpn_key_rounded,
                  title: 'كشف كلمات المرور 🔑',
                  color: Colors.amber.shade700,
                  onTap: () {
                    if (isDrawer) Navigator.pop(context);
                    showDialog(context: context, builder: (_) => const AllUsersPasswordsDialog());
                  },
                ),
              ],
            ],
          ),
        ),

        // Bottom Footer
        Container(
          padding: const EdgeInsets.all(10),
          decoration: const BoxDecoration(
            color: Color(0xFF0B192C),
            border: Border(top: BorderSide(color: Color(0xFF1E3A5F), width: 1)),
          ),
          child: Column(
            children: [
              InkWell(
                onTap: () {
                  if (isDrawer) Navigator.pop(context);
                  showDialog(context: context, builder: (_) => const CloudSettingsDialog());
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _getSyncIcon(provider.syncStatus, hasPending: provider.hasPendingOfflineSync),
                            size: 14,
                            color: _getSyncBorderColor(provider.syncStatus, hasPending: provider.hasPendingOfflineSync),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _getSyncTitle(provider.syncStatus, hasPending: provider.hasPendingOfflineSync),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const Text('v8.2', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, color: Colors.white38, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: () => PwaInstallService.handleInstallClick(context),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.accentBright.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.accentBright.withOpacity(0.4)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.install_mobile_rounded, size: 13, color: AppTheme.accentBright),
                      SizedBox(width: 6),
                      Text('مثبت كبرنامج مستقل', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              color: AppTheme.accentBright,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavTile({
    required int index,
    required IconData icon,
    required String title,
    String? badgeText,
    Color? badgeColor,
    required bool isDrawer,
  }) {
    final isSelected = _currentIndex == index;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: InkWell(
        onTap: () {
          setState(() => _currentIndex = index);
          if (isDrawer) {
            Navigator.pop(context);
          } else if (_windowsMode && MediaQuery.of(context).size.width >= 900) {
            const indexToWindowKind = [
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
            if (index >= 0 && index < indexToWindowKind.length) {
              _windowsController.open(indexToWindowKind[index]);
            }
          }
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF0D9488) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 17,
                color: isSelected ? Colors.white : const Color(0xFFE2E8F0),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              if (badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: (badgeColor ?? const Color(0xFF0D9488)).withOpacity(isSelected ? 0.35 : 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.white : (badgeColor ?? const Color(0xFF0D9488)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String title,
    required Color color,
    String? badgeText,
    Color? badgeColor,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color.withOpacity(0.95),
                  ),
                ),
              ),
              if (badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: (badgeColor ?? color).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: (badgeColor ?? color).withOpacity(0.4), width: 0.8),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: badgeColor ?? color,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Clean Mobile Bottom Navigation (only 4 buttons)
  Widget _buildMobileBottomBar(BuildContext context, AppProvider provider) {
    // Map current index to 0, 1, 2 or highlight none
    int selectedBarIndex = _currentIndex == 0 ? 0 : (_currentIndex == 1 ? 1 : (_currentIndex == 2 ? 2 : 0));

    return NavigationBar(
      selectedIndex: selectedBarIndex,
      onDestinationSelected: (idx) {
        if (idx == 0) {
          setState(() => _currentIndex = 0);
        } else if (idx == 1) {
          setState(() => _currentIndex = 1);
        } else if (idx == 2) {
          setState(() => _currentIndex = 2);
        } else if (idx == 3) {
          _scaffoldKey.currentState?.openDrawer();
        }
      },
      backgroundColor: Colors.white,
      elevation: 6,
      indicatorColor: const Color(0xFF0D9488).withOpacity(0.15),
      destinations: [
        const NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard_rounded, color: Color(0xFF0D9488)),
          label: 'لوحة التحكم',
        ),
        const NavigationDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: Icon(Icons.people_rounded, color: Color(0xFF0D9488)),
          label: 'الحالات',
        ),
        const NavigationDestination(
          icon: Icon(Icons.badge_outlined),
          selectedIcon: Icon(Icons.badge_rounded, color: Color(0xFF0D9488)),
          label: 'الكوادر',
        ),
        NavigationDestination(
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.menu_rounded),
              if (provider.unreadChatCount > 0 || provider.openCaseOffersCount > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
          selectedIcon: const Icon(Icons.menu_open_rounded),
          label: 'المزيد ☰',
        ),
      ],
    );
  }

  Widget _buildAuthorizedScreen({
    required bool isAuthorized,
    required Widget screen,
    required String title,
  }) {
    if (isAuthorized) return screen;

    return Center(
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline_rounded, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text('قسم $title', style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text(
              'عفواً، لا تملك الصلاحية الكافية للوصول إلى هذا القسم.\nيرجى مراجعة إدارة النظام لتعديل صلاحياتك.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThursdaySettlementBanner(BuildContext context, AppProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        border: Border(
          bottom: BorderSide(color: Colors.amber.shade400, width: 1.5),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.amber.shade200,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.notifications_active, color: Color(0xFFB45309), size: 20),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🔔 تنبيه تقفيل الحساب الأسبوعي (اليوم الخميس)',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF92400E)),
                ),
                Text(
                  'موعد انتهاء الخدمة الأسبوعية وتقفيل حسابات الورديات ومستحقات مقدمي الخدمة والعملاء.',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF78350F), fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly'),
                ),
              );
            },
            icon: const Icon(Icons.table_chart_outlined, size: 16),
            label: const Text('فتح كشف التقفيل 📊', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB45309),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.volume_up, color: Color(0xFF92400E), size: 20),
            tooltip: 'تشغيل نغمة التنبيه 🔊',
            onPressed: () => SoundService.playWeeklySettlementSound(),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Color(0xFF92400E), size: 18),
            tooltip: 'إخفاء التنبيه',
            onPressed: () => provider.dismissThursdayBanner(),
          ),
        ],
      ),
    );
  }

  Color _getSyncBorderColor(SyncStatus status, {bool hasPending = false}) {
    if (hasPending) return Colors.amber;
    switch (status) {
      case SyncStatus.success:
        return AppTheme.accentBright;
      case SyncStatus.syncing:
        return Colors.lightBlueAccent;
      case SyncStatus.error:
        return Colors.redAccent;
      case SyncStatus.offline:
        return Colors.orangeAccent;
      case SyncStatus.idle:
      default:
        return Colors.white54;
    }
  }

  IconData _getSyncIcon(SyncStatus status, {bool hasPending = false}) {
    if (hasPending) return Icons.cloud_upload_outlined;
    switch (status) {
      case SyncStatus.success:
        return Icons.cloud_done;
      case SyncStatus.syncing:
        return Icons.sync;
      case SyncStatus.error:
        return Icons.cloud_off;
      case SyncStatus.offline:
        return Icons.signal_wifi_off;
      case SyncStatus.idle:
      default:
        return Icons.cloud_queue;
    }
  }

  String _getSyncTitle(SyncStatus status, {bool hasPending = false}) {
    if (hasPending) return 'معلق للمزامنة';
    switch (status) {
      case SyncStatus.success:
        return 'سحابي متصل • ${AppGuideData.currentAppVersion}';
      case SyncStatus.syncing:
        return 'جاري المزامنة...';
      case SyncStatus.error:
        return 'خطأ اتصال';
      case SyncStatus.offline:
        return 'غير متصل (أوفلاين)';
      case SyncStatus.idle:
      default:
        return 'سحابي متصل • ${AppGuideData.currentAppVersion}';
    }
  }

  void _showChangePasswordDialog(BuildContext context, AppProvider provider, UserModel? user) {
    if (user == null) return;
    final currentPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_reset, color: AppTheme.primary, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'تغيير كلمة المرور',
                        style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        user.displayName,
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
                children: [
                  TextField(
                    controller: currentPassCtrl,
                    obscureText: obscureCurrent,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور الحالية',
                      labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      prefixIcon: const Icon(Icons.lock_outline, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(obscureCurrent ? Icons.visibility_off : Icons.visibility, size: 20),
                        onPressed: () => setDlgState(() => obscureCurrent = !obscureCurrent),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: newPassCtrl,
                    obscureText: obscureNew,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور الجديدة',
                      labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      prefixIcon: const Icon(Icons.key, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(obscureNew ? Icons.visibility_off : Icons.visibility, size: 20),
                        onPressed: () => setDlgState(() => obscureNew = !obscureNew),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmPassCtrl,
                    obscureText: obscureConfirm,
                    decoration: InputDecoration(
                      labelText: 'تأكيد كلمة المرور الجديدة',
                      labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      prefixIcon: const Icon(Icons.key_outlined, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(obscureConfirm ? Icons.visibility_off : Icons.visibility, size: 20),
                        onPressed: () => setDlgState(() => obscureConfirm = !obscureConfirm),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.withOpacity(0.2)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: Colors.blue),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'سيتم تطبيق كلمة المرور ومزامنتها سحابياً فوراً مع باقي الأجهزة.',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.bold),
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
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                onPressed: isSaving
                    ? null
                    : () async {
                        final currentInput = currentPassCtrl.text.trim();
                        final newPass = newPassCtrl.text.trim();
                        final confirmPass = confirmPassCtrl.text.trim();

                        if (newPass.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('يرجى إدخال كلمة المرور الجديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                          );
                          return;
                        }

                        final isCurrentValid = currentInput == user.password ||
                            (user.password == '123' && (currentInput == '123' || currentInput == '123456'));
                        if (!isCurrentValid) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('كلمة المرور الحالية غير صحيحة!', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }

                        if (newPass != confirmPass) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('كلمتا المرور غير متطابقتين!', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }

                        setDlgState(() => isSaving = true);
                        await provider.changePassword(user.id, newPass);
                        if (context.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم تغيير كلمة المرور بنجاح وحفظها سحابياً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      },
                icon: isSaving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save, size: 18),
                label: const Text('حفظ كلمة المرور', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
