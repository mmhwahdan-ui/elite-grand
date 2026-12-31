import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../models/payment_model.dart';
import '../models/service_day_model.dart';
import '../providers/app_provider.dart';
import '../screens/client_detail_screen.dart';
import 'caregiver_matrix_ledger_dialog.dart';
import 'client_status_dates_dialog.dart';
import 'delete_service_day_dialog.dart';
import 'swap_caregiver_dialog.dart';
import '../utils/arabic_date_format.dart';

/// جدول حسابات الحالة النشطة التفاعلي:
/// - العمود الأول على اليمين: اسم مقدم الخدمة (مع إمكانية تعديله وتعديل حساباته)
/// - الصف الأول: تواريخ الخدمة النشطة فقط + زر إضافة تاريخ
/// - داخل كل عمود تاريخ: أجر/حالة الوردية + الدفعات المدفوعة من العميل في نفس التاريخ
/// - زر تقفيل مدة خدمة والبدء بجدول جديد مع حفظ المدد السابقة وترحيل الرصيد
/// - زر رد المبلغ المتبقي للعميل في حالة وجود رصيد دائن له
/// - تقفيلة لحظية كاملة أسفل الجدول تتحدث فوراً مع أي تعديل
class ClientMatrixLedgerDialog extends StatefulWidget {
  final String clientId;

  const ClientMatrixLedgerDialog({super.key, required this.clientId});

  @override
  State<ClientMatrixLedgerDialog> createState() => _ClientMatrixLedgerDialogState();
}

class _ClientMatrixLedgerDialogState extends State<ClientMatrixLedgerDialog> {
  /// null = المدة الحالية النشطة | non-null = عرض مدة سابقة مؤرشفة
  String? _selectedArchivedPeriodId;

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج';
  String _dateKey(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final client = provider.clients.where((c) => c.id == widget.clientId).firstOrNull;
    if (client == null) {
      return const Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(content: Text('الحالة غير موجودة', style: TextStyle(fontFamily: 'Cairo'))),
      );
    }

    final mq = MediaQuery.of(context);
    final isMobile = mq.size.width < 650;
    final canEdit = provider.canEditAnyData || provider.isAccountant || provider.isManager || provider.canDistributeShifts;
    final shortDateFmt = DateFormat('MM/dd');
    final dayNameFmt = DateFormat('E', 'ar');

    // Determine active window: current period OR selected archived period
    final ClientServicePeriod? viewingArchived = _selectedArchivedPeriodId != null
        ? client.archivedPeriods.where((p) => p.id == _selectedArchivedPeriodId).firstOrNull
        : null;

    final DateTime? periodStartNorm;
    final DateTime? periodEndNorm;
    if (viewingArchived != null) {
      final s = viewingArchived.startDate.toLocal();
      final e = viewingArchived.endDate.toLocal();
      periodStartNorm = DateTime(s.year, s.month, s.day);
      periodEndNorm = DateTime(e.year, e.month, e.day);
    } else if (client.currentPeriodStartDate != null) {
      final s = client.currentPeriodStartDate!.toLocal();
      periodStartNorm = DateTime(s.year, s.month, s.day);
      periodEndNorm = null;
    } else {
      periodStartNorm = null;
      periodEndNorm = null;
    }

    // All effective shifts & payments for this client
    final allEffectiveDays = provider.getEffectiveClientServiceDays(client);
    final allClientPayments = provider.payments.where((p) => p.clientId == client.id).toList();

    // Filter shifts & payments inside the viewed period + calculate carried-forward balance from prior periods!
    double priorCost = 0.0;
    double priorPaid = 0.0;
    final List<ServiceDayModel> periodShifts = [];
    for (final d in allEffectiveDays) {
      final dl = d.date.toLocal();
      final dn = DateTime(dl.year, dl.month, dl.day);
      if (periodStartNorm != null && dn.isBefore(periodStartNorm)) {
        priorCost += d.clientPrice;
        continue;
      }
      if (periodEndNorm != null && dn.isAfter(periodEndNorm)) continue;
      periodShifts.add(d);
    }

    final List<PaymentModel> periodPayments = [];
    for (final p in allClientPayments) {
      final dl = p.paymentDate.toLocal();
      final dn = DateTime(dl.year, dl.month, dl.day);
      if (periodStartNorm != null && dn.isBefore(periodStartNorm)) {
        priorPaid += p.amount;
        continue;
      }
      if (periodEndNorm != null && dn.isAfter(periodEndNorm)) continue;
      periodPayments.add(p);
    }

