import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../data/app_guide_data.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../services/whatsapp_service.dart';
import 'guide_visual_screens.dart';
import 'searchable_entity_picker.dart';

/// 📖 دليل الاستخدام المصوّر بالعامية المصرية — شامل كل حاجة في البرنامج وطرق التعديل والتغيير
/// - صور تفاعلية مطابقة لشاشات البرنامج مع تعليم الزر المطلوب بإطار أحمر ساطع ورقم الخطوة
/// - بدون عرض أي أرقام تحديثات داخل الدليل
class SmartUserGuideDialog extends StatefulWidget {
  final String? initialRole;

  const SmartUserGuideDialog({
    super.key,
    this.initialRole,
  });

  @override
  State<SmartUserGuideDialog> createState() => _SmartUserGuideDialogState();
}

class _SmartUserGuideDialogState extends State<SmartUserGuideDialog> {
  String _selectedRole = 'all'; // 'all' | 'wahdan' | 'zezo' | 'shimaa' | 'nurse'
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  int _selectedTopicIndex = 0;
  int _activeStepIndex = 0;

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.initialRole ?? 'all';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AppProvider>();
      provider.markGuideVersionSeen(AppGuideData.currentAppVersion);
      if (widget.initialRole == null) {
        final uname = provider.currentUser?.username ?? '';
        String detected = 'all';
        if (provider.isNurse) {
          detected = 'nurse';
        } else if (uname == 'zezo' || provider.isAccountant) {
          detected = 'zezo';
        } else if (uname == 'shimaa' || provider.isFollowup) {
          detected = 'shimaa';
        }
        if (detected != _selectedRole) {
          setState(() {
            _selectedRole = detected;
            _selectedTopicIndex = 0;
            _activeStepIndex = 0;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isNurseOnly = provider.isNurse;
    final q = _query.trim().toLowerCase();
    final isWide = MediaQuery.of(context).size.width >= 900;

    final filteredTopics = AppGuideData.topics.where((t) {
      if (isNurseOnly && !t.roles.contains('nurse')) return false;
      if (!isNurseOnly && _selectedRole != 'all' && !t.roles.contains(_selectedRole) && q.isEmpty) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.subtitle.toLowerCase().contains(q) ||
          t.steps.any((s) =>
              s.buttonName.toLowerCase().contains(q) ||
              s.text.toLowerCase().contains(q) ||
              (s.tip ?? '').toLowerCase().contains(q)) ||
          t.editWays.any((e) => e.toLowerCase().contains(q));
    }).toList();

    final safeTopicIdx = filteredTopics.isEmpty
        ? -1
        : _selectedTopicIndex.clamp(0, filteredTopics.length - 1);
    final currentTopic = safeTopicIdx == -1 ? null : filteredTopics[safeTopicIdx];
    final safeStepIdx = currentTopic == null || currentTopic.steps.isEmpty
        ? 0
        : _activeStepIndex.clamp(0, currentTopic.steps.length - 1);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 1080,
            maxHeight: MediaQuery.of(context).size.height * 0.92,
          ),
          child: Column(
            children: [
              // Header (بدون أي أرقام تحديثات)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF0F766E)],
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
                        color: Colors.white.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.menu_book_rounded, color: Color(0xFF5EEAD4), size: 24),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '📖 دليل الاستخدام المصوّر بالعامية — إيليت هوم كير',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          Text(
                            'شامل كل حاجة في البرنامج وطرق التعديل والتغيير • الزر المطلوب متعلم في الصورة باللون الأحمر',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFFCCFBF1), fontWeight: FontWeight.bold),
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

              // Search + Role Filter + WhatsApp Share Bar
              Container(
                color: const Color(0xFFF8FAFC),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (v) => setState(() {
                              _query = v;
                              _selectedTopicIndex = 0;
                              _activeStepIndex = 0;
                            }),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                            decoration: InputDecoration(
                              hintText: 'اكتب اللي عايز تعرفه (تبديل، تعديل سعر، إجازة، مستحقات، رادار، تصفير، ملخص اليوم...)',
                              prefixIcon: const Icon(Icons.search_rounded, size: 19),
                              suffixIcon: _query.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() {
                                          _query = '';
                                          _selectedTopicIndex = 0;
                                          _activeStepIndex = 0;
                                        });
                                      },
                                    )
                                  : null,
                              isDense: true,
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        if (!isNurseOnly) ...[
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: () => _showSendCaregiverGuideDialog(context, provider),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0F766E),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.send_to_mobile_rounded, size: 16),
                            label: const Text('📲 إرسال دليل لمقدم خدمة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                          ),
                          const SizedBox(width: 6),
                          ElevatedButton.icon(
                            onPressed: () async {
                              final msg = AppGuideData.buildWhatsAppGuideSummary();
                              await Clipboard.setData(ClipboardData(text: msg));
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('تم نسخ رسالة الدليل للواتساب — جاهزة للإرسال لزيزو وشيماء ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                    backgroundColor: Color(0xFF16A34A),
                                  ),
                                );
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.copy_rounded, size: 15),
                            label: const Text('نسخ ملخص الإدارة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                          ),
                        ],
                      ],
                    ),
                    if (!isNurseOnly) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _roleChip('all', '📚 كل الدليل (${AppGuideData.topics.length} قسم)'),
                          _roleChip('wahdan', '👑 دليل أ/ وهدان'),
                          _roleChip('zezo', '📊 دليل أ/ زيزو (الحسابات)'),
                          _roleChip('shimaa', '👩‍⚕️ دليل أ/ شيماء (المتابعة والكوادر)'),
                          _roleChip('nurse', '🩺 دليل مقدم الخدمة'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),

