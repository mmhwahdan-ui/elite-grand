import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../models/dispatch_invitation_model.dart';
import '../providers/app_provider.dart';
import '../services/location_service.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_date_format.dart';
import 'searchable_entity_picker.dart';

/// نافذة إرسال دعوة تحرّك لمقدم خدمة (جديد أو سابق) + حفظ لوكيشن الحالة المبعوت من العميل
/// ملاحظة أمان: رقم تليفون العميل لا يظهر لمقدم الخدمة نهائياً.
/// تتضمن متابعة الدعوات النشطة مع زر «✅ إثبات حضور يدوي (إدارة)».
class SendDispatchDialog extends StatefulWidget {
  final ClientModel client;
  final String? initialNurseName;

  const SendDispatchDialog({
    super.key,
    required this.client,
    this.initialNurseName,
  });

  @override
  State<SendDispatchDialog> createState() => _SendDispatchDialogState();
}

class _SendDispatchDialogState extends State<SendDispatchDialog> {
  late TextEditingController _locationUrlCtrl;
  late TextEditingController _coordsOptionalCtrl;
  late TextEditingController _nurseSearchCtrl;
  late TextEditingController _nurseRateCtrl;
  late TextEditingController _notesCtrl;
  late DateTime _scheduledDate;
  late TimeOfDay _scheduledTime;
  late String _shiftType;

