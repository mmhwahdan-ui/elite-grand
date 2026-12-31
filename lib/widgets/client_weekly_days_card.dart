import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../models/service_day_model.dart';
import '../providers/app_provider.dart';
import 'delete_service_day_dialog.dart';
import '../utils/arabic_date_format.dart';

/// شريط أيام الخدمة الأسبوعية داخل كارت العميل:
/// يعرض أيام الأسبوع (السبت → الجمعة) مع حالة كل يوم ويتيح إلغاء أي يوم غير منفّذ وسط الأسبوع بضغطة واحدة
class ClientWeeklyDaysCard extends StatefulWidget {
  final ClientModel client;

  const ClientWeeklyDaysCard({super.key, required this.client});

  @override
  State<ClientWeeklyDaysCard> createState() => _ClientWeeklyDaysCardState();
}

class _ClientWeeklyDaysCardState extends State<ClientWeeklyDaysCard> {
  int _weekOffset = 0; // 0 = الأسبوع الحالي، -1 = الأسبوع السابق، +1 = القادم

  /// بداية الأسبوع المصري (السبت)
  DateTime _startOfEgyptianWeek(DateTime ref) {
    final norm = DateTime(ref.year, ref.month, ref.day);
    // Dart weekday: Mon=1 .. Fri=5, Sat=6, Sun=7
    final daysSinceSaturday = (norm.weekday + 1) % 7;
    return norm.subtract(Duration(days: daysSinceSaturday));
  }

