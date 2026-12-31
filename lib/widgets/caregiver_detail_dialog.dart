import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import 'add_edit_caregiver_dialog.dart';
import 'caregiver_classification_dialog.dart';
import 'caregiver_status_dates_dialog.dart';
import 'caregiver_matrix_ledger_dialog.dart';
import 'nurse_account_dialog.dart';
import '../services/location_service.dart';
import '../services/pdf_print_service.dart';
import '../services/whatsapp_service.dart';
import '../screens/nurse_portal_screen.dart';
import '../utils/arabic_date_format.dart';

class CaregiverDetailDialog extends StatelessWidget {
  final CaregiverModel caregiver;

  const CaregiverDetailDialog({super.key, required this.caregiver});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final caregiver = provider.getEffectiveCaregiver(this.caregiver);
    final canEdit = provider.canManageCaregivers;
    final isZezo = provider.currentUser?.username == 'zezo';
    final currentCase = provider.getCaregiverCurrentCase(caregiver.name);
    final pastClients = provider.getCaregiverPastClients(caregiver.name);
    final dateFormat = ArabicDateFmt.date;

    final isMobile = MediaQuery.of(context).size.width < 600;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 680,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          padding: EdgeInsets.all(isMobile ? 14 : 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Header
            Row(
              children: [
                // Avatar with Rating
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: caregiver.isBlocked
                          ? Colors.red.shade100
                          : (currentCase != null || caregiver.isCurrentlyWorking
                              ? Colors.green.shade100
                              : AppTheme.primary.withOpacity(0.12)),
                      child: Icon(
                        caregiver.isBlocked ? Icons.person_off : Icons.medical_services_rounded,
                        color: caregiver.isBlocked
                            ? Colors.red
                            : (currentCase != null || caregiver.isCurrentlyWorking ? Colors.green : AppTheme.primary),
                        size: 32,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star, size: 10, color: Colors.white),
                          const SizedBox(width: 2),
                          Text(
                            caregiver.rating.toStringAsFixed(0),
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'Cairo'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            caregiver.name,
                            style: TextStyle(fontSize: isMobile ? 16 : 19, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                          ),
                          // Code Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.indigo.shade200),
                            ),
                            child: Text(
                              caregiver.code,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.indigo),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        caregiver.qualification.isNotEmpty ? caregiver.qualification : 'مقدم خدمة ورعاية صحية',
                        style: TextStyle(fontSize: 13, color: Color(0xFF1E293B), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.grey),
                ),
              ],
            ),
            const Divider(height: 24),

