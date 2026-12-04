import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';

class LeakageRadarTestDialog extends StatefulWidget {
  const LeakageRadarTestDialog({super.key});

  @override
  State<LeakageRadarTestDialog> createState() => _LeakageRadarTestDialogState();
}

class _LeakageRadarTestDialogState extends State<LeakageRadarTestDialog> {
  ClientModel? _selectedClient;
  CaregiverModel? _selectedCaregiver;
  double _selectedDistance = 35.0; // 35 meters (critical collision)
  bool _isTesting = false;

  final List<Map<String, dynamic>> _distancePresets = [
    {
      'label': 'داخل منزل الحالة مباشرة (خطر داهم 🔴)',
      'distance': 35.0,
      'desc': 'الممرض متواجد فعلياً في نفس العقار',
      'color': const Color(0xFFDC2626),
    },
    {
      'label': 'في نفس الشارع والمربع السكني (اشتباه عالي 🟠)',
      'distance': 180.0,
      'desc': 'على بعد أقل من 200 متر من منزل المريض',
      'color': const Color(0xFFEA580C),
    },
    {
      'label': 'في الحي المجاور (اشتباه متوسط 🟡)',
      'distance': 650.0,
      'desc': 'على بعد 650 متر (محيط المنطقة)',
      'color': const Color(0xFFD97706),
    },
    {
      'label': 'في منطقة أخرى بعيدة (آمن تماماً 🟢)',
      'distance': 12000.0,
      'desc': 'على بعد 12 كيلومتر (خارج نطاق الحالة)',
      'color': const Color(0xFF16A34A),
    },
  ];

  @override
  void initState() {
    super.initState();
    final provider = context.read<AppProvider>();
    if (provider.clients.isNotEmpty) {
      // Prefer terminated clients if any, else first client
      final terminated = provider.clients.where((c) =>
          c.status == 'stopped_by_accountant' ||
          c.status == 'completed' ||
          c.endDate != null).toList();
      _selectedClient = terminated.isNotEmpty ? terminated.first : provider.clients.first;
    }
    if (provider.caregivers.isNotEmpty) {
      _selectedCaregiver = provider.caregivers.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.shade100,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.radar_rounded, color: Colors.red, size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'مختبر تجربة واختبار رادار كشف التسريب 🧪',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'محاكاة رصد ممرض في النطاق الجغرافي لحالة ملغاة واختبار الإنذار',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Info banner
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Color(0xFF38BDF8), size: 18),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'تتيح لك هذه الأداة محاكاة إشارة GPS لممرض والتحقق من كيفية التقاط الرادار للتسريب وإطلاق الإنذار وإرسال رسائل التحذير فوراً.',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 1. Select Client
                const Text('١. اختر الحالة أو العميل:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                DropdownButtonFormField<ClientModel>(
                  value: _selectedClient,
                  isExpanded: true,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: provider.clients.map((c) {
                    final isStopped = c.status == 'stopped_by_accountant' || c.status == 'completed' || c.endDate != null;
                    return DropdownMenuItem(
                      value: c,
                      child: Text(
                        '${c.name} - ${c.address} ${isStopped ? (c.isLeakageMonitoringDisabled ? "(منهية - موقوف الرادار 🛑)" : "(منهية/ملغاة)") : "(نشطة)"}',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: isStopped ? FontWeight.bold : FontWeight.bold,
                          color: isStopped ? Colors.red.shade800 : Colors.black87,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => _selectedClient = val),
                ),
                const SizedBox(height: 14),

                // 2. Select Nurse
                const Text('٢. اختر الممرض / مقدم الخدمة المراد اختباره:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                DropdownButtonFormField<CaregiverModel>(
                  value: _selectedCaregiver,
                  isExpanded: true,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: provider.caregivers.map((cg) {
                    return DropdownMenuItem(
                      value: cg,
                      child: Text(
                        '${cg.name} (${cg.phone.isNotEmpty ? cg.phone : "بدون هاتف"}) - كود: ${cg.code}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => _selectedCaregiver = val),
                ),
                const SizedBox(height: 14),

                // 3. Choose Simulated Distance
                const Text('٣. حدد المسافة الجغرافية المحاكاة لموقع الممرض:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Column(
                  children: _distancePresets.map((preset) {
                    final dist = preset['distance'] as double;
                    final isSelected = _selectedDistance == dist;
                    final color = preset['color'] as Color;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: InkWell(
                        onTap: () => setState(() => _selectedDistance = dist),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? color.withOpacity(0.12) : Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected ? color : Colors.grey.shade300,
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                                size: 16,
                                color: isSelected ? color : Colors.grey,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      preset['label'] as String,
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: color),
                                    ),
                                    Text(
                                      preset['desc'] as String,
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                dist >= 1000 ? '${(dist / 1000).toStringAsFixed(0)} كم' : '${dist.toInt()} متر',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
          ),
          ElevatedButton.icon(
            onPressed: (_selectedClient == null || _selectedCaregiver == null || _isTesting)
                ? null
                : () async {
                    setState(() => _isTesting = true);
                    final alert = await provider.simulateLeakagePing(
                      client: _selectedClient!,
                      caregiver: _selectedCaregiver!,
                      simulatedDistanceMeters: _selectedDistance,
                    );
                    setState(() => _isTesting = false);

                    if (context.mounted) {
                      Navigator.pop(context); // Close test dialog
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            alert.distanceMeters <= 1000
                                ? '🚨 تم رصد اشتباه تسريب! الممرض على مسافة ${alert.distanceMeters.toInt()} متر'
                                : '🟢 النتيجة آمنة: الممرض على مسافة ${(alert.distanceMeters / 1000).toStringAsFixed(1)} كم',
                            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: alert.distanceMeters <= 300
                              ? Colors.red
                              : alert.distanceMeters <= 1000
                                  ? Colors.orange
                                  : Colors.green,
                          duration: const Duration(seconds: 4),
                        ),
                      );
                    }
                  },
            icon: _isTesting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.radar_rounded, size: 18),
            label: const Text(
              'إطلاق إشارة الرصد الجغرافي 📡',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }
}