  static const _arabicDayNames = {
    DateTime.saturday: 'السبت',
    DateTime.sunday: 'الأحد',
    DateTime.monday: 'الإثنين',
    DateTime.tuesday: 'الثلاثاء',
    DateTime.wednesday: 'الأربعاء',
    DateTime.thursday: 'الخميس',
    DateTime.friday: 'الجمعة',
  };

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final client = widget.client;
    final canEdit = provider.canDistributeShifts ||
        provider.canEditClient ||
        provider.isManager ||
        provider.isAccountant ||
        provider.canEditAnyData;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = _startOfEgyptianWeek(today).add(Duration(days: _weekOffset * 7));
    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));
    final dateFmt = DateFormat('MM/dd');

    final effectiveDays = provider.getEffectiveClientServiceDays(client);
    String dateKey(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final Map<String, ServiceDayModel> effectiveByKey = {
      for (final d in effectiveDays) dateKey(d.date.toLocal()): d,
    };

    int activeThisWeek = 0;
    int cancelledThisWeek = 0;
    for (final d in weekDays) {
      final k = dateKey(d);
      final logged = provider.getLoggedDayForClientDate(client.id, d);
      if (logged != null && logged.shiftType == 'day_off') {
        cancelledThisWeek++;
      } else if (effectiveByKey.containsKey(k)) {
        activeThisWeek++;
      }
    }

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCCFBF1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.calendar_view_week_rounded, color: Color(0xFF0F766E), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'أيام الخدمة الأسبوعية',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                      ),
                      Text(
                        '${dateFmt.format(weekDays.first)} ← ${dateFmt.format(weekDays.last)} • منفّذ: $activeThisWeek يوم${cancelledThisWeek > 0 ? ' • ملغي: $cancelledThisWeek يوم' : ''} • اضغط على أي يوم لإلغائه أو تفعيله',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'الأسبوع السابق',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _weekOffset--),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                if (_weekOffset != 0)
                  TextButton(
                    onPressed: () => setState(() => _weekOffset = 0),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 28),
                    ),
                    child: const Text('الحالي', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900)),
                  ),
                IconButton(
                  tooltip: 'الأسبوع التالي',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _weekOffset++),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 520;
                final tiles = weekDays.map((d) {
                  final k = dateKey(d);
                  final logged = provider.getLoggedDayForClientDate(client.id, d);
                  final eff = effectiveByKey[k];
                  final isCancelled = logged != null && logged.shiftType == 'day_off';
                  final isActive = !isCancelled && eff != null;
                  final isToday = d.year == today.year && d.month == today.month && d.day == today.day;
                  final isFuture = d.isAfter(today);
                  final scheduledInFuture = isFuture && !isCancelled && client.status == 'active' && client.isActiveOnWeekday(d.weekday);

                  Color bg;
                  Color border;
                  Color statusColor;
                  String statusLabel;
                  if (isCancelled) {
                    bg = const Color(0xFFFEF2F2);
                    border = const Color(0xFFFCA5A5);
                    statusColor = const Color(0xFFB91C1C);
                    statusLabel = 'ملغي / إجازة';
                  } else if (isActive) {
                    bg = const Color(0xFFECFDF5);
                    border = const Color(0xFF34D399);
                    statusColor = const Color(0xFF047857);
                    statusLabel = '${eff.clientPrice.toStringAsFixed(0)} ج';
                  } else if (scheduledInFuture) {
                    bg = const Color(0xFFEFF6FF);
                    border = const Color(0xFF93C5FD);
                    statusColor = const Color(0xFF1D4ED8);
                    statusLabel = 'مجدول قادم';
                  } else {
                    bg = const Color(0xFFF8FAFC);
                    border = const Color(0xFFE2E8F0);
                    statusColor = const Color(0xFF64748B);
                    statusLabel = 'غير مجدول';
                  }

                  final nurseShort = isActive
                      ? eff.nurseName.trim().split(RegExp(r'\s+')).first
                      : '';

                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: !canEdit
                        ? null
                        : () => _onDayTap(
                              context: context,
                              provider: provider,
                              client: client,
                              date: d,
                              logged: logged,
                              effectiveDay: eff,
                              isCancelled: isCancelled,
                              scheduledInFuture: scheduledInFuture,
                            ),
                    child: Container(
                      width: isNarrow ? 94 : null,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isToday ? const Color(0xFF0F766E) : border,
                          width: isToday ? 2.0 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _arabicDayNames[d.weekday] ?? '',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: isToday ? const Color(0xFF0F766E) : const Color(0xFF1E293B),
                            ),
                          ),
                          Text(
                            dateFmt.format(d),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              statusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.w900, color: statusColor),
                            ),
                          ),
                          if (nurseShort.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              nurseShort,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                            ),
                          ],
                          if (canEdit && (isActive || isCancelled || scheduledInFuture)) ...[
                            const SizedBox(height: 3),
                            Icon(
                              isCancelled ? Icons.restore_rounded : Icons.cancel_outlined,
                              size: 14,
                              color: isCancelled ? const Color(0xFF0F766E) : const Color(0xFFDC2626),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList();

                if (isNarrow) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (int i = 0; i < tiles.length; i++) ...[
                          tiles[i],
                          if (i < tiles.length - 1) const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  );
                }

                return Row(
                  children: [
                    for (int i = 0; i < tiles.length; i++) ...[
                      Expanded(child: tiles[i]),
                      if (i < tiles.length - 1) const SizedBox(width: 6),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onDayTap({
    required BuildContext context,
    required AppProvider provider,
    required ClientModel client,
    required DateTime date,
    required ServiceDayModel? logged,
    required ServiceDayModel? effectiveDay,
    required bool isCancelled,
    required bool scheduledInFuture,
  }) async {
    final dateFmt = ArabicDateFmt.date;

    // Case 1: Already cancelled (day_off) -> offer 1-click restore!
    if (isCancelled && logged != null) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('إعادة تفعيل يوم الخدمة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
            content: Text(
              'يوم ${dateFmt.format(date)} ملغي حالياً (إجازة / غير منفّذ).\nهل تريد إعادة تفعيله ضمن أيام الخدمة المحسوبة للحالة «${client.name}»؟',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.restore_rounded, size: 17),
                label: const Text('إعادة التفعيل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
              ),
            ],
          ),
        ),
      );
      if (confirm == true) {
        await provider.deleteServiceDay(logged.id, markAsDayOff: false);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('تم إعادة تفعيل يوم ${dateFmt.format(date)} بنجاح', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              backgroundColor: const Color(0xFF047857),
            ),
          );
        }
      }
      return;
    }

    // Case 2: Active / served day -> open smart showDeleteServiceDayDialog (shows exact client & nurse refund!)
    if (effectiveDay != null) {
      final isExplicit = logged != null && logged.shiftType != 'day_off';
      final action = await showDeleteServiceDayDialog(
        context: context,
        provider: provider,
        client: client,
        date: date,
        clientPrice: effectiveDay.clientPrice,
        nursePrice: effectiveDay.nursePrice,
        nurseName: effectiveDay.nurseName,
        isExplicitManualRecord: isExplicit,
      );
      if (action == DeleteServiceDayAction.markDayOffRefund) {
        await provider.markClientDayOff(
          clientId: client.id,
          date: date,
          notes: 'إلغاء يوم خدمة من الجدول الأسبوعي للحالة',
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('تم إلغاء يوم ${dateFmt.format(date)} وتسوية الحساب لحظياً', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              backgroundColor: const Color(0xFFB91C1C),
            ),
          );
        }
      } else if (action == DeleteServiceDayAction.deleteWithoutClientRefund) {
        await provider.cancelServiceDayWithoutIncreasingClientBalance(
          clientId: client.id,
          date: date,
          notes: 'حذف يوم خدمة من الجدول الأسبوعي بدون زيادة رصيد العميل (وهدان)',
        );
      } else if (action == DeleteServiceDayAction.removeManualOverrideOnly && isExplicit) {
        await provider.deleteServiceDay(logged.id, markAsDayOff: false);
      }
      return;
    }

    // Case 3: Future scheduled day -> allow pre-marking as day_off (cancelled)
    if (scheduledInFuture) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('إلغاء يوم قادم (إجازة)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
            content: Text(
              'هل تريد تسجيل يوم ${dateFmt.format(date)} كـ «إجازة / غير منفّذ» مسبقاً لحالة «${client.name}» حتى لا يُحسب تلقائياً؟',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.cancel_outlined, size: 17),
                label: const Text('تسجيل إجازة / إلغاء اليوم', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
              ),
            ],
          ),
        ),
      );
      if (confirm == true) {
        await provider.recordServiceDay(
          clientId: client.id,
          date: date,
          nurseName: 'بدون خدمة (إجازة)',
          shiftType: 'day_off',
          clientPrice: 0,
          nursePrice: 0,
          notes: 'إلغاء يوم خدمة من الجدول الأسبوعي للحالة',
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('تم إلغاء يوم ${dateFmt.format(date)} كإجازة بنجاح', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              backgroundColor: const Color(0xFFB91C1C),
            ),
          );
        }
      }
    }
  }
}
