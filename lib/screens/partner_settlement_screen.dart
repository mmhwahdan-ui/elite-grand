import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../providers/app_provider.dart';
import '../models/partner_loan_model.dart';
import '../theme/app_theme.dart';
import '../services/export_service.dart';
import '../widgets/establishment_debt_dialog.dart';
import '../widgets/distributable_profit_dialog.dart';
import '../utils/arabic_date_format.dart';

class PartnerSettlementScreen extends StatefulWidget {
  const PartnerSettlementScreen({super.key});

  @override
  State<PartnerSettlementScreen> createState() => _PartnerSettlementScreenState();
}

class _PartnerSettlementScreenState extends State<PartnerSettlementScreen> {
  static DateTime _defaultActiveCycle23Date() {
    final now = DateTime.now();
    if (now.day > 23) {
      final nextMonth = now.month == 12 ? 1 : now.month + 1;
      final nextYear = now.month == 12 ? now.year + 1 : now.year;
      return DateTime(nextYear, nextMonth, 23);
    }
    return DateTime(now.year, now.month, 23);
  }

  DateTime _selectedSettlementDate = _defaultActiveCycle23Date();
  final TextEditingController _customProfitCtrl = TextEditingController();
  bool _useCustomProfit = false;

  /// خريطة تحديد الخصم لكل سلفة/قسط على حدة (loanId -> المبلغ المخصوم هذا الشهر، 0 = مؤجل للشهر القادم دون خصمه من الربح)
  final Map<String, double> _loanDeductions = {};

  Map<String, double> _buildEffectiveLoanDeductions(AppProvider provider) {
    final Map<String, double> result = {};
    for (final loan in provider.partnerLoans) {
      if (loan.isFullyPaid) continue;
      if (_loanDeductions.containsKey(loan.id)) {
        result[loan.id] = _loanDeductions[loan.id]!.clamp(0.0, loan.remainingAmount);
      } else {
        result[loan.id] = provider.getDefaultMonthlyDeductionForLoan(loan);
      }
    }
    return result;
  }

