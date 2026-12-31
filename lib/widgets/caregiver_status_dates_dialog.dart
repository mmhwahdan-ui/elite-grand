import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

class CaregiverStatusDatesDialog extends StatefulWidget {
  final CaregiverModel caregiver;

  const CaregiverStatusDatesDialog({super.key, required this.caregiver});

  @override
  State<CaregiverStatusDatesDialog> createState() => _CaregiverStatusDatesDialogState();
}

class _CaregiverStatusDatesDialogState extends State<CaregiverStatusDatesDialog> {
  late bool _isWorking;
  String? _selectedClientId;
  DateTime? _workStartDate;
  DateTime? _workStopDate;
  String _stopHandling = 'mark_days_off'; // 'stop_client_too' | 'mark_days_off' | 'swap_replacement' | 'status_only'
  String? _replacementNurseName;
  final TextEditingController _replacementPriceCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _isWorking = widget.caregiver.isCurrentlyWorking;
    _workStartDate = widget.caregiver.workStartDate;
    _workStopDate = widget.caregiver.workStopDate;
    _notesCtrl.text = widget.caregiver.notes ?? '';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AppProvider>();
      final matched = provider.clients.where((c) =>
          (widget.caregiver.currentClientName != null && c.name == widget.caregiver.currentClientName) ||
          (c.status == 'active' && provider.isNurseNameMatch(c.nurseAssigned, widget.caregiver.name))).firstOrNull;
      if (matched != null) {
        setState(() {
          _selectedClientId = matched.id;
          _replacementPriceCtrl.text = matched.nurseDailyPrice.toStringAsFixed(0);
        });
      }
    });
  }

  @override
  void dispose() {
    _replacementPriceCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج.م';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final dateFmt = ArabicDateFmt.date;
    final earned = provider.getNurseElapsedEarned(widget.caregiver.name);
    final advances = provider.getNurseTotalAdvances(widget.caregiver.name);
    final netDue = provider.getNurseElapsedRemainingBalance(widget.caregiver.name);

    final clients = provider.clients.where((c) => c.id != 'cli_quick_visit').toList();
    final validClientId = clients.any((c) => c.id == _selectedClientId) ? _selectedClientId : null;
    final otherCaregivers = provider.caregivers
        .where((c) => c.id != widget.caregiver.id)
        .map((c) => c.name)
        .toList()
      ..sort();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF0F766E).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.medical_services_rounded, color: Color(0xFF0F766E), size: 20),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'وضع مقدم الخدمة وتواريخ العمل/التوقف',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${widget.caregiver.name} (${widget.caregiver.code})',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Current Nurse Financial Snapshot
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text('المستحق الحالي: ${_fmtMoney(earned)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                      Text('سلف: ${_fmtMoney(advances)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
                      Text('الصافي: ${_fmtMoney(netDue)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF0F766E))),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Status Selector
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('🟢 نشط (يعمل حالياً)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                        selected: _isWorking,
                        selectedColor: const Color(0xFF059669),
                        labelStyle: TextStyle(color: _isWorking ? Colors.white : const Color(0xFF059669)),
                        onSelected: (_) => setState(() {
                          _isWorking = true;
                          _workStartDate ??= DateTime.now();
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('🔴 غير نشط / متوقف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                        selected: !_isWorking,
                        selectedColor: const Color(0xFFDC2626),
                        labelStyle: TextStyle(color: !_isWorking ? Colors.white : const Color(0xFFDC2626)),
                        onSelected: (_) => setState(() {
                          _isWorking = false;
                          _workStopDate ??= DateTime.now();
                        }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Associated Client Dropdown
                DropdownButtonFormField<String?>(
                  initialValue: validClientId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _isWorking ? 'الحالة المكلّف بها (لتشغيله عليها)' : 'الحالة التي كان يعمل بها',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.person_rounded),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('بدون ربط بحالة محددة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold))),
                    ...clients.map((c) => DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text('${c.name} (${c.statusArabic})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                        )),
                  ],
                  onChanged: (v) => setState(() => _selectedClientId = v),
                ),
                const SizedBox(height: 10),

                // Work Start Date (when active) OR Work Stop Date (when stopped)
                if (_isWorking) ...[
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _workStartDate ?? DateTime.now(),
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) setState(() => _workStartDate = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'تاريخ بدء العمل على الحالة',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.play_arrow_rounded, color: Color(0xFF059669)),
                      ),
                      child: Text(
                        dateFmt.format(_workStartDate ?? DateTime.now()),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ] else ...[
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _workStopDate ?? DateTime.now(),
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) setState(() => _workStopDate = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'تاريخ توقف مقدم الخدمة الفعلي (آخر يوم عمل)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.stop_circle_outlined, color: Color(0xFFDC2626)),
                      ),
                      child: Text(
                        dateFmt.format(_workStopDate ?? DateTime.now()),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  if (validClientId != null) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _stopHandling,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'ضبط الأيام بعد تاريخ التوقف محاسبياً:',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'mark_days_off', child: Text('اعتبار الأيام بعد التوقف «إجازة 0 ج» (بدون حساب)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                        DropdownMenuItem(value: 'stop_client_too', child: Text('إيقاف الحالة أيضاً بنفس تاريخ التوقف وإلغاء ما بعده', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                        DropdownMenuItem(value: 'swap_replacement', child: Text('تسليم الحالة لممرض بديل من اليوم التالي للتوقف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                        DropdownMenuItem(value: 'status_only', child: Text('تغيير حالة الممرض فقط بدون تعديل أيام الحالة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                      ],
                      onChanged: (v) => setState(() => _stopHandling = v ?? 'mark_days_off'),
                    ),
                    if (_stopHandling == 'swap_replacement') ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: otherCaregivers.contains(_replacementNurseName) ? _replacementNurseName : (otherCaregivers.isNotEmpty ? otherCaregivers.first : null),
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'اختر الممرض البديل', border: OutlineInputBorder()),
                        items: otherCaregivers
                            .map((n) => DropdownMenuItem(value: n, child: Text(n, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold))))
                            .toList(),
                        onChanged: (v) => setState(() => _replacementNurseName = v),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _replacementPriceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        decoration: const InputDecoration(labelText: 'يومية الممرض البديل (ج.م)', border: OutlineInputBorder()),
                      ),
                    ],
                  ],
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.check_circle_rounded, size: 17),
            label: const Text('حفظ وضبط الحسابات لحظياً ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800)),
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    final chosenReplacement = _stopHandling == 'swap_replacement'
                        ? (_replacementNurseName ?? (otherCaregivers.isNotEmpty ? otherCaregivers.first : null))
                        : null;
                    await provider.updateCaregiverStatusAndDates(
                      caregiverId: widget.caregiver.id,
                      isCurrentlyWorking: _isWorking,
                      assignedClientId: validClientId,
                      workStartDate: _workStartDate,
                      workStopDate: _workStopDate,
                      stopHandling: _stopHandling,
                      replacementNurseName: chosenReplacement,
                      replacementNursePrice: double.tryParse(_replacementPriceCtrl.text.trim()),
                      notes: _notesCtrl.text,
                    );
                    if (context.mounted) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'تم تعديل وضع «${widget.caregiver.name}» وضبط الحسابات لحظياً ✓',
                            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: const Color(0xFF0F766E),
                        ),
                      );
                    }
                  },
          ),
        ],
      ),
    );
  }
}
