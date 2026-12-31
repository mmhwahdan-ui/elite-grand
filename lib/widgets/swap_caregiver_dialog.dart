import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../models/dispatch_invitation_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_date_format.dart';

/// نافذة تبديل التمريض داخل كارت الحالة:
/// - اختيار الممرض البديل ببحث فوري من قاعدة بيانات الكوادر (مع إنذار فوري ضد البلوك العام) أو إدخال يدوي
/// - تحديد سعر التمريض الجديد وتاريخ سريان التبديل
/// - سؤال صريح: هل اتفاق العميل على نفس السعر أم سيتغير سعر العميل اعتباراً من تاريخ تبديل التمريض؟
/// - حماية وتثبيت الحسابات والأيام القديمة تلقائياً قبل تاريخ التبديل مع عرض مقارنة الربح اليومي فوراً
class SwapCaregiverDialog extends StatefulWidget {
  final ClientModel client;
  final String? oldNurseName;

  const SwapCaregiverDialog({
    super.key,
    required this.client,
    this.oldNurseName,
  });

  @override
  State<SwapCaregiverDialog> createState() => _SwapCaregiverDialogState();
}

class _SwapCaregiverDialogState extends State<SwapCaregiverDialog> {
  late DateTime _effectiveDate;
  late TimeOfDay _swapTime;
  late TimeOfDay _outgoingStartTime;
  late TimeOfDay _incomingEndTime;
  bool _splitHandoverDay = true;
  bool _incomingEndManuallyChanged = false;
  late DateTime _clientPriceEffectiveDate;
  bool _clientPriceDateManuallyChanged = false;
  final TextEditingController _searchCtrl = TextEditingController();
  late TextEditingController _newNurseNameCtrl;
  late TextEditingController _newNursePhoneCtrl;
  late TextEditingController _newNurseNidCtrl;
  late TextEditingController _newNurseQualCtrl;
  late TextEditingController _newNursePriceCtrl;
  late TextEditingController _newClientPriceCtrl;
  late TextEditingController _outgoingPayOverrideCtrl;
  late TextEditingController _incomingPayOverrideCtrl;
  late TextEditingController _reasonCtrl;
  late TextEditingController _clientLocationUrlCtrl;
  bool _sendDispatchOnSwap = true;

  CaregiverModel? _selectedCaregiver;
  bool _changeClientPrice = false; // false = نفس سعر العميل | true = تغيير سعر العميل من تاريخ التبديل
  bool _createCaregiverIfMissing = true;
  bool _isLoading = false;

