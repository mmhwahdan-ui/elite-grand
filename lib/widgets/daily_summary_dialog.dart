import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/app_notification_model.dart';
import '../models/whatsapp_bridge_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_date_format.dart';

/// شباك «ملخص اليوم والرقابة والتراجع» — حصري لـ أ/ وهدان (المدير العام) فقط
/// يعرض بدقة مين عمل إيه وإمتى، مع إمكانية إلغاء أي عمل أو إضافة وإعادة الشيء لأصله + إرسال الملخص لجروب واتساب (اداره elit)
class DailySummaryDialog extends StatefulWidget {
  const DailySummaryDialog({super.key});

  @override
  State<DailySummaryDialog> createState() => _DailySummaryDialogState();
}

class _DailySummaryDialogState extends State<DailySummaryDialog> {
  String _dateFilter = 'today'; // 'today' | 'yesterday' | 'week' | 'all' | 'custom'
  DateTime _customDate = DateTime.now();
  String _userFilter = 'all'; // 'all' | 'shimaa' | 'zezo' | 'wahdan' | 'nurse'
  String _categoryFilter = 'all'; // 'all' | 'payments' | 'expenses' | 'clients' | 'shifts' | 'caregivers' | 'undo'
  final TextEditingController _searchCtrl = TextEditingController();
  bool _sendingWa = false;
  bool _reverting = false;
  String? _bannerMsg;
  bool _bannerIsError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<AppProvider>();
      if (p.canAccessWhatsAppGroups) {
        p.refreshWhatsAppBridgeState();
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _classifyUserBucket(AppNotificationModel n) {
    final uid = n.userId.toLowerCase();
    final name = n.userName.toLowerCase();
    final role = n.userRole.toLowerCase();
    if (uid.contains('shimaa') || name.contains('شيماء')) return 'shimaa';
    if (uid.contains('zezo') || name.contains('زيزو') || name.contains('عبدالعزيز')) return 'zezo';
    if (uid.contains('wahdan') || name.contains('وهدان') || role.contains('مدير عام')) return 'wahdan';
    return 'nurse';
  }

  String _classifyCategory(AppNotificationModel n) {
    final t = n.actionType.toLowerCase();
    if (t == 'undo_action') return 'undo';
    if (t.contains('payment') || t == 'client_refund') return 'payments';
    if (t.contains('expense') || t.contains('nurse_advance') || t.contains('nurse_payout') || t.contains('nurse_trans') || t.contains('partner_loan') || t == 'balances' || t == 'establishment_debt') {
      return 'expenses';
    }
    if (t.contains('service_days') || t.contains('swap_caregiver') || t == 'activate_weekly_service') {
      return 'shifts';
    }
    if (t.contains('caregiver')) return 'caregivers';
    if (t.contains('client') || t == 'pricing' || t == 'start_service' || t == 'extend_service' || t == 'end_service' || t == 'close_period' || t == 'manual_balance_adjustment') {
      return 'clients';
    }
    return 'other';
  }

  bool _matchesDateFilter(DateTime ts) {
    final localTs = ts.toLocal();
    final now = DateTime.now();
    switch (_dateFilter) {
      case 'today':
        return _isSameDay(localTs, now);
      case 'yesterday':
        return _isSameDay(localTs, now.subtract(const Duration(days: 1)));
      case 'custom':
        return _isSameDay(localTs, _customDate);
      case 'week':
        final cutoff = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
        return !localTs.isBefore(cutoff);
      case 'all':
      default:
        return true;
    }
  }

  String _periodLabel() {
    final fmt = ArabicDateFmt.date;
    final now = DateTime.now();
    switch (_dateFilter) {
      case 'today':
        return 'اليوم (${fmt.format(now)})';
      case 'yesterday':
        return 'أمس (${fmt.format(now.subtract(const Duration(days: 1)))})';
      case 'custom':
        return 'يوم ${fmt.format(_customDate)}';
      case 'week':
        return 'آخر 7 أيام';
      default:
        return 'كامل السجل المتاح';
    }
  }

  String _buildWhatsAppSummaryText({
    required AppProvider provider,
    required List<AppNotificationModel> periodItems,
    required double periodCollections,
    required double periodExpenses,
    required int shimaaCount,
    required int zezoCount,
    required int wahdanCount,
    required int nurseCount,
  }) {
    final money = NumberFormat('#,##0', 'en_US');
    final timeFmt = DateFormat('hh:mm a', 'ar');
    final dayFmt = DateFormat('MM/dd', 'en_US');
    final sb = StringBuffer();
    sb.writeln('📋 *ملخص حركات النظام — إيليت هوم كير للتمريض*');
    sb.writeln('📅 الفترة: *${_periodLabel()}*');
    sb.writeln('────────────────────');
    sb.writeln('📊 *إجمالي الحركات:* ${periodItems.length} حركة');
    sb.writeln('• أ/ شيماء: $shimaaCount | أ/ زيزو: $zezoCount | أ/ وهدان: $wahdanCount${nurseCount > 0 ? " | التمريض: $nurseCount" : ""}');
    sb.writeln('💵 تحصيلات الفترة: *${money.format(periodCollections.round())} ج.م*');
    sb.writeln('💸 مصروفات وصرف الفترة: *${money.format(periodExpenses.round())} ج.م*');
    sb.writeln('🏦 رصيد الخزينة الحالي: *${money.format(provider.totalTreasuryBalance.round())} ج.م*');
    sb.writeln('🩺 الحالات النشطة حالياً: *${provider.activeClients.length} حالة*');
    sb.writeln('────────────────────');

    if (periodItems.isEmpty) {
      sb.writeln('ℹ️ لا توجد حركات مسجلة في هذه الفترة.');
    } else {
      sb.writeln('📝 *تفاصيل الحركات:*');
      final list = periodItems.take(35).toList();
      for (int i = 0; i < list.length; i++) {
        final item = list[i];
        final isReverted = item.metadata?['reverted'] == true;
        final tStr = _dateFilter == 'week' || _dateFilter == 'all'
            ? '${dayFmt.format(item.timestamp.toLocal())} ${timeFmt.format(item.timestamp.toLocal())}'
            : timeFmt.format(item.timestamp.toLocal());
        sb.writeln(
          '${i + 1}) [$tStr] *${item.userName}* — ${item.title}${isReverted ? " *(ملغاة ↩️)*" : ""}\n   ${item.description}',
        );
      }
      if (periodItems.length > 35) {
        sb.writeln('... وعدد ${periodItems.length - 35} حركة إضافية داخل النظام.');
      }
    }
    return sb.toString().trim();
  }

  Future<void> _confirmAndRevert(AppProvider provider, AppNotificationModel notif) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.undo_rounded, color: Colors.red.shade700, size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'تأكيد إلغاء الحركة وإعادة الشيء لأصله',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notif.title,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: AppTheme.primary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notif.description,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'بواسطة: ${notif.userName} • ${ArabicDateFmt.dateTime.format(notif.timestamp.toLocal())}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'هل أنت متأكد من إلغاء هذه الحركة وإرجاع الحسابات/البيانات لأصلها تماماً ومزامنة التعديل على جميع الأجهزة؟',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.red.shade900),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.undo_rounded, size: 17),
              label: const Text('نعم، إلغاء وإعادة لأصله', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _reverting = true);
    final res = await provider.revertLoggedAction(notif.id);
    if (!mounted) return;
    setState(() {
      _reverting = false;
      _bannerMsg = res.message;
      _bannerIsError = !res.success;
    });
  }