  final FocusNode _nurseFocus = FocusNode();
  bool _showSuggestions = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _scheduledDate = DateTime(now.year, now.month, now.day);
    _scheduledTime = TimeOfDay.fromDateTime(now);
    _shiftType = widget.client.serviceType.isNotEmpty ? widget.client.serviceType : 'hours24';
    _locationUrlCtrl = TextEditingController(text: widget.client.locationUrl);
    _coordsOptionalCtrl = TextEditingController(
      text: widget.client.hasLocationCoordinates
          ? '${widget.client.locationLatitude!.toStringAsFixed(6)}, ${widget.client.locationLongitude!.toStringAsFixed(6)}'
          : '',
    );
    _nurseSearchCtrl = TextEditingController(text: widget.initialNurseName ?? '');
    _nurseRateCtrl = TextEditingController(
      text: widget.client.nurseDailyPrice > 0 ? widget.client.nurseDailyPrice.toStringAsFixed(0) : '',
    );
    _notesCtrl = TextEditingController();
    _nurseFocus.addListener(() {
      if (!_nurseFocus.hasFocus && mounted) {
        setState(() => _showSuggestions = false);
      }
    });
  }

  @override
  void dispose() {
    _nurseFocus.dispose();
    _locationUrlCtrl.dispose();
    _coordsOptionalCtrl.dispose();
    _nurseSearchCtrl.dispose();
    _nurseRateCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _fmtTod(TimeOfDay t) {
    final h12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final mm = t.minute.toString().padLeft(2, '0');
    return '${h12.toString().padLeft(2, '0')}:$mm ${t.period == DayPeriod.am ? 'ص' : 'م'}';
  }

  ({double lat, double lng})? _effectiveParsedCoords() {
    final fromUrl = DispatchInvitationModel.parseCoordinatesFromText(_locationUrlCtrl.text);
    if (fromUrl != null) return fromUrl;
    final fromExtra = DispatchInvitationModel.parseCoordinatesFromText(_coordsOptionalCtrl.text);
    if (fromExtra != null) return fromExtra;
    return null;
  }

  List<String> _searchNurses(AppProvider provider, String query) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final results = <String>[];
    for (final name in provider.allNurseNames) {
      final cg = provider.findCaregiverByName(name);
      if (cg?.isBlocked == true) continue;
      if (matchesCaregiverQuery(
        query: q,
        nurseName: name,
        caregiver: cg,
        activeClientName: provider.getCaregiverCurrentCase(name),
      )) {
        results.add(name);
        if (results.length >= 7) break;
      }
    }
    return results;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final liveClient = provider.clients.where((c) => c.id == widget.client.id).firstOrNull ?? widget.client;
    final parsedCoords = _effectiveParsedCoords();
    final activeDispatches = provider.getActiveDispatchesForClient(liveClient.id);
    final recentDispatches = provider.dispatchInvitations
        .where((d) => d.clientId == liveClient.id)
        .take(5)
        .toList();

    // مقدمو الخدمة الذين سبق لهم العمل عند هذه الحالة (لإرسال دعوة سريعة لهم بضغطة واحدة)
    final previousNurses = provider
        .getClientCaregiversFinancialBreakdown(liveClient.id)
        .map((e) => (e['nurseName'] as String? ?? '').trim())
        .where((n) => n.isNotEmpty && n != 'متغير')
        .toSet()
        .toList();

    final nurseQuery = _nurseSearchCtrl.text.trim();
    final matchedCg = provider.findCaregiverByName(nurseQuery);
    final matches = _showSuggestions
        ? _searchNurses(provider, nurseQuery).where((n) => n != matchedCg?.name).toList()
        : const <String>[];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 640,
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF0F766E)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.directions_car_filled_rounded, color: Color(0xFF5EEAD4), size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '🚗 دعوة تحرّك ولوكيشن حالة: ${liveClient.name}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          const Text(
                            '🔒 رقم تليفون العميل محجوب تلقائياً — ممنوع إثبات الحضور قبل الوصول داخل 500م',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFCCFBF1)),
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

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Section 1: Client WhatsApp Google Maps Location
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF34D399), width: 1.4),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.location_on_rounded, color: Color(0xFF047857), size: 20),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    '📍 رابط لوكيشن الحالة (المبعوت من العميل على واتساب):',
                                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                                  ),
                                ),
                                if (_locationUrlCtrl.text.trim().isNotEmpty)
                                  TextButton.icon(
                                    onPressed: () => LocationService.openMapUrl(_locationUrlCtrl.text.trim()),
                                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                                    label: const Text('فتح الخريطة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _locationUrlCtrl,
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                hintText: 'الصق هنا رابط Google Maps أو الإحداثيات (مثال: https://maps.google.com/?q=30.075,31.660)',
                                filled: true,
                                fillColor: Colors.white,
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (parsedCoords != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '✅ تم استخراج الإحداثيات (${parsedCoords.lat.toStringAsFixed(5)}, ${parsedCoords.lng.toStringAsFixed(5)}) — سيُمنع إثبات الحضور لو مقدم الخدمة أبعد من 500 متر!',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF166534)),
                                ),
                              )
                            else if (_locationUrlCtrl.text.trim().isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFF59E0B)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '⚠️ الرابط المختصر (goo.gl) هيفتح الخريطة عند الممرض عادي — لكن لقفل إثبات الحضور داخل 500 متر الصق الإحداثيات هنا (اختياري):',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _coordsOptionalCtrl,
                                      onChanged: (_) => setState(() {}),
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                                      decoration: InputDecoration(
                                        hintText: 'مثال: 30.075042, 31.660297',
                                        isDense: true,
                                        filled: true,
                                        fillColor: Colors.white,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () async {
                                  await provider.updateClientLocation(
                                    clientId: liveClient.id,
                                    locationUrl: _locationUrlCtrl.text.trim(),
                                    latitude: parsedCoords?.lat,
                                    longitude: parsedCoords?.lng,
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('✅ تم حفظ لوكيشن الحالة في ملف العميل بنجاح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                        backgroundColor: Color(0xFF059669),
                                      ),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.save_outlined, size: 16),
                                label: const Text('حفظ اللوكيشن فقط في ملف العميل', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section 2: Choose Caregiver (New or Worked Before on This Client)
                      TextField(
                        controller: _nurseSearchCtrl,
                        focusNode: _nurseFocus,
                        onTap: () => setState(() => _showSuggestions = true),
                        onChanged: (_) => setState(() => _showSuggestions = true),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900),
                        decoration: InputDecoration(
                          labelText: 'اختر مقدم الخدمة (جديد أو سابق) — ابحث بالاسم / التليفون / الرقم القومي *',
                          prefixIcon: const Icon(Icons.person_search_rounded, color: Color(0xFF0F766E)),
                          suffixIcon: _nurseSearchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                  onPressed: () => setState(() {
                                    _nurseSearchCtrl.clear();
                                    _showSuggestions = true;
                                  }),
                                )
                              : null,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                        ),
                      ),
                      if (matches.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF0F766E)),
                          ),
                          child: Column(
                            children: matches.map((name) {
                              final cg = provider.findCaregiverByName(name);
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.person_rounded, color: Color(0xFF0F766E), size: 19),
                                title: Text(name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900)),
                                subtitle: cg != null
                                    ? Text('كود: ${cg.code} • 📱 ${cg.phone}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))
                                    : null,
                                onTap: () {
                                  setState(() {
                                    _nurseSearchCtrl.text = name;
                                    if (cg != null && cg.dailyPrice > 0 && _nurseRateCtrl.text.trim().isEmpty) {
                                      _nurseRateCtrl.text = cg.dailyPrice.toStringAsFixed(0);
                                    }
                                    _showSuggestions = false;
                                  });
                                  _nurseFocus.unfocus();
                                },
                              );
                            }).toList(),
                          ),
                        ),
                      if (previousNurses.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text(
                          '⭐ اشتغلوا عند الحالة دي قبل كده (اختيار سريع):',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: previousNurses.map((n) {
                            final isSel = _nurseSearchCtrl.text.trim() == n;
                            return ActionChip(
                              avatar: Icon(isSel ? Icons.check_circle : Icons.history_rounded, size: 16, color: const Color(0xFF0F766E)),
                              label: Text(n, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                              backgroundColor: isSel ? const Color(0xFFCCFBF1) : const Color(0xFFF1F5F9),
                              onPressed: () {
                                final cg = provider.findCaregiverByName(n);
                                setState(() {
                                  _nurseSearchCtrl.text = n;
                                  if (cg != null && cg.dailyPrice > 0) {
                                    _nurseRateCtrl.text = cg.dailyPrice.toStringAsFixed(0);
                                  }
                                  _showSuggestions = false;
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // Schedule Date, Time, Shift Type & Nurse Daily Rate
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final p = await showDatePicker(
                                  context: context,
                                  initialDate: _scheduledDate,
                                  firstDate: DateTime.now().subtract(const Duration(days: 2)),
                                  lastDate: DateTime.now().add(const Duration(days: 30)),
                                  locale: const Locale('ar'),
                                );
                                if (p != null) setState(() => _scheduledDate = p);
                              },
                              icon: const Icon(Icons.calendar_today_rounded, size: 16),
                              label: Text(ArabicDateFmt.date.format(_scheduledDate), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final p = await showTimePicker(context: context, initialTime: _scheduledTime);
                                if (p != null) setState(() => _scheduledTime = p);
                              },
                              icon: const Icon(Icons.access_time_rounded, size: 16),
                              label: Text('معاد الاستلام: ${_fmtTod(_scheduledTime)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _shiftType,
                              decoration: InputDecoration(
                                labelText: 'نوع الوردية',
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'hours8', child: Text('8 ساعات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                DropdownMenuItem(value: 'hours10', child: Text('10 ساعات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                DropdownMenuItem(value: 'hours12', child: Text('12 ساعة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                DropdownMenuItem(value: 'hours24', child: Text('إقامة 24 ساعة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _shiftType = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _nurseRateCtrl,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900),
                              decoration: InputDecoration(
                                labelText: 'يومية مقدم الخدمة (ج)',
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                        decoration: InputDecoration(
                          labelText: 'توجيهات الوصول لمقدم الخدمة (الدور / الشقة / علامة مميزة — بدون رقم العميل)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 12),

                      ElevatedButton.icon(
                        onPressed: _sending
                            ? null
                            : () async {
                                final nurse = _nurseSearchCtrl.text.trim();
                                if (nurse.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('يرجى اختيار اسم مقدم الخدمة أولاً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)), backgroundColor: Colors.red),
                                  );
                                  return;
                                }
                                setState(() => _sending = true);
                                try {
                                  final inv = await provider.sendDispatchInvitation(
                                    clientId: liveClient.id,
                                    nurseName: nurse,
                                    locationUrl: _locationUrlCtrl.text.trim(),
                                    clientLatitude: parsedCoords?.lat,
                                    clientLongitude: parsedCoords?.lng,
                                    scheduledDate: _scheduledDate,
                                    scheduledTimeLabel: _fmtTod(_scheduledTime),
                                    nurseDailyPrice: double.tryParse(_nurseRateCtrl.text.trim()),
                                    shiftType: _shiftType,
                                    notes: _notesCtrl.text.trim(),
                                  );
                                  if (context.mounted) {
                                    setState(() => _sending = false);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '🚗 تم إرسال دعوة التحرّك على البرنامج إلى «${inv.nurseName}» مع لوكيشن الحالة ✓',
                                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                        ),
                                        backgroundColor: const Color(0xFF059669),
                                        action: inv.nursePhone.isNotEmpty
                                            ? SnackBarAction(
                                                label: 'تنبيه واتساب 📲',
                                                textColor: Colors.yellowAccent,
                                                onPressed: () {
                                                  WhatsAppService.sendDirectMessage(
                                                    context: context,
                                                    phone: inv.nursePhone,
                                                    message: '🚗 *دعوة تحرّك جديدة — إيليت هوم كير*\n'
                                                        'أهلاً بك يا *${inv.nurseName}*\n'
                                                        'تم إرسال تكليف تحرّك لحالة (*${inv.clientName}*) على حسابك بالبرنامج مع *لوكيشن الحالة*.\n'
                                                        '🔗 افتح التطبيق الآن واضغط «أنا في الطريق» وعند الوصول اضغط «إثبات الحضور»:\n'
                                                        'https://mmhwahdan-ui.github.io/elite-grand/',
                                                  );
                                                },
                                              )
                                            : null,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) setState(() => _sending = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('خطأ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)), backgroundColor: Colors.red),
                                    );
                                  }
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: _sending
                            ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.send_rounded, size: 19),
                        label: const Text(
                          '🚗 إرسال دعوة التحرّك على البرنامج الآن (بدون رقم العميل)',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900),
                        ),
                      ),

                      // Section 3: Active / Recent Dispatches for this Client + Management Manual Check-In Override!
                      if (recentDispatches.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const Divider(),
                        Text(
                          '📋 سجل دعوات التحرّك لهذه الحالة (${activeDispatches.length} نشطة):',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 8),
                        ...recentDispatches.map((d) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: d.isActive
                                    ? const Color(0xFFFFFBEB)
                                    : (d.isCompleted ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9)),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: d.isActive
                                      ? const Color(0xFFF59E0B)
                                      : (d.isCompleted ? const Color(0xFF34D399) : const Color(0xFFCBD5E1)),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${d.nurseName} • ${d.statusArabic}',
                                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                      Text(
                                        ArabicDateFmt.dateTime.format(d.sentAt),
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                      ),
                                    ],
                                  ),
                                  if (d.arrivalDistanceMeters != null)
                                    Text(
                                      '📍 وصل على بُعد ${d.arrivalDistanceMeters!.toStringAsFixed(0)} متر من لوكيشن الحالة',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                                    ),
                                  if (d.manualCheckInBy != null)
                                    Text(
                                      '✅ إثبات حضور يدوي بواسطة: ${d.manualCheckInBy}${(d.manualCheckInReason ?? '').isNotEmpty ? " (${d.manualCheckInReason})" : ""}',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                                    ),
                                  if (d.isActive) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        ElevatedButton.icon(
                                          onPressed: () => _showManualCheckInConfirm(context, provider, d),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFF059669),
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                          ),
                                          icon: const Icon(Icons.verified_user_rounded, size: 16),
                                          label: const Text('✅ إثبات حضور يدوي (إدارة)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => provider.cancelDispatchInvitation(d.id),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.red,
                                            side: const BorderSide(color: Colors.redAccent),
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                          ),
                                          icon: const Icon(Icons.cancel_outlined, size: 16),
                                          label: const Text('إلغاء الدعوة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            )),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showManualCheckInConfirm(BuildContext context, AppProvider provider, DispatchInvitationModel d) {
    final reasonCtrl = TextEditingController();
    final now = DateTime.now();
    DateTime arrivalDate = DateTime(now.year, now.month, now.day);
    TimeOfDay arrivalTime = TimeOfDay.fromDateTime(now);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setDlg) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('✅ إثبات حضور يدوي من الإدارة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 15.5)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'حدد تاريخ وساعة وصول «${d.nurseName}» الفعلية عند حالة «${d.clientName}»:',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final p = await showDatePicker(
                              context: context,
                              initialDate: arrivalDate,
                              firstDate: DateTime.now().subtract(const Duration(days: 7)),
                              lastDate: DateTime.now().add(const Duration(days: 1)),
                              locale: const Locale('ar'),
                            );
                            if (p != null) setDlg(() => arrivalDate = p);
                          },
                          icon: const Icon(Icons.calendar_today_rounded, size: 16),
                          label: Text(ArabicDateFmt.date.format(arrivalDate), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final p = await showTimePicker(context: context, initialTime: arrivalTime);
                            if (p != null) setDlg(() => arrivalTime = p);
                          },
                          icon: const Icon(Icons.access_time_rounded, size: 16),
                          label: Text('ساعة الوصول: ${_fmtTod(arrivalTime)}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'سبب الإثبات اليدوي (اختياري — مثال: تأخر إثبات الحضور / شبكة)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                onPressed: () async {
                  final customArrivalDt = DateTime(
                    arrivalDate.year,
                    arrivalDate.month,
                    arrivalDate.day,
                    arrivalTime.hour,
                    arrivalTime.minute,
                  );
                  Navigator.pop(ctx);
                  await provider.adminManualCheckInDispatch(
                    dispatchId: d.id,
                    reason: reasonCtrl.text.trim(),
                    checkInTime: customArrivalDt,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('✅ تم إثبات حضور «${d.nurseName}» يدوياً بتاريخ ${ArabicDateFmt.dateTime.format(customArrivalDt)}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: const Color(0xFF059669),
                      ),
                    );
                  }
                },
                child: const Text('تأكيد إثبات الحضور اليدوي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
