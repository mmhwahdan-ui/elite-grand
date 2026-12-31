import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../models/service_day_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_date_format.dart';
import 'delete_service_day_dialog.dart';
import 'searchable_entity_picker.dart';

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

  final FocusNode _mainNurseFocus = FocusNode();
  final FocusNode _secondNurseFocus = FocusNode();
  bool _showMainSuggestions = false;
  bool _showSecondSuggestions = false;

  late String _startTime;
  late String _endTime;
  double? _hoursCount;
  late bool _markManualCheckOut;

  // قسم التبديل بين ممرضتين مفعّل تلقائياً دائماً بدون سويتش — بمجرد اختيار الممرضة المستلمة يُحسب الاثنان بالساعة أوتوماتيك!
  late TextEditingController _secondNurseCtrl;
  late TextEditingController _secondNurseFullRateCtrl;
  late TimeOfDay _outStartTod;
  late TimeOfDay _swapTod;
  late TimeOfDay _inEndTod;
  late TextEditingController _outPayOverrideCtrl;
  late TextEditingController _inPayOverrideCtrl;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _date = widget.serviceDay.date;
    final outDay = widget.pairedOutgoingDay;
    final inDay = widget.pairedIncomingDay;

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
    _shiftType = widget.serviceDay.shiftType.isNotEmpty
        ? widget.serviceDay.shiftType
        : (widget.client.serviceType.isNotEmpty ? widget.client.serviceType : 'hours24');

    // تعبئة وقت استلام الخدمة ووقت إنهائها تلقائياً دائماً مع إمكانية التعديل بضغطة واحدة
    final TimeOfDay initialStartTod = _parseTimeToTod(widget.serviceDay.startTime) ??
        (widget.serviceDay.checkInAt != null
            ? TimeOfDay.fromDateTime(widget.serviceDay.checkInAt!.toLocal())
            : const TimeOfDay(hour: 8, minute: 0));
    final TimeOfDay initialEndTod = _parseTimeToTod(widget.serviceDay.endTime) ??
        (widget.serviceDay.checkOutAt != null
            ? TimeOfDay.fromDateTime(widget.serviceDay.checkOutAt!.toLocal())
            : _suggestEndTod(initialStartTod, _shiftType));

    _startTime = (widget.serviceDay.startTime != null && widget.serviceDay.startTime!.trim().isNotEmpty)
        ? widget.serviceDay.startTime!.trim()
        : _formatTimeOfDay(initialStartTod);
    _endTime = (widget.serviceDay.endTime != null && widget.serviceDay.endTime!.trim().isNotEmpty)
        ? widget.serviceDay.endTime!.trim()
        : _formatTimeOfDay(initialEndTod);
    _hoursCount = widget.serviceDay.hoursCount ?? AppProvider.standardShiftHoursForType(_shiftType);
    _markManualCheckOut = widget.serviceDay.checkOutAt != null;

    _secondNurseCtrl = TextEditingController(text: initInNurse);
    _secondNurseFullRateCtrl = TextEditingController(
      text: widget.client.nurseDailyPrice > 0 ? widget.client.nurseDailyPrice.toStringAsFixed(0) : '400',
    );
    _outStartTod = _parseTimeToTod(outDay?.startTime) ?? initialStartTod;
    _swapTod = _parseTimeToTod(inDay?.startTime ?? outDay?.endTime) ?? const TimeOfDay(hour: 20, minute: 0);
    _inEndTod = _parseTimeToTod(inDay?.endTime) ?? _suggestEndTod(_outStartTod, _shiftType);
    _outPayOverrideCtrl = TextEditingController(
      text: outDay != null ? outDay.nursePrice.toStringAsFixed(0) : '',
    );
    _inPayOverrideCtrl = TextEditingController(
      text: inDay != null ? inDay.nursePrice.toStringAsFixed(0) : '',
    );

    _mainNurseFocus.addListener(() {
      if (!_mainNurseFocus.hasFocus && mounted) {
        setState(() => _showMainSuggestions = false);
      }
    });
    _secondNurseFocus.addListener(() {
      if (!_secondNurseFocus.hasFocus && mounted) {
        setState(() => _showSecondSuggestions = false);
      }
    });
  }

  TimeOfDay? _parseTimeToTod(String? label) {
    final mins = AppProvider.parseTimeLabelToMinutes(label);
    if (mins == null) return null;
    return TimeOfDay(hour: (mins ~/ 60) % 24, minute: mins % 60);
  }

  TimeOfDay _suggestEndTod(TimeOfDay start, String shiftType) {
    int addHours = 12;
    if (shiftType == 'hours24') addHours = 24;
    if (shiftType == 'hours8') addHours = 8;
    if (shiftType == 'hours10') addHours = 10;
    return TimeOfDay(hour: (start.hour + addHours) % 24, minute: start.minute);
  }

  @override
  void dispose() {
    _mainNurseFocus.dispose();
    _secondNurseFocus.dispose();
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
    final end = _suggestEndTod(start, _shiftType);
    setState(() {
      _endTime = _formatTimeOfDay(end);
      _outStartTod = start;
      _inEndTod = end;
    });
  }

  List<String> _searchCaregiverNames(AppProvider provider, String query, {String? excludeExact}) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final allNames = provider.allNurseNames;
    final ex = excludeExact?.trim();
    final results = <String>[];
    for (final name in allNames) {
      if (ex != null && ex.isNotEmpty && name == ex) continue;
      final cg = provider.findCaregiverByName(name);
      final activeCase = provider.getCaregiverCurrentCase(name);
      if (matchesCaregiverQuery(
        query: q,
        nurseName: name,
        caregiver: cg,
        activeClientName: activeCase,
      )) {
        results.add(name);
        if (results.length >= 7) break;
      }
    }
    return results;
  }

  Widget _buildSuggestionsDropdown({
    required AppProvider provider,
    required List<String> matches,
    required void Function(String name, CaregiverModel? cg) onPick,
  }) {
    if (matches.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF0F766E), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: matches.map((name) {
          final cg = provider.findCaregiverByName(name);
          final isBlocked = cg?.isBlocked == true;
          final activeCase = provider.getCaregiverCurrentCase(name);
          return InkWell(
            onTap: () => onPick(name, cg),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Icon(
                    isBlocked ? Icons.block_rounded : Icons.person_rounded,
                    size: 18,
                    color: isBlocked ? Colors.red : const Color(0xFF0F766E),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: isBlocked ? Colors.red.shade700 : const Color(0xFF0F172A),
                          ),
                        ),
                        if (cg != null && (cg.phone.isNotEmpty || cg.code.isNotEmpty || activeCase != null))
                          Text(
                            '${cg.code.isNotEmpty ? "كود: ${cg.code}" : ""}${cg.phone.isNotEmpty ? " • 📱 ${cg.phone}" : ""}${activeCase != null ? " • 👤 $activeCase" : ""}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                          ),
                      ],
                    ),
                  ),
                  if (cg != null && cg.dailyPrice > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${cg.dailyPrice.toStringAsFixed(0)} ج',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                      ),
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final dateFormat = ArabicDateFmt.date;
    final mainQuery = _nurseNameController.text.trim();
    final secondQuery = _secondNurseCtrl.text.trim();
    final matchedCaregiver = provider.findCaregiverByName(mainQuery);
    final bool hasHandoverSecondNurse =
        secondQuery.isNotEmpty && !provider.isNurseNameMatch(mainQuery, secondQuery);

    final mainMatches = _showMainSuggestions
        ? _searchCaregiverNames(provider, mainQuery, excludeExact: matchedCaregiver?.name)
        : const <String>[];
    final matchedSecondCg = provider.findCaregiverByName(secondQuery);
    final secondMatches = _showSecondSuggestions
        ? _searchCaregiverNames(provider, secondQuery, excludeExact: matchedSecondCg?.name)
        : const <String>[];

    final fullHrs = AppProvider.standardShiftHoursForType(_shiftType);
    final outHrs = _hoursBetweenTod(_outStartTod, _swapTod).clamp(0.5, fullHrs - 0.5);
    final inHrs = (fullHrs - outHrs).clamp(0.5, fullHrs);
    final outFullRate = _currentNursePrice > 0 ? _currentNursePrice : widget.client.nurseDailyPrice;
    final inFullRate = double.tryParse(_secondNurseFullRateCtrl.text.trim()) ?? widget.client.nurseDailyPrice;
    final autoOutPay = (outFullRate * (outHrs / fullHrs)).roundToDouble();
    final autoInPay = (inFullRate * (inHrs / fullHrs)).roundToDouble();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 600,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92,
          ),
          padding: const EdgeInsets.all(22),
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
                              fontWeight: FontWeight.w900,
                              fontFamily: 'Cairo',
                              color: AppTheme.primary,
                            ),
                          ),
                          Text(
                            'العميل: ${widget.client.name} | يوم: ${dateFormat.format(_date)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontFamily: 'Cairo',
                              color: Color(0xFF334155),
                              fontWeight: FontWeight.bold,
                            ),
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
                const SizedBox(height: 14),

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
                                const Icon(Icons.calendar_month, color: AppTheme.primary, size: 22),
                                const SizedBox(width: 10),
                                const Text('تاريخ الوردية:', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold)),
                                const Spacer(),
                                Text(
                                  dateFormat.format(_date),
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900, color: AppTheme.primary),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Smart Search Nurse Field (NO giant 200+ chip wall — shows results ONLY while typing!)
                        TextFormField(
                          controller: _nurseNameController,
                          focusNode: _mainNurseFocus,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900),
                          decoration: InputDecoration(
                            labelText: hasHandoverSecondNurse
                                ? '1) الممرض المسلّم (المغادر) — ابحث بالاسم / التليفون / الرقم القومي *'
                                : 'اسم الممرض القائم بالوردية — ابحث بالاسم / التليفون / الرقم القومي *',
                            prefixIcon: const Icon(Icons.search_rounded, color: Colors.teal),
                            suffixIcon: _nurseNameController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded, size: 19),
                                    tooltip: 'مسح والبحث عن ممرض آخر',
                                    onPressed: () {
                                      setState(() {
                                        _nurseNameController.clear();
                                        _showMainSuggestions = true;
                                      });
                                      _mainNurseFocus.requestFocus();
                                    },
                                  )
                                : null,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            hintText: 'اكتب أول حروف الاسم أو رقم التليفون أو الرقم القومي...',
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'يرجى كتابة أو اختيار اسم الممرض';
                            }
                            return null;
                          },
                          onTap: () => setState(() => _showMainSuggestions = true),
                          onChanged: (_) => setState(() => _showMainSuggestions = true),
                        ),
                        _buildSuggestionsDropdown(
                          provider: provider,
                          matches: mainMatches,
                          onPick: (name, cg) {
                            setState(() {
                              _nurseNameController.text = name;
                              _showMainSuggestions = false;
                            });
                            _mainNurseFocus.unfocus();
                          },
                        ),

                        // Smart Nurse Status / Rate Match Box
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
                                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12.5, fontFamily: 'Cairo'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade50.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.teal.shade300),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.verified, color: Colors.teal, size: 19),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'مقدم الخدمة مسجل بقاعدة البيانات (${matchedCaregiver.code}) • السعر المعتمد: ${matchedCaregiver.dailyPrice.toStringAsFixed(0)} ج/يوم',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.teal, fontFamily: 'Cairo'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (double.tryParse(_nursePriceController.text.trim()) != matchedCaregiver.dailyPrice &&
                                      matchedCaregiver.dailyPrice > 0) ...[
                                    const SizedBox(height: 6),
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _nursePriceController.text = matchedCaregiver.dailyPrice.toStringAsFixed(0);
                                        });
                                      },
                                      icon: const Icon(Icons.check, size: 14),
                                      label: Text(
                                        'تطبيق سعره المعتمد (${matchedCaregiver.dailyPrice.toStringAsFixed(0)} ج)',
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.teal,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        elevation: 0,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 14),

                        // Shift Type Dropdown
                        DropdownButtonFormField<String>(
                          value: _shiftType,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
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
                            if (val != null) {
                              setState(() {
                                _shiftType = val;
                                final curStart = _parseTimeToTod(_startTime) ?? const TimeOfDay(hour: 8, minute: 0);
                                final nextEnd = _suggestEndTod(curStart, val);
                                _endTime = _formatTimeOfDay(nextEnd);
                                _inEndTod = nextEnd;
                                _hoursCount = AppProvider.standardShiftHoursForType(val);
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 14),

                        // Always Auto-Filled Shift Timing (Editable in 1 click)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.blueGrey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.timer_outlined, size: 18, color: AppTheme.primary),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'وقت استلام الخدمة ووقت إنهائها (مضبوط تلقائياً — اضغط للتعديل):',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      onTap: () async {
                                        final init = _parseTimeToTod(_startTime) ?? const TimeOfDay(hour: 8, minute: 0);
                                        final picked = await showTimePicker(context: context, initialTime: init);
                                        if (picked != null) {
                                          setState(() => _startTime = _formatTimeOfDay(picked));
                                          _autoSuggestEndTime(picked);
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.teal.shade300),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Row(
                                              children: [
                                                Icon(Icons.login, size: 15, color: Colors.teal),
                                                SizedBox(width: 4),
                                                Text('وقت الاستلام (حضور)', style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _startTime,
                                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900, color: AppTheme.primary),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () async {
                                        final init = _parseTimeToTod(_endTime) ?? const TimeOfDay(hour: 20, minute: 0);
                                        final picked = await showTimePicker(context: context, initialTime: init);
                                        if (picked != null) {
                                          setState(() {
                                            _endTime = _formatTimeOfDay(picked);
                                            _inEndTod = picked;
                                          });
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.deepOrange.shade300),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Row(
                                              children: [
                                                Icon(Icons.logout, size: 15, color: Colors.deepOrange),
                                                SizedBox(width: 4),
                                                Text('وقت الإنهاء (تسليم)', style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _endTime,
                                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900, color: AppTheme.primary),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (!provider.isNurse) ...[
                                const SizedBox(height: 6),
                                CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  activeColor: const Color(0xFF0F766E),
                                  value: _markManualCheckOut,
                                  onChanged: (v) => setState(() => _markManualCheckOut = v ?? false),
                                  title: const Text(
                                    '🏁 اعتماد وقت الإنهاء أعلاه كـ «إثبات انصراف يدوي (إدارة)»',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                  ),
                                  subtitle: const Text(
                                    'يُغلق الوردية المفتوحة بهذه الساعة ويجدول رادار التسريب بعد ساعتين منها تلقائياً',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Prices Row
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _clientPriceController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900),
                                decoration: InputDecoration(
                                  labelText: 'سعر اليوم للعميل (ج) *',
                                  prefixIcon: const Icon(Icons.person_outline, color: Colors.blue),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  filled: true,
                                  fillColor: Colors.grey.shade50,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty || double.tryParse(v) == null) return 'أدخل سعراً صحيحاً';
                                  return null;
                                },
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _nursePriceController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900),
                                decoration: InputDecoration(
                                  labelText: hasHandoverSecondNurse ? 'يومية المسلّمة الكاملة (ج) *' : 'يومية الممرض (ج) *',
                                  prefixIcon: const Icon(Icons.medical_services, color: Colors.teal),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  filled: true,
                                  fillColor: Colors.grey.shade50,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty || double.tryParse(v) == null) return 'أدخل أجر الممرض';
                                  return null;
                                },
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Profit Indicator
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: _currentProfit >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _currentProfit >= 0 ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('ربح الشركة من هذه الوردية:', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                              Text(
                                '${_currentProfit.toStringAsFixed(0)} ج.م',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'Cairo',
                                  color: _currentProfit >= 0 ? const Color(0xFF047857) : Colors.red,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Always-On Dual-Nurse Hourly Handover Section (NO switch needed!)
                        Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: hasHandoverSecondNurse ? const Color(0xFFF5F3FF) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: hasHandoverSecondNurse ? const Color(0xFF8B5CF6) : const Color(0xFFCBD5E1),
                              width: hasHandoverSecondNurse ? 1.6 : 1.1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.swap_horiz_rounded, color: Color(0xFF6D28D9), size: 20),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '🔄 تبديل بين ممرضتين في نفس اليوم (حساب الاثنين بالساعة تلقائياً)',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF4C1D95)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'اختياري: ابحث عن الممرضة المستلمة الجديدة فقط إذا حدث تبديل في نفس اليوم — سيُحسب أجر الاثنتين بالساعة أوتوماتيك.',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _secondNurseCtrl,
                                focusNode: _secondNurseFocus,
                                onTap: () => setState(() => _showSecondSuggestions = true),
                                onChanged: (_) => setState(() => _showSecondSuggestions = true),
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900),
                                decoration: InputDecoration(
                                  labelText: '2) الممرضة المستلمة الجديدة (ابحث بالاسم / التليفون / الرقم القومي)',
                                  hintText: 'اتركها فارغة إذا كانت وردية ممرضة واحدة فقط...',
                                  prefixIcon: const Icon(Icons.person_search_rounded, color: Color(0xFF6D28D9)),
                                  suffixIcon: _secondNurseCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear_rounded, size: 18),
                                          onPressed: () {
                                            setState(() {
                                              _secondNurseCtrl.clear();
                                              _showSecondSuggestions = false;
                                            });
                                          },
                                        )
                                      : null,
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                              _buildSuggestionsDropdown(
                                provider: provider,
                                matches: secondMatches,
                                onPick: (name, cg) {
                                  setState(() {
                                    _secondNurseCtrl.text = name;
                                    if (cg != null && cg.dailyPrice > 0) {
                                      _secondNurseFullRateCtrl.text = cg.dailyPrice.toStringAsFixed(0);
                                    }
                                    _showSecondSuggestions = false;
                                  });
                                  _secondNurseFocus.unfocus();
                                },
                              ),
                              if (hasHandoverSecondNurse) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _secondNurseFullRateCtrl,
                                        keyboardType: TextInputType.number,
                                        onChanged: (_) => setState(() {}),
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900),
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
                                      icon: const Icon(Icons.access_time_rounded, size: 16),
                                      label: Text('ساعة التبديل: ${_formatTimeOfDay(_swapTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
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
                                      child: Text('بداية المغادرة: ${_formatTimeOfDay(_outStartTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                    ),
                                    OutlinedButton(
                                      onPressed: () async {
                                        final p = await showTimePicker(context: context, initialTime: _inEndTod);
                                        if (p != null) setState(() => _inEndTod = p);
                                      },
                                      child: Text('نهاية الجديدة: ${_formatTimeOfDay(_inEndTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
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
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFF6EE7B7)),
                                  ),
                                  child: Text(
                                    '✅ العميل يُحسب عليه يوم واحد فقط (${_currentClientPrice.toStringAsFixed(0)} ج) — المغادرة (${outHrs.toStringAsFixed(0)} س): ${autoOutPay.toStringAsFixed(0)} ج | الجديدة (${inHrs.toStringAsFixed(0)} س): ${autoInPay.toStringAsFixed(0)} ج',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                  ),
                                ),
                              ],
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
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Submit & Cancel/Delete Day Buttons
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
                        _isSubmitting
                            ? 'جاري الحفظ...'
                            : (hasHandoverSecondNurse
                                ? 'حفظ يوم التبديل (الاثنين بالساعة) وتحديث الحسابات'
                                : 'حفظ التعديلات وتحديث الحسابات'),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, fontFamily: 'Cairo'),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () async {
                              if (!_formKey.currentState!.validate()) return;
                              if (hasHandoverSecondNurse) {
                                final secName = _secondNurseCtrl.text.trim();
                                setState(() => _isSubmitting = true);
                                final outPay = double.tryParse(_outPayOverrideCtrl.text.trim()) ?? autoOutPay;
                                final inPay = double.tryParse(_inPayOverrideCtrl.text.trim()) ?? autoInPay;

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

                              // تحديث checkInAt و checkOutAt الفعليين بناءً على التوقيت اليدوي الذي حددته الإدارة
                              DateTime? syncedCheckInAt = widget.serviceDay.checkInAt;
                              final startMins = AppProvider.parseTimeLabelToMinutes(_startTime);
                              if (startMins != null) {
                                syncedCheckInAt = DateTime(_date.year, _date.month, _date.day, startMins ~/ 60, startMins % 60);
                              }
                              DateTime? syncedCheckOutAt = widget.serviceDay.checkOutAt;
                              if (_markManualCheckOut) {
                                final endMins = AppProvider.parseTimeLabelToMinutes(_endTime);
                                if (endMins != null) {
                                  var candidateOut = DateTime(_date.year, _date.month, _date.day, endMins ~/ 60, endMins % 60);
                                  if (syncedCheckInAt != null && !candidateOut.isAfter(syncedCheckInAt)) {
                                    candidateOut = candidateOut.add(const Duration(days: 1));
                                  }
                                  syncedCheckOutAt = candidateOut;
                                } else {
                                  syncedCheckOutAt ??= DateTime.now();
                                }
                              }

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
                                checkInAt: syncedCheckInAt,
                                checkOutAt: syncedCheckOutAt,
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
                              } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
                                await provider.cancelServiceDayWithoutIncreasingClientBalance(
                                  clientId: widget.client.id,
                                  date: _date,
                                  notes: 'إلغاء يوم خدمة من شاشة التعديل بدون زيادة رصيد العميل (وهدان)',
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
                                          : (action == DeleteServiceDayAction.deleteWithoutClientRefund
                                              ? 'تم إلغاء / حذف اليوم بدون زيادة رصيد ${widget.client.name} ✓'
                                              : 'تم حذف التعديل اليدوي فقط (يبقى اليوم تلقائياً في العقد)'),
                                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: action == DeleteServiceDayAction.markDayOffRefund
                                        ? const Color(0xFF059669)
                                        : (action == DeleteServiceDayAction.deleteWithoutClientRefund
                                            ? const Color(0xFFD97706)
                                            : Colors.blueGrey.shade700),
                                  ),
                                );
                              }
                            },
                    ),
                    if (provider.isManager) ...[
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFB45309),
                          backgroundColor: const Color(0xFFFFFBEB),
                          side: const BorderSide(color: Color(0xFFF59E0B), width: 1.4),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.delete_forever_rounded, size: 19),
                        label: const Text(
                          'إلغاء / حذف هذا اليوم (بدون زيادة رصيد العميل — وهدان)',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, fontFamily: 'Cairo'),
                        ),
                        onPressed: _isSubmitting
                            ? null
                            : () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => Directionality(
                                    textDirection: TextDirection.rtl,
                                    child: AlertDialog(
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                      title: const Text('تأكيد الحذف بدون زيادة رصيد العميل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 15.5)),
                                      content: Text(
                                        'سيتم حذف يوم ${dateFormat.format(_date)} وإلغاؤه من حساب الممرض، مع تثبيت رصيد العميل (${widget.client.name}) كما هو بالضبط بدون زيادته وبدون المساس بالخزينة.\n\nهل تريد المتابعة؟',
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, height: 1.5),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(c, false),
                                          child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                        ),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white),
                                          onPressed: () => Navigator.pop(c, true),
                                          child: const Text('نعم، احذف بدون زيادة الرصيد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                                if (ok != true) return;
                                setState(() => _isSubmitting = true);
                                await provider.cancelServiceDayWithoutIncreasingClientBalance(
                                  clientId: widget.client.id,
                                  date: _date,
                                  notes: 'إلغاء / حذف يوم خدمة بدون زيادة رصيد العميل (صلاحية أ/ وهدان)',
                                );
                                if (context.mounted) {
                                  Navigator.pop(context, true);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'تم حذف يوم ${dateFormat.format(_date)} بدون زيادة رصيد ${widget.client.name} ✓',
                                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                      ),
                                      backgroundColor: const Color(0xFFD97706),
                                    ),
                                  );
                                }
                              },
                      ),
                    ],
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
