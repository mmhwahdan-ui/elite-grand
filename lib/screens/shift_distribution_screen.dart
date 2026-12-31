import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../models/service_day_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/delete_service_day_dialog.dart';
import '../widgets/edit_service_day_dialog.dart';
import '../utils/arabic_date_format.dart';

class ShiftDistributionScreen extends StatefulWidget {
  final String? initialClientId;
  final bool embedded;

  const ShiftDistributionScreen({
    super.key,
    this.initialClientId,
    this.embedded = false,
  });

  @override
  State<ShiftDistributionScreen> createState() => _ShiftDistributionScreenState();
}

class _ShiftDistributionScreenState extends State<ShiftDistributionScreen> {
  String? _selectedClientId;
  bool _showAllClients = false;
  String _rangeMode = 'last7'; // 'last7', 'last14', 'last30', 'since_start', 'custom'
  DateTime? _customStart;
  DateTime? _customEnd;
  final Set<String> _selectedDateKeys = {};

  static const List<String> _arabicWeekdays = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  @override
  void initState() {
    super.initState();
    _selectedClientId = widget.initialClientId;
    if (widget.initialClientId != null) {
      _showAllClients = true;
    }
  }

  String _dateKey(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  DateTime _parseDateKey(String key) {
    final parts = key.split('-');
    return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
  }

  String _arabicWeekdayName(DateTime d) {
    return _arabicWeekdays[(d.weekday - 1).clamp(0, 6)];
  }

  List<DateTime> _buildDatesForRange(ClientModel client, AppProvider provider) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime start;
    DateTime end = today;

    switch (_rangeMode) {
      case 'last14':
        start = today.subtract(const Duration(days: 13));
        break;
      case 'last30':
        start = today.subtract(const Duration(days: 29));
        break;
      case 'since_start':
        DateTime earliest = client.startDate != null
            ? DateTime(client.startDate!.year, client.startDate!.month, client.startDate!.day)
            : today.subtract(const Duration(days: 6));
        final logged = provider.serviceDays.where((d) => d.clientId == client.id);
        for (final d in logged) {
          final dn = DateTime(d.date.year, d.date.month, d.date.day);
          if (dn.isBefore(earliest)) earliest = dn;
          if (dn.isAfter(end)) end = dn;
        }
        if (client.endDate != null) {
          final cEnd = DateTime(client.endDate!.year, client.endDate!.month, client.endDate!.day);
          if (cEnd.isAfter(end)) end = cEnd;
        }
        start = earliest;
        // Safety cap to prevent huge accidental multi-year render
        if (end.difference(start).inDays > 120) {
          start = end.subtract(const Duration(days: 120));
        }
        break;
      case 'custom':
        start = _customStart ?? today.subtract(const Duration(days: 6));
        end = _customEnd ?? today;
        break;
      case 'last7':
      default:
        start = today.subtract(const Duration(days: 6));
        break;
    }

    if (start.isAfter(end)) {
      final tmp = start;
      start = end;
      end = tmp;
    }

    final List<DateTime> dates = [];
    DateTime cur = end;
    while (!cur.isBefore(start)) {
      dates.add(cur);
      cur = cur.subtract(const Duration(days: 1));
    }
    return dates;
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023, 1, 1),
      lastDate: today.add(const Duration(days: 60)),
      initialDateRange: DateTimeRange(
        start: _customStart ?? today.subtract(const Duration(days: 13)),
        end: _customEnd ?? today,
      ),
      helpText: 'اختر الفترة الزمنية (يدعم أي تواريخ سابقة)',
      cancelText: 'إلغاء',
      confirmText: 'عرض الفترة',
      saveText: 'تطبيق',
    );
    if (picked != null) {
      setState(() {
        _customStart = DateTime(picked.start.year, picked.start.month, picked.start.day);
        _customEnd = DateTime(picked.end.year, picked.end.month, picked.end.day);
        _rangeMode = 'custom';
        _selectedDateKeys.clear();
      });
    }
  }

  Future<void> _pickPastDateAndAssign(AppProvider provider, ClientModel client) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: today.subtract(const Duration(days: 1)),
      firstDate: DateTime(2023, 1, 1),
      lastDate: today.add(const Duration(days: 60)),
      helpText: 'اختر التاريخ القديم أو المطلوب توزيعه',
      cancelText: 'إلغاء',
      confirmText: 'متابعة التوزيع',
    );
    if (picked != null && mounted) {
      final normalized = DateTime(picked.year, picked.month, picked.day);
      await _openAssignShiftDialog(
        provider: provider,
        client: client,
        dates: [normalized],
      );
    }
  }

  Future<void> _openAssignShiftDialog({
    required AppProvider provider,
    required ClientModel client,
    required List<DateTime> dates,
  }) async {
    if (dates.isEmpty) return;

    final isSingle = dates.length == 1;
    final singleDate = dates.first;
    final existingLogged = isSingle ? provider.getLoggedDayForClientDate(client.id, singleDate) : null;
    final isContractDay = isSingle && provider.isDateInClientContractSchedule(client, singleDate);

    // Build unified caregivers catalog (coded caregivers first, then any extra names)
    final List<CaregiverModel> caregivers = List<CaregiverModel>.from(provider.caregivers)
      ..sort((a, b) => a.name.compareTo(b.name));
    final Set<String> knownCanonical = caregivers.map((c) => provider.getCanonicalNurseName(c.name)).toSet();
    final List<String> extraNames = provider.allNurseNames
        .where((n) => !knownCanonical.contains(provider.getCanonicalNurseName(n)))
        .toList();

    String initialNurse = '';
    double initialNursePrice = client.nurseDailyPrice;
    double initialClientPrice = client.dailyPrice;
    String initialShiftType = client.serviceType;
    String initialNotes = '';

    if (existingLogged != null && existingLogged.shiftType != 'day_off') {
      initialNurse = existingLogged.nurseName;
      initialNursePrice = existingLogged.nursePrice;
      initialClientPrice = existingLogged.clientPrice;
      initialShiftType = existingLogged.shiftType;
      initialNotes = existingLogged.notes;
    } else if (isContractDay && (client.nurseAssigned ?? '').trim().isNotEmpty) {
      initialNurse = client.nurseAssigned!.trim();
    }

    final nurseNameCtrl = TextEditingController(text: initialNurse);
    final nursePriceCtrl = TextEditingController(
      text: initialNursePrice > 0 ? initialNursePrice.toStringAsFixed(0) : '',
    );
    final clientPriceCtrl = TextEditingController(
      text: initialClientPrice > 0 ? initialClientPrice.toStringAsFixed(0) : '',
    );
    final notesCtrl = TextEditingController(text: initialNotes);
    final searchCtrl = TextEditingController();
    String selectedShiftType = initialShiftType == 'day_off' ? client.serviceType : initialShiftType;
    String? wageSourceHint;
    bool continueFollowingDays = true;
    bool isHandoverSplit = false;
    final outgoingNurseCtrl = TextEditingController(text: initialNurse);
    final outgoingRateCtrl = TextEditingController(
      text: initialNursePrice > 0 ? initialNursePrice.toStringAsFixed(0) : '',
    );
    TimeOfDay outStartTod = const TimeOfDay(hour: 8, minute: 0);
    TimeOfDay swapTod = const TimeOfDay(hour: 20, minute: 0);
    TimeOfDay inEndTod = selectedShiftType == 'hours24'
        ? const TimeOfDay(hour: 8, minute: 0)
        : const TimeOfDay(hour: 20, minute: 0);
    bool isSaving = false;

    String fmtTod(TimeOfDay t) {
      final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
      final m = t.minute.toString().padLeft(2, '0');
      return '${h.toString().padLeft(2, '0')}:$m ${t.period == DayPeriod.am ? 'ص' : 'م'}';
    }
    double hrsDiff(TimeOfDay a, TimeOfDay b) {
      int d = (b.hour * 60 + b.minute) - (a.hour * 60 + a.minute);
      if (d <= 0) d += 24 * 60;
      return (d / 60.0).clamp(0.5, 24.0);
    }

    final dateFmt = ArabicDateFmt.date;

    await showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final query = searchCtrl.text.trim().toLowerCase();
            final filteredCaregivers = caregivers.where((cg) {
              if (query.isEmpty) return true;
              return cg.name.toLowerCase().contains(query) ||
                  cg.code.toLowerCase().contains(query) ||
                  cg.phone.contains(query);
            }).toList();
            final filteredExtra = extraNames.where((n) {
              if (query.isEmpty) return true;
              return n.toLowerCase().contains(query);
            }).toList();

            final parsedNursePrice = double.tryParse(nursePriceCtrl.text.trim()) ?? 0.0;
            final parsedClientPrice = double.tryParse(clientPriceCtrl.text.trim()) ?? 0.0;
            final dayProfit = parsedClientPrice - parsedNursePrice;

            return Directionality(
              textDirection: TextDirection.rtl,
              child: Dialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Dialog Header
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: const BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month_rounded, color: Color(0xFF2DD4BF), size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isSingle
                                        ? 'توزيع وردية ${_arabicWeekdayName(singleDate)} (${dateFmt.format(singleDate)})'
                                        : 'توزيع سريع لعدد (${dates.length}) أيام مختارة',
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    'العميل: ${client.name} • بدون أي تكرار في الحساب',
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFCCFBF1),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(dialogCtx),
                              icon: const Icon(Icons.close, color: Colors.white, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ],
                        ),
                      ),

                      // Body
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Quick Caregiver Picker
                              const Text(
                                '1. اختر الممرضة التي عملت في هذا اليوم:',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: searchCtrl,
                                onChanged: (_) => setDialogState(() {}),
                                decoration: InputDecoration(
                                  hintText: 'ابحث باسم الممرضة أو الكود...',
                                  prefixIcon: const Icon(Icons.search, size: 18),
                                  isDense: true,
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                constraints: const BoxConstraints(maxHeight: 155),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: (filteredCaregivers.isEmpty && filteredExtra.isEmpty)
                                    ? const Padding(
                                        padding: EdgeInsets.all(12),
                                        child: Center(
                                          child: Text(
                                            'لا توجد نتائج — يمكنك كتابة الاسم بالأسفل',
                                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                                          ),
                                        ),
                                      )
                                    : ListView(
                                        shrinkWrap: true,
                                        padding: const EdgeInsets.all(6),
                                        children: [
                                          ...filteredCaregivers.map((cg) {
                                            final isSelected = provider.isNurseNameMatch(nurseNameCtrl.text, cg.name);
                                            return InkWell(
                                              onTap: () {
                                                setDialogState(() {
                                                  nurseNameCtrl.text = cg.name;
                                                  if (cg.dailyPrice > 0) {
                                                    nursePriceCtrl.text = cg.dailyPrice.toStringAsFixed(0);
                                                    wageSourceHint =
                                                        'تم جلب يومية "${cg.name}" المسجلة (${cg.dailyPrice.toStringAsFixed(0)} ج.م) — يمكنك تعديلها لهذا اليوم';
                                                  } else if (client.nurseDailyPrice > 0) {
                                                    nursePriceCtrl.text = client.nurseDailyPrice.toStringAsFixed(0);
                                                    wageSourceHint =
                                                        'تم وضع يومية العقد الافتراضية (${client.nurseDailyPrice.toStringAsFixed(0)} ج.م) — عدّلها إذا كان أجرها مختلفاً';
                                                  }
                                                });
                                              },
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                margin: const EdgeInsets.only(bottom: 4),
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                decoration: BoxDecoration(
                                                  color: isSelected ? const Color(0xFFCCFBF1) : Colors.white,
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: isSelected ? AppTheme.primary : Colors.grey.shade200,
                                                    width: isSelected ? 1.5 : 1,
                                                  ),
                                                ),
                                                child: Row(
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: isSelected ? AppTheme.primary : const Color(0xFFE2E8F0),
                                                        borderRadius: BorderRadius.circular(6),
                                                      ),
                                                      child: Text(
                                                        cg.code.isNotEmpty ? cg.code : 'كادر',
                                                        style: TextStyle(
                                                          fontFamily: 'Cairo',
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.bold,
                                                          color: isSelected ? Colors.white : AppTheme.primary,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        cg.name,
                                                        style: const TextStyle(
                                                          fontFamily: 'Cairo',
                                                          fontSize: 12.5,
                                                          fontWeight: FontWeight.bold,
                                                          color: AppTheme.primary,
                                                        ),
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                    if (cg.dailyPrice > 0)
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFECFDF5),
                                                          borderRadius: BorderRadius.circular(6),
                                                        ),
                                                        child: Text(
                                                          '${cg.dailyPrice.toStringAsFixed(0)} ج',
                                                          style: const TextStyle(
                                                            fontFamily: 'Cairo',
                                                            fontSize: 11,
                                                            fontWeight: FontWeight.bold,
                                                            color: Color(0xFF047857),
                                                          ),
                                                        ),
                                                      ),
                                                    if (isSelected) ...[
                                                      const SizedBox(width: 6),
                                                      const Icon(Icons.check_circle, color: AppTheme.primary, size: 18),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            );
                                          }),
                                          ...filteredExtra.map((name) {
                                            final isSelected = provider.isNurseNameMatch(nurseNameCtrl.text, name);
                                            return InkWell(
                                              onTap: () {
                                                setDialogState(() {
                                                  nurseNameCtrl.text = name;
                                                  wageSourceHint = 'حدد الأجر اليومي المتفق عليه مع "$name" لهذا اليوم';
                                                });
                                              },
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                margin: const EdgeInsets.only(bottom: 4),
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                decoration: BoxDecoration(
                                                  color: isSelected ? const Color(0xFFCCFBF1) : Colors.white,
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: isSelected ? AppTheme.primary : Colors.grey.shade200,
                                                  ),
                                                ),
                                                child: Row(
                                                  children: [
                                                    const Icon(Icons.person_outline, size: 16, color: Colors.blueGrey),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        name,
                                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                                                      ),
                                                    ),
                                                    if (isSelected) const Icon(Icons.check_circle, color: AppTheme.primary, size: 18),
                                                  ],
                                                ),
                                              ),
                                            );
                                          }),
                                        ],
                                      ),
                              ),
                              const SizedBox(height: 10),

                              // Manual Name confirmation field
                              TextField(
                                controller: nurseNameCtrl,
                                onChanged: (_) => setDialogState(() {}),
                                decoration: InputDecoration(
                                  labelText: 'اسم الممرضة المختارة (أو اكتب اسماً جديداً)',
                                  prefixIcon: const Icon(Icons.badge_outlined, size: 18),
                                  isDense: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Daily Wage Inputs (Per-Nurse Custom Wage + Client Daily Price)
                              const Text(
                                '2. الأجر اليومي لهذه الممرضة وسعر العميل:',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
                              ),
                              if (wageSourceHint != null) ...[
                                const SizedBox(height: 4),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFBFDBFE)),
                                  ),
                                  child: Text(
                                    wageSourceHint!,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1D4ED8),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: nursePriceCtrl,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      onChanged: (_) => setDialogState(() {}),
                                      decoration: InputDecoration(
                                        labelText: 'يومية الممرضة (ج.م)',
                                        prefixIcon: const Icon(Icons.payments_outlined, size: 18, color: Color(0xFF047857)),
                                        isDense: true,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: clientPriceCtrl,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      onChanged: (_) => setDialogState(() {}),
                                      decoration: InputDecoration(
                                        labelText: 'سعر العميل (ج.م)',
                                        prefixIcon: const Icon(Icons.receipt_long_outlined, size: 18, color: Color(0xFF1D4ED8)),
                                        isDense: true,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              // Live Accounting Impact Preview
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: dayProfit >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: dayProfit >= 0 ? const Color(0xFF6EE7B7) : Colors.red.shade300,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'أجر الممرضة${isSingle ? "" : " (${dates.length} أيام)"}:',
                                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                        ),
                                        Text(
                                          '${(parsedNursePrice * dates.length).toStringAsFixed(0)} ج.م',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF047857),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'ربح الشركة الصافي${isSingle ? " في اليوم" : " للإجمالي"}:',
                                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                        ),
                                        Text(
                                          '${(dayProfit * dates.length).toStringAsFixed(0)} ج.م',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: dayProfit >= 0 ? AppTheme.primary : Colors.red.shade700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),

                              // Shift Type selector
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _buildShiftTypeChip('hours12', '12 ساعة', selectedShiftType, (v) => setDialogState(() => selectedShiftType = v)),
                                  _buildShiftTypeChip('hours24', '24 ساعة', selectedShiftType, (v) => setDialogState(() => selectedShiftType = v)),
                                  _buildShiftTypeChip('hours10', '10 ساعات', selectedShiftType, (v) => setDialogState(() => selectedShiftType = v)),
                                  _buildShiftTypeChip('hours8', '8 ساعات', selectedShiftType, (v) => setDialogState(() => selectedShiftType = v)),
                                ],
                              ),
                              const SizedBox(height: 10),

                              TextField(
                                controller: notesCtrl,
                                decoration: InputDecoration(
                                  labelText: 'ملاحظات (اختياري)',
                                  isDense: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                              if (isSingle) ...[
                                const SizedBox(height: 10),
                                Builder(builder: (_) {
                                  final fullHrs = AppProvider.standardShiftHoursForType(selectedShiftType);
                                  final outHrs = hrsDiff(outStartTod, swapTod).clamp(0.5, fullHrs - 0.5);
                                  final inHrs = (fullHrs - outHrs).clamp(0.5, fullHrs);
                                  final outFullRate = double.tryParse(outgoingRateCtrl.text.trim()) ?? client.nurseDailyPrice;
                                  final inFullRate = double.tryParse(nursePriceCtrl.text.trim()) ?? client.nurseDailyPrice;
                                  final autoOut = (outFullRate * (outHrs / fullHrs)).roundToDouble();
                                  final autoIn = (inFullRate * (inHrs / fullHrs)).roundToDouble();

                                  return Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isHandoverSplit ? const Color(0xFFF5F3FF) : const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isHandoverSplit ? const Color(0xFF8B5CF6) : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        SwitchListTile(
                                          contentPadding: EdgeInsets.zero,
                                          dense: true,
                                          activeColor: const Color(0xFF6D28D9),
                                          value: isHandoverSplit,
                                          onChanged: (v) => setDialogState(() => isHandoverSplit = v),
                                          title: const Text(
                                            '🔄 يوم تبديل بين ممرضتين (إظهار الاثنين بالساعات وحساب أوتوماتيك)',
                                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF4C1D95)),
                                          ),
                                        ),
                                        if (isHandoverSplit) ...[
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Expanded(
                                                flex: 2,
                                                child: TextField(
                                                  controller: outgoingNurseCtrl,
                                                  decoration: InputDecoration(
                                                    labelText: 'الممرضة المغادرة (اللي سلّمت)',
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
                                                  controller: outgoingRateCtrl,
                                                  keyboardType: TextInputType.number,
                                                  onChanged: (_) => setDialogState(() {}),
                                                  decoration: InputDecoration(
                                                    labelText: 'يوميتها (ج)',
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
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              OutlinedButton(
                                                onPressed: () async {
                                                  final p = await showTimePicker(context: context, initialTime: outStartTod);
                                                  if (p != null) setDialogState(() => outStartTod = p);
                                                },
                                                child: Text('بداية المغادرة: ${fmtTod(outStartTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                              ),
                                              OutlinedButton(
                                                onPressed: () async {
                                                  final p = await showTimePicker(context: context, initialTime: swapTod);
                                                  if (p != null) setDialogState(() => swapTod = p);
                                                },
                                                child: Text('ساعة التبديل: ${fmtTod(swapTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF6D28D9))),
                                              ),
                                              OutlinedButton(
                                                onPressed: () async {
                                                  final p = await showTimePicker(context: context, initialTime: inEndTod);
                                                  if (p != null) setDialogState(() => inEndTod = p);
                                                },
                                                child: Text('نهاية الجديدة: ${fmtTod(inEndTod)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            'حساب تلقائي: المغادرة (${outHrs.toStringAsFixed(0)} س = ${autoOut.toStringAsFixed(0)} ج) • الجديدة (${inHrs.toStringAsFixed(0)} س = ${autoIn.toStringAsFixed(0)} ج)',
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                }),
                              ],
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: continueFollowingDays ? const Color(0xFFF0FDFA) : const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: continueFollowingDays ? const Color(0xFF5EEAD4) : const Color(0xFFFCD34D),
                                  ),
                                ),
                                child: SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  activeColor: const Color(0xFF0F766E),
                                  value: continueFollowingDays,
                                  onChanged: (v) => setDialogState(() => continueFollowingDays = v),
                                  title: Text(
                                    continueFollowingDays
                                        ? '🔄 استمرار هذا الممرض للأيام التالية لحين تبديله يدوياً'
                                        : '⏸️ سد إجازة مؤقت (لهذا اليوم فقط دون تغيير الممرض المستمر)',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900),
                                  ),
                                  subtitle: Text(
                                    continueFollowingDays
                                        ? 'لن يرجع النظام تلقائياً للممرض القديم أبداً إلا إذا بدّلته يدوياً'
                                        : 'سيعود التشغيل في اليوم التالي للممرض المستمر على الحالة',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Footer buttons
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                          border: Border(top: BorderSide(color: Colors.grey.shade200)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: isSaving ? null : () => Navigator.pop(dialogCtx),
                                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                onPressed: isSaving
                                    ? null
                                    : () async {
                                        final chosenNurse = nurseNameCtrl.text.trim();
                                        final nPrice = double.tryParse(nursePriceCtrl.text.trim());
                                        final cPrice = double.tryParse(clientPriceCtrl.text.trim()) ?? client.dailyPrice;
                                        if (chosenNurse.isEmpty) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('يرجى اختيار أو كتابة اسم الممرضة أولاً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                              backgroundColor: Colors.red,
                                            ),
                                          );
                                          return;
                                        }
                                        if (nPrice == null || nPrice < 0) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('يرجى إدخال يومية الممرضة بشكل صحيح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                              backgroundColor: Colors.red,
                                            ),
                                          );
                                          return;
                                        }

                                        setDialogState(() => isSaving = true);
                                        try {
                                          if (isSingle && isHandoverSplit && outgoingNurseCtrl.text.trim().isNotEmpty) {
                                            final fullHrs = AppProvider.standardShiftHoursForType(selectedShiftType);
                                            final outHrs = hrsDiff(outStartTod, swapTod).clamp(0.5, fullHrs - 0.5);
                                            final inHrs = (fullHrs - outHrs).clamp(0.5, fullHrs);
                                            final outFullRate = double.tryParse(outgoingRateCtrl.text.trim()) ?? client.nurseDailyPrice;
                                            final autoOut = (outFullRate * (outHrs / fullHrs)).roundToDouble();
                                            final autoIn = (nPrice * (inHrs / fullHrs)).roundToDouble();
                                            await provider.saveHandoverSplitDay(
                                              clientId: client.id,
                                              date: singleDate,
                                              outgoingNurseName: outgoingNurseCtrl.text.trim(),
                                              outgoingStartTime: fmtTod(outStartTod),
                                              outgoingEndTime: fmtTod(swapTod),
                                              outgoingHours: outHrs,
                                              outgoingNursePrice: autoOut,
                                              incomingNurseName: chosenNurse,
                                              incomingStartTime: fmtTod(swapTod),
                                              incomingEndTime: fmtTod(inEndTod),
                                              incomingHours: inHrs,
                                              incomingNursePrice: autoIn,
                                              clientDailyPrice: cPrice,
                                              incomingFullDailyRate: nPrice,
                                              shiftType: selectedShiftType,
                                              notes: notesCtrl.text,
                                              continueFollowingDays: continueFollowingDays,
                                            );
                                          } else if (isSingle) {
                                            await provider.assignDailyShift(
                                              clientId: client.id,
                                              date: singleDate,
                                              nurseName: chosenNurse,
                                              nursePrice: nPrice,
                                              clientPrice: cPrice,
                                              shiftType: selectedShiftType,
                                              notes: notesCtrl.text,
                                              continueFollowingDays: continueFollowingDays,
                                            );
                                          } else {
                                            await provider.assignBatchDailyShifts(
                                              clientId: client.id,
                                              dates: dates,
                                              nurseName: chosenNurse,
                                              nursePrice: nPrice,
                                              clientPrice: cPrice,
                                              shiftType: selectedShiftType,
                                              notes: notesCtrl.text,
                                              continueFollowingDays: continueFollowingDays,
                                            );
                                          }
                                          if (mounted) {
                                            setState(() => _selectedDateKeys.clear());
                                            Navigator.pop(dialogCtx);
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  isSingle
                                                      ? '✅ تم توزيع وردية ${dateFmt.format(singleDate)} على "$chosenNurse" بأجر ${nPrice.toStringAsFixed(0)} ج.م بدون تكرار'
                                                      : '✅ تم توزيع ${dates.length} أيام على "$chosenNurse" بأجر ${nPrice.toStringAsFixed(0)} ج.م/يوم بدون تكرار',
                                                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                                ),
                                                backgroundColor: const Color(0xFF047857),
                                              ),
                                            );
                                          }
                                        } finally {
                                          if (ctx.mounted) {
                                            setDialogState(() => isSaving = false);
                                          }
                                        }
                                      },
                                icon: isSaving
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.check_circle_outline, size: 18),
                                label: Text(
                                  isSingle ? 'حفظ الوردية ✓' : 'تطبيق على (${dates.length}) أيام ✓',
                                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    nurseNameCtrl.dispose();
    nursePriceCtrl.dispose();
    clientPriceCtrl.dispose();
    notesCtrl.dispose();
    searchCtrl.dispose();
  }

  Widget _buildShiftTypeChip(String value, String label, String current, void Function(String) onSelect) {
    final selected = value == current;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: selected ? Colors.white : AppTheme.primary,
        ),
      ),
      selected: selected,
      selectedColor: AppTheme.primary,
      backgroundColor: const Color(0xFFF1F5F9),
      onSelected: (_) => onSelect(value),
      visualDensity: VisualDensity.compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final allClients = provider.clients;
    final activeOnly = allClients.where((c) => c.status == 'active').toList();
    final visibleClients = (_showAllClients || activeOnly.isEmpty) ? allClients : activeOnly;

    ClientModel? selectedClient;
    if (_selectedClientId != null) {
      selectedClient = allClients.where((c) => c.id == _selectedClientId).firstOrNull;
    }
    if (selectedClient == null && visibleClients.isNotEmpty) {
      selectedClient = visibleClients.first;
      _selectedClientId = selectedClient.id;
    }

    final dateFmt = DateFormat('yyyy/MM/dd');
    final moneyFmt = NumberFormat('#,##0');

    final bodyContent = selectedClient == null
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'لا توجد حالات مسجلة حالياً لتوزيع الورديات عليها.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                textAlign: TextAlign.center,
              ),
            ),
          )
        : Builder(
            builder: (context) {
              final client = selectedClient!;
              final dates = _buildDatesForRange(client, provider);
              final servedDays = provider.getClientServedDaysCount(client);
              final clientCost = provider.getClientAccruedCost(client);
              final nurseCost = provider.getClientNurseCost(client);
              final companyProfit = provider.getClientCompanyProfit(client);
              final nurseDaysMap = provider.getNurseDaysBreakdownForClient(client.id);
              final nurseCostMap = provider.getNurseCostBreakdownForClient(client.id);

              return CustomScrollView(
                slivers: [
                  // 1. Top Controls, Client Selector, Financial Summary & Nurse Breakdown
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Client Selection Card
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.grey.shade200),
                              boxShadow: [
                                BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.person_pin_rounded, color: AppTheme.primary, size: 20),
                                    const SizedBox(width: 6),
                                    const Expanded(
                                      child: Text(
                                        'اختر الحالة / العميل:',
                                        style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: AppTheme.primary),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () => setState(() {
                                        _showAllClients = !_showAllClients;
                                        _selectedDateKeys.clear();
                                      }),
                                      borderRadius: BorderRadius.circular(20),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: _showAllClients ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          _showAllClients ? 'كل الحالات (${allClients.length})' : 'النشطة فقط (${activeOnly.length})',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: _showAllClients ? Colors.white : AppTheme.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                DropdownButtonFormField<String>(
                                  value: visibleClients.any((c) => c.id == client.id) ? client.id : null,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: const Color(0xFFF8FAFC),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  items: visibleClients.map((c) {
                                    final statusLabel = c.status == 'active'
                                        ? 'نشطة'
                                        : (c.status == 'completed' ? 'منتهية' : 'موقوفة/انتظار');
                                    return DropdownMenuItem<String>(
                                      value: c.id,
                                      child: Text(
                                        '${c.name} — ($statusLabel • ${c.dailyPrice.toStringAsFixed(0)} ج/يوم)',
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() {
                                        _selectedClientId = val;
                                        _selectedDateKeys.clear();
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Live Accounting Summary & Nurse Breakdown Card
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.verified_rounded, color: Color(0xFF2DD4BF), size: 18),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'ملخص حسابات "${client.name}" (محسوب بدقة بدون تكرار)',
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    if (constraints.maxWidth < 460) {
                                      return Column(
                                        children: [
                                          Row(
                                            children: [
                                              _buildDarkMetric('أيام الخدمة', '$servedDays يوم', const Color(0xFF38BDF8)),
                                              const SizedBox(width: 6),
                                              _buildDarkMetric('حساب العميل', '${moneyFmt.format(clientCost)} ج', Colors.white),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              _buildDarkMetric('أجور التمريض', '${moneyFmt.format(nurseCost)} ج', const Color(0xFFFBBF24)),
                                              const SizedBox(width: 6),
                                              _buildDarkMetric('ربح الشركة', '${moneyFmt.format(companyProfit)} ج', const Color(0xFF34D399)),
                                            ],
                                          ),
                                        ],
                                      );
                                    }
                                    return Row(
                                      children: [
                                        _buildDarkMetric('أيام الخدمة', '$servedDays يوم', const Color(0xFF38BDF8)),
                                        const SizedBox(width: 6),
                                        _buildDarkMetric('حساب العميل', '${moneyFmt.format(clientCost)} ج', Colors.white),
                                        const SizedBox(width: 6),
                                        _buildDarkMetric('أجور التمريض', '${moneyFmt.format(nurseCost)} ج', const Color(0xFFFBBF24)),
                                        const SizedBox(width: 6),
                                        _buildDarkMetric('ربح الشركة', '${moneyFmt.format(companyProfit)} ج', const Color(0xFF34D399)),
                                      ],
                                    );
                                  },
                                ),
                                if (nurseDaysMap.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  const Divider(color: Color(0xFF334155), height: 1),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'تفصيل مستحقات كل ممرضة في هذه الحالة:',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFCBD5E1)),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: nurseDaysMap.entries.map((entry) {
                                      final nName = entry.key;
                                      final nDays = entry.value;
                                      final nTotal = nurseCostMap[nName] ?? 0.0;
                                      return Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F766E).withOpacity(0.35),
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: const Color(0xFF2DD4BF).withOpacity(0.5)),
                                        ),
                                        child: Text(
                                          '$nName: $nDays يوم = ${moneyFmt.format(nTotal)} ج.م',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Date Range Filters + Add Any Past Date Button
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _buildRangeChip('last7', 'آخر 7 أيام'),
                              _buildRangeChip('last14', 'آخر 14 يوم'),
                              _buildRangeChip('last30', 'آخر 30 يوم'),
                              _buildRangeChip('since_start', 'من بداية الحالة'),
                              ActionChip(
                                avatar: Icon(
                                  Icons.date_range_rounded,
                                  size: 16,
                                  color: _rangeMode == 'custom' ? Colors.white : AppTheme.primary,
                                ),
                                label: Text(
                                  _rangeMode == 'custom' && _customStart != null && _customEnd != null
                                      ? '${dateFmt.format(_customStart!)} - ${dateFmt.format(_customEnd!)}'
                                      : 'فترة قديمة 📅',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: _rangeMode == 'custom' ? Colors.white : AppTheme.primary,
                                  ),
                                ),
                                backgroundColor: _rangeMode == 'custom' ? AppTheme.primary : Colors.white,
                                side: BorderSide(color: Colors.grey.shade300),
                                onPressed: _pickCustomRange,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Quick Action Row: Add Past Date + Multi-Select Bulk Apply
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0F766E),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: () => _pickPastDateAndAssign(provider, client),
                                  icon: const Icon(Icons.history_edu_rounded, size: 18),
                                  label: const Text(
                                    '+ إضافة / توزيع يوم بتاريخ قديم',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Bulk Selection Bar (appears automatically when 1+ days checked)
                          if (_selectedDateKeys.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFCCFBF1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFF0D9488), width: 1.5),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.checklist_rounded, color: Color(0xFF0F766E), size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'محدد (${_selectedDateKeys.length}) أيام',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F766E),
                                      ),
                                    ),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.primary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    ),
                                    onPressed: () {
                                      final chosenDates = _selectedDateKeys.map(_parseDateKey).toList()
                                        ..sort((a, b) => a.compareTo(b));
                                      _openAssignShiftDialog(
                                        provider: provider,
                                        client: client,
                                        dates: chosenDates,
                                      );
                                    },
                                    child: const Text(
                                      'تعيين ممرضة للأيام المختارة',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    onPressed: () => setState(() => _selectedDateKeys.clear()),
                                    icon: const Icon(Icons.close, size: 18, color: Color(0xFF0F766E)),
                                    tooltip: 'إلغاء التحديد',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  ),

                  // 2. Day-by-Day Roster Cards
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 90),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final date = dates[index];
                          return _buildDayCard(
                            provider: provider,
                            client: client,
                            date: date,
                            dateFmt: dateFmt,
                            moneyFmt: moneyFmt,
                          );
                        },
                        childCount: dates.length,
                      ),
                    ),
                  ),
                ],
              );
            },
          );

    if (widget.embedded) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF1F5F9),
          body: bodyContent,
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF1F5F9),
        appBar: AppBar(
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'دفتر توزيع الورديات اليومي 📅',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              Text(
                'توزيع الممرضات يوم بيوم بأجور مخصصة وتواريخ سابقة بدون تكرار',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFCCFBF1)),
              ),
            ],
          ),
        ),
        body: bodyContent,
      ),
    );
  }

  Widget _buildDarkMetric(String label, String value, Color valueColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFCBD5E1)),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: valueColor),
                textAlign: TextAlign.center,
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRangeChip(String mode, String label) {
    final selected = _rangeMode == mode;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: selected ? Colors.white : AppTheme.primary,
        ),
      ),
      selected: selected,
      selectedColor: AppTheme.primary,
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? AppTheme.primary : Colors.grey.shade300),
      onSelected: (_) {
        setState(() {
          _rangeMode = mode;
          _selectedDateKeys.clear();
        });
      },
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildDayCard({
    required AppProvider provider,
    required ClientModel client,
    required DateTime date,
    required DateFormat dateFmt,
    required NumberFormat moneyFmt,
  }) {
    final key = _dateKey(date);
    final isChecked = _selectedDateKeys.contains(key);
    final logged = provider.getLoggedDayForClientDate(client.id, date);
    final inContract = provider.isDateInClientContractSchedule(client, date);

    final bool isDayOff = logged != null && logged.shiftType == 'day_off';
    final bool isManualShift = logged != null && logged.shiftType != 'day_off';
    final bool isAutoContract = logged == null && inContract;

    String statusText;
    Color statusColor;
    Color statusBg;
    Color borderColor;

    if (isManualShift) {
      statusText = 'موزّعة يدوياً ✓';
      statusColor = const Color(0xFF047857);
      statusBg = const Color(0xFFECFDF5);
      borderColor = const Color(0xFF6EE7B7);
    } else if (isDayOff) {
      statusText = 'إجازة / بدون خدمة (0 ج)';
      statusColor = const Color(0xFFB91C1C);
      statusBg = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFCA5A5);
    } else if (isAutoContract) {
      statusText = 'تلقائي من العقد';
      statusColor = const Color(0xFF1D4ED8);
      statusBg = const Color(0xFFEFF6FF);
      borderColor = const Color(0xFFBFDBFE);
    } else {
      statusText = 'خارج أيام العقد';
      statusColor = const Color(0xFF475569);
      statusBg = const Color(0xFFF1F5F9);
      borderColor = Colors.grey.shade300;
    }

    final String nurseName = isManualShift
        ? logged.nurseName
        : (isAutoContract
            ? ((client.nurseAssigned?.trim().isNotEmpty == true) ? client.nurseAssigned!.trim() : 'ممرض غير محدد')
            : '');
    final double nursePrice = isManualShift ? logged.nursePrice : (isAutoContract ? client.nurseDailyPrice : 0.0);
    final double clientPrice = isManualShift ? logged.clientPrice : (isAutoContract ? client.dailyPrice : 0.0);
    final double profit = clientPrice - nursePrice;
    final cg = nurseName.isNotEmpty ? provider.findCaregiverByName(nurseName) : null;

    final bool isWide = MediaQuery.of(context).size.width >= 750;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: isChecked ? 3 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isChecked ? const Color(0xFF0D9488) : borderColor,
          width: isChecked ? 2 : 1.2,
        ),
      ),
      color: isChecked ? const Color(0xFFF0FDFA) : Colors.white,
      child: Padding(
        padding: EdgeInsets.all(isWide ? 16 : 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Checkbox + Weekday/Date + Status Pill
            Row(
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Checkbox(
                    value: isChecked,
                    activeColor: const Color(0xFF0F766E),
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedDateKeys.add(key);
                        } else {
                          _selectedDateKeys.remove(key);
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_arabicWeekdayName(date)}  •  ${dateFmt.format(date)}',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: isWide ? 16 : 13.5,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: isWide ? 12 : 8, vertical: isWide ? 5 : 3),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: isWide ? 13 : 10.5,
                      fontWeight: FontWeight.w900,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Row 2: Nurse & Financial Info (supports displaying BOTH nurses on a handover split day!)
            if (isManualShift || isAutoContract) ...[
              Builder(builder: (_) {
                final splitDays = provider.getLoggedDaysForClientDate(client.id, date);
                if (splitDays.length > 1 && splitDays.any((d) => d.isHandoverSplit)) {
                  return Column(
                    children: splitDays.map((sd) {
                      final isIn = sd.handoverRole == 'incoming';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: isIn ? const Color(0xFFF5F3FF) : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isIn ? const Color(0xFFA78BFA) : const Color(0xFFF59E0B)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: isIn ? const Color(0xFF6D28D9) : const Color(0xFFB45309),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isIn ? '🔄 استلام جديد' : '🔄 تسليم/انصراف',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(sd.nurseName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900)),
                                ),
                                if (sd.timeRangeDisplay.isNotEmpty)
                                  Text(sd.timeRangeDisplay, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF4C1D95))),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                _buildMiniMoneyPill('أجر الممرضة', '${moneyFmt.format(sd.nursePrice)} ج', const Color(0xFF047857), const Color(0xFFECFDF5)),
                                _buildMiniMoneyPill('حصة العميل', '${moneyFmt.format(sd.clientPrice)} ج', const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                }
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.medical_services_outlined, size: isWide ? 20 : 16, color: AppTheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              cg != null && cg.code.isNotEmpty ? '$nurseName (${cg.code})' : nurseName,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: isWide ? 15.5 : 13.5,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primary,
                              ),
                            ),
                          ),
                          Text(
                            isManualShift ? logged.shiftTypeArabic : client.serviceTypeArabic,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueGrey,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _buildMiniMoneyPill('أجر الممرضة', '${moneyFmt.format(nursePrice)} ج', const Color(0xFF047857), const Color(0xFFECFDF5)),
                          _buildMiniMoneyPill('سعر العميل', '${moneyFmt.format(clientPrice)} ج', const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
                          _buildMiniMoneyPill('ربح الشركة', '${moneyFmt.format(profit)} ج', AppTheme.primary, const Color(0xFFF1F5F9)),
                        ],
                      ),
                      if (isManualShift && logged.timeRangeDisplay.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F3FF),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFC4B5FD)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF6D28D9)),
                              const SizedBox(width: 5),
                              Text(
                                '${logged.timeRangeDisplay}${logged.checkOutAt != null ? " • انصراف مثبت ✓" : ""}',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF5B21B6)),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (isManualShift && logged.notes.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'ملاحظة: ${logged.notes}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                        ),
                      ],
                    ],
                  ),
                );
              }),
            ] else if (isDayOff) ...[
              Text(
                'تم تسجيل هذا اليوم بدون خدمة — لن يُحسب على العميل ولن يُحسب لأي ممرضة.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.red.shade700),
              ),
            ] else ...[
              const Text(
                'لا توجد وردية مسجلة في هذا اليوم — اضغط "توزيع وردية" إذا عملت ممرضة في هذا التاريخ.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.blueGrey),
              ),
            ],
            const SizedBox(height: 8),

            // Row 3: Quick Action Buttons
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _openAssignShiftDialog(
                    provider: provider,
                    client: client,
                    dates: [date],
                  ),
                  icon: const Icon(Icons.edit_calendar_rounded, size: 15),
                  label: Text(
                    (isManualShift || isAutoContract) ? 'تغيير الممرضة / الأجر' : 'توزيع وردية لهذا اليوم',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                ),
                if (!isDayOff && (isManualShift || isAutoContract) && !provider.isNurse)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () {
                      final targetDay = isManualShift
                          ? logged
                          : ServiceDayModel(
                              id: 'calc_${client.id}_$key',
                              clientId: client.id,
                              clientName: client.name,
                              date: date,
                              nurseName: nurseName,
                              shiftType: client.serviceType,
                              clientPrice: clientPrice,
                              nursePrice: nursePrice,
                              recordedBy: provider.currentUser?.username ?? 'wahdan',
                              createdAt: DateTime.now(),
                            );
                      showDialog(
                        context: context,
                        builder: (_) => EditServiceDayDialog(
                          serviceDay: targetDay,
                          client: client,
                        ),
                      );
                    },
                    icon: const Icon(Icons.access_time_filled_rounded, size: 15),
                    label: const Text(
                      '🕒 توقيت الحضور / الانصراف',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                if (!isDayOff && (isManualShift || isAutoContract))
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade300),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () async {
                      final action = await showDeleteServiceDayDialog(
                        context: context,
                        provider: provider,
                        client: client,
                        date: date,
                        clientPrice: clientPrice,
                        nursePrice: nursePrice,
                        nurseName: nurseName,
                        isExplicitManualRecord: isManualShift,
                      );
                      if (action == null || action == DeleteServiceDayAction.cancel) return;
                      if (action == DeleteServiceDayAction.markDayOffRefund) {
                        await provider.markClientDayOff(
                          clientId: client.id,
                          date: date,
                          notes: 'إلغاء يوم خدمة من دفتر توزيع الورديات (رد ${clientPrice.toStringAsFixed(0)} ج لرصيد العميل)',
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم إلغاء يوم ${dateFmt.format(date)} ← زاد رصيد ${client.name} بمبلغ +${clientPrice.toStringAsFixed(0)} ج.م وخُصم ${nursePrice.toStringAsFixed(0)} ج.م من الممرض',
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        }
                      } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
                        await provider.cancelServiceDayWithoutIncreasingClientBalance(
                          clientId: client.id,
                          date: date,
                          notes: 'حذف يوم خدمة بدون زيادة رصيد العميل (وهدان)',
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم حذف يوم ${dateFmt.format(date)} بدون زيادة رصيد ${client.name} ✓',
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                              backgroundColor: const Color(0xFFD97706),
                            ),
                          );
                        }
                      } else if (action == DeleteServiceDayAction.removeManualOverrideOnly) {
                        await provider.revertShiftToContractDefault(clientId: client.id, date: date);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم حذف التعديل اليدوي فقط ليوم ${dateFmt.format(date)} (يبقى تلقائياً بالعقد بدون زيادة الرصيد)',
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                              backgroundColor: Colors.blueGrey.shade700,
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.event_busy_rounded, size: 15),
                    label: const Text(
                      'إجازة (0 ج)',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                if (logged != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.blueGrey.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () async {
                      if (isManualShift) {
                        final action = await showDeleteServiceDayDialog(
                          context: context,
                          provider: provider,
                          client: client,
                          date: date,
                          clientPrice: clientPrice,
                          nursePrice: nursePrice,
                          nurseName: nurseName,
                          isExplicitManualRecord: true,
                        );
                        if (action == null || action == DeleteServiceDayAction.cancel) return;
                        if (action == DeleteServiceDayAction.markDayOffRefund) {
                          await provider.markClientDayOff(
                            clientId: client.id,
                            date: date,
                            notes: 'إلغاء يوم خدمة من دفتر توزيع الورديات (رد ${clientPrice.toStringAsFixed(0)} ج لرصيد العميل)',
                          );
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'تم إلغاء يوم ${dateFmt.format(date)} ← زاد رصيد ${client.name} بمبلغ +${clientPrice.toStringAsFixed(0)} ج.م',
                                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                                backgroundColor: const Color(0xFF059669),
                              ),
                            );
                          }
                        } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
                          await provider.cancelServiceDayWithoutIncreasingClientBalance(
                            clientId: client.id,
                            date: date,
                            notes: 'حذف يوم خدمة بدون زيادة رصيد العميل (وهدان)',
                          );
                        } else if (action == DeleteServiceDayAction.removeManualOverrideOnly) {
                          await provider.revertShiftToContractDefault(clientId: client.id, date: date);
                        }
                      } else {
                        final confirmRevert = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => Directionality(
                            textDirection: TextDirection.rtl,
                            child: AlertDialog(
                              title: const Text('إعادة تفعيل اليوم في العقد؟', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              content: Text(
                                'هل تريد إلغاء إجازة يوم ${dateFmt.format(date)} وإعادة احتسابه كيوم عمل على ${client.name} (${client.dailyPrice.toStringAsFixed(0)} ج.م) والممرض (${client.nurseDailyPrice.toStringAsFixed(0)} ج.م)؟',
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo'))),
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                                  child: const Text('نعم، إعادة الاحتساب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (confirmRevert == true) {
                          await provider.revertShiftToContractDefault(clientId: client.id, date: date);
                        }
                      }
                    },
                    icon: const Icon(Icons.restore_rounded, size: 15),
                    label: Text(
                      isDayOff ? 'إلغاء الإجازة' : (inContract ? 'إرجاع للتلقائي' : 'حذف اليوم'),
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniMoneyPill(String label, String value, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}
