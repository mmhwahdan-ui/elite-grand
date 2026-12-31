import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../models/service_day_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import 'delete_service_day_dialog.dart';
import '../utils/arabic_date_format.dart';

class EditServiceDayDialog extends StatefulWidget {
  final ServiceDayModel serviceDay;
  final ClientModel client;
  final bool initialEnableHandoverSplit;
  final String? initialOutgoingNurseName;
  final String? initialIncomingNurseName;
  final ServiceDayModel? pairedOutgoingDay;
  final ServiceDayModel? pairedIncomingDay;

  const EditServiceDayDialog({
    super.key,
    required this.serviceDay,
    required this.client,
    this.initialEnableHandoverSplit = false,
    this.initialOutgoingNurseName,
    this.initialIncomingNurseName,
    this.pairedOutgoingDay,
    this.pairedIncomingDay,
  });

  @override
  State<EditServiceDayDialog> createState() => _EditServiceDayDialogState();
}

class _EditServiceDayDialogState extends State<EditServiceDayDialog> {
  final _formKey = GlobalKey<FormState>();

  late DateTime _date;
  late TextEditingController _nurseNameController;
  late TextEditingController _clientPriceController;
  late TextEditingController _nursePriceController;
  late TextEditingController _notesController;
  late String _shiftType;

  String? _startTime;
  String? _endTime;
  double? _hoursCount;

  // تحويل اليوم إلى «يوم تبديل مشترك بين ممرضتين» (تسليم + استلام بالساعة وحساب أوتوماتيك)
  bool _enableHandoverSplit = false;
  late TextEditingController _secondNurseCtrl;
  late TextEditingController _secondNurseFullRateCtrl;
  TimeOfDay _outStartTod = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _swapTod = const TimeOfDay(hour: 20, minute: 0);
  TimeOfDay _inEndTod = const TimeOfDay(hour: 8, minute: 0);
  late TextEditingController _outPayOverrideCtrl;
  late TextEditingController _inPayOverrideCtrl;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _date = widget.serviceDay.date;
    final outDay = widget.pairedOutgoingDay;
    final inDay = widget.pairedIncomingDay;
    _enableHandoverSplit = widget.initialEnableHandoverSplit || (outDay != null && inDay != null);

    final initOutNurse = outDay?.nurseName ?? widget.initialOutgoingNurseName ?? widget.serviceDay.nurseName;
    final initInNurse = inDay?.nurseName ?? widget.initialIncomingNurseName ?? '';
    final totalClientPrice = (outDay != null && inDay != null)
        ? (outDay.clientPrice + inDay.clientPrice)
        : widget.serviceDay.clientPrice;