  String get effectiveOldNurseName =>
      (widget.oldNurseName != null && widget.oldNurseName!.trim().isNotEmpty)
          ? widget.oldNurseName!.trim()
          : ((widget.client.nurseAssigned ?? '').trim().isNotEmpty
              ? widget.client.nurseAssigned!.trim()
              : 'غير محدد');

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _effectiveDate = DateTime(now.year, now.month, now.day);
    _swapTime = TimeOfDay.fromDateTime(now);
    _outgoingStartTime = const TimeOfDay(hour: 8, minute: 0);
    _incomingEndTime = widget.client.serviceType == 'hours24'
        ? const TimeOfDay(hour: 8, minute: 0)
        : const TimeOfDay(hour: 20, minute: 0);
    final oldName = effectiveOldNurseName;
    _splitHandoverDay = oldName != 'غير محدد' && oldName != 'متغير';
    _clientPriceEffectiveDate = _effectiveDate;
    _newNurseNameCtrl = TextEditingController();
    _newNursePhoneCtrl = TextEditingController();
    _newNurseNidCtrl = TextEditingController();
    _newNurseQualCtrl = TextEditingController();
    _newNursePriceCtrl = TextEditingController(
      text: widget.client.nurseDailyPrice > 0 ? widget.client.nurseDailyPrice.toStringAsFixed(0) : '',
    );
    _newClientPriceCtrl = TextEditingController(
      text: widget.client.dailyPrice > 0 ? widget.client.dailyPrice.toStringAsFixed(0) : '',
    );
    _outgoingPayOverrideCtrl = TextEditingController();
    _incomingPayOverrideCtrl = TextEditingController();
    _reasonCtrl = TextEditingController();
    _clientLocationUrlCtrl = TextEditingController(text: widget.client.locationUrl);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _newNurseNameCtrl.dispose();
    _newNursePhoneCtrl.dispose();
    _newNurseNidCtrl.dispose();
    _newNurseQualCtrl.dispose();
    _newNursePriceCtrl.dispose();
    _newClientPriceCtrl.dispose();
    _outgoingPayOverrideCtrl.dispose();
    _incomingPayOverrideCtrl.dispose();
    _reasonCtrl.dispose();
    _clientLocationUrlCtrl.dispose();
    super.dispose();
  }

  double _hoursBetween(TimeOfDay start, TimeOfDay end) {
    final sMin = start.hour * 60 + start.minute;
    final eMin = end.hour * 60 + end.minute;
    int diff = eMin - sMin;
    if (diff <= 0) diff += 24 * 60;
    return (diff / 60.0).clamp(0.5, 24.0);
  }

  String _formatSwapTime(TimeOfDay t) {
    final hour12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final mm = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'ص' : 'م';
    return '$hour12:$mm $period';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final dateFormat = ArabicDateFmt.date;
    final oldNurse = effectiveOldNurseName;

    // Outgoing caregiver & client live settlement up to effectiveDate - 1
    final allClientShifts = provider.getEffectiveClientServiceDays(widget.client);
    final oldNurseShifts = allClientShifts
        .where((s) => provider.isNurseNameMatch(s.nurseName, oldNurse))
        .toList();
    final elapsedShifts = oldNurseShifts.where((s) {
      final dNorm = DateTime(s.date.year, s.date.month, s.date.day);
      return dNorm.isBefore(_effectiveDate);
    }).toList();
    final futureShifts = allClientShifts.where((s) {
      final dNorm = DateTime(s.date.year, s.date.month, s.date.day);
      return !dNorm.isBefore(_effectiveDate);
    }).toList();

    final oldNurseElapsedEarned = elapsedShifts.fold(0.0, (sum, s) => sum + s.nursePrice);
    final oldNurseTotalReceived = provider.getNurseTotalReceived(oldNurse);
    final oldCg = provider.findCaregiverByName(oldNurse);
    final oldOpening = (oldCg != null && oldCg.openingBalance > 0) ? oldCg.openingBalance : 0.0;
    final netDueOldNurseAtSwap = (oldNurseElapsedEarned + oldOpening) - oldNurseTotalReceived;

    // Live searchable pool of non-blocked caregivers (supports Name, National ID, Phone, Code, Area, Specialty)
    final query = _searchCtrl.text.trim().toLowerCase();
    final normQueryDigits = CaregiverModel.normalizeEgyptianPhone(query);
    final rawDigitsQuery = query
        .replaceAll('٠', '0').replaceAll('١', '1').replaceAll('٢', '2').replaceAll('٣', '3').replaceAll('٤', '4')
        .replaceAll('٥', '5').replaceAll('٦', '6').replaceAll('٧', '7').replaceAll('٨', '8').replaceAll('٩', '9')
        .replaceAll(RegExp(r'[^0-9]'), '');
    final candidateCaregivers = provider.caregivers.where((c) {
      if (c.isBlocked || c.isBlockedOffice) return false;
      if (provider.isNurseNameMatch(c.name, oldNurse)) return false;
      if (query.isEmpty) return true;
      return c.name.toLowerCase().contains(query) ||
          c.code.toLowerCase().contains(query) ||
          c.phone.contains(query) ||
          (normQueryDigits.length >= 4 && c.phone.contains(normQueryDigits)) ||
          (rawDigitsQuery.length >= 4 && c.nationalId.contains(rawDigitsQuery)) ||
          c.nationalId.contains(query) ||
          c.qualification.toLowerCase().contains(query) ||
          c.residenceArea.toLowerCase().contains(query);
    }).toList();
    candidateCaregivers.sort((a, b) {
      if (a.isRecommended != b.isRecommended) return a.isRecommended ? -1 : 1;
      final aWork = a.isCurrentlyWorking || provider.getCaregiverCurrentCase(a.name) != null;
      final bWork = b.isCurrentlyWorking || provider.getCaregiverCurrentCase(b.name) != null;
      if (aWork != bWork) return aWork ? 1 : -1;
      return a.name.compareTo(b.name);
    });

    // Real-time Blacklist / Blocked Office check on entered phone, National ID, search box, or name
    final typedPhone = _newNursePhoneCtrl.text.trim();
    final typedNid = _newNurseNidCtrl.text.trim();
    CaregiverModel? blacklistHit = provider.findBlockedCaregiverOrOffice(
      phone: typedPhone.length >= 9 ? typedPhone : (rawDigitsQuery.length >= 10 && rawDigitsQuery.length <= 12 ? rawDigitsQuery : null),
      nationalId: typedNid.length >= 10 ? typedNid : (rawDigitsQuery.length >= 10 ? rawDigitsQuery : null),
    );
    if (blacklistHit == null && _newNurseNameCtrl.text.trim().length >= 3) {
      final qName = _newNurseNameCtrl.text.trim().toLowerCase();
      for (final c in provider.caregivers) {
        if (c.isBlocked && c.name.toLowerCase() == qName) {
          blacklistHit = c;
          break;
        }
      }
    }

    // Live daily profit comparison
    final oldClientRate = widget.client.dailyPrice;
    final oldNurseRate = widget.client.nurseDailyPrice;
    final oldDailyProfit = oldClientRate - oldNurseRate;

    final parsedNewNursePrice = double.tryParse(_newNursePriceCtrl.text.trim()) ?? oldNurseRate;
    final parsedNewClientPrice = _changeClientPrice
        ? (double.tryParse(_newClientPriceCtrl.text.trim()) ?? oldClientRate)
        : oldClientRate;
    final newDailyProfit = parsedNewClientPrice - parsedNewNursePrice;
    final profitDiff = newDailyProfit - oldDailyProfit;

    final isManualNew = _newNurseNameCtrl.text.trim().isNotEmpty &&
        provider.findCaregiverByName(_newNurseNameCtrl.text.trim()) == null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 680,
            maxHeight: MediaQuery.of(context).size.height * 0.92,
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
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'تبديل التمريض من داخل الحالة',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          Text(
                            'الحالة: ${widget.client.name} • التمريض الحالي: $oldNurse',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Color(0xFFFEF3C7), fontWeight: FontWeight.bold),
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
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Effective Date & Outgoing Nurse Protection Summary
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFCD34D)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.calendar_today_rounded, color: Color(0xFFB45309), size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'تاريخ بدء التبديل: ${dateFormat.format(_effectiveDate)}',
                                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 13.5, color: Color(0xFF78350F)),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.edit_calendar_rounded, size: 15),
                                  label: const Text('تغيير التاريخ', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFB45309),
                                    side: const BorderSide(color: Color(0xFFD97706)),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    minimumSize: const Size(0, 32),
                                  ),
                                  onPressed: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: _effectiveDate,
                                      firstDate: DateTime(2024),
                                      lastDate: DateTime(2030),
                                    );
                                    if (picked != null) {
                                      setState(() {
                                        _effectiveDate = DateTime(picked.year, picked.month, picked.day);
                                        if (!_clientPriceDateManuallyChanged) {
                                          _clientPriceEffectiveDate = _effectiveDate;
                                        }
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            // Swap Time Picker + Quick Shift Handoff Times
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Icon(Icons.access_time_rounded, color: Color(0xFFB45309), size: 17),
                                Text(
                                  'توقيت تبديل الخدمة: ${_formatSwapTime(_swapTime)}',
                                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 12.5, color: Color(0xFF78350F)),
                                ),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.schedule_rounded, size: 14),
                                  label: const Text('تغيير التوقيت', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFB45309),
                                    side: const BorderSide(color: Color(0xFFD97706)),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    minimumSize: const Size(0, 28),
                                  ),
                                  onPressed: () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime: _swapTime,
                                    );
                                    if (picked != null) {
                                      setState(() => _swapTime = picked);
                                    }
                                  },
                                ),
                                ActionChip(
                                  label: const Text('08:00 ص', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => setState(() => _swapTime = const TimeOfDay(hour: 8, minute: 0)),
                                ),
                                ActionChip(
                                  label: const Text('08:00 م', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => setState(() => _swapTime = const TimeOfDay(hour: 20, minute: 0)),
                                ),
                              ],
                            ),
                            if (oldNurse != 'غير محدد' && oldNurse != 'متغير') ...[
                              const SizedBox(height: 10),
                              Builder(builder: (_) {
                                final fullShiftHrs = AppProvider.standardShiftHoursForType(widget.client.serviceType);
                                final outHrs = _hoursBetween(_outgoingStartTime, _swapTime).clamp(0.5, fullShiftHrs - 0.5);
                                final inHrs = _incomingEndManuallyChanged
                                    ? _hoursBetween(_swapTime, _incomingEndTime).clamp(0.5, fullShiftHrs)
                                    : (fullShiftHrs - outHrs).clamp(0.5, fullShiftHrs);
                                final autoOutWage = (oldNurseRate * (outHrs / fullShiftHrs)).roundToDouble();
                                final autoInWage = (parsedNewNursePrice * (inHrs / fullShiftHrs)).roundToDouble();
                                final shownOutWage = double.tryParse(_outgoingPayOverrideCtrl.text.trim()) ?? autoOutWage;
                                final shownInWage = double.tryParse(_incomingPayOverrideCtrl.text.trim()) ?? autoInWage;

                                return Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: _splitHandoverDay ? const Color(0xFFF5F3FF) : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: _splitHandoverDay ? const Color(0xFFA78BFA) : const Color(0xFFCBD5E1),
                                      width: _splitHandoverDay ? 1.4 : 1.0,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Switch(
                                            value: _splitHandoverDay,
                                            activeColor: const Color(0xFF6D28D9),
                                            onChanged: (v) => setState(() => _splitHandoverDay = v),
                                          ),
                                          const SizedBox(width: 4),
                                          const Expanded(
                                            child: Text(
                                              '🔄 إظهار الممرضتين في يوم التبديل وحساب أجر كل بنت أوتوماتيك بالساعة',
                                              style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF4C1D95)),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (_splitHandoverDay) ...[
                                        const SizedBox(height: 6),
                                        // Outgoing nurse timing & auto wage
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: const Color(0xFFFCD34D)),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '1) المغادرة: $oldNurse (${outHrs % 1 == 0 ? outHrs.toStringAsFixed(0) : outHrs.toStringAsFixed(1)} س)',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF92400E)),
                                                    ),
                                                  ),
                                                  Text(
                                                    'أوتوماتيك: ${autoOutWage.toStringAsFixed(0)} ج',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFFB45309)),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 5),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  OutlinedButton.icon(
                                                    icon: const Icon(Icons.play_arrow_rounded, size: 13),
                                                    label: Text('استلمت: ${_formatSwapTime(_outgoingStartTime)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), minimumSize: const Size(0, 26)),
                                                    onPressed: () async {
                                                      final p = await showTimePicker(context: context, initialTime: _outgoingStartTime);
                                                      if (p != null) setState(() => _outgoingStartTime = p);
                                                    },
                                                  ),
                                                  Text('← سلمت: ${_formatSwapTime(_swapTime)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF78350F))),
                                                  SizedBox(
                                                    width: 110,
                                                    height: 28,
                                                    child: TextField(
                                                      controller: _outgoingPayOverrideCtrl,
                                                      keyboardType: TextInputType.number,
                                                      onChanged: (_) => setState(() {}),
                                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                                      decoration: InputDecoration(
                                                        hintText: '${autoOutWage.toStringAsFixed(0)} ج (تلقائي)',
                                                        isDense: true,
                                                        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        // Incoming nurse timing & auto wage
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: const Color(0xFF6EE7B7)),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '2) المستلمة: ${_newNurseNameCtrl.text.trim().isEmpty ? "الممرضة الجديدة" : _newNurseNameCtrl.text.trim()} (${inHrs % 1 == 0 ? inHrs.toStringAsFixed(0) : inHrs.toStringAsFixed(1)} س)',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                                                    ),
                                                  ),
                                                  Text(
                                                    'أوتوماتيك: ${autoInWage.toStringAsFixed(0)} ج',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 5),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Text('استلمت: ${_formatSwapTime(_swapTime)} ←', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF065F46))),
                                                  OutlinedButton.icon(
                                                    icon: const Icon(Icons.flag_rounded, size: 13),
                                                    label: Text('نهاية الوردية: ${_formatSwapTime(_incomingEndTime)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), minimumSize: const Size(0, 26)),
                                                    onPressed: () async {
                                                      final p = await showTimePicker(context: context, initialTime: _incomingEndTime);
                                                      if (p != null) {
                                                        setState(() {
                                                          _incomingEndTime = p;
                                                          _incomingEndManuallyChanged = true;
                                                        });
                                                      }
                                                    },
                                                  ),
                                                  SizedBox(
                                                    width: 110,
                                                    height: 28,
                                                    child: TextField(
                                                      controller: _incomingPayOverrideCtrl,
                                                      keyboardType: TextInputType.number,
                                                      onChanged: (_) => setState(() {}),
                                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                                      decoration: InputDecoration(
                                                        hintText: '${autoInWage.toStringAsFixed(0)} ج (تلقائي)',
                                                        isDense: true,
                                                        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '✅ العميل يتحسب عليه يوم واحد فقط (${parsedNewClientPrice.toStringAsFixed(0)} ج) • مجموع أجر الممرضتين في يوم التبديل: ${(shownOutWage + shownInWage).toStringAsFixed(0)} ج',
                                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              'سيتم تجميد وحفظ الأيام السابقة (${elapsedShifts.length} يوم) باسم «$oldNurse» وبالأسعار القديمة (${oldClientRate.toStringAsFixed(0)} ج عميل / ${oldNurseRate.toStringAsFixed(0)} ج تمريض) دون أي تعديل رجعي.',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.bold),
                            ),
                            if (oldNurse != 'غير محدد' && oldNurse != 'متغير') ...[
                              const SizedBox(height: 4),
                              Text(
                                'موقف «$oldNurse» حتى قبل التبديل: ${netDueOldNurseAtSwap > 0.5 ? 'له ${netDueOldNurseAtSwap.toStringAsFixed(0)} ج.م' : (netDueOldNurseAtSwap < -0.5 ? 'عليه سلفة ${netDueOldNurseAtSwap.abs().toStringAsFixed(0)} ج.م' : 'حسابه خالص 0 ج.م')}',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: netDueOldNurseAtSwap > 0.5 ? const Color(0xFFB45309) : (netDueOldNurseAtSwap < -0.5 ? Colors.red.shade800 : Colors.green.shade800),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 2. Choose New Caregiver (Searchable Directory + Manual Entry)
                      const Text(
                        '1) اختيار التمريض الجديد وبياناته:',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: AppTheme.primary),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: 'ابحث بالاسم، الرقم القومي، الموبايل، الكود، أو المنطقة...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () => setState(() => _searchCtrl.clear()),
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 138,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: candidateCaregivers.isEmpty
                            ? const Center(
                                child: Text(
                                  'لا توجد نتائج مطابقة — يمكنك إدخال اسم الكادر يدوياً بالأسفل',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.blueGrey),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(6),
                                itemCount: candidateCaregivers.length > 40 ? 40 : candidateCaregivers.length,
                                separatorBuilder: (_, __) => const Divider(height: 6),
                                itemBuilder: (context, idx) {
                                  final cg = candidateCaregivers[idx];
                                  final isSel = _selectedCaregiver?.id == cg.id;
                                  final cgWorking = cg.isCurrentlyWorking || provider.getCaregiverCurrentCase(cg.name) != null;
                                  return InkWell(
                                    onTap: () {
                                      setState(() {
                                        _selectedCaregiver = cg;
                                        _newNurseNameCtrl.text = cg.name;
                                        _newNursePhoneCtrl.text = cg.phone;
                                        _newNurseNidCtrl.text = cg.nationalId;
                                        _newNurseQualCtrl.text = cg.qualification;
                                        if (cg.dailyPrice > 0) {
                                          _newNursePriceCtrl.text = cg.dailyPrice.toStringAsFixed(0);
                                        }
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: isSel ? const Color(0xFFFEF3C7) : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        border: isSel ? Border.all(color: const Color(0xFFD97706)) : null,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            isSel ? Icons.check_circle_rounded : Icons.person_outline_rounded,
                                            size: 18,
                                            color: isSel ? const Color(0xFFB45309) : Colors.blueGrey,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Wrap(
                                                  spacing: 5,
                                                  crossAxisAlignment: WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      cg.name,
                                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900),
                                                    ),
                                                    Text(
                                                      '(${cg.code})',
                                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.indigo, fontWeight: FontWeight.bold),
                                                    ),
                                                    if (cg.isRecommended)
                                                      const Icon(Icons.star_rounded, size: 14, color: Color(0xFFD97706)),
                                                  ],
                                                ),
                                                Text(
                                                  '${cg.qualification.isNotEmpty ? cg.qualification : 'تمريض'}${cg.phone.isNotEmpty ? ' • ${cg.phone}' : ''}${cg.nationalId.isNotEmpty ? ' • قومي: ${cg.nationalId}' : ''}${cg.residenceArea.isNotEmpty ? ' • ${cg.residenceArea}' : ''}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.blueGrey),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: cgWorking ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              cgWorking ? 'يعمل بحالة' : 'متاح',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: cgWorking ? Colors.red.shade700 : const Color(0xFF047857),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 10),

                      // Selected / Manual Nurse Fields
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _newNurseNameCtrl,
                              onChanged: (_) => setState(() {
                                if (_selectedCaregiver != null && _selectedCaregiver!.name != _newNurseNameCtrl.text.trim()) {
                                  _selectedCaregiver = null;
                                }
                              }),
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                labelText: 'اسم الممرض الجديد *',
                                prefixIcon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _newNursePriceCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900),
                              decoration: InputDecoration(
                                labelText: 'سعر التمريض الجديد *',
                                suffixText: 'ج/يوم',
                                prefixIcon: const Icon(Icons.payments_outlined, size: 19),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _newNursePhoneCtrl,
                              keyboardType: TextInputType.phone,
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                              decoration: InputDecoration(
                                labelText: 'موبايل الممرض الجديد (للتحقق والتواصل)',
                                prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _newNurseNidCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                              decoration: InputDecoration(
                                labelText: 'الرقم القومي (14 رقم — فحص البلوك)',
                                prefixIcon: const Icon(Icons.badge_outlined, size: 18),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _newNurseQualCtrl,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                        decoration: InputDecoration(
                          labelText: 'التخصص (تمريض خاص / حكومي / جليسة)',
                          prefixIcon: const Icon(Icons.medical_services_outlined, size: 18),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      if (isManualNew)
                        CheckboxListTile(
                          value: _createCaregiverIfMissing,
                          onChanged: (v) => setState(() => _createCaregiverIfMissing = v ?? true),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: const Text(
                            'إضافة وتكويد الممرض الجديد تلقائياً في سجل الكوادر',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                          ),
                        ),

                      // Real-Time RED Blacklist Alert!
                      if (blacklistHit != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.shade600, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.gpp_bad_rounded, color: Colors.red.shade800, size: 24),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'تحذير حماية! هذا الرقم/الاسم مطابق لسجل محظور في البلوك العام: «${blacklistHit.name}» (${blacklistHit.code}) — السبب: ${blacklistHit.blockReason ?? 'محظور بمشاكل'}',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.red.shade900),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // 3. Explicit Client Price Agreement Question (Same Price vs New Price from Switch Date)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF7DD3FC)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.price_change_rounded, color: Color(0xFF0369A1), size: 20),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '2) هل اتفاق العميل على نفس السعر أم سيتغير اعتباراً من تبديل التمريض؟',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0C4A6E)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildPriceChoiceCard(
                                    selected: !_changeClientPrice,
                                    title: 'نفس سعر العميل الحالي',
                                    subtitle: '${oldClientRate.toStringAsFixed(0)} ج/يوم (ثابت)',
                                    icon: Icons.lock_outline_rounded,
                                    activeColor: const Color(0xFF0369A1),
                                    onTap: () => setState(() => _changeClientPrice = false),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildPriceChoiceCard(
                                    selected: _changeClientPrice,
                                    title: 'تغيير سعر العميل',
                                    subtitle: 'تلقائياً من ${dateFormat.format(_clientPriceEffectiveDate)}',
                                    icon: Icons.edit_rounded,
                                    activeColor: const Color(0xFF0F766E),
                                    onTap: () => setState(() {
                                      _changeClientPrice = true;
                                      if (!_clientPriceDateManuallyChanged) {
                                        _clientPriceEffectiveDate = _effectiveDate;
                                      }
                                    }),
                                  ),
                                ),
                              ],
                            ),
                            if (_changeClientPrice) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _newClientPriceCtrl,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      onChanged: (_) => setState(() {}),
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                                      decoration: InputDecoration(
                                        labelText: 'سعر العميل الجديد *',
                                        suffixText: 'ج/يوم',
                                        prefixIcon: const Icon(Icons.monetization_on_outlined, color: Color(0xFF0F766E)),
                                        filled: true,
                                        fillColor: Colors.white,
                                        isDense: true,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.event_rounded, size: 16),
                                    label: Text(
                                      'من ${dateFormat.format(_clientPriceEffectiveDate)}',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF0F766E),
                                      side: const BorderSide(color: Color(0xFF0F766E)),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: _clientPriceEffectiveDate,
                                        firstDate: DateTime(2024),
                                        lastDate: DateTime(2030),
                                      );
                                      if (picked != null) {
                                        setState(() {
                                          _clientPriceEffectiveDate = DateTime(picked.year, picked.month, picked.day);
                                          _clientPriceDateManuallyChanged = true;
                                        });
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 10),
                            // Live Profit Comparison Bar
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFBAE6FD)),
                              ),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 4,
                                alignment: WrapAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'ربح الشركة القديم: ${oldDailyProfit.toStringAsFixed(0)} ج/يوم',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    'ربح الشركة الجديد: ${newDailyProfit.toStringAsFixed(0)} ج/يوم (${profitDiff >= 0 ? '+${profitDiff.toStringAsFixed(0)}' : profitDiff.toStringAsFixed(0)} ج)',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: newDailyProfit >= 0 ? const Color(0xFF047857) : Colors.red.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 4. Client WhatsApp Location & Auto Dispatch Invitation (No Client Phone!)
                      Builder(builder: (_) {
                        final parsedLoc = DispatchInvitationModel.parseCoordinatesFromText(_clientLocationUrlCtrl.text);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF34D399), width: 1.3),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: _sendDispatchOnSwap,
                                activeColor: const Color(0xFF0F766E),
                                onChanged: (v) => setState(() => _sendDispatchOnSwap = v ?? true),
                                title: const Text(
                                  '🚗 إرسال دعوة تحرّك على البرنامج لمقدم الخدمة الجديد مع لوكيشن الحالة',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                                ),
                                subtitle: const Text(
                                  '🔒 بدون إظهار رقم تليفون العميل • يُمنع إثبات الحضور حتى الوصول عند العميل (≤ 500م)',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: _clientLocationUrlCtrl,
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                                decoration: InputDecoration(
                                  labelText: '📍 رابط لوكيشن الحالة (من واتساب العميل)',
                                  hintText: 'الصق رابط Google Maps أو الإحداثيات (يُحفظ تلقائياً في ملف العميل)',
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                              if (parsedLoc != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  '✅ تم التقاط إحداثيات الحالة (${parsedLoc.lat.toStringAsFixed(5)}, ${parsedLoc.lng.toStringAsFixed(5)}) — قفل الحضور التلقائي داخل 500 متر مفعّل!',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF166534)),
                                ),
                              ],
                            ],
                          ),
                        );
                      }),

                      // 5. Reason / Notes
                      TextField(
                        controller: _reasonCtrl,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                        decoration: InputDecoration(
                          labelText: 'سبب التبديل / ملاحظات (اختياري)',
                          hintText: 'مثال: ظروف خاصة بالممرض السابق / طلب الأسرة...',
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      if (futureShifts.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'ملاحظة: سيتم تحديث عدد (${futureShifts.length}) وردية مسجلة من تاريخ ${dateFormat.format(_effectiveDate)} فصاعداً تلقائياً.',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF1D4ED8), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Footer Buttons
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  border: Border(top: BorderSide(color: Colors.grey.shade300)),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isLoading ? null : () => Navigator.pop(context),
                      child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: _isLoading ? null : _handleSwap,
                      icon: _isLoading
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.swap_horiz_rounded, size: 19),
                      label: Text(
                        _isLoading ? 'جارٍ التبديل وتحديث الحسابات...' : 'تأكيد تبديل التمريض',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFB45309),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
  }

  Widget _buildPriceChoiceCard({
    required bool selected,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? activeColor.withValues(alpha: 0.12) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? activeColor : const Color(0xFFCBD5E1),
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 18,
              color: selected ? activeColor : Colors.grey,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: selected ? activeColor : const Color(0xFF1E293B),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSwap() async {
    final newNurse = _newNurseNameCtrl.text.trim();
    if (newNurse.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى اختيار أو إدخال اسم التمريض الجديد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        ),
      );
      return;
    }

    final newNursePrice = double.tryParse(_newNursePriceCtrl.text.trim());
    if (newNursePrice == null || newNursePrice < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال سعر التمريض الجديد بشكل صحيح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        ),
      );
      return;
    }

    double? newClientPrice;
    if (_changeClientPrice) {
      newClientPrice = double.tryParse(_newClientPriceCtrl.text.trim());
      if (newClientPrice == null || newClientPrice <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى إدخال سعر العميل الجديد بشكل صحيح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        );
        return;
      }
    }

    setState(() => _isLoading = true);

    try {
      final provider = context.read<AppProvider>();
      final fullShiftHrs = AppProvider.standardShiftHoursForType(widget.client.serviceType);
      final outHrs = _hoursBetween(_outgoingStartTime, _swapTime).clamp(0.5, fullShiftHrs - 0.5);
      final inHrs = _incomingEndManuallyChanged
          ? _hoursBetween(_swapTime, _incomingEndTime).clamp(0.5, fullShiftHrs)
          : (fullShiftHrs - outHrs).clamp(0.5, fullShiftHrs);
      final outOverride = double.tryParse(_outgoingPayOverrideCtrl.text.trim());
      final inOverride = double.tryParse(_incomingPayOverrideCtrl.text.trim());

      await provider.swapCaregiverMidWeek(
        clientId: widget.client.id,
        oldNurseName: effectiveOldNurseName,
        newNurseName: newNurse,
        effectiveDate: _effectiveDate,
        swapTimeLabel: _formatSwapTime(_swapTime),
        newNurseDailyPrice: newNursePrice,
        newClientDailyPrice: newClientPrice,
        clientPriceEffectiveDate: newClientPrice != null ? _clientPriceEffectiveDate : null,
        newNursePhone: _newNursePhoneCtrl.text.trim(),
        newNurseNationalId: _newNurseNidCtrl.text.trim(),
        newNurseQualification: _newNurseQualCtrl.text.trim(),
        createCaregiverIfMissing: _createCaregiverIfMissing,
        reason: _reasonCtrl.text.trim(),
        splitHandoverDay: _splitHandoverDay,
        outgoingStartTime: _formatSwapTime(_outgoingStartTime),
        outgoingEndTime: _formatSwapTime(_swapTime),
        incomingStartTime: _formatSwapTime(_swapTime),
        incomingEndTime: _formatSwapTime(_incomingEndTime),
        outgoingHours: outHrs,
        incomingHours: inHrs,
        outgoingNursePriceOverride: outOverride,
        incomingNursePriceOverride: inOverride,
      );

      if (_sendDispatchOnSwap) {
        final locText = _clientLocationUrlCtrl.text.trim();
        await provider.sendDispatchInvitation(
          clientId: widget.client.id,
          nurseName: newNurse,
          locationUrl: locText.isNotEmpty ? locText : widget.client.locationUrl,
          scheduledDate: _effectiveDate,
          scheduledTimeLabel: _formatSwapTime(_swapTime),
          nurseDailyPrice: newNursePrice,
          shiftType: widget.client.serviceType,
          notes: _reasonCtrl.text.trim(),
        );
      } else if (_clientLocationUrlCtrl.text.trim().isNotEmpty &&
          _clientLocationUrlCtrl.text.trim() != widget.client.locationUrl) {
        await provider.updateClientLocation(
          clientId: widget.client.id,
          locationUrl: _clientLocationUrlCtrl.text.trim(),
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newClientPrice != null
                  ? 'تم تبديل التمريض إلى «$newNurse» (${newNursePrice.toStringAsFixed(0)} ج) وتعديل سعر العميل إلى ${newClientPrice.toStringAsFixed(0)} ج بنجاح'
                  : 'تم تبديل التمريض إلى «$newNurse» (${newNursePrice.toStringAsFixed(0)} ج) مع بقاء سعر العميل ثابتاً بنجاح',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: const Color(0xFF047857),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
        );
      }
    }
  }
}
