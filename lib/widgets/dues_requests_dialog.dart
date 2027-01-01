import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/dues_request_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

/// 💰 شاشة طلبات مستحقات مقدمي الخدمة + اعتماد الصرف + رادار التسريب الذكي بعد ساعتين
/// تظهر لكل مستخدمي الإدارة (أ/ وهدان • أ/ زيزو • أ/ شيماء) مع صلاحية الصرف لوهدان وزيزو
class DuesRequestsDialog extends StatefulWidget {
  const DuesRequestsDialog({super.key});

  @override
  State<DuesRequestsDialog> createState() => _DuesRequestsDialogState();
}

class _DuesRequestsDialogState extends State<DuesRequestsDialog> {
  final _moneyFmt = NumberFormat('#,##0', 'en_US');
  final _dtFmt = ArabicDateFmt.dateTime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AppProvider>().processScheduledPostPayoutRadars(silent: false);
      }
    });
  }

  String _fmt(double v) => '${_moneyFmt.format(v.round())} ج.م';

  Widget _buildTransferDetailsBox(BuildContext context, DuesRequestModel req) {
    final phoneToCopy = req.effectiveTransferPhone;
    final methodLabel = req.transferMethodArabic;
    final isInsta = req.transferMethod == 'instapay';
    if (phoneToCopy.isEmpty && methodLabel.isEmpty && req.walletOrNotes.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isInsta ? const Color(0xFFEFF6FF) : const Color(0xFFF0FDFA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isInsta ? const Color(0xFF93C5FD) : const Color(0xFF5EEAD4),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (methodLabel.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: isInsta ? const Color(0xFF1D4ED8) : const Color(0xFF0F766E),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'طريقة التحويل المختارة: $methodLabel',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ),
          if (phoneToCopy.isNotEmpty)
            Row(
              children: [
                Icon(Icons.phone_android_rounded, size: 17, color: isInsta ? const Color(0xFF1D4ED8) : const Color(0xFF0F766E)),
                const SizedBox(width: 6),
                const Text(
                  'رقم التحويل:',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SelectableText(
                    phoneToCopy,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: phoneToCopy));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('✅ تم نسخ الرقم ($phoneToCopy) بنجاح — جاهز للصق مباشرة بدون أخطاء', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: const Color(0xFF059669),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isInsta ? const Color(0xFF1D4ED8) : const Color(0xFF0F766E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: const Text('نسخ الرقم', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          if (req.walletOrNotes.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              '📝 ملاحظات إضافية: ${req.walletOrNotes}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final allRequests = List<DuesRequestModel>.from(provider.duesRequests)
      ..sort((a, b) {
        if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
        return b.requestedAt.compareTo(a.requestedAt);
      });
    final pendingCount = allRequests.where((r) => r.isPending).length;
    final canPay = provider.isManager || provider.isAccountant || provider.canEditAnyData;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 780,
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFB45309), Color(0xFFD97706)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                      child: const Icon(Icons.request_quote_rounded, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'طلبات صرف مستحقات التمريض ($pendingCount قيد الانتظار)',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15.5, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          const Text(
                            'مراجعة الحساب التفصيلي + إرسال المستحقات + تشغيل رادار التسريب الذكي بعد ساعتين',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFFEF3C7), fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: allRequests.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline_rounded, size: 58, color: Colors.grey.shade400),
                              const SizedBox(height: 10),
                              const Text(
                                'لا توجد طلبات مستحقات مرسلة من مقدمي الخدمة حتى الآن',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'بمجرد ضغط أي مقدم خدمة على زر «💰 طلب مستحقات» من شاشته سيظهر طلبه وحسابه هنا فوراً مع إشعار لكل الإدارة.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: allRequests.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, idx) {
                          final req = allRequests[idx];
                          final liveRemaining = provider.getNurseElapsedRemainingBalance(req.nurseName);
                          final clientsBreakdown = provider.getCaregiverClientsFinancialBreakdown(req.nurseName);
                          final isPending = req.isPending;
                          final isPaid = req.isPaid;

                          String radarStatusLabel = '';
                          if (isPaid && req.radarEnabled) {
                            if (req.radarActivated) {
                              radarStatusLabel = '🛡️ رادار التسريب مفعّل ونشط الآن ✓';
                            } else if (req.radarScheduledAt != null) {
                              final diffMins = req.radarScheduledAt!.difference(DateTime.now()).inMinutes;
                              radarStatusLabel = diffMins > 0
                                  ? '⏳ رادار التسريب سيعمل أوتوماتيك بعد $diffMins دقيقة (${DateFormat('hh:mm a').format(req.radarScheduledAt!)})'
                                  : '🛡️ جاهز لتفعيل رادار التسريب الآن';
                            }
                          } else if (isPaid && !req.radarEnabled) {
                            radarStatusLabel = '✅ صرف مستحقات (مستمر بالخدمة — الرادار غير مفعّل)';
                          }

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isPending ? const Color(0xFFFFFBEB) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isPending
                                    ? const Color(0xFFF59E0B)
                                    : (isPaid ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5)),
                                width: isPending ? 1.8 : 1.1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top Row: Nurse Name + Status Pill
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor: isPending ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                                      child: Icon(
                                        Icons.person_rounded,
                                        color: isPending ? const Color(0xFFB45309) : const Color(0xFF047857),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            req.nurseName,
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                          ),
                                          Text(
                                            'تاريخ الطلب: ${_dtFmt.format(req.requestedAt)}${req.clientName.isNotEmpty ? " • الحالة: ${req.clientName}" : ""}',
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isPending
                                            ? const Color(0xFFD97706)
                                            : (isPaid ? const Color(0xFF059669) : const Color(0xFFDC2626)),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        isPending ? '⏳ قيد الانتظار' : (isPaid ? '✅ تم الصرف' : '❌ مرفوض'),
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),

                                // Account Summary Box
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 4,
                                        children: [
                                          Text('المبلغ المطلوب: ${_fmt(req.requestedAmount)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFFB45309))),
                                          Text('• الرصيد الحي الآن: ${liveRemaining > 0.5 ? "له ${_fmt(liveRemaining)}" : (liveRemaining < -0.5 ? "عليه ${_fmt(liveRemaining.abs())}" : "خالص 0 ج")}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0F766E))),
                                          Text('• أيام: ${req.daysCount}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                                          if (req.advancesAmount > 0)
                                            Text('• سلف: ${_fmt(req.advancesAmount)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
                                        ],
                                      ),
                                      if (clientsBreakdown.isNotEmpty) ...[
                                        const Divider(height: 12),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: clientsBreakdown.map((cb) {
                                            return Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF0FDFA),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: const Color(0xFF5EEAD4)),
                                              ),
                                              child: Text(
                                                '👤 ${cb['clientName']}: ${cb['daysCount']} يوم • أجر ${(cb['earned'] as double).toStringAsFixed(0)} ج',
                                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                      _buildTransferDetailsBox(context, req),
                                    ],
                                  ),
                                ),

                                if (radarStatusLabel.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: req.radarEnabled ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: req.radarEnabled ? const Color(0xFFFCA5A5) : const Color(0xFF86EFAC)),
                                    ),
                                    child: Text(
                                      radarStatusLabel,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                        color: req.radarEnabled ? const Color(0xFFB91C1C) : const Color(0xFF166534),
                                      ),
                                    ),
                                  ),
                                ],

                                // Action Buttons for Pending Requests (Wahdan & Zezo)
                                if (isPending && canPay) ...[
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          onPressed: () => _openApproveSheet(context, provider, req, liveRemaining),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFF059669),
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(vertical: 10),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                          icon: const Icon(Icons.send_rounded, size: 17),
                                          label: const Text('💸 اعتماد وإرسال المستحقات', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton.icon(
                                        onPressed: () => _rejectRequest(context, provider, req),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(0xFFDC2626),
                                          side: const BorderSide(color: Color(0xFFFCA5A5)),
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                        icon: const Icon(Icons.close_rounded, size: 16),
                                        label: const Text('رفض', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ),
                                ] else if (isPending && !canPay) ...[
                                  const SizedBox(height: 8),
                                  const Text(
                                    '🔔 تم إشعار الحسابات (أ/ زيزو و أ/ وهدان) لمراجعة واعتماد الصرف.',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                  ),
                                ],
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

  void _openApproveSheet(BuildContext context, AppProvider provider, DuesRequestModel req, double liveRemaining) {
    final defaultAmt = liveRemaining > 0 ? liveRemaining : req.requestedAmount;
    final amtCtrl = TextEditingController(text: defaultAmt.toStringAsFixed(0));
    final notesCtrl = TextEditingController();
    String channel = req.transferMethod == 'wallet' ? 'wallet' : 'bank';
    // التشغيل الذكي: مفعّل أوتوماتيك لو الممرض منتهي/مُبدَّل، وموقوف أوتوماتيك لو لسه مستمر في الحالة — وقابل للتبديل بضغطة!
    final bool smartDefaultRadar = provider.shouldDefaultEnablePostPayoutRadar(req.nurseName, req.clientId);
    bool enableTwoHourRadar = smartDefaultRadar;
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              '💸 اعتماد وإرسال مستحقات: ${req.nurseName}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTransferDetailsBox(context, req),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amtCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ المراد صرفه الآن (ج.م)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: channel,
                    decoration: const InputDecoration(labelText: 'طريقة / خزينة الصرف', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 بنك / إنستاباي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 خزينة نقدية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setDlgState(() => channel = v ?? 'bank'),
                  ),
                  const SizedBox(height: 12),
                  // Smart 2-Hour Post-Payout Leakage Radar Switch
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: enableTwoHourRadar ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: enableTwoHourRadar ? const Color(0xFFF87171) : const Color(0xFF86EFAC),
                        width: 1.4,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Switch(
                              value: enableTwoHourRadar,
                              activeColor: const Color(0xFFDC2626),
                              onChanged: (v) => setDlgState(() => enableTwoHourRadar = v),
                            ),
                            const SizedBox(width: 4),
                            const Expanded(
                              child: Text(
                                '🛡️ تشغيل رادار تسريب الحالات أوتوماتيك بعد ساعتين من الصرف',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          smartDefaultRadar
                              ? 'التشغيل الذكي: مفعّل تلقائياً ✓ لأن مقدم الخدمة أنهى/تبدّل من الحالة — سيشتغل الرادار بعد ساعتين للتأكد من مغادرته مقر العميل.'
                              : 'التشغيل الذكي: موقوف تلقائياً لأن مقدم الخدمة ما زال مقيماً ومستمراً في الحالة (قبض دوري) — يمكنك تشغيله بضغطة واحدة إذا كان سيغادر الحالة الآن.',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: enableTwoHourRadar ? const Color(0xFF991B1B) : const Color(0xFF166534),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات الصرف / رقم المرجع (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        final parsed = double.tryParse(amtCtrl.text.trim()) ?? 0.0;
                        if (parsed <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('يرجى إدخال مبلغ صحيح أكبر من صفر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                          );
                          return;
                        }
                        setDlgState(() => saving = true);
                        await provider.approveAndSendDuesRequest(
                          requestId: req.id,
                          amount: parsed,
                          paymentChannel: channel,
                          enableTwoHourRadar: enableTwoHourRadar,
                          notes: notesCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                enableTwoHourRadar
                                    ? 'تم إرسال المستحقات (${parsed.toStringAsFixed(0)} ج) وجدولة رادار التسريب بعد ساعتين ✓'
                                    : 'تم إرسال المستحقات (${parsed.toStringAsFixed(0)} ج) بنجاح ✓',
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        }
                      },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                icon: const Icon(Icons.check_circle_rounded, size: 17),
                label: const Text('تأكيد وإرسال المستحقات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _rejectRequest(BuildContext context, AppProvider provider, DuesRequestModel req) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('رفض طلب ${req.nurseName}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          content: TextField(
            controller: reasonCtrl,
            decoration: const InputDecoration(labelText: 'سبب الرفض أو الملاحظة (اختياري)', border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo'))),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              child: const Text('تأكيد الرفض', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await provider.rejectDuesRequest(req.id, reason: reasonCtrl.text.trim());
    }
  }
}
