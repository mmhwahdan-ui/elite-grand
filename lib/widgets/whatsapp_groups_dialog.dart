import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/whatsapp_bridge_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

/// نافذة ربط وإدارة جروبات واتساب المستقلة — حصرياً لفريق الإدارة (أ/ وهدان، أ/ شيماء، أ/ زيزو)
/// منفصلة 100% عن أي شركة أو مشروع آخر ومحصورة على الجروبات المشتركة المختارة فقط (Whitelist)
class WhatsAppGroupsDialog extends StatefulWidget {
  final ValueChanged<String>? onOpenGroupChat;

  const WhatsAppGroupsDialog({super.key, this.onOpenGroupChat});

  @override
  State<WhatsAppGroupsDialog> createState() => _WhatsAppGroupsDialogState();
}

class _WhatsAppGroupsDialogState extends State<WhatsAppGroupsDialog> {
  Timer? _pollTimer;
  String? _selectedGroupJid;
  final TextEditingController _roomNameCtrl = TextEditingController();
  final TextEditingController _groupSearchCtrl = TextEditingController();
  bool _busyAction = false;
  String? _feedbackMsg;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppProvider>().refreshWhatsAppBridgeState();
    });
    _pollTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      if (mounted) {
        context.read<AppProvider>().refreshWhatsAppBridgeState();
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _roomNameCtrl.dispose();
    _groupSearchCtrl.dispose();
    super.dispose();
  }

  void _setFeedback(String msg, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _feedbackMsg = msg;
      _feedbackIsError = isError;
    });
  }

  Uint8List? _decodeDataUrl(String dataUrl) {
    try {
      final idx = dataUrl.indexOf(',');
      if (idx == -1) return null;
      return base64Decode(dataUrl.substring(idx + 1));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    if (!provider.canAccessWhatsAppGroups) {
      return const AlertDialog(
        title: Text('غير مصرح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        content: Text('هذه الميزة مخصصة لفريق الإدارة فقط (أ/ وهدان، أ/ شيماء، أ/ زيزو).',
            style: TextStyle(fontFamily: 'Cairo')),
      );
    }

    final bridge = provider.whatsappBridge;
    final isOnline = bridge.isBridgeOnline;
    final hasAnyConnected = bridge.connectedSessionsCount > 0;
    final searchQ = _groupSearchCtrl.text.trim().toLowerCase();
    final filteredGroups = bridge.availableGroups.where((g) {
      if (searchQ.isEmpty) return true;
      return g.subject.toLowerCase().contains(searchQ) || g.jid.toLowerCase().contains(searchQ);
    }).toList();

    // Ensure selected JID is still in filtered list
    if (_selectedGroupJid != null && !filteredGroups.any((g) => g.jid == _selectedGroupJid)) {
      _selectedGroupJid = null;
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 760),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF075E54), Color(0xFF128C7E)],
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.groups_rounded, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ربط جروبات واتساب — إيليت هوم كير للتمريض',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'مستقل تماماً • محصور على (أ/ وهدان • أ/ شيماء • أ/ زيزو) والجروبات المشتركة المختارة فقط 🔒',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.white.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث الحالة الآن',
                      onPressed: () => provider.refreshWhatsAppBridgeState(),
                      icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Bridge Health Status Banner
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isOnline ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isOnline ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                            width: 1.3,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isOnline ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                              color: isOnline ? const Color(0xFF059669) : const Color(0xFFDC2626),
                              size: 24,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isOnline
                                        ? '🟢 جسر واتساب إيليت هوم كير يعمل ومتصل بالسحابة (${bridge.connectedSessionsCount} رقم مربوط • ${bridge.groupRooms.length} جروب مشترك)'
                                        : '🔴 جسر واتساب إيليت هوم كير متوقف حالياً',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: isOnline ? const Color(0xFF065F46) : const Color(0xFF991B1B),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isOnline
                                        ? 'خصوصية مشددة: لا يتم قراءة أي محادثة خاصة أو جروب عائلي أو جروب شركة أخرى — فقط الجروبات اللي تختارها بالأسفل.'
                                        : 'لتشغيل الجسر على الكمبيوتر، اضغط دبل كليك على ملف start_whatsapp_bridge.bat داخل مجلد d:\\elite grand ثم انتظر 5 ثوانٍ.',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isOnline ? const Color(0xFF047857) : const Color(0xFF7F1D1D),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      if (_feedbackMsg != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: _feedbackIsError ? Colors.red.shade50 : Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _feedbackIsError ? Colors.red.shade300 : Colors.teal.shade300,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _feedbackIsError ? Icons.error_outline : Icons.info_outline,
                                size: 18,
                                color: _feedbackIsError ? Colors.red.shade700 : Colors.teal.shade800,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _feedbackMsg!,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: _feedbackIsError ? Colors.red.shade900 : Colors.teal.shade900,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(() => _feedbackMsg = null),
                                child: const Icon(Icons.close, size: 16),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),

                      // 2. Management Sessions Section (Wahdan, Shimaa, Zezo ONLY)
                      const Text(
                        '1) ربط واتساب الإدارة بمسح كود QR (يكفي ربط رقم واحد أو الثلاثة معاً)',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'افتح واتساب على الموبايل ← الأجهزة المرتبطة (Linked Devices) ← ربط جهاز ← امسح الكود اللي هيظهر هنا.',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (ctx, box) {
                          final isWide = box.maxWidth >= 680;
                          final cards = [
                            _buildSessionCard(
                              provider: provider,
                              session: bridge.sessionFor('wahdan'),
                              title: 'أ/ وهدان',
                              subtitle: 'المدير العام',
                              accent: const Color(0xFF0A2540),
                              isBridgeOnline: isOnline,
                            ),
                            _buildSessionCard(
                              provider: provider,
                              session: bridge.sessionFor('shimaa'),
                              title: 'أ/ شيماء',
                              subtitle: 'مديرة المتابعة',
                              accent: const Color(0xFF0F766E),
                              isBridgeOnline: isOnline,
                            ),
                            _buildSessionCard(
                              provider: provider,
                              session: bridge.sessionFor('zezo'),
                              title: 'أ/ زيزو',
                              subtitle: 'المدير المالي',
                              accent: const Color(0xFF6D28D9),
                              isBridgeOnline: isOnline,
                            ),
                          ];
                          if (isWide) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: cards[0]),
                                const SizedBox(width: 10),
                                Expanded(child: cards[1]),
                                const SizedBox(width: 10),
                                Expanded(child: cards[2]),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              cards[0],
                              const SizedBox(height: 10),
                              cards[1],
                              const SizedBox(height: 10),
                              cards[2],
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 20),
                      const Divider(),
                      const SizedBox(height: 14),

                      // 3. Add Shared WhatsApp Group
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '2) إضافة الجروبات المشتركة بينكم (وهدان • شيماء • زيزو)',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primary,
                              ),
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: (!isOnline || !hasAnyConnected || _busyAction)
                                ? null
                                : () async {
                                    setState(() => _busyAction = true);
                                    final ok = await provider.fetchWhatsAppGroups();
                                    if (mounted) {
                                      setState(() => _busyAction = false);
                                      _setFeedback(
                                        ok
                                            ? '⏳ تم إرسال طلب جلب الجروبات — ستظهر القائمة خلال ثوانٍ تلقائياً...'
                                            : 'تعذر إرسال طلب جلب الجروبات.',
                                        isError: !ok,
                                      );
                                    }
                                  },
                            icon: const Icon(Icons.sync_rounded, size: 17),
                            label: Text(
                              'جلب الجروبات (${bridge.availableGroups.length})',
                              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF075E54),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (bridge.availableGroups.isEmpty)
                              Text(
                                hasAnyConnected
                                    ? 'اضغط على زر «جلب الجروبات» بالأعلى لتحميل جروبات الواتساب واختيار الجروبات المشتركة فقط.'
                                    : 'اربط رقم واتساب واحد على الأقل من الأعلى بكود QR أولاً لتظهر لك الجروبات هنا.',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF64748B),
                                ),
                              )
                            else ...[
                              TextField(
                                controller: _groupSearchCtrl,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText: 'ابحث باسم الجروب المشترك لتصفيته سريعاً...',
                                  hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                              const SizedBox(height: 10),
                              DropdownButtonFormField<String>(
                                value: _selectedGroupJid,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: 'اختر جروب واتساب مشترك لربطه بالبرنامج',
                                  labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                  filled: true,
                                  fillColor: Colors.white,
                                  isDense: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                items: filteredGroups.map((g) {
                                  final alreadyLinked = bridge.groupRooms.any((r) => r.groupJid == g.jid);
                                  return DropdownMenuItem<String>(
                                    value: g.jid,
                                    child: Text(
                                      '${alreadyLinked ? "✅ [مربوط] " : "💬 "}${g.subject}${g.size > 0 ? " (${g.size} عضو)" : ""}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                                    ),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  setState(() {
                                    _selectedGroupJid = val;
                                    if (val != null) {
                                      final found = bridge.availableGroups.where((g) => g.jid == val).firstOrNull;
                                      if (found != null) {
                                        _roomNameCtrl.text = found.subject;
                                      }
                                    }
                                  });
                                },
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _roomNameCtrl,
                                      decoration: InputDecoration(
                                        labelText: 'اسم الجروب داخل البرنامج (يمكن تعديله)',
                                        labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                        filled: true,
                                        fillColor: Colors.white,
                                        isDense: true,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  ElevatedButton.icon(
                                    onPressed: (_selectedGroupJid == null || _busyAction)
                                        ? null
                                        : () async {
                                            final jid = _selectedGroupJid!;
                                            final name = _roomNameCtrl.text.trim().isNotEmpty
                                                ? _roomNameCtrl.text.trim()
                                                : (bridge.availableGroups.where((g) => g.jid == jid).firstOrNull?.subject ?? 'جروب واتساب');
                                            setState(() => _busyAction = true);
                                            final ok = await provider.addWhatsAppGroupRoom(
                                              groupJid: jid,
                                              name: name,
                                            );
                                            if (mounted) {
                                              setState(() {
                                                _busyAction = false;
                                                if (ok) {
                                                  _selectedGroupJid = null;
                                                  _roomNameCtrl.clear();
                                                }
                                              });
                                              _setFeedback(
                                                ok
                                                    ? '✅ تم ربط الجروب «$name» بنجاح! تقدر تجربه أو تفتح شاته فوراً.'
                                                    : 'تعذر حفظ الجروب في السحابة.',
                                                isError: !ok,
                                              );
                                            }
                                          },
                                    icon: const Icon(Icons.add_link_rounded, size: 18),
                                    label: const Text(
                                      'ربط الجروب',
                                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 12.5),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF10B981),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // 4. Linked Groups List
                      Text(
                        '3) الجروبات المشتركة المربوطة حالياً (${bridge.groupRooms.length})',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 8),

                      if (bridge.groupRooms.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: const Text(
                            'لم يتم ربط أي جروب بعد — اربط رقم الواتساب بالأعلى ثم أضف الجروبات المشتركة بين وهدان وشيماء وزيزو.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                          ),
                        )
                      else
                        ...bridge.groupRooms.map((room) => _buildLinkedRoomCard(provider, room, isOnline && hasAnyConnected)),

                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF6EE7B7), width: 1.3),
                        ),
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          activeColor: const Color(0xFF059669),
                          title: const Text(
                            '📊 إرسال الحركات المالية تلقائياً لجروب «حسابات Elite»',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                          ),
                          subtitle: const Text(
                            'يرسل تلقائياً تقرير العميل أو مقدم الخدمة (اليوم، التاريخ، الفترة، المبلغ، الرصيد بعد العملية) عند تسجيل تحصيل أو سلفة أو صرف مستحقات أو تسوية رصيد فقط.',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                          ),
                          value: provider.financialSettings.autoSendFinancialToWhatsAppAccountsGroup,
                          onChanged: (provider.isManager || provider.isAccountant)
                              ? (val) async {
                                  await provider.updateFinancialSettings(
                                    provider.financialSettings.copyWith(
                                      autoSendFinancialToWhatsAppAccountsGroup: val,
                                    ),
                                  );
                                }
                              : null,
                        ),
                      ),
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

  Widget _buildSessionCard({
    required AppProvider provider,
    required WhatsAppSessionStatus session,
    required String title,
    required String subtitle,
    required Color accent,
    required bool isBridgeOnline,
  }) {
    final qrBytes = session.hasQr ? _decodeDataUrl(session.qrDataUrl) : null;

    Color badgeBg;
    Color badgeFg;
    String statusText;
    if (session.isConnected) {
      badgeBg = const Color(0xFFDCFCE7);
      badgeFg = const Color(0xFF166534);
      statusText = '🟢 متصل (${session.phone.isNotEmpty ? "+${session.phone}" : "مربوط"})';
    } else if (session.hasQr) {
      badgeBg = const Color(0xFFFEF3C7);
      badgeFg = const Color(0xFF92400E);
      statusText = '📱 امسح كود QR الآن';
    } else if (session.isConnecting) {
      badgeBg = const Color(0xFFDBEAFE);
      badgeFg = const Color(0xFF1E40AF);
      statusText = '⏳ جاري تجهيز الاتصال...';
    } else {
      badgeBg = const Color(0xFFF1F5F9);
      badgeFg = const Color(0xFF475569);
      statusText = '⚪ غير مربوط';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: session.isConnected ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
          width: session.isConnected ? 1.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: accent,
                child: Text(
                  title.replaceFirst('أ/ ', '').substring(0, 1),
                  style: const TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: accent)),
                    Text(subtitle, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(8)),
            child: Text(
              statusText,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: badgeFg),
            ),
          ),
          if (session.lastError.isNotEmpty && !session.isConnected) ...[
            const SizedBox(height: 6),
            Text(
              session.lastError,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB91C1C)),
            ),
          ],
          if (qrBytes != null) ...[
            const SizedBox(height: 10),
            Center(
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF075E54), width: 1.5),
                ),
                child: Image.memory(qrBytes, width: 175, height: 175, fit: BoxFit.contain),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (!session.isConnected)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (!isBridgeOnline || _busyAction)
                        ? null
                        : () async {
                            setState(() => _busyAction = true);
                            final ok = await provider.connectWhatsAppSession(
                              session.userId,
                              forceReconnect: session.hasQr || session.isConnecting,
                            );
                            if (mounted) {
                              setState(() => _busyAction = false);
                              _setFeedback(
                                ok
                                    ? '📱 جاري توليد كود QR لـ $title — سيظهر خلال ثوانٍ...'
                                    : 'تعذر إرسال أمر الربط.',
                                isError: !ok,
                              );
                            }
                          },
                    icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                    label: Text(
                      session.hasQr ? 'تحديث QR' : 'ربط بـ QR',
                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11.5),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF075E54),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              if (session.isConnected || session.hasQr || session.isConnecting) ...[
                if (!session.isConnected) const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (!isBridgeOnline || _busyAction)
                        ? null
                        : () async {
                            setState(() => _busyAction = true);
                            final ok = await provider.disconnectWhatsAppSession(session.userId);
                            if (mounted) {
                              setState(() => _busyAction = false);
                              _setFeedback(
                                ok ? '🔌 تم إرسال أمر فصل جلسة $title.' : 'تعذر فصل الجلسة.',
                                isError: !ok,
                              );
                            }
                          },
                    icon: const Icon(Icons.link_off_rounded, size: 16),
                    label: const Text(
                      'فصل الجلسة',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade300),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLinkedRoomCard(AppProvider provider, WhatsAppGroupRoom room, bool canSendNow) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF86EFAC), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.groups_2_rounded, color: Color(0xFF15803D), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.name,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                    ),
                    Text(
                      'معرّف الجروب: ${room.groupJid}${room.addedBy.isNotEmpty ? " • أضافه: ${room.addedBy}" : ""}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('مزامنة شات', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                  Switch(
                    value: room.twoWaySync,
                    activeColor: const Color(0xFF10B981),
                    onChanged: (v) async {
                      await provider.updateWhatsAppGroupRoom(room.copyWith(twoWaySync: v));
                    },
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (widget.onOpenGroupChat != null)
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onOpenGroupChat!(room.id);
                  },
                  icon: const Icon(Icons.chat_rounded, size: 15),
                  label: const Text('فتح شات الجروب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11.5)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: (!canSendNow || _busyAction)
                    ? null
                    : () async {
                        setState(() => _busyAction = true);
                        final ok = await provider.testWhatsAppGroupRoom(room);
                        if (mounted) {
                          setState(() => _busyAction = false);
                          _setFeedback(
                            ok
                                ? '✅ تم إرسال رسالة اختبار إلى جروب «${room.name}» — راجع الواتساب الآن!'
                                : 'تعذر إرسال رسالة الاختبار.',
                            isError: !ok,
                          );
                        }
                      },
                icon: const Icon(Icons.send_rounded, size: 15),
                label: const Text('رسالة اختبار', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11.5)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF075E54),
                  side: const BorderSide(color: Color(0xFF10B981)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busyAction
                    ? null
                    : () async {
                        setState(() => _busyAction = true);
                        final ok = await provider.removeWhatsAppGroupRoom(room.id);
                        if (mounted) {
                          setState(() => _busyAction = false);
                          _setFeedback(
                            ok ? '🗑️ تم إلغاء ربط جروب «${room.name}».' : 'تعذر إلغاء ربط الجروب.',
                            isError: !ok,
                          );
                        }
                      },
                icon: const Icon(Icons.delete_outline_rounded, size: 15),
                label: const Text('إلغاء الربط', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11.5)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  side: BorderSide(color: Colors.red.shade300),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
