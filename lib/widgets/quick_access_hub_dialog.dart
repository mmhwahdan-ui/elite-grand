import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_provider.dart';
import '../screens/nurse_accounts_screen.dart';
import '../screens/shift_distribution_screen.dart';
import '../screens/weekly_monthly_settlement_screen.dart';
import '../services/pdf_print_service.dart';
import '../services/export_service.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';
import 'add_edit_caregiver_dialog.dart';
import 'add_edit_client_dialog.dart';
import 'daily_reconciliation_dialog.dart';
import 'expense_dialog.dart';
import 'font_size_dialog.dart';
import 'payment_dialog.dart';
import '../utils/arabic_date_format.dart';

/// نافذة الوصول السريع + مركز الطباعة وحفظ PDF الطوارئ + إرسال التقارير وكشوفات التمريض واتساب
class QuickAccessHubDialog extends StatefulWidget {
  final int initialTab; // 0: الوصول السريع, 1: الطباعة وPDF, 2: واتساب الإدارة والتمريض

  const QuickAccessHubDialog({super.key, this.initialTab = 0});

  @override
  State<QuickAccessHubDialog> createState() => _QuickAccessHubDialogState();
}

class _QuickAccessHubDialogState extends State<QuickAccessHubDialog> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  String _selectedAdminReport = 'executive'; // 'executive' | 'weekly_settlement'
  final TextEditingController _wahdanPhoneCtrl = TextEditingController();
  final TextEditingController _shimaaPhoneCtrl = TextEditingController();
  final TextEditingController _zezoPhoneCtrl = TextEditingController();
  final TextEditingController _nurseSearchCtrl = TextEditingController();
  bool _editingPhones = false;

  static const String _kWahdanPhone = 'admin_wa_phone_wahdan';
  static const String _kShimaaPhone = 'admin_wa_phone_shimaa';
  static const String _kZezoPhone = 'admin_wa_phone_zezo';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this, initialIndex: widget.initialTab.clamp(0, 2));
    _loadAdminPhones();
  }

  Future<void> _loadAdminPhones() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _wahdanPhoneCtrl.text = prefs.getString(_kWahdanPhone) ?? '';
      _shimaaPhoneCtrl.text = prefs.getString(_kShimaaPhone) ?? '';
      _zezoPhoneCtrl.text = prefs.getString(_kZezoPhone) ?? '';
    });
  }

  Future<void> _saveAdminPhones() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kWahdanPhone, _wahdanPhoneCtrl.text.trim());
    await prefs.setString(_kShimaaPhone, _shimaaPhoneCtrl.text.trim());
    await prefs.setString(_kZezoPhone, _zezoPhoneCtrl.text.trim());
    if (!mounted) return;
    setState(() => _editingPhones = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('✅ تم حفظ أرقام واتساب طاقم الإدارة للإرسال السريع بضغطة واحدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        backgroundColor: Color(0xFF047857),
      ),
    );
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _wahdanPhoneCtrl.dispose();
    _shimaaPhoneCtrl.dispose();
    _zezoPhoneCtrl.dispose();
    _nurseSearchCtrl.dispose();
    super.dispose();
  }

  ({DateTime start, DateTime end}) _currentWeekRange() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Week ending on Thursday (weekday == 4) or last 7 days
    final daysSinceFriday = (today.weekday - 5) % 7;
    final start = today.subtract(Duration(days: daysSinceFriday));
    return (start: start, end: today);
  }

  void _sendAdminReport(BuildContext ctx, AppProvider provider, String? phone) {
    final String msg;
    if (_selectedAdminReport == 'weekly_settlement') {
      final range = _currentWeekRange();
      final report = provider.getSettlementReportData(
        startDate: range.start,
        endDate: range.end,
        periodType: 'weekly',
      );
      msg = WhatsAppService.buildSettlementReportMessage(provider, report);
    } else {
      msg = WhatsAppService.buildManagementReportMessage(provider);
    }
    WhatsAppService.shareMessage(context: ctx, phone: phone, message: msg);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                decoration: const BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00D09C).withOpacity(0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.bolt_rounded, color: Color(0xFF00D09C), size: 22),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'مركز الوصول السريع والطباعة والواتساب ⚡',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                              Text(
                                'إدخال سريع • ملف PDF الطوارئ الشامل • إرسال التقارير وكشوف التمريض واتساب',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFCCFBF1)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, color: Colors.white, size: 20),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TabBar(
                      controller: _tabCtrl,
                      indicatorColor: const Color(0xFF00D09C),
                      indicatorWeight: 3,
                      labelColor: Colors.white,
                      unselectedLabelColor: const Color(0xFFCBD5E1),
                      labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      tabs: const [
                        Tab(text: '⚡ وصول سريع'),
                        Tab(text: '📄 PDF والطباعة'),
                        Tab(text: '📲 واتساب الإدارة'),
                      ],
                    ),
                  ],
                ),
              ),

              // Tab Body
              Flexible(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildQuickActionsTab(context, provider),
                    _buildPdfPrintTab(context, provider),
                    _buildWhatsAppTab(context, provider),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionsTab(BuildContext context, AppProvider provider) {
    final actions = <Widget>[
      if (provider.canDistributeShifts)
        _buildQuickTile(
          icon: Icons.edit_calendar_rounded,
          title: 'توزيع الورديات اليومي 📅',
          subtitle: 'تبديل الممرضات يوم بيوم بأجور مختلفة',
          color: const Color(0xFF0F766E),
          onTap: () {
            Navigator.pop(context);
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ShiftDistributionScreen()));
          },
        ),
      if (provider.canAddClient || provider.canEditAnyData)
        _buildQuickTile(
          icon: Icons.person_add_alt_1_rounded,
          title: 'إضافة عميل / حالة جديدة',
          subtitle: 'تسجيل مريض وحالة جديدة فوراً',
          color: const Color(0xFF2563EB),
          onTap: () {
            Navigator.pop(context);
            showDialog(context: context, builder: (_) => const AddEditClientDialog());
          },
        ),
      if (provider.canRecordPayment || provider.isManager)
        _buildQuickTile(
          icon: Icons.payments_rounded,
          title: 'تسجيل دفعة عميل (قبض)',
          subtitle: 'بنك / محفظة / كاش + إيصال واتساب',
          color: const Color(0xFF047857),
          onTap: () {
            Navigator.pop(context);
            showDialog(context: context, builder: (_) => const PaymentDialog());
          },
        ),
      if (provider.canRecordExpense || provider.isManager)
        _buildQuickTile(
          icon: Icons.receipt_long_rounded,
          title: 'تسجيل مصروف جديد',
          subtitle: 'إعلانات / إدارية / انتقالات',
          color: const Color(0xFFB91C1C),
          onTap: () {
            Navigator.pop(context);
            showDialog(context: context, builder: (_) => const ExpenseDialog());
          },
        ),
      if (provider.canManageCaregivers)
        _buildQuickTile(
          icon: Icons.badge_rounded,
          title: 'إضافة كادر / ممرضة جديدة',
          subtitle: 'تكويد ممرض وإدخال بياناته',
          color: const Color(0xFF7C3AED),
          onTap: () {
            Navigator.pop(context);
            showDialog(context: context, builder: (_) => const AddEditCaregiverDialog());
          },
        ),
      if (provider.canViewFinancialReports || provider.isManager)
        _buildQuickTile(
          icon: Icons.medical_services_rounded,
          title: 'حسابات وسلف التمريض',
          subtitle: 'صرف سلف ومستحقات وإرسال كشوفات',
          color: const Color(0xFFD97706),
          onTap: () {
            Navigator.pop(context);
            Navigator.push(context, MaterialPageRoute(builder: (_) => const NurseAccountsScreen()));
          },
        ),
      _buildQuickTile(
        icon: Icons.event_available_rounded,
        title: 'تقفيل الخميس الأسبوعي',
        subtitle: 'كشف مستحقات الأسبوع للعملاء والتمريض',
        color: const Color(0xFF0369A1),
        onTap: () {
          Navigator.pop(context);
          Navigator.push(context, MaterialPageRoute(builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly')));
        },
      ),
      _buildQuickTile(
        icon: Icons.lock_clock_rounded,
        title: 'تقفيل الخزينة والدرج 🔒',
        subtitle: 'مطابقة السيولة الفعلية الآن',
        color: const Color(0xFF334155),
        onTap: () {
          Navigator.pop(context);
          showDialog(context: context, builder: (_) => const DailyReconciliationDialog());
        },
      ),
      _buildQuickTile(
        icon: Icons.format_size_rounded,
        title: 'حجم الخط 🅰️ (${(provider.fontScale * 100).round()}%)',
        subtitle: 'تكبير أو تصغير خط البرنامج بالكامل',
        color: const Color(0xFF0284C7),
        onTap: () {
          Navigator.pop(context);
          showDialog(context: context, builder: (_) => const FontSizeDialog());
        },
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Emergency 1-tap strip at top of Quick Access
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.shield_rounded, color: Colors.red.shade700, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'نسخة الطوارئ PDF الشاملة لكل النظام على آخر وضع',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF7F1D1D)),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  ),
                  onPressed: () => PdfPrintService.printFullEmergencyBackupPdf(provider),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                  label: const Text('حفظ PDF', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth > 460 ? 2 : 1;
              return GridView.count(
                crossAxisCount: cols,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: cols == 2 ? 2.55 : 4.2,
                children: actions,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildQuickTile({
    required IconData icon,
    required String title,
    required String subtitle,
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
          border: Border.all(color: color.withOpacity(0.35), width: 1.3),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 6, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.primary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfPrintTab(BuildContext context, AppProvider provider) {
    final range = _currentWeekRange();
    final dateFmt = ArabicDateFmt.date;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPdfCard(
            icon: Icons.shield_outlined,
            color: const Color(0xFFB91C1C),
            title: '1. ملف PDF الطوارئ الشامل للنظام بالكامل 🛡️',
            description:
                'يحتوي على آخر وضع كامل للنظام: الخزائن والأرباح، كل العملاء وأرصدتهم، حسابات جميع مقدمي الخدمة، سجل الكوادر بالأكواد والتليفونات، كل الورديات، الإيرادات، المصروفات، وسلف الشركاء — لتكملة العمل يدوياً في أي طارئ.',
            buttonLabel: 'فتح وحفظ PDF الشامل / طباعة 🖨️',
            onTap: () => PdfPrintService.printFullEmergencyBackupPdf(provider),
          ),
          const SizedBox(height: 10),
          _buildPdfCard(
            icon: Icons.badge_outlined,
            color: const Color(0xFF7C3AED),
            title: '2. سجل الكوادر الكامل بالأكواد وأرقام التليفونات والعناوين 📋',
            description:
                'جدول منسق وجاهز للطباعة أو الحفظ PDF لجميع الكوادر (${provider.caregivers.length} كادر): الكود، الاسم، التليفون، الرقم القومي، المنطقة والعنوان، اليومية، الحالة، وبيانات الدخول.',
            buttonLabel: 'طباعة / حفظ سجل الكوادر PDF 📋',
            onTap: () => PdfPrintService.printCaregiversDirectoryPdf(provider),
          ),
          const SizedBox(height: 10),
          _buildPdfCard(
            icon: Icons.table_view_rounded,
            color: const Color(0xFF047857),
            title: 'شيت إكسيل كوادر التمريض المنظم (Excel .xlsx) 📊',
            description:
                'ملف إكسيل حقيقي منظم من 6 أوراق عمل (ملخص • جميع الكوادر • المرشحون • غير المرشحين • البلوك • المكاتب) بكامل البيانات والملاحظات وسجل الشغل السابق والرصيد.',
            buttonLabel: 'تنزيل شيت إكسيل كوادر التمريض (.xlsx) ⬇️',
            onTap: () => ExportService.exportCaregiversToExcel(provider),
          ),
          const SizedBox(height: 10),
          _buildPdfCard(
            icon: Icons.analytics_outlined,
            color: const Color(0xFF047857),
            title: '3. التقرير المالي الشامل وموقف الخزائن والأرباح 📊',
            description: 'تقرير رسمي بأرصدة البنك والمحفظة والكاش، مقارنة أرباح اليوم والشهر الحالي، ومعاينة حصص الشركاء في دورة 23.',
            buttonLabel: 'طباعة / حفظ التقرير المالي PDF 📊',
            onTap: () => PdfPrintService.printFinancialReportPdf(provider),
          ),
          const SizedBox(height: 10),
          _buildPdfCard(
            icon: Icons.table_chart_outlined,
            color: const Color(0xFF1D4ED8),
            title: '4. كشف التقفيل الأسبوعي الحالي (${dateFmt.format(range.start)} - ${dateFmt.format(range.end)}) 🧾',
            description: 'كشف تقفيل مستحقات مقدمي الخدمة والعملاء للأسبوع الحالي جاهز للطباعة أو الحفظ PDF.',
            buttonLabel: 'طباعة / حفظ كشف الأسبوع PDF 🧾',
            onTap: () {
              final report = provider.getSettlementReportData(
                startDate: range.start,
                endDate: range.end,
                periodType: 'weekly',
              );
              PdfPrintService.printSettlementReportPdf(provider, report);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPdfCard({
    required IconData icon,
    required Color color,
    required String title,
    required String description,
    required String buttonLabel,
    required VoidCallback onTap,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF334155), height: 1.45),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: onTap,
              icon: const Icon(Icons.print_rounded, size: 18),
              label: Text(buttonLabel, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWhatsAppTab(BuildContext context, AppProvider provider) {
    final query = _nurseSearchCtrl.text.trim().toLowerCase();
    final nurses = provider.allNurseNames.where((n) {
      if (query.isEmpty) return true;
      final cg = provider.findCaregiverByName(n);
      return n.toLowerCase().contains(query) ||
          (cg?.code.toLowerCase().contains(query) ?? false) ||
          (cg?.phone.contains(query) ?? false);
    }).toList();
    final money = NumberFormat('#,##0');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section 1: Send Reports to Management Team
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF6EE7B7), width: 1.4),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.groups_rounded, color: Color(0xFF047857), size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'إرسال التقارير واتساب لطاقم الإدارة 📲',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() => _editingPhones = !_editingPhones),
                      icon: Icon(_editingPhones ? Icons.close : Icons.edit, size: 15),
                      label: Text(_editingPhones ? 'إغلاق' : 'أرقام الإدارة', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('التقرير المالي والموقف الشامل', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                      selected: _selectedAdminReport == 'executive',
                      selectedColor: AppTheme.primary,
                      labelStyle: TextStyle(color: _selectedAdminReport == 'executive' ? Colors.white : AppTheme.primary),
                      onSelected: (_) => setState(() => _selectedAdminReport = 'executive'),
                    ),
                    ChoiceChip(
                      label: const Text('تقفيل الأسبوع الحالي', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                      selected: _selectedAdminReport == 'weekly_settlement',
                      selectedColor: AppTheme.primary,
                      labelStyle: TextStyle(color: _selectedAdminReport == 'weekly_settlement' ? Colors.white : AppTheme.primary),
                      onSelected: (_) => setState(() => _selectedAdminReport = 'weekly_settlement'),
                    ),
                  ],
                ),

                if (_editingPhones) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _wahdanPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'رقم واتساب أ/ وهدان (01xxxxxxxxx)',
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _shimaaPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'رقم واتساب أ/ شيماء (01xxxxxxxxx)',
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _zezoPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'رقم واتساب أ/ زيزو (01xxxxxxxxx)',
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white),
                      onPressed: _saveAdminPhones,
                      icon: const Icon(Icons.save, size: 17),
                      label: const Text('حفظ أرقام طاقم الإدارة ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],

                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF15803D), foregroundColor: Colors.white),
                      onPressed: () => _sendAdminReport(context, provider, null),
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text('جروب الإدارة / اختيار محادثة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ),
                    _buildAdminSendBtn('أ/ وهدان', _wahdanPhoneCtrl.text, () {
                      if (_wahdanPhoneCtrl.text.trim().isEmpty) {
                        setState(() => _editingPhones = true);
                      } else {
                        _sendAdminReport(context, provider, _wahdanPhoneCtrl.text);
                      }
                    }),
                    _buildAdminSendBtn('أ/ شيماء', _shimaaPhoneCtrl.text, () {
                      if (_shimaaPhoneCtrl.text.trim().isEmpty) {
                        setState(() => _editingPhones = true);
                      } else {
                        _sendAdminReport(context, provider, _shimaaPhoneCtrl.text);
                      }
                    }),
                    _buildAdminSendBtn('أ/ زيزو', _zezoPhoneCtrl.text, () {
                      if (_zezoPhoneCtrl.text.trim().isEmpty) {
                        setState(() => _editingPhones = true);
                      } else {
                        _sendAdminReport(context, provider, _zezoPhoneCtrl.text);
                      }
                    }),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Section 2: Send Individual Caregiver Statement on WhatsApp or Print PDF
          const Text(
            'إرسال كشف حساب كل مقدم خدمة على الواتساب الخاص به 👩‍⚕️',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: AppTheme.primary),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nurseSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'ابحث باسم الممرضة أو الكود أو الهاتف...',
              prefixIcon: const Icon(Icons.search, size: 18),
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 8),
          if (nurses.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Center(
                child: Text('لا توجد نتائج', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Colors.blueGrey)),
              ),
            )
          else
            ...nurses.map((nurse) {
              final cg = provider.findCaregiverByName(nurse);
              final days = provider.getNurseDaysCount(nurse);
              final rem = provider.getNurseRemainingBalance(nurse);
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cg != null && cg.code.isNotEmpty ? '$nurse (${cg.code})' : nurse,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.primary),
                          ),
                          Text(
                            '$days يوم • ${rem > 0.01 ? "له طرفنا: ${money.format(rem)} ج" : (rem < -0.01 ? "عليه سلف: ${money.format(rem.abs())} ج" : "حسابه خالص (0 ج)")}${cg != null && cg.phone.isNotEmpty ? " • ${cg.phone}" : ""}',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: rem >= 0 ? const Color(0xFF047857) : Colors.red.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => PdfPrintService.printNurseAccountStatementPdf(provider, nurse),
                      icon: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFB91C1C), size: 20),
                      tooltip: 'طباعة / حفظ كشف الحساب PDF',
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => WhatsAppService.shareDetailedCaregiverStatement(
                        context: context,
                        provider: provider,
                        nurseName: nurse,
                      ),
                      icon: const Icon(Icons.chat_rounded, size: 15),
                      label: const Text('واتساب', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAdminSendBtn(String name, String phone, VoidCallback onTap) {
    final hasPhone = phone.trim().isNotEmpty;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF065F46),
        side: BorderSide(color: hasPhone ? const Color(0xFF059669) : Colors.orange.shade400),
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      onPressed: onTap,
      icon: Icon(hasPhone ? Icons.chat_outlined : Icons.add_call, size: 15),
      label: Text(
        hasPhone ? name : '$name (أضف رقمه)',
        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
      ),
    );
  }
}
