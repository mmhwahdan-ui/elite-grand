import '../widgets/manual_adjust_client_balance_dialog.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/service_day_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../services/location_service.dart';
import '../widgets/add_edit_client_dialog.dart';
import '../widgets/pricing_dialog.dart';
import '../widgets/start_service_dialog.dart';
import '../widgets/extend_service_dialog.dart';
import '../widgets/stop_service_dialog.dart';
import '../widgets/payment_dialog.dart';
import '../widgets/add_service_day_dialog.dart';
import '../widgets/activate_weekly_service_dialog.dart';
import '../widgets/edit_service_day_dialog.dart';
import '../widgets/swap_caregiver_dialog.dart';
import '../widgets/send_dispatch_dialog.dart';
import '../widgets/client_status_dates_dialog.dart';
import 'shift_distribution_screen.dart';
import '../services/pdf_print_service.dart';
import '../widgets/add_edit_caregiver_dialog.dart';
import '../widgets/delete_service_day_dialog.dart';
import '../widgets/client_weekly_days_card.dart';
import '../utils/arabic_date_format.dart';

class ClientDetailScreen extends StatelessWidget {
  final String clientId;

  const ClientDetailScreen({super.key, required this.clientId});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final dateFormat = ArabicDateFmt.date;

    final clientIndex = provider.clients.indexWhere((c) => c.id == clientId);
    if (clientIndex == -1) {
      return const Scaffold(
        body: Center(
          child: Text('الحالة غير موجودة أو تم حذفها', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        ),
      );
    }

    final client = provider.clients[clientIndex];
    final clientPayments = provider.payments.where((p) => p.clientId == client.id).toList();
    final clientDays = provider.getClientServiceDays(client.id);
    final servedDaysCount = provider.getClientServedDaysCount(client);
    final totalAccruedCost = provider.getClientAccruedCost(client);
    final totalNurseCost = provider.getClientNurseCost(client);
    final companyProfit = provider.getClientCompanyProfit(client);
    final nurseDaysMap = provider.getNurseDaysBreakdownForClient(client.id);
    final nurseCostMap = provider.getNurseCostBreakdownForClient(client.id);
    final totalPaid = provider.getClientTotalPaid(client.id);
    final balance = provider.getClientBalance(client);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(client.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
          actions: MediaQuery.of(context).size.width < 620
              ? [
                  if (provider.isManager || provider.isAccountant || provider.canEditAnyData || provider.canEditClient || provider.canDistributeShifts)
                    IconButton(
                      icon: const Icon(Icons.swap_horiz_rounded, color: Colors.amberAccent),
                      tooltip: 'تبديل التمريض وسعر الحالة',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => showDialog(context: context, builder: (_) => SwapCaregiverDialog(client: client)),
                    ),
                  if (provider.canDistributeShifts)
                    IconButton(
                      icon: const Icon(Icons.edit_calendar_rounded, color: Color(0xFF5EEAD4)),
                      tooltip: 'دفتر توزيع الورديات اليومي 📅',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ShiftDistributionScreen(initialClientId: client.id))),
                    ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: Colors.white),
                    tooltip: 'خيارات ملف الحالة',
                    onSelected: (val) async {
                      if (val == 'adjust') {
                        showDialog(context: context, builder: (_) => ManualAdjustClientBalanceDialog(client: client));
                      } else if (val == 'pdf') {
                        PdfPrintService.printClientAccountStatementPdf(provider, client);
                      } else if (val == 'status') {
                        showDialog(context: context, builder: (_) => ClientStatusDatesDialog(client: client));
                      } else if (val == 'edit') {
                        showDialog(context: context, builder: (_) => AddEditClientDialog(client: client));
                      } else if (val == 'delete') {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('تأكيد الحذف النهائي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            content: Text(
                              'هل أنت متأكد من حذف ملف "${client.name}" وجميع سجلاته وحساباته نهائياً من السيستم؟',
                              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                child: const Text('حذف نهائي', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true && context.mounted) {
                          await provider.deleteClient(client.id);
                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('تم حذف ملف "${client.name}" نهائياً من السيستم', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: Colors.red.shade700,
                              ),
                            );
                          }
                        }
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'pdf', child: Row(children: [Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFB91C1C), size: 18), SizedBox(width: 8), Text('طباعة كشف الحساب PDF 🖨️', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))])),
                      const PopupMenuItem(value: 'adjust', child: Row(children: [Icon(Icons.scale_rounded, color: Colors.blue, size: 18), SizedBox(width: 8), Text('ضبط وتسوية الحساب يدوياً ⚖️', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))])),
                      if (provider.isManager || provider.isAccountant || provider.canEditAnyData || provider.canEditClient)
                        const PopupMenuItem(value: 'status', child: Row(children: [Icon(Icons.tune_rounded, color: Color(0xFFB45309), size: 18), SizedBox(width: 8), Text('تعديل وضع الحالة والتواريخ ⚙️', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))])),
                      if (provider.canEditClient || provider.canEditAnyData)
                        const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit_outlined, color: Color(0xFF0F766E), size: 18), SizedBox(width: 8), Text('تعديل بيانات العميل ✏️', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12))])),
                      if (provider.canEditAnyData)
                        const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete_outline, color: Colors.red, size: 18), SizedBox(width: 8), Text('حذف العميل نهائياً 🗑️', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red))])),
                    ],
                  ),
                ]
              : [
                  IconButton(
                    icon: const Icon(Icons.scale_rounded, color: Colors.blue),
                    tooltip: 'ضبط وتسوية حساب العميل يدوياً ⚖️',
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => ManualAdjustClientBalanceDialog(client: client),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFB91C1C)),
                    tooltip: 'طباعة / حفظ كشف حساب العميل PDF 🖨️',
                    onPressed: () => PdfPrintService.printClientAccountStatementPdf(provider, client),
                  ),
                  if (provider.canDistributeShifts)
                    IconButton(
                      icon: const Icon(Icons.edit_calendar_rounded, color: Color(0xFF0F766E)),
                      tooltip: 'دفتر توزيع الورديات اليومي 📅',
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ShiftDistributionScreen(initialClientId: client.id),
                          ),
                        );
                      },
                    ),
                  if (provider.isManager || provider.isAccountant || provider.canEditAnyData || provider.canEditClient)
                    IconButton(
                      icon: const Icon(Icons.tune_rounded, color: Colors.amberAccent),
                      tooltip: 'تعديل وضع الحالة وتواريخ التشغيل/الوقف ⚙️',
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => ClientStatusDatesDialog(client: client),
                        );
                      },
                    ),
                  if (provider.isManager || provider.isAccountant || provider.canEditAnyData || provider.canEditClient || provider.canDistributeShifts)
                    IconButton(
                      icon: const Icon(Icons.swap_horiz_rounded, color: Colors.amberAccent),
                      tooltip: 'تبديل التمريض وسعر الحالة',
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => SwapCaregiverDialog(client: client),
                        );
                      },
                    ),
                  if (provider.canEditClient || provider.canEditAnyData)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'تعديل البيانات',
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => AddEditClientDialog(client: client),
                        );
                      },
                    ),
                  if (provider.canEditAnyData)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                      tooltip: 'حذف العميل نهائياً (صلاحية المدير)',
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('تأكيد الحذف النهائي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            content: Text(
                              'هل أنت متأكد من حذف ملف "${client.name}" وجميع سجلاته وحساباته نهائياً من السيستم؟',
                              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                child: const Text('حذف نهائي', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true && context.mounted) {
                          await provider.deleteClient(client.id);
                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('تم حذف ملف "${client.name}" نهائياً من السيستم', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                backgroundColor: Colors.red.shade700,
                              ),
                            );
                          }
                        }
                      },
                    ),
                ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status & Termination banner if stopped
              if (client.status == 'stopped_by_accountant')
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.redDebt.withOpacity(0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: AppTheme.redDebt, size: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'تم إيقاف الخدمة بقرار مدير الحسابات',
                              style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.redDebt, fontFamily: 'Cairo', fontSize: 13),
                            ),
                            if (client.terminationReason != null)
                              Text(
                                'السبب: ${client.terminationReason}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.redDebt, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // 1. Client Profile Card
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: AppTheme.primary.withOpacity(0.1),
                            child: const Icon(Icons.person, color: AppTheme.primary, size: 26),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  client.name,
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                                ),
                                Row(
                                  children: [
                                    const Icon(Icons.phone, size: 14, color: AppTheme.accent),
                                    const SizedBox(width: 4),
                                    Text(
                                      client.phone,
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accent),
                                    ),
                                  ],
                                ),
                                if (client.isExistingClient) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: client.openingBalance >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: client.openingBalance >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                                    ),
                                    child: Text(
                                      client.openingBalance >= 0
                                          ? 'عميل حالي | رصيد دائن سابق: +${client.openingBalance.toStringAsFixed(0)} ج.م (مستحق للعميل)'
                                          : 'عميل حالي | مديونية سابقة: ${client.openingBalance.toStringAsFixed(0)} ج.م (مستحق على العميل)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.bold,
                                        color: client.openingBalance >= 0 ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          _buildStatusChip(client.status, client.statusArabic),
                        ],
                      ),
                      const Divider(height: 24),
                      // Address
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on_outlined, size: 20, color: Colors.grey),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'العنوان: ${client.address}',
                              style: const TextStyle(fontSize: 13, fontFamily: 'Cairo', height: 1.4, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Health Condition
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.healing_outlined, size: 20, color: Colors.redAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'الحالة الصحية: ${client.healthCondition}',
                              style: const TextStyle(fontSize: 13, fontFamily: 'Cairo', height: 1.4, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(
                            client.nurseAssigned != null && client.nurseAssigned!.isNotEmpty
                                ? Icons.badge_outlined
                                : Icons.person_off_outlined,
                            size: 20,
                            color: client.nurseAssigned != null && client.nurseAssigned!.isNotEmpty
                                ? AppTheme.primaryLight
                                : Colors.grey,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  client.nurseAssigned != null && client.nurseAssigned!.isNotEmpty
                                      ? 'الممرض المسند: ${client.nurseAssigned}'
                                      : 'الممرض المسند: لم يتم تعيين ممرض بعد',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    color: client.nurseAssigned != null && client.nurseAssigned!.isNotEmpty
                                        ? const Color(0xFF1E293B)
                                        : Colors.grey.shade600,
                                  ),
                                ),
                                if (client.nurseDailyPrice > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: Colors.orange.shade200),
                                    ),
                                    child: Text(
                                      'اليومية: ${client.nurseDailyPrice.toStringAsFixed(0)} ج.م',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.orange.shade900,
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                if (client.nurseAssigned != null && client.nurseAssigned!.isNotEmpty && client.nurseAssigned != 'غير محدد' && client.nurseAssigned != 'متغير')
                                  Builder(
                                    builder: (context) {
                                      final assignedCg = provider.findCaregiverByName(client.nurseAssigned!);
                                      final isUncoded = assignedCg == null || assignedCg.code.trim().isEmpty;
                                      return InkWell(
                                        onTap: () {
                                          showDialog(
                                            context: context,
                                            builder: (_) => AddEditCaregiverDialog(
                                              caregiver: assignedCg,
                                              initialName: client.nurseAssigned,
                                              initialClientName: client.name,
                                            ),
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: isUncoded ? Colors.amber.shade100 : Colors.blue.shade50,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                              color: isUncoded ? Colors.amber.shade700 : Colors.blue.shade300,
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                isUncoded ? Icons.warning_amber_rounded : Icons.badge_outlined,
                                                size: 13,
                                                color: isUncoded ? Colors.amber.shade900 : Colors.blue.shade900,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                isUncoded ? 'غير مكود (تكويد الآن ✍️)' : 'كود: ' + assignedCg.code + ' 📝',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: isUncoded ? Colors.amber.shade900 : Colors.blue.shade900,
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
                                if (provider.isManager || provider.isAccountant || provider.canEditAnyData || provider.canEditClient || provider.canDistributeShifts)
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      showDialog(
                                        context: context,
                                        builder: (_) => SwapCaregiverDialog(client: client),
                                      );
                                    },
                                    icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                                    label: const Text(
                                      'تبديل التمريض',
                                      style: TextStyle(fontSize: 11.5, fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFD97706),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      minimumSize: const Size(0, 30),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                if (provider.isManager || provider.isAccountant || provider.canEditAnyData || provider.canEditClient || provider.canDistributeShifts)
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      showDialog(
                                        context: context,
                                        builder: (_) => SendDispatchDialog(client: client),
                                      );
                                    },
                                    icon: const Icon(Icons.directions_car_filled_rounded, size: 15),
                                    label: Text(
                                      client.locationUrl.isNotEmpty ? '🚗 دعوة تحرّك / اللوكيشن ✓' : '🚗 دعوة تحرّك + لوكيشن',
                                      style: const TextStyle(fontSize: 11.5, fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0F766E),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      minimumSize: const Size(0, 30),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (provider.isManager || provider.isAccountant || provider.canEditAnyData)
                            ElevatedButton.icon(
                              icon: const Icon(Icons.swap_horiz, size: 16),
                              label: Text(
                                client.nurseAssigned != null && client.nurseAssigned!.isNotEmpty
                                    ? 'تبديل مقدم الخدمة 🔄'
                                    : 'إسناد ممرض ➕',
                                style: const TextStyle(fontSize: 11, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.teal,
                                foregroundColor: Colors.white,
                                elevation: 0.5,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => SwapCaregiverDialog(client: client),
                                );
                              },
                            ),
                        ],
                      ),
                      Builder(builder: (_) {
                        final activeDisps = provider.getActiveDispatchesForClient(client.id);
                        if (activeDisps.isEmpty) return const SizedBox.shrink();
                        return Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.directions_car_filled_rounded, color: Color(0xFFB45309), size: 19),
                                  SizedBox(width: 6),
                                  Text(
                                    '🚗 دعوات تحرّك نشطة لهذه الحالة:',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF92400E)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ...activeDisps.map((d) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${d.nurseName} • ${d.statusArabic}',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () async {
                                        await provider.adminManualCheckInDispatch(
                                          dispatchId: d.id,
                                          reason: 'إثبات حضور يدوي من ملف الحالة',
                                        );
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('✅ تم إثبات حضور «${d.nurseName}» يدوياً بنجاح', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                              backgroundColor: const Color(0xFF059669),
                                            ),
                                          );
                                        }
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF059669),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        minimumSize: Size.zero,
                                      ),
                                      icon: const Icon(Icons.verified_user_rounded, size: 15),
                                      label: const Text('✅ إثبات حضور يدوي (إدارة)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                                    ),
                                  ],
                                ),
                              )),
                            ],
                          ),
                        );
                      }),
                      if (client.notes.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.notes, size: 20, color: Colors.grey),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'ملاحظات: ${client.notes}',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Weekly Service Days Card (view & 1-click cancel/restore unexecuted mid-week days)
              ClientWeeklyDaysCard(client: client),
              const SizedBox(height: 16),

              // 2. Financial & Accounting Ledger Card
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'الحسابات ومستحقات الخدمة',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                          ),
                          if (provider.canSetPrice)
                            TextButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => PricingDialog(client: client),
                                );
                              },
                              icon: const Icon(Icons.price_change_outlined, size: 18),
                              label: const Text('تعديل السعر واليومية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Service terms row
                      Row(
                        children: [
                          Expanded(
                            child: _buildDetailTile(
                              'نوع ونظام الوردية',
                              '${client.serviceTypeArabic} (${client.scheduleDescriptionArabic})',
                              Icons.access_time,
                              AppTheme.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildDetailTile(
                              'سعر العميل',
                              client.dailyPrice > 0 ? '${client.dailyPrice.toStringAsFixed(0)} ج.م' : 'غير مسعر',
                              Icons.monetization_on_outlined,
                              AppTheme.primaryLight,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildDetailTile(
                              'يومية الممرض',
                              client.nurseDailyPrice > 0 ? '${client.nurseDailyPrice.toStringAsFixed(0)} ج.م' : 'غير مسعر',
                              Icons.medical_services_outlined,
                              Colors.teal,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildDetailTile(
                              'الأيام المنقضية',
                              clientDays.isNotEmpty ? '$servedDaysCount يوم (شفتات مسجلة)' : '$servedDaysCount يوم',
                              Icons.event_available,
                              AppTheme.accent,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildDetailTile(
                              'تاريخ البدء',
                              client.startDate != null ? dateFormat.format(client.startDate!) : 'لم تبدأ بعد',
                              Icons.calendar_month,
                              Colors.blueGrey,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildDetailTile(
                              'تاريخ الإنهاء',
                              client.endDate != null ? dateFormat.format(client.endDate!) : 'مدة مفتوحة (مستمرة)',
                              Icons.event_busy,
                              client.endDate != null ? AppTheme.redDebt : Colors.teal,
                            ),
                          ),
                        ],
                      ),
                      if (client.status == 'active' && client.startDate != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: client.isOpenEnded ? Colors.teal.shade50 : Colors.indigo.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: client.isOpenEnded ? Colors.teal.shade200 : Colors.indigo.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                client.isOpenEnded ? Icons.all_inclusive : Icons.date_range,
                                size: 18,
                                color: client.isOpenEnded ? Colors.teal : Colors.indigo,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  client.isOpenEnded
                                      ? 'مدة الخدمة مفتوحة ومستمرة (منقضي $servedDaysCount يوم حتى الآن)'
                                      : 'التعاقد: ${client.totalContractDays ?? "-"} يوم (منقضي $servedDaysCount يوم | متبقي ${client.remainingContractDays ?? 0} يوم)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    color: client.isOpenEnded ? Colors.teal.shade900 : Colors.indigo.shade900,
                                  ),
                                ),
                              ),
                              if (provider.canStartService || provider.canEditClient || provider.isManager)
                                TextButton.icon(
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (_) => ExtendServiceDialog(client: client),
                                    );
                                  },
                                  icon: const Icon(Icons.update, size: 16, color: Colors.indigo),
                                  label: const Text(
                                    'تمديد / فتح المدة',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo),
                                  ),
                                  style: TextButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const Divider(height: 24),

                      // Billing summary box
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            if (client.openingBalance != 0) ...[
                              _buildAccountingRow(
                                client.openingBalance >= 0
                                    ? 'الرصيد الافتتاحي السابق (له رصيد مقدم):'
                                    : 'الرصيد الافتتاحي السابق (عليه مديونية سابقة):',
                                '${client.openingBalance >= 0 ? '+' : ''}${client.openingBalance.toStringAsFixed(0)} ج.م',
                                isBold: true,
                                color: client.openingBalance >= 0 ? Colors.green.shade800 : Colors.red.shade800,
                              ),
                              const SizedBox(height: 8),
                            ],
                            _buildAccountingRow(
                              clientDays.isNotEmpty
                                  ? 'إجمالي قيمة الخدمة المستحقة ($servedDaysCount يوم شفتات مسجلة):'
                                  : 'إجمالي قيمة الخدمة المستحقة ($servedDaysCount يوم × ${client.dailyPrice.toStringAsFixed(0)} ج.م):',
                              '${totalAccruedCost.toStringAsFixed(0)} ج.م',
                              isBold: false,
                            ),
                            const SizedBox(height: 8),
                            _buildAccountingRow(
                              'إجمالي المدفوعات والتحصيلات المستلمة من العميل:',
                              '${totalPaid.toStringAsFixed(0)} ج.م',
                              isBold: false,
                              color: AppTheme.accent,
                            ),
                            const Divider(height: 18),
                            // Net Balance
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  balance < -0.01
                                      ? '⚠️ عليه للشركة (متأخر):'
                                      : (balance > 0.01 ? '✅ له رصيد مقدم لدى الشركة:' : '✅ حالة الحساب:'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: balance < -0.01 ? AppTheme.redDebt : (balance > 0.01 ? AppTheme.greenCredit : Colors.grey),
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                                Text(
                                  balance < -0.01
                                      ? '${balance.abs().toStringAsFixed(0)} ج.م'
                                      : (balance > 0.01 ? '${balance.toStringAsFixed(0)} ج.م' : 'خالص (0 ج.م)'),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: balance < 0 ? AppTheme.redDebt : (balance > 0 ? AppTheme.greenCredit : Colors.grey),
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Company Profit from Price Difference Box
                      if (client.dailyPrice > 0 || client.nurseDailyPrice > 0 || clientDays.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF10B981)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    '💎 تصفية مكسب الشركة من فرق السعر:',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF047857), fontFamily: 'Cairo'),
                                  ),
                                  Text(
                                    '${client.dailyCompanyProfit.toStringAsFixed(0)} ج.م / يوم',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF047857), fontFamily: 'Cairo'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              _buildAccountingRow(
                                'إجمالي تعاقد العميل المنقضي:',
                                '${totalAccruedCost.toStringAsFixed(0)} ج.م',
                              ),
                              const SizedBox(height: 4),
                              _buildAccountingRow(
                                clientDays.isNotEmpty
                                    ? 'إجمالي أجر وتكلفة التمريض (عن الشفتات المسجلة):'
                                    : 'إجمالي أجر وتكلفة التمريض ($servedDaysCount يوم × ${client.nurseDailyPrice.toStringAsFixed(0)} ج.م):',
                                '${totalNurseCost.toStringAsFixed(0)} ج.م',
                              ),
                              const Divider(height: 12),
                              _buildAccountingRow(
                                'إجمالي أرباح ومكسب الشركة من الحالة حتى الآن:',
                                '${companyProfit.toStringAsFixed(0)} ج.م',
                                isBold: true,
                                color: const Color(0xFF047857),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // --- سجل أيام الخدمة والشفتات (أيام العميل والتمريض المتغيرة) ---
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.event_note, color: AppTheme.primary),
                              const SizedBox(width: 8),
                              Text(
                                'سجل أيام الخدمة والشفتات ($servedDaysCount يوم)',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (_) => ActivateWeeklyServiceDialog(client: client),
                                  );
                                },
                                icon: const Icon(Icons.flash_on, size: 16),
                                label: const Text('تفعيل الأسبوع ⚡', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.deepPurple,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (_) => AddServiceDayDialog(client: client),
                                  );
                                },
                                icon: const Icon(Icons.add_circle_outline, size: 16),
                                label: const Text('تسجيل ورديات / أيام', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Per-Caregiver Financial Breakdown Cards (shows every caregiver who worked on this client!)
                      Builder(
                        builder: (context) {
                          final breakdown = provider.getClientCaregiversFinancialBreakdown(client.id);
                          if (breakdown.isEmpty && nurseDaysMap.isEmpty) return const SizedBox.shrink();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '👩‍⚕️ كروت حسابات مقدمي الخدمة على هذه الحالة (${breakdown.length} كادر):',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), fontFamily: 'Cairo'),
                              ),
                              const SizedBox(height: 8),
                              ...breakdown.map((rec) {
                                final nName = rec['nurseName'] as String;
                                final isCur = rec['isCurrentAssigned'] == true;
                                final nDays = rec['daysCount'] as int;
                                final nEarned = rec['earned'] as double;
                                final nAdv = rec['advances'] as double;
                                final nPay = rec['payouts'] as double;
                                final nOverall = rec['overallRemaining'] as double;
                                final otherClients = rec['otherClients'] as List<String>;
                                final bool isWide = MediaQuery.of(context).size.width >= 750;
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: EdgeInsets.all(isWide ? 16 : 12),
                                  decoration: BoxDecoration(
                                    color: isCur ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isCur ? const Color(0xFF34D399) : const Color(0xFFFCD34D),
                                      width: 1.4,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.badge_rounded, size: isWide ? 22 : 18, color: isCur ? const Color(0xFF047857) : const Color(0xFFB45309)),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              nName,
                                              style: TextStyle(fontSize: isWide ? 16 : 14, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: const Color(0xFF0F172A)),
                                            ),
                                          ),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: isWide ? 12 : 8, vertical: isWide ? 4 : 2),
                                            decoration: BoxDecoration(
                                              color: isCur ? const Color(0xFF047857) : const Color(0xFFD97706),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              isCur ? 'الحالي ✓' : 'سابق',
                                              style: TextStyle(fontSize: isWide ? 12.5 : 10.5, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'Cairo'),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: isWide ? 14 : 8,
                                        runSpacing: 6,
                                        children: [
                                          Text('📅 $nDays يوم هنا', style: TextStyle(fontSize: isWide ? 14 : 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: const Color(0xFF1D4ED8))),
                                          Text('• أجر هنا: ${nEarned.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: isWide ? 14 : 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: const Color(0xFF0F766E))),
                                          if (nAdv > 0)
                                            Text('• سلف هنا: ${nAdv.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: isWide ? 14 : 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: const Color(0xFFB45309))),
                                          if (nPay > 0)
                                            Text('• منصرف هنا: ${nPay.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: isWide ? 14 : 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: const Color(0xFF6D28D9))),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 14,
                                        runSpacing: 4,
                                        alignment: WrapAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'صافي حساب الكادر الآن: ${nOverall > 0.5 ? "له ${nOverall.toStringAsFixed(0)} ج.م" : (nOverall < -0.5 ? "عليه ${nOverall.abs().toStringAsFixed(0)} ج.م" : "خالص 0 ج.م ✓")}',
                                            style: TextStyle(
                                              fontSize: isWide ? 14.5 : 12.5,
                                              fontWeight: FontWeight.w900,
                                              fontFamily: 'Cairo',
                                              color: nOverall > 0.5 ? const Color(0xFFB45309) : (nOverall < -0.5 ? const Color(0xFFDC2626) : const Color(0xFF047857)),
                                            ),
                                          ),
                                          if (otherClients.isNotEmpty)
                                            Text(
                                              'عملاء آخرون: ${otherClients.join(" • ")}',
                                              style: TextStyle(fontSize: isWide ? 13 : 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: const Color(0xFF475569)),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }),
                              const SizedBox(height: 10),
                            ],
                          );
                        },
                      ),

                      if (provider.canDistributeShifts) ...[
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0F766E),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ShiftDistributionScreen(initialClientId: client.id),
                                ),
                              );
                            },
                            icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                            label: const Text(
                              'فتح دفتر توزيع الورديات اليومي (تبديل الممرضات يوم بيوم بأجور مختلفة) 📅',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Days List or Empty info
                      if (clientDays.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFA7F3D0)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF059669), size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'ورديات هذه الحالة مؤكدة وتُحتسب تلقائياً كل يوم وفق التقويم ($servedDaysCount يوم حتى الآن) بدون حاجة لأي تأكيد يومي.\nعند حدوث تغيير في الممرض أو الأجر أو يوم إجازة فقط، افتح «دفتر توزيع الورديات اليومي» أعلاه لتعديل ذلك اليوم.',
                                  style: const TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF065F46), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        // تجميع أيام الخدمة حسب التاريخ لإظهار الممرضتين معاً في كارت واحد واضح في أي يوم تبديل + زر تعديل مباشر للاثنين!
                        Builder(
                          builder: (context) {
                            final canEditDay = provider.canEditAnyData ||
                                provider.isManager ||
                                provider.isAccountant ||
                                provider.isFollowup;
                            final Map<String, List<ServiceDayModel>> byDateMap = {};
                            for (final d in clientDays) {
                              final dk =
                                  '${d.date.year}-${d.date.month.toString().padLeft(2, '0')}-${d.date.day.toString().padLeft(2, '0')}';
                              byDateMap.putIfAbsent(dk, () => []).add(d);
                            }
                            final dateKeys = byDateMap.keys.toList()..sort((a, b) => b.compareTo(a));

                            String endingNurseForKey(String dk) {
                              final list = byDateMap[dk]!;
                              if (list.length > 1) {
                                final inc = list.where((x) => x.handoverRole == 'incoming').firstOrNull;
                                if (inc != null) return inc.nurseName;
                              }
                              return list.first.nurseName;
                            }

                            final bool isWide = MediaQuery.of(context).size.width >= 750;
                            final double dateFs = isWide ? 16.0 : 13.5;
                            final double badgeFs = isWide ? 13.0 : 11.0;
                            final double metricFs = isWide ? 14.0 : 12.0;
                            final double noteFs = isWide ? 13.0 : 11.0;
                            final EdgeInsets badgePad = EdgeInsets.symmetric(
                              horizontal: isWide ? 10 : 7,
                              vertical: isWide ? 4 : 2.5,
                            );

                            return Column(
                              children: List.generate(dateKeys.length, (gIdx) {
                                final dk = dateKeys[gIdx];
                                final group = byDateMap[dk]!;
                                final prevDateKey = (gIdx + 1 < dateKeys.length) ? dateKeys[gIdx + 1] : null;
                                final prevDayNurse = prevDateKey != null ? endingNurseForKey(prevDateKey) : null;

                                // CASE 1: Explicit 2-nurse split handover day (outgoing + incoming on same date)
                                if (group.length >= 2) {
                                  final outDay = group.where((x) => x.handoverRole == 'outgoing').firstOrNull ?? group.last;
                                  final inDay = group.where((x) => x.handoverRole == 'incoming').firstOrNull ?? group.first;
                                  final totalClientPrice = outDay.clientPrice + inDay.clientPrice;
                                  final totalNursesPay = outDay.nursePrice + inDay.nursePrice;
                                  final totalProfit = totalClientPrice - totalNursesPay;

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: EdgeInsets.all(isWide ? 16 : 12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF5F3FF),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: const Color(0xFF8B5CF6), width: 1.6),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            CircleAvatar(
                                              radius: isWide ? 21 : 17,
                                              backgroundColor: const Color(0xFFEDE9FE),
                                              child: Icon(Icons.swap_horiz_rounded, color: const Color(0xFF6D28D9), size: isWide ? 24 : 20),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Wrap(
                                                spacing: isWide ? 10 : 6,
                                                runSpacing: 6,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    dateFormat.format(inDay.date),
                                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: dateFs, fontFamily: 'Cairo', color: const Color(0xFF0F172A)),
                                                  ),
                                                  Container(
                                                    padding: badgePad,
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF6D28D9),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      '🔄 يوم تبديل (ممرضتان في نفس اليوم)',
                                                      style: TextStyle(fontSize: badgeFs, color: Colors.white, fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: badgePad,
                                                    decoration: BoxDecoration(
                                                      color: Colors.blue.shade50,
                                                      borderRadius: BorderRadius.circular(8),
                                                      border: Border.all(color: Colors.blue.shade200),
                                                    ),
                                                    child: Text(
                                                      inDay.shiftTypeArabic,
                                                      style: TextStyle(fontSize: badgeFs, color: Colors.blue.shade900, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (canEditDay) ...[
                                              TextButton.icon(
                                                onPressed: () {
                                                  showDialog(
                                                    context: context,
                                                    builder: (_) => EditServiceDayDialog(
                                                      serviceDay: inDay,
                                                      client: client,
                                                      initialEnableHandoverSplit: true,
                                                      pairedOutgoingDay: outDay,
                                                      pairedIncomingDay: inDay,
                                                    ),
                                                  );
                                                },
                                                icon: Icon(Icons.edit_rounded, size: isWide ? 18 : 15, color: const Color(0xFF6D28D9)),
                                                label: Text('تعديل التبديل', style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 13 : 11, fontWeight: FontWeight.w900, color: const Color(0xFF6D28D9))),
                                                style: TextButton.styleFrom(
                                                  backgroundColor: Colors.white,
                                                  padding: EdgeInsets.symmetric(horizontal: isWide ? 12 : 8, vertical: isWide ? 8 : 4),
                                                  minimumSize: Size.zero,
                                                ),
                                              ),
                                              IconButton(
                                                icon: Icon(Icons.delete_outline, color: Colors.redAccent, size: isWide ? 23 : 20),
                                                tooltip: 'إلغاء هذا اليوم',
                                                onPressed: () async {
                                                  final action = await showDeleteServiceDayDialog(
                                                    context: context,
                                                    provider: provider,
                                                    client: client,
                                                    date: inDay.date,
                                                    clientPrice: totalClientPrice,
                                                    nursePrice: totalNursesPay,
                                                    nurseName: '${outDay.nurseName} / ${inDay.nurseName}',
                                                    isExplicitManualRecord: true,
                                                  );
                                                  if (action == null || action == DeleteServiceDayAction.cancel) return;
                                                  if (action == DeleteServiceDayAction.markDayOffRefund) {
                                                    await provider.markClientDayOff(
                                                      clientId: client.id,
                                                      date: inDay.date,
                                                      notes: 'إلغاء يوم تبديل وردية (رد ${totalClientPrice.toStringAsFixed(0)} ج لرصيد العميل)',
                                                    );
                                                  } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
                                                    await provider.cancelServiceDayWithoutIncreasingClientBalance(
                                                      clientId: client.id,
                                                      date: inDay.date,
                                                      notes: 'إلغاء يوم تبديل بدون زيادة رصيد العميل (وهدان)',
                                                    );
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            'تم حذف يوم ${dateFormat.format(inDay.date)} بدون زيادة رصيد ${client.name} ✓',
                                                            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                          ),
                                                          backgroundColor: const Color(0xFFD97706),
                                                        ),
                                                      );
                                                    }
                                                  } else if (action == DeleteServiceDayAction.removeManualOverrideOnly) {
                                                    await provider.deleteServiceDay(outDay.id, markAsDayOff: false);
                                                    await provider.deleteServiceDay(inDay.id, markAsDayOff: false);
                                                  }
                                                },
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        // 1) Outgoing Nurse Box
                                        Container(
                                          padding: EdgeInsets.symmetric(horizontal: isWide ? 14 : 10, vertical: isWide ? 10 : 7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFFBEB),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: const Color(0xFFFCD34D)),
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                padding: badgePad,
                                                decoration: BoxDecoration(color: const Color(0xFFB45309), borderRadius: BorderRadius.circular(6)),
                                                child: Text('1) تسليم (المغادرة)', style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 12.5 : 10.5, fontWeight: FontWeight.bold, color: Colors.white)),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  '${outDay.nurseName}${outDay.timeRangeDisplay.isNotEmpty ? "  •  🕒 ${outDay.timeRangeDisplay}" : ""}',
                                                  style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 14.5 : 12.5, fontWeight: FontWeight.w900, color: const Color(0xFF78350F)),
                                                ),
                                              ),
                                              Text(
                                                'أجرها: ${outDay.nursePrice.toStringAsFixed(0)} ج.م',
                                                style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 14.5 : 12.5, fontWeight: FontWeight.w900, color: const Color(0xFFB45309)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        // 2) Incoming Nurse Box
                                        Container(
                                          padding: EdgeInsets.symmetric(horizontal: isWide ? 14 : 10, vertical: isWide ? 10 : 7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFECFDF5),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: const Color(0xFF6EE7B7)),
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                padding: badgePad,
                                                decoration: BoxDecoration(color: const Color(0xFF047857), borderRadius: BorderRadius.circular(6)),
                                                child: Text('2) استلام (الجديدة)', style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 12.5 : 10.5, fontWeight: FontWeight.bold, color: Colors.white)),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  '${inDay.nurseName}${inDay.timeRangeDisplay.isNotEmpty ? "  •  🕒 ${inDay.timeRangeDisplay}" : ""}',
                                                  style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 14.5 : 12.5, fontWeight: FontWeight.w900, color: const Color(0xFF065F46)),
                                                ),
                                              ),
                                              Text(
                                                'أجرها: ${inDay.nursePrice.toStringAsFixed(0)} ج.م',
                                                style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 14.5 : 12.5, fontWeight: FontWeight.w900, color: const Color(0xFF047857)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: isWide ? 14 : 10,
                                          runSpacing: 6,
                                          children: [
                                            Container(
                                              padding: badgePad,
                                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFCBD5E1))),
                                              child: Text('سعر العميل (يوم واحد): ${totalClientPrice.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: metricFs, fontWeight: FontWeight.w900, color: const Color(0xFF334155), fontFamily: 'Cairo')),
                                            ),
                                            Container(
                                              padding: badgePad,
                                              decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFFDBA74))),
                                              child: Text('إجمالي أجر الممرضتين: ${totalNursesPay.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: metricFs, fontWeight: FontWeight.w900, color: const Color(0xFFC2410C), fontFamily: 'Cairo')),
                                            ),
                                            Container(
                                              padding: badgePad,
                                              decoration: BoxDecoration(
                                                color: totalProfit >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: totalProfit >= 0 ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5)),
                                              ),
                                              child: Text('مكسب اليوم: ${totalProfit.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: metricFs, fontWeight: FontWeight.w900, color: totalProfit >= 0 ? const Color(0xFF047857) : Colors.red, fontFamily: 'Cairo')),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                // CASE 2 & 3: Single record on date (auto-detects transition from previous day!)
                                final day = group.first;
                                final bool isTransitionDay = prevDayNurse != null &&
                                    prevDayNurse.trim().isNotEmpty &&
                                    day.nurseName.trim().isNotEmpty &&
                                    !provider.isNurseNameMatch(prevDayNurse, day.nurseName);

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: EdgeInsets.all(isWide ? 16 : 12),
                                  decoration: BoxDecoration(
                                    color: isTransitionDay ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isTransitionDay ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0),
                                      width: isTransitionDay ? 1.6 : 1.1,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      CircleAvatar(
                                        radius: isWide ? 22 : 18,
                                        backgroundColor: isTransitionDay
                                            ? const Color(0xFFFEF3C7)
                                            : AppTheme.primary.withValues(alpha: 0.12),
                                        child: Icon(
                                          isTransitionDay ? Icons.swap_horiz_rounded : Icons.event_available,
                                          color: isTransitionDay ? const Color(0xFFB45309) : AppTheme.primary,
                                          size: isWide ? 24 : 20,
                                        ),
                                      ),
                                      SizedBox(width: isWide ? 14 : 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              spacing: isWide ? 10 : 6,
                                              runSpacing: 6,
                                              children: [
                                                Text(
                                                  dateFormat.format(day.date),
                                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: dateFs, fontFamily: 'Cairo', color: const Color(0xFF0F172A)),
                                                ),
                                                if (isTransitionDay)
                                                  Container(
                                                    padding: badgePad,
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFB45309),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      '🔄 يوم تبديل',
                                                      style: TextStyle(fontSize: badgeFs, color: Colors.white, fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                                                    ),
                                                  ),
                                                Container(
                                                  padding: badgePad,
                                                  decoration: BoxDecoration(
                                                    color: Colors.blue.shade50,
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(color: Colors.blue.shade200),
                                                  ),
                                                  child: Text(
                                                    day.shiftTypeArabic,
                                                    style: TextStyle(fontSize: badgeFs, color: Colors.blue.shade900, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                  ),
                                                ),
                                                if (isTransitionDay) ...[
                                                  Container(
                                                    padding: badgePad,
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFEF3C7),
                                                      borderRadius: BorderRadius.circular(8),
                                                      border: Border.all(color: const Color(0xFFF59E0B)),
                                                    ),
                                                    child: Text(
                                                      'تسليم: $prevDayNurse',
                                                      style: TextStyle(fontSize: badgeFs, color: const Color(0xFF92400E), fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                                                    ),
                                                  ),
                                                  Text('←', style: TextStyle(fontSize: badgeFs + 2, fontWeight: FontWeight.w900, color: const Color(0xFFB45309))),
                                                ],
                                                Container(
                                                  padding: badgePad,
                                                  decoration: BoxDecoration(
                                                    color: Colors.teal.shade50,
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(color: Colors.teal.shade200),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(Icons.badge, size: isWide ? 15 : 12, color: Colors.teal),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        isTransitionDay ? 'استلام: ${day.nurseName}' : day.nurseName,
                                                        style: TextStyle(fontSize: badgeFs, color: Colors.teal.shade900, fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (day.timeRangeDisplay.isNotEmpty)
                                                  Container(
                                                    padding: badgePad,
                                                    decoration: BoxDecoration(
                                                      color: Colors.purple.shade50,
                                                      borderRadius: BorderRadius.circular(8),
                                                      border: Border.all(color: Colors.purple.shade200),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.access_time_rounded, size: isWide ? 15 : 12, color: Colors.purple),
                                                        const SizedBox(width: 4),
                                                        Text(
                                                          day.timeRangeDisplay,
                                                          style: TextStyle(fontSize: badgeFs, color: Colors.purple.shade900, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                if (day.hasGpsCheckIn)
                                                  InkWell(
                                                    onTap: () => LocationService.openMapUrl(day.checkInMapsUrl!),
                                                    child: Container(
                                                      padding: badgePad,
                                                      decoration: BoxDecoration(
                                                        color: Colors.green.shade50,
                                                        borderRadius: BorderRadius.circular(8),
                                                        border: Border.all(color: Colors.green.shade300),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Icon(Icons.location_on, size: isWide ? 15 : 12, color: Colors.green),
                                                          const SizedBox(width: 4),
                                                          Text('حضور GPS 📍', style: TextStyle(fontSize: badgeFs, color: Colors.green.shade800, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                if (day.hasGpsCheckOut)
                                                  InkWell(
                                                    onTap: () => LocationService.openMapUrl(day.checkOutMapsUrl!),
                                                    child: Container(
                                                      padding: badgePad,
                                                      decoration: BoxDecoration(
                                                        color: Colors.blue.shade50,
                                                        borderRadius: BorderRadius.circular(8),
                                                        border: Border.all(color: Colors.blue.shade300),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Icon(Icons.flag_rounded, size: isWide ? 15 : 12, color: Colors.blue),
                                                          const SizedBox(width: 4),
                                                          Text('انصراف GPS 🏁', style: TextStyle(fontSize: badgeFs, color: Colors.blue.shade800, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            SizedBox(height: isWide ? 10 : 6),
                                            Wrap(
                                              spacing: isWide ? 12 : 8,
                                              runSpacing: 6,
                                              children: [
                                                Container(
                                                  padding: EdgeInsets.symmetric(horizontal: isWide ? 10 : 7, vertical: isWide ? 4 : 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(color: const Color(0xFFCBD5E1)),
                                                  ),
                                                  child: Text('سعر العميل: ${day.clientPrice.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: metricFs, fontWeight: FontWeight.w900, color: const Color(0xFF334155), fontFamily: 'Cairo')),
                                                ),
                                                Container(
                                                  padding: EdgeInsets.symmetric(horizontal: isWide ? 10 : 7, vertical: isWide ? 4 : 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFFFF7ED),
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(color: const Color(0xFFFDBA74)),
                                                  ),
                                                  child: Text('يومية الممرض: ${day.nursePrice.toStringAsFixed(0)} ج.م', style: TextStyle(fontSize: metricFs, fontWeight: FontWeight.w900, color: const Color(0xFFC2410C), fontFamily: 'Cairo')),
                                                ),
                                                Container(
                                                  padding: EdgeInsets.symmetric(horizontal: isWide ? 10 : 7, vertical: isWide ? 4 : 2),
                                                  decoration: BoxDecoration(
                                                    color: day.companyDayProfit >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(color: day.companyDayProfit >= 0 ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5)),
                                                  ),
                                                  child: Text(
                                                    'مكسب اليوم: ${day.companyDayProfit.toStringAsFixed(0)} ج.م',
                                                    style: TextStyle(fontSize: metricFs, fontWeight: FontWeight.w900, color: day.companyDayProfit >= 0 ? const Color(0xFF047857) : Colors.red, fontFamily: 'Cairo'),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (day.notes.isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                'ملاحظة: ${day.notes}',
                                                style: TextStyle(fontSize: noteFs, color: const Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (canEditDay) ...[
                                        if (isTransitionDay)
                                          TextButton.icon(
                                            onPressed: () {
                                              showDialog(
                                                context: context,
                                                builder: (_) => EditServiceDayDialog(
                                                  serviceDay: day,
                                                  client: client,
                                                  initialEnableHandoverSplit: true,
                                                  initialOutgoingNurseName: prevDayNurse,
                                                  initialIncomingNurseName: day.nurseName,
                                                ),
                                              );
                                            },
                                            icon: Icon(Icons.swap_horiz_rounded, size: isWide ? 18 : 15, color: const Color(0xFFB45309)),
                                            label: Text('تعديل التبديل والساعات', style: TextStyle(fontFamily: 'Cairo', fontSize: isWide ? 13 : 11, fontWeight: FontWeight.w900, color: const Color(0xFFB45309))),
                                            style: TextButton.styleFrom(
                                              backgroundColor: Colors.white,
                                              padding: EdgeInsets.symmetric(horizontal: isWide ? 12 : 8, vertical: isWide ? 8 : 4),
                                              minimumSize: Size.zero,
                                            ),
                                          ),
                                        IconButton(
                                          icon: Icon(Icons.edit_outlined, color: Colors.blue, size: isWide ? 23 : 20),
                                          tooltip: 'تعديل الوردية أو تبديل الممرض',
                                          onPressed: () {
                                            showDialog(
                                              context: context,
                                              builder: (_) => EditServiceDayDialog(
                                                serviceDay: day,
                                                client: client,
                                              ),
                                            );
                                          },
                                        ),
                                        IconButton(
                                          icon: Icon(Icons.delete_outline, color: Colors.redAccent, size: isWide ? 23 : 20),
                                          tooltip: 'حذف / إلغاء هذا اليوم',
                                          onPressed: () async {
                                            final action = await showDeleteServiceDayDialog(
                                              context: context,
                                              provider: provider,
                                              client: client,
                                              date: day.date,
                                              clientPrice: day.clientPrice,
                                              nursePrice: day.nursePrice,
                                              nurseName: day.nurseName,
                                              isExplicitManualRecord: true,
                                            );
                                            if (action == null || action == DeleteServiceDayAction.cancel) return;
                                            if (action == DeleteServiceDayAction.markDayOffRefund) {
                                              await provider.deleteServiceDay(day.id, markAsDayOff: true);
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'تم إلغاء يوم ${dateFormat.format(day.date)} ← زاد رصيد ${client.name} بمبلغ +${day.clientPrice.toStringAsFixed(0)} ج.م وخُصم ${day.nursePrice.toStringAsFixed(0)} ج.م من ${day.nurseName}',
                                                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                    ),
                                                    backgroundColor: const Color(0xFF059669),
                                                  ),
                                                );
                                              }
                                            } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
                                              await provider.cancelServiceDayWithoutIncreasingClientBalance(
                                                clientId: client.id,
                                                date: day.date,
                                                notes: 'إلغاء يوم خدمة بدون زيادة رصيد العميل (وهدان)',
                                              );
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'تم حذف يوم ${dateFormat.format(day.date)} بدون زيادة رصيد ${client.name} ✓',
                                                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                    ),
                                                    backgroundColor: const Color(0xFFD97706),
                                                  ),
                                                );
                                              }
                                            } else if (action == DeleteServiceDayAction.removeManualOverrideOnly) {
                                              await provider.deleteServiceDay(day.id, markAsDayOff: false);
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'تم حذف التعديل اليدوي فقط ليوم ${dateFormat.format(day.date)} (يبقى اليوم محسوباً تلقائياً في العقد بدون زيادة الرصيد)',
                                                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                    ),
                                                    backgroundColor: Colors.blueGrey.shade700,
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 3. Payment Receipts Ledger
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'سجل المقبوضات والدفعات المستلمة',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                          ),
                          if (provider.canRecordPayment)
                            ElevatedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => PaymentDialog(preSelectedClient: client),
                                );
                              },
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('تسجيل تحصيل', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.accent,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (clientPayments.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(
                            child: Text(
                              'لا توجد دفعات مسجلة لهذا العميل حتى الآن',
                              style: TextStyle(color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                          ),
                        )
                      else
                        ...clientPayments.map((p) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: AppTheme.accent.withOpacity(0.15),
                                    child: const Icon(Icons.check, color: AppTheme.accent, size: 18),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              '${p.amount.toStringAsFixed(0)} ج.م',
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, fontFamily: 'Cairo'),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: Colors.blueGrey.shade200),
                                              ),
                                              child: Text(
                                                p.channelShortArabic,
                                                style: TextStyle(fontSize: 10, fontFamily: 'Cairo', color: Colors.blueGrey.shade900, fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (p.notes.isNotEmpty)
                                          Text(
                                            p.notes,
                                            style: TextStyle(fontSize: 11, color: Color(0xFF1E293B), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                          ),
                                        Text(
                                          'التاريخ: ${dateFormat.format(p.paymentDate)} | المستلم: ${p.receivedBy}',
                                          style: const TextStyle(fontSize: 10, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (provider.canEditAnyData)
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                                      onPressed: () => provider.deletePayment(p.id),
                                    ),
                                ],
                              ),
                            )),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 4. Action Buttons Footer
              Row(
                children: [
                  // Start Service button (for Shimaa or Wahdan)
                  if (client.startDate == null && provider.canStartService)
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (_) => StartServiceDialog(client: client),
                          );
                        },
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('بدء الخدمة الآن', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accent,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  // Extend or Open Duration (when client requests extension)
                  if (client.status == 'active' && (provider.canStartService || provider.canEditClient || provider.isManager)) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (_) => ExtendServiceDialog(client: client),
                          );
                        },
                        icon: const Icon(Icons.update),
                        label: const Text('تمديد / فتح المدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigo,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  // Stop Service button (for Zezo or Wahdan if client defaults)
                  if (client.status == 'active' && provider.canEndService) ...[
                    if (client.startDate == null && provider.canStartService) const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (_) => StopServiceDialog(client: client),
                          );
                        },
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: const Text('إنهاء الخدمة لتعثر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.redDebt,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailTile(String title, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 10, color: Color(0xFF1E293B), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            val,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color, fontFamily: 'Cairo'),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildAccountingRow(String label, String value, {bool isBold = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.bold : FontWeight.bold,
              color: const Color(0xFF475569),
              fontFamily: 'Cairo',
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.bold,
            color: color ?? const Color(0xFF0F172A),
            fontFamily: 'Cairo',
          ),
        ),
      ],
    );
  }

  Widget _buildStatusChip(String status, String arabic) {
    Color bg;
    Color text;

    switch (status) {
      case 'active':
        bg = const Color(0xFFE0F2FE);
        text = const Color(0xFF0369A1);
        break;
      case 'stopped_by_accountant':
        bg = const Color(0xFFFEE2E2);
        text = const Color(0xFFB91C1C);
        break;
      case 'pending_pricing':
        bg = const Color(0xFFFEF3C7);
        text = const Color(0xFFB45309);
        break;
      case 'ready_to_start':
        bg = const Color(0xFFECFDF5);
        text = const Color(0xFF047857);
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        text = const Color(0xFF475569);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        arabic,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: text, fontFamily: 'Cairo'),
      ),
    );
  }
}
