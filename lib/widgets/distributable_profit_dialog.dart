import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../screens/partner_settlement_screen.dart';
import '../utils/arabic_date_format.dart';

/// شباك تفصيلي للربح القابل للتوزيع (قبل وبعد كل خصم — مطابق 100% لشيت الإكسيل B42:B49)
class DistributableProfitDialog extends StatelessWidget {
  const DistributableProfitDialog({super.key});

  String _fmt(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج.م';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final b = provider.distributableProfitBreakdown;
    final now = DateTime.now();
    final cycle = provider.calculateCycle23Settlement(
      settlementDate: DateTime(now.year, now.month, 23),
    );
    final isMobile = MediaQuery.of(context).size.width < 650;

    final treasury = b['treasury'] ?? 0.0;
    final partnerAdvances = b['partnerAdvances'] ?? 0.0;
    final clientDebts = b['clientDebts'] ?? 0.0;
    final nurseOverpaid = b['nurseOverpaid'] ?? 0.0;
    final grossBeforeDeductions = b['grossBeforeDeductions'] ?? 0.0;
    final unpaidCaregivers = b['unpaidCaregivers'] ?? 0.0;
    final nurseAdvanceEscrow = b['nurseAdvanceEscrow'] ?? 0.0;
    final totalNurseLiability = b['totalNurseLiability'] ?? 0.0;
    final clientAdvancesTotal = b['clientAdvancesTotal'] ?? 0.0;
    final companyAdvanceMargin = b['companyAdvanceMargin'] ?? 0.0;
    final netAvailableBeforeReserve = b['netAvailableBeforeReserve'] ?? 0.0;
    final cashReserve = b['cashReserve'] ?? 0.0;
    final distributableProfit = b['distributableProfit'] ?? 0.0;
    final conservativeEarnedOnly = b['conservativeEarnedOnly'] ?? 0.0;

    final wahdanBase = (cycle['wahdanBase'] as num?)?.toDouble() ?? 0.0;
    final wahdanAdj = -((cycle['wahdanAdminDeduction'] as num?)?.toDouble() ?? 0.0);
    final wahdanNet = (cycle['wahdanNet'] as num?)?.toDouble() ?? 0.0;

    final shimaaBase = (cycle['shimaaBase'] as num?)?.toDouble() ?? 0.0;
    final shimaaSub = (cycle['shimaaSubsidy'] as num?)?.toDouble() ?? 0.0;
    final shimaaLoan = (cycle['shimaaLoan'] as num?)?.toDouble() ?? 0.0;
    final shimaaNet = (cycle['shimaaNet'] as num?)?.toDouble() ?? 0.0;

    final zezoBase = (cycle['zezoBase'] as num?)?.toDouble() ?? 0.0;
    final zezoAdj = -((cycle['zezoAdminDeduction'] as num?)?.toDouble() ?? 0.0);
    final zezoNet = (cycle['zezoNet'] as num?)?.toDouble() ?? 0.0;

    final totalDisbursed = (cycle['totalDisbursed'] as num?)?.toDouble() ?? 0.0;
    final nextMonthReserve = (cycle['nextMonthCashReserve'] as num?)?.toDouble() ?? 30000.0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 740, maxHeight: MediaQuery.of(context).size.height * 0.90),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF047857)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.pie_chart_rounded, color: Colors.amberAccent, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'شباك الربح القابل للتوزيع (تفصيل قبل وبعد كل خصم)',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          Text(
                            'مطابق 100% لمعادلة شيت الإكسيل (توزيع الأرباح B42:B49) • حتى اليوم ${ArabicDateFmt.date.format(now)}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Section 1: Gross Assets BEFORE any deductions
                      _sectionHeader('1️⃣ إجمالي المتاح قبل خصم أي شيء (الأصول والحقوق)', const Color(0xFF0F766E)),
                      _lineItem('رصيد الفلوس الحالي (البنك + المحفظة + الكاش)', '+ ${_fmt(treasury)}', const Color(0xFF047857)),
                      _lineItem('+ سلف الشركاء من آخر توزيع (تُخصم من نصيبهم وقت التوزيع)', '+ ${_fmt(partnerAdvances)}', const Color(0xFF7C3AED)),
                      _lineItem('+ متأخرات على العملاء (أيام اتخدمت فعلاً ولم تُحصّل بعد)', '+ ${_fmt(clientDebts)}', const Color(0xFF1D4ED8)),
                      if (nurseOverpaid > 0.01)
                        _lineItem('+ سلف زائدة على التمريض (تُخصم من حسابهم لاحقاً)', '+ ${_fmt(nurseOverpaid)}', const Color(0xFFD97706)),
                      _subtotalRow('إجمالي الأصول قبل أي خصومات', _fmt(grossBeforeDeductions), const Color(0xFF0A2540), const Color(0xFFE0F2FE)),
                      const SizedBox(height: 12),

                      // Section 2: Obligations & Reserve Deductions
                      _sectionHeader('2️⃣ الالتزامات والاحتياطي المخصومة للوصول لصافي التوزيع', const Color(0xFFB45309)),
                      _lineItem('− مستحقات التمريض المتبقية حتى اليوم (بعد خصم سلفهم)', '− ${_fmt(unpaidCaregivers)}', const Color(0xFFDC2626)),
                      _lineItem(
                        '− أجر التمريض عن الأيام المدفوعة مقدماً من العملاء',
                        '− ${_fmt(nurseAdvanceEscrow)}',
                        const Color(0xFFC2410C),
                        subtitle: 'إجمالي أمانات العملاء المقدمة ${_fmt(clientAdvancesTotal)} (منها ${_fmt(nurseAdvanceEscrow)} أجر تمريض + ${_fmt(companyAdvanceMargin)} هامش ربح مقدم)',
                      ),
                      _subtotalRow(
                        'صافي الفلوس المتاحة (بعد إجمالي التزام التمريض ${_fmt(totalNurseLiability)})',
                        _fmt(netAvailableBeforeReserve),
                        const Color(0xFF0F172A),
                        const Color(0xFFF1F5F9),
                      ),
                      const SizedBox(height: 6),
                      _lineItem(
                        '− الاحتياطي النقدي المحجوز (أصل ${_fmt(provider.effectiveMandatoryReserve)} − قروض الشركاء المعلقة ${_fmt(provider.capitalLoanOutstanding)})',
                        '− ${_fmt(cashReserve)}',
                        const Color(0xFF7C3AED),
                      ),
                      const SizedBox(height: 10),

                      // Final Distributable Profit Highlight Box
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: distributableProfit >= 0
                                ? [const Color(0xFF047857), const Color(0xFF0F766E)]
                                : [const Color(0xFFB91C1C), const Color(0xFF991B1B)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  '✨ الربح القابل للتوزيع (مطابق شيت الإكسيل):',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                                Text(
                                  _fmt(distributableProfit),
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 21, fontWeight: FontWeight.w900, color: Colors.amberAccent),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'معلومة استرشادية: المحقق عن الأيام المنقضية فقط (بدون هامش الأيام القادمة):',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white70),
                                ),
                                Text(
                                  _fmt(conservativeEarnedOnly),
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section 3: Instant Partner Distribution Preview
                      _sectionHeader('3️⃣ معاينة توزيع الشركاء (40% / 40% / 20% + حد أدنى شيماء 6,000 بنسبة 80% / 20%)', const Color(0xFF1E3A8A)),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                          columnSpacing: 16,
                          dataRowMinHeight: 36,
                          dataRowMaxHeight: 42,
                          columns: const [
                            DataColumn(label: Text('الشريك', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900))),
                            DataColumn(label: Text('النصيب العادي', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900))),
                            DataColumn(label: Text('تعديل الحد الأدنى', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900))),
                            DataColumn(label: Text('خصم قرض/سلف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900))),
                            DataColumn(label: Text('الصافي للصرف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF047857)))),
                          ],
                          rows: [
                            _partnerRow('م. محمد وهدان (40%)', wahdanBase, wahdanAdj, (cycle['wahdanLoan'] as num?)?.toDouble() ?? 0.0, wahdanNet),
                            _partnerRow('أ/ شيماء (40% • حد أدنى 6,000)', shimaaBase, shimaaSub, shimaaLoan, shimaaNet),
                            _partnerRow('أ/ محمد عبدالعزيز (20%)', zezoBase, zezoAdj, (cycle['zezoLoan'] as num?)?.toDouble() ?? 0.0, zezoNet),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF6EE7B7)),
                        ),
                        child: Wrap(
                          spacing: 16,
                          runSpacing: 4,
                          children: [
                            Text('إجمالي المنصرف النقدي للشركاء: ${_fmt(totalDisbursed)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF047857))),
                            Text('الاحتياطي النقدي للشهر القادم: ${_fmt(nextMonthReserve)} ✅', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom Action Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0A2540),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.account_balance_wallet_rounded, size: 17),
                      label: const Text('فتح شاشة تصفية واعتماد دورة 23', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800)),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const PartnerSettlementScreen()));
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        title,
        style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: color),
      ),
    );
  }

  Widget _lineItem(String label, String value, Color valueColor, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                if (subtitle != null)
                  Text(subtitle, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: valueColor)),
        ],
      ),
    );
  }

  Widget _subtotalRow(String label, String value, Color fg, Color bg) {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: fg))),
          Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: fg)),
        ],
      ),
    );
  }

  DataRow _partnerRow(String name, double base, double adj, double loan, double net) {
    return DataRow(
      cells: [
        DataCell(Text(name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800))),
        DataCell(Text(_fmt(base), style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))),
        DataCell(Text(
          adj >= 0 ? '+ ${_fmt(adj)}' : '− ${_fmt(adj.abs())}',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: adj >= 0 ? const Color(0xFF047857) : const Color(0xFFB45309)),
        )),
        DataCell(Text(
          loan > 0 ? '− ${_fmt(loan)}' : '0 ج.م',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: loan > 0 ? const Color(0xFFDC2626) : const Color(0xFF64748B)),
        )),
        DataCell(Text(_fmt(net), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF047857)))),
      ],
    );
  }
}
