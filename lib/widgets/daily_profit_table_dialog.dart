import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import 'client_matrix_ledger_dialog.dart';
import '../utils/arabic_date_format.dart';

/// جدول تفصيل الربح اليومي:
/// يعرض جميع الورديات الفعلية في اليوم المحدد على شكل جدول منظم
/// مع صف الإجماليات والمصروفات وصافي الربح اليومي في الأسفل
class DailyProfitTableDialog extends StatefulWidget {
  final DateTime? initialDate;

  const DailyProfitTableDialog({super.key, this.initialDate});

  @override
  State<DailyProfitTableDialog> createState() => _DailyProfitTableDialogState();
}

class _DailyProfitTableDialogState extends State<DailyProfitTableDialog> {
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final base = widget.initialDate ?? DateTime.now();
    _selectedDate = DateTime(base.year, base.month, base.day);
  }

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final mq = MediaQuery.of(context);
    final isMobile = mq.size.width < 650;
    final dateFmt = DateFormat('EEEE yyyy/MM/dd', 'ar');

    final dayShifts = provider.allEffectiveServiceDays.where((d) {
      final dl = d.date.toLocal();
      return dl.year == _selectedDate.year &&
          dl.month == _selectedDate.month &&
          dl.day == _selectedDate.day;
    }).toList();

    final dayOpExpenses = provider.expenses.where((e) {
      if (AppProvider.isNonOperatingExpenseCategory(e.category)) return false;
      final dl = e.expenseDate.toLocal();
      return dl.year == _selectedDate.year &&
          dl.month == _selectedDate.month &&
          dl.day == _selectedDate.day;
    }).toList();

    final double totalClientRevenue = dayShifts.fold(0.0, (s, d) => s + d.clientPrice);
    final double totalNurseWages = dayShifts.fold(0.0, (s, d) => s + d.nursePrice);
    final double totalGrossProfit = dayShifts.fold(0.0, (s, d) => s + d.companyDayProfit);
    final double totalDayExpenses = dayOpExpenses.fold(0.0, (s, e) => s + e.amount);
    final double netDayProfit = totalGrossProfit - totalDayExpenses;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 820, maxHeight: mq.size.height * 0.90),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF059669)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.trending_up_rounded, color: Colors.amberAccent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'جدول تفصيل الربح اليومي 📈',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          Text(
                            dateFmt.format(_selectedDate),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white70),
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

              // Date Switcher Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                color: const Color(0xFFF8FAFC),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'اليوم السابق',
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() => _selectedDate = _selectedDate.subtract(const Duration(days: 1))),
                    ),
                    Expanded(
                      child: Center(
                        child: InkWell(
                          onTap: () async {
                            final p = await showDatePicker(
                              context: context,
                              initialDate: _selectedDate,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (p != null) setState(() => _selectedDate = DateTime(p.year, p.month, p.day));
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.calendar_today_rounded, size: 15, color: Color(0xFF0A2540)),
                                const SizedBox(width: 6),
                                Text(
                                  ArabicDateFmt.date.format(_selectedDate),
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'اليوم التالي',
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() => _selectedDate = _selectedDate.add(const Duration(days: 1))),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Table Body
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (dayShifts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'لا توجد ورديات نشطة مسجلة في هذا التاريخ',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                          ),
                        ),
                      )
                    else
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowColor: WidgetStateProperty.all(const Color(0xFF0A2540)),
                          columnSpacing: 20,
                          dataRowMinHeight: 40,
                          dataRowMaxHeight: 48,
                          border: TableBorder.all(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(10)),
                          columns: const [
                            DataColumn(label: Text('العميل (اضغط لجدوله)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white))),
                            DataColumn(label: Text('مقدم الخدمة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white))),
                            DataColumn(label: Text('سعر العميل', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.amberAccent))),
                            DataColumn(label: Text('أجر التمريض', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFFCA5A5)))),
                            DataColumn(label: Text('ربح الشركة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF6EE7B7)))),
                          ],
                          rows: [
                            ...dayShifts.map((s) => DataRow(
                                  cells: [
                                    DataCell(
                                      InkWell(
                                        onTap: () => showDialog(
                                          context: context,
                                          builder: (_) => ClientMatrixLedgerDialog(clientId: s.clientId),
                                        ),
                                        child: Text(
                                          s.clientName,
                                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0A2540), decoration: TextDecoration.underline),
                                        ),
                                      ),
                                    ),
                                    DataCell(Text(s.nurseName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                                    DataCell(Text(_fmtMoney(s.clientPrice), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800))),
                                    DataCell(Text(_fmtMoney(s.nursePrice), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFB45309)))),
                                    DataCell(Text(
                                      '+${_fmtMoney(s.companyDayProfit)}',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF059669)),
                                    )),
                                  ],
                                )),

                            // Totals Row inside Table (صف الإجماليات في الأسفل)
                            DataRow(
                              color: WidgetStateProperty.all(const Color(0xFFECFDF5)),
                              cells: [
                                DataCell(Text('الإجمالي (${dayShifts.length} وردية)', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0A2540)))),
                                const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold))),
                                DataCell(Text(_fmtMoney(totalClientRevenue), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF0A2540)))),
                                DataCell(Text(_fmtMoney(totalNurseWages), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFFB45309)))),
                                DataCell(Text('+${_fmtMoney(totalGrossProfit)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF047857)))),
                              ],
                            ),
                          ],
                        ),
                      ),

                    if (dayOpExpenses.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('مصروفات تشغيلية في هذا اليوم:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFDC2626))),
                      const SizedBox(height: 6),
                      ...dayOpExpenses.map((e) => Container(
                            margin: const EdgeInsets.only(bottom: 5),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFFECACA)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: Text('${e.title} (${e.categoryArabic})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                                Text('-${_fmtMoney(e.amount)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFFDC2626))),
                              ],
                            ),
                          )),
                    ],
                  ],
                ),
              ),

              // Bottom Summary Totals Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF0A2540),
                  border: Border(top: BorderSide(color: Color(0xFF059669), width: 2)),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    _sumBox('إيراد العملاء', _fmtMoney(totalClientRevenue), Colors.white),
                    _sumBox('أجور التمريض', _fmtMoney(totalNurseWages), const Color(0xFFFCD34D)),
                    _sumBox('إجمالي فرق السعر', _fmtMoney(totalGrossProfit), const Color(0xFF6EE7B7)),
                    _sumBox('مصروفات اليوم', _fmtMoney(totalDayExpenses), const Color(0xFFFCA5A5)),
                    _sumBox(
                      'صافي الربح اليومي',
                      _fmtMoney(netDayProfit),
                      netDayProfit >= 0 ? const Color(0xFF00D09C) : const Color(0xFFF87171),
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

  Widget _sumBox(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.8, fontWeight: FontWeight.bold, color: Colors.white70)),
        Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: color)),
      ],
    );
  }
}
