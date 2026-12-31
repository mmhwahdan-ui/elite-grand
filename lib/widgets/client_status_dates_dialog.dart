import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

class ClientStatusDatesDialog extends StatefulWidget {
  final ClientModel client;

  const ClientStatusDatesDialog({super.key, required this.client});

  @override
  State<ClientStatusDatesDialog> createState() => _ClientStatusDatesDialogState();
}

class _ClientStatusDatesDialogState extends State<ClientStatusDatesDialog> {
  late String _status;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _removeOutOfRangeShifts = true;
  late TextEditingController _reasonCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.client.status;
    _startDate = widget.client.startDate;
    _endDate = widget.client.endDate;
    _reasonCtrl = TextEditingController(text: widget.client.terminationReason ?? '');
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج.م';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final dateFmt = ArabicDateFmt.date;
    final isStoppedOrCompleted = _status == 'stopped_by_accountant' || _status == 'completed';

    final effectiveEndForPreview = isStoppedOrCompleted ? _endDate : null;
    final preview = provider.previewClientStatusAndDates(
      client: widget.client,
      newStatus: _status,
      newStartDate: _startDate,
      newEndDate: effectiveEndForPreview,
      removeOutOfRangeShifts: _removeOutOfRangeShifts,
    );

    final daysBefore = preview['daysBefore'] as int;
    final daysAfter = preview['daysAfter'] as int;
    final costBefore = preview['costBefore'] as double;
    final costAfter = preview['costAfter'] as double;
    final balBefore = preview['balanceBefore'] as double;
    final balAfter = preview['balanceAfter'] as double;
    final nurseBefore = preview['nurseCostBefore'] as double;
    final nurseAfter = preview['nurseCostAfter'] as double;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF0A2540).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.tune_rounded, color: Color(0xFF0A2540), size: 20),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'وضع الحالة وتواريخ التشغيل/الوقف',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    widget.client.name,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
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
                const Text(
                  'اختر وضع الحالة الحالي:',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _statusChip('active', '🟢 نشطة (تعمل)', const Color(0xFF059669)),
                    _statusChip('stopped_by_accountant', '🔴 غير نشطة / متوقفة', const Color(0xFFDC2626)),
                    _statusChip('completed', '✅ منتهية', const Color(0xFF475569)),
                    _statusChip('ready_to_start', '⏳ بانتظار التشغيل', const Color(0xFFD97706)),
                  ],
                ),
                const SizedBox(height: 14),

                // Start Date Picker
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _startDate ?? DateTime.now(),
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) setState(() => _startDate = picked);
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'تاريخ بدء التشغيل الفعلي',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.play_arrow_rounded, color: Color(0xFF059669)),
                          ),
                          child: Text(
                            _startDate != null ? dateFmt.format(_startDate!) : 'غير محدد (0 أيام تلقائية)',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                    if (_startDate != null) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'مسح تاريخ البدء (لم تبدأ بعد)',
                        icon: const Icon(Icons.clear_rounded, color: Color(0xFFDC2626)),
                        onPressed: () => setState(() => _startDate = null),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),

                // End / Stop Date Picker (shown whenever stopped or completed)
                if (isStoppedOrCompleted) ...[
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _endDate ?? DateTime.now(),
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) setState(() => _endDate = picked);
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'تاريخ إيقاف / نهاية الحالة (آخر يوم عمل)',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.stop_circle_outlined, color: Color(0xFFDC2626)),
                            ),
                            child: Text(
                              _endDate != null ? dateFmt.format(_endDate!) : 'اختر تاريخ الوقف الفعلي',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                      if (_endDate != null) ...[
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'مسح تاريخ الوقف',
                          icon: const Icon(Icons.clear_rounded, color: Color(0xFF64748B)),
                          onPressed: () => setState(() => _endDate = null),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _reasonCtrl,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      labelText: 'سبب الإيقاف / ملاحظات (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                CheckboxListTile(
                  value: _removeOutOfRangeShifts,
                  onChanged: (v) => setState(() => _removeOutOfRangeShifts = v ?? true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'إلغاء أي ورديات مسجلة خارج الفترة الجديدة (بعد تاريخ الوقف أو قبل البدء) تلقائياً',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 8),

                // LIVE Real-time Financial Impact Preview
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDFA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF5EEAD4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.bolt_rounded, color: Color(0xFF0F766E), size: 16),
                          SizedBox(width: 4),
                          Text(
                            'المعاينة الفورية لضبط الحسابات بعد الحفظ:',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF0F766E)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _diffRow('أيام الخدمة المحسوبة:', '$daysBefore يوم', '$daysAfter يوم'),
                      _diffRow('تكلفة العميل:', _fmtMoney(costBefore), _fmtMoney(costAfter)),
                      _diffRow('رصيد العميل:', _fmtMoney(balBefore), _fmtMoney(balAfter)),
                      _diffRow('أجر/تكلفة التمريض:', _fmtMoney(nurseBefore), _fmtMoney(nurseAfter)),
                    ],
                  ),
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
              backgroundColor: const Color(0xFF0A2540),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.check_circle_rounded, size: 17),
            label: const Text('اعتماد وضبط الحسابات فوراً ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800)),
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    await provider.updateClientStatusAndDates(
                      clientId: widget.client.id,
                      newStatus: _status,
                      startDate: _startDate,
                      endDate: isStoppedOrCompleted ? _endDate : null,
                      reason: _reasonCtrl.text,
                      removeOutOfRangeShifts: _removeOutOfRangeShifts,
                    );
                    if (context.mounted) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'تم تعديل وضع حالة «${widget.client.name}» وضبط الحسابات لحظياً ✓',
                            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: const Color(0xFF059669),
                        ),
                      );
                    }
                  },
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String val, String label, Color color) {
    final selected = _status == val;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: selected ? Colors.white : color,
        ),
      ),
      selected: selected,
      selectedColor: color,
      backgroundColor: color.withValues(alpha: 0.08),
      side: BorderSide(color: color.withValues(alpha: 0.35)),
      onSelected: (_) {
        setState(() {
          _status = val;
          if (val == 'active' && _startDate == null) {
            _startDate = DateTime.now();
          }
          if ((val == 'stopped_by_accountant' || val == 'completed') && _endDate == null) {
            _endDate = DateTime.now();
          }
        });
      },
    );
  }

  Widget _diffRow(String label, String before, String after) {
    final changed = before != after;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
          ),
          Text(before, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 5),
            child: Icon(Icons.arrow_back_rounded, size: 13, color: Color(0xFF0F766E)),
          ),
          Text(
            after,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: changed ? const Color(0xFF047857) : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}
