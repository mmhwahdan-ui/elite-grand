import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../models/payment_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

class ManualAdjustClientBalanceDialog extends StatefulWidget {
  final ClientModel client;

  const ManualAdjustClientBalanceDialog({super.key, required this.client});

  @override
  State<ManualAdjustClientBalanceDialog> createState() => _ManualAdjustClientBalanceDialogState();
}

class _ManualAdjustClientBalanceDialogState extends State<ManualAdjustClientBalanceDialog> {
  // Default directly to 'target' (ضبط صافي الحساب النهائي / تصفير الحساب)
  String _mode = 'target';

  // For 'opening' mode
  String _balanceType = 'debt'; // 'debt' (-) | 'credit' (+) | 'zero' (0)
  late TextEditingController _openingAmountCtrl;

  // For 'target' mode
  String _targetType = 'zero'; // 'debt' (-) | 'credit' (+) | 'zero' (0)
  late TextEditingController _targetAmountCtrl;
  late DateTime _settlementDate;

  late TextEditingController _notesCtrl;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _settlementDate = DateTime(now.year, now.month, now.day);

    final op = widget.client.openingBalance;
    if (op < -0.01) {
      _balanceType = 'debt';
      _openingAmountCtrl = TextEditingController(text: op.abs().toStringAsFixed(0));
    } else if (op > 0.01) {
      _balanceType = 'credit';
      _openingAmountCtrl = TextEditingController(text: op.toStringAsFixed(0));
    } else {
      _balanceType = 'zero';
      _openingAmountCtrl = TextEditingController(text: '0');
    }

    _targetAmountCtrl = TextEditingController(text: '0');
    _notesCtrl = TextEditingController(text: 'ضبط وتسوية حساب العميل يدوياً');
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
    final client = provider.clients.firstWhere((c) => c.id == widget.client.id, orElse: () => widget.client);

    final now = DateTime.now();
    final todayNorm = DateTime(now.year, now.month, now.day);
    final yesterdayNorm = todayNorm.subtract(const Duration(days: 1));
    final dateFmt = ArabicDateFmt.date;

    final totalPaid = provider.getClientTotalPaid(client.id);
    final accruedToday = provider.getClientElapsedAccruedCost(client.id, asOfDate: todayNorm);
    final balanceToday = provider.getClientElapsedBalance(client, asOfDate: todayNorm);
    final accruedUpToCutoff = provider.getClientElapsedAccruedCost(client.id, asOfDate: _settlementDate);

    final clientPayments = provider.payments.where((p) => p.clientId == client.id).toList()
      ..sort((a, b) => b.paymentDate.compareTo(a.paymentDate));
    final latestPayment = clientPayments.isNotEmpty ? clientPayments.first : null;

    double targetNet = 0.0;
    if (_targetType == 'debt') {
      targetNet = -(double.tryParse(_targetAmountCtrl.text.trim()) ?? 0.0).abs();
    } else if (_targetType == 'credit') {
      targetNet = (double.tryParse(_targetAmountCtrl.text.trim()) ?? 0.0).abs();
    }
    final double calculatedOpeningFromTarget = targetNet - totalPaid + accruedUpToCutoff;
    final double previewBalanceToday = calculatedOpeningFromTarget + totalPaid - accruedToday;

    final isTodaySelected = _settlementDate.year == todayNorm.year &&
        _settlementDate.month == todayNorm.month &&
        _settlementDate.day == todayNorm.day;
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
                      decoration: BoxDecoration(color: Colors.blue.shade50, shape: BoxShape.circle),
                      child: const Icon(Icons.scale, color: Colors.blue, size: 26),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ضبط وتسوية حساب العميل يدوياً ⚖️',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'العميل: ${client.name} (${client.phone.isNotEmpty ? client.phone : "بدون هاتف"})',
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