    final double carriedForwardBalance = client.openingBalance + priorPaid - priorCost;

    // Build sorted list of active dates (ascending left->right in RTL means right->left chronological!)
    final Map<String, DateTime> dateMap = {};
    final Map<String, ServiceDayModel> shiftByDate = {};
    final Map<String, List<PaymentModel>> paymentsByDate = {};
    final Set<String> nurseRowsSet = {};

    for (final s in periodShifts) {
      final k = _dateKey(s.date);
      final dl = s.date.toLocal();
      dateMap[k] = DateTime(dl.year, dl.month, dl.day);
      shiftByDate[k] = s;
      final n = s.nurseName.trim().isNotEmpty ? s.nurseName.trim() : 'غير محدد';
      nurseRowsSet.add(n);
    }
    for (final p in periodPayments) {
      final k = _dateKey(p.paymentDate);
      final dl = p.paymentDate.toLocal();
      dateMap[k] = DateTime(dl.year, dl.month, dl.day);
      paymentsByDate.putIfAbsent(k, () => []).add(p);
    }

    // Ensure assigned nurse appears even if period has 0 shifts yet
    if (nurseRowsSet.isEmpty) {
      final defNurse = (client.nurseAssigned?.trim().isNotEmpty == true)
          ? client.nurseAssigned!.trim()
          : 'غير محدد';
      nurseRowsSet.add(defNurse);
    }

    final sortedDates = dateMap.values.toList()..sort((a, b) => a.compareTo(b));
    final nurseRows = nurseRowsSet.toList();

    // Instant live period totals
    final double periodClientCost = periodShifts.fold(0.0, (s, d) => s + d.clientPrice);
    final double periodNurseCost = periodShifts.fold(0.0, (s, d) => s + d.nursePrice);
    final double periodPaidTotal = periodPayments.fold(0.0, (s, p) => s + p.amount);
    final double periodProfit = periodClientCost - periodNurseCost;
    final double liveNetBalance = carriedForwardBalance + periodPaidTotal - periodClientCost;
    final double overallClientBalance = provider.getClientBalance(client);

