import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/nurse_transaction_model.dart';
import '../models/service_day_model.dart';
import '../providers/app_provider.dart';
import 'caregiver_status_dates_dialog.dart';
import 'manual_adjust_caregiver_balance_dialog.dart';
import 'quick_excel_transaction_dialog.dart';
import 'delete_service_day_dialog.dart';
import '../utils/arabic_date_format.dart';

/// جدول حسابات مقدم الخدمة التفاعلي:
/// - العمود الأول على اليمين: تاريخ الخدمة
/// - الصف الأول: أسماء العملاء + عمود السلف والمدفوعات في هذا التاريخ
/// - إمكانية إضافة سلفة في تاريخ محدد أو تعديلها/حذفها مباشرة من الجدول
/// - تقفيلة لحظية كاملة أسفل الجدول تتحدث فوراً مع أي إدخال أو تعديل
class CaregiverMatrixLedgerDialog extends StatelessWidget {
  final String nurseName;

  const CaregiverMatrixLedgerDialog({super.key, required this.nurseName});

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج';
  String _dateKey(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final mq = MediaQuery.of(context);
    final isMobile = mq.size.width < 650;
    final canEdit = provider.canEditAnyData || provider.isAccountant || provider.isManager;
    final dateFmt = DateFormat('yyyy/MM/dd');
    final dayNameFmt = DateFormat('E', 'ar');

    final canonicalName = provider.getCanonicalNurseName(nurseName);
    final cg = provider.findCaregiverByName(canonicalName);
    final shifts = provider.getNurseElapsedShifts(canonicalName);
    final transactions = provider.getNurseTransactions(canonicalName);

    final double openingBal = (cg != null && cg.openingBalance > 0) ? cg.openingBalance : 0.0;
    final double openingDebt = (cg != null && cg.openingBalance < 0) ? cg.openingBalance.abs() : 0.0;
    final double shiftsTotal = shifts.fold(0.0, (s, d) => s + d.nursePrice);
    final double totalEarned = shiftsTotal + openingBal;
    final double totalAdvances = provider.getNurseTotalAdvances(canonicalName);
    final double totalPayouts = provider.getNurseTotalPayouts(canonicalName);
    final double netRemaining = provider.getNurseElapsedRemainingBalance(canonicalName);

    // Build rows (unique dates from shifts & transactions) and columns (unique clients)
    final Map<String, DateTime> dateMap = {};
    final Map<String, Map<String, ServiceDayModel>> shiftGrid = {}; // dateKey -> clientName -> shift
    final Map<String, List<NurseTransactionModel>> txByDate = {};
    final Set<String> clientColsSet = {};

    for (final s in shifts) {
      final dk = _dateKey(s.date);
      final dl = s.date.toLocal();
      dateMap[dk] = DateTime(dl.year, dl.month, dl.day);
      final cName = s.clientName.trim().isNotEmpty ? s.clientName.trim() : 'عميل';
      clientColsSet.add(cName);
      shiftGrid.putIfAbsent(dk, () => {})[cName] = s;
    }
    for (final t in transactions) {
      final dk = _dateKey(t.date);
      final dl = t.date.toLocal();
      dateMap[dk] = DateTime(dl.year, dl.month, dl.day);
      txByDate.putIfAbsent(dk, () => []).add(t);
    }

    final sortedDates = dateMap.values.toList()..sort((a, b) => b.compareTo(a)); // newest at top
    final clientCols = clientColsSet.toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 6 : 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 940, maxHeight: mq.size.height * 0.92),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 11),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF0F766E)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.medical_services_rounded, color: Colors.amberAccent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'جدول حسابات وسلف مقدم الخدمة: $canonicalName',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${cg != null ? "${cg.code} • " : ""}العمود الأيمن: التاريخ • الصف العلوي: العملاء والسلف (اضغط على أي خلية للتعديل)',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white70),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (cg != null && canEdit)
                      IconButton(
                        tooltip: 'تعديل وضع العمل والتواريخ ⚙️',
                        onPressed: () => showDialog(context: context, builder: (_) => CaregiverStatusDatesDialog(caregiver: cg)),
                        icon: const Icon(Icons.tune_rounded, color: Colors.amberAccent, size: 20),
                      ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),

              // Quick Actions Toolbar
              if (canEdit)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  color: const Color(0xFFF8FAFC),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _showAddOrEditAdvanceDialog(context, provider, canonicalName, DateTime.now(), null),
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 15),
                        label: const Text('إضافة سلفة في تاريخ محدد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => QuickExcelTransactionDialog(
                            initialType: 'nurse_payout',
                            preSelectedNurseName: canonicalName,
                          ),
                        ),
                        icon: const Icon(Icons.payments_rounded, size: 15),
                        label: const Text('صرف حساب (مع خصم سلفة)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => ManualAdjustCaregiverBalanceDialog(
                            nurseName: canonicalName,
                            caregiver: cg,
                          ),
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 15),
                        label: const Text('ضبط / تصفير آخر حساب ⚖️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0A2540),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 1),

              // Matrix Table (Right Column = Date | Top Row = Client Names + Advances/Payouts)
              Expanded(
                child: sortedDates.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد أيام عمل أو سلف مسجلة لهذا الممرض بعد',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(const Color(0xFF0A2540)),
                            headingRowHeight: 50,
                            dataRowMinHeight: 50,
                            dataRowMaxHeight: 68,
                            columnSpacing: 16,
                            border: TableBorder.all(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(10)),
                            columns: [
                              const DataColumn(
                                label: Text(
                                  'تاريخ الخدمة',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.amberAccent),
                                ),
                              ),
                              ...clientCols.map((cName) => DataColumn(
                                    label: Text(
                                      cName,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                                    ),
                                  )),
                              const DataColumn(
                                label: Text(
                                  'السلف والمدفوعات\n(اضغط للإضافة/التعديل)',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFFCD34D)),
                                ),
                              ),
                            ],
                            rows: sortedDates.map((d) {
                              final dk = _dateKey(d);
                              final dayShifts = shiftGrid[dk] ?? const {};
                              final dayTxs = txByDate[dk] ?? const [];

                              return DataRow(
                                cells: [
                                  // First column on the right: Date
                                  DataCell(
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(dateFmt.format(d), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                                        Text(dayNameFmt.format(d), style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.8, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                      ],
                                    ),
                                  ),

                                  // Client columns
                                  ...clientCols.map((cName) {
                                    final s = dayShifts[cName];
                                    return DataCell(
                                      s == null
                                          ? const Center(child: Text('—', style: TextStyle(color: Color(0xFF94A3B8))))
                                          : InkWell(
                                              onTap: canEdit
                                                  ? () => _showEditShiftFromNurseTable(context, provider, s)
                                                  : null,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFECFDF5),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  _fmtMoney(s.nursePrice),
                                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                                ),
                                              ),
                                            ),
                                    );
                                  }),

                                  // Advances & Payouts cell on this exact date
                                  DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ...dayTxs.map((tx) {
                                          final isAdv = tx.type == 'advance';
                                          return Padding(
                                            padding: const EdgeInsets.only(left: 5),
                                            child: InkWell(
                                              onTap: canEdit
                                                  ? () => _showAddOrEditAdvanceDialog(context, provider, canonicalName, d, tx)
                                                  : null,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: isAdv ? const Color(0xFFFEF3C7) : const Color(0xFFDBEAFE),
                                                  borderRadius: BorderRadius.circular(7),
                                                  border: Border.all(color: isAdv ? const Color(0xFFF59E0B) : const Color(0xFF3B82F6)),
                                                ),
                                                child: Text(
                                                  '${isAdv ? "سلفة" : "صرف"}: ${_fmtMoney(tx.amount)} ✏️',
                                                  style: TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: isAdv ? const Color(0xFFB45309) : const Color(0xFF1D4ED8),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                        if (canEdit)
                                          InkWell(
                                            onTap: () => _showAddOrEditAdvanceDialog(context, provider, canonicalName, d, null),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(7),
                                              ),
                                              child: const Text(
                                                '+ سلفة',
                                                style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
              ),

              // Instant Live Closing Summary Footer (التقفيلة اللحظية أسفل جدول الممرض)
              Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF0A2540),
                  border: Border(top: BorderSide(color: Color(0xFF0F766E), width: 2)),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    _footerStat('أيام العمل', '${shifts.length} يوم', Colors.white),
                    if (openingBal > 0 || openingDebt > 0)
                      _footerStat(
                        openingBal > 0 ? 'رصيد سابق له طرفنا' : 'مديونية سابقة عليه',
                        _fmtMoney(openingBal > 0 ? openingBal : openingDebt),
                        openingBal > 0 ? const Color(0xFF5EEAD4) : const Color(0xFFFCA5A5),
                      ),
                    _footerStat('إجمالي أجر شغله', _fmtMoney(totalEarned), Colors.amberAccent),
                    _footerStat('إجمالي السلف عليه', _fmtMoney(totalAdvances), const Color(0xFFFBBF24)),
                    _footerStat('ما تم صرفه له', _fmtMoney(totalPayouts), const Color(0xFF93C5FD)),
                    _footerStat(
                      netRemaining > 0.01
                          ? 'له طرف الشركة الآن'
                          : (netRemaining < -0.01 ? 'عليه للشركة (سلف)' : 'حسابه خالص الآن'),
                      netRemaining.abs() < 0.01 ? '0 ج.م (خالص)' : _fmtMoney(netRemaining.abs()),
                      netRemaining > 0.01
                          ? const Color(0xFFFBBF24)
                          : (netRemaining < -0.01 ? const Color(0xFFF87171) : const Color(0xFF34D399)),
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

  Widget _footerStat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.8, fontWeight: FontWeight.bold, color: Colors.white70)),
        Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: color)),
      ],
    );
  }

  void _showEditShiftFromNurseTable(BuildContext context, AppProvider provider, ServiceDayModel shift) {
    final nursePriceCtrl = TextEditingController(text: shift.nursePrice.toStringAsFixed(0));
    final clientPriceCtrl = TextEditingController(text: shift.clientPrice.toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'تعديل وردية ${shift.clientName} (${ArabicDateFmt.date.format(shift.date)})',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nursePriceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                decoration: const InputDecoration(labelText: 'أجر مقدم الخدمة في هذا اليوم (ج.م)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: clientPriceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                decoration: const InputDecoration(labelText: 'سعر العميل في هذا اليوم (ج.م)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626), side: const BorderSide(color: Color(0xFFDC2626))),
                icon: const Icon(Icons.event_busy_rounded, size: 17),
                label: const Text('إلغاء هذا اليوم (يُلغى من العميل والممرض معاً)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                onPressed: () async {
                  final targetClientIdx = provider.clients.indexWhere((c) => c.id == shift.clientId);
                  if (targetClientIdx != -1) {
                    final targetClient = provider.clients[targetClientIdx];
                    final action = await showDeleteServiceDayDialog(
                      context: ctx,
                      provider: provider,
                      client: targetClient,
                      date: shift.date,
                      clientPrice: shift.clientPrice,
                      nursePrice: shift.nursePrice,
                      nurseName: shift.nurseName,
                      isExplicitManualRecord: !shift.id.startsWith('calc_'),
                    );
                    if (action == null || action == DeleteServiceDayAction.cancel) return;
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (action == DeleteServiceDayAction.markDayOffRefund) {
                      await provider.markClientDayOff(
                        clientId: shift.clientId,
                        date: shift.date,
                        notes: 'إلغاء اليوم من جدول مقدم الخدمة (رد ${shift.clientPrice.toStringAsFixed(0)} ج لرصيد العميل)',
                      );
                    } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
                      await provider.cancelServiceDayWithoutIncreasingClientBalance(
                        clientId: shift.clientId,
                        date: shift.date,
                        notes: 'حذف يوم خدمة بدون زيادة رصيد العميل (وهدان)',
                      );
                    } else if (action == DeleteServiceDayAction.removeManualOverrideOnly) {
                      await provider.revertShiftToContractDefault(clientId: shift.clientId, date: shift.date);
                    }
                  } else {
                    Navigator.pop(ctx);
                    await provider.markClientDayOff(clientId: shift.clientId, date: shift.date, notes: 'إلغاء اليوم من جدول مقدم الخدمة');
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
              onPressed: () async {
                final nP = double.tryParse(nursePriceCtrl.text.trim()) ?? shift.nursePrice;
                final cP = double.tryParse(clientPriceCtrl.text.trim()) ?? shift.clientPrice;
                Navigator.pop(ctx);
                await provider.assignDailyShift(
                  clientId: shift.clientId,
                  date: shift.date,
                  nurseName: shift.nurseName,
                  clientPrice: cP,
                  nursePrice: nP,
                  shiftType: shift.shiftType,
                  notes: shift.notes,
                );
              },
              child: const Text('حفظ التعديل ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddOrEditAdvanceDialog(
    BuildContext context,
    AppProvider provider,
    String canonicalName,
    DateTime initialDate,
    NurseTransactionModel? existingTx,
  ) {
    DateTime selectedDate = existingTx?.date ?? initialDate;
    String channel = existingTx?.paymentChannel ?? 'bank';
    final amountCtrl = TextEditingController(text: existingTx != null ? existingTx.amount.toStringAsFixed(0) : '');
    final notesCtrl = TextEditingController(text: existingTx?.notes ?? '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              existingTx == null
                  ? 'إضافة سلفة لـ $canonicalName'
                  : 'تعديل ${existingTx.typeArabic} لـ $canonicalName',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () async {
                      final p = await showDatePicker(context: ctx, initialDate: selectedDate, firstDate: DateTime(2024), lastDate: DateTime(2030));
                      if (p != null) setS(() => selectedDate = p);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'التاريخ', border: OutlineInputBorder(), prefixIcon: Icon(Icons.calendar_today_rounded, size: 17)),
                      child: Text(ArabicDateFmt.date.format(selectedDate), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                    decoration: const InputDecoration(labelText: 'المبلغ (ج.م) *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: channel,
                    decoration: const InputDecoration(labelText: 'قناة الصرف (الخزينة)', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 كاش الدرج', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setS(() => channel = v ?? 'bank'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(labelText: 'ملاحظات', border: OutlineInputBorder()),
                  ),
                  if (existingTx != null) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626), side: const BorderSide(color: Color(0xFFDC2626))),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: const Text('حذف هذه الحركة (تُرد للخزينة تلقائياً)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await provider.deleteNurseTransaction(existingTx.id);
                      },
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white),
                onPressed: () async {
                  final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                  if (amt <= 0) return;
                  Navigator.pop(ctx);
                  if (existingTx == null) {
                    await provider.recordNurseTransaction(
                      nurseName: canonicalName,
                      amount: amt,
                      date: selectedDate,
                      type: 'advance',
                      paymentChannel: channel,
                      notes: notesCtrl.text.trim(),
                    );
                  } else {
                    await provider.updateNurseTransaction(
                      transactionId: existingTx.id,
                      amount: amt,
                      date: selectedDate,
                      paymentChannel: channel,
                      notes: notesCtrl.text.trim(),
                    );
                  }
                },
                child: Text(existingTx == null ? 'حفظ السلفة ✓' : 'حفظ التعديل ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
