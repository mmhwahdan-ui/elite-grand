import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

enum DeleteServiceDayAction {
  cancel,
  markDayOffRefund,
  deleteWithoutClientRefund,
  removeManualOverrideOnly,
}

String _formatClientBalanceSummary(double balance) {
  final fmt = NumberFormat('#,##0', 'en_US');
  if (balance > 0.5) {
    return 'له ${fmt.format(balance)} ج.م';
  } else if (balance < -0.5) {
    return 'عليه ${fmt.format(balance.abs())} ج.م';
  }
  return 'خالص (0 ج.م)';
}

/// نافذة تأكيد ذكية عند حذف أو إلغاء أي يوم خدمة في النظام
/// تعرض الأثر المالي الفوري (زيادة رصيد العميل + خصم يومية الممرض) وتسأل المستخدم بوضوح قبل التنفيذ.
Future<DeleteServiceDayAction?> showDeleteServiceDayDialog({
  required BuildContext context,
  required AppProvider provider,
  required ClientModel client,
  required DateTime date,
  required double clientPrice,
  required double nursePrice,
  required String nurseName,
  bool isExplicitManualRecord = true,
}) {
  final dateStr = ArabicDateFmt.date.format(date);
  final numFmt = NumberFormat('#,##0', 'en_US');
  final inContract = provider.isDateInClientContractSchedule(client, date);
  final currentBalance = provider.getClientBalance(client);
  final newBalanceAfterRefund = currentBalance + clientPrice;
  final profitDiff = clientPrice - nursePrice;
  final displayNurse = nurseName.trim().isEmpty
      ? (client.nurseAssigned?.trim().isNotEmpty == true ? client.nurseAssigned!.trim() : 'ممرض العقد')
      : nurseName.trim();

  return showDialog<DeleteServiceDayAction>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Container(
          width: 480,
          constraints: const BoxConstraints(maxWidth: 500),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.event_busy_rounded, color: Color(0xFFDC2626), size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'تأكيد إلغاء / حذف يوم الخدمة',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'العميل: ${client.name}  •  يوم: $dateStr',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx, DeleteServiceDayAction.cancel),
                      icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.calculate_rounded, size: 17, color: Color(0xFF15803D)),
                          SizedBox(width: 6),
                          Text(
                            'الأثر المالي الفوري عند إلغاء اليوم (إجازة / لم يُنفذ):',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF166534),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _impactRow(
                        'رصيد ${client.name} سيزيد بمبلغ:',
                        '+${numFmt.format(clientPrice)} ج.م',
                        const Color(0xFF15803D),
                      ),
                      const SizedBox(height: 4),
                      _impactRow(
                        'الرصيد الحالي ← الجديد:',
                        '${_formatClientBalanceSummary(currentBalance)}  ←  ${_formatClientBalanceSummary(newBalanceAfterRefund)}',
                        const Color(0xFF0F766E),
                      ),
                      const SizedBox(height: 4),
                      _impactRow(
                        'خصم من مستحقات ($displayNurse):',
                        '-${numFmt.format(nursePrice)} ج.م',
                        const Color(0xFFB45309),
                      ),
                      const SizedBox(height: 4),
                      _impactRow(
                        'أثر ربح المكتب لهذا اليوم:',
                        '${profitDiff >= 0 ? '-' : '+'}${numFmt.format(profitDiff.abs())} ج.م',
                        const Color(0xFF475569),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  inContract
                      ? 'هذا التاريخ يقع ضمن مدة العقد النشط — اختر الإجراء المطلوب:'
                      : 'هل تريد حذف هذا اليوم نهائياً وزيادة رصيد العميل بمبلغ +${numFmt.format(clientPrice)} ج.م؟',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(ctx, DeleteServiceDayAction.markDayOffRefund),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 1,
                  ),
                  icon: const Icon(Icons.check_circle_rounded, size: 20),
                  label: Text(
                    'نعم، إلغاء اليوم وزيادة رصيد العميل (+${numFmt.format(clientPrice)} ج.م)',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'يُحفظ اليوم كـ «إجازة / ملغي (0 ج)» بحيث لا يعيد النظام احتسابه تلقائياً، ويتعدّل رصيد العميل والممرض والأرباح لحظياً.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10.8,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF64748B),
                  ),
                  textAlign: TextAlign.center,
                ),
                if (provider.isManager) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, DeleteServiceDayAction.deleteWithoutClientRefund),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 1,
                    ),
                    icon: const Icon(Icons.delete_forever_rounded, size: 20),
                    label: const Text(
                      'إلغاء / حذف هذا اليوم (بدون زيادة رصيد العميل — صلاحية أ/ وهدان)',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'يحذف اليوم ويخصمه من الممرض، مع تثبيت رصيد العميل كما هو بالمللي (بدون زيادته وبدون المساس بالخزينة).',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF92400E),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (inContract && isExplicitManualRecord) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pop(ctx, DeleteServiceDayAction.removeManualOverrideOnly),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF475569),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text(
                      'حذف التعديل اليدوي فقط (بدون زيادة الرصيد — يبقى تلقائياً بالعقد)',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, DeleteServiceDayAction.cancel),
                  child: const Text(
                    'تراجع (إلغاء الأمر)',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _impactRow(String label, String value, Color valueColor) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFF334155),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.left,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11.8,
            fontWeight: FontWeight.w900,
            color: valueColor,
          ),
        ),
      ),
    ],
  );
}
