import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../services/sms_launcher_stub.dart'
    if (dart.library.js_interop) '../services/sms_launcher_web.dart';
import '../models/caregiver_model.dart';
import '../models/case_offer_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/add_edit_case_offer_dialog.dart';
import '../widgets/finalize_case_dialog.dart';
import '../widgets/draggable_floating_button.dart';
import 'team_chat_screen.dart';
import '../utils/arabic_date_format.dart';

class CaseOffersScreen extends StatefulWidget {
  const CaseOffersScreen({super.key});

  @override
  State<CaseOffersScreen> createState() => _CaseOffersScreenState();
}

class _CaseOffersScreenState extends State<CaseOffersScreen> {
  String _searchQuery = '';
  String _filterStatus = 'all'; // 'all', 'open', 'assigned', 'closed'

  void _makePhoneCall(String phone) {
    launchPhoneCallUri(phone);
  }

  void _showAddEditDialog([CaseOfferModel? offer]) {
    showDialog(
      context: context,
      builder: (_) => AddEditCaseOfferDialog(offer: offer),
    );
  }

  void _showFinalizeDialog(CaseOfferModel offer) {
    showDialog(
      context: context,
      builder: (_) => FinalizeCaseDialog(offer: offer),
    );
  }

  void _showOffersBlockManagerDialog(BuildContext context) {
    String searchQ = '';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final provider = context.watch<AppProvider>();
          final allPool = provider.caregivers
              .where((c) => !c.isBlocked && !c.isBlockedOffice)
              .toList();
          final blockedNow = allPool
              .where((c) => provider.isCaregiverBlockedFromOffers(c))
              .toList();
          final q = searchQ.trim().toLowerCase();
          final displayed = (q.isEmpty ? blockedNow : allPool.where((c) =>
              c.name.toLowerCase().contains(q) ||
              c.code.toLowerCase().contains(q) ||
              c.phone.contains(q)).toList())
            ..sort((a, b) {
              final ab = provider.isCaregiverBlockedFromOffers(a);
              final bb = provider.isCaregiverBlockedFromOffers(b);
              if (ab != bb) return ab ? -1 : 1;
              return a.name.compareTo(b.name);
            });

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 660,
                  maxHeight: MediaQuery.of(context).size.height * 0.85,
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      decoration: const BoxDecoration(
                        color: Color(0xFF9A3412),
                        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_off_rounded, color: Colors.white, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'المحظورون من الفرص الجديدة (${blockedNow.length} كادر)',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                                const Text(
                                  'الكوادر العاملة في حالات نشطة تُحجب عن الفرص تلقائياً لمنع الطمع — يمكنك فتحها أو غلقها لأي كادر هنا',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Color(0xFFFFEDD5), fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: TextField(
                        onChanged: (v) => setDlgState(() => searchQ = v),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: 'ابحث بأي اسم أو كود لفتح أو غلق الفرص الجديدة له...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    Expanded(
                      child: displayed.isEmpty
                          ? const Center(
                              child: Text(
                                'لا يوجد كوادر محظورون من الفرص الجديدة حالياً',
                                style: TextStyle(fontFamily: 'Cairo', color: Colors.blueGrey, fontWeight: FontWeight.bold),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              itemCount: displayed.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 6),
                              itemBuilder: (context, index) {
                                final cg = displayed[index];
                                final isBlocked = provider.isCaregiverBlockedFromOffers(cg);
                                final reason = provider.getCaregiverOffersBlockReason(cg);
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isBlocked ? const Color(0xFFFFF7ED) : const Color(0xFFF0FDF4),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isBlocked ? const Color(0xFFFB923C) : const Color(0xFF86EFAC),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isBlocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                                        size: 20,
                                        color: isBlocked ? const Color(0xFFC2410C) : const Color(0xFF15803D),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${cg.name} (${cg.code})',
                                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                                            ),
                                            Text(
                                              reason,
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: isBlocked ? const Color(0xFF9A3412) : const Color(0xFF166534),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        onPressed: () async {
                                          // Toggle: if currently blocked -> force unlock (true); if currently open -> force block (false)
                                          await provider.setCaregiverOffersAccess(cg.id, isBlocked ? true : false);
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: isBlocked ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                          minimumSize: const Size(0, 34),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                        child: Text(
                                          isBlocked ? 'فتح الفرص' : 'غلق الفرص',
                                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _confirmDelete(BuildContext context, CaseOfferModel offer) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('حذف الحالة من الجروب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          content: Text('هل أنت متأكد من حذف حالة: ${offer.title} (${offer.code})؟', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await context.read<AppProvider>().deleteCaseOffer(offer.id);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم حذف الحالة بنجاح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)), backgroundColor: Colors.red),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حذف', style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final allOffers = provider.caseOffers;
    final currentUser = provider.currentUser;

    final isManager = currentUser?.roleType == 'manager' || currentUser?.username == 'wahdan';
    final isShimaa = currentUser?.roleType == 'followup' || currentUser?.username == 'shimaa';
    final isZezo = currentUser?.roleType == 'accountant' || currentUser?.username == 'zezo';

    // Filter
    final filtered = allOffers.where((o) {
      if (_filterStatus == 'open' && !o.isOpen) return false;
      if (_filterStatus == 'assigned' && !o.isAssigned) return false;
      if (_filterStatus == 'closed' && o.status != 'closed') return false;

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final match = o.title.toLowerCase().contains(q) ||
            o.code.toLowerCase().contains(q) ||
            o.area.toLowerCase().contains(q) ||
            o.city.toLowerCase().contains(q) ||
            o.patientDescription.toLowerCase().contains(q) ||
            o.clientName.toLowerCase().contains(q) ||
            o.clientPhone.contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    final openCount = allOffers.where((o) => o.isOpen).length;
    final assignedCount = allOffers.where((o) => o.isAssigned).length;
    final totalApplicants = allOffers.fold<int>(0, (sum, o) => sum + o.applicants.length);
    final blockedFromOffersList = provider.caregivers
        .where((c) => !c.isBlocked && !c.isBlockedOffice && provider.isCaregiverBlockedFromOffers(c))
        .toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          titleSpacing: 10,
          title: const Row(
            children: [
              Icon(Icons.campaign_rounded, color: AppTheme.accentBright, size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('جروب الحالات والفرص الجديدة 📢', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.bold)),
                    Text('عرض الحالات ومتابعة تقديم التمريض وإتمام زيزو', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Color(0xFFE2E8F0), fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            // Chat shortcut
            IconButton(
              icon: const Icon(Icons.chat_outlined, color: Colors.white),
              tooltip: 'فتح شات الشركة',
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const TeamChatScreen()));
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: DraggableFabOverlay(
          showButton: isShimaa || isManager,
          storageKey: 'case_offers',
          onPressed: () => _showAddEditDialog(),
          backgroundColor: AppTheme.primary,
          icon: Icons.add,
          label: 'نشر حالة جديدة 📢',
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    // Top KPI Summary Cards
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildKpiCard('حالات متاحة للتقديم', '$openCount', Colors.teal, Icons.campaign),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildKpiCard('طلبات متقدمي التمريض', '$totalApplicants', Colors.blue, Icons.people),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildKpiCard('تم تسكينها بنجاح', '$assignedCount', Colors.green, Icons.check_circle_outline),
                          ),
                        ],
                      ),
                    ),

                    // Blocked From New Offers Management Banner (Active-Case Caregivers + Manual Overrides)
                    if (isManager || isShimaa || isZezo)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFF7ED),
                          border: Border(
                            top: BorderSide(color: Color(0xFFFED7AA)),
                            bottom: BorderSide(color: Color(0xFFFED7AA)),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.notifications_off_rounded, color: Color(0xFFC2410C), size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'المحظورون من الفرص الجديدة حالياً: ${blockedFromOffersList.length} كادر (العاملون بحالات نشطة محجوبون تلقائياً)',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF9A3412)),
                                  ),
                                  if (blockedFromOffersList.isNotEmpty)
                                    Text(
                                      blockedFromOffersList.map((c) => c.name.split(' ').take(2).join(' ')).join(' • '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFC2410C)),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              onPressed: () => _showOffersBlockManagerDialog(context),
                              icon: const Icon(Icons.tune_rounded, size: 15),
                              label: const Text('فتح / غلق الفرص', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFC2410C),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                minimumSize: const Size(0, 32),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Search and Status Filter Bar
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: Column(
                        children: [
                          TextField(
                            decoration: InputDecoration(
                              hintText: 'بحث بكود الحالة، المنطقة، الوصف، اسم العميل...',
                              hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                              prefixIcon: const Icon(Icons.search, size: 20),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              filled: true,
                              fillColor: const Color(0xFFF1F5F9),
                            ),
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                          ),
                          const SizedBox(height: 8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _buildFilterChip('الكل (${allOffers.length})', 'all'),
                                const SizedBox(width: 6),
                                _buildFilterChip('متاح للتقديم ($openCount)', 'open'),
                                const SizedBox(width: 6),
                                _buildFilterChip('تم التسكين ($assignedCount)', 'assigned'),
                                const SizedBox(width: 6),
                                _buildFilterChip('مغلق', 'closed'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Full-height scrollable list of Cases
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.campaign_outlined, size: 64, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          const Text('لا توجد حالات مسجلة حالياً تطابق البحث', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          if (isShimaa || isManager)
                            ElevatedButton.icon(
                              onPressed: () => _showAddEditDialog(),
                              icon: const Icon(Icons.add),
                              label: const Text('نشر أول حالة للتمريض الآن 📢', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) {
                        final offer = filtered[idx];
                        return _buildCaseCard(context, offer, isManager, isShimaa, isZezo);
                      },
                      childCount: filtered.length,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiCard(String title, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(value, style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16, color: color)),
                ),
                Text(title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, color: Color(0xFF1E293B), fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _filterStatus == value;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: isSelected ? FontWeight.bold : FontWeight.bold)),
      selected: isSelected,
      selectedColor: AppTheme.primary.withOpacity(0.15),
      labelStyle: TextStyle(color: isSelected ? AppTheme.primary : Colors.black87, fontWeight: FontWeight.bold),
      onSelected: (_) => setState(() => _filterStatus = value),
    );
  }

  Widget _buildCaseCard(BuildContext context, CaseOfferModel offer, bool isManager, bool isShimaa, bool isZezo) {
    Color statusColor;
    if (offer.isAssigned) {
      statusColor = Colors.green;
    } else if (offer.isOpen) {
      statusColor = Colors.teal;
    } else {
      statusColor = Colors.grey;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Row: Code, Title, Status badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    offer.code,
                    style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    offer.title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, fontFamily: 'Cairo'),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: statusColor.withOpacity(0.5)),
                  ),
                  child: Text(
                    offer.statusArabic,
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'Cairo'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Location, Shift & Nurse Price
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.place, size: 16, color: Colors.redAccent),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${offer.city} - ${offer.area}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(4)),
                    child: Text(
                      offer.shiftTypeArabic,
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.blue.shade800, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.teal.shade300)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.payments, size: 14, color: Colors.teal),
                        const SizedBox(width: 4),
                        Text(
                          '${offer.nurseDailyPrice.toStringAsFixed(0)} ج.م',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal.shade900),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Patient Medical Description
            Text(
              '📋 تفاصيل الحالة: ${offer.patientDescription}',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.grey.shade800, fontWeight: FontWeight.bold),
            ),
            if (offer.requirements.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '⚡ المتطلبات: ${offer.requirements}',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold),
              ),
            ],
            const SizedBox(height: 10),

            // Management Confidential Box (Client phone, Zezo direct call, client price)
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.shield_outlined, size: 16, color: Colors.amber),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'بيانات العميل للإدارة: ${offer.clientName.isNotEmpty ? offer.clientName : "لم يحدد"} (${offer.clientPhone.isNotEmpty ? offer.clientPhone : "بدون هاتف"})',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.brown.shade900),
                        ),
                        if (offer.clientDailyPrice > 0)
                          Text(
                            'سعر العميل: ${offer.clientDailyPrice.toStringAsFixed(0)} ج | هامش الربح اليومي المتوقع: ${(offer.clientDailyPrice - offer.nurseDailyPrice).toStringAsFixed(0)} ج',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.brown.shade700, fontWeight: FontWeight.bold),
                          ),
                      ],
                    ),
                  ),
                  if (offer.clientPhone.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.phone, color: Colors.green, size: 20),
                      tooltip: 'اتصال هاتفي بالعميل',
                      onPressed: () => _makePhoneCall(offer.clientPhone),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Applicants Section
            if (offer.applicants.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.teal.shade100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.people_outline, size: 16, color: Colors.teal),
                        const SizedBox(width: 6),
                        Text(
                          'المتقدمين من طاقم التمريض (${offer.applicants.length}):',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal.shade900),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: offer.applicants.map((app) {
                        return ActionChip(
                          avatar: const Icon(Icons.person, size: 14, color: Colors.teal),
                          label: Text('${app.caregiverName} ${app.caregiverCode.isNotEmpty ? "(${app.caregiverCode})" : ""}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          backgroundColor: Colors.white,
                          side: BorderSide(color: Colors.teal.shade200),
                          tooltip: 'فتح شات خاص مع الممرض',
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TeamChatScreen(initialRecipientId: app.nurseUserId),
                              ),
                            );
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Assigned Badge if assigned
            if (offer.isAssigned && offer.assignedCaregiverName != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified, color: Colors.green, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'تم تسكين الحالة للممرض: ${offer.assignedCaregiverName} بنجاح ✅',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Footer Actions (Responsive on mobile without clipping)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'نشرت بواسطة: ${offer.postedByUserName} • ${ArabicDateFmt.date.format(offer.createdAt)}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isManager || isShimaa) ...[
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 19, color: Colors.blueGrey),
                        tooltip: 'تعديل',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _showAddEditDialog(offer),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 19, color: Colors.redAccent),
                        tooltip: 'حذف',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _confirmDelete(context, offer),
                      ),
                    ],
                  ],
                ),
                if (!offer.isAssigned) ...[
                  const SizedBox(height: 6),
                  ElevatedButton.icon(
                    onPressed: () => _showFinalizeDialog(offer),
                    icon: const Icon(Icons.phone_in_talk, size: 16),
                    label: const Text('إتمام الحالة وتسكين الممرض 📞', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
