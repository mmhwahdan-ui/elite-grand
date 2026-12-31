import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../models/settlement_report_model.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../services/sound_service.dart';
import '../services/export_service.dart';
import '../services/pdf_print_service.dart';
import '../services/whatsapp_service.dart';
import '../widgets/payment_dialog.dart';
import '../widgets/activate_weekly_service_dialog.dart';
import '../utils/arabic_date_format.dart';

class WeeklyMonthlySettlementScreen extends StatefulWidget {
  final String initialTab; // 'weekly' or 'monthly'

  const WeeklyMonthlySettlementScreen({super.key, this.initialTab = 'weekly'});

  @override
  State<WeeklyMonthlySettlementScreen> createState() => _WeeklyMonthlySettlementScreenState();
}

class _WeeklyMonthlySettlementScreenState extends State<WeeklyMonthlySettlementScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ArabicDateFmt _dateFormat = ArabicDateFmt.date;

  // Dates for Weekly Settlement (Ending on Thursday)
  late DateTime _weeklyStartDate;
  late DateTime _weeklyEndDate;
  int _weeklyOffset = 0; // 0 = current week, -1 = previous week, etc.

  // Dates for Monthly Settlement
  late int _monthlyYear;
  late int _monthlyMonth;

  // Search filter
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  // Caregiver vs Client toggle inside the view ('all', 'caregivers', 'clients')
  String _viewFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: widget.initialTab == 'monthly' ? 1 : 0);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });

    final now = DateTime.now();
    _initWeeklyDates(now, 0);

    _monthlyYear = now.year;
    _monthlyMonth = now.month;
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _initWeeklyDates(DateTime ref, int offsetWeeks) {
    // Find Thursday of target week
    final currentWeekday = ref.weekday; // 1=Mon, 4=Thu, 7=Sun
    final diffToThursday = DateTime.thursday - currentWeekday;
    final thursday = ref.add(Duration(days: diffToThursday + (offsetWeeks * 7)));

    final endThursday = DateTime(thursday.year, thursday.month, thursday.day, 23, 59, 59);
    // Egyptian work week usually Saturday to Thursday (6 days) or 7 days
    final startSaturday = DateTime(thursday.year, thursday.month, thursday.day).subtract(const Duration(days: 6));

    setState(() {
      _weeklyOffset = offsetWeeks;
      _weeklyStartDate = startSaturday;
      _weeklyEndDate = endThursday;
    });
  }

  void _showAddNurseTransactionDialog({
    required BuildContext context,
    required String nurseName,
    required double defaultAmount,
    required String defaultType, // 'payout' or 'advance'
  }) {
    final provider = context.read<AppProvider>();
    final amountCtrl = TextEditingController(text: defaultAmount > 0 ? defaultAmount.toStringAsFixed(0) : '');
    final notesCtrl = TextEditingController();
    String transType = defaultType;
    String paymentChannel = 'bank'; // الخزنة التلقائية الحساب البنكي
    DateTime selectedDate = DateTime.now();

    // Auto-detect linked client for this nurse
    String? selectedClientId;
    String? selectedClientName;
    for (final c in provider.clients) {
      if (provider.isNurseNameMatch(c.nurseAssigned, nurseName)) {
        selectedClientId = c.id;
        selectedClientName = c.name;
        break;
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Icon(
                  transType == 'payout' ? Icons.payments_outlined : Icons.handshake_outlined,
                  color: transType == 'payout' ? Colors.teal : Colors.amber.shade800,
                ),
                const SizedBox(width: 8),
                Text(
                  transType == 'payout' ? 'صرف مستحقات أسبوعية للممرض' : 'تسجيل سلفة ممرض',
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blueGrey.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.person, color: AppTheme.primary, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'الممرض: $nurseName',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Type Selector
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('صرف أجر / مستحقات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          selected: transType == 'payout',
                          selectedColor: Colors.teal.shade200,
                          onSelected: (val) {
                            if (val) setDlgState(() => transType = 'payout');
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('سلفة تمريض', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          selected: transType == 'advance',
                          selectedColor: Colors.amber.shade200,
                          onSelected: (val) {
                            if (val) setDlgState(() => transType = 'advance');
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Registered Client Selection
                  DropdownButtonFormField<String?>(
                    value: selectedClientId,
                    decoration: const InputDecoration(
                      labelText: 'العميل المسجل المرتبط بالصرف',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_pin_outlined),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('عام / غير محدد', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                      ),
                      ...provider.clients.map((cl) {
                        return DropdownMenuItem<String?>(
                          value: cl.id,
                          child: Text('${cl.name} (${cl.serviceTypeArabic})', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        );
                      }),
                    ],
                    onChanged: (val) {
                      setDlgState(() {
                        selectedClientId = val;
                        if (val != null) {
                          final match = provider.clients.firstWhere((c) => c.id == val);
                          selectedClientName = match.name;
                        } else {
                          selectedClientName = null;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),

                  // Amount
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ المستحق للدفع (جنيه)',
                      suffixText: 'ج.م',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.attach_money),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Payment Channel
                  DropdownButtonFormField<String>(
                    value: paymentChannel,
                    decoration: const InputDecoration(
                      labelText: 'طريقة ومكان الصرف (الافتراضي بنك)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('الحساب البنكي 🏦', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('محفظة فودافون كاش / إنستاباي 📱', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('الخزينة كاش 💵', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (val) {
                      if (val != null) setDlgState(() => paymentChannel = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // Notes
                  TextField(
                    controller: notesCtrl,
                    decoration: InputDecoration(
                      labelText: 'ملاحظات الصرف',
                      hintText: transType == 'payout' ? 'تقفيل حساب أسبوعي' : 'سلفة على حساب الوردية',
                      border: const OutlineInputBorder(),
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
                  final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                  if (amt <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('يرجى إدخال مبلغ صحيح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    );
                    return;
                  }

                  await provider.recordNurseTransaction(
                    nurseName: nurseName,
                    amount: amt,
                    date: selectedDate,
                    type: transType,
                    paymentChannel: paymentChannel,
                    notes: notesCtrl.text.trim().isNotEmpty
                        ? notesCtrl.text.trim()
                        : (transType == 'payout' ? 'تقفيل الحساب الأسبوعي (دورة الخميس)' : 'سلفة تمريض'),
                    clientId: selectedClientId,
                    clientName: selectedClientName,
                  );

                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          transType == 'payout'
                              ? 'تم تسجيل صرف مبلغ ${amt.toStringAsFixed(0)} ج.م للممرض $nurseName بنجاح'
                              : 'تم تسجيل سلفة $nurseName بنجاح',
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                        backgroundColor: AppTheme.accent,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
                child: const Text('تأكيد الصرف والتسجيل', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isWeekly = _tabController.index == 0;

    // Build Current Period Report
    final DateTime start;
    final DateTime end;
    final String pType;

    if (isWeekly) {
      start = _weeklyStartDate;
      end = _weeklyEndDate;
      pType = 'weekly';
    } else {
      start = DateTime(_monthlyYear, _monthlyMonth, 1);
      final lastDay = DateTime(_monthlyYear, _monthlyMonth + 1, 0).day;
      end = DateTime(_monthlyYear, _monthlyMonth, lastDay, 23, 59, 59);
      pType = 'monthly';
    }

    final report = provider.getSettlementReportData(
      startDate: start,
      endDate: end,
      periodType: pType,
    );

    // Apply search filter
    final filteredCaregivers = report.caregivers.where((c) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return c.nurseName.toLowerCase().contains(q) ||
          (c.nursePhone != null && c.nursePhone!.contains(q)) ||
          c.clientNames.any((cn) => cn.toLowerCase().contains(q));
    }).toList();

    final filteredClients = report.clients.where((c) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return c.client.name.toLowerCase().contains(q) ||
          c.client.phone.contains(q) ||
          (c.client.nurseAssigned != null && c.client.nurseAssigned!.toLowerCase().contains(q));
    }).toList();

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 760;
    final numFmt = NumberFormat('#,##0', 'en_US');

    final List<Widget> summaryKpiCards = [
      _buildSummaryKpi('مستحقات التمريض', '${numFmt.format(report.totalCaregiverEarned)} ج', Icons.badge_outlined, isMobile: isMobile),
      _buildSummaryKpi('سلف التمريض', '${numFmt.format(report.totalCaregiverAdvances)} ج', Icons.handshake, isMobile: isMobile),
      _buildSummaryKpi('المتبقي للتمريض 💵', '${numFmt.format(report.totalCaregiverNetPayable)} ج', Icons.account_balance_wallet, isHighlight: true, isMobile: isMobile),
      _buildSummaryKpi('مطالبات العملاء', '${numFmt.format(report.totalClientAccruedCost)} ج', Icons.receipt_long, isMobile: isMobile),
      _buildSummaryKpi('تحصيلات العملاء', '${numFmt.format(report.totalClientCollected)} ج', Icons.payments, isMobile: isMobile),
      _buildSummaryKpi('المتبقي على العملاء', '${numFmt.format(report.totalClientRemaining)} ج', Icons.price_check, isWarning: true, isMobile: isMobile),
      _buildSummaryKpi('صافي ربح الشركة', '${numFmt.format(report.netCompanyProfit)} ج', Icons.trending_up, isProfit: true, isMobile: isMobile),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          title: Text(
            isMobile
                ? (isWeekly ? 'تقفيل الأسبوع (الخميس) 🔔' : 'التقفيل الشهري 🗓️')
                : (isWeekly ? 'تقفيل الحساب الأسبوعي (دورة الخميس) 🔔' : 'تقفيل الحسابات الشهرية 🗓️'),
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: isMobile ? 15 : 17, color: Colors.white),
          ),
          actions: [
            if (!isMobile) ...[
              IconButton(
                icon: const Icon(Icons.volume_up_rounded),
                tooltip: 'تشغيل نغمة تنبيه تقفيل الخميس بصوت عالي 🔊',
                onPressed: () {
                  SoundService.playWeeklySettlementSound();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم إطلاق إشعار صوتي عالي لتقفيل الخميس 🔔', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.picture_as_pdf_rounded),
                tooltip: 'طباعة / حفظ كشف التقفيل PDF 🖨️',
                onPressed: () => PdfPrintService.printSettlementReportPdf(provider, report),
              ),
              IconButton(
                icon: const Icon(Icons.send_rounded),
                tooltip: 'إرسال كشف التقفيل واتساب لطاقم الإدارة 📲',
                onPressed: () {
                  final msg = WhatsAppService.buildSettlementReportMessage(provider, report);
                  WhatsAppService.shareMessage(context: context, message: msg);
                },
              ),
              IconButton(
                icon: const Icon(Icons.download),
                tooltip: 'تصدير كشف التقفيل لإكسيل 📊',
                onPressed: () => ExportService.exportSettlementReportToExcel(report),
              ),
            ] else ...[
              IconButton(
                icon: const Icon(Icons.picture_as_pdf_rounded),
                tooltip: 'طباعة PDF',
                onPressed: () => PdfPrintService.printSettlementReportPdf(provider, report),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (v) {
                  if (v == 'wa') {
                    final msg = WhatsAppService.buildSettlementReportMessage(provider, report);
                    WhatsAppService.shareMessage(context: context, message: msg);
                  } else if (v == 'excel') {
                    ExportService.exportSettlementReportToExcel(report);
                  } else if (v == 'sound') {
                    SoundService.playWeeklySettlementSound();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'wa', child: Text('📲 إرسال الكشف واتساب للإدارة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  PopupMenuItem(value: 'excel', child: Text('📊 تصدير لإكسيل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  PopupMenuItem(value: 'sound', child: Text('🔊 تجربة صوت تقفيل الخميس', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                ],
              ),
            ],
          ],
          bottom: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFF5EEAD4),
            unselectedLabelColor: Colors.white70,
            indicatorColor: const Color(0xFF5EEAD4),
            indicatorWeight: 3,
            labelStyle: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: isMobile ? 12 : 13.5),
            unselectedLabelStyle: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: isMobile ? 11.5 : 13),
            tabs: [
              Tab(
                icon: const Icon(Icons.calendar_view_week, size: 19),
                text: isMobile ? 'التقفيل الأسبوعي' : 'التقفيل الأسبوعي (دورة الخميس)',
              ),
              Tab(
                icon: const Icon(Icons.calendar_month, size: 19),
                text: isMobile ? 'التقفيل الشهري' : 'التقفيل الشهري (نهاية الشهر)',
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            // Period Selector & Navigation Bar (never overflows on mobile!)
            Container(
              padding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 16, vertical: 8),
              color: Colors.white,
              child: Row(
                children: [
                  if (isWeekly) ...[
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'الأسبوع السابق',
                      onPressed: () => _initWeeklyDates(DateTime.now(), _weeklyOffset - 1),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                            initialDateRange: DateTimeRange(start: _weeklyStartDate, end: _weeklyEndDate),
                          );
                          if (picked != null) {
                            setState(() {
                              _weeklyStartDate = picked.start;
                              _weeklyEndDate = DateTime(picked.end.year, picked.end.month, picked.end.day, 23, 59, 59);
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.primary.withValues(alpha: 0.2)),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              const Icon(Icons.date_range, color: AppTheme.primary, size: 17),
                              Text(
                                '${_dateFormat.format(_weeklyStartDate)}  ←  ${_dateFormat.format(_weeklyEndDate)}',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontWeight: FontWeight.w900, fontFamily: 'Cairo', fontSize: isMobile ? 11.5 : 13.5, color: AppTheme.primary),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _weeklyOffset == 0 ? Colors.green : Colors.grey,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _weeklyOffset == 0 ? 'الأسبوع الحالي (الخميس)' : (_weeklyOffset == -1 ? 'الأسبوع الماضي' : 'أسبوع مخصص'),
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'الأسبوع التالي',
                      onPressed: _weeklyOffset < 0 ? () => _initWeeklyDates(DateTime.now(), _weeklyOffset + 1) : null,
                    ),
                  ] else ...[
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'الشهر السابق',
                      onPressed: () {
                        setState(() {
                          if (_monthlyMonth == 1) {
                            _monthlyMonth = 12;
                            _monthlyYear--;
                          } else {
                            _monthlyMonth--;
                          }
                        });
                      },
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.2)),
                        ),
                        child: Text(
                          'شهر $_monthlyMonth / $_monthlyYear (${_dateFormat.format(start)} ← ${_dateFormat.format(end)})',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w900, fontFamily: 'Cairo', fontSize: isMobile ? 11.5 : 14, color: AppTheme.primary),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'الشهر التالي',
                      onPressed: () {
                        setState(() {
                          if (_monthlyMonth == 12) {
                            _monthlyMonth = 1;
                            _monthlyYear++;
                          } else {
                            _monthlyMonth++;
                          }
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),

            // Top Summary KPI Cards (7 Metrics — horizontal scroll on mobile so ZERO digits are EVER clipped!)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
              color: AppTheme.primary,
              child: isMobile
                  ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: summaryKpiCards),
                    )
                  : Row(children: summaryKpiCards),
            ),

            // Filter Tabs & Search (cleanly stacked on mobile so nothing overlaps!)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 8),
              child: isMobile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: Text('الكل (${filteredCaregivers.length + filteredClients.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                selected: _viewFilter == 'all',
                                selectedColor: AppTheme.primary.withValues(alpha: 0.15),
                                onSelected: (val) { if (val) setState(() => _viewFilter = 'all'); },
                              ),
                              const SizedBox(width: 6),
                              ChoiceChip(
                                avatar: const Icon(Icons.healing, size: 14),
                                label: Text('مقدمو الخدمة (${filteredCaregivers.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                selected: _viewFilter == 'caregivers',
                                selectedColor: Colors.teal.shade100,
                                onSelected: (val) { if (val) setState(() => _viewFilter = 'caregivers'); },
                              ),
                              const SizedBox(width: 6),
                              ChoiceChip(
                                avatar: const Icon(Icons.person, size: 14),
                                label: Text('العملاء والحالات (${filteredClients.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                selected: _viewFilter == 'clients',
                                selectedColor: Colors.blue.shade100,
                                onSelected: (val) { if (val) setState(() => _viewFilter = 'clients'); },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            hintText: 'بحث باسم الممرض، العميل، أو الحالة...',
                            hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                            prefixIcon: const Icon(Icons.search, size: 19),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 17),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onChanged: (val) => setState(() => _searchQuery = val.trim()),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        ChoiceChip(
                          label: Text('الكل (${filteredCaregivers.length + filteredClients.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          selected: _viewFilter == 'all',
                          selectedColor: AppTheme.primary.withValues(alpha: 0.15),
                          onSelected: (val) { if (val) setState(() => _viewFilter = 'all'); },
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          avatar: const Icon(Icons.healing, size: 14),
                          label: Text('مقدمو الخدمة (${filteredCaregivers.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          selected: _viewFilter == 'caregivers',
                          selectedColor: Colors.teal.shade100,
                          onSelected: (val) { if (val) setState(() => _viewFilter = 'caregivers'); },
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          avatar: const Icon(Icons.person, size: 14),
                          label: Text('العملاء والحالات (${filteredClients.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          selected: _viewFilter == 'clients',
                          selectedColor: Colors.blue.shade100,
                          onSelected: (val) { if (val) setState(() => _viewFilter = 'clients'); },
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            decoration: InputDecoration(
                              hintText: 'بحث باسم الممرض، العميل، أو الحالة...',
                              hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                              prefixIcon: const Icon(Icons.search, size: 18),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 16),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : null,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                          ),
                        ),
                      ],
                    ),
            ),

            // Content List
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                children: [
                  // Caregivers Section
                  if (_viewFilter == 'all' || _viewFilter == 'caregivers') ...[
                    _buildSectionHeader(
                      'كشف تقفيل مقدمي الخدمة (التمريض)',
                      'عدد الكوادر النشطة: ${filteredCaregivers.length} • إجمالي الورديات: ${report.totalShiftsCount} • صافي المتبقي صرفه: ${report.totalCaregiverNetPayable.toStringAsFixed(0)} ج.م',
                      Icons.healing,
                      Colors.teal,
                    ),
                    if (filteredCaregivers.isEmpty)
                      _buildEmptyState('لا توجد ورديات أو مستحقات تمريض مسجلة خلال هذه الفترة')
                    else
                      ...filteredCaregivers.map((cg) => _buildCaregiverCard(context, cg)),
                    const SizedBox(height: 16),
                  ],

                  // Clients Section
                  if (_viewFilter == 'all' || _viewFilter == 'clients') ...[
                    _buildSectionHeader(
                      'كشف تقفيل الحالات والعملاء',
                      'عدد الحالات: ${filteredClients.length} • إجمالي المطالبات: ${report.totalClientAccruedCost.toStringAsFixed(0)} ج.م • المحصل: ${report.totalClientCollected.toStringAsFixed(0)} ج.م',
                      Icons.medical_services,
                      AppTheme.primary,
                    ),
                    if (filteredClients.isEmpty)
                      _buildEmptyState('لا توجد مطالبات أو عملاء نشطين خلال هذه الفترة')
                    else
                      ...filteredClients.map((cl) => _buildClientCard(context, cl)),
                    const SizedBox(height: 24),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryKpi(String label, String value, IconData icon, {bool isHighlight = false, bool isWarning = false, bool isProfit = false, bool isMobile = false}) {
    Color bg = Colors.white.withValues(alpha: 0.14);
    Color txtColor = Colors.white;

    if (isHighlight) {
      bg = Colors.amber.shade400;
      txtColor = Colors.black87;
    } else if (isWarning) {
      bg = Colors.orange.shade300;
      txtColor = Colors.black87;
    } else if (isProfit) {
      bg = Colors.greenAccent.shade400;
      txtColor = Colors.black87;
    }

    final card = Container(
      width: isMobile ? 128 : null,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: txtColor),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(fontSize: 10.5, fontFamily: 'Cairo', color: txtColor, fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: txtColor),
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );

    return isMobile ? card : Expanded(child: card);
  }

  Widget _buildSectionHeader(String title, String subtitle, IconData icon, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 14, color: color)),
                Text(subtitle, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String msg) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Center(
        child: Text(msg, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildCaregiverCard(BuildContext context, CaregiverSettlementItem cg) {
    final hasPayable = cg.periodNetDue > 0;
    final isMobile = MediaQuery.of(context).size.width < 760;
    final numFmt = NumberFormat('#,##0', 'en_US');

    final metrics = [
      _buildDataCell('عدد الورديات', '${cg.shiftsCount} وردية', isMobile: isMobile),
      _buildDataCell('اليومية', '${numFmt.format(cg.dailyRate)} ج', isMobile: isMobile),
      _buildDataCell('إجمالي المستحق', '${numFmt.format(cg.totalEarned)} ج', isBold: true, isMobile: isMobile),
      _buildDataCell('السلف', '${numFmt.format(cg.advances)} ج', color: Colors.orange.shade800, isMobile: isMobile),
      _buildDataCell('المسدد', '${numFmt.format(cg.payouts)} ج', isMobile: isMobile),
      _buildDataCell(
        'صافي الصرف 💵',
        '${numFmt.format(cg.periodNetDue)} ج',
        isBold: true,
        color: hasPayable ? Colors.green.shade800 : Colors.grey,
        isHighlighted: hasPayable,
        isMobile: isMobile,
      ),
      _buildDataCell('الرصيد التراكمي', '${numFmt.format(cg.allTimeRemaining)} ج', isBold: true, isMobile: isMobile),
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 12 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Avatar + Full Caregiver Name + Code (never squeezed by buttons!)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: Colors.teal.shade50,
                  child: const Icon(Icons.person, color: Colors.teal, size: 22),
                ),
                const SizedBox(width: 10),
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
                            cg.nurseName,
                            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: isMobile ? 14.5 : 16, color: const Color(0xFF0F172A)),
                          ),
                          if (cg.nurseCode != null && cg.nurseCode!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(cg.nurseCode!, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blue.shade900, fontWeight: FontWeight.w900)),
                            ),
                        ],
                      ),
                      if (cg.clientNames.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          'الحالات المنفذة: ${cg.clientNames.join("، ")}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Row 2: All Action Buttons cleanly wrapped (zero overlap on mobile or desktop!)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    _showAddNurseTransactionDialog(
                      context: context,
                      nurseName: cg.nurseName,
                      defaultAmount: cg.periodNetDue > 0 ? cg.periodNetDue : 0,
                      defaultType: 'payout',
                    );
                  },
                  icon: const Icon(Icons.payments_outlined, size: 16),
                  label: const Text('صرف المستحق 💵', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    _showAddNurseTransactionDialog(
                      context: context,
                      nurseName: cg.nurseName,
                      defaultAmount: 0,
                      defaultType: 'advance',
                    );
                  },
                  icon: const Icon(Icons.handshake_outlined, size: 16),
                  label: const Text('سلفة 🤝', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    final provider = context.read<AppProvider>();
                    WhatsAppService.shareDetailedCaregiverStatement(
                      context: context,
                      provider: provider,
                      nurseName: cg.nurseName,
                      overridePhone: cg.nursePhone,
                    );
                  },
                  icon: const Icon(Icons.chat_rounded, size: 15),
                  label: const Text('حسابه واتساب 📲', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final provider = context.read<AppProvider>();
                    PdfPrintService.printNurseAccountStatementPdf(provider, cg.nurseName);
                  },
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 15, color: Color(0xFFB91C1C)),
                  label: const Text('PDF', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFB91C1C))),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.red.shade300),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),

            // Financial Breakdown (clean Wrap grid on mobile, full Row on desktop — ZERO clipped numbers!)
            isMobile
                ? Wrap(spacing: 6, runSpacing: 6, children: metrics)
                : Row(children: metrics),
          ],
        ),
      ),
    );
  }

  Widget _buildClientCard(BuildContext context, ClientSettlementItem cl) {
    final c = cl.client;
    final hasDebt = cl.periodRemaining > 0;
    final isMobile = MediaQuery.of(context).size.width < 760;
    final numFmt = NumberFormat('#,##0', 'en_US');

    final metrics = [
      _buildDataCell('أيام الفترة', '${cl.daysServedInPeriod} يوم', isMobile: isMobile),
      _buildDataCell('سعر اليوم', '${numFmt.format(cl.dailyPrice)} ج', isMobile: isMobile),
      _buildDataCell('قيمة الفترة', '${numFmt.format(cl.periodAccruedCost)} ج', isBold: true, isMobile: isMobile),
      _buildDataCell('التحصيلات', '${numFmt.format(cl.periodCollected)} ج', color: Colors.green.shade800, isMobile: isMobile),
      _buildDataCell(
        'باقي الفترة',
        '${numFmt.format(cl.periodRemaining)} ج',
        isBold: true,
        color: hasDebt ? Colors.red.shade800 : Colors.teal,
        isHighlighted: hasDebt,
        isMobile: isMobile,
      ),
      _buildDataCell('الرصيد الشامل', '${numFmt.format(cl.allTimeBalance)} ج', isBold: true, isMobile: isMobile),
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 12 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppTheme.primary.withValues(alpha: 0.08),
                  child: const Icon(Icons.person, color: AppTheme.primary, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(c.name, style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: isMobile ? 14.5 : 16)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.teal.shade50,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: Colors.teal.shade200),
                            ),
                            child: Text(
                              c.scheduleDescriptionArabic,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.teal),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: Colors.amber.shade300),
                            ),
                            child: Text(
                              c.settlementFrequencyArabic,
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.amber.shade900, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'الممرض المسند: ${c.nurseAssigned ?? "غير محدد"} • التليفون: ${c.phone}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => ActivateWeeklyServiceDialog(client: c),
                    );
                  },
                  icon: const Icon(Icons.flash_on, size: 15, color: Colors.deepPurple),
                  label: const Text('تفعيل الأسبوع ⚡', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.deepPurple, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: const BorderSide(color: Colors.deepPurple),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => PaymentDialog(preSelectedClient: c),
                    );
                  },
                  icon: const Icon(Icons.credit_card, size: 15),
                  label: const Text('تحصيل دفعة 💳', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final provider = context.read<AppProvider>();
                    PdfPrintService.printClientAccountStatementPdf(provider, c);
                  },
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 15, color: Color(0xFFB91C1C)),
                  label: const Text('PDF', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFB91C1C))),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide(color: Colors.red.shade300),
                  ),
                ),
              ],
            ),
            const Divider(height: 16),

            isMobile
                ? Wrap(spacing: 6, runSpacing: 6, children: metrics)
                : Row(children: metrics),
          ],
        ),
      ),
    );
  }

  Widget _buildDataCell(String label, String value, {bool isBold = false, Color? color, bool isHighlighted = false, bool isMobile = false}) {
    final box = Container(
      width: isMobile ? 102 : null,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
      decoration: BoxDecoration(
        color: isHighlighted
            ? (color ?? AppTheme.primary).withValues(alpha: 0.12)
            : (isMobile ? const Color(0xFFF8FAFC) : Colors.transparent),
        borderRadius: BorderRadius.circular(8),
        border: isMobile
            ? Border.all(color: isHighlighted ? (color ?? AppTheme.primary).withValues(alpha: 0.35) : const Color(0xFFE2E8F0))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, fontFamily: 'Cairo', color: Color(0xFF475569), fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isBold ? FontWeight.w900 : FontWeight.bold,
                fontFamily: 'Cairo',
                color: color ?? Colors.black87,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );

    return isMobile ? box : Expanded(child: box);
  }
}
