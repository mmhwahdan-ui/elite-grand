import '../widgets/manual_adjust_caregiver_balance_dialog.dart';
import '../widgets/swap_caregiver_dialog.dart';
import 'caregivers_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../models/client_model.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../services/export_service.dart';
import '../services/pdf_print_service.dart';
import '../services/whatsapp_service.dart';
import '../widgets/edit_service_day_dialog.dart';
import '../widgets/add_edit_caregiver_dialog.dart';
import '../widgets/searchable_entity_picker.dart';
import '../services/location_service.dart';
import 'nurse_portal_screen.dart';
import 'weekly_monthly_settlement_screen.dart';
import '../utils/arabic_date_format.dart';

class NurseAccountsScreen extends StatefulWidget {
  const NurseAccountsScreen({super.key});

  @override
  State<NurseAccountsScreen> createState() => _NurseAccountsScreenState();
}

class _NurseAccountsScreenState extends State<NurseAccountsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showCancelNurseAccountDialog(
    BuildContext context,
    AppProvider provider,
    String nurseName,
    CaregiverModel? caregiver,
  ) {
    bool refundToTreasury = true; // default: return money to treasury/bank
    bool resetOpeningBalance = caregiver != null && caregiver.openingBalance != 0.0;
    bool unassignFromClients = true;
    bool isProcessing = false;

    final earned = provider.getNurseTotalEarned(nurseName);
    final advances = provider.getNurseTotalAdvances(nurseName);
    final payouts = provider.getNurseTotalPayouts(nurseName);
    final totalDisbursed = advances + payouts;
    final remaining = provider.getNurseRemainingBalance(nurseName);
    final days = provider.getNurseDaysCount(nurseName);

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(8)),
                  child: const Icon(Icons.delete_sweep_rounded, color: Colors.red, size: 24),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'إلغاء حساب وسلف مقدم الخدمة: $nurseName',
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Financial summary banner
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('أيام العمل المسجلة: $days يوم', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                              Text('إجمالي الأجر المستحق: ${earned.toStringAsFixed(0)} ج.م', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal)),
                            ],
                          ),
                          const Divider(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('المنصرف الفعلي من الخزينة: ${totalDisbursed.toStringAsFixed(0)} ج.م', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
                              Text('صافي الرصيد المتبقي: ${remaining.toStringAsFixed(0)} ج.م', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: remaining >= 0 ? Colors.green.shade800 : Colors.red.shade800)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      'مصير المبالغ المنصرفة في رصيد الخزينة / الحساب البنكي:',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 8),

                    // Radio 1: Refund to Treasury
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setDialogState(() => refundToTreasury = true),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: refundToTreasury ? Colors.green.shade50 : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: refundToTreasury ? Colors.green.shade600 : Colors.grey.shade300,
                            width: refundToTreasury ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Radio<bool>(
                              value: true,
                              groupValue: refundToTreasury,
                              activeColor: Colors.green.shade700,
                              onChanged: (val) => setDialogState(() => refundToTreasury = val ?? true),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'رد المبالغ المنصرفة إلى رصيد الخزينة / الحساب البنكي (${totalDisbursed.toStringAsFixed(0)} ج.م)',
                                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.green.shade900),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'يقوم النظام بحذف قيود المصروفات المترتبة على سلف ودفعات هذا الممرض، فتعود المبالغ المنصرفة تلقائياً إلى رصيد الخزينة/البنك كسيولة متاحة.',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Radio 2: Keep Treasury deduction
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setDialogState(() => refundToTreasury = false),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: !refundToTreasury ? Colors.amber.shade50 : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: !refundToTreasury ? Colors.amber.shade800 : Colors.grey.shade300,
                            width: !refundToTreasury ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Radio<bool>(
                              value: false,
                              groupValue: refundToTreasury,
                              activeColor: Colors.amber.shade900,
                              onChanged: (val) => setDialogState(() => refundToTreasury = val ?? false),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'عدم رد المبالغ إلى الخزينة (إبقاء الخصم في الخزينة كمصروف فعلي)',
                                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.amber.shade900),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'تبقى المصروفات مقيدة في الخزينة والبنك لأنها صُرفت بالفعل في الواقع ولا يمكن استردادها، ويتم فقط تصفير وإلغاء حساب الممرض وسجلاته من كشف التمريض.',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Checkbox: reset opening balance
                    if (caregiver != null && caregiver.openingBalance != 0.0)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          'تصفير الرصيد الافتتاحي لمقدم الخدمة (${caregiver.openingBalance.toStringAsFixed(0)} ج.م)',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text('إلغاء أي مستحقات سابقة أو مديونيات افتتاحية مرحلة عليه', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                        value: resetOpeningBalance,
                        activeColor: Colors.red,
                        onChanged: (v) => setDialogState(() => resetOpeningBalance = v ?? false),
                      ),

                    // Checkbox: unassign from clients
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'فك ارتباط مقدم الخدمة بالحالات المعين بها حالياً',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text('إلغاء إسناد الممرض من بطاقات العملاء ليتسنى إسناد ممرض بديل', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                      value: unassignFromClients,
                      activeColor: Colors.red,
                      onChanged: (v) => setDialogState(() => unassignFromClients = v ?? false),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isProcessing ? null : () => Navigator.pop(dialogCtx),
                child: const Text('إلغاء التراجع', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                onPressed: isProcessing
                    ? null
                    : () async {
                        setDialogState(() => isProcessing = true);
                        await provider.cancelNurseAccount(
                          nurseName: nurseName,
                          refundToTreasury: refundToTreasury,
                          resetOpeningBalance: resetOpeningBalance,
                          unassignFromClients: unassignFromClients,
                        );
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        if (context.mounted) Navigator.pop(context); // close details dialog
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'تم إلغاء حسابات مقدم الخدمة ($nurseName) بنجاح • ' +
                                  (refundToTreasury
                                      ? 'تم رد ${totalDisbursed.toStringAsFixed(0)} ج.م إلى رصيد الخزينة/البنك'
                                      : 'تم الإبقاء على الخصم في الخزينة دون رد'),
                              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                            backgroundColor: Colors.teal.shade800,
                          ),
                        );
                      },
                icon: isProcessing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.delete_sweep, size: 18),
                label: const Text('تأكيد إلغاء الحساب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddTransactionDialog(BuildContext context, {String? defaultNurseName, String defaultType = 'advance'}) {
    final provider = context.read<AppProvider>();

    // STRICT: Never auto-select the first nurse! Start empty unless explicitly pre-passed.
    String selectedNurse = (defaultNurseName ?? '').trim();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String transType = defaultType; // 'advance' or 'payout'
    String paymentChannel = 'bank'; // الخزنة التلقائية الحساب البنكي
    DateTime selectedDate = DateTime.now();
    bool nurseErr = false;
    bool clientErr = false;

    // Auto-detect linked client ONLY when defaultNurseName was explicitly passed and has an active client
    String? selectedClientId;
    String? selectedClientName;
    if (selectedNurse.isNotEmpty) {
      final activeCaseName = provider.getCaregiverCurrentCase(selectedNurse);
      if (activeCaseName != null) {
        final matchedCl = provider.clients.where((c) => c.name.trim() == activeCaseName.trim()).firstOrNull;
        if (matchedCl != null) {
          selectedClientId = matchedCl.id;
          selectedClientName = matchedCl.name;
        }
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Row(
              children: [
                Icon(
                  transType == 'advance' ? Icons.handshake_outlined : Icons.payments_outlined,
                  color: transType == 'advance' ? Colors.amber.shade800 : AppTheme.accent,
                ),
                const SizedBox(width: 8),
                Text(
                  transType == 'advance' ? 'تسجيل سلفة ممرض' : 'صرف مستحقات وأجر ممرض',
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Type Selector
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('سلفة تمريض', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          selected: transType == 'advance',
                          selectedColor: Colors.amber.shade200,
                          onSelected: (val) {
                            if (val) setDialogState(() => transType = 'advance');
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('صرف أجر / مستحقات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          selected: transType == 'payout',
                          selectedColor: Colors.teal.shade200,
                          onSelected: (val) {
                            if (val) setDialogState(() => transType = 'payout');
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Nurse selection (searchable by Name / Phone / National ID / Code — MANDATORY!)
                  SearchableCaregiverPickerField(
                    selectedNurseName: selectedNurse.isEmpty ? null : selectedNurse,
                    labelText: 'اسم الممرض / الممرضة * (إجباري)',
                    hintText: 'اضغط للبحث بالاسم أو رقم التليفون أو الرقم القومي...',
                    isRequired: true,
                    showError: nurseErr,
                    onSelected: (val) {
                      setDialogState(() {
                        selectedNurse = (val ?? '').trim();
                        nurseErr = false;
                        if (selectedNurse.isNotEmpty && selectedClientId == null) {
                          final activeCaseName = provider.getCaregiverCurrentCase(selectedNurse);
                          if (activeCaseName != null) {
                            final matchedCl = provider.clients.where((c) => c.name.trim() == activeCaseName.trim()).firstOrNull;
                            if (matchedCl != null) {
                              selectedClientId = matchedCl.id;
                              selectedClientName = matchedCl.name;
                              clientErr = false;
                            }
                          }
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),

                  // Registered Client Selection (searchable by Name / Phone / Nurse — MANDATORY!)
                  SearchableClientPickerField(
                    selectedClientId: selectedClientId,
                    customClients: provider.clients,
                    labelText: 'العميل / الحالة المرتبطة بالمعاملة * (إجباري)',
                    hintText: 'اضغط للبحث باسم العميل أو رقم التليفون...',
                    isRequired: true,
                    showError: clientErr,
                    onSelected: (val) {
                      setDialogState(() {
                        selectedClientId = val;
                        clientErr = false;
                        if (val != null) {
                          final match = provider.clients.where((c) => c.id == val).firstOrNull;
                          selectedClientName = match?.name;
                        } else {
                          selectedClientName = null;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),

                  // Amount
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ (جنيه مصري)',
                      suffixText: 'ج.م',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.attach_money),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Payment Channel
                  const Text('طريقة الصرف من الخزينة:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: paymentChannel,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 حساب بنكي (تحويل)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية (فودافون كاش / إنستاباي)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 خزينة نقدية (كاش المقر / عهدة)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setDialogState(() => paymentChannel = v ?? 'bank'),
                  ),
                  const SizedBox(height: 12),

                  // Date
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today, color: AppTheme.primary),
                    title: Text(
                      'التاريخ: ${ArabicDateFmt.date.format(selectedDate)}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    trailing: TextButton(
                      child: const Text('تغيير', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDate = picked);
                        }
                      },
                    ),
                  ),

                  // Notes
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات وتفاصيل السلفة أو الأجر',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.note_alt_outlined),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
            IconButton(
              icon: const Icon(Icons.badge_outlined),
              tooltip: 'قاعدة بيانات وسجل مقدمي الخدمة',
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const CaregiversScreen()));
              },
            ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                onPressed: () async {
                  final nurse = selectedNurse.trim();
                  final amount = double.tryParse(amountCtrl.text.trim()) ?? 0.0;

                  if (nurse.isEmpty || selectedClientId == null) {
                    setDialogState(() {
                      nurseErr = nurse.isEmpty;
                      clientErr = selectedClientId == null;
                    });
                    final missing = [
                      if (nurse.isEmpty) 'اسم الممرض',
                      if (selectedClientId == null) 'اسم العميل / الحالة',
                    ].join(' و ');
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('⛔ تم رفض المعاملة: يجب تحديد $missing أولاً!', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: const Color(0xFFDC2626),
                      ),
                    );
                    return;
                  }
                  if (amount <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('يرجى كتابة مبلغ صحيح أكبر من الصفر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    );
                    return;
                  }

                  final dupTx = provider.findDuplicateSameDayNurseTx(
                    nurseName: nurse,
                    amount: amount,
                    date: selectedDate,
                    type: transType,
                  );
                  if (dupTx != null) {
                    final proceed = await showDialog<bool>(
                      context: ctx,
                      builder: (c) => Directionality(
                        textDirection: TextDirection.rtl,
                        child: AlertDialog(
                          title: const Row(
                            children: [
                              Icon(Icons.warning_amber_rounded, color: Colors.orange),
                              SizedBox(width: 8),
                              Expanded(child: Text('تنبيه: احتمال صرف/سلفة مكررة في نفس اليوم!', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900))),
                            ],
                          ),
                          content: Text(
                            'تم تسجيل نفس المبلغ (${dupTx.amount.toStringAsFixed(0)} ج.م) للممرض "$nurse" في نفس التاريخ (${ArabicDateFmt.date.format(selectedDate)}) بالفعل!\nهل أنت متأكد أنها حركة جديدة وليست تكراراً بالخطأ؟',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('تراجع (منع التكرار)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white),
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('نعم، سجلها كحركة جديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (proceed != true) return;
                  }

                  await provider.recordNurseTransaction(
                    nurseName: nurse,
                    amount: amount,
                    date: selectedDate,
                    type: transType,
                    paymentChannel: paymentChannel,
                    notes: notesCtrl.text.trim(),
                    clientId: selectedClientId,
                    clientName: selectedClientName,
                  );

                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          transType == 'advance' ? 'تم تسجيل سلفة الممرض بنجاح' : 'تم تسجيل صرف الأجر والمستحقات بنجاح',
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                        backgroundColor: AppTheme.accent,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                child: const Text('حفظ وتسجيل', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showNurseDetailsDialog(BuildContext context, String nurseName) {
    showDialog(
      context: context,
      builder: (ctx) => Consumer<AppProvider>(
        builder: (context, provider, _) {
          final days = provider.getNurseDaysCount(nurseName);
          final earned = provider.getNurseTotalEarned(nurseName);
          final advances = provider.getNurseTotalAdvances(nurseName);
          final payouts = provider.getNurseTotalPayouts(nurseName);
          final totalReceived = provider.getNurseTotalReceived(nurseName);
          final remaining = provider.getNurseRemainingBalance(nurseName);

          final shifts = provider.getNurseShifts(nurseName);
          final transactions = provider.getNurseTransactions(nurseName);

          final dateFormat = ArabicDateFmt.date;
          final caregiver = provider.findCaregiverByName(nurseName);

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Container(
                width: 720,
                constraints: const BoxConstraints(maxHeight: 740),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: AppTheme.primary.withOpacity(0.1),
                              radius: 22,
                              child: const Icon(Icons.person, color: AppTheme.primary, size: 26),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      nurseName,
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                                    ),
                                    if (caregiver != null) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.shade50,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: Colors.blue.shade200),
                                        ),
                                        child: Text(
                                          caregiver.code,
                                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  caregiver != null && caregiver.phone.isNotEmpty
                                      ? 'تليفون: ${caregiver.phone}${caregiver.currentClientName != null ? " • الحالة المكلف بها: " + caregiver.currentClientName! : ""}'
                                      : 'كشف حساب تفصيلي - ورديات وسلف ومستحقات',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                                if (caregiver != null && caregiver.hasLocation) ...[
                                  const SizedBox(height: 4),
                                  InkWell(
                                    onTap: () => LocationService.openMapUrl(caregiver.locationMapsUrl!),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.green.shade300),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.location_on, size: 12, color: Colors.green),
                                          const SizedBox(width: 4),
                                          Text(
                                            'آخر موقع GPS مباشر 📍 (' + (caregiver.lastLocationUpdate != null ? ArabicDateFmt.dateTime.format(caregiver.lastLocationUpdate!) : '') + ')',
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.green, fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(Icons.open_in_new, size: 10, color: Colors.green),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            if (caregiver != null)
                              ElevatedButton.icon(
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await provider.loginAsCaregiver(caregiver);
                                  if (context.mounted) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const NursePortalScreen()),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.remove_red_eye_rounded, size: 14),
                                label: const Text('معاينة 👁️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF6366F1),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            const SizedBox(width: 4),
                            ElevatedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => AddEditCaregiverDialog(
                                    caregiver: caregiver,
                                    initialName: nurseName,
                                    initialClientName: caregiver?.currentClientName ?? provider.getCaregiverCurrentCase(nurseName),
                                  ),
                                );
                              },
                              icon: Icon(caregiver == null || caregiver.code.isEmpty ? Icons.badge_outlined : Icons.edit_note, size: 14),
                              label: Text(
                                caregiver == null || caregiver.code.isEmpty ? 'تكويد مقدم الخدمة ✍️' : 'تعديل البيانات 📝',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: caregiver == null || caregiver.code.isEmpty ? Colors.amber.shade800 : Colors.teal.shade700,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Financial summary cards
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          _buildSummaryBox('أيام العمل', '$days يوم', Icons.event, Colors.blue),
                          const SizedBox(width: 8),
                          _buildSummaryBox('إجمالي الأجر', '${earned.toStringAsFixed(0)} ج.م', Icons.attach_money, Colors.teal),
                          const SizedBox(width: 8),
                          _buildSummaryBox('السلف المأخوذة', '${advances.toStringAsFixed(0)} ج.م', Icons.handshake, Colors.amber.shade900),
                          const SizedBox(width: 8),
                          _buildSummaryBox('الدفعات المنصرفة', '${payouts.toStringAsFixed(0)} ج.م', Icons.done_all, Colors.purple),
                          const SizedBox(width: 8),
                          _buildSummaryBox(
                            remaining > 0.01
                                ? 'له طرف الشركة'
                                : (remaining < -0.01 ? 'عليه للشركة (سلف)' : 'حسابه خالص'),
                            remaining.abs() < 0.01 ? '0 ج.م' : '${remaining.abs().toStringAsFixed(0)} ج.م',
                            remaining > 0.01
                                ? Icons.account_balance_wallet
                                : (remaining < -0.01 ? Icons.warning_amber : Icons.check_circle_outline),
                            remaining > 0.01
                                ? Colors.amber.shade900
                                : (remaining < -0.01 ? Colors.red.shade700 : Colors.green.shade700),
                            isHighlighted: true,
                          ),
                        ],
                      ),
                    ),
                    if (caregiver != null && caregiver.openingBalance != 0.0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: caregiver.openingBalance > 0 ? const Color(0xFFF0FDF4) : Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: caregiver.openingBalance > 0 ? Colors.green.shade300 : Colors.red.shade300,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              caregiver.openingBalance > 0 ? Icons.history_edu : Icons.receipt_long,
                              color: caregiver.openingBalance > 0 ? Colors.green.shade700 : Colors.red.shade700,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    caregiver.openingBalance > 0
                                        ? 'مستحقات سابقة مثبتة (خدمة قديمة): ${caregiver.openingBalance.toStringAsFixed(0)} ج.م'
                                        : 'مديونية / سلفة سابقة مرحلة على الممرض: ${caregiver.openingBalance.abs().toStringAsFixed(0)} ج.م',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: caregiver.openingBalance > 0 ? Colors.green.shade900 : Colors.red.shade900,
                                    ),
                                  ),
                                  if (caregiver.currentClientName != null && caregiver.currentClientName!.isNotEmpty)
                                    Text(
                                      'عن الخدمة المنفذة للحالة: ${caregiver.currentClientName!}',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.bold),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Live Shift Status: Elapsed Days vs End of Week
                    Builder(
                      builder: (context) {
                        final now = DateTime.now();
                        final todayNorm = DateTime(now.year, now.month, now.day);
                        final allNurseShifts = provider.getNurseShifts(nurseName);
                        final elapsedShifts = allNurseShifts.where((s) {
                          final d = DateTime(s.date.year, s.date.month, s.date.day);
                          return !d.isAfter(todayNorm);
                        }).toList();

                        final activeClient = provider.clients.where((c) => provider.isNurseNameMatch(c.nurseAssigned, nurseName) && c.status == 'active').firstOrNull
                            ?? (caregiver?.currentClientName != null ? provider.clients.where((c) => c.name == caregiver!.currentClientName).firstOrNull : null)
                            ?? (elapsedShifts.isNotEmpty ? provider.clients.where((c) => c.id == elapsedShifts.first.clientId).firstOrNull : null);

                        final elapsedCount = elapsedShifts.length;
                        final totalWeekCount = allNurseShifts.length;
                        final elapsedEarned = provider.getNurseElapsedEarned(nurseName);
                        final elapsedRemaining = provider.getNurseElapsedRemainingBalance(nurseName);

                        final clientElapsedBal = activeClient != null ? provider.getClientElapsedBalance(activeClient) : 0.0;
                        final clientFullBal = activeClient != null ? provider.getClientBalance(activeClient) : 0.0;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.indigo.shade50.withOpacity(0.6), const Color(0xFFF8FAFC)],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.indigo.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(color: Colors.indigo.shade100, shape: BoxShape.circle),
                                    child: const Icon(Icons.timelapse, color: Colors.indigo, size: 18),
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'موقف الخدمة الجارية: الأيام المنقضية حتى اليوم vs نهاية الأسبوع ⏱️',
                                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Colors.indigo),
                                    ),
                                  ),
                                  if (activeClient != null)
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        showDialog(
                                          context: context,
                                          builder: (_) => SwapCaregiverDialog(client: activeClient, oldNurseName: nurseName),
                                        );
                                      },
                                      icon: const Icon(Icons.swap_horiz, size: 14),
                                      label: const Text('تبديل مقدم الخدمة 🔄', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.amber.shade900,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        minimumSize: const Size(0, 30),
                                      ),
                                    ),
                                ],
                              ),
                              if (activeClient != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'الحالة المكلف بها حالياً: ' + activeClient.name + ' (سعر العميل: ' + activeClient.dailyPrice.toStringAsFixed(0) + ' ج.م | يومية الممرض: ' + activeClient.nurseDailyPrice.toStringAsFixed(0) + ' ج.م)',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.indigo.shade900, fontWeight: FontWeight.bold),
                                ),
                              ],
                              const Divider(height: 16),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // 1. Elapsed Days Box
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.indigo.shade100),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text('الأيام المنقضية حتى تاريخه:', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.indigo)),
                                              Text(elapsedCount.toString() + ' يوم', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text('أجر الممرض عن المنقضي: ' + elapsedEarned.toStringAsFixed(0) + ' ج.م', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                                          Text(
                                            elapsedRemaining > 0.01
                                                ? 'له طرف الشركة الآن: ' + elapsedRemaining.toStringAsFixed(0) + ' ج.م'
                                                : (elapsedRemaining < -0.01
                                                    ? 'عليه سلفة للشركة الآن: ' + elapsedRemaining.abs().toStringAsFixed(0) + ' ج.م'
                                                    : 'حسابه خالص الآن (0 ج.م)'),
                                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: elapsedRemaining > 0.01 ? Colors.amber.shade900 : (elapsedRemaining < -0.01 ? Colors.red.shade800 : Colors.green.shade800)),
                                          ),
                                          if (activeClient != null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              clientElapsedBal < -0.01
                                                  ? 'العميل عليه للشركة حتى تاريخه: ' + clientElapsedBal.abs().toStringAsFixed(0) + ' ج.م'
                                                  : (clientElapsedBal > 0.01
                                                      ? 'العميل له رصيد مقدم: ' + clientElapsedBal.toStringAsFixed(0) + ' ج.م'
                                                      : 'حساب العميل خالص (0 ج.م)'),
                                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: clientElapsedBal < -0.01 ? Colors.red.shade700 : Colors.teal.shade800),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  // 2. Full Week Projection Box
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.teal.shade100),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text('حساب نهاية الأسبوع (إجمالي):', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.teal)),
                                              Text(totalWeekCount.toString() + ' يوم', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text('إجمالي أجر الممرض للأسبوع: ' + earned.toStringAsFixed(0) + ' ج.م', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                                          Text(
                                            remaining > 0.01
                                                ? 'له بنهاية الأسبوع: ' + remaining.toStringAsFixed(0) + ' ج.م'
                                                : (remaining < -0.01
                                                    ? 'عليه سلف بنهاية الأسبوع: ' + remaining.abs().toStringAsFixed(0) + ' ج.م'
                                                    : 'حسابه خالص بنهاية الأسبوع (0 ج.م)'),
                                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: remaining > 0.01 ? Colors.amber.shade900 : (remaining < -0.01 ? Colors.red.shade800 : Colors.teal.shade800)),
                                          ),
                                          if (activeClient != null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              clientFullBal < -0.01
                                                  ? 'العميل عليه بنهاية الأسبوع: ' + clientFullBal.abs().toStringAsFixed(0) + ' ج.م'
                                                  : (clientFullBal > 0.01
                                                      ? 'العميل له مقدم بنهاية الأسبوع: ' + clientFullBal.toStringAsFixed(0) + ' ج.م'
                                                      : 'حساب العميل خالص (0 ج.م)'),
                                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: clientFullBal < -0.01 ? Colors.red.shade700 : Colors.teal.shade800),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    // Actions bar (Wrap so buttons stay neatly inside dialog bounds on all screens)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => ManualAdjustCaregiverBalanceDialog(nurseName: nurseName, caregiver: caregiver),
                            );
                          },
                          icon: const Icon(Icons.scale, size: 15),
                          label: const Text('ضبط الحساب يدوياً ⚖️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal.shade800,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () {
                            _showAddTransactionDialog(context, defaultNurseName: nurseName, defaultType: 'advance');
                          },
                          icon: const Icon(Icons.add, size: 15),
                          label: const Text('تسجيل سلفة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.amber.shade800,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () {
                            _showAddTransactionDialog(context, defaultNurseName: nurseName, defaultType: 'payout');
                          },
                          icon: const Icon(Icons.payments, size: 15),
                          label: const Text('صرف دفعة مستحقات', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _showCancelNurseAccountDialog(context, provider, nurseName, caregiver),
                          icon: const Icon(Icons.delete_sweep, size: 15),
                          label: const Text('إلغاء وتصفير الحساب 🗑️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            ExportService.exportSingleNurseStatementToExcel(provider, nurseName);
                          },
                          icon: const Icon(Icons.download, size: 15, color: Colors.green),
                          label: const Text('تصدير إكسيل', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.green, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Tabs: Per-Client Breakdown vs Shifts vs Transactions
                    Expanded(
                      child: DefaultTabController(
                        length: 3,
                        child: Column(
                          children: [
                            const TabBar(
                              labelColor: AppTheme.primary,
                              unselectedLabelColor: Colors.grey,
                              indicatorColor: AppTheme.primary,
                              tabs: [
                                Tab(child: Text('حساب كل عميل 🏥', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))),
                                Tab(child: Text('أيام الخدمة والورديات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))),
                                Tab(child: Text('السلف والمدفوعات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: TabBarView(
                                children: [
                                  // Tab 1: Per-Client Financial Breakdown Cards
                                  Builder(
                                    builder: (context) {
                                      final cBreakdown = provider.getCaregiverClientsFinancialBreakdown(nurseName);
                                      if (cBreakdown.isEmpty) {
                                        return const Center(
                                          child: Text('لا توجد حركات أو ورديات مرتبطة بعملاء بعد', style: TextStyle(color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                        );
                                      }
                                      return ListView.builder(
                                        itemCount: cBreakdown.length,
                                        itemBuilder: (ctx, cIdx) {
                                          final rec = cBreakdown[cIdx];
                                          final cname = rec['clientName'] as String;
                                          final isCur = rec['isCurrentClient'] == true;
                                          final cDays = rec['daysCount'] as int;
                                          final cEarned = rec['earned'] as double;
                                          final cAdv = rec['advances'] as double;
                                          final cPay = rec['payouts'] as double;
                                          final cNet = rec['net'] as double;
                                          return Card(
                                            margin: const EdgeInsets.only(bottom: 8),
                                            elevation: 0.8,
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                              side: BorderSide(color: isCur ? const Color(0xFF34D399) : Colors.grey.shade300, width: isCur ? 1.5 : 1),
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(12),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text('👤 العميل: $cname', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 13.5)),
                                                      ),
                                                      if (isCur)
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                          decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                                                          child: const Text('حالي ✓', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                                                        ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Wrap(
                                                    spacing: 8,
                                                    runSpacing: 4,
                                                    children: [
                                                      Text('📅 $cDays يوم', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                                                      Text('• أجر: ${cEarned.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                                                      Text('• سلف: ${cAdv.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                                                      Text('• منصرف: ${cPay.toStringAsFixed(0)} ج', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF6D28D9))),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'صافي هذا العميل: ${cNet > 0.5 ? "له ${cNet.toStringAsFixed(0)} ج" : (cNet < -0.5 ? "منصرف/سلف زائد ${cNet.abs().toStringAsFixed(0)} ج" : "خالص 0 ج ✓")}',
                                                    style: TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w900,
                                                      color: cNet > 0.5 ? const Color(0xFFB45309) : (cNet < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF047857)),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                  // Tab 2: Shifts
                                  shifts.isEmpty
                                      ? const Center(child: Text('لا توجد ورديات مسجلة لهذا الممرض', style: TextStyle(color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
                                      : ListView.builder(
                                          itemCount: shifts.length,
                                          itemBuilder: (ctx, idx) {
                                            final s = shifts[idx];
                                            return Card(
                                              margin: const EdgeInsets.only(bottom: 8),
                                              elevation: 0.5,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: Colors.grey.shade200)),
                                              child: ListTile(
                                                dense: true,
                                                leading: Container(
                                                  padding: const EdgeInsets.all(8),
                                                  decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(8)),
                                                  child: const Icon(Icons.calendar_month, color: Colors.teal, size: 20),
                                                ),
                                                title: Text('${s.clientName} (${s.shiftTypeArabic})', style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13)),
                                                subtitle: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text('التاريخ: ' + dateFormat.format(s.date) + (s.timeRangeDisplay.isNotEmpty ? ' • ' + s.timeRangeDisplay : '') + (s.notes.isNotEmpty ? ' • ' + s.notes : ''), style: const TextStyle(fontSize: 11, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                    if (s.hasGpsCheckIn || s.hasGpsCheckOut) ...[
                                                      const SizedBox(height: 4),
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 4,
                                                        children: [
                                                          if (s.hasGpsCheckIn)
                                                            InkWell(
                                                              onTap: () => LocationService.openMapUrl(s.checkInMapsUrl!),
                                                              child: Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                                decoration: BoxDecoration(
                                                                  color: Colors.green.shade50,
                                                                  borderRadius: BorderRadius.circular(4),
                                                                  border: Border.all(color: Colors.green.shade300),
                                                                ),
                                                                child: const Row(
                                                                  mainAxisSize: MainAxisSize.min,
                                                                  children: [
                                                                    Icon(Icons.location_on, size: 10, color: Colors.green),
                                                                    SizedBox(width: 2),
                                                                    Text('حضور GPS 📍', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, color: Colors.green, fontWeight: FontWeight.bold)),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          if (s.hasGpsCheckOut)
                                                            InkWell(
                                                              onTap: () => LocationService.openMapUrl(s.checkOutMapsUrl!),
                                                              child: Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                                decoration: BoxDecoration(
                                                                  color: Colors.blue.shade50,
                                                                  borderRadius: BorderRadius.circular(4),
                                                                  border: Border.all(color: Colors.blue.shade300),
                                                                ),
                                                                child: const Row(
                                                                  mainAxisSize: MainAxisSize.min,
                                                                  children: [
                                                                    Icon(Icons.flag_rounded, size: 10, color: Colors.blue),
                                                                    SizedBox(width: 2),
                                                                    Text('انصراف GPS 🏁', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, color: Colors.blue, fontWeight: FontWeight.bold)),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                trailing: Row(
                                                   mainAxisSize: MainAxisSize.min,
                                                   children: [
                                                     Text(
                                                       '${s.nursePrice.toStringAsFixed(0)} ج.م',
                                                       style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.teal, fontFamily: 'Cairo'),
                                                     ),
                                                     if (provider.isManager || provider.isAccountant || provider.canEditAnyData) ...[
                                                       const SizedBox(width: 4),
                                                       IconButton(
                                                         icon: const Icon(Icons.edit_outlined, color: Colors.blue, size: 20),
                                                         tooltip: 'تعديل الوردية أو اليومية',
                                                         onPressed: () {
                                                           final targetClient = provider.clients.where((c) => c.id == s.clientId).firstOrNull ??
                                                               ClientModel(
                                                                 id: s.clientId,
                                                                 name: s.clientName,
                                                                 phone: '',
                                                                 address: '',
                                                                 healthCondition: '',
                                                                 dailyPrice: s.clientPrice,
                                                                 nurseDailyPrice: s.nursePrice,
                                                                 createdBy: s.recordedBy,
                                                                 createdAt: s.createdAt,
                                                                 updatedAt: s.createdAt,
                                                               );
                                                           showDialog(
                                                             context: context,
                                                             builder: (_) => EditServiceDayDialog(
                                                               serviceDay: s,
                                                               client: targetClient,
                                                             ),
                                                           );
                                                         },
                                                       ),
                                                     ],
                                                   ],
                                                 ),
                                              ),
                                            );
                                          },
                                        ),

                                  // Tab 2: Transactions (Advances & Payouts)
                                  transactions.isEmpty
                                      ? const Center(child: Text('لا توجد سلف أو مدفوعات مسجلة لهذا الممرض', style: TextStyle(color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)))
                                      : ListView.builder(
                                          itemCount: transactions.length,
                                          itemBuilder: (ctx, idx) {
                                            final t = transactions[idx];
                                            final isAdv = t.type == 'advance';
                                            return Card(
                                              margin: const EdgeInsets.only(bottom: 8),
                                              elevation: 0.5,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: Colors.grey.shade200)),
                                              child: ListTile(
                                                dense: true,
                                                leading: Container(
                                                  padding: const EdgeInsets.all(8),
                                                  decoration: BoxDecoration(
                                                    color: isAdv ? Colors.amber.shade50 : Colors.purple.shade50,
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Icon(
                                                    isAdv ? Icons.handshake : Icons.payments,
                                                    color: isAdv ? Colors.amber.shade800 : Colors.purple,
                                                    size: 20,
                                                  ),
                                                ),
                                                title: Wrap(
                                                  crossAxisAlignment: WrapCrossAlignment.center,
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  children: [
                                                    Text(t.typeArabic, style: TextStyle(fontWeight: FontWeight.bold, color: isAdv ? Colors.amber.shade900 : Colors.purple, fontFamily: 'Cairo', fontSize: 13)),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4)),
                                                      child: Text(t.channelArabic, style: const TextStyle(fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                    ),
                                                    if (t.clientName != null && t.clientName!.trim().isNotEmpty)
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: Colors.blue.shade50,
                                                          borderRadius: BorderRadius.circular(4),
                                                          border: Border.all(color: Colors.blue.shade200),
                                                        ),
                                                        child: Text('العميل: ${t.clientName}', style: TextStyle(fontSize: 10, fontFamily: 'Cairo', color: Colors.blue.shade900, fontWeight: FontWeight.bold)),
                                                      ),
                                                  ],
                                                ),
                                                subtitle: Text('التاريخ: ${dateFormat.format(t.date)} ${t.notes.isNotEmpty ? " • " + t.notes : ""}', style: const TextStyle(fontSize: 11, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                trailing: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      '${t.amount.toStringAsFixed(0)} ج.م',
                                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isAdv ? Colors.amber.shade900 : Colors.purple, fontFamily: 'Cairo'),
                                                    ),
                                                    IconButton(
                                                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                                                      onPressed: () async {
                                                        final ok = await showDialog<bool>(
                                                          context: context,
                                                          builder: (c) => Directionality(
                                                            textDirection: TextDirection.rtl,
                                                            child: AlertDialog(
                                                              title: const Text('تأكيد الحذف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                              content: const Text('هل أنت متأكد من حذف هذه المعاملة؟', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                              actions: [
                                                                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                                                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف', style: TextStyle(color: Colors.red, fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                                              ],
                                                            ),
                                                          ),
                                                        );
                                                        if (ok == true) {
                                                          await provider.deleteNurseTransaction(t.id);
                                                        }
                                                      },
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryBox(String title, String val, IconData icon, Color color, {bool isHighlighted = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: isHighlighted ? color.withOpacity(0.12) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(isHighlighted ? 0.6 : 0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(height: 4),
            Text(title, style: TextStyle(fontSize: 10, color: Color(0xFF1E293B), fontFamily: 'Cairo', fontWeight: FontWeight.bold), textAlign: TextAlign.center),
            const SizedBox(height: 2),
            Text(val, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color, fontFamily: 'Cairo'), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final allNurses = provider.allNurseNames;

    final filteredNurses = allNurses.where((name) {
      if (_searchQuery.trim().isEmpty) return true;
      final cg = provider.findCaregiverByName(name);
      final activeCase = provider.getCaregiverCurrentCase(name);
      return matchesCaregiverQuery(
        query: _searchQuery,
        nurseName: name,
        caregiver: cg,
        activeClientName: activeCase,
      );
    }).toList();

    // Summary calculations
    int totalDays = 0;
    double totalEarned = 0;
    double totalAdvances = 0;
    double totalRemaining = 0;

    for (var n in allNurses) {
      totalDays += provider.getNurseElapsedShifts(n).length;
      totalEarned += provider.getNurseElapsedEarned(n);
      totalAdvances += provider.getNurseTotalAdvances(n);
      totalRemaining += provider.getNurseElapsedRemainingBalance(n);
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('حسابات وأطقم التمريض والسلف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.event_available_rounded),
              tooltip: 'تقفيل الحساب الأسبوعي والشهري (دورة الخميس) 🔔',
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly')));
              },
            ),
            IconButton(
              icon: const Icon(Icons.download),
              tooltip: 'تصدير كشف التمريض لإكسيل',
              onPressed: () {
                ExportService.exportNursesReportToExcel(provider);
              },
            ),
          ],
        ),
        body: Column(
          children: [
            // Top Overview Banner (horizontally scrollable on mobile so ZERO digits clip!)
            Builder(
              builder: (context) {
                final isCompact = MediaQuery.of(context).size.width < 680;
                final stats = [
                  _buildHeaderStat('أطقم التمريض', '${allNurses.length}', Icons.badge_outlined, isCompact: isCompact),
                  _buildHeaderStat('الأيام المنفذة', '$totalDays يوم', Icons.calendar_month, isCompact: isCompact),
                  _buildHeaderStat('إجمالي المستحقات', '${totalEarned.toStringAsFixed(0)} ج', Icons.attach_money, isCompact: isCompact),
                  _buildHeaderStat('السلف المنصرفة', '${totalAdvances.toStringAsFixed(0)} ج', Icons.handshake, isCompact: isCompact),
                  _buildHeaderStat('صافي المستحق', '${totalRemaining.toStringAsFixed(0)} ج', Icons.account_balance_wallet, isSpecial: true, isCompact: isCompact),
                ];
                return Container(
                  padding: EdgeInsets.symmetric(horizontal: isCompact ? 10 : 16, vertical: isCompact ? 10 : 14),
                  color: AppTheme.primary,
                  child: isCompact
                      ? SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: stats),
                        )
                      : Row(children: stats),
                );
              },
            ),

            // Search & Actions bar (stacked cleanly on mobile!)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 700;
                  final searchField = TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'بحث باسم الممرض أو رقم التليفون أو الرقم القومي...',
                      hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  );
                  final thursdayBtn = ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WeeklyMonthlySettlementScreen(initialTab: 'weekly'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.event_available, color: Colors.white, size: 16),
                    label: Text(
                      isCompact ? 'تقفيل الخميس 🔔' : 'تقفيل حسابات الخميس 🔔',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: isCompact ? 11.5 : 12.5, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      padding: EdgeInsets.symmetric(horizontal: isCompact ? 10 : 14, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  );
                  final txBtn = ElevatedButton.icon(
                    onPressed: () => _showAddTransactionDialog(context),
                    icon: const Icon(Icons.add, color: Colors.white, size: 16),
                    label: Text(
                      isCompact ? 'سلفة / دفعة' : 'تسجيل سلفة / دفعة',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: isCompact ? 11.5 : 12.5, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accent,
                      padding: EdgeInsets.symmetric(horizontal: isCompact ? 10 : 14, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  );
                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(child: thursdayBtn),
                            const SizedBox(width: 8),
                            Expanded(child: txBtn),
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 10),
                      thursdayBtn,
                      const SizedBox(width: 8),
                      txBtn,
                    ],
                  );
                },
              ),
            ),

            if (provider.uncodedNurseNames.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.shade400),
                ),
                child: Row(
                  children: [
                    Icon(Icons.badge_outlined, color: Colors.amber.shade900, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'يوجد ' + provider.uncodedNurseNames.length.toString() + ' مقدم خدمة مسجل بالحالات ولم يتم تكويدهم: ' + provider.uncodedNurseNames.join('، '),
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        final firstUncoded = provider.uncodedNurseNames.first;
                        showDialog(
                          context: context,
                          builder: (_) => AddEditCaregiverDialog(
                            initialName: firstUncoded,
                            initialClientName: provider.getCaregiverCurrentCase(firstUncoded),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber.shade800,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text('تكويد الآن ✍️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
            // Nurse Cards List
            Expanded(
              child: filteredNurses.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_off_outlined, size: 60, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          const Text('لا يوجد ممرضين مسجلين مطابقين للبحث', style: TextStyle(color: Color(0xFF334155), fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          const Text('يتم إدراج الممرضين تلقائياً بمجرد تسجيل ورديات عمل لهم أو تسجيل سلف', style: TextStyle(color: Color(0xFF334155), fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      itemCount: filteredNurses.length,
                      itemBuilder: (ctx, idx) {
                        final nurse = filteredNurses[idx];
                        final days = provider.getNurseElapsedShifts(nurse).length;
                        final earned = provider.getNurseElapsedEarned(nurse);
                        final advances = provider.getNurseTotalAdvances(nurse);
                        final remaining = provider.getNurseElapsedRemainingBalance(nurse);

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.grey.shade200)),
                          elevation: 1,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _showNurseDetailsDialog(context, nurse),
                            child: Padding(
                              padding: EdgeInsets.all(MediaQuery.of(context).size.width < 520 ? 11 : 14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppTheme.primary.withOpacity(0.1),
                                    radius: MediaQuery.of(context).size.width < 520 ? 19 : 24,
                                    child: Icon(Icons.person, color: AppTheme.primary, size: MediaQuery.of(context).size.width < 520 ? 22 : 28),
                                  ),
                                  SizedBox(width: MediaQuery.of(context).size.width < 520 ? 10 : 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(nurse, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, fontFamily: 'Cairo')),
                                        Builder(builder: (_) {
                                          final cNames = provider.getCaregiverClientNames(nurse);
                                          if (cNames.isEmpty) return const SizedBox.shrink();
                                          return Padding(
                                            padding: const EdgeInsets.only(top: 3),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF0FDFA),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: const Color(0xFF5EEAD4)),
                                              ),
                                              child: Text(
                                                '👤 العميل: ${cNames.join(' • ')}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                                              ),
                                            ),
                                          );
                                        }),
                                        const SizedBox(height: 4),
                                         Wrap(
                                           spacing: 6,
                                           runSpacing: 4,
                                           crossAxisAlignment: WrapCrossAlignment.center,
                                           children: [
                                             Container(
                                               padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                               decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(4)),
                                               child: Text('$days يوم عمل', style: TextStyle(color: Colors.blue.shade900, fontSize: 11, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                             ),
                                             Container(
                                               padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                               decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(4)),
                                               child: Text('أجر شغله: ' + earned.toStringAsFixed(0) + ' ج.م', style: TextStyle(color: Colors.teal.shade900, fontSize: 11, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                             ),
                                             if (advances > 0)
                                               Container(
                                                 padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                 decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(4)),
                                                 child: Text('سلف: ' + advances.toStringAsFixed(0) + ' ج.م', style: TextStyle(color: Colors.amber.shade900, fontSize: 11, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                               ),
                                             if (provider.findCaregiverByName(nurse) != null && provider.findCaregiverByName(nurse)!.openingBalance != 0.0)
                                               Container(
                                                 padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                 decoration: BoxDecoration(
                                                   color: provider.findCaregiverByName(nurse)!.openingBalance > 0 ? Colors.green.shade50 : Colors.red.shade50,
                                                   borderRadius: BorderRadius.circular(4),
                                                   border: Border.all(
                                                     color: provider.findCaregiverByName(nurse)!.openingBalance > 0 ? Colors.green.shade300 : Colors.red.shade300,
                                                     width: 0.5,
                                                   ),
                                                 ),
                                                 child: Text(
                                                   provider.findCaregiverByName(nurse)!.openingBalance > 0
                                                       ? 'رصيد سابق: ' + provider.findCaregiverByName(nurse)!.openingBalance.toStringAsFixed(0) + ' ج.م'
                                                       : 'مديونية سابقة: ' + provider.findCaregiverByName(nurse)!.openingBalance.abs().toStringAsFixed(0) + ' ج.م',
                                                   style: TextStyle(
                                                     color: provider.findCaregiverByName(nurse)!.openingBalance > 0 ? Colors.green.shade900 : Colors.red.shade900,
                                                     fontSize: 11,
                                                     fontFamily: 'Cairo',
                                                     fontWeight: FontWeight.bold,
                                                   ),
                                                 ),
                                               ),
                                              if (provider.findCaregiverByName(nurse) != null)
                                                Builder(
                                                  builder: (context) {
                                                    final cgItem = provider.getEffectiveCaregiver(provider.findCaregiverByName(nurse)!);
                                                    return InkWell(
                                                      onTap: () {
                                                        if (cgItem.hasLocation) {
                                                          LocationService.openMapUrl(cgItem.locationMapsUrl!);
                                                        } else {
                                                           ScaffoldMessenger.of(context).showSnackBar(
                                                             SnackBar(
                                                               content: Text(
                                                                 'لم يقم مقدم الخدمة (${cgItem.name}) بتسجيل حضوره بالـ GPS عبر هاتفه حتى الآن',
                                                                 style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                               ),
                                                               backgroundColor: Colors.blueGrey,
                                                             ),
                                                           );
                                                        }
                                                      },
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: cgItem.hasLocation ? Colors.green.shade50 : const Color(0xFFF0FDFA),
                                                          borderRadius: BorderRadius.circular(4),
                                                          border: Border.all(color: cgItem.hasLocation ? Colors.green.shade300 : const Color(0xFF99F6E4)),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            Icon(cgItem.hasLocation ? Icons.my_location_rounded : Icons.location_on, size: 10, color: cgItem.hasLocation ? Colors.green : const Color(0xFF0F766E)),
                                                            const SizedBox(width: 2),
                                                            Text(
                                                              'موقع GPS 📍',
                                                              style: TextStyle(
                                                                color: cgItem.hasLocation ? Colors.green : const Color(0xFF0F766E),
                                                                fontSize: 10,
                                                                fontFamily: 'Cairo',
                                                                fontWeight: FontWeight.bold,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              if (provider.findCaregiverByName(nurse) != null)
                                                InkWell(
                                                  onTap: () async {
                                                    final cg = provider.findCaregiverByName(nurse)!;
                                                    await provider.loginAsCaregiver(cg);
                                                    if (context.mounted) {
                                                      Navigator.push(
                                                        context,
                                                        MaterialPageRoute(builder: (_) => const NursePortalScreen()),
                                                      );
                                                    }
                                                  },
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFEEF2FF),
                                                      borderRadius: BorderRadius.circular(4),
                                                      border: Border.all(color: const Color(0xFFC7D2FE)),
                                                    ),
                                                    child: const Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.remove_red_eye_rounded, size: 10, color: Color(0xFF4F46E5)),
                                                        SizedBox(width: 2),
                                                        Text('معاينة الشاشة 👁️', style: TextStyle(color: Color(0xFF4F46E5), fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                           ],
                                         ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        remaining > 0.01
                                            ? 'له طرف الشركة'
                                            : (remaining < -0.01 ? 'عليه للشركة (سلف)' : 'حسابه خالص'),
                                        style: const TextStyle(fontSize: 10, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                      ),
                                      Text(
                                        remaining.abs() < 0.01 ? '0 ج.م' : '${remaining.abs().toStringAsFixed(0)} ج.م',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          fontFamily: 'Cairo',
                                          color: remaining > 0.01
                                              ? Colors.amber.shade900
                                              : (remaining < -0.01 ? Colors.red.shade700 : Colors.green.shade700),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    icon: const Icon(Icons.chat_rounded, size: 20, color: Color(0xFF15803D)),
                                    tooltip: 'إرسال كشف حساب مقدم الخدمة واتساب 📲',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                    onPressed: () => WhatsAppService.shareDetailedCaregiverStatement(
                                      context: context,
                                      provider: provider,
                                      nurseName: nurse,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 20, color: Color(0xFFB91C1C)),
                                    tooltip: 'طباعة / حفظ كشف الحساب PDF 🖨️',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                    onPressed: () => PdfPrintService.printNurseAccountStatementPdf(provider, nurse),
                                  ),
                                  PopupMenuButton<String>(
                                    icon: const Icon(Icons.more_vert, size: 20, color: Colors.grey),
                                    tooltip: 'خيارات مقدم الخدمة',
                                    onSelected: (val) {
                                      final cg = provider.findCaregiverByName(nurse);
                                      if (val == 'details') {
                                        _showNurseDetailsDialog(context, nurse);
                                      } else if (val == 'code') {
                                        showDialog(
                                          context: context,
                                          builder: (_) => AddEditCaregiverDialog(
                                            caregiver: cg,
                                            initialName: nurse,
                                            initialClientName: cg?.currentClientName ?? provider.getCaregiverCurrentCase(nurse),
                                          ),
                                        );
                                      } else if (val == 'advance') {
                                        _showAddTransactionDialog(context, defaultNurseName: nurse, defaultType: 'advance');
                                      } else if (val == 'payout') {
                                        _showAddTransactionDialog(context, defaultNurseName: nurse, defaultType: 'payout');
                                      } else if (val == 'adjust') {
                                        showDialog(
                                          context: context,
                                          builder: (_) => ManualAdjustCaregiverBalanceDialog(nurseName: nurse, caregiver: cg),
                                        );
                                      } else if (val == 'swap') {
                                        final client = provider.clients.where((c) => provider.isNurseNameMatch(c.nurseAssigned, nurse) && c.status == 'active').firstOrNull;
                                        if (client != null) {
                                          showDialog(
                                            context: context,
                                            builder: (_) => SwapCaregiverDialog(client: client, oldNurseName: nurse),
                                          );
                                        }
                                      } else if (val == 'cancel') {
                                        _showCancelNurseAccountDialog(context, provider, nurse, cg);
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      const PopupMenuItem(
                                        value: 'details',
                                        child: Row(
                                          children: [
                                            Icon(Icons.visibility_outlined, size: 18, color: Colors.blue),
                                            SizedBox(width: 8),
                                            Text('عرض كشف الحساب 📋', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'code',
                                        child: Row(
                                          children: [
                                            Icon(Icons.badge_outlined, size: 18, color: Colors.teal),
                                            SizedBox(width: 8),
                                            Text('تكويد / استكمال البيانات 📝', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'advance',
                                        child: Row(
                                          children: [
                                            Icon(Icons.handshake_outlined, size: 18, color: Colors.amber),
                                            SizedBox(width: 8),
                                            Text('تسجيل سلفة 💵', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'payout',
                                        child: Row(
                                          children: [
                                            Icon(Icons.payments_outlined, size: 18, color: Colors.green),
                                            SizedBox(width: 8),
                                            Text('صرف دفعة مستحقات 💰', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'adjust',
                                        child: Row(
                                          children: [
                                            Icon(Icons.scale, size: 18, color: Colors.teal),
                                            SizedBox(width: 8),
                                            Text('ضبط الحساب يدوياً ⚖️', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                      if (provider.clients.any((c) => provider.isNurseNameMatch(c.nurseAssigned, nurse) && c.status == 'active'))
                                        const PopupMenuItem(
                                          value: 'swap',
                                          child: Row(
                                            children: [
                                              Icon(Icons.swap_horiz, size: 18, color: Colors.amber),
                                              SizedBox(width: 8),
                                              Text('تبديل مقدم الخدمة 🔄', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                      const PopupMenuDivider(),
                                      const PopupMenuItem(
                                        value: 'cancel',
                                        child: Row(
                                          children: [
                                            Icon(Icons.delete_sweep_outlined, size: 18, color: Colors.red),
                                            SizedBox(width: 8),
                                            Text('إلغاء وتصفير الحساب 🗑️', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.red, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderStat(String title, String val, IconData icon, {bool isSpecial = false, bool isCompact = false}) {
    final box = Container(
      width: isCompact ? 114 : null,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: isSpecial ? AppTheme.accentBright.withOpacity(0.2) : Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isSpecial ? AppTheme.accentBright.withOpacity(0.5) : Colors.white24),
      ),
      child: Column(
        children: [
          Icon(icon, color: isSpecial ? AppTheme.accentBright : Colors.white70, size: 16),
          const SizedBox(height: 4),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: isSpecial ? AppTheme.accentBright : Colors.white70, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold), textAlign: TextAlign.center),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(val, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5, fontFamily: 'Cairo'), textAlign: TextAlign.center),
          ),
        ],
      ),
    );
    return isCompact ? box : Expanded(child: box);
  }
}