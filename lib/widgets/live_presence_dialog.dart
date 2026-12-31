import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../services/location_service.dart';
import '../services/whatsapp_service.dart';
import '../utils/arabic_date_format.dart';

class LivePresenceDialog extends StatefulWidget {
  const LivePresenceDialog({super.key});

  @override
  State<LivePresenceDialog> createState() => _LivePresenceDialogState();
}

class _LivePresenceDialogState extends State<LivePresenceDialog> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final allCaregivers = provider.caregivers.map((c) => provider.getEffectiveCaregiver(c)).toList();
    final onlineCaregivers = allCaregivers.where((c) => c.isOnline).toList();
    final timeFormat = DateFormat('hh:mm a', 'ar');
    final dateFormat = ArabicDateFmt.date;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Container(
          width: 720,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Header
              Container(
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0F1E36), Color(0xFF1E3A5F)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00D09C).withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF00D09C), width: 1.5),
                      ),
                      child: const Icon(Icons.wifi_tethering_rounded, color: Color(0xFF00D09C), size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'المتواجدون على النظام الآن وجلسات الدخول 👥',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00D09C).withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFF00D09C), width: 1),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(color: Color(0xFF00D09C), shape: BoxShape.circle),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${onlineCaregivers.length} متصل الآن',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF00D09C)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'متابعة فورية للممرضين المتواجدين بالبرنامج مع توثيق موقع الدخول بالأقمار الصناعية (GPS)',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Tab Bar
              Container(
                color: const Color(0xFFF8FAFC),
                child: TabBar(
                  controller: _tabController,
                  labelColor: const Color(0xFF0D9488),
                  unselectedLabelColor: const Color(0xFF64748B),
                  labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                  indicatorColor: const Color(0xFF0D9488),
                  indicatorWeight: 3,
                  tabs: [
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.circle, size: 10, color: Color(0xFF00D09C)),
                          const SizedBox(width: 6),
                          Text('المتواجدون أونلاين الآن (${onlineCaregivers.length})'),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.people_outline_rounded, size: 16),
                          const SizedBox(width: 6),
                          Text('جميع الكوادر ومواقع الدخول (${allCaregivers.length})'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Tab Views
              Flexible(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Online Caregivers
                    _buildCaregiverList(
                      caregivers: onlineCaregivers,
                      provider: provider,
                      timeFormat: timeFormat,
                      dateFormat: dateFormat,
                      emptyMessage: 'لا يوجد مقدمي خدمة متصلين بالنظام خلال آخر 15 دقيقة',
                      emptySubMessage: 'عند قيام أي ممرض بفتح حسابه من هاتفه سيظهر هنا فوراً بإحداثياته الحقيقية',
                    ),

                    // Tab 2: All Caregivers
                    _buildCaregiverList(
                      caregivers: allCaregivers,
                      provider: provider,
                      timeFormat: timeFormat,
                      dateFormat: dateFormat,
                      emptyMessage: 'لا يوجد كوادر مسجلة بالنظام',
                      emptySubMessage: '',
                    ),
                  ],
                ),
              ),

              // Bottom Actions
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        await provider.syncWithCloud();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم تحديث بيانات الجلسات الحية فوراً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              duration: Duration(seconds: 1),
                              backgroundColor: Color(0xFF0D9488),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.sync_rounded, size: 16, color: Color(0xFF0D9488)),
                      label: const Text('تحديث فوري للجلسات', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0D9488))),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F1E36),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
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

  Widget _buildCaregiverList({
    required List<CaregiverModel> caregivers,
    required AppProvider provider,
    required DateFormat timeFormat,
    required ArabicDateFmt dateFormat,
    required String emptyMessage,
    required String emptySubMessage,
  }) {
    if (caregivers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.grey.shade100, shape: BoxShape.circle),
                child: Icon(Icons.phonelink_off_rounded, size: 40, color: Colors.grey.shade400),
              ),
              const SizedBox(height: 14),
              Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              if (emptySubMessage.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  emptySubMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: caregivers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final cg = caregivers[index];
        final currentCase = provider.getCaregiverCurrentCase(cg.name);
        final isOnline = cg.isOnline;
        final hasLoginLoc = (cg.hasLoginLocation && cg.lastLoginLatitude != null && cg.lastLoginLatitude != 0.0) ||
            (cg.hasLocation && cg.lastLatitude != null && cg.lastLatitude != 0.0);
        final mapsUrl = cg.hasLoginLocation ? cg.loginLocationMapsUrl : cg.locationMapsUrl;
        final effectiveLat = cg.hasLoginLocation ? cg.lastLoginLatitude : cg.lastLatitude;
        final effectiveLng = cg.hasLoginLocation ? cg.lastLoginLongitude : cg.lastLongitude;
        final effectiveAcc = cg.hasLoginLocation ? cg.lastLoginAccuracy : cg.lastLocationAccuracy;
        final effectiveLoginTime = cg.hasLoginLocation ? (cg.lastLoginAt ?? cg.lastLocationUpdate) : (cg.lastLocationUpdate ?? cg.lastLoginAt);

        String presenceDurationText = 'غير متصل';
        if (cg.lastSeenOnline != null) {
          final diff = DateTime.now().difference(cg.lastSeenOnline!);
          if (diff.inMinutes < 2) {
            presenceDurationText = 'نشط الآن 🟢';
          } else if (diff.inMinutes < 60) {
            presenceDurationText = 'نشط منذ ${diff.inMinutes} دقيقة';
          } else if (diff.inHours < 24) {
            presenceDurationText = 'نشط منذ ${diff.inHours} ساعة';
          } else {
            presenceDurationText = 'آخر ظهور: ${dateFormat.format(cg.lastSeenOnline!)}';
          }
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isOnline ? const Color(0xFF00D09C).withValues(alpha: 0.6) : const Color(0xFFE2E8F0),
              width: isOnline ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: isOnline ? const Color(0xFF00D09C).withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Row: Avatar, Name, Code, Presence Tag
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: isOnline ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                        child: Icon(
                          Icons.person_rounded,
                          color: isOnline ? const Color(0xFF16A34A) : const Color(0xFF64748B),
                          size: 24,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: isOnline ? const Color(0xFF00D09C) : Colors.grey.shade400,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                cg.name,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2FF),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFC7D2FE)),
                              ),
                              child: Text(
                                cg.code,
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF4338CA)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          currentCase != null ? 'مسكن حالياً مع: $currentCase 🏥' : 'الهاتف: ${cg.phone}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            color: currentCase != null ? const Color(0xFF0F766E) : const Color(0xFF64748B),
                            fontWeight: currentCase != null ? FontWeight.bold : FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Online status pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isOnline ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isOnline ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1),
                      ),
                    ),
                    child: Text(
                      presenceDurationText,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isOnline ? const Color(0xFF15803D) : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 10),

              // Location and Login details row
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: hasLoginLoc ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      hasLoginLoc ? Icons.my_location_rounded : Icons.location_off_outlined,
                      size: 15,
                      color: hasLoginLoc ? const Color(0xFF16A34A) : const Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasLoginLoc
                              ? 'موقع الدخول: ${effectiveLat!.toStringAsFixed(4)}, ${effectiveLng!.toStringAsFixed(4)}${effectiveAcc != null ? " (±${effectiveAcc.toStringAsFixed(0)}م)" : ""}'
                              : 'لم يتم رصد إحداثيات GPS لتسجيل الدخول بعد',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: hasLoginLoc ? const Color(0xFF14532D) : const Color(0xFF92400E),
                          ),
                        ),
                        if (effectiveLoginTime != null)
                          Text(
                            'توقيت الدخول: ${dateFormat.format(effectiveLoginTime)} الساعة ${timeFormat.format(effectiveLoginTime)}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                          ),
                      ],
                    ),
                  ),

                  // Open Map Button
                  if (hasLoginLoc && mapsUrl != null) ...[
                    ElevatedButton.icon(
                      onPressed: () => LocationService.openMapUrl(mapsUrl),
                      icon: const Icon(Icons.map, size: 13),
                      label: const Text(
                        'موقع الدخول 🗺️',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],

                  // WhatsApp message button
                  if (cg.phone.isNotEmpty)
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF25D366).withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.chat_bubble_rounded, size: 15, color: Color(0xFF15803D)),
                      ),
                      tooltip: 'مراسلة عبر واتساب',
                      onPressed: () => WhatsAppService.openChat(
                        context: context,
                        phone: cg.phone,
                        message: 'السلام عليكم يا ${cg.name}، بخصوص تسجيل الدخول والتكليفات بنظام إيليت.',
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
