import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import 'quick_excel_transaction_dialog.dart';
import '../utils/arabic_date_format.dart';

class EstablishmentDebtDialog extends StatelessWidget {
  const EstablishmentDebtDialog({super.key});

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج.م';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final ledger = provider.establishmentDebt;
    final mq = MediaQuery.of(context);
    final isMobile = mq.size.width < 600;
    final dateFmt = ArabicDateFmt.date;
    final canEdit = provider.canEditAnyData || provider.isAccountant || provider.isManager;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 700, maxHeight: mq.size.height * 0.88),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF1E3A8A)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.account_balance_rounded, color: Colors.amberAccent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'مديونية مصاريف التأسيس 🏛️',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          Text(
                            'الدائن: ${ledger.creditorName} • الدفعات المسجلة (من التوزيع) تُخصم تلقائياً يوم 23',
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
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    // Summary Cards for Shimaa, Zezo & Total
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _partnerDebtCard(
                          name: 'أ/ شيماء',
                          principal: ledger.principalFor('shimaa') + ledger.additionsFor('shimaa'),
                          paid: ledger.paidFor('shimaa'),
                          remaining: ledger.remainingFor('shimaa'),
                          ratio: ledger.paidRatioFor('shimaa'),
                          color: const Color(0xFF7C3AED),
                          width: isMobile ? double.infinity : 210,
                        ),
                        _partnerDebtCard(
                          name: 'أ/ محمد عبدالعزيز',
                          principal: ledger.principalFor('zezo') + ledger.additionsFor('zezo'),
                          paid: ledger.paidFor('zezo'),
                          remaining: ledger.remainingFor('zezo'),
                          ratio: ledger.paidRatioFor('zezo'),
                          color: const Color(0xFF0F766E),
                          width: isMobile ? double.infinity : 210,
                        ),
                        _partnerDebtCard(
                          name: 'إجمالي المديونية',
                          principal: ledger.totalPrincipal + ledger.totalAdditions,
                          paid: ledger.totalPaid,
                          remaining: ledger.totalRemaining,
                          ratio: (ledger.totalPrincipal + ledger.totalAdditions) > 0
                              ? ledger.totalPaid / (ledger.totalPrincipal + ledger.totalAdditions)
                              : 0.0,
                          color: const Color(0xFF0A2540),
                          width: isMobile ? double.infinity : 210,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (canEdit)
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => const QuickExcelTransactionDialog(initialType: 'establishment_debt'),
                            );
                          },
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text('تسجيل دفعة سداد / إضافة جديدة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0A2540),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),

                    const Text(
                      'سجل دفعات السداد والحركات:',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 8),

                    if (ledger.transactions.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: Text('لا توجد حركات مسجلة بعد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      )
                    else
                      ...ledger.transactions.map((tx) {
                        final isPayment = tx.type == 'payment';
                        final accent = isPayment ? const Color(0xFF059669) : const Color(0xFFDC2626);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 17,
                                backgroundColor: accent.withValues(alpha: 0.12),
                                child: Icon(isPayment ? Icons.check_rounded : Icons.add_rounded, color: accent, size: 18),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${tx.partnerName} — ${tx.typeArabic}${tx.monthLabel.isNotEmpty ? " (أرباح ${tx.monthLabel})" : ""}',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w800),
                                    ),
                                    Text(
                                      '📅 ${dateFmt.format(tx.date)} • ${tx.methodArabic}${tx.notes.isNotEmpty ? " • ${tx.notes}" : ""}',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${isPayment ? "-" : "+"}${_fmtMoney(tx.amount)}',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: accent),
                              ),
                              if (canEdit)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 18),
                                  tooltip: 'حذف الدفعة',
                                  onPressed: () => provider.deleteEstablishmentDebtTransaction(tx.id),
                                ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _partnerDebtCard({
    required String name,
    required double principal,
    required double paid,
    required double remaining,
    required double ratio,
    required Color color,
    required double width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(name, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
                child: Text('${(ratio * 100).toStringAsFixed(1)}%', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w800, color: color)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('المتبقي: ${_fmtMoney(remaining)}', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: color)),
          Text('الأصل: ${_fmtMoney(principal)} • المسدد: ${_fmtMoney(paid)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: color.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }
}
