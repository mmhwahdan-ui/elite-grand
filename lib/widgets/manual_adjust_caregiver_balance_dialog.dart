import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../models/nurse_transaction_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

class ManualAdjustCaregiverBalanceDialog extends StatefulWidget {
  final String nurseName;
  final CaregiverModel? caregiver;

  const ManualAdjustCaregiverBalanceDialog({
    super.key,
    required this.nurseName,
    this.caregiver,
  });

  @override
  State<ManualAdjustCaregiverBalanceDialog> createState() => _ManualAdjustCaregiverBalanceDialogState();
}

class _ManualAdjustCaregiverBalanceDialogState extends State<ManualAdjustCaregiverBalanceDialog> {
  // Default directly to 'target' (ضبط صافي الحساب النهائي / تصفير الحساب) so users never accidentally zero only openingBalance!
  String _mode = 'target';

  // For 'opening' mode
  String _balanceType = 'due'; // 'due' (+) | 'debt' (-) | 'zero' (0)
  late TextEditingController _openingAmountCtrl;

  // For 'target' mode
  String _targetType = 'zero'; // 'due' (+) | 'debt' (-) | 'zero' (0)
  late TextEditingController _targetAmountCtrl;
  late DateTime _settlementDate;

  late TextEditingController _notesCtrl;
  bool _isLoading = false;
  bool _initializedTargetFromLive = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _settlementDate = DateTime(now.year, now.month, now.day);

    final op = widget.caregiver?.openingBalance ?? 0.0;
    if (op > 0.01) {
      _balanceType = 'due';
      _openingAmountCtrl = TextEditingController(text: op.toStringAsFixed(0));
    } else if (op < -0.01) {
      _balanceType = 'debt';
      _openingAmountCtrl = TextEditingController(text: op.abs().toStringAsFixed(0));
    } else {
      _balanceType = 'zero';
      _openingAmountCtrl = TextEditingController(text: '0');
    }

