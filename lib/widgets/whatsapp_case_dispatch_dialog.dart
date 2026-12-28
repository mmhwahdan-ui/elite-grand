import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';

/// نافذة إرسال بيانات حالة جديدة على الواتساب الخاص للمرشحين المصفّين
/// متاحة لـ أ/ وهدان، أ/ شيماء، وأ/ زيزو — تفتح الواتساب مباشرة من موبايل/جهاز المستخدم الحالي
class WhatsAppCaseDispatchDialog extends StatefulWidget {
  final List<CaregiverModel> candidates;
  final String? initialShiftLabel;
  final String? filterSummary;

  const WhatsAppCaseDispatchDialog({
    super.key,
    required this.candidates,
    this.initialShiftLabel,
    this.filterSummary,
  });

  @override
  State<WhatsAppCaseDispatchDialog> createState() => _WhatsAppCaseDispatchDialogState();
}

class _WhatsAppCaseDispatchDialogState extends State<WhatsAppCaseDispatchDialog> {
  final _areaCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _startCtrl = TextEditingController(text: 'اليوم / فوراً');
  final _notesCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();

  String _shiftLabel = 'شفت 12 ساعة';
  String? _selectedClientId;
  bool _manualMessageEdited = false;

  late final List<CaregiverModel> _contactableCandidates;
  final Set<String> _selectedIds = {};
  final Set<String> _sentIds = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialShiftLabel != null && widget.initialShiftLabel!.isNotEmpty) {
      _shiftLabel = widget.initialShiftLabel!;
    }
    final provider = context.read<AppProvider>();
    _contactableCandidates = widget.candidates
        .where((c) =>
            !c.isBlocked &&
            !c.isBlockedOffice &&
            !provider.isCaregiverBlockedFromOffers(c) &&
            c.phone.trim().length >= 8)
        .toList();
    // ترتيب المرشحين أولاً ثم المتاحين ثم الباقي
    _contactableCandidates.sort((a, b) {
      if (a.isRecommended != b.isRecommended) return a.isRecommended ? -1 : 1;
      if (a.isCurrentlyWorking != b.isCurrentlyWorking) return a.isCurrentlyWorking ? 1 : -1;
      return a.name.compareTo(b.name);
    });
    for (final c in _contactableCandidates) {
      _selectedIds.add(c.id);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildMessageTemplate());
  }

  @override
  void dispose() {
    _areaCtrl.dispose();
    _detailsCtrl.dispose();
    _rateCtrl.dispose();
    _startCtrl.dispose();
    _notesCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  String _senderDisplayName(AppProvider provider) {
    final u = provider.currentUser;
    if (u == null) return 'إدارة إيليت هوم كير';
    final un = u.username.trim().toLowerCase();
    if (un == 'wahdan') return 'أ/ وهدان';
    if (un == 'shimaa') return 'أ/ شيماء';
    if (un == 'zezo') return 'أ/ زيزو';
    return u.displayName.trim().isNotEmpty ? u.displayName.trim() : 'إدارة إيليت هوم كير';
  }

  void _rebuildMessageTemplate({bool force = false}) {
    if (_manualMessageEdited && !force) return;
    final provider = context.read<AppProvider>();
    final sender = _senderDisplayName(provider);
    final area = _areaCtrl.text.trim();
    final details = _detailsCtrl.text.trim();
    final rate = _rateCtrl.text.trim();
    final start = _startCtrl.text.trim();
    final notes = _notesCtrl.text.trim();

    final buf = StringBuffer();
    buf.writeln('السلام عليكم يا {الاسم} 👋');
    buf.writeln('معاك $sender من شركة إيليت هوم كير للتمريض المنزلي 🏥');
    buf.writeln('');
    buf.writeln('عندنا حالة جديدة متاحة ومناسبة لخبرتك:');
    if (area.isNotEmpty) buf.writeln('📍 المنطقة: $area');
    if (details.isNotEmpty) buf.writeln('🩺 تفاصيل الحالة: $details');
    buf.writeln('⏰ نظام الشفت: $_shiftLabel');
    if (rate.isNotEmpty) buf.writeln('💰 الأجر المقترح: $rate');
    if (start.isNotEmpty) buf.writeln('📅 موعد البدء: $start');
    if (notes.isNotEmpty) buf.writeln('📝 ملاحظات: $notes');
    buf.writeln('');
    buf.write('لو متاح وجاهز للنزول، رد عليّ هنا فوراً لتأكيد الحجز ✅');

    _messageCtrl.text = buf.toString();
    if (force) _manualMessageEdited = false;
  }

  String _personalizeMessage(CaregiverModel c) {
    final firstWord = c.name.trim().split(RegExp(r'\s+')).first;
    final greetingName = firstWord.isNotEmpty ? firstWord : 'كادرنا الكريم';
    return _messageCtrl.text.replaceAll('{الاسم}', greetingName);
  }

  void _sendToCaregiver(CaregiverModel c) {
    final msg = _personalizeMessage(c);
    WhatsAppService.openChat(context: context, phone: c.phone, message: msg);
    setState(() {
      _sentIds.add(c.id);
    });
  }

  CaregiverModel? get _nextUnsentCandidate {
    for (final c in _contactableCandidates) {
      if (_selectedIds.contains(c.id) && !_sentIds.contains(c.id)) {
        return c;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final sender = _senderDisplayName(provider);
    final screenW = MediaQuery.of(context).size.width;
    final isWide = screenW >= 820;

    final selectedCount = _selectedIds.length;
    final sentSelectedCount = _contactableCandidates
        .where((c) => _selectedIds.contains(c.id) && _sentIds.contains(c.id))
        .length;
    final nextCandidate = _nextUnsentCandidate;
    final activeClients = provider.clients
        .where((cl) => cl.status == 'active' || cl.status == 'ready_to_start')
        .toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isWide ? 36 : 12, vertical: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 980,
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: const BoxDecoration(
                  color: Color(0xFF065F46),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.send_rounded, color: Colors.white, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'إرسال بيانات حالة جديدة على الواتساب الخاص',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'الإرسال مباشرة من واتساب: $sender${widget.filterSummary != null && widget.filterSummary!.isNotEmpty ? ' • ${widget.filterSummary}' : ''}',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              color: Color(0xFFD1FAE5),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 5, child: _buildCaseFormPanel(activeClients)),
                          const VerticalDivider(width: 1),
                          Expanded(flex: 5, child: _buildCandidatesPanel(provider, selectedCount, sentSelectedCount)),
                        ],
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            _buildCaseFormPanel(activeClients, scrollable: false),
                            const Divider(height: 24),
                            SizedBox(
                              height: 360,
                              child: _buildCandidatesPanel(provider, selectedCount, sentSelectedCount),
                            ),
                          ],
                        ),
                      ),
              ),

              // Footer Action Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  border: Border(top: BorderSide(color: Colors.grey.shade300)),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: sentSelectedCount == selectedCount && selectedCount > 0
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'تم الإرسال: $sentSelectedCount / $selectedCount',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: sentSelectedCount == selectedCount && selectedCount > 0
                                  ? const Color(0xFF166534)
                                  : const Color(0xFF075985),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _messageCtrl.text.replaceAll('{الاسم}', 'كادرنا الكريم')));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ نص الرسالة للحافظة', style: TextStyle(fontFamily: 'Cairo')),
                                backgroundColor: Color(0xFF065F46),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('نسخ النص', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (nextCandidate != null)
                          ElevatedButton.icon(
                            onPressed: () => _sendToCaregiver(nextCandidate),
                            icon: const Icon(Icons.chat_rounded, size: 18),
                            label: Text(
                              'إرسال للتالي: ${nextCandidate.name.split(' ').first}',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          )
                        else if (selectedCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(
                              color: const Color(0xFF16A34A),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                                SizedBox(width: 6),
                                Text(
                                  'تم الإرسال لجميع المحددين',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        ),
                      ],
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

  Widget _buildCaseFormPanel(List activeClients, {bool scrollable = true}) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '1) بيانات الحالة الجديدة',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: AppTheme.primary),
        ),
        const SizedBox(height: 8),
        if (activeClients.isNotEmpty) ...[
          DropdownButtonFormField<String?>(
            initialValue: _selectedClientId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'تعبئة سريعة من حالة مسجلة (اختياري)',
              labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('— إدخال حالة جديدة يدوياً —', style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
              ),
              ...activeClients.map((cl) => DropdownMenuItem<String?>(
                    value: cl.id as String,
                    child: Text(
                      '${cl.name}${cl.address.isNotEmpty ? ' • ${cl.address}' : ''}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  )),
            ],
            onChanged: (val) {
              setState(() {
                _selectedClientId = val;
                if (val != null) {
                  final cl = activeClients.firstWhere((e) => e.id == val);
                  _areaCtrl.text = cl.address.isNotEmpty ? cl.address : '';
                  _detailsCtrl.text = cl.healthCondition.isNotEmpty ? cl.healthCondition : 'رعاية وتمريض منزلي';
                  if ((cl.nurseDailyPrice as double) > 0) {
                    _rateCtrl.text = '${(cl.nurseDailyPrice as double).toStringAsFixed(0)} ج / اليوم';
                  }
                  _rebuildMessageTemplate(force: true);
                }
              });
            },
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ['شفت 12 ساعة', 'إقامة 24 ساعة', 'زيارة سريعة'].map((s) {
            final sel = _shiftLabel == s;
            return ChoiceChip(
              label: Text(s, style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: sel ? Colors.white : Colors.grey.shade800)),
              selected: sel,
              selectedColor: const Color(0xFF0F766E),
              onSelected: (_) {
                setState(() {
                  _shiftLabel = s;
                  _rebuildMessageTemplate();
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _areaCtrl,
                onChanged: (_) => _rebuildMessageTemplate(),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'المنطقة / العنوان',
                  hintText: 'مثال: مدينة نصر / التجمع',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _rateCtrl,
                onChanged: (_) => _rebuildMessageTemplate(),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'الأجر المقترح',
                  hintText: 'مثال: 350 ج/اليوم',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _detailsCtrl,
          onChanged: (_) => _rebuildMessageTemplate(),
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
          decoration: InputDecoration(
            labelText: 'تفاصيل الحالة / المطلوب',
            hintText: 'مثال: مسنة مقعدة — متابعة أدوية وضغط وسكر',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _startCtrl,
                onChanged: (_) => _rebuildMessageTemplate(),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'موعد البدء',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _notesCtrl,
                onChanged: (_) => _rebuildMessageTemplate(),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'ملاحظات إضافية',
                  hintText: 'غير مدخن / مواصلات...',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'معاينة رسالة الواتساب (قابلة للتعديل):',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
            ),
            if (_manualMessageEdited)
              TextButton(
                onPressed: () => setState(() => _rebuildMessageTemplate(force: true)),
                child: const Text('إعادة التوليد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
              ),
          ],
        ),
        TextField(
          controller: _messageCtrl,
          maxLines: 7,
          onChanged: (_) => _manualMessageEdited = true,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.45),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF0FDF4),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF86EFAC)),
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'ملاحظة: كلمة {الاسم} تتغير تلقائياً باسم كل كادر عند فتح محادثته.',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.blueGrey),
        ),
      ],
    );

    if (!scrollable) return content;
    return SingleChildScrollView(padding: const EdgeInsets.all(14), child: content);
  }

  Widget _buildCandidatesPanel(AppProvider provider, int selectedCount, int sentSelectedCount) {
    final recList = _contactableCandidates.where((c) => c.isRecommended).toList();
    final availList = _contactableCandidates
        .where((c) => !c.isCurrentlyWorking && provider.getCaregiverCurrentCase(c.name) == null)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '2) المرشحون للإرسال (${_contactableCandidates.length} برقم موبايل)',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: AppTheme.primary),
                  ),
                  Text(
                    'محدد: $selectedCount',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  ActionChip(
                    label: Text('الكل (${_contactableCandidates.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: () => setState(() {
                      _selectedIds
                        ..clear()
                        ..addAll(_contactableCandidates.map((c) => c.id));
                    }),
                  ),
                  ActionChip(
                    label: Text('المرشحين فقط (${recList.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    backgroundColor: const Color(0xFFFEF3C7),
                    onPressed: () => setState(() {
                      _selectedIds
                        ..clear()
                        ..addAll(recList.map((c) => c.id));
                    }),
                  ),
                  ActionChip(
                    label: Text('المتاحين فقط (${availList.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                    backgroundColor: const Color(0xFFE0F2FE),
                    onPressed: () => setState(() {
                      _selectedIds
                        ..clear()
                        ..addAll(availList.map((c) => c.id));
                    }),
                  ),
                  ActionChip(
                    label: const Text('إلغاء الكل', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                    onPressed: () => setState(() => _selectedIds.clear()),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _contactableCandidates.isEmpty
              ? const Center(
                  child: Text(
                    'لا يوجد كوادر بأرقام موبايل صالحة في نتيجة التصفية الحالية',
                    style: TextStyle(fontFamily: 'Cairo', color: Colors.blueGrey, fontWeight: FontWeight.bold),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: _contactableCandidates.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final c = _contactableCandidates[index];
                    final isChecked = _selectedIds.contains(c.id);
                    final isSent = _sentIds.contains(c.id);
                    final isWorking = c.isCurrentlyWorking || provider.getCaregiverCurrentCase(c.name) != null;

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSent
                            ? const Color(0xFFF0FDF4)
                            : (isChecked ? Colors.white : Colors.grey.shade50),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSent
                              ? const Color(0xFF22C55E)
                              : (isChecked ? const Color(0xFFCBD5E1) : Colors.grey.shade200),
                        ),
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: isChecked,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) {
                              setState(() {
                                if (v == true) {
                                  _selectedIds.add(c.id);
                                } else {
                                  _selectedIds.remove(c.id);
                                }
                              });
                            },
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 5,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      c.name,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                                    ),
                                    if (c.isRecommended)
                                      const Icon(Icons.star_rounded, size: 15, color: Color(0xFFD97706)),
                                    if (isWorking)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFDCFCE7),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: const Text('يعمل حالياً', style: TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                                      ),
                                  ],
                                ),
                                Text(
                                  '${c.phone}${c.qualification.isNotEmpty ? ' • ${c.qualification}' : ''}${c.residenceArea.isNotEmpty ? ' • ${c.residenceArea}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blueGrey),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          ElevatedButton.icon(
                            onPressed: () => _sendToCaregiver(c),
                            icon: Icon(isSent ? Icons.check_rounded : Icons.chat_rounded, size: 15),
                            label: Text(
                              isSent ? 'تم الإرسال' : 'إرسال',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isSent ? const Color(0xFF15803D) : const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: const Size(0, 34),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