                // Current Financial Snapshot Card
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
                            client.openingBalance < -0.01
                                ? 'عليه مديونية سابقة: ${_fmt(client.openingBalance.abs())}'
                                : (client.openingBalance > 0.01
                                    ? 'له رصيد مقدم سابق: ${_fmt(client.openingBalance)}'
                                    : '0 ج.م'),
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: client.openingBalance < -0.01
                                  ? Colors.red.shade800
                                  : (client.openingBalance > 0.01 ? Colors.green.shade800 : Colors.blueGrey),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('قيمة الخدمة حتى اليوم: ${_fmt(accruedToday)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                          Text('إجمالي المدفوع من العميل: ${_fmt(totalPaid)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.teal, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const Divider(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('صافي حساب العميل حتى اليوم:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                          Text(
                            balanceToday < -0.01
                                ? 'عليه للشركة (متأخر): ${_fmt(balanceToday.abs())}'
                                : (balanceToday > 0.01
                                    ? 'له رصيد مقدم: ${_fmt(balanceToday)}'
                                    : 'حسابه خالص (0 ج.م)'),
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: balanceToday < -0.01
                                  ? Colors.red.shade800
                                  : (balanceToday > 0.01 ? Colors.green.shade800 : Colors.blueGrey),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Last Recorded Payment Card (ضبط آخر دفعة مباشرة)
                if (latestPayment != null) ...[
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF93C5FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.payments_rounded, color: Color(0xFF1D4ED8), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'آخر دفعة مسجلة: ${_fmt(latestPayment.amount)}',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A)),
                              ),
                              Text(
                                'بتاريخ ${dateFmt.format(latestPayment.paymentDate)} • ${latestPayment.channelArabic}${latestPayment.notes.isNotEmpty ? " • ${latestPayment.notes}" : ""}',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _showEditLastPaymentDialog(context, provider, latestPayment),
                          icon: const Icon(Icons.edit_rounded, size: 15, color: Color(0xFF0A2540)),
                          label: const Text('تعديل آخر دفعة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                          style: TextButton.styleFrom(backgroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Mode Selector (Target FIRST!)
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

                // MODE 1 (DEFAULT): Target Net Balance & Settlement Date
                if (_mode == 'target') ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.event_available_rounded, size: 17, color: Color(0xFF1D4ED8)),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'تاريخ آخر حساب / تسوية (خالص أو مضبوط حتى يوم):',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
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
                              selectedColor: const Color(0xFFDBEAFE),
                              onSelected: (_) => setState(() => _settlementDate = todayNorm),
                            ),
                            ChoiceChip(
                              label: Text('حتى أمس (${ArabicDateFmt.shortDate.format(yesterdayNorm)})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                              selected: isYesterdaySelected,
                              selectedColor: const Color(0xFFDBEAFE),
                              onSelected: (_) => setState(() => _settlementDate = yesterdayNorm),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  const Text(
                    'حدد صافي حساب العميل المطلوب حتى تاريخ آخر تسوية:',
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
                            child: Text('عليه للشركة متأخر (-)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _targetType == 'debt',
                          selectedColor: Colors.red.shade100,
                          onSelected: (val) {
                            if (val) setState(() => _targetType = 'debt');
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('له رصيد مقدم (+)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _targetType == 'credit',
                          selectedColor: Colors.teal.shade100,
                          onSelected: (val) {
                            if (val) setState(() => _targetType = 'credit');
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
                        labelText: _targetType == 'debt'
                            ? 'صافي المتأخر على العميل للشركة حتى ${dateFmt.format(_settlementDate)}'
                            : 'صافي الرصيد المقدم للعميل حتى ${dateFmt.format(_settlementDate)}',
                        suffixText: 'ج.م',
                        prefixIcon: const Icon(Icons.track_changes, color: Colors.blue),
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '✅ بعد الحفظ — الصافي حتى ${dateFmt.format(_settlementDate)}: '
                          '${targetNet < -0.01 ? "عليه للشركة ${_fmt(targetNet.abs())}" : (targetNet > 0.01 ? "له رصيد مقدم ${_fmt(targetNet)}" : "خالص تماماً (0 ج.م)")}',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.blue.shade900, fontWeight: FontWeight.w900),
                        ),
                        if (!isTodaySelected) ...[
                          const SizedBox(height: 3),
                          Text(
                            '📅 الصافي الكلي اليوم (${dateFmt.format(todayNorm)}): '
                            '${previewBalanceToday < -0.01 ? "عليه للشركة ${_fmt(previewBalanceToday.abs())}" : (previewBalanceToday > 0.01 ? "له رصيد مقدم ${_fmt(previewBalanceToday)}" : "خالص (0 ج.م)")}',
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

                // MODE 2: Opening Balance Only
                if (_mode == 'opening') ...[
                  const Text(
                    'تعديل الرصيد الافتتاحي السابق فقط (لا يصفّر أيام الخدمة أو المدفوعات الحالية):',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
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
                            child: Text('له رصيد مقدم سابق (+)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: _balanceType == 'credit',
                          selectedColor: Colors.green.shade100,
                          onSelected: (val) {
                            if (val) setState(() => _balanceType = 'credit');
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
                        labelText: _balanceType == 'debt'
                            ? 'قيمة مديونية العميل السابقة للشركة'
                            : 'قيمة الرصيد المقدم السابق للعميل',
                        suffixText: 'ج.م',
                        prefixIcon: Icon(_balanceType == 'debt' ? Icons.arrow_downward : Icons.arrow_upward, color: _balanceType == 'debt' ? Colors.red : Colors.green),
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
                        backgroundColor: Colors.blue.shade800,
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

  void _showEditLastPaymentDialog(BuildContext context, AppProvider provider, PaymentModel pay) {
    final amountCtrl = TextEditingController(text: pay.amount.toStringAsFixed(0));
    final notesCtrl = TextEditingController(text: pay.notes);
    DateTime pickedDate = pay.paymentDate;
    String channel = pay.paymentChannel;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('تعديل آخر دفعة مسجلة للعميل', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ (ج.م)',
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
                    leading: const Icon(Icons.calendar_today, color: Colors.blue),
                    title: Text('تاريخ الدفعة: ${ArabicDateFmt.date.format(pickedDate)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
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
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade800, foregroundColor: Colors.white),
                onPressed: () async {
                  final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                  if (amt == 0) return;
                  await provider.updatePayment(
                    paymentId: pay.id,
                    amount: amt,
                    paymentDate: pickedDate,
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
    final client = provider.clients.firstWhere((c) => c.id == widget.client.id, orElse: () => widget.client);
    final accruedUpToCutoff = provider.getClientElapsedAccruedCost(client.id, asOfDate: _settlementDate);
    final totalPaid = provider.getClientTotalPaid(client.id);

    double newOpeningBalance = 0.0;
    if (_mode == 'opening') {
      if (_balanceType != 'zero') {
        final val = double.tryParse(_openingAmountCtrl.text.trim()) ?? 0.0;
        newOpeningBalance = _balanceType == 'debt' ? -val.abs() : val.abs();
      }
    } else {
      double targetNet = 0.0;
      if (_targetType != 'zero') {
        final val = double.tryParse(_targetAmountCtrl.text.trim()) ?? 0.0;
        targetNet = _targetType == 'debt' ? -val.abs() : val.abs();
      }
      newOpeningBalance = targetNet - totalPaid + accruedUpToCutoff;
    }

    setState(() => _isLoading = true);

    try {
      final dateStr = ArabicDateFmt.date.format(_settlementDate);
      final reasonText = _notesCtrl.text.trim().isNotEmpty
          ? '${_notesCtrl.text.trim()}${_mode == 'target' ? " (تسوية حتى $dateStr)" : ""}'
          : 'تسوية يدوية للرصيد حتى $dateStr';

      await provider.manuallyAdjustClientBalance(
        clientId: client.id,
        newOpeningBalance: newOpeningBalance,
        reason: reasonText,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم ضبط وتسوية حساب العميل ${client.name} بنجاح ⚖️',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.blue.shade800,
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