  Future<void> _showCustomLoanDeductionDialog(
    BuildContext context,
    PartnerLoanModel loan,
    double currentDeduction,
  ) async {
    final ctrl = TextEditingController(text: currentDeduction.toStringAsFixed(0));
    final entered = await showDialog<double>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'تحديد مبلغ الخصم من سلفة ${loan.partnerName}',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'المتبقي من السلفة/القرض: ${loan.remainingAmount.toStringAsFixed(0)} ج.م\nاكتب المبلغ المراد خصمه هذا الشهر (أو اكتب 0 لتأجيلها بالكامل للشهر القادم):',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 16),
                decoration: InputDecoration(
                  labelText: 'المبلغ المخصوم هذا الشهر (ج.م)',
                  labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  suffixText: 'ج.م',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 0.0),
              child: const Text('تأجيل بالكامل (0 ج)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Colors.deepPurple)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
              onPressed: () {
                final v = double.tryParse(ctrl.text.trim().replaceAll(',', '')) ?? 0.0;
                Navigator.pop(ctx, v.clamp(0.0, loan.remainingAmount));
              },
              child: const Text('اعتماد المبلغ', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
    if (entered != null && mounted) {
      setState(() {
        _loanDeductions[loan.id] = entered.clamp(0.0, loan.remainingAmount);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    // Default to active Cycle 23 (if past day 23 of current month, advance to 23rd of next month!)
    _selectedSettlementDate = _defaultActiveCycle23Date();
  }

  @override
  void dispose() {
    _customProfitCtrl.dispose();
    super.dispose();
  }

  void _showAddPartnerLoanDialog(BuildContext context) {
    final provider = context.read<AppProvider>();
    String selectedPartner = 'wahdan';
    final amountCtrl = TextEditingController();
    final monthsCtrl = TextEditingController(text: '1');
    final notesCtrl = TextEditingController();
    String repaymentType = 'single'; // 'single' or 'installments'
    String paymentChannel = 'bank'; // الخزنة التلقائية الحساب البنكي
    DateTime selectedDate = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.handshake_rounded, color: Colors.indigo),
                SizedBox(width: 8),
                Text('تسجيل سلفة شريك', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('اختر الشريك المستلف:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: selectedPartner,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'wahdan', child: Text('أ/ وهدان (المدير العام - 40%)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'shimaa', child: Text('أ/ شيماء (المتابعة والتشغيل - 40%)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'zezo', child: Text('أ/ زيزو (الحسابات والمالية - 20%)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setDialogState(() => selectedPartner = v ?? 'wahdan'),
                  ),
                  const SizedBox(height: 12),

                  // Amount
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'مبلغ السلفة',
                      suffixText: 'ج.م',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.attach_money),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Repayment Type
                  const Text('نظام سداد واسترداد السلفة من الأرباح:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('دفعة واحدة من التصفية', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          selected: repaymentType == 'single',
                          selectedColor: Colors.indigo.shade100,
                          onSelected: (val) {
                            if (val) {
                              setDialogState(() {
                                repaymentType = 'single';
                                monthsCtrl.text = '1';
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('مقسمة على عدة أشهر', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          selected: repaymentType == 'installments',
                          selectedColor: Colors.teal.shade100,
                          onSelected: (val) {
                            if (val) {
                              setDialogState(() {
                                repaymentType = 'installments';
                                monthsCtrl.text = '3';
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (repaymentType == 'installments') ...[
                    TextField(
                      controller: monthsCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'عدد أشهر التقسيط',
                        suffixText: 'أشهر',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.date_range),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Payment channel
                  const Text('مصدر الصرف من الخزينة:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: paymentChannel,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 حساب بنكي (تحويل)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية (فودافون كاش / إنستاباي)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 خزينة نقدية (كاش المقر)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setDialogState(() => paymentChannel = v ?? 'bank'),
                  ),
                  const SizedBox(height: 12),

                  // Notes
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات وبيان السلفة',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.note_alt_outlined),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                onPressed: () async {
                  final amount = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                  final months = int.tryParse(monthsCtrl.text.trim()) ?? 1;

                  if (amount <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('يرجى إدخال مبلغ سلفة صحيح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    );
                    return;
                  }

                  String pName = 'أ/ وهدان';
                  if (selectedPartner == 'shimaa') pName = 'أ/ شيماء';
                  if (selectedPartner == 'zezo') pName = 'أ/ زيزو';

                  await provider.recordPartnerLoan(
                    partnerUsername: selectedPartner,
                    partnerName: pName,
                    totalAmount: amount,
                    date: selectedDate,
                    repaymentType: repaymentType,
                    installmentMonths: months > 0 ? months : 1,
                    paymentChannel: paymentChannel,
                    notes: notesCtrl.text.trim(),
                  );

                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم تسجيل سلفة الشريك بنجاح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)), backgroundColor: AppTheme.accent),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
                child: const Text('حفظ السلفة', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDisburseConfirmDialog(BuildContext context, Map<String, dynamic> calc) {
    final provider = context.read<AppProvider>();
    final notesCtrl = TextEditingController();
    String paymentChannel = 'bank'; // الخزنة التلقائية الحساب البنكي

    final totalDisbursed = calc['totalDisbursed'] as double;
    final treasuryBefore = calc['treasuryBefore'] as double;
    final remainingTreasury = calc['remainingTreasury'] as double;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.green),
                SizedBox(width: 8),
                Text('تأكيد صرف أرباح الشركاء وتحديث الخزينة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'سيتم تنفيذ تصفية أرباح هذه الدورة واستقطاع أقساط السلف المستحقة وصرف الصافي لكل شريك من الخزينة:',
                    style: TextStyle(fontSize: 12, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  // Treasury summary card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Column(
                      children: [
                        _buildCashRow('💰 إجمالي السيولة بالخزائن حالياً (بنك + كاش + محفظة):', '${treasuryBefore.toStringAsFixed(0)} ج.م', Colors.blue.shade900),
                        const Divider(height: 10),
                        _buildCashRow('🛡️ صافي الرصيد الافتتاحي المحجوز بالبنك (36,000 − قرض رأس المال):', '- ${(calc['mandatoryReserve'] as num? ?? 36000).toStringAsFixed(0)} ج.م', Colors.red.shade700),
                        const Divider(height: 10),
                        _buildCashRow('👩‍⚕️ استقطاع مستحقات مقدمي الخدمة غير المنصرفة:', '- ${(calc['unpaidCaregiverDues'] as num? ?? 0).toStringAsFixed(0)} ج.م', Colors.deepOrange.shade800),
                        const Divider(height: 10),
                        _buildCashRow('⏳ استقطاع أمانات الدفعات المقدمة للعملاء:', '- ${(calc['totalClientAdvances'] as num? ?? 0).toStringAsFixed(0)} ج.م', Colors.amber.shade900),
                        Padding(
                          padding: const EdgeInsets.only(right: 8, top: 2, bottom: 4),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              '• أمانات مستحقات التمريض: ${(calc['nurseAdvanceEscrow'] as num? ?? 0).toStringAsFixed(0)} ج.م | مكاسب خدمات مؤجلة: ${(calc['companyAdvanceMargin'] as num? ?? 0).toStringAsFixed(0)} ج.م',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF1E293B), fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const Divider(height: 10),
                        _buildCashRow(
                          '✨ صافي السيولة المتاحة فعلياً للتوزيع:',
                          '${(calc['safeTreasuryCash'] as num? ?? 0).toStringAsFixed(0)} ج.م',
                          (calc['safeTreasuryCash'] as double? ?? 0) >= 0 ? Colors.teal.shade800 : Colors.red.shade900,
                          isBold: true,
                        ),
                        const Divider(height: 10),
                        _buildCashRow('💸 إجمالي الأرباح المطلوب صرفها للشركاء:', '- ${totalDisbursed.toStringAsFixed(0)} ج.م', Colors.indigo.shade800, isBold: true),
                        const Divider(height: 10),
                        _buildCashRow(
                          '💵 باقي النقدية والسيولة بالخزينة (بعد الصرف):',
                          '${remainingTreasury.toStringAsFixed(0)} ج.م',
                          remainingTreasury >= (calc['mandatoryReserve'] as double? ?? 36000) ? Colors.green.shade800 : Colors.red.shade900,
                          isBold: true,
                        ),
                      ],
                    ),
                  ),
                  if ((calc['isTreasurySufficient'] as bool? ?? true) == false) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade400),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تنبيه محاسبي: المنصرف للشركاء يتجاوز السيولة المتاحة بعد حجز الاحتياطي والأمانات بمقدار ${(totalDisbursed - (calc['safeTreasuryCash'] as double)).toStringAsFixed(0)} ج.م.',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.brown.shade800, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Partner Breakdown
                  _buildPartnerMiniPayout(
                    'أ/ وهدان (المدير العام)',
                    calc['wahdanNet'] as double,
                    calc['wahdanLoan'] as double,
                    postponed: (calc['wahdanPostponed'] as double? ?? 0.0),
                  ),
                  _buildPartnerMiniPayout(
                    'أ/ شيماء (المتابعة والتشغيل)',
                    calc['shimaaNet'] as double,
                    calc['shimaaLoan'] as double,
                    postponed: (calc['shimaaPostponed'] as double? ?? 0.0),
                  ),
                  _buildPartnerMiniPayout(
                    'أ/ زيزو (الحسابات والمالية)',
                    calc['zezoNet'] as double,
                    calc['zezoLoan'] as double,
                    postponed: (calc['zezoPostponed'] as double? ?? 0.0),
                  ),
                  const SizedBox(height: 14),

                  // Payment Channel
                  const Text('قناة صرف الأرباح من الخزينة:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: paymentChannel,
                    decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي (تحويل)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 المحفظة الإلكترونية (فودافون كاش / إنستاباي)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 الخزينة النقدية (كاش المقر)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setDialogState(() => paymentChannel = v ?? 'bank'),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات إضافية على التصفية',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                onPressed: () async {
                  final effectiveDeductions = _buildEffectiveLoanDeductions(provider);
                  await provider.executePartnerSettlement(
                    settlementDate: _selectedSettlementDate,
                    customNetProfit: calc['profit'] as double,
                    paymentChannel: paymentChannel,
                    notes: notesCtrl.text.trim(),
                    customLoanDeductionsByLoanId: effectiveDeductions,
                  );

                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تأكيد صرف الأرباح وتحديث الخزينة وسداد/تأجيل السلف بنجاح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: AppTheme.accent,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
                child: const Text('تأكيد الصرف وتثبيت التصفية', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCashRow(String label, String val, Color color, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: isBold ? FontWeight.bold : FontWeight.bold, fontFamily: 'Cairo')),
        Text(val, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color, fontFamily: 'Cairo')),
      ],
    );
  }

  Widget _buildPartnerMiniPayout(String name, double net, double loanDeduction, {double postponed = 0.0}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(name, style: const TextStyle(fontSize: 12, fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (loanDeduction > 0)
                Text('(خصم: -${loanDeduction.toStringAsFixed(0)})', style: const TextStyle(fontSize: 10.5, color: Color(0xFFB45309), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              if (postponed > 0)
                Text('(مؤجل: ${postponed.toStringAsFixed(0)})', style: const TextStyle(fontSize: 10.5, color: Colors.deepPurple, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              Text('${net.toStringAsFixed(0)} ج.م', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal, fontFamily: 'Cairo')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLoanControlPanel(AppProvider provider, Map<String, double> effectiveDeductions, ArabicDateFmt dateFormat) {
    final activeLoans = provider.partnerLoans.where((l) => !l.isFullyPaid).toList();
    if (activeLoans.isEmpty) return const SizedBox.shrink();

    final canControl = provider.isManager || provider.isAccountant || provider.canEditAnyData;

    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFDDD6FE), width: 1.2),
      ),
      color: const Color(0xFFFAF5FF),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune_rounded, color: Color(0xFF6D28D9), size: 20),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'التحكم في سلف وأقساط الشركاء لتقفيل يوم 23 (خصم أو تأجيل للشهر القادم):',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF4C1D95)),
                      ),
                    ),
                  ],
                ),
                if (canControl)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F766E),
                          side: const BorderSide(color: Color(0xFF0F766E)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          setState(() {
                            for (final l in activeLoans) {
                              _loanDeductions[l.id] = provider.getDefaultMonthlyDeductionForLoan(l);
                            }
                          });
                        },
                        icon: const Icon(Icons.check_circle_outline, size: 15),
                        label: const Text('خصم المقرر للكل', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6D28D9),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          setState(() {
                            for (final l in activeLoans) {
                              _loanDeductions[l.id] = 0.0;
                            }
                          });
                        },
                        icon: const Icon(Icons.skip_next_rounded, size: 16),
                        label: const Text('تأجيل كل السلف والأقساط للشهر القادم', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'أي سلفة أو قسط تختار له «تأجيل للشهر القادم» لن يُخصم من ربح الشريك هذا الشهر وسيظل رصيده قائماً لتقفيل الشهر القادم تلقائياً.',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF5B21B6)),
            ),
            const SizedBox(height: 10),
            ...activeLoans.map((loan) {
              final defaultAmt = provider.getDefaultMonthlyDeductionForLoan(loan);
              final chosen = effectiveDeductions[loan.id] ?? defaultAmt;
              final bool isPostponed = chosen <= 0.01;
              final bool isDefault = (chosen - defaultAmt).abs() <= 0.5 && chosen > 0;
              final bool isPartial = !isPostponed && !isDefault;
              final isInstallment = loan.repaymentType == 'installments';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isPostponed
                        ? const Color(0xFFC4B5FD)
                        : (isPartial ? const Color(0xFFFCD34D) : const Color(0xFFA7F3D0)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                loan.partnerName,
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isInstallment ? const Color(0xFFEDE9FE) : const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isInstallment ? 'قسط شهري (${loan.monthlyDeduction.toStringAsFixed(0)} ج)' : 'سلفة شريك',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isInstallment ? const Color(0xFF5B21B6) : const Color(0xFF92400E),
                                  ),
                                ),
                              ),
                              Text(
                                '• متبقي: ${loan.remainingAmount.toStringAsFixed(0)} ج.م (${dateFormat.format(loan.date)})',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isPostponed
                                ? const Color(0xFFEDE9FE)
                                : (isPartial ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5)),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isPostponed
                                ? '⏭️ مؤجل للشهر القادم (0 ج)'
                                : 'سيُخصم: ${chosen.toStringAsFixed(0)} ج.م',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: isPostponed
                                  ? const Color(0xFF5B21B6)
                                  : (isPartial ? const Color(0xFFB45309) : const Color(0xFF047857)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (loan.notes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        loan.notes,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                      ),
                    ],
                    if (canControl) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: Text(
                              '✅ خصم المقرر (${defaultAmt.toStringAsFixed(0)} ج)',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isDefault ? Colors.white : const Color(0xFF065F46),
                              ),
                            ),
                            selected: isDefault,
                            selectedColor: const Color(0xFF059669),
                            backgroundColor: const Color(0xFFECFDF5),
                            onSelected: (_) {
                              setState(() => _loanDeductions[loan.id] = defaultAmt);
                            },
                          ),
                          ChoiceChip(
                            label: Text(
                              isPartial ? '✂️ خصم جزئي (${chosen.toStringAsFixed(0)} ج)' : '✂️ خصم مبلغ جزئي',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isPartial ? Colors.white : const Color(0xFF92400E),
                              ),
                            ),
                            selected: isPartial,
                            selectedColor: const Color(0xFFD97706),
                            backgroundColor: const Color(0xFFFFFBEB),
                            onSelected: (_) => _showCustomLoanDeductionDialog(context, loan, chosen),
                          ),
                          ChoiceChip(
                            label: Text(
                              '⏭️ تأجيل للشهر القادم (بدون خصم)',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isPostponed ? Colors.white : const Color(0xFF5B21B6),
                              ),
                            ),
                            selected: isPostponed,
                            selectedColor: const Color(0xFF6D28D9),
                            backgroundColor: const Color(0xFFF5F3FF),
                            onSelected: (_) {
                              setState(() => _loanDeductions[loan.id] = 0.0);
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final dateFormat = ArabicDateFmt.date;

    double? customProfit;
    if (_useCustomProfit) {
      customProfit = double.tryParse(_customProfitCtrl.text.trim());
    }

    final effectiveDeductions = _buildEffectiveLoanDeductions(provider);
    final calc = provider.calculateCycle23Settlement(
      settlementDate: _selectedSettlementDate,
      customNetProfit: customProfit,
      customLoanDeductionsByLoanId: effectiveDeductions,
    );

    final totalProfit = calc['profit'] as double;
    final totalDisbursed = calc['totalDisbursed'] as double;
    final treasuryBefore = calc['treasuryBefore'] as double;
    final remainingTreasury = calc['remainingTreasury'] as double;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'تصفية أرباح الشركاء - دورة 23 ${_getMonthName(_selectedSettlementDate.month)}',
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.account_balance_rounded),
              tooltip: 'مديونية مصاريف التأسيس 🏛️',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => const EstablishmentDebtDialog(),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.download),
              tooltip: 'تصدير تصفية الشركاء لإكسيل',
              onPressed: () {
                ExportService.exportPartnerSettlementToExcel(provider, calc, _selectedSettlementDate);
              },
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cycle selector & Date header (responsive on mobile)
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                color: Colors.white,
                elevation: 1,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 560;
                      final changeMonthBtn = OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _selectedSettlementDate,
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) {
                            setState(() {
                              _selectedSettlementDate = DateTime(picked.year, picked.month, 23);
                            });
                          }
                        },
                        icon: const Icon(Icons.edit_calendar, size: 16),
                        label: const Text('تغيير الشهر', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                      );
                      final infoRow = Row(
                        children: [
                          Container(
                            padding: EdgeInsets.all(isCompact ? 9 : 12),
                            decoration: BoxDecoration(color: Colors.indigo.shade50, borderRadius: BorderRadius.circular(12)),
                            child: Icon(Icons.calendar_month, color: Colors.indigo, size: isCompact ? 22 : 28),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'دورة تصفية أرباح يوم 23 من الشهر (${_getMonthName(_selectedSettlementDate.month)} ${_selectedSettlementDate.year})',
                                  style: TextStyle(fontSize: isCompact ? 13.5 : 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                                ),
                                Text(
                                  'الفترة المحاسبية: من ${dateFormat.format(calc['startDate'] as DateTime)} إلى ${dateFormat.format(calc['endDate'] as DateTime)}',
                                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          if (!isCompact) ...[
                            const SizedBox(width: 10),
                            changeMonthBtn,
                          ],
                        ],
                      );
                      if (isCompact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            infoRow,
                            const SizedBox(height: 10),
                            changeMonthBtn,
                          ],
                        );
                      }
                      return infoRow;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Company Net Profit & Treasury Impact Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 10, offset: const Offset(0, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        const Text('الربح القابل للتوزيع (مطابق شيت الإكسيل):', style: TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${totalProfit.toStringAsFixed(0)} ج.م',
                              style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 20, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              icon: const Icon(Icons.fact_check_outlined, color: Colors.amberAccent, size: 20),
                              tooltip: 'عرض شباك التفصيل قبل وبعد كل خصم',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => showDialog(context: context, builder: (_) => const DistributableProfitDialog()),
                            ),
                            IconButton(
                              icon: Icon(_useCustomProfit ? Icons.check_circle : Icons.tune, color: Colors.white70, size: 20),
                              tooltip: 'تعديل أو تحديد صافي أرباح يدوي',
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                setState(() {
                                  _useCustomProfit = !_useCustomProfit;
                                  if (_useCustomProfit && _customProfitCtrl.text.isEmpty) {
                                    _customProfitCtrl.text = totalProfit.toStringAsFixed(0);
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (_useCustomProfit) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _customProfitCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.white, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: 'تحديد صافي أرباح مخصص لهذه التصفية',
                          labelStyle: const TextStyle(color: Colors.white, fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                          suffixText: 'ج.م',
                          suffixStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.1),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    const Divider(color: Colors.white24, height: 24),

                    // Treasury & Safeguard Section
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withOpacity(0.08)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.shield_outlined, color: Color(0xFF38BDF8), size: 18),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'موقف الخزائن وحماية أمانات العملاء والاحتياطي الإجباري:',
                                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5, fontFamily: 'Cairo'),
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'إجمالي الخزينة: ${treasuryBefore.toStringAsFixed(0)} ج.م',
                                  style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, box) {
                              final isNarrow = box.maxWidth < 620;
                              final stat1 = _buildDarkStat(
                                '🛡️ الرصيد الافتتاحي المحجوز',
                                '${(calc['mandatoryReserve'] as num? ?? 36000).toStringAsFixed(0)} ج.م',
                                const Color(0xFFF87171),
                                subtext: '36,000 − قرض رأس المال (${(calc['capitalLoanOutstanding'] as num? ?? 0).toStringAsFixed(0)} ج)',
                              );
                              final stat2 = _buildDarkStat(
                                '🩺 التزامات التمريض (المتبقي + المقدم)',
                                '${(((calc['unpaidCaregiverDues'] as num? ?? 0) + (calc['nurseAdvanceEscrow'] as num? ?? 0))).toStringAsFixed(0)} ج.م',
                                const Color(0xFFFBBF24),
                                subtext: 'حتى اليوم: ${(calc['unpaidCaregiverDues'] as num? ?? 0).toStringAsFixed(0)} | مقدم: ${(calc['nurseAdvanceEscrow'] as num? ?? 0).toStringAsFixed(0)} ج',
                              );
                              final stat3 = _buildDarkStat(
                                '✨ الربح القابل للتوزيع (B49)',
                                '${(calc['safeTreasuryCash'] as num? ?? 0).toStringAsFixed(0)} ج.م',
                                (calc['safeTreasuryCash'] as double? ?? 0) >= 0 ? const Color(0xFF34D399) : const Color(0xFFEF4444),
                                isHighlight: true,
                                subtext: 'الخزينة + المتأخرات + سلف الشركاء − التمريض − الاحتياطي',
                              );
                              final stat4 = _buildDarkStat(
                                '💸 المطلوب صرفه للشركاء',
                                '- ${totalDisbursed.toStringAsFixed(0)} ج.م',
                                Colors.white,
                                subtext: 'صافي أنصبة الشركاء بعد خصم السلف',
                              );
                              final stat5 = _buildDarkStat(
                                '💵 باقي الخزينة بعد الصرف',
                                '${remainingTreasury.toStringAsFixed(0)} ج.م',
                                remainingTreasury >= (calc['mandatoryReserve'] as double? ?? 36000) ? const Color(0xFF38BDF8) : const Color(0xFFF87171),
                                subtext: remainingTreasury >= (calc['mandatoryReserve'] as double? ?? 36000)
                                    ? 'الرصيد الافتتاحي محمي بالكامل ✅'
                                    : 'تنبيه: الصرف يمس الرصيد الافتتاحي',
                              );
                              if (isNarrow) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    stat3,
                                    const SizedBox(height: 8),
                                    stat1,
                                    const SizedBox(height: 8),
                                    stat2,
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(child: stat4),
                                        const SizedBox(width: 8),
                                        Expanded(child: stat5),
                                      ],
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: stat1),
                                      const SizedBox(width: 8),
                                      Expanded(child: stat2),
                                      const SizedBox(width: 8),
                                      Expanded(child: stat3),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(child: stat4),
                                      const SizedBox(width: 8),
                                      Expanded(child: stat5),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: Color(0xFF38BDF8), size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'توزيع الأرباح معتمد حصرياً على الخدمات والورديات المنفذة فعلياً (${((calc['grossProfit'] ?? 0.0) as num).toStringAsFixed(0)} ج.م إيراد خدمات - ${((calc['totalExpenses'] ?? 0.0) as num).toStringAsFixed(0)} ج.م مصاريف) • مديونيات العملاء القائمة (${((calc['totalClientDebts'] ?? 0.0) as num).toStringAsFixed(0)} ج.م) بند تحصيل منفصل لا يعطل التوزيع.',
                              style: const TextStyle(fontSize: 10, color: Colors.white, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Per-loan & per-installment control panel (deduct / partial / postpone to next month)
              _buildLoanControlPanel(provider, effectiveDeductions, dateFormat),
              const SizedBox(height: 16),

              // Partners Profit Distribution Cards (Wahdan, Shimaa, Zezo)
              const Text(
                'توزيع أرباح الشركاء والأنصبة الرسمية:',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 12),

              LayoutBuilder(
                builder: (context, constraints) {
                  final wahdanCard = _buildPartnerCard(
                    name: 'أ/ وهدان',
                    roleTitle: 'المدير العام',
                    percentage: '40%',
                    baseProfit: calc['wahdanBase'] as double,
                    adminDeduction: calc['wahdanAdminDeduction'] as double,
                    adminDeductionLabel: 'خصم مساهمة ضمان شيماء (80/20)',
                    loanDeduction: calc['wahdanLoan'] as double,
                    postponedLoanAmount: (calc['wahdanPostponed'] as double? ?? 0.0),
                    netPayout: calc['wahdanNet'] as double,
                    themeColor: const Color(0xFF1E3A8A), // Deep Blue
                    icon: Icons.admin_panel_settings,
                  );
                  final shimaaCard = _buildPartnerCard(
                    name: 'أ/ شيماء',
                    roleTitle: 'المتابعة والتشغيل',
                    percentage: '40% (ضمان 6000)',
                    baseProfit: calc['shimaaBase'] as double,
                    subsidyAmount: calc['shimaaSubsidy'] as double,
                    subsidyLabel: 'دعم ضمان الحد الأدنى (6000 ج.م)',
                    loanDeduction: calc['shimaaLoan'] as double,
                    postponedLoanAmount: (calc['shimaaPostponed'] as double? ?? 0.0),
                    netPayout: calc['shimaaNet'] as double,
                    themeColor: const Color(0xFF7C3AED), // Purple
                    icon: Icons.support_agent,
                    isGuaranteedMinimum: true,
                  );
                  final zezoCard = _buildPartnerCard(
                    name: 'أ/ زيزو',
                    roleTitle: 'الحسابات والمالية',
                    percentage: '20%',
                    baseProfit: calc['zezoBase'] as double,
                    adminDeduction: calc['zezoAdminDeduction'] as double,
                    adminDeductionLabel: 'خصم مساهمة ضمان شيماء (20/80)',
                    loanDeduction: calc['zezoLoan'] as double,
                    postponedLoanAmount: (calc['zezoPostponed'] as double? ?? 0.0),
                    netPayout: calc['zezoNet'] as double,
                    themeColor: const Color(0xFF0D9488), // Teal
                    icon: Icons.account_balance,
                  );

                  if (constraints.maxWidth < 760) {
                    return Column(
                      children: [
                        wahdanCard,
                        const SizedBox(height: 10),
                        shimaaCard,
                        const SizedBox(height: 10),
                        zezoCard,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: wahdanCard),
                      const SizedBox(width: 12),
                      Expanded(child: shimaaCard),
                      const SizedBox(width: 12),
                      Expanded(child: zezoCard),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),

              // Disburse Button
              Center(
                child: SizedBox(
                  width: 400,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () => _showDisburseConfirmDialog(context, calc),
                    icon: const Icon(Icons.check_circle, color: Colors.white, size: 22),
                    label: const Text(
                      'صرف الأرباح وتحديث الخزينة وسداد السلف',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 30),

              // Partner Loans Section (سلف الشركاء)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  const Text(
                    'سجل سلف الشركاء وطرق السداد من الأرباح:',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => ExportService.exportPartnerLoansToExcel(provider),
                        icon: const Icon(Icons.download, size: 16, color: Colors.green),
                        label: const Text('تصدير السلف لإكسيل', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.green, fontWeight: FontWeight.bold)),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showAddPartnerLoanDialog(context),
                        icon: const Icon(Icons.add, size: 16, color: Colors.white),
                        label: const Text('تسجيل سلفة لشريك', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.grey.shade200)),
                elevation: 0.5,
                child: provider.partnerLoans.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'لا توجد سلف مسجلة للشركاء حالياً',
                            style: TextStyle(color: Color(0xFF334155), fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: provider.partnerLoans.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, idx) {
                          final loan = provider.partnerLoans[idx];
                          final isPaid = loan.isFullyPaid;

                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: isPaid ? Colors.green.shade50 : Colors.indigo.shade50,
                              child: Icon(
                                isPaid ? Icons.check : Icons.handshake,
                                color: isPaid ? Colors.green : Colors.indigo,
                                size: 20,
                              ),
                            ),
                            title: Row(
                              children: [
                                Text(loan.partnerName, style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 14)),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isPaid ? Colors.green.shade100 : Colors.amber.shade100,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    isPaid ? 'مسددة بالكامل' : 'جاري السداد',
                                    style: TextStyle(color: isPaid ? Colors.green.shade900 : Colors.amber.shade900, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Text(
                              'التاريخ: ${dateFormat.format(loan.date)} • ${loan.repaymentTypeArabic} (${loan.channelArabic}) ${loan.notes.isNotEmpty ? " • " + loan.notes : ""}',
                              style: const TextStyle(fontSize: 11, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text('إجمالي السلفة: ${loan.totalAmount.toStringAsFixed(0)} ج.م', style: const TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                    Text(
                                      'المتبقي: ${loan.remainingAmount.toStringAsFixed(0)} ج.م',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isPaid ? Colors.green : Colors.redAccent,
                                        fontFamily: 'Cairo',
                                      ),
                                    ),
                                  ],
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                                  onPressed: () async {
                                    final ok = await showDialog<bool>(
                                      context: context,
                                      builder: (c) => Directionality(
                                        textDirection: TextDirection.rtl,
                                        child: AlertDialog(
                                          title: const Text('تأكيد حذف السلفة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                          content: const Text('هل أنت متأكد من حذف سلفة هذا الشريك نهائياً؟', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                          actions: [
                                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف', style: TextStyle(color: Colors.red, fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                          ],
                                        ),
                                      ),
                                    );
                                    if (ok == true) {
                                      await provider.deletePartnerLoan(loan.id);
                                    }
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDarkStat(String title, String val, Color valColor, {bool isHighlight = false, String? subtext}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: isHighlight ? valColor.withOpacity(0.15) : Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: valColor.withOpacity(isHighlight ? 0.6 : 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: isHighlight ? valColor : Colors.white70, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(val, style: TextStyle(color: valColor, fontSize: 14, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
          ),
          if (subtext != null) ...[
            const SizedBox(height: 2),
            Text(subtext, style: const TextStyle(color: Colors.white54, fontSize: 9, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ],
        ],
      ),
    );
  }

  Widget _buildPartnerCard({
    required String name,
    required String roleTitle,
    required String percentage,
    required double baseProfit,
    double adminDeduction = 0.0,
    String? adminDeductionLabel,
    double subsidyAmount = 0.0,
    String? subsidyLabel,
    required double loanDeduction,
    double postponedLoanAmount = 0.0,
    required double netPayout,
    required Color themeColor,
    required IconData icon,
    bool isGuaranteedMinimum = false,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: themeColor.withOpacity(0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: themeColor,
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14, fontFamily: 'Cairo')),
                      Text(roleTitle, style: const TextStyle(color: Colors.white, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(6)),
                  child: Text(percentage, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'Cairo')),
                ),
              ],
            ),
          ),

          // Body
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCardRow('حصة الأرباح الأساسية:', '${baseProfit.toStringAsFixed(0)} ج.م', Colors.black87),

                // Shimaa Subsidy (if applied)
                if (subsidyAmount > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.purple.shade50, borderRadius: BorderRadius.circular(6)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('دعم ضمان الحد الأدنى:', style: TextStyle(fontSize: 10, color: Colors.purple, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                        Text('+ ${subsidyAmount.toStringAsFixed(0)} ج.م', style: const TextStyle(fontSize: 11, color: Colors.purple, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text('تم رفع النصيب إلى 6000 ج.م كحد أدنى مضمون', style: TextStyle(fontSize: 9, color: Colors.purple, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ],

                // Admin deduction from other partners to support Shimaa
                if (adminDeduction > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(6)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('خصم مصاريف ضمان شيماء:', style: TextStyle(fontSize: 10, color: Colors.red, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                        Text('- ${adminDeduction.toStringAsFixed(0)} ج.م', style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                      ],
                    ),
                  ),
                ],

                // Loan deduction
                if (loanDeduction > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(6)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('استقطاع سلف/أقساط هذا الشهر:', style: TextStyle(fontSize: 10, color: Color(0xFFB45309), fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                        Text('- ${loanDeduction.toStringAsFixed(0)} ج.م', style: const TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                      ],
                    ),
                  ),
                ] else if (postponedLoanAmount <= 0) ...[
                  const SizedBox(height: 6),
                  const Text('لا توجد سلف مستقطعة هذا الشهر', style: TextStyle(fontSize: 10, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ],
                if (postponedLoanAmount > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: const Color(0xFFF5F3FF), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFDDD6FE))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('⏭️ مؤجل للشهر القادم (بدون خصم):', style: TextStyle(fontSize: 10, color: Color(0xFF5B21B6), fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                        Text('${postponedLoanAmount.toStringAsFixed(0)} ج.م', style: const TextStyle(fontSize: 11, color: Color(0xFF5B21B6), fontWeight: FontWeight.w900, fontFamily: 'Cairo')),
                      ],
                    ),
                  ),
                ],

                const Divider(height: 16),

                // Net Payout
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('صافي المبلغ المستحق:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo')),
                    Text(
                      '${netPayout.toStringAsFixed(0)} ج.م',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: themeColor, fontFamily: 'Cairo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardRow(String label, String val, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        Text(val, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color, fontFamily: 'Cairo')),
      ],
    );
  }

  String _getMonthName(int month) {
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
    ];
    if (month >= 1 && month <= 12) return months[month - 1];
    return '';
  }
}
