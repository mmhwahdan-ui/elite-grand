import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../services/smart_assistant_service.dart';
import '../services/voice_dictation_service.dart';
import '../services/location_service.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_date_format.dart';

/// نافذة المساعد الذكي لإيليت هوم كير (v89):
/// - يفهم كل الفترات الزمنية (اليوم / الأسبوع / الشهر / دورة يوم 23) + كل الكوادر الـ 284 + كل الحالات
/// - ينشئ جداول منظمة قابلة للإرسال المباشر على واتساب للإدارة (وهدان / زيزو / شيماء)
/// - يدعم الإملاء الصوتي بالعامية المصرية 🎤 (Web Speech API)
/// - صلاحية تحكم من أ/ وهدان في فتح/قفل المساعد لـ زيزو وشيماء
class SmartAssistantDialog extends StatefulWidget {
  const SmartAssistantDialog({super.key});

  @override
  State<SmartAssistantDialog> createState() => _SmartAssistantDialogState();
}

class _SmartAssistantDialogState extends State<SmartAssistantDialog> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<AssistantMessage> _messages = [];
  bool _isThinking = false;
  bool _isListening = false;
  bool _hasGeminiKey = false;

  @override
  void initState() {
    super.initState();
    _initAssistant();
  }

  Future<void> _initAssistant() async {
    final key = await SmartAssistantService.loadGeminiApiKey();
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    setState(() {
      _hasGeminiKey = key.isNotEmpty;
      _messages.add(
        AssistantMessage(
          id: 'welcome',
          isUser: false,
          text: SmartAssistantService.buildKnowledgeDigest(provider),
          timestamp: DateTime.now(),
        ),
      );
    });
  }

  @override
  void dispose() {
    VoiceDictationService.stopListening();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 160,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _toggleVoiceMic() {
    if (_isListening) {
      VoiceDictationService.stopListening();
      setState(() => _isListening = false);
      return;
    }
    setState(() => _isListening = true);
    VoiceDictationService.startListening(
      onResult: (text, isFinal) {
        if (!mounted) return;
        setState(() {
          _inputCtrl.text = text;
          _inputCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _inputCtrl.text.length));
        });
      },
      onError: (err) {
        if (!mounted) return;
        setState(() => _isListening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            backgroundColor: Colors.orange.shade800,
          ),
        );
      },
      onDone: () {
        if (!mounted) return;
        setState(() => _isListening = false);
      },
    );
  }

  Future<void> _sendMessage([String? presetText]) async {
    if (_isListening) {
      VoiceDictationService.stopListening();
      setState(() => _isListening = false);
    }
    final text = (presetText ?? _inputCtrl.text).trim();
    if (text.isEmpty || _isThinking) return;
    if (presetText == null) _inputCtrl.clear();

    final provider = context.read<AppProvider>();
    setState(() {
      _messages.add(
        AssistantMessage(
          id: 'u_${DateTime.now().microsecondsSinceEpoch}',
          isUser: true,
          text: text,
          timestamp: DateTime.now(),
        ),
      );
      _isThinking = true;
    });
    _scrollToBottom();

    final reply = await SmartAssistantService.processMessage(
      provider: provider,
      userText: text,
    );

    if (!mounted) return;
    setState(() {
      _messages.add(reply);
      _isThinking = false;
    });
    _scrollToBottom();
  }

  Future<void> _executeProposal(AssistantMessage msg) async {
    if (msg.isExecuted || msg.isCancelled) return;
    final provider = context.read<AppProvider>();
    setState(() => _isThinking = true);
    try {
      final resultText = await SmartAssistantService.executeActions(
        provider: provider,
        actions: msg.proposedActions,
      );
      if (!mounted) return;
      setState(() {
        msg.isExecuted = true;
        msg.executionResult = resultText;
        _messages.add(
          AssistantMessage(
            id: 'res_${DateTime.now().microsecondsSinceEpoch}',
            isUser: false,
            text: '✅ تم تنفيذ التعديل بنجاح:\n$resultText',
            timestamp: DateTime.now(),
          ),
        );
        _isThinking = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isThinking = false;
        _messages.add(
          AssistantMessage(
            id: 'err_${DateTime.now().microsecondsSinceEpoch}',
            isUser: false,
            text: '⚠️ حدث خطأ أثناء التنفيذ: $e',
            timestamp: DateTime.now(),
          ),
        );
      });
      _scrollToBottom();
    }
  }

  void _showWhatsAppAdminPicker(AssistantMessage msg) {
    final provider = context.read<AppProvider>();
    final formatted = SmartAssistantService.formatReplyForWhatsApp(msg);
    final admins = provider.users.where((u) => !u.isNurse).toList();

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.chat_rounded, color: Color(0xFF16A34A)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إرسال التقرير / الجدول على واتساب للإدارة 📲',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...admins.map((u) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.send_rounded, size: 17),
                      label: Text(
                        'إرسال إلى ${u.displayName} (${u.roleTitle})',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        WhatsAppService.sendDirectMessage(
                          context: context,
                          phone: (u.phone != null && u.phone!.isNotEmpty) ? u.phone : null,
                          message: formatted,
                        );
                      },
                    ),
                  )),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0F766E),
                  side: const BorderSide(color: Color(0xFF0F766E)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.share_rounded, size: 17),
                label: const Text(
                  'اختيار أي جهة اتصال أو جروب على واتساب',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  WhatsAppService.sendDirectMessage(
                    context: context,
                    phone: null,
                    message: formatted,
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAssistantSettingsDialog() async {
    final provider = context.read<AppProvider>();
    final currentKey = await SmartAssistantService.loadGeminiApiKey();
    if (!mounted) return;
    final ctrl = TextEditingController(text: currentKey);
    bool allowZezo = provider.financialSettings.assistantEnabledForZezo;
    bool allowShimaa = provider.financialSettings.assistantEnabledForShimaa;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.tune_rounded, color: Color(0xFF0F766E)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'إعدادات وصلاحيات المساعد الذكي',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (provider.isManager) ...[
                    const Text(
                      '🔐 التحكم في ظهور المساعد الذكي لفريق الإدارة (صلاحية أ/ وهدان):',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0A2540)),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeColor: const Color(0xFF0F766E),
                      title: const Text('تفعيل المساعد الذكي لحساب أ/ زيزو', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
                      value: allowZezo,
                      onChanged: (v) => setS(() => allowZezo = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeColor: const Color(0xFF0F766E),
                      title: const Text('تفعيل المساعد الذكي لحساب أ/ شيماء', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
                      value: allowShimaa,
                      onChanged: (v) => setS(() => allowShimaa = v),
                    ),
                    const Divider(height: 20),
                  ],
                  const Text(
                    '✨ ربط مفتاح Google Gemini API (اختياري):',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0A2540)),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'المساعد يجيب بالفعل على كل أسئلة الفترات والحالات والكوادر والجداول مباشرة بدون مفتاح، وإضافة مفتاح Gemini المجاني تفتح له فهم أي صياغة حرة مفتوحة.',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ctrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'مفتاح Gemini API Key (اختياري)',
                      labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                onPressed: () async {
                  await SmartAssistantService.saveGeminiApiKey(ctrl.text);
                  if (provider.isManager) {
                    await provider.updateFinancialSettings(
                      provider.financialSettings.copyWith(
                        assistantEnabledForZezo: allowZezo,
                        assistantEnabledForShimaa: allowShimaa,
                      ),
                    );
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    setState(() => _hasGeminiKey = ctrl.text.trim().isNotEmpty);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('✅ تم حفظ إعدادات وصلاحيات المساعد الذكي ومزامنتها على السحابة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: Color(0xFF0F766E),
                      ),
                    );
                  }
                },
                child: const Text('حفظ الإعدادات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showQuickGuidedFixDialog() async {
    final provider = context.read<AppProvider>();
    String? selectedClientId = provider.activeClients.isNotEmpty ? provider.activeClients.first.id : null;
    String selectedNurse = '';
    DateTime effDate = DateTime.now();
    final nurseRateCtrl = TextEditingController();
    final clientPriceCtrl = TextEditingController();
    final targetNurseBalCtrl = TextEditingController();
    final targetClientBalCtrl = TextEditingController();
    final nurseSearchCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final q = nurseSearchCtrl.text.trim().toLowerCase();
          final nurseSuggestions = q.isEmpty
              ? <String>[]
              : provider.caregivers
                  .where((c) => !c.isBlocked && !c.isBlockedOffice)
                  .where((c) => c.name.toLowerCase().contains(q) || c.phone.contains(q) || c.nationalId.contains(q) || c.code.toLowerCase().contains(q))
                  .take(6)
                  .map((c) => c.name)
                  .toList();

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Row(
                children: [
                  Icon(Icons.build_rounded, color: Color(0xFF0F766E)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'تصحيح ذكي سريع (عميل + ممرضة + حساب)',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        value: selectedClientId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'اختر العميل / الحالة',
                          labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: provider.clients
                            .map((c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text('${c.name} (${c.nurseAssigned ?? 'بدون ممرض'})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
                                ))
                            .toList(),
                        onChanged: (v) => setS(() => selectedClientId = v),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nurseSearchCtrl,
                        decoration: InputDecoration(
                          labelText: 'ابحث عن مقدم الخدمة الصحيح (اسم / قومي / هاتف)',
                          labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                          prefixIcon: const Icon(Icons.search, size: 19),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onChanged: (_) => setS(() {}),
                      ),
                      if (nurseSuggestions.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Column(
                            children: nurseSuggestions
                                .map((n) => ListTile(
                                      dense: true,
                                      title: Text(n, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                      onTap: () => setS(() {
                                        selectedNurse = n;
                                        nurseSearchCtrl.text = n;
                                      }),
                                    ))
                                .toList(),
                          ),
                        ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: effDate,
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) setS(() => effDate = picked);
                        },
                        icon: const Icon(Icons.calendar_month, size: 17),
                        label: Text(
                          'اعتباراً من تاريخ: ${ArabicDateFmt.date.format(effDate)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: nurseRateCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'أجر الممرضة (اختياري)',
                                labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: clientPriceCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'سعر العميل (اختياري)',
                                labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: targetNurseBalCtrl,
                              keyboardType: const TextInputType.numberWithOptions(signed: true),
                              decoration: InputDecoration(
                                labelText: 'صافي حساب الممرضة الصح',
                                labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: targetClientBalCtrl,
                              keyboardType: const TextInputType.numberWithOptions(signed: true),
                              decoration: InputDecoration(
                                labelText: 'صافي رصيد العميل الصح',
                                labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: const Text('تجهيز المعاينة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  onPressed: () {
                    final cl = provider.clients.where((c) => c.id == selectedClientId).firstOrNull;
                    final effNurse = selectedNurse.isNotEmpty ? selectedNurse : nurseSearchCtrl.text.trim();
                    final List<AssistantAction> built = [];

                    if (cl != null && effNurse.isNotEmpty) {
                      final nr = double.tryParse(nurseRateCtrl.text.trim());
                      final cr = double.tryParse(clientPriceCtrl.text.trim());
                      built.add(AssistantAction(
                        type: AssistantActionType.swapCaregiver,
                        title: 'تبديل / تثبيت مقدم الخدمة على الحالة',
                        summary: 'حالة «${cl.name}» ← تعيين «$effNurse» من ${ArabicDateFmt.date.format(effDate)}'
                            '${nr != null ? ' • أجر التمريض: ${nr.round()} ج' : ''}'
                            '${cr != null ? ' • سعر العميل: ${cr.round()} ج' : ''}',
                        affectsTreasury: false,
                        params: {
                          'clientId': cl.id,
                          'clientName': cl.name,
                          'oldNurseName': cl.nurseAssigned ?? '',
                          'newNurseName': effNurse,
                          'effectiveDate': effDate.toIso8601String(),
                          if (nr != null) 'newNurseDailyPrice': nr,
                          if (cr != null) 'newClientDailyPrice': cr,
                        },
                      ));
                    }

                    final tnb = double.tryParse(targetNurseBalCtrl.text.trim());
                    if (tnb != null && effNurse.isNotEmpty) {
                      built.add(AssistantAction(
                        type: AssistantActionType.adjustCaregiverBalance,
                        title: 'تصحيح صافي حساب مقدم الخدمة (بدون مساس بالخزينة)',
                        summary: 'ضبط صافي مستحق «$effNurse» ليصبح ${tnb.round()} ج.م دون تغيير الخزينة.',
                        affectsTreasury: false,
                        params: {'nurseName': effNurse, 'targetBalance': tnb},
                      ));
                    }

                    final tcb = double.tryParse(targetClientBalCtrl.text.trim());
                    if (tcb != null && cl != null) {
                      built.add(AssistantAction(
                        type: AssistantActionType.adjustClientBalance,
                        title: 'تصحيح صافي رصيد العميل (بدون مساس بالخزينة)',
                        summary: 'ضبط صافي رصيد العميل «${cl.name}» ليصبح ${tcb.round()} ج.م دون تغيير الخزينة.',
                        affectsTreasury: false,
                        params: {'clientId': cl.id, 'clientName': cl.name, 'targetBalance': tcb},
                      ));
                    }

                    Navigator.pop(ctx);
                    if (built.isNotEmpty && mounted) {
                      setState(() {
                        _messages.add(
                          AssistantMessage(
                            id: 'plan_${DateTime.now().microsecondsSinceEpoch}',
                            isUser: false,
                            text: '✅ جهّزتلك خطة التصحيح المطلوبة (${built.length} خطوات) — راجعها واضغط اعتماد وتنفيذ:',
                            timestamp: DateTime.now(),
                            proposedActions: built,
                          ),
                        );
                      });
                      _scrollToBottom();
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final screen = MediaQuery.of(context).size;
    final isMobile = screen.width < 650;
    final activeCount = provider.clients.where((c) => c.status == 'active').length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.all(isMobile ? 6 : 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: isMobile ? screen.width - 12 : 720,
          height: isMobile ? screen.height * 0.90 : 730,
          child: Column(
            children: [
              // Top Executive Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF0F766E)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF5EEAD4)),
                      ),
                      child: const Icon(Icons.bolt_rounded, color: Color(0xFF5EEAD4), size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Flexible(
                                child: Text(
                                  'المساعد الذكي لإيليت هوم كير',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00D09C).withValues(alpha: 0.24),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFF5EEAD4)),
                                ),
                                child: Text(
                                  _hasGeminiKey ? 'Gemini + Live' : 'Live AI ✓',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF5EEAD4)),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'متصل حياً: $activeCount حالة نشطة • ${provider.caregivers.length} كادر • الخزينة ${provider.totalTreasuryBalance.round()} ج.م',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFCCFBF1)),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_note_rounded, color: Color(0xFFFDE68A), size: 23),
                      tooltip: 'نموذج تصحيح مركّب سريع 🛠️',
                      visualDensity: VisualDensity.compact,
                      onPressed: _showQuickGuidedFixDialog,
                    ),
                    IconButton(
                      icon: const Icon(Icons.tune_rounded, color: Colors.white, size: 21),
                      tooltip: 'إعدادات وصلاحيات المساعد الذكي ⚙️',
                      visualDensity: VisualDensity.compact,
                      onPressed: _showAssistantSettingsDialog,
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      tooltip: 'إغلاق',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Quick Action Suggestion Chips
              Container(
                width: double.infinity,
                color: const Color(0xFFF1F5F9),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _quickChip('💸 منصرف التمريض هذا الأسبوع', () => _sendMessage('ما تم صرفه من مستحقات التمريض هذا الأسبوع')),
                      _quickChip('🔍 راجع الحسابات كلها', () => _sendMessage('راجع الحسابات كلها')),
                      _quickChip('💰 الخزينة ودورة 23', () => _sendMessage('موقف الخزينة ودورة يوم 23')),
                      _quickChip('📅 ورديات وأرباح اليوم', () => _sendMessage('ورديات وأرباح اليوم')),
                      _quickChip('👥 جدول العملاء', () => _sendMessage('جدول العملاء النشطين')),
                      _quickChip('🩺 مستحقات التمريض', () => _sendMessage('جدول مستحقات التمريض')),
                      _quickChip('🛠️ تصحيح حساب سريع', _showQuickGuidedFixDialog),
                    ],
                  ),
                ),
              ),

              // Chat Messages Area
              Expanded(
                child: Container(
                  color: const Color(0xFFF8FAFC),
                  child: ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length + (_isThinking ? 1 : 0),
                    itemBuilder: (ctx, idx) {
                      if (_isThinking && idx == _messages.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0F766E))),
                              SizedBox(width: 10),
                              Text('جاري تحليل البيانات وتجهيز الجدول والرد...', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                            ],
                          ),
                        );
                      }
                      final msg = _messages[idx];
                      return _buildMessageBubble(msg);
                    },
                  ),
                ),
              ),

              // Bottom Input Bar + Arabic Voice Dictation Mic 🎤
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Colors.grey.shade200)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isListening)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.mic_rounded, color: Colors.red, size: 17),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '🎙️ جاري الاستماع الآن بالعامية المصرية... تكلّم بوضوح ثم اضغط إرسال',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFFB91C1C)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        // Voice Dictation Mic Button
                        Tooltip(
                          message: _isListening ? 'إيقاف الميكروفون' : 'تحدث بصوتك (إملاء صوتي بالعامية المصرية 🎤)',
                          child: InkWell(
                            onTap: _toggleVoiceMic,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: _isListening ? Colors.red.shade600 : const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: _isListening ? Colors.red.shade800 : const Color(0xFFBFDBFE)),
                              ),
                              child: Icon(
                                _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                                color: _isListening ? Colors.white : const Color(0xFF1D4ED8),
                                size: 21,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _inputCtrl,
                            minLines: 1,
                            maxLines: 3,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                            decoration: InputDecoration(
                              hintText: 'اسألني عن أي حاجة أو اضغط 🎤 وتكلّم...',
                              hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF64748B)),
                              filled: true,
                              fillColor: const Color(0xFFF1F5F9),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        ElevatedButton(
                          onPressed: _isThinking ? null : () => _sendMessage(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F766E),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Icon(Icons.send_rounded, size: 20),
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

  Widget _quickChip(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ActionChip(
        label: Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0A2540))),
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFCBD5E1)),
        onPressed: onTap,
      ),
    );
  }

  Widget _buildTableWidget(AssistantTableData t) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            color: const Color(0xFF0A2540),
            child: Text(
              '📊 ${t.title}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 32,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 44,
              columnSpacing: 14,
              horizontalMargin: 10,
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
              columns: t.columns
                  .map((c) => DataColumn(
                        label: Text(c, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                      ))
                  .toList(),
              rows: t.rows
                  .map((r) => DataRow(
                        cells: r
                            .map((cell) => DataCell(
                                  Text(cell, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                                ))
                            .toList(),
                      ))
                  .toList(),
            ),
          ),
          if (t.footer != null && t.footer!.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              color: const Color(0xFFECFDF5),
              child: Text(
                t.footer!,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(AssistantMessage msg) {
    final isUser = msg.isUser;
    final cleanText = msg.text.replaceAll('*', '');

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: const BoxConstraints(maxWidth: 640),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isUser ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
          border: isUser ? null : Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 5, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectableText(
              cleanText,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                height: 1.55,
                fontWeight: isUser ? FontWeight.bold : FontWeight.w600,
                color: isUser ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            if (msg.table != null) _buildTableWidget(msg.table!),
            if (msg.proposedActions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: msg.isExecuted
                      ? const Color(0xFFECFDF5)
                      : (msg.isCancelled ? const Color(0xFFF1F5F9) : const Color(0xFFFFFBEB)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: msg.isExecuted
                        ? const Color(0xFF10B981)
                        : (msg.isCancelled ? Colors.grey.shade400 : const Color(0xFFF59E0B)),
                    width: 1.3,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          msg.isExecuted
                              ? Icons.check_circle_rounded
                              : (msg.isCancelled ? Icons.cancel_outlined : Icons.verified_user_rounded),
                          size: 18,
                          color: msg.isExecuted
                              ? const Color(0xFF047857)
                              : (msg.isCancelled ? Colors.grey : const Color(0xFFB45309)),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            msg.isExecuted
                                ? 'تم الاعتماد والتنفيذ بنجاح ✓'
                                : (msg.isCancelled ? 'تم إلغاء خطة التعديل' : 'معاينة التعديل قبل التنفيذ (مراجعة أمان):'),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...msg.proposedActions.map((act) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(act.title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                              const SizedBox(height: 2),
                              Text(act.summary, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: act.affectsTreasury ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  act.affectsTreasury
                                      ? '💵 حركة خزينة: ${act.treasuryDelta >= 0 ? '+' : ''}${act.treasuryDelta.round()} ج.م'
                                      : '🛡️ بدون تغيير رصيد الخزينة ✓',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: act.affectsTreasury ? const Color(0xFFB45309) : const Color(0xFF047857),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )),
                    if (!msg.isExecuted && !msg.isCancelled) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isThinking ? null : () => _executeProposal(msg),
                              icon: const Icon(Icons.check_circle_rounded, size: 17),
                              label: const Text('اعتماد وتنفيذ التعديل', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () => setState(() => msg.isCancelled = true),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700,
                              side: BorderSide(color: Colors.red.shade300),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            // Action bar for every Assistant response: Open Map (if GPS) + Send to WhatsApp (Management) + Copy
            if (!isUser && msg.id != 'welcome') ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (msg.mapUrl != null && msg.mapUrl!.isNotEmpty)
                    InkWell(
                      onTap: () => LocationService.openMapUrl(msg.mapUrl!),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF1D4ED8)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.location_on_rounded, size: 14, color: Color(0xFF1D4ED8)),
                            const SizedBox(width: 4),
                            Text(
                              msg.mapLabel ?? '📍 فتح الموقع على خرائط جوجل',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF1E40AF)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  InkWell(
                    onTap: () => _showWhatsAppAdminPicker(msg),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF16A34A)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.chat_rounded, size: 14, color: Color(0xFF16A34A)),
                          SizedBox(width: 4),
                          Text(
                            'إرسال واتساب للإدارة 📲',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF15803D)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: SmartAssistantService.formatReplyForWhatsApp(msg)));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('📋 تم نسخ التقرير والجدول بنجاح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.copy_rounded, size: 14, color: Color(0xFF475569)),
                          SizedBox(width: 4),
                          Text(
                            'نسخ',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