              // Main Content Area: Master-Detail on Desktop, Vertical Tabs + Visual Guide on Mobile
              Expanded(
                child: filteredTopics.isEmpty || currentTopic == null
                    ? const Center(
                        child: Text(
                          'مفيش نتائج مطابقة لكلمة البحث — جرب كلمة تانية',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Colors.blueGrey),
                        ),
                      )
                    : (isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Right Sidebar: All Guide Sections
                              Container(
                                width: 280,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF8FAFC),
                                  border: Border(left: BorderSide(color: Color(0xFFE2E8F0))),
                                ),
                                child: ListView.separated(
                                  padding: const EdgeInsets.all(10),
                                  itemCount: filteredTopics.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                                  itemBuilder: (_, idx) {
                                    final t = filteredTopics[idx];
                                    final selected = idx == safeTopicIdx;
                                    return InkWell(
                                      onTap: () => setState(() {
                                        _selectedTopicIndex = idx;
                                        _activeStepIndex = 0;
                                      }),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: selected ? const Color(0xFF0A2540) : Colors.white,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: selected ? const Color(0xFF0A2540) : const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Text(t.iconEmoji, style: const TextStyle(fontSize: 18)),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                t.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: selected ? Colors.white : const Color(0xFF0F172A),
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
                              // Left Main Walkthrough Panel
                              Expanded(child: _buildTopicDetailPanel(currentTopic, safeStepIdx)),
                            ],
                          )
                        : Column(
                            children: [
                              // Mobile horizontal topic selector
                              Container(
                                height: 50,
                                color: const Color(0xFFF8FAFC),
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  itemCount: filteredTopics.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                                  itemBuilder: (_, idx) {
                                    final t = filteredTopics[idx];
                                    final selected = idx == safeTopicIdx;
                                    return ChoiceChip(
                                      label: Text(
                                        '${t.iconEmoji} ${t.title}',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          color: selected ? Colors.white : const Color(0xFF0F172A),
                                        ),
                                      ),
                                      selected: selected,
                                      selectedColor: const Color(0xFF0A2540),
                                      backgroundColor: Colors.white,
                                      onSelected: (_) => setState(() {
                                        _selectedTopicIndex = idx;
                                        _activeStepIndex = 0;
                                      }),
                                    );
                                  },
                                ),
                              ),
                              const Divider(height: 1),
                              Expanded(child: _buildTopicDetailPanel(currentTopic, safeStepIdx)),
                            ],
                          )),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopicDetailPanel(AppGuideTopic topic, int activeStepIdx) {
    final activeStep = topic.steps[activeStepIdx];
    final allTargets = topic.steps.map((s) => s.targetKey).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Topic Title & Intro
        Row(
          children: [
            Text(topic.iconEmoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    topic.title,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                  ),
                  Text(
                    topic.subtitle,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Red Highlight Legend + Step Navigation
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFCA5A5)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(10)),
                child: Text(
                  'خطوة ${activeStepIdx + 1} من ${topic.steps.length}',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '👈 متعلم بالأحمر في الصورة: «${activeStep.buttonName}» (اضغط على أي رقم أحمر في الصورة أو الخطوات تحت)',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF991B1B)),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: Color(0xFF991B1B)),
                tooltip: 'الخطوة السابقة',
                visualDensity: VisualDensity.compact,
                onPressed: activeStepIdx > 0 ? () => setState(() => _activeStepIndex = activeStepIdx - 1) : null,
              ),
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_rounded, size: 15, color: Color(0xFF991B1B)),
                tooltip: 'الخطوة التالية',
                visualDensity: VisualDensity.compact,
                onPressed: activeStepIdx < topic.steps.length - 1 ? () => setState(() => _activeStepIndex = activeStepIdx + 1) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // INTERACTIVE VISUAL SCREEN MOCKUP WITH RED HIGHLIGHTS!
        GuideVisualScreen(
          screenKey: topic.screenKey,
          activeTargetKey: activeStep.targetKey,
          allStepTargets: allTargets,
          onTapStepIndex: (idx) => setState(() => _activeStepIndex = idx),
        ),
        const SizedBox(height: 14),

        // Clickable Steps List (in Egyptian Arabic)
        const Text(
          'الخطوات بالترتيب (اضغط على أي خطوة عشان تتعلّم بالأحمر في الصورة فوق):',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF0A2540)),
        ),
        const SizedBox(height: 8),
        ...topic.steps.asMap().entries.map((entry) {
          final idx = entry.key;
          final step = entry.value;
          final isCurrent = idx == activeStepIdx;
          return InkWell(
            onTap: () => setState(() => _activeStepIndex = idx),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: isCurrent ? const Color(0xFFFEF2F2) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCurrent ? const Color(0xFFDC2626) : const Color(0xFFE2E8F0),
                  width: isCurrent ? 1.8 : 1.0,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isCurrent ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${idx + 1}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: isCurrent ? const Color(0xFFDC2626) : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                step.buttonName,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: isCurrent ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            if (isCurrent) ...[
                              const SizedBox(width: 6),
                              const Text('🔴 متعلّم في الصورة فوق', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFFDC2626))),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          step.text,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B), height: 1.45),
                        ),
                        if (step.tip != null && step.tip!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '💡 ملحوظة مهمة: ${step.tip!}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),

        // Dedicated Edit / Change / Cancel Ways Box
        if (topic.editWays.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF59E0B), width: 1.3),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.build_circle_rounded, color: Color(0xFFB45309), size: 20),
                    SizedBox(width: 6),
                    Text(
                      '🔧 ازاي تعدّل أو تغيّر أو تلغي حاجة في الجزء ده؟',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF78350F)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...topic.editWays.map((w) => Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFFB45309))),
                          Expanded(
                            child: Text(
                              w,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF451A03), height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _roleChip(String roleKey, String label) {
    final selected = _selectedRole == roleKey;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: selected ? Colors.white : const Color(0xFF1E293B),
        ),
      ),
      selected: selected,
      selectedColor: const Color(0xFF0F766E),
      backgroundColor: Colors.white,
      onSelected: (_) => setState(() {
        _selectedRole = roleKey;
        _selectedTopicIndex = 0;
        _activeStepIndex = 0;
      }),
    );
  }

  void _showSendCaregiverGuideDialog(BuildContext context, AppProvider provider) {
    final searchCtrl = TextEditingController();
    final msgCtrl = TextEditingController(
      text: AppGuideData.buildCaregiverWhatsAppGuide(),
    );
    CaregiverModel? selectedCg;
    bool includeCredentials = true;

    void refreshMessage() {
      if (selectedCg == null) {
        msgCtrl.text = AppGuideData.buildCaregiverWhatsAppGuide();
        return;
      }
      final cg = selectedCg!;
      String? username;
      String? password;
      if (includeCredentials) {
        final linkedUser = provider.users.where((u) =>
            u.caregiverId == cg.id ||
            u.username.trim().toLowerCase() == cg.code.trim().toLowerCase() ||
            (cg.phone.trim().isNotEmpty && u.username.trim() == cg.phone.trim())).firstOrNull;
        username = linkedUser?.username ?? (cg.phone.trim().isNotEmpty ? cg.phone.trim() : cg.code);
        password = linkedUser?.password;
      }
      msgCtrl.text = AppGuideData.buildCaregiverWhatsAppGuide(
        caregiverName: cg.name,
        username: username,
        password: password,
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setDlgState) {
          final q = searchCtrl.text.trim();
          final matches = provider.caregivers.where((cg) {
            if (cg.isBlocked) return false;
            if (q.isEmpty) return true;
            return matchesCaregiverQuery(
              query: q,
              nurseName: cg.name,
              caregiver: cg,
              activeClientName: provider.getCaregiverCurrentCase(cg.name),
            );
          }).take(30).toList();

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Row(
                children: [
                  Icon(Icons.send_to_mobile_rounded, color: Color(0xFF0F766E), size: 24),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '📲 إرسال دليل الاستخدام لمقدم الخدمة (واتساب)',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 620,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: searchCtrl,
                        onChanged: (_) => setDlgState(() {}),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: 'ابحث عن مقدم الخدمة (الاسم / التليفون / الرقم القومي / الكود)',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () => setDlgState(() => searchCtrl.clear()),
                                )
                              : null,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 160),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            ListTile(
                              dense: true,
                              selected: selectedCg == null,
                              selectedTileColor: const Color(0xFFE0F2FE),
                              leading: const Icon(Icons.groups_rounded, color: Color(0xFF0284C7)),
                              title: const Text(
                                'رسالة عامة (اختيار الشخص مباشرة من واتساب)',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                              ),
                              onTap: () => setDlgState(() {
                                selectedCg = null;
                                refreshMessage();
                              }),
                            ),
                            const Divider(height: 1),
                            ...matches.map((cg) {
                              final isSel = selectedCg?.id == cg.id;
                              final activeCase = provider.getCaregiverCurrentCase(cg.name);
                              return ListTile(
                                dense: true,
                                selected: isSel,
                                selectedTileColor: const Color(0xFFCCFBF1),
                                leading: Icon(
                                  isSel ? Icons.check_circle_rounded : Icons.person_rounded,
                                  color: isSel ? const Color(0xFF0F766E) : Colors.blueGrey,
                                ),
                                title: Text(
                                  cg.name,
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900),
                                ),
                                subtitle: Text(
                                  '${cg.phone.isNotEmpty ? "📱 ${cg.phone}" : "بدون رقم"} • كود: ${cg.code}${activeCase != null ? " • 👤 $activeCase" : ""}',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                                ),
                                onTap: () => setDlgState(() {
                                  selectedCg = cg;
                                  refreshMessage();
                                }),
                              );
                            }),
                          ],
                        ),
                      ),
                      if (selectedCg != null) ...[
                        const SizedBox(height: 6),
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: includeCredentials,
                          activeColor: const Color(0xFF0F766E),
                          title: const Text(
                            'إرفاق بيانات الدخول (اسم المستخدم وكلمة المرور) في رسالة الواتساب',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                          onChanged: (v) => setDlgState(() {
                            includeCredentials = v ?? true;
                            refreshMessage();
                          }),
                        ),
                      ],
                      const SizedBox(height: 8),
                      const Text(
                        'معاينة رسالة الدليل (يمكنك التعديل عليها قبل الإرسال):',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: msgCtrl,
                        maxLines: 9,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, height: 1.45),
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: msgCtrl.text));
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('✅ تم نسخ رسالة دليل مقدم الخدمة — جاهزة للصق في واتساب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          backgroundColor: Color(0xFF0F766E),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('نسخ الرسالة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    WhatsAppService.sendDirectMessage(
                      context: context,
                      phone: selectedCg?.phone,
                      message: msgCtrl.text,
                    );
                    Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.chat_rounded, size: 18),
                  label: Text(
                    selectedCg != null ? '📲 إرسال لـ ${selectedCg!.name.split(' ').first} عبر واتساب' : '📲 فتح واتساب للإرسال',
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