    _nurseNameController = TextEditingController(text: initOutNurse);
    _clientPriceController = TextEditingController(
      text: totalClientPrice > 0 ? totalClientPrice.toStringAsFixed(0) : '',
    );
    _nursePriceController = TextEditingController(
      text: (outDay != null && inDay != null)
          ? (widget.client.nurseDailyPrice > 0 ? widget.client.nurseDailyPrice.toStringAsFixed(0) : '')
          : (widget.serviceDay.nursePrice > 0 ? widget.serviceDay.nursePrice.toStringAsFixed(0) : ''),
    );
    _notesController = TextEditingController(text: widget.serviceDay.notes);
    _shiftType = widget.serviceDay.shiftType.isNotEmpty ? widget.serviceDay.shiftType : 'hours12';
    _startTime = widget.serviceDay.startTime;
    _endTime = widget.serviceDay.endTime;
    _hoursCount = widget.serviceDay.hoursCount;
    _secondNurseCtrl = TextEditingController(text: initInNurse);
    _secondNurseFullRateCtrl = TextEditingController(
      text: widget.client.nurseDailyPrice > 0 ? widget.client.nurseDailyPrice.toStringAsFixed(0) : '400',
    );
    _outStartTod = _parseTimeToTod(outDay?.startTime) ?? const TimeOfDay(hour: 8, minute: 0);
    _swapTod = _parseTimeToTod(inDay?.startTime ?? outDay?.endTime) ?? const TimeOfDay(hour: 20, minute: 0);
    _inEndTod = _parseTimeToTod(inDay?.endTime) ??
        (_shiftType == 'hours24'
            ? const TimeOfDay(hour: 8, minute: 0)
            : const TimeOfDay(hour: 20, minute: 0));
    _outPayOverrideCtrl = TextEditingController(
      text: outDay != null ? outDay.nursePrice.toStringAsFixed(0) : '',
    );
    _inPayOverrideCtrl = TextEditingController(
      text: inDay != null ? inDay.nursePrice.toStringAsFixed(0) : '',
    );
  }

  TimeOfDay? _parseTimeToTod(String? label) {
    final mins = AppProvider.parseTimeLabelToMinutes(label);
    if (mins == null) return null;
    return TimeOfDay(hour: (mins ~/ 60) % 24, minute: mins % 60);
  }

  @override
  void dispose() {
    _nurseNameController.dispose();
    _clientPriceController.dispose();
    _nursePriceController.dispose();
    _notesController.dispose();
    _secondNurseCtrl.dispose();
    _secondNurseFullRateCtrl.dispose();
    _outPayOverrideCtrl.dispose();
    _inPayOverrideCtrl.dispose();
    super.dispose();
  }

  double _hoursBetweenTod(TimeOfDay a, TimeOfDay b) {
    int diff = (b.hour * 60 + b.minute) - (a.hour * 60 + a.minute);
    if (diff <= 0) diff += 24 * 60;
    return (diff / 60.0).clamp(0.5, 24.0);
  }

  double get _currentClientPrice => double.tryParse(_clientPriceController.text.trim()) ?? 0.0;
  double get _currentNursePrice => double.tryParse(_nursePriceController.text.trim()) ?? 0.0;
  double get _currentProfit => _currentClientPrice - _currentNursePrice;

  String _formatTimeOfDay(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'ص' : 'م';
    return '${hour.toString().padLeft(2, '0')}:$minute $period';
  }

  void _autoSuggestEndTime(TimeOfDay start) {
    int addHours = 12;
    if (_shiftType == 'hours24') addHours = 24;
    if (_shiftType == 'hours8') addHours = 8;
    if (_shiftType == 'hours10') addHours = 10;

    final newHour = (start.hour + addHours) % 24;
    final end = TimeOfDay(hour: newHour, minute: start.minute);
    setState(() {
      _endTime = _formatTimeOfDay(end);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final dateFormat = ArabicDateFmt.date;
    final allNurses = provider.allNurseNames;
    final matchedCaregiver = provider.findCaregiverByName(_nurseNameController.text.trim());

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 580,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.edit_calendar_rounded,
                        color: AppTheme.primary,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'تعديل الوردية أو تبديل الممرض',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Cairo',
                              color: AppTheme.primary,
                            ),
                          ),
                          Text(
                            'العميل: ${widget.client.name} | يوم: ${dateFormat.format(_date)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: 'Cairo',
                              color: Color(0xFF334155),
                             fontWeight: FontWeight.bold,),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Scrollable Form Fields
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Date selector
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2023),
                              lastDate: DateTime.now().add(const Duration(days: 90)),
                              locale: const Locale('ar'),
                            );
                            if (picked != null) {
                              setState(() => _date = picked);
                            }
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(12),
                              color: Colors.grey.shade50,
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.calendar_month, color: AppTheme.primary, size: 20),
                                const SizedBox(width: 10),
                                const Text('تاريخ الوردية:', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                const Spacer(),
                                Text(
                                  dateFormat.format(_date),
                                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: AppTheme.primary),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Nurse Name Field
                        TextFormField(
                          controller: _nurseNameController,
                          decoration: InputDecoration(
                            labelText: 'اسم الممرض / مقدم الخدمة القائم بالوردية *',
                            prefixIcon: const Icon(Icons.medical_services_outlined, color: Colors.teal),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            helperText: 'يمكنك كتابة ممرض بديل أو اختيار من القائمة أدناه',
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'يرجى كتابة أو اختيار اسم الممرض';
                            }
                            return null;
                          },
                          onChanged: (_) => setState(() {}),
                        ),

                        // Quick nurse picker chips
                        if (allNurses.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.swap_horiz, size: 14, color: Colors.grey),
                              const SizedBox(width: 4),
                              Text(
                                'تبديل سريع للممرض:',
                                style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: allNurses.map((name) {
                              final isSelected = _nurseNameController.text.trim() == name;
                              final cg = provider.findCaregiverByName(name);
                              return ActionChip(
                                avatar: cg != null && cg.isBlocked
                                    ? const Icon(Icons.block, size: 14, color: Colors.red)
                                    : (isSelected ? const Icon(Icons.check, size: 14, color: Colors.teal) : null),
                                label: Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: 'Cairo',
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.bold,
                                    color: cg != null && cg.isBlocked ? Colors.red : null,
                                  ),
                                ),
                                backgroundColor: isSelected ? Colors.teal.shade100 : Colors.grey.shade100,
                                side: BorderSide(
                                  color: isSelected
                                      ? Colors.teal
                                      : (cg != null && cg.isBlocked ? Colors.red.shade300 : Colors.grey.shade300),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _nurseNameController.text = name;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],

                        // Smart Nurse Inquiry / Alert (تسأل يسجل بنفس الحسابات أم لا)
                        if (matchedCaregiver != null) ...[
                          const SizedBox(height: 10),
                          if (matchedCaregiver.isBlocked) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.red.shade300),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 22),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'تحذير: هذا الممرض محظور بسبب مشاكل: ${matchedCaregiver.blockReason ?? "غير محدد"}',
                                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade50.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.teal.shade300),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.verified, color: Colors.teal, size: 20),
                                      const SizedBox(width: 6),
                                      Text(
                                        'مقدم الخدمة مسجل بقاعدة البيانات (${matchedCaregiver.code})',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.teal, fontFamily: 'Cairo'),
                                      ),
                                      const Spacer(),
                                      if (matchedCaregiver.isCurrentlyWorking || provider.getCaregiverCurrentCase(matchedCaregiver.name) != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.green.shade100,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: Colors.green),
                                          ),
                                          child: Text(
                                            'يعمل الآن مع: ${provider.getCaregiverCurrentCase(matchedCaregiver.name) ?? matchedCaregiver.currentClientName ?? ""}',
                                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF14532D), fontFamily: 'Cairo'),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'السعر المعتمد للممرض: ${matchedCaregiver.dailyPrice.toStringAsFixed(0)} ج.م / يوم (${matchedCaregiver.shiftPreferenceArabic})',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade800, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 8),
                                  if (double.tryParse(_nursePriceController.text.trim()) == matchedCaregiver.dailyPrice) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade100,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.check, size: 14, color: Colors.green),
                                          SizedBox(width: 4),
                                          Text(
                                            'يتم التسجيل بنفس الحسابات والسعر المعتمد للممرض',
                                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green, fontFamily: 'Cairo'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else ...[
                                    Text(
                                      'هل تريد تسجيل الوردية بنفس الحسابات والأسعار المسجلة له (${matchedCaregiver.dailyPrice.toStringAsFixed(0)} ج)؟',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), fontFamily: 'Cairo'),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        ElevatedButton.icon(
                                          onPressed: () {
                                            setState(() {
                                              _nursePriceController.text = matchedCaregiver.dailyPrice.toStringAsFixed(0);
                                            });
                                          },
                                          icon: const Icon(Icons.check, size: 14),
                                          label: Text(
                                            'نعم، تطبيق حسابه المعتمد (${matchedCaregiver.dailyPrice.toStringAsFixed(0)} ج)',
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.teal,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            elevation: 0,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        TextButton(
                                          onPressed: () {},
                                          child: Text(
                                            'لا، استخدام سعر مخصص (${_nursePriceController.text} ج)',
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 16),

                        // Shift Type Dropdown
                        DropdownButtonFormField<String>(
                          value: _shiftType,
                          decoration: InputDecoration(
                            labelText: 'نوع الوردية وساعات العمل',
                            prefixIcon: const Icon(Icons.schedule, color: Colors.indigo),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'hours8', child: Text('وردية 8 ساعات')),
                            DropdownMenuItem(value: 'hours10', child: Text('وردية 10 ساعات')),
                            DropdownMenuItem(value: 'hours12', child: Text('وردية 12 ساعة (يومية)')),
                            DropdownMenuItem(value: 'hours24', child: Text('إقامة كاملة 24 ساعة')),
                            DropdownMenuItem(value: 'custom', child: Text('ساعات عمل مخصصة')),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _shiftType = val);
                          },
                        ),
                        const SizedBox(height: 16),

                        // Shift Timing (Check-in & Check-out Handover)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.blueGrey.shade100),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.timer_outlined, size: 16, color: AppTheme.primary),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'وقت استلام الخدمة ووقت إنهائها (التسليم):',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                  const Spacer(),
                                  if (_startTime != null || _endTime != null)
                                    TextButton(
                                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                      onPressed: () {
                                        setState(() {
                                          _startTime = null;
                                          _endTime = null;
                                        });
                                      },
                                      child: const Text('مسح الأوقات', style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  // Start Time Picker
                                  Expanded(
                                    child: InkWell(
                                      onTap: () async {
                                        final picked = await showTimePicker(
                                          context: context,
                                          initialTime: const TimeOfDay(hour: 8, minute: 0),
                                        );
                                        if (picked != null) {
                                          setState(() {
                                            _startTime = _formatTimeOfDay(picked);
                                            _autoSuggestEndTime(picked);
                                          });
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.grey.shade300),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Row(
                                              children: [
                                                Icon(Icons.login, size: 14, color: Colors.teal),
                                                SizedBox(width: 4),
                                                Text('وقت الاستلام (حضور)', style: TextStyle(fontSize: 10, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _startTime ?? 'انقر للتحديد',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: _startTime != null ? AppTheme.primary : Colors.grey.shade500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  // End Time Picker
                                  Expanded(
                                    child: InkWell(
                                      onTap: () async {
                                        final picked = await showTimePicker(
                                          context: context,
                                          initialTime: const TimeOfDay(hour: 20, minute: 0),
                                        );
                                        if (picked != null) {
                                          setState(() {
                                            _endTime = _formatTimeOfDay(picked);
                                          });
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.grey.shade300),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Row(
                                              children: [
                                                Icon(Icons.logout, size: 14, color: Colors.deepOrange),
                                                SizedBox(width: 4),
                                                Text('وقت الإنهاء (تسليم)', style: TextStyle(fontSize: 10, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _endTime ?? 'انقر للتحديد',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: _endTime != null ? AppTheme.primary : Colors.grey.shade500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Rates: Client Price & Nurse Daily Rate
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _clientPriceController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(
                                  labelText: 'سعر اليوم للعميل (ج)*',
                                  prefixIcon: const Icon(Icons.person, color: Colors.blue),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  filled: true,
                                  fillColor: Colors.grey.shade50,
                                ),
                                onChanged: (_) => setState(() {}),
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) return 'مطلوب';
                                  if (double.tryParse(val.trim()) == null) return 'رقم غير صحيح';
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _nursePriceController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(
                                  labelText: 'يومية الممرض (ج)*',
                                  prefixIcon: const Icon(Icons.medical_services, color: Colors.teal),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  filled: true,
                                  fillColor: Colors.grey.shade50,
                                ),
                                onChanged: (_) => setState(() {}),
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) return 'مطلوب';
                                  if (double.tryParse(val.trim()) == null) return 'رقم غير صحيح';
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Profit difference preview badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: _currentProfit >= 0 ? const Color(0xFFE6FBF5) : Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _currentProfit >= 0 ? const Color(0xFF00D09C) : Colors.red.shade200,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'ربح الشركة من هذه الوردية:',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Cairo',
                                  color: _currentProfit >= 0 ? const Color(0xFF047857) : Colors.red,
                                ),
                              ),
                              Text(
                                '${_currentProfit.toStringAsFixed(0)} ج.م',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Cairo',
                                  color: _currentProfit >= 0 ? const Color(0xFF047857) : Colors.red,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Notes Field
                        TextFormField(
                          controller: _notesController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: 'ملاحظات الوردية (اختياري)',
                            prefixIcon: const Icon(Icons.note_alt_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            hintText: 'مثال: تم التبديل مع ممرض بديل لظرف طارئ',
                          ),
                        ),
                        const SizedBox(height: 14),
                        // خيار تحويل هذا اليوم إلى يوم تبديل مشترك بين ممرضتين
                        Builder(builder: (_) {
                          final fullHrs = AppProvider.standardShiftHoursForType(_shiftType);
                          final outHrs = _hoursBetweenTod(_outStartTod, _swapTod).clamp(0.5, fullHrs - 0.5);
                          final inHrs = (fullHrs - outHrs).clamp(0.5, fullHrs);
                          final outFullRate = _currentNursePrice > 0 ? _currentNursePrice : widget.client.nurseDailyPrice;
                          final inFullRate = double.tryParse(_secondNurseFullRateCtrl.text.trim()) ?? widget.client.nurseDailyPrice;
                          final autoOutPay = (outFullRate * (outHrs / fullHrs)).roundToDouble();
                          final autoInPay = (inFullRate * (inHrs / fullHrs)).roundToDouble();

                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _enableHandoverSplit ? const Color(0xFFF5F3FF) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _enableHandoverSplit ? const Color(0xFF8B5CF6) : const Color(0xFFCBD5E1),
                                width: _enableHandoverSplit ? 1.5 : 1.0,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  activeColor: const Color(0xFF6D28D9),
                                  value: _enableHandoverSplit,
                                  onChanged: (v) => setState(() => _enableHandoverSplit = v),
                                  title: const Text(
                                    '🔄 يوم تبديل بين ممرضتين (إظهار الاثنين بالساعة وحساب أوتوماتيك)',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF4C1D95)),
                                  ),
                                  subtitle: const Text(
                                    'فعّل ده عشان تسجّل مين سلّمت الساعة كام ومين استلمت الساعة كام في نفس اليوم',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                if (_enableHandoverSplit) ...[
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _secondNurseCtrl,
                                    onChanged: (_) => setState(() {}),
                                    decoration: InputDecoration(
                                      labelText: 'اسم الممرضة المستلمة الجديدة *',
                                      isDense: true,
                                      filled: true,
                                      fillColor: Colors.white,
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                  if (allNurses.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      children: allNurses.take(15).map((n) {
                                        final sel = _secondNurseCtrl.text.trim() == n;
                                        return ActionChip(
                                          label: Text(n, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                          backgroundColor: sel ? const Color(0xFFDDD6FE) : Colors.white,
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            final cg = provider.findCaregiverByName(n);
                                            setState(() {
                                              _secondNurseCtrl.text = n;
                                              if (cg != null && cg.dailyPrice > 0) {
                                                _secondNurseFullRateCtrl.text = cg.dailyPrice.toStringAsFixed(0);
                                              }
                                            });
                                          },
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _secondNurseFullRateCtrl,
                                          keyboardType: TextInputType.number,
                                          onChanged: (_) => setState(() {}),
                                          decoration: InputDecoration(
                                            labelText: 'يومية الجديدة الكاملة (ج)',
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.access_time_rounded, size: 15),
                                        label: Text('ساعة التبديل: ${_formatTimeOfDay(_swapTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                        onPressed: () async {
                                          final p = await showTimePicker(context: context, initialTime: _swapTod);
                                          if (p != null) setState(() => _swapTod = p);
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      OutlinedButton(
                                        onPressed: () async {
                                          final p = await showTimePicker(context: context, initialTime: _outStartTod);
                                          if (p != null) setState(() => _outStartTod = p);
                                        },
                                        child: Text('بداية المغادرة: ${_formatTimeOfDay(_outStartTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                      ),
                                      OutlinedButton(
                                        onPressed: () async {
                                          final p = await showTimePicker(context: context, initialTime: _inEndTod);
                                          if (p != null) setState(() => _inEndTod = p);
                                        },
                                        child: Text('نهاية الجديدة: ${_formatTimeOfDay(_inEndTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _outPayOverrideCtrl,
                                          keyboardType: TextInputType.number,
                                          decoration: InputDecoration(
                                            labelText: 'أجر المغادرة (${outHrs.toStringAsFixed(0)} س)',
                                            hintText: '${autoOutPay.toStringAsFixed(0)} ج (تلقائي)',
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: _inPayOverrideCtrl,
                                          keyboardType: TextInputType.number,
                                          decoration: InputDecoration(
                                            labelText: 'أجر الجديدة (${inHrs.toStringAsFixed(0)} س)',
                                            hintText: '${autoInPay.toStringAsFixed(0)} ج (تلقائي)',
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '✅ العميل يُحسب عليه يوم واحد فقط (${_currentClientPrice.toStringAsFixed(0)} ج) — المغادرة: ${autoOutPay.toStringAsFixed(0)} ج | الجديدة: ${autoInPay.toStringAsFixed(0)} ج',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Submit & Cancel Day Buttons
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 2,
                      ),
                      icon: _isSubmitting
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.save_rounded),
                      label: Text(
                        _isSubmitting ? 'جاري الحفظ...' : 'حفظ التعديلات وتحديث الحسابات',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () async {
                              if (!_formKey.currentState!.validate()) return;
                              if (_enableHandoverSplit) {
                                final secName = _secondNurseCtrl.text.trim();
                                if (secName.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('يرجى اختيار أو كتابة اسم الممرضة المستلمة الجديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)), backgroundColor: Colors.red),
                                  );
                                  return;
                                }
                                setState(() => _isSubmitting = true);
                                final fullHrs = AppProvider.standardShiftHoursForType(_shiftType);
                                final outHrs = _hoursBetweenTod(_outStartTod, _swapTod).clamp(0.5, fullHrs - 0.5);
                                final inHrs = (fullHrs - outHrs).clamp(0.5, fullHrs);
                                final outFullRate = _currentNursePrice > 0 ? _currentNursePrice : widget.client.nurseDailyPrice;
                                final inFullRate = double.tryParse(_secondNurseFullRateCtrl.text.trim()) ?? widget.client.nurseDailyPrice;
                                final outPay = double.tryParse(_outPayOverrideCtrl.text.trim()) ?? (outFullRate * (outHrs / fullHrs)).roundToDouble();
                                final inPay = double.tryParse(_inPayOverrideCtrl.text.trim()) ?? (inFullRate * (inHrs / fullHrs)).roundToDouble();

                                await provider.saveHandoverSplitDay(
                                  clientId: widget.client.id,
                                  date: _date,
                                  outgoingNurseName: _nurseNameController.text.trim(),
                                  outgoingStartTime: _formatTimeOfDay(_outStartTod),
                                  outgoingEndTime: _formatTimeOfDay(_swapTod),
                                  outgoingHours: outHrs,
                                  outgoingNursePrice: outPay,
                                  incomingNurseName: secName,
                                  incomingStartTime: _formatTimeOfDay(_swapTod),
                                  incomingEndTime: _formatTimeOfDay(_inEndTod),
                                  incomingHours: inHrs,
                                  incomingNursePrice: inPay,
                                  clientDailyPrice: _currentClientPrice > 0 ? _currentClientPrice : widget.client.dailyPrice,
                                  incomingFullDailyRate: inFullRate,
                                  shiftType: _shiftType,
                                  notes: _notesController.text.trim(),
                                );
                                if (context.mounted) {
                                  Navigator.pop(context, true);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('🔄 تم حفظ يوم التبديل بين «${_nurseNameController.text.trim()}» و«$secName» بنجاح', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                      backgroundColor: const Color(0xFF6D28D9),
                                    ),
                                  );
                                }
                                return;
                              }
                              setState(() => _isSubmitting = true);

                              final updated = widget.serviceDay.copyWith(
                                date: _date,
                                nurseName: _nurseNameController.text.trim(),
                                shiftType: _shiftType,
                                clientPrice: _currentClientPrice,
                                nursePrice: _currentNursePrice,
                                notes: _notesController.text.trim(),
                                startTime: _startTime,
                                endTime: _endTime,
                                hoursCount: _hoursCount,
                              );

                              await provider.updateServiceDay(updated);

                              if (context.mounted) {
                                Navigator.pop(context, true);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'تم تحديث وردية الممرض "${updated.nurseName}" وحسابات الخدمة بنجاح',
                                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: AppTheme.accent,
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.event_busy_rounded, size: 18),
                      label: const Text(
                        'إلغاء / حذف هذا اليوم (وزيادة رصيد العميل)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, fontFamily: 'Cairo'),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () async {
                              final isExplicit = !widget.serviceDay.id.startsWith('calc_');
                              final action = await showDeleteServiceDayDialog(
                                context: context,
                                provider: provider,
                                client: widget.client,
                                date: _date,
                                clientPrice: widget.serviceDay.clientPrice,
                                nursePrice: widget.serviceDay.nursePrice,
                                nurseName: widget.serviceDay.nurseName,
                                isExplicitManualRecord: isExplicit,
                              );
                              if (action == null || action == DeleteServiceDayAction.cancel) return;
                              setState(() => _isSubmitting = true);
                              if (action == DeleteServiceDayAction.markDayOffRefund) {
                                await provider.markClientDayOff(
                                  clientId: widget.client.id,
                                  date: _date,
                                  notes:
                                      'إلغاء يوم خدمة من شاشة التعديل (رد ${widget.serviceDay.clientPrice.toStringAsFixed(0)} ج لرصيد العميل)',
                                );
                              } else if (action == DeleteServiceDayAction.removeManualOverrideOnly && isExplicit) {
                                await provider.deleteServiceDay(widget.serviceDay.id, markAsDayOff: false);
                              }
                              if (context.mounted) {
                                Navigator.pop(context, true);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      action == DeleteServiceDayAction.markDayOffRefund
                                          ? 'تم إلغاء اليوم ← زاد رصيد ${widget.client.name} بمبلغ +${widget.serviceDay.clientPrice.toStringAsFixed(0)} ج.م'
                                          : 'تم حذف التعديل اليدوي فقط (يبقى اليوم تلقائياً في العقد)',
                                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: action == DeleteServiceDayAction.markDayOffRefund
                                        ? const Color(0xFF059669)
                                        : Colors.blueGrey.shade700,
                                  ),
                                );
                              }
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
