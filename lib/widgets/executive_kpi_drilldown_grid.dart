import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../screens/client_detail_screen.dart';
import 'treasury_movements_dialog.dart';
import '../services/pdf_print_service.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_date_format.dart';

/// لوحة الـ 7 مؤشرات التفاعلية في التقارير وصافي الأرباح (كل مؤشر يفتح تفاصيله الفورية بالضغط)
class ExecutiveKpiDrilldownGrid extends StatelessWidget {
  const ExecutiveKpiDrilldownGrid({super.key});

  String _fmtMoney(double v) => '${NumberFormat('#,##0').format(v)} ج.م';

  String _fmtDays(double days) {
    if ((days - days.roundToDouble()).abs() < 0.05) {
      return '${days.round()} وردية';
    }
    return '${days.toStringAsFixed(1)} وردية';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final activeCount = provider.activeClients.length;
    final todayProfit = provider.todayGrossProfit;
    final clientDebts = provider.totalClientDebtsOwedToCompany;
    final unpaidNurseDues = provider.totalUnpaidCaregiverDues;
    final forecast = provider.getMonthlyProfitForecast();
    final projectedMonthlyProfit = (forecast['projectedMonthlyProfit'] as num).toDouble();
    final activePartnerLoans = provider.totalActivePartnerLoans;
    final treasuryNow = provider.totalTreasuryBalance;

    final cards = <Widget>[
      _buildKpiTile(
        context: context,
        icon: Icons.people_alt_rounded,
        title: '1. عدد الحالات النشطة',
        value: '$activeCount حالة',
        subtitle: 'اضغط لعرض الممرض ومستحقاته لكل حالة',
        accent: const Color(0xFF0F766E),
        bg: const Color(0xFFF0FDFA),
        onTap: () => _showActiveCasesDialog(context, provider),
      ),
      _buildKpiTile(
        context: context,
        icon: Icons.trending_up_rounded,
        title: '2. الربح اليومي',
        value: _fmtMoney(todayProfit),
        subtitle: '${provider.todayEffectiveShifts.length} وردية اليوم • اضغط للتفاصيل',
        accent: const Color(0xFF047857),
        bg: const Color(0xFFECFDF5),
        onTap: () => _showDailyProfitDialog(context, provider),
      ),
      _buildKpiTile(
        context: context,
        icon: Icons.warning_amber_rounded,
        title: '3. مديونية العملاء',
        value: _fmtMoney(clientDebts),
        subtitle: 'اضغط لمعرفة كل عميل وعدد الورديات',
        accent: const Color(0xFFB91C1C),
        bg: const Color(0xFFFEF2F2),
        onTap: () => _showClientDebtsDialog(context, provider),
      ),
      _buildKpiTile(
        context: context,
        icon: Icons.medical_services_rounded,
        title: '4. مستحقات التمريض',
        value: _fmtMoney(unpaidNurseDues),
        subtitle: 'اضغط لعرض المستحقات والسلف لكل ممرض',
        accent: const Color(0xFFC2410C),
        bg: const Color(0xFFFFF7ED),
        onTap: () => _showCaregiverDuesDialog(context, provider),
      ),
      _buildKpiTile(
        context: context,
        icon: Icons.auto_graph_rounded,
        title: '5. توقعات الربح الشهري',
        value: _fmtMoney(projectedMonthlyProfit),
        subtitle: 'بناءً على الحالات النشطة • اضغط لنصيب الشركاء',
        accent: const Color(0xFF1D4ED8),
        bg: const Color(0xFFEFF6FF),
        onTap: () => _showMonthlyForecastDialog(context, provider),
      ),
      _buildKpiTile(
        context: context,
        icon: Icons.handshake_rounded,
        title: '6. حسابات وسلف الشركاء',
        value: _fmtMoney(activePartnerLoans),
        subtitle: 'اضغط لعرض سلف وقروض كل شريك',
        accent: const Color(0xFF7C3AED),
        bg: const Color(0xFFF5F3FF),
        onTap: () => _showPartnerAccountsDialog(context, provider),
      ),
      _buildKpiTile(
        context: context,
        icon: Icons.account_balance_rounded,
        title: '7. رصيد الخزنة الآن',
        value: _fmtMoney(treasuryNow),
        subtitle: 'المجمد + العملاء + التمريض + الأرباح (اضغط)',
        accent: AppTheme.primary,
        bg: const Color(0xFFF1F5F9),
        isFullHighlight: true,
        onTap: () => _showTreasuryBreakdownDialog(context, provider),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.touch_app_rounded, color: AppTheme.primary, size: 20),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'مؤشرات القيادة التفاعلية (اضغط على أي مؤشر لعرض التفاصيل الكاملة)',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.primary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final cols = width >= 960 ? 4 : (width >= 600 ? 3 : 2);
            final aspect = width >= 960 ? 1.85 : (width >= 600 ? 1.7 : 1.32);
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: aspect,
              children: cards,
            );
          },
        ),
      ],
    );
  }

  Widget _buildKpiTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String value,
    required String subtitle,
    required Color accent,
    required Color bg,
    required VoidCallback onTap,
    bool isFullHighlight = false,
  }) {
    return Material(
      color: isFullHighlight ? AppTheme.primary : bg,
      borderRadius: BorderRadius.circular(14),
      elevation: isFullHighlight ? 3 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isFullHighlight ? const Color(0xFF2DD4BF) : accent.withOpacity(0.35),
              width: isFullHighlight ? 1.8 : 1.3,
            ),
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
                      color: isFullHighlight ? Colors.white.withOpacity(0.15) : accent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 17, color: isFullHighlight ? const Color(0xFF2DD4BF) : accent),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isFullHighlight ? Colors.white : AppTheme.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 12,
                    color: isFullHighlight ? const Color(0xFF2DD4BF) : accent,
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  value,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isFullHighlight ? const Color(0xFF2DD4BF) : accent,
                  ),
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isFullHighlight ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Reusable Dialog Shell
  void _openDetailDialog({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color headerColor,
    required Widget body,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: headerColor,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  child: Row(
                    children: [
                      Icon(icon, color: Colors.white, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            Text(
                              subtitle,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFE2E8F0)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, color: Colors.white, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: body,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==============================================================
  // 1. الحالات النشطة -> اسم مقدم الخدمة لكل حالة وله مبلغ قد إيه
  // ==============================================================
  void _showActiveCasesDialog(BuildContext context, AppProvider provider) {
    final active = provider.activeClients;
    _openDetailDialog(
      context: context,
      title: 'الحالات النشطة حالياً (${active.length} حالة)',
      subtitle: 'مقدم الخدمة المكلف بكل حالة والمبلغ المستحق له حالياً',
      icon: Icons.people_alt_rounded,
      headerColor: const Color(0xFF0F766E),
      body: active.isEmpty
          ? _emptyBox('لا توجد حالات نشطة حالياً')
          : Column(
              children: active.map((c) {
                final nurseName = (c.nurseAssigned ?? '').trim();
                final hasNurse = nurseName.isNotEmpty && nurseName != 'غير محدد' && nurseName != 'متغير';
                final cg = hasNurse ? provider.findCaregiverByName(nurseName) : null;
                final nurseRem = hasNurse ? provider.getNurseRemainingBalance(nurseName) : 0.0;
                final nurseEarned = hasNurse ? provider.getNurseTotalEarned(nurseName) : 0.0;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.teal.shade200),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ClientDetailScreen(clientId: c.id)));
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.name,
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.primary),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDFA),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: Colors.teal.shade300),
                                ),
                                child: Text(
                                  c.scheduleDescriptionArabic,
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.badge_outlined, size: 16, color: Color(0xFF0F766E)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  hasNurse
                                      ? 'مقدم الخدمة: $nurseName${cg?.code.isNotEmpty == true ? " (${cg!.code})" : ""}'
                                      : 'مقدم الخدمة: ${nurseName.isEmpty ? "غير محدد" : nurseName}',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _pill(
                                hasNurse
                                    ? (nurseRem > 0
                                        ? 'المستحق له الآن: ${_fmtMoney(nurseRem)}'
                                        : (nurseRem < 0 ? 'عليه سلف: ${_fmtMoney(nurseRem.abs())}' : 'حسابه خالص (0 ج)'))
                                    : 'تمريض متغير — راجع دفتر الورديات',
                                nurseRem > 0 ? const Color(0xFF047857) : (nurseRem < 0 ? Colors.red.shade700 : Colors.blueGrey.shade700),
                                nurseRem > 0 ? const Color(0xFFECFDF5) : (nurseRem < 0 ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9)),
                              ),
                              if (hasNurse)
                                _pill('إجمالي أجر شغله: ${_fmtMoney(nurseEarned)}', AppTheme.primary, const Color(0xFFEFF6FF)),
                              _pill('سعر العميل/الممرض: ${c.dailyPrice.toStringAsFixed(0)} / ${c.nurseDailyPrice.toStringAsFixed(0)} ج', Colors.blueGrey.shade800, const Color(0xFFF8FAFC)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  // ==============================================================
  // 2. الربح اليومي -> أسماء الحالات وربح الشركة من كل حالة
  // ==============================================================
  void _showDailyProfitDialog(BuildContext context, AppProvider provider) {
    final shifts = provider.todayEffectiveShifts;
    final totalRev = shifts.fold(0.0, (s, d) => s + d.clientPrice);
    final totalNurse = shifts.fold(0.0, (s, d) => s + d.nursePrice);
    final totalProfit = shifts.fold(0.0, (s, d) => s + d.companyDayProfit);
    final todayStr = ArabicDateFmt.date.format(DateTime.now());

    _openDetailDialog(
      context: context,
      title: 'تفصيل الربح اليومي ($todayStr)',
      subtitle: 'أسماء الحالات التي عملت اليوم وربح الشركة من كل حالة',
      icon: Icons.trending_up_rounded,
      headerColor: const Color(0xFF047857),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF6EE7B7)),
            ),
            child: Row(
              children: [
                _summaryCol('إيرادات اليوم', _fmtMoney(totalRev), AppTheme.primary),
                _summaryCol('أجور التمريض', _fmtMoney(totalNurse), const Color(0xFFC2410C)),
                _summaryCol('ربح الشركة اليوم', _fmtMoney(totalProfit), const Color(0xFF047857)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (shifts.isEmpty)
            _emptyBox('لا توجد ورديات مسجلة أو مفعّلة بتاريخ اليوم (قد تكون بعض الحالات في يوم إجازتها الأسبوعي)')
          else
            ...shifts.map((s) {
              final dayProfit = s.companyDayProfit;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: dayProfit >= 0 ? Colors.green.shade200 : Colors.red.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.clientName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                            Text(
                              'الممرض: ${s.nurseName} • سعر العميل: ${s.clientPrice.toStringAsFixed(0)} ج − الممرض: ${s.nursePrice.toStringAsFixed(0)} ج',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: dayProfit >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${dayProfit >= 0 ? "+" : ""}${_fmtMoney(dayProfit)}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: dayProfit >= 0 ? const Color(0xFF047857) : Colors.red.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // ==============================================================
  // 3. مديونية العملاء -> كل عميل عليه كام وبتاع كام وردية
  // ==============================================================
  void _showClientDebtsDialog(BuildContext context, AppProvider provider) {
    final debtors = provider.clients
        .map((c) => (client: c, bal: provider.getClientBalance(c)))
        .where((e) => e.bal < -0.01)
        .toList()
      ..sort((a, b) => a.bal.compareTo(b.bal)); // Largest debt first

    final totalDebt = debtors.fold(0.0, (s, e) => s + e.bal.abs());

    _openDetailDialog(
      context: context,
      title: 'مديونية العملاء (${_fmtMoney(totalDebt)})',
      subtitle: 'كل عميل عليه مديونية وعدد الورديات المقابلة للمبلغ',
      icon: Icons.warning_amber_rounded,
      headerColor: const Color(0xFFB91C1C),
      body: debtors.isEmpty
          ? _emptyBox('ممتاز! لا توجد أي مديونيات مستحقة على العملاء حالياً ✅')
          : Column(
              children: debtors.map((e) {
                final c = e.client;
                final debt = e.bal.abs();
                final shiftsEq = c.dailyPrice > 0 ? (debt / c.dailyPrice) : 0.0;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.red.shade200),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ClientDetailScreen(clientId: c.id)));
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                                const SizedBox(height: 3),
                                Text(
                                  c.dailyPrice > 0
                                      ? 'ما يعادل: ${_fmtDays(shiftsEq)} (بسعر ${c.dailyPrice.toStringAsFixed(0)} ج/وردية)'
                                      : 'يرجى تحديد سعر اليومية لحساب عدد الورديات',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                ),
                                if (c.phone.isNotEmpty)
                                  Text('هاتف: ${c.phone}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _fmtMoney(debt),
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.red.shade800),
                              ),
                              if (c.dailyPrice > 0)
                                _pill(_fmtDays(shiftsEq), Colors.red.shade800, const Color(0xFFFEF2F2)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  // ==============================================================
  // 4. مستحقات التمريض -> مستحقات كل مقدم خدمة والسلف اللي واخدها
  // ==============================================================
  void _showCaregiverDuesDialog(BuildContext context, AppProvider provider) {
    final items = <Map<String, dynamic>>[];
    for (final name in provider.allNurseNames) {
      final cg = provider.findCaregiverByName(name);
      final days = provider.getNurseDaysCount(name);
      final earned = provider.getNurseTotalEarned(name);
      final advances = provider.getNurseTotalAdvances(name);
      final payouts = provider.getNurseTotalPayouts(name);
      final rem = provider.getNurseRemainingBalance(name);
      if (days == 0 && earned == 0 && advances == 0 && payouts == 0 && rem.abs() < 0.01) continue;
      items.add({
        'name': name,
        'cg': cg,
        'days': days,
        'earned': earned,
        'advances': advances,
        'payouts': payouts,
        'rem': rem,
      });
    }
    items.sort((a, b) => (b['rem'] as double).compareTo(a['rem'] as double));

    final totalDue = provider.totalUnpaidCaregiverDues;
    final totalAdv = items.fold(0.0, (s, e) => s + (e['advances'] as double));

    _openDetailDialog(
      context: context,
      title: 'مستحقات وسلف التمريض (${_fmtMoney(totalDue)})',
      subtitle: 'تفصيل مستحقات كل مقدم خدمة والسلف المخصومة تحت حساب الخدمة',
      icon: Icons.medical_services_rounded,
      headerColor: const Color(0xFFC2410C),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade300),
            ),
            child: Row(
              children: [
                _summaryCol('صافي المستحق لهم', _fmtMoney(totalDue), const Color(0xFF047857)),
                _summaryCol('إجمالي السلف المسجلة', _fmtMoney(totalAdv), const Color(0xFFB91C1C)),
                _summaryCol('عدد الكوادر بحساب', '${items.length}', AppTheme.primary),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            _emptyBox('لا توجد مستحقات أو سلف مسجلة لمقدمي الخدمة حالياً')
          else
            ...items.map((item) {
              final name = item['name'] as String;
              final cg = item['cg'];
              final days = item['days'] as int;
              final earned = item['earned'] as double;
              final adv = item['advances'] as double;
              final pay = item['payouts'] as double;
              final rem = item['rem'] as double;
              final String? cgNotes = cg?.notes as String?;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: rem > 0 ? Colors.green.shade200 : Colors.grey.shade300),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              cg != null && (cg.code as String).isNotEmpty ? '$name (${cg.code})' : name,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: AppTheme.primary),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chat_rounded, size: 19, color: Color(0xFF15803D)),
                            tooltip: 'إرسال كشف الحساب واتساب 📲',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                            onPressed: () => WhatsAppService.shareDetailedCaregiverStatement(
                              context: context,
                              provider: provider,
                              nurseName: name,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.picture_as_pdf_rounded, size: 19, color: Color(0xFFB91C1C)),
                            tooltip: 'طباعة / PDF كشف الحساب',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                            onPressed: () => PdfPrintService.printNurseAccountStatementPdf(provider, name),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _pill('أيام: $days', AppTheme.primary, const Color(0xFFF1F5F9)),
                          _pill('المستحق: ${_fmtMoney(earned)}', const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
                          _pill('السلف: ${_fmtMoney(adv)}', const Color(0xFFB91C1C), const Color(0xFFFEF2F2)),
                          if (pay > 0) _pill('منصرف: ${_fmtMoney(pay)}', Colors.blueGrey.shade800, const Color(0xFFF8FAFC)),
                          _pill(
                            rem > 0 ? 'صافي له: ${_fmtMoney(rem)}' : (rem < 0 ? 'عليه: ${_fmtMoney(rem.abs())}' : 'خالص 0'),
                            rem > 0 ? const Color(0xFF047857) : (rem < 0 ? Colors.red.shade800 : Colors.blueGrey.shade700),
                            rem > 0 ? const Color(0xFFECFDF5) : (rem < 0 ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9)),
                          ),
                        ],
                      ),
                      if (cgNotes != null && cgNotes.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          cgNotes,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // ==============================================================
  // 5. توقعات الربح الشهري -> بناءً على الحالات النشطة ونصيب كل شريك
  // ==============================================================
  void _showMonthlyForecastDialog(BuildContext context, AppProvider provider) {
    final f = provider.getMonthlyProfitForecast();
    final monthlyRev = (f['projectedMonthlyRevenue'] as num).toDouble();
    final monthlyNurse = (f['projectedMonthlyNurseCost'] as num).toDouble();
    final monthlyProfit = (f['projectedMonthlyProfit'] as num).toDouble();
    final breakdown = (f['breakdown'] as List<Map<String, dynamic>>);

    _openDetailDialog(
      context: context,
      title: 'توقعات الربح الشهري (${_fmtMoney(monthlyProfit)})',
      subtitle: 'بناءً على ${f['activeCount']} حالة نشطة حالياً (30 يوماً) وتوزيع أنصبة الشركاء',
      icon: Icons.auto_graph_rounded,
      headerColor: const Color(0xFF1D4ED8),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF93C5FD)),
            ),
            child: Row(
              children: [
                _summaryCol('إيرادات شهرية متوقعة', _fmtMoney(monthlyRev), AppTheme.primary),
                _summaryCol('أجور تمريض متوقعة', _fmtMoney(monthlyNurse), const Color(0xFFC2410C)),
                _summaryCol('الربح الشهري المتوقع', _fmtMoney(monthlyProfit), const Color(0xFF047857)),
              ],
            ),
          ),
          const SizedBox(height: 12),

          const Text(
            '🤝 نصيب كل شريك المتوقع من هذا الربح (وفق قواعد دورة 23):',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
          ),
          const SizedBox(height: 6),
          _buildPartnerForecastRow(
            name: 'أ/ وهدان (40%)',
            base: (f['wahdanBase'] as num).toDouble(),
            finalShare: (f['wahdanFinal'] as num).toDouble(),
            loanDed: (f['wahdanLoan'] as num).toDouble(),
            netPayout: (f['wahdanNet'] as num).toDouble(),
            note: (f['wahdanAdminDeduction'] as num).toDouble() > 0
                ? 'بعد خصم دعم حد أدنى شيماء: -${_fmtMoney((f['wahdanAdminDeduction'] as num).toDouble())}'
                : null,
          ),
          _buildPartnerForecastRow(
            name: 'أ/ شيماء (40% — حد أدنى 6,000 ج)',
            base: (f['shimaaBase'] as num).toDouble(),
            finalShare: (f['shimaaFinal'] as num).toDouble(),
            loanDed: (f['shimaaLoan'] as num).toDouble(),
            netPayout: (f['shimaaNet'] as num).toDouble(),
            note: (f['shimaaSubsidy'] as num).toDouble() > 0
                ? 'شامل دعم ضمان 6,000 ج (+${_fmtMoney((f['shimaaSubsidy'] as num).toDouble())})'
                : null,
          ),
          _buildPartnerForecastRow(
            name: 'أ/ زيزو (20%)',
            base: (f['zezoBase'] as num).toDouble(),
            finalShare: (f['zezoFinal'] as num).toDouble(),
            loanDed: (f['zezoLoan'] as num).toDouble(),
            netPayout: (f['zezoNet'] as num).toDouble(),
            note: (f['zezoAdminDeduction'] as num).toDouble() > 0
                ? 'بعد خصم دعم حد أدنى شيماء: -${_fmtMoney((f['zezoAdminDeduction'] as num).toDouble())}'
                : null,
          ),

          const SizedBox(height: 12),
          const Text(
            '📋 تفصيل مساهمة كل حالة نشطة في التوقع الشهري:',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
          ),
          const SizedBox(height: 6),
          ...breakdown.map((row) {
            final c = row['client'] as ClientModel;
            final mDays = row['monthlyDays'] as double;
            final dailyMargin = row['dailyMargin'] as double;
            final mProfit = row['monthlyProfit'] as double;
            final isPriced = row['isPriced'] as bool;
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
                        Text(c.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                        Text(
                          isPriced
                              ? '${mDays.toStringAsFixed(1)} يوم/شهر × هامش يومي ${dailyMargin.toStringAsFixed(0)} ج (${c.scheduleDescriptionArabic})'
                              : 'لم يُحدد سعر العميل اليومي بعد (يرجى إدخال السعر ليدخل في التوقع)',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    isPriced ? _fmtMoney(mProfit) : 'بانتظار السعر',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: !isPriced ? Colors.orange.shade800 : (mProfit >= 0 ? const Color(0xFF047857) : Colors.red.shade700),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 6),
          const Text(
            '* ملحوظة: التوقع محسوب على فروق الأسعار قبل خصم أي مصروفات تشغيلية متغيرة (مثل الإعلانات الشهرية).',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blueGrey),
          ),
        ],
      ),
    );
  }

  Widget _buildPartnerForecastRow({
    required String name,
    required double base,
    required double finalShare,
    required double loanDed,
    required double netPayout,
    String? note,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blue.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.primary))),
              Text(
                'صافي الصرف: ${_fmtMoney(netPayout)}',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('النصيب قبل السلف: ${_fmtMoney(finalShare)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
              if (loanDed > 0)
                Text('خصم قسط/سلفة: -${_fmtMoney(loanDed)}', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red.shade700)),
            ],
          ),
          if (note != null)
            Text(note, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
        ],
      ),
    );
  }

  // ==============================================================
  // 6. حسابات الشركاء -> سلف وقروض كل شريك
  // ==============================================================
  void _showPartnerAccountsDialog(BuildContext context, AppProvider provider) {
    final dateFmt = ArabicDateFmt.date;
    _openDetailDialog(
      context: context,
      title: 'حسابات وسلف الشركاء (${_fmtMoney(provider.totalActivePartnerLoans)})',
      subtitle: 'تفصيل السلف والقروض القائمة والأقساط الشهرية لكل شريك',
      icon: Icons.handshake_rounded,
      headerColor: const Color(0xFF7C3AED),
      body: Column(
        children: AppProvider.partnerConfigs.map((cfg) {
          final username = cfg['username'] as String;
          final displayName = cfg['displayName'] as String;
          final loans = provider.getPartnerLoansList(username);
          final totalActive = provider.getPartnerActiveLoansTotal(username);
          final monthlyDed = provider.getPartnerMonthlyLoanDeduction(username);

          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: totalActive > 0 ? Colors.purple.shade200 : Colors.grey.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(displayName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                      ),
                      _pill(
                        totalActive > 0 ? 'سلف قائمة: ${_fmtMoney(totalActive)}' : 'لا توجد سلف (0 ج)',
                        totalActive > 0 ? const Color(0xFF7C3AED) : const Color(0xFF047857),
                        totalActive > 0 ? const Color(0xFFF5F3FF) : const Color(0xFFECFDF5),
                      ),
                    ],
                  ),
                  if (monthlyDed > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      'المستحق خصمه في التصفية القادمة: ${_fmtMoney(monthlyDed)}',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.red.shade700),
                    ),
                  ],
                  if (loans.isNotEmpty) ...[
                    const Divider(height: 14),
                    ...loans.map((l) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l.notes.isNotEmpty ? l.notes : l.repaymentTypeArabic,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primary),
                                    ),
                                  ),
                                  Text(
                                    'متبقي: ${_fmtMoney(l.remainingAmount)}',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: l.isFullyPaid ? const Color(0xFF047857) : Colors.red.shade700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'التاريخ: ${dateFmt.format(l.date)} • الأصل: ${_fmtMoney(l.totalAmount)} • المسدد: ${_fmtMoney(l.paidAmount)} • القسط: ${_fmtMoney(l.monthlyDeduction)}',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                              ),
                            ],
                          ),
                        )),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ==============================================================
  // 7. رصيد الخزنة الآن -> تفصيل تفاعلي (كل بند قابل للضغط للتفصيل!)
  // ==============================================================
  void _showTreasuryBreakdownDialog(BuildContext context, AppProvider provider) {
    final treasury = provider.totalTreasuryBalance;
    final cashReserve = provider.effectiveCashReserveInTreasury;
    final clientAdv = provider.totalClientAdvancesHeldByCompany;
    final nurseDue = provider.totalUnpaidCaregiverDues;
    final cashProfit = provider.totalDistributableTreasuryCash;

    _openDetailDialog(
      context: context,
      title: 'تفصيل رصيد الخزنة الآن (${_fmtMoney(treasury)})',
      subtitle: 'اضغط على أي بند بالأسفل لعرض تفصيله الكامل',
      icon: Icons.account_balance_rounded,
      headerColor: AppTheme.primary,
      body: Column(
        children: [
          // Channels mini row
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _summaryCol('🏦 البنك', _fmtMoney(provider.currentBankBalance), AppTheme.primary),
                _summaryCol('📱 المحفظة', _fmtMoney(provider.currentWalletBalance), const Color(0xFF0F766E)),
                _summaryCol('💵 الكاش', _fmtMoney(provider.currentCashBalance), const Color(0xFF047857)),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Tappable Item 1: Frozen Opening Reserve
          _buildTappableTreasuryItem(
            icon: Icons.shield_rounded,
            title: '1. الرصيد المجمد / الافتتاحي بالبنك',
            value: _fmtMoney(cashReserve),
            subtitle: 'أصل 36,000 ج − قرض رأس المال (${_fmtMoney(provider.capitalLoanOutstanding)}) • اضغط للتفصيل',
            color: const Color(0xFFB91C1C),
            bg: const Color(0xFFFEF2F2),
            onTap: () => _showFrozenReserveSubDialog(context, provider),
          ),
          const SizedBox(height: 8),

          // Tappable Item 2: Client Prepaid Advances
          _buildTappableTreasuryItem(
            icon: Icons.hourglass_top_rounded,
            title: '2. مستحقات / أمانات العملاء المقدمة',
            value: _fmtMoney(clientAdv),
            subtitle: 'دفعات مقدمة عن شغل لم يتم بعد • اضغط لعرض كل عميل وأيامه',
            color: const Color(0xFFB45309),
            bg: const Color(0xFFFFFBEB),
            onTap: () => _showClientAdvancesSubDialog(context, provider),
          ),
          const SizedBox(height: 8),

          // Tappable Item 3: Unpaid Caregiver Dues
          _buildTappableTreasuryItem(
            icon: Icons.medical_services_rounded,
            title: '3. مستحقات مقدمي الخدمة غير المنصرفة',
            value: _fmtMoney(nurseDue),
            subtitle: 'أجور متبقية للتمريض داخل الخزينة • اضغط لعرض كل ممرضة',
            color: const Color(0xFFC2410C),
            bg: const Color(0xFFFFF7ED),
            onTap: () => _showCaregiverDuesDialog(context, provider),
          ),
          const SizedBox(height: 8),

          // Tappable Item 4: Realized Cash Profit inside Treasury
          _buildTappableTreasuryItem(
            icon: Icons.verified_rounded,
            title: '4. صافي أرباح الشركة النقدية بالخزينة حتى اليوم',
            value: '${cashProfit >= 0 ? "+" : ""}${_fmtMoney(cashProfit)}',
            subtitle: 'الفرق الصافي الآمن للتوزيع • اضغط لتفصيل الأرباح المحققة والمؤجلة',
            color: cashProfit >= 0 ? const Color(0xFF047857) : Colors.red.shade800,
            bg: cashProfit >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
            onTap: () => _showProfitsSubDialog(context, provider),
          ),
          const SizedBox(height: 8),

          // Tappable Item 5: Full Editable Treasury Movements Ledger
          _buildTappableTreasuryItem(
            icon: Icons.receipt_long_rounded,
            title: '5. حركة الخزينة التفصيلية (وارد ومنصرف) مع إمكانية التعديل ✏️',
            value: '${provider.payments.length + provider.expenses.length} حركة',
            subtitle: 'عرض وتعديل وحذف كل الإيداعات والمصروفات والسلف والأرصدة الافتتاحية',
            color: const Color(0xFF0F766E),
            bg: const Color(0xFFF0FDFA),
            onTap: () {
              showDialog(
                context: context,
                builder: (_) => const TreasuryMovementsDialog(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTappableTreasuryItem({
    required IconData icon,
    required String title,
    required String value,
    required String subtitle,
    required Color color,
    required Color bg,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: color.withOpacity(0.4), width: 1.4),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.bold, color: color)),
                  Icon(Icons.arrow_back_ios_new_rounded, size: 13, color: color),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Level-2 Sub-Dialog A: Frozen Opening Reserve Details
  void _showFrozenReserveSubDialog(BuildContext context, AppProvider provider) {
    final capLoans = provider.partnerLoans.where((l) => l.repaymentType == 'installments').toList();
    _openDetailDialog(
      context: context,
      title: 'تفصيل الرصيد المجمد / الافتتاحي 🛡️',
      subtitle: 'رأس المال الأساسي للشركة (36,000 ج.م) وقرض رأس المال',
      icon: Icons.shield_rounded,
      headerColor: const Color(0xFFB91C1C),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kvRow('إجمالي الرصيد الافتتاحي / رأس المال:', _fmtMoney(AppProvider.mandatoryReserve), AppTheme.primary),
          _kvRow('− المتبقي من قرض رأس المال لدى الشركاء:', '- ${_fmtMoney(provider.capitalLoanOutstanding)}', Colors.red.shade700),
          const Divider(height: 16),
          _kvRow('= صافي المحجوز نقدياً داخل البنك حالياً:', _fmtMoney(provider.effectiveCashReserveInTreasury), const Color(0xFF047857), bold: true),
          const SizedBox(height: 12),
          const Text('تفاصيل قروض رأس المال (الأقساط الشهرية):', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.primary)),
          const SizedBox(height: 6),
          if (capLoans.isEmpty)
            _emptyBox('لا توجد قروض مقسطة من رأس المال حالياً — كامل الـ 36,000 ج.م موجودة نقداً بالبنك')
          else
            ...capLoans.map((l) => Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${l.partnerName} — ${l.notes.isNotEmpty ? l.notes : "قرض مقسّط"}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                        const SizedBox(height: 4),
                        Text(
                          'الأصل: ${_fmtMoney(l.totalAmount)} | المسدد: ${_fmtMoney(l.paidAmount)} | المتبقي: ${_fmtMoney(l.remainingAmount)} | القسط الشهري: ${_fmtMoney(l.monthlyDeduction)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                        ),
                      ],
                    ),
                  ),
                )),
        ],
      ),
    );
  }

  // Level-2 Sub-Dialog B: Client Prepaid Advances Details
  void _showClientAdvancesSubDialog(BuildContext context, AppProvider provider) {
    final prepaid = provider.clients
        .map((c) => (client: c, bal: provider.getClientBalance(c)))
        .where((e) => e.bal > 0.01)
        .toList()
      ..sort((a, b) => b.bal.compareTo(a.bal));

    _openDetailDialog(
      context: context,
      title: 'تفصيل أمانات العملاء المقدمة (${_fmtMoney(provider.totalClientAdvancesHeldByCompany)})',
      subtitle: 'أمانة أجور تمريض قادمة: ${_fmtMoney(provider.totalNurseAdvanceEscrowHeld)} | أرباح مؤجلة: ${_fmtMoney(provider.totalCompanyAdvanceMarginHeld)}',
      icon: Icons.hourglass_top_rounded,
      headerColor: const Color(0xFFB45309),
      body: prepaid.isEmpty
          ? _emptyBox('لا توجد دفعات مقدمة محتجزة للعملاء حالياً')
          : Column(
              children: prepaid.map((e) {
                final c = e.client;
                final bal = e.bal;
                final daysRem = c.dailyPrice > 0 ? (bal / c.dailyPrice) : 0.0;
                final nursePart = c.dailyPrice > 0 ? bal * (c.nurseDailyPrice / c.dailyPrice).clamp(0.0, 1.0) : 0.0;
                final marginPart = bal - nursePart;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.amber.shade300),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(c.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: AppTheme.primary))),
                            Text(_fmtMoney(bal), style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'يغطي: ${_fmtDays(daysRem)} • منه أمانة تمريض: ${_fmtMoney(nursePart)} | وربح مؤجل للشركة: ${_fmtMoney(marginPart)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  // Level-2 Sub-Dialog C: Distributable Profit Details (Exact Excel B49)
  void _showProfitsSubDialog(BuildContext context, AppProvider provider) {
    final b = provider.distributableProfitBreakdown;
    final treasury = b['treasury'] ?? 0.0;
    final partnerAdv = b['partnerAdvances'] ?? 0.0;
    final clientDebts = b['clientDebts'] ?? 0.0;
    final nurseOverpaid = b['nurseOverpaid'] ?? 0.0;
    final grossBefore = b['grossBeforeDeductions'] ?? 0.0;
    final unpaidCaregivers = b['unpaidCaregivers'] ?? 0.0;
    final nurseEscrow = b['nurseAdvanceEscrow'] ?? 0.0;
    final cashReserve = b['cashReserve'] ?? 0.0;
    final distributable = b['distributableProfit'] ?? 0.0;
    final conservative = b['conservativeEarnedOnly'] ?? 0.0;
    final deferred = b['companyAdvanceMargin'] ?? 0.0;

    _openDetailDialog(
      context: context,
      title: 'تفصيل الربح القابل للتوزيع (قبل وبعد كل خصم) ✅',
      subtitle: 'مطابق 100% لمعادلة شيت الإكسيل (توزيع الأرباح B42:B49)',
      icon: Icons.verified_rounded,
      headerColor: const Color(0xFF047857),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kvRow('💰 رصيد الخزائن الفعلي الآن:', '+ ${_fmtMoney(treasury)}', AppTheme.primary),
          _kvRow('+ سلف الشركاء من آخر توزيع:', '+ ${_fmtMoney(partnerAdv)}', const Color(0xFF7C3AED)),
          _kvRow('+ متأخرات مستحقة على العملاء:', '+ ${_fmtMoney(clientDebts)}', const Color(0xFF1D4ED8)),
          if (nurseOverpaid > 0) _kvRow('+ سلف زائدة عند التمريض:', '+ ${_fmtMoney(nurseOverpaid)}', const Color(0xFF0F766E)),
          _kvRow('= إجمالي الأصول قبل أي خصم:', _fmtMoney(grossBefore), AppTheme.primary, bold: true),
          const Divider(height: 14),
          _kvRow('− مستحقات التمريض المتبقية حتى اليوم:', '− ${_fmtMoney(unpaidCaregivers)}', const Color(0xFFC2410C)),
          _kvRow('− أجر التمريض عن الأيام المدفوعة مقدماً:', '− ${_fmtMoney(nurseEscrow)}', const Color(0xFFB45309)),
          _kvRow('− الاحتياطي النقدي المحجوز بالبنك:', '− ${_fmtMoney(cashReserve)}', Colors.red.shade700),
          const Divider(height: 16, thickness: 1.5),
          _kvRow('✨ الربح القابل للتوزيع (مطابق الإكسيل B49):', '${distributable >= 0 ? "+" : ""}${_fmtMoney(distributable)}', const Color(0xFF047857), bold: true),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF93C5FD)),
            ),
            child: Column(
              children: [
                _kvRow('⏳ يشمل هامش ربح مقدم عن أيام قادمة:', '+ ${_fmtMoney(deferred)}', const Color(0xFF1D4ED8)),
                _kvRow('🔒 المحقق عن الأيام المنقضية فقط (بدون المقدم):', _fmtMoney(conservative), const Color(0xFF0F766E), bold: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kvRow(String label, String val, Color color, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: bold ? 13 : 12,
                fontWeight: FontWeight.bold,
                color: bold ? AppTheme.primary : const Color(0xFF334155),
              ),
            ),
          ),
          Text(
            val,
            style: TextStyle(fontFamily: 'Cairo', fontSize: bold ? 14.5 : 13, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  Widget _summaryCol(String label, String val, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)), textAlign: TextAlign.center),
          const SizedBox(height: 2),
          Text(val, style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: color), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _pill(String text, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(text, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: color)),
    );
  }

  Widget _emptyBox(String msg) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
    );
  }
}