  Future<void> _sendToWhatsApp({
    required AppProvider provider,
    required String summaryText,
    required List<WhatsAppGroupRoom> rooms,
  }) async {
    String? chosenRoomId;
    if (rooms.isEmpty) {
      setState(() {
        _bannerMsg = 'لا توجد جروبات واتساب مربوطة حالياً — اربط جروب من «ربط جروبات واتساب» أولاً.';
        _bannerIsError = true;
      });
      return;
    }

    // Default to اداره elit if present
    final defaultRoom = rooms.where((r) => r.name.contains('ادار') || r.name.contains('إدار')).firstOrNull ?? rooms.first;
    chosenRoomId = defaultRoom.id;

    if (rooms.length > 1) {
      final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text(
              'اختر جروب الواتساب لإرسال ملخص اليوم',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: rooms.map((r) {
                final isDefault = r.id == defaultRoom.id;
                return ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  tileColor: isDefault ? const Color(0xFFECFDF5) : null,
                  leading: const Icon(Icons.groups_2_rounded, color: Color(0xFF075E54)),
                  title: Text(r.name, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 13)),
                  subtitle: isDefault
                      ? const Text('الجروب المقترح للإدارة', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Color(0xFF059669), fontWeight: FontWeight.bold))
                      : null,
                  onTap: () => Navigator.of(ctx).pop(r.id),
                );
              }).toList(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      );
      if (picked == null || !mounted) return;
      chosenRoomId = picked;
    }

    setState(() => _sendingWa = true);
    final res = await provider.sendDailySummaryToWhatsAppGroup(
      summaryText: summaryText,
      roomId: chosenRoomId,
    );
    if (!mounted) return;
    setState(() {
      _sendingWa = false;
      _bannerMsg = res.message;
      _bannerIsError = !res.success;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    if (!provider.isManager) {
      return const AlertDialog(
        title: Text('غير مصرح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        content: Text('شاشة ملخص اليوم والرقابة والتراجع حصرية لـ أ/ وهدان فقط.', style: TextStyle(fontFamily: 'Cairo')),
      );
    }

    final moneyFmt = NumberFormat('#,##0', 'en_US');
    final allNotifs = provider.notifications;
    final periodItems = allNotifs.where((n) => _matchesDateFilter(n.timestamp)).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    int shimaaCount = 0;
    int zezoCount = 0;
    int wahdanCount = 0;
    int nurseCount = 0;
    for (final n in periodItems) {
      switch (_classifyUserBucket(n)) {
        case 'shimaa':
          shimaaCount++;
          break;
        case 'zezo':
          zezoCount++;
          break;
        case 'wahdan':
          wahdanCount++;
          break;
        default:
          nurseCount++;
      }
    }

    // Actual financial totals recorded in the selected period
    final periodCollections = provider.payments
        .where((p) => p.amount > 0 && _matchesDateFilter(p.createdAt))
        .fold(0.0, (s, p) => s + p.amount);
    final periodExpenses = provider.expenses
        .where((e) => _matchesDateFilter(e.createdAt))
        .fold(0.0, (s, e) => s + e.amount);

    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = periodItems.where((n) {
      if (_userFilter != 'all' && _classifyUserBucket(n) != _userFilter) return false;
      if (_categoryFilter != 'all' && _classifyCategory(n) != _categoryFilter) return false;
      if (query.isNotEmpty) {
        final hay = '${n.title} ${n.description} ${n.userName} ${n.userRole}'.toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList();

    final waRooms = provider.whatsappBridge.groupRooms;
    final waSummaryText = _buildWhatsAppSummaryText(
      provider: provider,
      periodItems: periodItems,
      periodCollections: periodCollections,
      periodExpenses: periodExpenses,
      shimaaCount: shimaaCount,
      zezoCount: zezoCount,
      wahdanCount: wahdanCount,
      nurseCount: nurseCount,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980, maxHeight: 790),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF1E3A5F)],
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFC59B6D).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFC59B6D)),
                      ),
                      child: const Icon(Icons.fact_check_rounded, color: Color(0xFFFDE68A), size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '📋 ملخص اليوم والرقابة الكاملة — أ/ وهدان',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          Text(
                            'متابعة مين عمل إيه وإمتى في النظام + إلغاء أي حركة أو إضافة وإعادة الشيء لأصله ↩️',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white.withValues(alpha: 0.88)),
                          ),
                        ],
                      ),
                    ),
                    if (waRooms.isNotEmpty)
                      ElevatedButton.icon(
                        onPressed: _sendingWa
                            ? null
                            : () => _sendToWhatsApp(
                                  provider: provider,
                                  summaryText: waSummaryText,
                                  rooms: waRooms,
                                ),
                        icon: _sendingWa
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded, size: 16),
                        label: const Text(
                          'إرسال لجروب واتساب',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF075E54),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: Color(0xFF4ADE80)),
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'سحب أحدث الحركات من السحابة',
                      onPressed: () => provider.syncWithCloud(force: true),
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

              // Date Selector + Executive KPIs
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                color: const Color(0xFFF8FAFC),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Date chips row
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildDatePill('اليوم', 'today'),
                          const SizedBox(width: 6),
                          _buildDatePill('أمس', 'yesterday'),
                          const SizedBox(width: 6),
                          _buildDatePill('آخر 7 أيام', 'week'),
                          const SizedBox(width: 6),
                          _buildDatePill('كامل السجل', 'all'),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _customDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime.now().add(const Duration(days: 1)),
                              );
                              if (picked != null && mounted) {
                                setState(() {
                                  _customDate = picked;
                                  _dateFilter = 'custom';
                                });
                              }
                            },
                            icon: const Icon(Icons.calendar_month_rounded, size: 16),
                            label: Text(
                              _dateFilter == 'custom'
                                  ? ArabicDateFmt.date.format(_customDate)
                                  : 'تاريخ محدد',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _dateFilter == 'custom' ? Colors.white : AppTheme.primary,
                              backgroundColor: _dateFilter == 'custom' ? AppTheme.primary : Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // KPI Summary Row (clickable user filters!)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildMiniStatCard(
                          label: 'كل حركات ${_periodLabel()}',
                          value: '${periodItems.length}',
                          color: const Color(0xFF0A2540),
                          isSelected: _userFilter == 'all',
                          onTap: () => setState(() => _userFilter = 'all'),
                        ),
                        _buildMiniStatCard(
                          label: 'أ/ شيماء',
                          value: '$shimaaCount حركة',
                          color: const Color(0xFF0F766E),
                          isSelected: _userFilter == 'shimaa',
                          onTap: () => setState(() => _userFilter = _userFilter == 'shimaa' ? 'all' : 'shimaa'),
                        ),
                        _buildMiniStatCard(
                          label: 'أ/ زيزو',
                          value: '$zezoCount حركة',
                          color: const Color(0xFF6D28D9),
                          isSelected: _userFilter == 'zezo',
                          onTap: () => setState(() => _userFilter = _userFilter == 'zezo' ? 'all' : 'zezo'),
                        ),
                        _buildMiniStatCard(
                          label: 'أ/ وهدان',
                          value: '$wahdanCount حركة',
                          color: const Color(0xFFB45309),
                          isSelected: _userFilter == 'wahdan',
                          onTap: () => setState(() => _userFilter = _userFilter == 'wahdan' ? 'all' : 'wahdan'),
                        ),
                        if (nurseCount > 0)
                          _buildMiniStatCard(
                            label: 'التمريض / النظام',
                            value: '$nurseCount حركة',
                            color: const Color(0xFFEA580C),
                            isSelected: _userFilter == 'nurse',
                            onTap: () => setState(() => _userFilter = _userFilter == 'nurse' ? 'all' : 'nurse'),
                          ),
                        _buildMiniStatCard(
                          label: 'تحصيلات الفترة',
                          value: '${moneyFmt.format(periodCollections.round())} ج',
                          color: const Color(0xFF059669),
                          isSelected: false,
                          onTap: () => setState(() => _categoryFilter = _categoryFilter == 'payments' ? 'all' : 'payments'),
                        ),
                        _buildMiniStatCard(
                          label: 'مصروفات/صرف الفترة',
                          value: '${moneyFmt.format(periodExpenses.round())} ج',
                          color: const Color(0xFFDC2626),
                          isSelected: false,
                          onTap: () => setState(() => _categoryFilter = _categoryFilter == 'expenses' ? 'all' : 'expenses'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Category Filter + Search
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _buildCatChip('الكل', 'all'),
                                _buildCatChip('💵 تحصيلات', 'payments'),
                                _buildCatChip('💸 مصروفات وسلف', 'expenses'),
                                _buildCatChip('📅 ورديات وتبديل', 'shifts'),
                                _buildCatChip('👤 عملاء وحالات', 'clients'),
                                _buildCatChip('🩺 كوادر وتصنيف', 'caregivers'),
                                _buildCatChip('↩️ تراجعات', 'undo'),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 210,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: 'بحث باسم عميل/ممرض/مبلغ...',
                              hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
                              prefixIcon: const Icon(Icons.search_rounded, size: 17),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),

                    if (_bannerMsg != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: _bannerIsError ? Colors.red.shade50 : const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _bannerIsError ? Colors.red.shade300 : const Color(0xFF10B981),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _bannerIsError ? Icons.error_outline : Icons.check_circle_rounded,
                              size: 18,
                              color: _bannerIsError ? Colors.red.shade700 : const Color(0xFF059669),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _bannerMsg!,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: _bannerIsError ? Colors.red.shade900 : const Color(0xFF065F46),
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() => _bannerMsg = null),
                              child: const Icon(Icons.close, size: 16),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),

              // Timeline List
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.event_note_rounded, size: 54, color: Colors.grey.shade400),
                            const SizedBox(height: 10),
                            Text(
                              'لا توجد حركات مسجلة في «${_periodLabel()}» وفق الفلتر المختار',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) => _buildActionRow(provider, filtered[i]),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDatePill(String label, String key) {
    final active = _dateFilter == key;
    return InkWell(
      onTap: () => setState(() => _dateFilter = key),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? AppTheme.primary : const Color(0xFFCBD5E1)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            color: active ? Colors.white : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniStatCard({
    required String label,
    required String value,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSelected ? color : color.withValues(alpha: 0.35), width: isSelected ? 1.8 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white.withValues(alpha: 0.9) : Colors.blueGrey,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: isSelected ? Colors.white : color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCatChip(String label, String key) {
    final active = _categoryFilter == key;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: InkWell(
        onTap: () => setState(() => _categoryFilter = key),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF0F766E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: active ? const Color(0xFF0F766E) : const Color(0xFFCBD5E1)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: active ? Colors.white : const Color(0xFF334155),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionRow(AppProvider provider, AppNotificationModel notif) {
    final bucket = _classifyUserBucket(notif);
    final Color userColor = switch (bucket) {
      'shimaa' => const Color(0xFF0F766E),
      'zezo' => const Color(0xFF6D28D9),
      'wahdan' => const Color(0xFF0A2540),
      _ => const Color(0xFFEA580C),
    };

    final bool isReverted = notif.metadata?['reverted'] == true;
    final bool canUndo = provider.canRevertAction(notif);
    final localTs = notif.timestamp.toLocal();
    final timeStr = DateFormat('hh:mm a', 'ar').format(localTs);
    final dateStr = ArabicDateFmt.date.format(localTs);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isReverted ? const Color(0xFFFEFCE8) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isReverted
              ? Colors.amber.shade400
              : (notif.actionType == 'undo_action' ? Colors.indigo.shade300 : const Color(0xFFE2E8F0)),
          width: isReverted ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: userColor,
            child: Text(
              notif.userName.replaceFirst('أ/ ', '').isNotEmpty
                  ? notif.userName.replaceFirst('أ/ ', '').substring(0, 1)
                  : '؟',
              style: const TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: userColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        notif.userName,
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: userColor),
                      ),
                    ),
                    Text(
                      notif.title,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF0F172A),
                        decoration: isReverted ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    Text(
                      '🕒 $timeStr • $dateStr',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  notif.description,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isReverted ? const Color(0xFF64748B) : const Color(0xFF334155),
                    decoration: isReverted ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (isReverted) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '✅ تم الإلغاء والإعادة لأصله بواسطة ${notif.metadata?['revertedBy'] ?? 'أ/ وهدان'}',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.brown.shade900),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (canUndo)
            OutlinedButton.icon(
              onPressed: _reverting ? null : () => _confirmAndRevert(provider, notif),
              icon: const Icon(Icons.undo_rounded, size: 16),
              label: const Text(
                'إلغاء وإعادة لأصله',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
                side: BorderSide(color: Colors.red.shade300),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
            )
          else if (!isReverted && notif.actionType != 'undo_action')
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'سجل للعرض',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey),
              ),
            ),
        ],
      ),
    );
  }
}