            // Read-only indicator for Zezo
            if (isZezo) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.visibility, color: Colors.amber, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'وضع الاطلاع فقط: مصرح لحساب أ/ زيزو الاطلاع والمراجعة الكاملة بدون تعديل.',
                        style: TextStyle(fontSize: 12, fontFamily: 'Cairo', color: Color(0xFF78350F), fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Status Banner: Currently working OR Blocked OR Available
            if (caregiver.isBlocked) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade300),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'مقدم الخدمة محظور حالياً (Blacklisted)',
                            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontFamily: 'Cairo', fontSize: 13),
                          ),
                          Text(
                            'سبب الحظر: ${caregiver.blockReason ?? "مشاكل في العمل"}',
                            style: TextStyle(color: Colors.red.shade900, fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (currentCase != null || caregiver.isCurrentlyWorking) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, color: Colors.green, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'شغال معانا الآن وفي حالة قائمة:',
                            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontFamily: 'Cairo', fontSize: 13),
                          ),
                          Text(
                            'اسم الحالة: ${currentCase ?? caregiver.currentClientName ?? "حالة نشطة"}',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF14532D), fontFamily: 'Cairo', fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.event_available, color: Colors.blue, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'متاح للتشغيل واستلام حالات جديدة',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue, fontFamily: 'Cairo', fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],

            // Scrollable Details
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Field GPS Live Location Banner
                    if (caregiver.hasLocation) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.green.shade300),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.my_location_rounded, color: Colors.green, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'وسم موقع GPS 📍 (مباشر وموثق)',
                                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF14532D)),
                                  ),
                                  Text(
                                    'إحداثيات فعلية • دقة الموقع: ±' + (caregiver.lastLocationAccuracy?.toStringAsFixed(0) ?? '10') + 'م • التوقيت: ' + (caregiver.lastLocationUpdate != null ? ArabicDateFmt.dateTime.format(caregiver.lastLocationUpdate!) : ''),
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.green.shade800, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () => LocationService.openMapUrl(caregiver.locationMapsUrl!),
                                  icon: const Icon(Icons.map, size: 16),
                                  label: const Text('فتح الخريطة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green.shade700,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                                InkWell(
                                  onTap: () async {
                                    final provider = context.read<AppProvider>();
                                    await provider.clearCaregiverLocation(caregiver.id);
                                    if (context.mounted) {
                                      Navigator.pop(context);
                                    }
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text(
                                      'مسح الموقع 🗑️',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.red, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.location_off_outlined, color: Color(0xFFB45309), size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'لم يسجل حضور بالـ GPS من هاتفه بعد ⏳',
                                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF92400E)),
                                  ),
                                  Text(
                                    caregiver.currentClientName != null
                                        ? 'الحالة المسكن عليها: ${caregiver.currentClientName}'
                                        : 'المنطقة السكنية: ${caregiver.residenceArea.isNotEmpty ? caregiver.residenceArea : "غير محددة"}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                            if (caregiver.currentClientName != null)
                              ElevatedButton.icon(
                                onPressed: () {
                                  final provider = context.read<AppProvider>();
                                  final client = provider.clients.where((c) => provider.isNurseNameMatch(c.name, caregiver.currentClientName!)).firstOrNull;
                                  final query = client != null && client.address.isNotEmpty ? client.address : caregiver.currentClientName!;
                                  LocationService.openMapUrl('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}');
                                },
                                icon: const Icon(Icons.local_hospital_outlined, size: 14),
                                label: const Text('مقر الحالة 🏥', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.indigo.shade700,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    // Grid / Cards for Key Properties
                    Row(
                      children: [
                        // Shift preference
                        Expanded(
                          child: _buildInfoCard(
                            title: 'نظام العمل',
                            value: caregiver.shiftPreferenceArabic,
                            icon: Icons.timelapse,
                            iconColor: Colors.teal,
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Daily rate
                        Expanded(
                          child: _buildInfoCard(
                            title: 'السعر الافتراضي لليوم',
                            value: '${caregiver.dailyPrice.toStringAsFixed(0)} ج.م',
                            icon: Icons.payments,
                            iconColor: Colors.green,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        // Physical Specs
                        Expanded(
                          child: _buildInfoCard(
                            title: 'الوزن والطول',
                            value: (caregiver.weight != null || caregiver.height != null)
                                ? '${caregiver.weight != null ? "${caregiver.weight!.toStringAsFixed(0)} كجم" : ""} - ${caregiver.height != null ? "${caregiver.height!.toStringAsFixed(0)} سم" : ""}'
                                : 'غير مسجل',
                            icon: Icons.accessibility_new,
                            iconColor: Colors.blueGrey,
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Residence Area
                        Expanded(
                          child: _buildInfoCard(
                            title: 'مكان السكن',
                            value: caregiver.residenceArea.isNotEmpty ? caregiver.residenceArea : 'غير محدد',
                            icon: Icons.location_city,
                            iconColor: Colors.orange,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Phone & National ID
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        children: [
                          // Phone
                          Row(
                            children: [
                              const Icon(Icons.phone, size: 18, color: Colors.green),
                              const SizedBox(width: 8),
                              const Text('رقم التليفون:', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13)),
                              const SizedBox(width: 8),
                              Text(
                                caregiver.phone.isNotEmpty ? caregiver.phone : 'غير مسجل',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 14),
                              ),
                              const Spacer(),
                              if (caregiver.phone.isNotEmpty)
                                IconButton(
                                  icon: const Icon(Icons.copy, size: 18, color: Colors.grey),
                                  tooltip: 'نسخ رقم الهاتف',
                                  onPressed: () {
                                    Clipboard.setData(ClipboardData(text: caregiver.phone));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('تم نسخ رقم الهاتف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                    );
                                  },
                                ),
                            ],
                          ),
                          const Divider(height: 16),
                          // National ID
                          Row(
                            children: [
                              const Icon(Icons.credit_card, size: 18, color: Colors.teal),
                              const SizedBox(width: 8),
                              const Text('الرقم القومي:', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13)),
                              const SizedBox(width: 8),
                              Text(
                                caregiver.nationalId.isNotEmpty ? caregiver.nationalId : 'غير مسجل',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          if (caregiver.address.isNotEmpty) ...[
                            const Divider(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.home_outlined, size: 18, color: Colors.purple),
                                const SizedBox(width: 8),
                                const Text('العنوان:', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    caregiver.address,
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Clients Worked with (أسماء العملاء الذين اشتغل معهم)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.indigo.shade50.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.indigo.shade100),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.history_edu, size: 18, color: Colors.indigo),
                              const SizedBox(width: 8),
                              const Text(
                                'العملاء والحالات التي اشتغل معها في الشركة:',
                                style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13, color: Colors.indigo),
                              ),
                              const Spacer(),
                              Text(
                                '${pastClients.length} عميل',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.indigo),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (pastClients.isNotEmpty) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: pastClients.map((client) {
                                return Chip(
                                  avatar: const Icon(Icons.person, size: 14, color: Colors.indigo),
                                  label: Text(client, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                  backgroundColor: Colors.white,
                                  side: BorderSide(color: Colors.indigo.shade200),
                                );
                              }).toList(),
                            ),
                          ] else ...[
                            const Text(
                              'لم يتم تسجيل عملاء سابقين له حتى الآن',
                              style: TextStyle(fontSize: 12, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // System Login Account & SMS Section
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: caregiver.hasLoginAccount ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: caregiver.hasLoginAccount ? Colors.teal.shade300 : Colors.grey.shade300,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                caregiver.hasLoginAccount ? Icons.verified_user : Icons.no_accounts_outlined,
                                size: 18,
                                color: caregiver.hasLoginAccount ? Colors.teal : Colors.grey,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                caregiver.hasLoginAccount ? 'حساب الدخول في النظام (مفعّل)' : 'حساب الدخول في النظام (غير مفعّل بعد)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  color: caregiver.hasLoginAccount ? Colors.teal.shade900 : Colors.blueGrey,
                                ),
                              ),
                              const Spacer(),
                              ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.pop(context);
                                  showDialog(
                                    context: context,
                                    builder: (_) => NurseAccountDialog(caregiver: caregiver),
                                  );
                                },
                                icon: const Icon(Icons.sms_outlined, size: 14),
                                label: Text(
                                  caregiver.hasLoginAccount ? 'إرسال SMS / تعديل' : 'إنشاء حساب + SMS',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.teal,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                          if (caregiver.hasLoginAccount) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'اسم المستخدم: ${caregiver.loginUsername ?? "غير محدد"}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'كلمة المرور: ${caregiver.loginPassword ?? "123"}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            if (caregiver.lastSmsSentAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'تاريخ آخر إرسال SMS: ${ArabicDateFmt.dateTime.format(caregiver.lastSmsSentAt!)}',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Additional Notes
                    if (caregiver.notes != null && caregiver.notes!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('ملاحظات إضافية:', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12)),
                            const SizedBox(height: 4),
                            Text(caregiver.notes!, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Meta: Created date & by
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'تاريخ التسجيل: ${dateFormat.format(caregiver.createdAt)}',
                          style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'بواسطة: ${caregiver.createdBy}',
                          style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 24),

            // Dialog Footer Actions (Responsive Wrap - Zero Overflow on Mobile & Large Fonts)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => CaregiverMatrixLedgerDialog(nurseName: caregiver.name),
                    );
                  },
                  icon: const Icon(Icons.grid_on_rounded, size: 15),
                  label: const Text('جدول حساباته وسلفه 📊', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0A2540),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
                if (provider.isManager || provider.isAccountant || provider.canEditAnyData || provider.canManageCaregivers)
                  ElevatedButton.icon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => CaregiverStatusDatesDialog(caregiver: caregiver),
                      );
                    },
                    icon: const Icon(Icons.tune_rounded, size: 15),
                    label: const Text('وضع العمل / التواريخ ⚙️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                if (canEdit && !isZezo)
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (caregiver.isBlocked) {
                        Navigator.pop(context);
                        await provider.toggleCaregiverBlock(caregiver.id, isBlocked: false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('تم إلغاء حظر مقدم الخدمة: ${caregiver.name}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      } else {
                        // Open confirmation BEFORE popping detail dialog so context stays mounted!
                        _showBlockConfirmDialog(context, provider, caregiver);
                      }
                    },
                    icon: Icon(caregiver.isBlocked ? Icons.check_circle : Icons.block, size: 16),
                    label: Text(
                      caregiver.isBlocked ? 'إلغاء الحظر' : 'حظر لمشاكل',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: caregiver.isBlocked ? Colors.green : Colors.red,
                      side: BorderSide(color: caregiver.isBlocked ? Colors.green : Colors.red),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: () => WhatsAppService.shareDetailedCaregiverStatement(
                    context: context,
                    provider: provider,
                    nurseName: caregiver.name,
                  ),
                  icon: const Icon(Icons.chat_rounded, size: 15),
                  label: const Text('حسابه واتساب 📲', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => PdfPrintService.printNurseAccountStatementPdf(provider, caregiver.name),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 15, color: Color(0xFFB91C1C)),
                  label: const Text('كشف PDF', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFB91C1C))),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.red.shade300),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(context);
                    await provider.loginAsCaregiver(caregiver);
                    if (context.mounted) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const NursePortalScreen()),
                      );
                    }
                  },
                  icon: const Icon(Icons.remove_red_eye_rounded, size: 15),
                  label: const Text('معاينة شاشته 👁️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
                if (canEdit && !isZezo && !caregiver.isBlockedOffice)
                  ElevatedButton.icon(
                    onPressed: () => showCaregiverClassificationDialog(context, caregiver),
                    icon: const Icon(Icons.verified_user_outlined, size: 15),
                    label: const Text('تصنيف / حظر الكادر', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: caregiver.isBlocked
                          ? const Color(0xFFB91C1C)
                          : (caregiver.isNotRecommended
                              ? const Color(0xFFEA580C)
                              : (caregiver.isRecommended ? const Color(0xFFD97706) : const Color(0xFF0284C7))),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                if (canEdit && !isZezo)
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      showDialog(
                        context: context,
                        builder: (_) => AddEditCaregiverDialog(caregiver: caregiver),
                      );
                    },
                    icon: const Icon(Icons.edit, size: 15),
                    label: const Text('تعديل البيانات', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  }

  Widget _buildInfoCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                Text(
                  value,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showBlockConfirmDialog(BuildContext context, AppProvider provider, CaregiverModel caregiver) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning, color: Colors.red),
              SizedBox(width: 8),
              Expanded(child: Text('تأكيد حظر مقدم الخدمة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('هل أنت متأكد من حظر: ${caregiver.name}؟', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'نوع المشكلة وسبب الحظر *',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            ElevatedButton(
              onPressed: () async {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) return;
                Navigator.pop(ctx);
                if (context.mounted) Navigator.pop(context);
                await provider.toggleCaregiverBlock(caregiver.id, isBlocked: true, reason: reason);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              child: const Text('تأكيد الحظر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
