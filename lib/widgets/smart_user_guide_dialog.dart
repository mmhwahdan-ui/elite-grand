import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../data/app_guide_data.dart';
import '../providers/app_provider.dart';

/// 📖 دليل الاستخدام الذكي المتحدث تلقائياً مع كل إصدار جديد
/// - يتكيف تلقائياً مع دور المستخدم الحالي (أ/ وهدان • أ/ زيزو • أ/ شيماء • مقدم الخدمة)
/// - يعرض سجل التحديثات التلقائي + بحث فوري + زر نسخ ملخص آخر تحديث للواتساب بضغطة واحدة
class SmartUserGuideDialog extends StatefulWidget {
  final String? initialRole;
  final bool openChangelogFirst;

  const SmartUserGuideDialog({
    super.key,
    this.initialRole,
    this.openChangelogFirst = false,
  });

  @override
  State<SmartUserGuideDialog> createState() => _SmartUserGuideDialogState();
}

class _SmartUserGuideDialogState extends State<SmartUserGuideDialog> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  late String _selectedRole;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.openChangelogFirst ? 1 : 0,
    );
    _selectedRole = widget.initialRole ?? 'wahdan';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AppProvider>();
      provider.markGuideVersionSeen(AppGuideData.currentAppVersion);
      if (widget.initialRole == null) {
        final uname = provider.currentUser?.username ?? '';
        String detected = 'wahdan';
        if (provider.isNurse) {
          detected = 'nurse';
        } else if (uname == 'zezo' || provider.isAccountant) {
          detected = 'zezo';
        } else if (uname == 'shimaa' || provider.isFollowup) {
          detected = 'shimaa';
        }
        if (detected != _selectedRole) {
          setState(() => _selectedRole = detected);
        }
      }
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isNurseOnly = provider.isNurse;
    final q = _query.trim().toLowerCase();

    final filteredTopics = AppGuideData.topics.where((t) {
      if (isNurseOnly && t.role != 'nurse') return false;
      if (!isNurseOnly && t.role != _selectedRole && q.isEmpty) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.summary.toLowerCase().contains(q) ||
          t.steps.any((s) => s.toLowerCase().contains(q));
    }).toList();

    final filteredChangelog = AppGuideData.changelog.where((c) {
      if (isNurseOnly && !c.targetRoles.contains('nurse')) return false;
      if (q.isEmpty) return true;
      return c.version.toLowerCase().contains(q) ||
          c.title.toLowerCase().contains(q) ||
          c.highlights.any((h) => h.toLowerCase().contains(q));
    }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 780,
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Column(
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Flexible(
                                child: Text(
                                  'دليل الاستخدام الذكي والتحديثات',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00D09C),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'محدّث تلقائياً • ${AppGuideData.currentAppVersion}',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF060B14)),
                                ),
                              ),
                            ],
                          ),
                          const Text(
                            'شرح عملي لكل دور داخل النظام — يتحدث أوتوماتيك مع كل إصدار جديد',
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

              // Search + Share WhatsApp Summary Row
              Container(
                color: const Color(0xFFF8FAFC),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          hintText: 'ابحث في الدليل (تبديل، مستحقات، رادار، قروض، تصفير، ملخص اليوم...)',
                          prefixIcon: const Icon(Icons.search_rounded, size: 19),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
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
                        onPressed: () async {
                          final msg = AppGuideData.buildLatestWhatsAppSummary();
                          await Clipboard.setData(ClipboardData(text: msg));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ ملخص آخر تحديث للواتساب — جاهز للإرسال لزيزو وشيماء ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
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
                        label: const Text('نسخ ملخص واتساب', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ],
                ),
              ),

              // Main Tabs
              Container(
                color: const Color(0xFFF8FAFC),
                child: TabBar(
                  controller: _tabCtrl,
                  labelColor: const Color(0xFF0A2540),
                  unselectedLabelColor: const Color(0xFF64748B),
                  indicatorColor: const Color(0xFF0F766E),
                  labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900),
                  tabs: const [
                    Tab(text: '🧭 شرح الاستخدام حسب الدور'),
                    Tab(text: '🆕 آخر التحديثات التلقائية (${AppGuideData.currentAppVersion})'),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Body
              Expanded(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    // Tab 1: Role-Based Interactive Guide
                    Column(
                      children: [
                        if (!isNurseOnly)
                          Container(
                            width: double.infinity,
                            color: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _roleChip('wahdan', '👑 دليل أ/ وهدان (المدير)'),
                                _roleChip('zezo', '📊 دليل أ/ زيزو (الحسابات)'),
                                _roleChip('shimaa', '👩‍⚕️ دليل أ/ شيماء (المتابعة والكوادر)'),
                                _roleChip('nurse', '🩺 دليل مقدم الخدمة'),
                              ],
                            ),
                          ),
                        const Divider(height: 1),
                        Expanded(
                          child: filteredTopics.isEmpty
                              ? const Center(
                                  child: Text('لا توجد نتائج مطابقة للبحث', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(14),
                                  itemCount: filteredTopics.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (_, idx) {
                                    final topic = filteredTopics[idx];
                                    return Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                        boxShadow: [
                                          BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2)),
                                        ],
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(topic.iconEmoji, style: const TextStyle(fontSize: 20)),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  topic.title,
                                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                                ),
                                              ),
                                              if (topic.badge != null)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFECFDF5),
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(color: const Color(0xFF6EE7B7)),
                                                  ),
                                                  child: Text(
                                                    topic.badge!,
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            topic.summary,
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                          ),
                                          const SizedBox(height: 8),
                                          ...topic.steps.asMap().entries.map((e) => Padding(
                                                padding: const EdgeInsets.only(bottom: 5),
                                                child: Row(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Container(
                                                      width: 20,
                                                      height: 20,
                                                      alignment: Alignment.center,
                                                      margin: const EdgeInsets.only(top: 1),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFF0F766E).withValues(alpha: 0.12),
                                                        shape: BoxShape.circle,
                                                      ),
                                                      child: Text(
                                                        '${e.key + 1}',
                                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        e.value,
                                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B), height: 1.45),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),

                    // Tab 2: Automatic Version Changelog
                    ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: filteredChangelog.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final entry = filteredChangelog[idx];
                        final isLatest = entry.version == AppGuideData.currentAppVersion;
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isLatest ? const Color(0xFFF0FDFA) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isLatest ? const Color(0xFF14B8A6) : const Color(0xFFE2E8F0),
                              width: isLatest ? 1.6 : 1.0,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isLatest ? const Color(0xFF0F766E) : const Color(0xFF334155),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      entry.version,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      entry.title,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                    ),
                                  ),
                                  Text(
                                    entry.date,
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...entry.highlights.map((h) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('• ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F766E))),
                                        Expanded(
                                          child: Text(
                                            h,
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B), height: 1.45),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )),
                            ],
                          ),
                        );
                      },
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

  Widget _roleChip(String roleKey, String label) {
    final selected = _selectedRole == roleKey;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11.5,
          fontWeight: FontWeight.w900,
          color: selected ? Colors.white : const Color(0xFF1E293B),
        ),
      ),
      selected: selected,
      selectedColor: const Color(0xFF0F766E),
      backgroundColor: const Color(0xFFF1F5F9),
      onSelected: (_) => setState(() => _selectedRole = roleKey),
    );
  }
}