    _targetAmountCtrl = TextEditingController(text: '0');
    _notesCtrl = TextEditingController(text: 'ضبط وتسوية حساب مقدم الخدمة يدوياً');
  }

  @override
  void dispose() {
    _openingAmountCtrl.dispose();
    _targetAmountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _fmt(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج.م';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final nurseName = widget.nurseName.trim();
    final cg = provider.findCaregiverByName(nurseName) ?? widget.caregiver;

    // Actual money disbursed in nurseTransactions ONLY (NEVER includes negative openingBalance!)
    final actualTxTotal = provider.getNurseActualTransactionsTotal(nurseName);
    final nurseTxs = provider.getNurseTransactions(nurseName);
    final latestTx = nurseTxs.isNotEmpty ? nurseTxs.first : null;

    // Shifts earned up to today vs up to selected _settlementDate
    final now = DateTime.now();
    final todayNorm = DateTime(now.year, now.month, now.day);
    final shiftsUpToToday = provider.getNurseElapsedShifts(nurseName, asOfDate: todayNorm);
    final shiftsUpToTodayEarned = shiftsUpToToday.fold(0.0, (sum, s) => sum + s.nursePrice);
    final remainingToday = provider.getNurseElapsedRemainingBalance(nurseName, asOfDate: todayNorm);

    final shiftsUpToCutoff = provider.getNurseElapsedShifts(nurseName, asOfDate: _settlementDate);
    final shiftsUpToCutoffEarned = shiftsUpToCutoff.fold(0.0, (sum, s) => sum + s.nursePrice);

    if (!_initializedTargetFromLive) {
      _initializedTargetFromLive = true;
      if (remainingToday.abs() < 0.01) {
        _targetType = 'zero';
        _targetAmountCtrl.text = '0';
      } else {
        // Pre-select 'zero' so zeroing is one click away, while clearly displaying live balance above
        _targetType = 'zero';
        _targetAmountCtrl.text = '0';
      }
    }

    // Exact math without double-counting negative openingBalance:
    // remaining(asOfDate) = openingBalance + shiftsUpToCutoffEarned - actualTxTotal
    // => newOpeningBalance = targetNet + actualTxTotal - shiftsUpToCutoffEarned
    double targetNet = 0.0;
    if (_targetType == 'due') {
      targetNet = (double.tryParse(_targetAmountCtrl.text.trim()) ?? 0.0).abs();
    } else if (_targetType == 'debt') {
      targetNet = -(double.tryParse(_targetAmountCtrl.text.trim()) ?? 0.0).abs();
    }

    final double calculatedOpeningFromTarget = targetNet + actualTxTotal - shiftsUpToCutoffEarned;
    final double previewRemainingToday = calculatedOpeningFromTarget + shiftsUpToTodayEarned - actualTxTotal;

    final dateFmt = ArabicDateFmt.date;
    final isTodaySelected = _settlementDate.year == todayNorm.year &&
        _settlementDate.month == todayNorm.month &&
        _settlementDate.day == todayNorm.day;
    final yesterdayNorm = todayNorm.subtract(const Duration(days: 1));
    final isYesterdaySelected = _settlementDate.year == yesterdayNorm.year &&
        _settlementDate.month == yesterdayNorm.month &&
        _settlementDate.day == yesterdayNorm.day;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 600,
          constraints: const BoxConstraints(maxHeight: 780),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.teal.shade50, shape: BoxShape.circle),
                      child: const Icon(Icons.tune, color: Colors.teal, size: 26),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ضبط وتسوية حساب مقدم الخدمة يدوياً ⚖️',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'مقدم الخدمة: $nurseName ${cg != null && cg.code.isNotEmpty ? "(${cg.code})" : ""}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Current Financial Breakdown Card
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('الرصيد الافتتاحي السابق المسجل:', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          Text(
                            (cg != null && cg.openingBalance > 0.01)
                                ? 'له رصيد سابق: ${_fmt(cg.openingBalance)}'
                                : ((cg != null && cg.openingBalance < -0.01)
                                    ? 'عليه مديونية سابقة: ${_fmt(cg.openingBalance.abs())}'
                                    : '0 ج.م'),
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: (cg != null && cg.openingBalance > 0.01)
                                  ? Colors.green.shade800
                                  : ((cg != null && cg.openingBalance < -0.01) ? Colors.red.shade800 : Colors.blueGrey),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('أجر الورديات حتى اليوم (${shiftsUpToToday.length} يوم): ${_fmt(shiftsUpToTodayEarned)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                          Text('المنصرف الفعلي (سلف + دفعات): ${_fmt(actualTxTotal)}', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.amber.shade900, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const Divider(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('صافي الحساب الحالي حتى اليوم:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                          Text(
                            remainingToday > 0.01
                                ? 'له طرف الشركة: ${_fmt(remainingToday)}'
                                : (remainingToday < -0.01
                                    ? 'عليه للشركة (سلف): ${_fmt(remainingToday.abs())}'
                                    : 'حسابه خالص (0 ج.م)'),
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: remainingToday > 0.01
                                  ? Colors.amber.shade900
                                  : (remainingToday < -0.01 ? Colors.red.shade800 : Colors.green.shade800),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Last Recorded Payout / Advance Card (ضبط آخر حساب مسجل مباشرة)
                if (latestTx != null) ...[
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFCD34D)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.receipt_long_rounded, color: Color(0xFFB45309), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'آخر حساب / حركة مسجلة: ${latestTx.typeArabic} (${_fmt(latestTx.amount)})',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF92400E)),
                              ),
                              Text(
                                'بتاريخ ${dateFmt.format(latestTx.date)} • ${latestTx.channelArabic}${latestTx.notes.isNotEmpty ? " • ${latestTx.notes}" : ""}',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF78350F)),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _showEditLastTransactionDialog(context, provider, latestTx),
                          icon: const Icon(Icons.edit_rounded, size: 15, color: Color(0xFF0A2540)),
                          label: const Text('تعديل آخر حساب', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Mode Selector (Target Final Balance FIRST as default!)
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(
                          child: Text('ضبط الصافي / تصفير الحساب 🎯', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                        selected: _mode == 'target',
                        selectedColor: Colors.teal.shade100,
                        onSelected: (val) {
                          if (val) setState(() => _mode = 'target');
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(
                          child: Text('تعديل الرصيد الافتتاحي فقط 📝', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                        selected: _mode == 'opening',
                        selectedColor: Colors.blue.shade100,
                        onSelected: (val) {
                          if (val) setState(() => _mode = 'opening');
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // MODE 1 (DEFAULT): Target Net Balance & Last Settlement Date
                if (_mode == 'target') ...[
                  // Settlement Cutoff Date Selector (تاريخ آخر حساب)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDFA),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF99F6E4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.event_available_rounded, size: 17, color: Color(0xFF0F766E)),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'تاريخ آخر حساب / تسوية (خالص أو مضبوط حتى يوم):',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF0F766E)),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _settlementDate,
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime(2030),
                                );
                                if (picked != null) {
                                  setState(() => _settlementDate = DateTime(picked.year, picked.month, picked.day));
                                }
                              },
                              icon: const Icon(Icons.calendar_today_rounded, size: 14),
                              label: Text(dateFmt.format(_settlementDate), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                              style: TextButton.styleFrom(backgroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          children: [
                            ChoiceChip(
                              label: Text('حتى اليوم (${ArabicDateFmt.shortDate.format(todayNorm)})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                              selected: isTodaySelected,
                              selectedColor: const Color(0xFFCCFBF1),
                              onSelected: (_) => setState(() => _settlementDate = todayNorm),
                            ),
                            ChoiceChip(
                              label: Text('حتى أمس (${ArabicDateFmt.shortDate.format(yesterdayNorm)})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                              selected: isYesterdaySelected,
                              selectedColor: const Color(0xFFCCFBF1),
                              onSelected: (_) => setState(() => _settlementDate = yesterdayNorm),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  const Text(
                    'حدد صافي الحساب المطلوب حتى تاريخ آخر تسوية:',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('تصفير الحساب (خالص 0)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _targetType == 'zero',
                          selectedColor: Colors.green.shade100,
                          onSelected: (val) {
                            if (val) {
                              setState(() {
                                _targetType = 'zero';
                                _targetAmountCtrl.text = '0';
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('له طرف الشركة (+)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _targetType == 'due',
                          selectedColor: Colors.amber.shade100,
                          onSelected: (val) {
                            if (val) setState(() => _targetType = 'due');
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('عليه للشركة سلف (-)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _targetType == 'debt',
                          selectedColor: Colors.red.shade100,
                          onSelected: (val) {
                            if (val) setState(() => _targetType = 'debt');
                          },
                        ),
                      ),
                    ],
                  ),
                  if (_targetType != 'zero') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _targetAmountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _targetType == 'due'
                            ? 'صافي المبلغ المتبقي له طرف الشركة حتى ${dateFmt.format(_settlementDate)}'
                            : 'صافي المديونية / السلف عليه للشركة حتى ${dateFmt.format(_settlementDate)}',
                        suffixText: 'ج.م',
                        prefixIcon: const Icon(Icons.track_changes, color: Colors.teal),
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.teal.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '✅ بعد الحفظ — الصافي حتى ${dateFmt.format(_settlementDate)}: '
                          '${targetNet > 0.01 ? "له طرف الشركة ${_fmt(targetNet)}" : (targetNet < -0.01 ? "عليه سلف ${_fmt(targetNet.abs())}" : "خالص تماماً (0 ج.م)")}',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.teal.shade900, fontWeight: FontWeight.w900),
                        ),
                        if (!isTodaySelected) ...[
                          const SizedBox(height: 3),
                          Text(
                            '📅 الصافي الكلي اليوم (${dateFmt.format(todayNorm)}): '
                            '${previewRemainingToday > 0.01 ? "له طرف الشركة ${_fmt(previewRemainingToday)}" : (previewRemainingToday < -0.01 ? "عليه سلف ${_fmt(previewRemainingToday.abs())}" : "خالص (0 ج.م)")}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF0A2540), fontWeight: FontWeight.bold),
                          ),
                        ],
                        const SizedBox(height: 3),
                        Text(
                          '💡 سيتم تثبيت الرصيد الافتتاحي تلقائياً على (${calculatedOpeningFromTarget.toStringAsFixed(0)} ج.م) دون التأثير على الخزينة أو البنك.',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],

                // MODE 2: Opening balance only (advanced)
                if (_mode == 'opening') ...[
                  const Text(
                    'تعديل الرصيد الافتتاحي السابق فقط (لا يصفّر الورديات أو الدفعات الحالية):',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('له رصيد سابق (+)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _balanceType == 'due',
                          selectedColor: Colors.green.shade100,
                          onSelected: (val) {
                            if (val) setState(() => _balanceType = 'due');
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('عليه مديونية سابقة (-)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _balanceType == 'debt',
                          selectedColor: Colors.red.shade100,
                          onSelected: (val) {
                            if (val) setState(() => _balanceType = 'debt');
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('صفر (0 ج.م)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _balanceType == 'zero',
                          onSelected: (val) {
                            if (val) {
                              setState(() {
                                _balanceType = 'zero';
                                _openingAmountCtrl.text = '0';
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  if (_balanceType != 'zero') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _openingAmountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _balanceType == 'due'
                            ? 'قيمة الرصيد السابق له طرف الشركة'
                            : 'قيمة المديونية / السلفة السابقة عليه للشركة',
                        suffixText: 'ج.م',
                        prefixIcon: Icon(_balanceType == 'due' ? Icons.add_circle : Icons.remove_circle, color: _balanceType == 'due' ? Colors.green : Colors.red),
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 12),

                // Notes / Reason
                TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'سبب الضبط اليدوي / ملاحظات التسوية',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(height: 16),

                // Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isLoading ? null : () => Navigator.pop(context),
                      child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: _isLoading ? null : _handleSave,
                      icon: _isLoading
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(
                        _isLoading ? 'جارٍ الحفظ والتسوية...' : 'حفظ وتثبيت الحساب ⚖️',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal.shade800,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEditLastTransactionDialog(BuildContext context, AppProvider provider, NurseTransactionModel tx) {
    final amountCtrl = TextEditingController(text: tx.amount.toStringAsFixed(0));
    final notesCtrl = TextEditingController(text: tx.notes);
    DateTime pickedDate = tx.date;
    String channel = tx.paymentChannel;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text('تعديل آخر حساب (${tx.typeArabic})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ المصروف (ج.م)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.payments_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: channel,
                    decoration: const InputDecoration(labelText: 'الخزنة / الحساب', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('المحفظة الإلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('الخزينة النقدية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setDlg(() => channel = v ?? channel),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today, color: Colors.teal),
                    title: Text('تاريخ الحركة: ${ArabicDateFmt.date.format(pickedDate)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
                    trailing: TextButton(
                      onPressed: () async {
                        final p = await showDatePicker(
                          context: ctx,
                          initialDate: pickedDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2030),
                        );
                        if (p != null) setDlg(() => pickedDate = p);
                      },
                      child: const Text('تغيير', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'ملاحظات', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await provider.deleteNurseTransaction(tx.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('حذف الحركة', style: TextStyle(fontFamily: 'Cairo', color: Colors.red, fontWeight: FontWeight.bold)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade800, foregroundColor: Colors.white),
                onPressed: () async {
                  final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                  if (amt <= 0) return;
                  await provider.updateNurseTransaction(
                    transactionId: tx.id,
                    amount: amt,
                    date: pickedDate,
                    paymentChannel: channel,
                    notes: notesCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('حفظ التعديل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    final provider = context.read<AppProvider>();
    final nurseName = widget.nurseName.trim();
    // Exact actual transactions total (NO double-counting negative openingBalance!)
    final actualTxTotal = provider.getNurseActualTransactionsTotal(nurseName);
    final shiftsUpToCutoffEarned = provider
        .getNurseElapsedShifts(nurseName, asOfDate: _settlementDate)
        .fold(0.0, (sum, s) => sum + s.nursePrice);

    double newOpeningBalance = 0.0;
    if (_mode == 'opening') {
      if (_balanceType != 'zero') {
        final val = double.tryParse(_openingAmountCtrl.text.trim()) ?? 0.0;
        newOpeningBalance = _balanceType == 'due' ? val.abs() : -val.abs();
      }
    } else {
      double targetNet = 0.0;
      if (_targetType != 'zero') {
        final val = double.tryParse(_targetAmountCtrl.text.trim()) ?? 0.0;
        targetNet = _targetType == 'due' ? val.abs() : -val.abs();
      }
      newOpeningBalance = targetNet + actualTxTotal - shiftsUpToCutoffEarned;
    }

    setState(() => _isLoading = true);

    try {
      final dateStr = ArabicDateFmt.date.format(_settlementDate);
      final reasonText = _notesCtrl.text.trim().isNotEmpty
          ? '${_notesCtrl.text.trim()}${_mode == 'target' ? " (تسوية حتى $dateStr)" : ""}'
          : 'تسوية يدوية للرصيد حتى $dateStr';

      await provider.manuallyAdjustCaregiverBalance(
        nurseName: nurseName,
        newOpeningBalance: newOpeningBalance,
        reason: reasonText,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم ضبط وتسوية حساب مقدم الخدمة $nurseName بنجاح ⚖️',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.teal.shade800,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
        );
      }
    }
  }
}