    // Real current unpaid balance of the caregiver(s) shown in this table (after advances & payouts!)
    final namedNurses = nurseRows.where((n) => n.trim().isNotEmpty && n.trim() != 'غير محدد').toList();
    final double primaryNurseActualRem = namedNurses.length == 1
        ? provider.getNurseElapsedRemainingBalance(namedNurses.first)
        : namedNurses.fold(0.0, (s, n) => s + provider.getNurseElapsedRemainingBalance(n));

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 6 : 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 960, maxHeight: mq.size.height * 0.92),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Header Bar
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
                    const Icon(Icons.grid_on_rounded, color: Colors.amberAccent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'جدول حسابات الحالة: ${client.name}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${client.statusArabic} • سعر العميل ${client.dailyPrice.toStringAsFixed(0)} ج • أجر التمريض ${client.nurseDailyPrice.toStringAsFixed(0)} ج • اضغط على أي خلية للتعديل أو الإلغاء',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white70),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'تعديل وضع الحالة والتواريخ ⚙️',
                      onPressed: () => showDialog(context: context, builder: (_) => ClientStatusDatesDialog(client: client)),
                      icon: const Icon(Icons.tune_rounded, color: Colors.amberAccent, size: 20),
                    ),
                    IconButton(
                      tooltip: 'فتح ملف الحالة التفصيلي 📄',
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (_) => ClientDetailScreen(clientId: client.id)));
                      },
                      icon: const Icon(Icons.open_in_new_rounded, color: Colors.white, size: 20),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),

              // 2. Period Selector & Action Toolbar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                color: const Color(0xFFF8FAFC),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Period Switcher Chips
                    ChoiceChip(
                      label: Text(
                        periodStartNorm != null && viewingArchived == null
                            ? 'المدة الحالية (من ${shortDateFmt.format(periodStartNorm)})'
                            : 'المدة الحالية',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      selected: _selectedArchivedPeriodId == null,
                      selectedColor: const Color(0xFF0A2540),
                      labelStyle: TextStyle(color: _selectedArchivedPeriodId == null ? Colors.white : const Color(0xFF0F172A)),
                      onSelected: (_) => setState(() => _selectedArchivedPeriodId = null),
                    ),
                    ...client.archivedPeriods.map((per) => ChoiceChip(
                          label: Text(
                            '📁 ${per.label}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold),
                          ),
                          selected: _selectedArchivedPeriodId == per.id,
                          selectedColor: const Color(0xFF475569),
                          labelStyle: TextStyle(color: _selectedArchivedPeriodId == per.id ? Colors.white : const Color(0xFF334155)),
                          onSelected: (_) => setState(() => _selectedArchivedPeriodId = per.id),
                        )),

                    const SizedBox(width: 6),
                    if (canEdit && viewingArchived == null) ...[
                      ElevatedButton.icon(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => SwapCaregiverDialog(client: client),
                        ),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                        label: const Text('تبديل التمريض', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showAddOrEditDateDialog(context, provider, client, DateTime.now(), null),
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 15),
                        label: const Text('إضافة تاريخ / وردية', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showClosePeriodDialog(context, provider, client, liveNetBalance),
                        icon: const Icon(Icons.lock_outline_rounded, size: 15),
                        label: const Text('تقفيل مدة وبدء جدول جديد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E3A8A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                    ],
                    if (canEdit && overallClientBalance > 0)
                      ElevatedButton.icon(
                        onPressed: () => _showRefundClientDialog(context, provider, client, overallClientBalance),
                        icon: const Icon(Icons.currency_exchange_rounded, size: 15),
                        label: Text('رد المتبقي للعميل (${_fmtMoney(overallClientBalance)})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // 3. Matrix Table Area (Right Column = Caregiver Name | Top Row = Active Service Dates + Client Payments in same date column)
              Expanded(
                child: sortedDates.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.event_note_rounded, size: 42, color: Color(0xFF94A3B8)),
                              const SizedBox(height: 8),
                              const Text(
                                'لا توجد أيام خدمة نشطة في هذه المدة بعد',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                              ),
                              const SizedBox(height: 8),
                              if (canEdit && viewingArchived == null)
                                ElevatedButton.icon(
                                  onPressed: () => _showAddOrEditDateDialog(context, provider, client, DateTime.now(), null),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('إضافة أول تاريخ للجدول', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                ),
                            ],
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(const Color(0xFF0A2540)),
                            headingRowHeight: 54,
                            dataRowMinHeight: 58,
                            dataRowMaxHeight: 72,
                            columnSpacing: 14,
                            border: TableBorder.all(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(10)),
                            columns: [
                              // Right-most column: Caregiver Name
                              const DataColumn(
                                label: Text(
                                  'مقدم الخدمة\n(اضغط للتعديل/حساباته)',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ),
                              // Active Service Date columns
                              ...sortedDates.map((d) => DataColumn(
                                    label: InkWell(
                                      onTap: canEdit
                                          ? () => _showAddOrEditDateDialog(context, provider, client, d, shiftByDate[_dateKey(d)])
                                          : null,
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            shortDateFmt.format(d),
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Colors.amberAccent),
                                          ),
                                          Text(
                                            dayNameFmt.format(d),
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white70),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )),
                              // Totals column at the end of each row
                              const DataColumn(
                                label: Text(
                                  'إجمالي الصف',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF5EEAD4)),
                                ),
                              ),
                            ],
                            rows: [
                              // One row per Caregiver working on this client
                              ...nurseRows.map((nurseName) {
                                int nurseDays = 0;
                                double nurseEarned = 0.0;
                                double clientBilled = 0.0;

                                final cells = <DataCell>[
                                  // First cell on the right: Caregiver Name (clickable -> Edit or open Caregiver Matrix!)
                                  DataCell(
                                    InkWell(
                                      onTap: () => _showCaregiverRowOptions(context, provider, client, nurseName),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.medical_services_rounded, size: 15, color: Color(0xFF0F766E)),
                                          const SizedBox(width: 6),
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(maxWidth: 165),
                                            child: Text(
                                              nurseName,
                                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0A2540), decoration: TextDecoration.underline),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ];

                                for (final d in sortedDates) {
                                  final k = _dateKey(d);
                                  final s = shiftByDate[k];
                                  final belongsToNurse = s != null &&
                                      (s.nurseName.trim().isNotEmpty ? s.nurseName.trim() : 'غير محدد') == nurseName;
                                  final datePayments = paymentsByDate[k] ?? const [];

                                  if (belongsToNurse) {
                                    nurseDays++;
                                    nurseEarned += s.nursePrice;
                                    clientBilled += s.clientPrice;
                                  }

                                  cells.add(DataCell(
                                    InkWell(
                                      onTap: canEdit
                                          ? () => _showAddOrEditDateDialog(context, provider, client, d, s)
                                          : null,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: belongsToNurse ? const Color(0xFFECFDF5) : Colors.transparent,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            if (belongsToNurse) ...[
                                              Text(
                                                '${s.clientPrice.toStringAsFixed(0)} ج',
                                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                                              ),
                                              Text(
                                                'تمريض: ${s.nursePrice.toStringAsFixed(0)}',
                                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                                              ),
                                            ] else
                                              const Text('—', style: TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.bold)),
                                            if (belongsToNurse && datePayments.isNotEmpty)
                                              Container(
                                                margin: const EdgeInsets.only(top: 2),
                                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFDBEAFE),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  'دفع: ${_fmtMoney(datePayments.fold(0.0, (sum, p) => sum + p.amount))}',
                                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 8.8, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8)),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ));
                                }

                                final nurseActualRem = (nurseName.trim().isNotEmpty && nurseName.trim() != 'غير محدد')
                                    ? provider.getNurseElapsedRemainingBalance(nurseName)
                                    : null;
                                cells.add(DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('$nurseDays يوم • ${_fmtMoney(clientBilled)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.8, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                                      Text('أجر المدة: ${_fmtMoney(nurseEarned)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.8, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                                      if (nurseActualRem != null)
                                        Text(
                                          nurseActualRem > 0.01
                                              ? 'باقي له: ${_fmtMoney(nurseActualRem)}'
                                              : (nurseActualRem < -0.01 ? 'عليه سلف: ${_fmtMoney(nurseActualRem.abs())}' : 'حسابه خالص (0 ج)'),
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 9.2,
                                            fontWeight: FontWeight.w800,
                                            color: nurseActualRem > 0.01
                                                ? const Color(0xFFB45309)
                                                : (nurseActualRem < -0.01 ? const Color(0xFFDC2626) : const Color(0xFF15803D)),
                                          ),
                                        ),
                                    ],
                                  ),
                                ));

                                return DataRow(cells: cells);
                              }),

                              // Dedicated Client Payments Row inside the Matrix (same date columns!)
                              DataRow(
                                color: WidgetStateProperty.all(const Color(0xFFEFF6FF)),
                                cells: [
                                  const DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.payments_rounded, size: 16, color: Color(0xFF1D4ED8)),
                                        SizedBox(width: 6),
                                        Text(
                                          'دفعات العميل\n(اضغط للإضافة/التعديل)',
                                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  ...sortedDates.map((d) {
                                    final k = _dateKey(d);
                                    final datePayments = paymentsByDate[k] ?? const [];
                                    final sumDay = datePayments.fold(0.0, (s, p) => s + p.amount);
                                    return DataCell(
                                      InkWell(
                                        onTap: canEdit
                                            ? () => _showDatePaymentsDialog(context, provider, client, d, datePayments)
                                            : null,
                                        child: Center(
                                          child: datePayments.isEmpty
                                              ? const Text(
                                                  '+ دفعة',
                                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF3B82F6)),
                                                )
                                              : Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: sumDay >= 0 ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    '${sumDay >= 0 ? "+" : ""}${_fmtMoney(sumDay)}',
                                                    style: TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w900,
                                                      color: sumDay >= 0 ? const Color(0xFF047857) : const Color(0xFFDC2626),
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                    );
                                  }),
                                  DataCell(
                                    Text(
                                      _fmtMoney(periodPaidTotal),
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
              ),

              // 4. Instant Live Closing Summary Footer (التقفيلة اللحظية أسفل الجدول)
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
                    _footerStat(
                      carriedForwardBalance < -0.01
                          ? 'متأخر سابق على العميل'
                          : (carriedForwardBalance > 0.01 ? 'رصيد مقدم مرحّل للعميل' : 'رصيد مرحّل سابق'),
                      _fmtMoney(carriedForwardBalance.abs()),
                      carriedForwardBalance >= 0 ? const Color(0xFF5EEAD4) : const Color(0xFFFCA5A5),
                    ),
                    _footerStat('أيام المدة', '${periodShifts.length} يوم', Colors.white),
                    _footerStat('إجمالي خدمة العميل', _fmtMoney(periodClientCost), Colors.amberAccent),
                    _footerStat('المدفوع من العميل', _fmtMoney(periodPaidTotal), const Color(0xFF6EE7B7)),
                    _footerStat(
                      liveNetBalance < -0.01
                          ? 'عليه للشركة (متأخر)'
                          : (liveNetBalance > 0.01 ? 'له رصيد مقدم' : 'حساب العميل خالص'),
                      liveNetBalance.abs() < 0.01 ? '0 ج.م' : _fmtMoney(liveNetBalance.abs()),
                      liveNetBalance < -0.01 ? const Color(0xFFF87171) : const Color(0xFF34D399),
                    ),
                    _footerStat('أجر التمريض (عن المدة)', _fmtMoney(periodNurseCost), const Color(0xFFFCD34D)),
                    if (namedNurses.isNotEmpty)
                      _footerStat(
                        primaryNurseActualRem > 0.01
                            ? 'باقي للممرض الآن (له)'
                            : (primaryNurseActualRem < -0.01 ? 'على الممرض الآن (سلف)' : 'حساب الممرض الآن'),
                        primaryNurseActualRem.abs() < 0.01 ? 'خالص (0 ج.م)' : _fmtMoney(primaryNurseActualRem.abs()),
                        primaryNurseActualRem > 0.01
                            ? const Color(0xFFFBBF24)
                            : (primaryNurseActualRem < -0.01 ? const Color(0xFFF87171) : const Color(0xFF34D399)),
                      ),
                    _footerStat('صافي ربح المدة', _fmtMoney(periodProfit), const Color(0xFF00D09C)),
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

  // Click Caregiver Name on right column -> Open Caregiver Matrix OR Edit Default Caregiver/Price
  void _showCaregiverRowOptions(BuildContext context, AppProvider provider, ClientModel client, String nurseName) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('مقدم الخدمة: $nurseName', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                icon: const Icon(Icons.table_chart_rounded, size: 17),
                label: const Text('فتح جدول حسابات وسلف مقدم الخدمة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                onPressed: () {
                  Navigator.pop(ctx);
                  showDialog(
                    context: context,
                    builder: (_) => CaregiverMatrixLedgerDialog(nurseName: nurseName),
                  );
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                label: const Text('تبديل الممرض / تعديل يوميته على هذه الحالة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                onPressed: () {
                  Navigator.pop(ctx);
                  _showSwapNurseInlineDialog(context, provider, client, nurseName);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSwapNurseInlineDialog(BuildContext context, AppProvider provider, ClientModel client, String currentNurse) {
    final allNurses = provider.allNurseNames;
    String selectedNurse = allNurses.contains(currentNurse) ? currentNurse : (allNurses.isNotEmpty ? allNurses.first : currentNurse);
    final priceCtrl = TextEditingController(text: client.nurseDailyPrice.toStringAsFixed(0));
    DateTime effDate = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('تعديل مقدم الخدمة / الأجر اليومي', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: allNurses.contains(selectedNurse) ? selectedNurse : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'مقدم الخدمة', border: OutlineInputBorder()),
                    items: allNurses.map((n) => DropdownMenuItem(value: n, child: Text(n, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)))).toList(),
                    onChanged: (v) {
                      if (v != null) setS(() => selectedNurse = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(labelText: 'يومية مقدم الخدمة (ج.م)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () async {
                      final p = await showDatePicker(context: ctx, initialDate: effDate, firstDate: DateTime(2024), lastDate: DateTime(2030));
                      if (p != null) setS(() => effDate = p);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'ساري اعتباراً من تاريخ', border: OutlineInputBorder()),
                      child: Text(ArabicDateFmt.date.format(effDate), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                onPressed: () async {
                  final p = double.tryParse(priceCtrl.text.trim()) ?? client.nurseDailyPrice;
                  Navigator.pop(ctx);
                  await provider.swapClientCaregiver(
                    clientId: client.id,
                    newNurseName: selectedNurse,
                    newNurseDailyPrice: p,
                    effectiveDate: effDate,
                  );
                },
                child: const Text('اعتماد التعديل ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Click any Date Cell or '+ إضافة تاريخ' -> Edit Nurse / Prices / Cancel Day (auto-cancels caregiver too!)
  void _showAddOrEditDateDialog(
    BuildContext context,
    AppProvider provider,
    ClientModel client,
    DateTime initialDate,
    ServiceDayModel? existingShift,
  ) {
    DateTime selectedDate = DateTime(initialDate.year, initialDate.month, initialDate.day);
    final allNurses = provider.allNurseNames;
    String selectedNurse = existingShift?.nurseName ?? client.nurseAssigned ?? (allNurses.isNotEmpty ? allNurses.first : 'ممرض غير محدد');
    if (!allNurses.contains(selectedNurse) && allNurses.isNotEmpty) {
      allNurses.insert(0, selectedNurse);
    }
    final clientPriceCtrl = TextEditingController(text: (existingShift?.clientPrice ?? client.dailyPrice).toStringAsFixed(0));
    final nursePriceCtrl = TextEditingController(text: (existingShift?.nursePrice ?? client.nurseDailyPrice).toStringAsFixed(0));
    final notesCtrl = TextEditingController(text: existingShift?.notes ?? '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              existingShift == null ? 'إضافة تاريخ / وردية للجدول' : 'تعديل أو إلغاء يوم (${ArabicDateFmt.date.format(selectedDate)})',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () async {
                      final p = await showDatePicker(context: ctx, initialDate: selectedDate, firstDate: DateTime(2024), lastDate: DateTime(2030));
                      if (p != null) setS(() => selectedDate = DateTime(p.year, p.month, p.day));
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'التاريخ', border: OutlineInputBorder(), prefixIcon: Icon(Icons.calendar_today_rounded, size: 17)),
                      child: Text(ArabicDateFmt.date.format(selectedDate), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: allNurses.contains(selectedNurse) ? selectedNurse : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'مقدم الخدمة في هذا اليوم', border: OutlineInputBorder()),
                    items: allNurses.map((n) => DropdownMenuItem(value: n, child: Text(n, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)))).toList(),
                    onChanged: (v) {
                      if (v != null) setS(() => selectedNurse = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: clientPriceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(labelText: 'سعر العميل (ج)', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: nursePriceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(labelText: 'أجر التمريض (ج)', border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(labelText: 'ملاحظات', border: OutlineInputBorder()),
                  ),
                  if (existingShift != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(color: Color(0xFFDC2626)),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                      icon: const Icon(Icons.event_busy_rounded, size: 17),
                      label: const Text('إلغاء هذا اليوم (يُلغى من العميل ومن مقدم الخدمة تلقائياً)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800)),
                      onPressed: () async {
                        final action = await showDeleteServiceDayDialog(
                          context: ctx,
                          provider: provider,
                          client: client,
                          date: selectedDate,
                          clientPrice: existingShift.clientPrice,
                          nursePrice: existingShift.nursePrice,
                          nurseName: existingShift.nurseName,
                          isExplicitManualRecord: !existingShift.id.startsWith('calc_'),
                        );
                        if (action == null || action == DeleteServiceDayAction.cancel) return;
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (action == DeleteServiceDayAction.markDayOffRefund) {
                          await provider.markClientDayOff(
                            clientId: client.id,
                            date: selectedDate,
                            notes: 'تم إلغاء اليوم من جدول الحالة (رد ${existingShift.clientPrice.toStringAsFixed(0)} ج لرصيد العميل وأُلغي من الممرض)',
                          );
                        } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
                          await provider.cancelServiceDayWithoutIncreasingClientBalance(
                            clientId: client.id,
                            date: selectedDate,
                            notes: 'حذف يوم خدمة بدون زيادة رصيد العميل (وهدان)',
                          );
                        } else if (action == DeleteServiceDayAction.removeManualOverrideOnly) {
                          await provider.revertShiftToContractDefault(clientId: client.id, date: selectedDate);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                onPressed: () async {
                  final cPrice = double.tryParse(clientPriceCtrl.text.trim()) ?? client.dailyPrice;
                  final nPrice = double.tryParse(nursePriceCtrl.text.trim()) ?? client.nurseDailyPrice;
                  Navigator.pop(ctx);
                  await provider.assignDailyShift(
                    clientId: client.id,
                    date: selectedDate,
                    nurseName: selectedNurse,
                    clientPrice: cPrice,
                    nursePrice: nPrice,
                    shiftType: client.serviceType,
                    notes: notesCtrl.text.trim(),
                  );
                },
                child: const Text('حفظ اليوم ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Add/Edit Client Payments on a specific date directly inside the Matrix
  void _showDatePaymentsDialog(
    BuildContext context,
    AppProvider provider,
    ClientModel client,
    DateTime date,
    List<PaymentModel> existingPayments,
  ) {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String channel = 'bank';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              'دفعات العميل يوم ${ArabicDateFmt.date.format(date)}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (existingPayments.isNotEmpty) ...[
                    const Text('الدفعات المسجلة في هذا اليوم:', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    ...existingPayments.map((p) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${_fmtMoney(p.amount)} (${p.channelShortArabic})${p.notes.isNotEmpty ? " • ${p.notes}" : ""}',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 18),
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await provider.deletePayment(p.id);
                                },
                              ),
                            ],
                          ),
                        )),
                    const Divider(),
                  ],
                  const Text('إضافة دفعة جديدة في هذا التاريخ:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
                    decoration: const InputDecoration(labelText: 'المبلغ المدفوع (ج.م)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: channel,
                    decoration: const InputDecoration(labelText: 'قناة الاستلام', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 بنك / إنستاباي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 كاش الدرج', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setS(() => channel = v ?? 'bank'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(labelText: 'ملاحظات', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                onPressed: () async {
                  final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                  if (amt <= 0) return;
                  Navigator.pop(ctx);
                  await provider.recordPayment(
                    clientId: client.id,
                    amount: amt,
                    paymentDate: date,
                    paymentChannel: channel,
                    notes: notesCtrl.text.trim(),
                  );
                },
                child: const Text('حفظ الدفعة ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Close Service Period & Start Fresh Table (archiving old data + rolling over balance)
  void _showClosePeriodDialog(BuildContext context, AppProvider provider, ClientModel client, double currentBalance) {
    DateTime endDate = DateTime.now();
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('تقفيل مدة الخدمة والبدء بجدول جديد 🔒', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'سيتم حفظ وأرشفة المدة الحالية بكل أيامها ومدفوعاتها، وفتح جدول جديد نظيف بدءاً من اليوم التالي مع ترحيل الرصيد المتبقي (${_fmtMoney(currentBalance)}) تلقائياً.',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final p = await showDatePicker(context: ctx, initialDate: endDate, firstDate: DateTime(2024), lastDate: DateTime(2030));
                      if (p != null) setS(() => endDate = p);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'تاريخ نهاية المدة المراد تقفيلها', border: OutlineInputBorder()),
                      child: Text(ArabicDateFmt.date.format(endDate), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(labelText: 'ملاحظات التقفيل (اختياري)', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E3A8A), foregroundColor: Colors.white),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await provider.closeClientServicePeriod(
                    clientId: client.id,
                    periodEndDate: endDate,
                    notes: notesCtrl.text.trim(),
                  );
                },
                child: const Text('تأكيد التقفيل وفتح جدول جديد ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Refund Remaining Positive Credit Balance to Client
  void _showRefundClientDialog(BuildContext context, AppProvider provider, ClientModel client, double creditBalance) {
    final amountCtrl = TextEditingController(text: creditBalance.toStringAsFixed(0));
    final notesCtrl = TextEditingController();
    String channel = 'bank';
    DateTime refundDate = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text('رد الرصيد المتبقي للعميل (${client.name}) 💸', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'للعميل رصيد دائن (مقدم) متبقي قدره ${_fmtMoney(creditBalance)}. سيتم رد المبلغ من الخزينة وتصفية رصيد العميل بدون التأثير على أرباح الشركة.',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                    decoration: const InputDecoration(labelText: 'المبلغ المردود للعميل (ج.م)', border: OutlineInputBorder()),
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
                  InkWell(
                    onTap: () async {
                      final p = await showDatePicker(context: ctx, initialDate: refundDate, firstDate: DateTime(2024), lastDate: DateTime(2030));
                      if (p != null) setS(() => refundDate = p);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'تاريخ رد المبلغ', border: OutlineInputBorder()),
                      child: Text(ArabicDateFmt.date.format(refundDate), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(labelText: 'ملاحظات (مثلاً: رد باقي مقدم عند وقف الخدمة)', border: OutlineInputBorder()),
                  ),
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
                  await provider.refundClientRemainingBalance(
                    clientId: client.id,
                    amount: amt,
                    date: refundDate,
                    paymentChannel: channel,
                    notes: notesCtrl.text.trim(),
                  );
                },
                child: const Text('تأكيد رد المبلغ ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
