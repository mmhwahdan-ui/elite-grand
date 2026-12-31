import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/add_edit_caregiver_dialog.dart';
import '../widgets/caregiver_classification_dialog.dart';
import '../widgets/caregiver_detail_dialog.dart';
import '../widgets/nurse_account_dialog.dart';
import '../widgets/management_instructions_dialog.dart';
import '../widgets/whatsapp_case_dispatch_dialog.dart';
import '../widgets/draggable_floating_button.dart';
import '../services/location_service.dart';
import '../services/whatsapp_service.dart';
import '../services/pdf_print_service.dart';
import '../services/export_service.dart';
import '../services/sms_service.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'nurse_portal_screen.dart';
import '../utils/arabic_date_format.dart';

class CaregiversScreen extends StatefulWidget {
  const CaregiversScreen({super.key});

  @override
  State<CaregiversScreen> createState() => _CaregiversScreenState();
}

class _CaregiversScreenState extends State<CaregiversScreen> {
  final TextEditingController _searchController = TextEditingController();
  // Section mode: 'active_pool' (الكوادر), 'blocked' (البلوك العام), 'blocked_offices' (مكاتب محظورة)
  String _sectionMode = 'active_pool';
  // Multi-level cascading smart filters (combinable together!)
  String _genderFilter = 'all'; // 'all' | 'female' | 'male'
  String _specialtyFilter = 'all'; // 'all' | 'priv_nurse' | 'gov_nurse' | 'sitter' | 'other'
  String _shiftFilter = 'all'; // 'all' | '12h' | '24h' | 'quick_visits'
  String _smokerFilter = 'all'; // 'all' | 'non_smoker' | 'smoker'
  String _recommendFilter = 'all'; // 'all' | 'recommended' | 'not_recommended'
  String _availabilityFilter = 'all'; // 'all' | 'available' | 'working'
  String _workTagFilter = 'all'; // 'all' | 'roster' | 'relief' | 'self_reg'
  bool _filtersExpanded = true;
  bool? _compactViewOverride; // null = auto (compact on mobile, detailed on desktop)

  bool get _hasAnySubFilter =>
      _genderFilter != 'all' ||
      _specialtyFilter != 'all' ||
      _shiftFilter != 'all' ||
      _smokerFilter != 'all' ||
      _recommendFilter != 'all' ||
      _availabilityFilter != 'all' ||
      _workTagFilter != 'all' ||
      _searchController.text.trim().isNotEmpty;

  void _resetAllSubFilters() {
    setState(() {
      _genderFilter = 'all';
      _specialtyFilter = 'all';
      _shiftFilter = 'all';
      _smokerFilter = 'all';
      _recommendFilter = 'all';
      _availabilityFilter = 'all';
      _workTagFilter = 'all';
      _searchController.clear();
    });
  }

  String _buildActiveFilterSummary() {
    final parts = <String>[];
    if (_genderFilter == 'female') parts.add('بنات');
    if (_genderFilter == 'male') parts.add('ولاد');
    if (_specialtyFilter == 'priv_nurse') parts.add('تمريض خاص');
    if (_specialtyFilter == 'gov_nurse') parts.add('تمريض حكومي');
    if (_specialtyFilter == 'sitter') parts.add('جليس / جليسة');
    if (_specialtyFilter == 'other') parts.add('أخرى');
    if (_shiftFilter == '12h') parts.add('شفت 12 ساعة');
    if (_shiftFilter == '24h') parts.add('إقامة 24 ساعة');
    if (_shiftFilter == 'quick_visits') parts.add('زيارات سريعة');
    if (_smokerFilter == 'non_smoker') parts.add('غير مدخن');
    if (_smokerFilter == 'smoker') parts.add('مدخن');
    if (_recommendFilter == 'recommended') parts.add('مرشح');
    if (_recommendFilter == 'new_caregiver') parts.add('مقدم خدمة جديد');
    if (_recommendFilter == 'not_recommended') parts.add('غير مرشح');
    if (_availabilityFilter == 'available') parts.add('متاحين');
    if (_availabilityFilter == 'working') parts.add('يعملون الآن');
    if (_workTagFilter == 'roster') parts.add('روستر');
    if (_workTagFilter == 'relief') parts.add('سد إجازة');
    if (_workTagFilter == 'self_reg') parts.add('تسجيل ذاتي');
    return parts.join(' ← ');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesSearch(CaregiverModel c, String searchQuery, String? currentCase) {
    if (searchQuery.isEmpty) return true;
    final normQueryPhone = CaregiverModel.normalizeEgyptianPhone(searchQuery);
    final matchName = c.name.toLowerCase().contains(searchQuery);
    final matchCode = c.code.toLowerCase().contains(searchQuery);
    final matchPhone = c.phone.contains(searchQuery) ||
        (normQueryPhone.length >= 6 && c.phone.contains(normQueryPhone));
    final matchNationalId = c.nationalId.contains(searchQuery);
    final matchArea = c.residenceArea.toLowerCase().contains(searchQuery) || c.address.toLowerCase().contains(searchQuery);
    final matchQual = c.qualification.toLowerCase().contains(searchQuery) ||
        c.workSystem.toLowerCase().contains(searchQuery) ||
        c.educationLevel.toLowerCase().contains(searchQuery);
    final matchBlock = (c.blockReason ?? '').toLowerCase().contains(searchQuery);
    final matchNotes = (c.notes ?? '').toLowerCase().contains(searchQuery) ||
        (c.recommendationNote ?? '').toLowerCase().contains(searchQuery);
    final matchCase = (currentCase ?? '').toLowerCase().contains(searchQuery);
    return matchName || matchCode || matchPhone || matchNationalId || matchArea || matchQual || matchBlock || matchNotes || matchCase;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final canManage = provider.canManageCaregivers;
    final isZezo = provider.currentUser?.username == 'zezo';
    final canDispatchWhatsApp = canManage || isZezo || provider.isAdmin;
    final caregivers = provider.caregivers;
    final searchQuery = _searchController.text.trim().toLowerCase();

    // Base partitions
    final nonOfficeCaregivers = caregivers.where((c) => !c.isBlockedOffice).toList();
    final activePool = nonOfficeCaregivers.where((c) => !c.isBlocked).toList();
    final blockedList = nonOfficeCaregivers.where((c) => c.isBlocked).toList();
    final blockedOfficesList = caregivers.where((c) => c.isBlockedOffice).toList();

    // Global KPI stats
    final totalCount = nonOfficeCaregivers.length;
    final workingCount = activePool
        .where((c) => c.isCurrentlyWorking || provider.getCaregiverCurrentCase(c.name) != null)
        .length;
    final availableCount = activePool.length - workingCount;
    final blockedCount = blockedList.length;
    final blockedOfficesCount = blockedOfficesList.length;

    // Cascading Level 1: Gender (computed on activePool)
    final femaleCount = activePool.where((c) => c.isFemale).length;
    final maleCount = activePool.where((c) => c.isMale).length;
    final afterGender = activePool.where((c) {
      if (_genderFilter == 'female') return c.isFemale;
      if (_genderFilter == 'male') return c.isMale;
      return true;
    }).toList();

    // Cascading Level 2: Specialty (computed inside selected gender)
    final privNurseCount = afterGender.where((c) => c.specialtyCategory == 'priv_nurse').length;
    final govNurseCount = afterGender.where((c) => c.specialtyCategory == 'gov_nurse').length;
    final sitterCount = afterGender.where((c) => c.specialtyCategory == 'sitter').length;
    final otherSpecCount = afterGender.where((c) => c.specialtyCategory == 'other').length;
    final afterSpecialty = afterGender.where((c) {
      if (_specialtyFilter == 'all') return true;
      return c.specialtyCategory == _specialtyFilter;
    }).toList();

    // Cascading Level 3: Shift system (computed inside selected gender + specialty)
    final shift12Count = afterSpecialty.where((c) => c.supports12h).length;
    final shift24Count = afterSpecialty.where((c) => c.supports24h).length;
    final quickVisitsCount = afterSpecialty.where((c) => c.effectiveAcceptsQuickVisits).length;
    final afterShift = afterSpecialty.where((c) {
      if (_shiftFilter == '12h') return c.supports12h;
      if (_shiftFilter == '24h') return c.supports24h;
      if (_shiftFilter == 'quick_visits') return c.effectiveAcceptsQuickVisits;
      return true;
    }).toList();

    // Cascading Level 4: Smoking + Recommendation + Availability + Work tags (computed inside Levels 1-3)
    final nonSmokerCount = afterShift.where((c) => !c.isSmoker).length;
    final smokerCount = afterShift.where((c) => c.isSmoker).length;
    final afterSmoker = afterShift.where((c) {
      if (_smokerFilter == 'non_smoker') return !c.isSmoker;
      if (_smokerFilter == 'smoker') return c.isSmoker;
      return true;
    }).toList();

    final recommendedCount = afterSmoker.where((c) => c.isRecommended && !c.isNotRecommended).length;
    final newCaregiverCount = afterSmoker.where((c) => !c.isRecommended && !c.isNotRecommended).length;
    final notRecommendedCount = afterSmoker.where((c) => c.isNotRecommended).length;
    final availInSliceCount = afterSmoker
        .where((c) => !(c.isCurrentlyWorking || provider.getCaregiverCurrentCase(c.name) != null))
        .length;
    final workingInSliceCount = afterSmoker.length - availInSliceCount;
    final rosterCount = afterSmoker
        .where((c) => '${c.workSystem} ${c.qualification} ${c.notes ?? ''}'.contains('روستر'))
        .length;
    final reliefCount = afterSmoker.where((c) {
      final ws = '${c.workSystem} ${c.notes ?? ''}';
      return ws.contains('سد') || ws.contains('اجاز') || ws.contains('إجاز') || ws.contains('دروب');
    }).length;
    final selfRegCount = afterSmoker.where((c) => c.createdBy == 'self_registration').length;

    // Final filtered list according to section mode
    final List<CaregiverModel> filtered;
    if (_sectionMode == 'blocked') {
      filtered = blockedList.where((c) => _matchesSearch(c, searchQuery, null)).toList();
    } else if (_sectionMode == 'blocked_offices') {
      filtered = blockedOfficesList.where((c) => _matchesSearch(c, searchQuery, null)).toList();
    } else {
      filtered = afterSmoker.where((c) {
        final currentCase = provider.getCaregiverCurrentCase(c.name);
        final isWorking = c.isCurrentlyWorking || currentCase != null;
        if (_recommendFilter == 'recommended' && (!c.isRecommended || c.isNotRecommended)) return false;
        if (_recommendFilter == 'new_caregiver' && (c.isRecommended || c.isNotRecommended)) return false;
        if (_recommendFilter == 'not_recommended' && !c.isNotRecommended) return false;
        if (_availabilityFilter == 'available' && isWorking) return false;
        if (_availabilityFilter == 'working' && !isWorking) return false;
        if (_workTagFilter == 'roster') {
          if (!'${c.workSystem} ${c.qualification} ${c.notes ?? ''}'.contains('روستر')) return false;
        } else if (_workTagFilter == 'relief') {
          final ws = '${c.workSystem} ${c.notes ?? ''}';
          if (!(ws.contains('سد') || ws.contains('اجاز') || ws.contains('إجاز') || ws.contains('دروب'))) return false;
        } else if (_workTagFilter == 'self_reg') {
          if (c.createdBy != 'self_registration') return false;
        }
        return _matchesSearch(c, searchQuery, currentCase);
      }).toList();
    }

    final isMobile = MediaQuery.of(context).size.width < 700;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          titleSpacing: isMobile ? 8 : 16,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.badge_rounded, color: AppTheme.accentBright, size: 19),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isMobile ? 'سجل مقدمي الخدمة' : 'قاعدة بيانات وسجل مقدمي الخدمة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: isMobile ? 14 : 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                    ),
                    if (!isMobile)
                      const Text(
                        'ملفات الكوادر التمريضية، الشفتات، الحالات القائمة والتقييمات',
                        style: TextStyle(fontSize: 10, color: Color(0xFFE2E8F0), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (isMobile) ...[
              IconButton(
                onPressed: () => _showSelfRegistrationShareDialog(context),
                icon: const Icon(Icons.campaign_rounded, color: Colors.amber, size: 22),
                tooltip: 'رابط التسجيل والإعلان 📢',
              ),
              IconButton(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const ManagementInstructionsDialog(isCaregiverView: false),
                  );
                },
                icon: const Icon(Icons.gavel_rounded, color: Colors.white, size: 20),
                tooltip: 'لوحة تعليمات الإدارة 📋',
              ),
            ] else ...[
              OutlinedButton.icon(
                onPressed: () => _showSelfRegistrationShareDialog(context),
                icon: const Icon(Icons.campaign_rounded, size: 16, color: Colors.amber),
                label: const Text('رابط التسجيل والإعلان 📢', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.amber, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.amber),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const ManagementInstructionsDialog(isCaregiverView: false),
                  );
                },
                icon: const Icon(Icons.gavel_rounded, size: 16, color: Colors.white),
                label: const Text('لوحة تعليمات الإدارة 📋', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white54),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
              ),
              const SizedBox(width: 8),
              if (canManage && !isZezo)
                ElevatedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const AddEditCaregiverDialog(),
                    );
                  },
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('إضافة مقدم خدمة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentBright,
                    foregroundColor: const Color(0xFF0F172A),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
              const SizedBox(width: 12),
            ],
          ],
        ),
        body: DraggableFabOverlay(
          showButton: isMobile && canManage && !isZezo,
          storageKey: 'caregivers',
          onPressed: () {
            showDialog(
              context: context,
              builder: (_) => const AddEditCaregiverDialog(),
            );
          },
          backgroundColor: AppTheme.primary,
          icon: Icons.add,
          label: 'إضافة مقدم خدمة جديد',
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    // Zezo View-Only Notice Banner
                    if (isZezo) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        color: Colors.amber.shade100,
                        child: const Row(
                          children: [
                            Icon(Icons.visibility, color: Color(0xFFB45309), size: 20),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'وضع الاطلاع فقط: مرحباً أ/ زيزو، مصرح لك بالاطلاع الكامل والبحث في سجلات مقدمي الخدمة. التعديل والإضافة متاح لمدير الشركة وهدان ومديرة المتابعة شيماء.',
                                style: TextStyle(fontSize: 12, fontFamily: 'Cairo', color: Color(0xFF78350F), fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (provider.uncodedNurseNames.isNotEmpty) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          border: Border(bottom: BorderSide(color: Colors.amber.shade300)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.badge_outlined, color: Colors.amber.shade900, size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'يوجد ${provider.uncodedNurseNames.length} مقدمين خدمة مسجلين بالحالات ولم يتم تكويدهم بعد: ${provider.uncodedNurseNames.join('، ')}',
                                style: TextStyle(fontSize: 11.5, fontFamily: 'Cairo', color: Colors.amber.shade900, fontWeight: FontWeight.bold),
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: () {
                                final first = provider.uncodedNurseNames.first;
                                showDialog(
                                  context: context,
                                  builder: (_) => AddEditCaregiverDialog(
                                    initialName: first,
                                    initialClientName: provider.getCaregiverCurrentCase(first),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.add, size: 14),
                              label: const Text('تكويد الآن ✍️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber.shade800,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                minimumSize: const Size(0, 32),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Top Quick Statistics Bar (scrolls away smoothly as you browse!)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      color: Colors.white,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildStatCard(
                              title: 'إجمالي مقدمي الخدمة',
                              count: totalCount,
                              icon: Icons.people_alt,
                              color: AppTheme.primary,
                              isSelected: _sectionMode == 'active_pool' && _availabilityFilter == 'all',
                              onTap: () => setState(() {
                                _sectionMode = 'active_pool';
                                _availabilityFilter = 'all';
                              }),
                            ),
                            const SizedBox(width: 8),
                            _buildStatCard(
                              title: 'يعملون بحالات الآن',
                              count: workingCount,
                              icon: Icons.check_circle_outline,
                              color: Colors.green,
                              isSelected: _sectionMode == 'active_pool' && _availabilityFilter == 'working',
                              onTap: () => setState(() {
                                _sectionMode = 'active_pool';
                                _availabilityFilter = 'working';
                              }),
                            ),
                            const SizedBox(width: 8),
                            _buildStatCard(
                              title: 'متاحين للتشغيل',
                              count: availableCount,
                              icon: Icons.event_available,
                              color: Colors.blue,
                              isSelected: _sectionMode == 'active_pool' && _availabilityFilter == 'available',
                              onTap: () => setState(() {
                                _sectionMode = 'active_pool';
                                _availabilityFilter = 'available';
                              }),
                            ),
                            const SizedBox(width: 8),
                            _buildStatCard(
                              title: 'محظورين بمشاكل',
                              count: blockedCount,
                              icon: Icons.block,
                              color: Colors.red,
                              isSelected: _sectionMode == 'blocked',
                              onTap: () => setState(() => _sectionMode = 'blocked'),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Search, View Toggle (Compact vs Detailed), and Filter Bar
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      color: Colors.white,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  decoration: InputDecoration(
                                    hintText: 'بحث بالاسم، الكود، التليفون، المنطقة...',
                                    hintStyle: const TextStyle(fontSize: 12.5, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                    prefixIcon: const Icon(Icons.search, color: Color(0xFF334155)),
                                    suffixIcon: _searchController.text.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(Icons.clear, size: 18),
                                            onPressed: () => setState(() => _searchController.clear()),
                                          )
                                        : null,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    filled: true,
                                    fillColor: Colors.grey.shade50,
                                  ),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Quick Toggle: Compact List (see many caregivers at once) vs Detailed Cards
                              InkWell(
                                onTap: () {
                                  final currentCompact = _compactViewOverride ?? isMobile;
                                  setState(() => _compactViewOverride = !currentCompact);
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: (_compactViewOverride ?? isMobile) ? AppTheme.primary : Colors.teal.shade50,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: (_compactViewOverride ?? isMobile) ? AppTheme.primary : Colors.teal,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        (_compactViewOverride ?? isMobile) ? Icons.view_agenda_outlined : Icons.view_list_rounded,
                                        size: 18,
                                        color: (_compactViewOverride ?? isMobile) ? Colors.white : Colors.teal.shade900,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        (_compactViewOverride ?? isMobile) ? 'تفصيلي' : 'مختصر',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: (_compactViewOverride ?? isMobile) ? Colors.white : Colors.teal.shade900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Export Organized Caregivers Excel (.xlsx) for ALL Admin/Management users (Wahdan, Shimaa, Zezo)
                              if (provider.isAdmin || provider.isManager || provider.isFollowup || provider.isAccountant) ...[
                                InkWell(
                                  onTap: () => _showExcelExportDialog(
                                    context,
                                    provider,
                                    filtered: filtered,
                                    hasFilter: _hasAnySubFilter || _sectionMode != 'active_pool',
                                    filterLabel: _sectionMode == 'blocked'
                                        ? 'البلوك العام'
                                        : (_sectionMode == 'blocked_offices'
                                            ? 'المكاتب المحظورة'
                                            : _buildActiveFilterSummary()),
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFECFDF5),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFF10B981)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.table_view_rounded, size: 18, color: Color(0xFF047857)),
                                        if (!isMobile) ...[
                                          const SizedBox(width: 4),
                                          const Text(
                                            'تصدير Excel',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xFF065F46),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              // Print / Save Full Caregivers Directory PDF
                              InkWell(
                                onTap: () => PdfPrintService.printCaregiversDirectoryPdf(provider),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.red.shade300),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.picture_as_pdf_rounded, size: 18, color: Colors.red.shade700),
                                      if (!isMobile) ...[
                                        const SizedBox(width: 4),
                                        Text(
                                          'طباعة PDF',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.red.shade800,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // Top Mode Switcher: Active Caregivers vs Blacklist vs Blocked Offices
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _buildSmartChip(
                                      label: 'الكوادر للتشغيل (${activePool.length})',
                                      icon: Icons.medical_services_rounded,
                                      isSelected: _sectionMode == 'active_pool',
                                      activeColor: AppTheme.primary,
                                      onTap: () => setState(() => _sectionMode = 'active_pool'),
                                    ),
                                    _buildSmartChip(
                                      label: 'البلوك العام ($blockedCount)',
                                      icon: Icons.block_rounded,
                                      isSelected: _sectionMode == 'blocked',
                                      activeColor: Colors.red.shade700,
                                      onTap: () => setState(() => _sectionMode = 'blocked'),
                                    ),
                                    _buildSmartChip(
                                      label: 'مكاتب محظورة ($blockedOfficesCount)',
                                      icon: Icons.domain_disabled_rounded,
                                      isSelected: _sectionMode == 'blocked_offices',
                                      activeColor: const Color(0xFF991B1B),
                                      onTap: () => setState(() => _sectionMode = 'blocked_offices'),
                                    ),
                                  ],
                                ),
                              ),
                              if (_sectionMode == 'active_pool')
                                TextButton.icon(
                                  onPressed: () => setState(() => _filtersExpanded = !_filtersExpanded),
                                  icon: Icon(_filtersExpanded ? Icons.expand_less_rounded : Icons.tune_rounded, size: 18),
                                  label: Text(
                                    _filtersExpanded ? 'إخفاء التصفية' : 'إظهار التصفية الذكية',
                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                                  ),
                                ),
                            ],
                          ),

                          // Smart 4-Level Cascading Filter Panel (Active Caregivers Pool)
                          if (_sectionMode == 'active_pool' && _filtersExpanded) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Level 1: Gender (بنات / ولاد)
                                  _buildFilterRow(
                                    title: '1) النوع:',
                                    chips: [
                                      _buildSmartChip(
                                        label: 'الكل (${activePool.length})',
                                        isSelected: _genderFilter == 'all',
                                        activeColor: AppTheme.primary,
                                        onTap: () => setState(() => _genderFilter = 'all'),
                                      ),
                                      _buildSmartChip(
                                        label: 'بنات ($femaleCount)',
                                        icon: Icons.female_rounded,
                                        isSelected: _genderFilter == 'female',
                                        activeColor: const Color(0xFFDB2777),
                                        onTap: () => setState(() => _genderFilter = _genderFilter == 'female' ? 'all' : 'female'),
                                      ),
                                      _buildSmartChip(
                                        label: 'ولاد ($maleCount)',
                                        icon: Icons.male_rounded,
                                        isSelected: _genderFilter == 'male',
                                        activeColor: const Color(0xFF1D4ED8),
                                        onTap: () => setState(() => _genderFilter = _genderFilter == 'male' ? 'all' : 'male'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  // Level 2: Specialty inside selected Gender
                                  _buildFilterRow(
                                    title: '2) التخصص:',
                                    chips: [
                                      _buildSmartChip(
                                        label: 'الكل (${afterGender.length})',
                                        isSelected: _specialtyFilter == 'all',
                                        activeColor: AppTheme.primary,
                                        onTap: () => setState(() => _specialtyFilter = 'all'),
                                      ),
                                      _buildSmartChip(
                                        label: 'تمريض خاص ($privNurseCount)',
                                        icon: Icons.medical_services_outlined,
                                        isSelected: _specialtyFilter == 'priv_nurse',
                                        activeColor: const Color(0xFF0F766E),
                                        onTap: () => setState(() => _specialtyFilter = _specialtyFilter == 'priv_nurse' ? 'all' : 'priv_nurse'),
                                      ),
                                      _buildSmartChip(
                                        label: 'تمريض حكومي ($govNurseCount)',
                                        icon: Icons.local_hospital_outlined,
                                        isSelected: _specialtyFilter == 'gov_nurse',
                                        activeColor: const Color(0xFF0369A1),
                                        onTap: () => setState(() => _specialtyFilter = _specialtyFilter == 'gov_nurse' ? 'all' : 'gov_nurse'),
                                      ),
                                      _buildSmartChip(
                                        label: 'جليس / جليسة ($sitterCount)',
                                        icon: Icons.elderly_rounded,
                                        isSelected: _specialtyFilter == 'sitter',
                                        activeColor: const Color(0xFF7C3AED),
                                        onTap: () => setState(() => _specialtyFilter = _specialtyFilter == 'sitter' ? 'all' : 'sitter'),
                                      ),
                                      if (otherSpecCount > 0)
                                        _buildSmartChip(
                                          label: 'أخرى ($otherSpecCount)',
                                          icon: Icons.cleaning_services_outlined,
                                          isSelected: _specialtyFilter == 'other',
                                          activeColor: const Color(0xFF475569),
                                          onTap: () => setState(() => _specialtyFilter = _specialtyFilter == 'other' ? 'all' : 'other'),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  // Level 3: Shift System inside selected Gender + Specialty
                                  _buildFilterRow(
                                    title: '3) الشفت:',
                                    chips: [
                                      _buildSmartChip(
                                        label: 'الكل (${afterSpecialty.length})',
                                        isSelected: _shiftFilter == 'all',
                                        activeColor: AppTheme.primary,
                                        onTap: () => setState(() => _shiftFilter = 'all'),
                                      ),
                                      _buildSmartChip(
                                        label: 'شفت 12 ساعة ($shift12Count)',
                                        icon: Icons.schedule_rounded,
                                        isSelected: _shiftFilter == '12h',
                                        activeColor: const Color(0xFF0284C7),
                                        onTap: () => setState(() => _shiftFilter = _shiftFilter == '12h' ? 'all' : '12h'),
                                      ),
                                      _buildSmartChip(
                                        label: 'إقامة 24 ساعة ($shift24Count)',
                                        icon: Icons.hotel_rounded,
                                        isSelected: _shiftFilter == '24h',
                                        activeColor: const Color(0xFF4338CA),
                                        onTap: () => setState(() => _shiftFilter = _shiftFilter == '24h' ? 'all' : '24h'),
                                      ),
                                      _buildSmartChip(
                                        label: 'زيارات سريعة ($quickVisitsCount)',
                                        icon: Icons.bolt_rounded,
                                        isSelected: _shiftFilter == 'quick_visits',
                                        activeColor: const Color(0xFFEA580C),
                                        onTap: () => setState(() => _shiftFilter = _shiftFilter == 'quick_visits' ? 'all' : 'quick_visits'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  // Level 4: Smoking + Recommendation + Availability + Work Tags
                                  _buildFilterRow(
                                    title: '4) التدخين والترشيح:',
                                    chips: [
                                      _buildSmartChip(
                                        label: 'غير مدخن ($nonSmokerCount)',
                                        icon: Icons.smoke_free_rounded,
                                        isSelected: _smokerFilter == 'non_smoker',
                                        activeColor: const Color(0xFF047857),
                                        onTap: () => setState(() => _smokerFilter = _smokerFilter == 'non_smoker' ? 'all' : 'non_smoker'),
                                      ),
                                      _buildSmartChip(
                                        label: 'مدخن ($smokerCount)',
                                        icon: Icons.smoking_rooms_rounded,
                                        isSelected: _smokerFilter == 'smoker',
                                        activeColor: const Color(0xFFB91C1C),
                                        onTap: () => setState(() => _smokerFilter = _smokerFilter == 'smoker' ? 'all' : 'smoker'),
                                      ),
                                      _buildSmartChip(
                                        label: 'مرشح ($recommendedCount)',
                                        icon: Icons.star_rounded,
                                        isSelected: _recommendFilter == 'recommended',
                                        activeColor: const Color(0xFFD97706),
                                        onTap: () => setState(() => _recommendFilter = _recommendFilter == 'recommended' ? 'all' : 'recommended'),
                                      ),
                                      _buildSmartChip(
                                        label: 'مقدم خدمة جديد ($newCaregiverCount)',
                                        icon: Icons.fiber_new_rounded,
                                        isSelected: _recommendFilter == 'new_caregiver',
                                        activeColor: const Color(0xFF0284C7),
                                        onTap: () => setState(() => _recommendFilter = _recommendFilter == 'new_caregiver' ? 'all' : 'new_caregiver'),
                                      ),
                                      _buildSmartChip(
                                        label: 'غير مرشح ($notRecommendedCount)',
                                        icon: Icons.thumb_down_alt_outlined,
                                        isSelected: _recommendFilter == 'not_recommended',
                                        activeColor: const Color(0xFFDC2626),
                                        onTap: () => setState(() => _recommendFilter = _recommendFilter == 'not_recommended' ? 'all' : 'not_recommended'),
                                      ),
                                      _buildSmartChip(
                                        label: 'متاحين ($availInSliceCount)',
                                        icon: Icons.event_available_rounded,
                                        isSelected: _availabilityFilter == 'available',
                                        activeColor: Colors.blue.shade700,
                                        onTap: () => setState(() => _availabilityFilter = _availabilityFilter == 'available' ? 'all' : 'available'),
                                      ),
                                      _buildSmartChip(
                                        label: 'يعملون الآن ($workingInSliceCount)',
                                        icon: Icons.check_circle_rounded,
                                        isSelected: _availabilityFilter == 'working',
                                        activeColor: Colors.green.shade700,
                                        onTap: () => setState(() => _availabilityFilter = _availabilityFilter == 'working' ? 'all' : 'working'),
                                      ),
                                      _buildSmartChip(
                                        label: 'روستر ($rosterCount)',
                                        icon: Icons.event_repeat_rounded,
                                        isSelected: _workTagFilter == 'roster',
                                        activeColor: const Color(0xFF4F46E5),
                                        onTap: () => setState(() => _workTagFilter = _workTagFilter == 'roster' ? 'all' : 'roster'),
                                      ),
                                      _buildSmartChip(
                                        label: 'سد إجازة ($reliefCount)',
                                        icon: Icons.swap_horiz_rounded,
                                        isSelected: _workTagFilter == 'relief',
                                        activeColor: const Color(0xFFB45309),
                                        onTap: () => setState(() => _workTagFilter = _workTagFilter == 'relief' ? 'all' : 'relief'),
                                      ),
                                      if (selfRegCount > 0)
                                        _buildSmartChip(
                                          label: 'تسجيل ذاتي ($selfRegCount)',
                                          icon: Icons.how_to_reg_rounded,
                                          isSelected: _workTagFilter == 'self_reg',
                                          activeColor: const Color(0xFF0F766E),
                                          onTap: () => setState(() => _workTagFilter = _workTagFilter == 'self_reg' ? 'all' : 'self_reg'),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // Results Summary + WhatsApp Candidate Dispatch Action Bar
                          if (_sectionMode == 'active_pool') ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFA7F3D0)),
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
                                      const Icon(Icons.filter_list_rounded, size: 18, color: Color(0xFF065F46)),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          _buildActiveFilterSummary().isNotEmpty
                                              ? 'نتائج التصفية: ${filtered.length} كادر (${_buildActiveFilterSummary()})'
                                              : 'إجمالي الكوادر المعروضة: ${filtered.length} كادر',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF065F46),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      if (_hasAnySubFilter)
                                        OutlinedButton.icon(
                                          onPressed: _resetAllSubFilters,
                                          icon: const Icon(Icons.refresh_rounded, size: 15),
                                          label: const Text('مسح الفلاتر', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: const Color(0xFF475569),
                                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            minimumSize: const Size(0, 34),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                        ),
                                      if (canDispatchWhatsApp && filtered.isNotEmpty)
                                        ElevatedButton.icon(
                                          onPressed: () {
                                            String? initShift;
                                            if (_shiftFilter == '12h') initShift = 'شفت 12 ساعة';
                                            if (_shiftFilter == '24h') initShift = 'إقامة 24 ساعة';
                                            if (_shiftFilter == 'quick_visits') initShift = 'زيارة سريعة';
                                            showDialog(
                                              context: context,
                                              builder: (_) => WhatsAppCaseDispatchDialog(
                                                candidates: filtered,
                                                initialShiftLabel: initShift,
                                                filterSummary: _buildActiveFilterSummary(),
                                              ),
                                            );
                                          },
                                          icon: const Icon(Icons.chat_rounded, size: 16),
                                          label: Text(
                                            'إرسال حالة جديدة على واتساب (${filtered.length})',
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFF16A34A),
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            minimumSize: const Size(0, 36),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFCBD5E1)),
                  ],
                ),
              ),

              // Main Content: Full-Height Scrollable List of Caregivers
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.badge_outlined, size: 64, color: Colors.grey.shade400),
                          const SizedBox(height: 14),
                          Text(
                            caregivers.isEmpty
                                ? 'لا توجد بيانات مسجلة لمقدمي الخدمة بعد'
                                : 'لا توجد نتائج تطابق معايير البحث والفلترة',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.blueGrey),
                          ),
                          const SizedBox(height: 8),
                          if (caregivers.isEmpty && canManage && !isZezo)
                            ElevatedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => const AddEditCaregiverDialog(),
                                );
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('إضافة أول مقدم خدمة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final caregiver = provider.getEffectiveCaregiver(filtered[index]);
                        final currentCase = provider.getCaregiverCurrentCase(caregiver.name);
                        final isWorking = caregiver.isCurrentlyWorking || currentCase != null;
                        final useCompact = _compactViewOverride ?? isMobile;

                        if (useCompact) {
                          return _buildCompactCaregiverTile(
                            context: context,
                            provider: provider,
                            caregiver: caregiver,
                            currentCase: currentCase,
                            isWorking: isWorking,
                            canManage: canManage,
                            isZezo: isZezo,
                          );
                        }

                        return Card(
                          margin: const EdgeInsets.only(bottom: 14),
                          elevation: 1,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: caregiver.isBlocked
                                  ? Colors.red.shade300
                                  : (isWorking ? Colors.green.shade300 : Colors.grey.shade200),
                              width: (caregiver.isBlocked || isWorking) ? 1.5 : 1.0,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              showDialog(
                                context: context,
                                builder: (_) => CaregiverDetailDialog(caregiver: caregiver),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Top Card Row: Avatar, Name, Code, Badges & Actions
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Avatar
                                      CircleAvatar(
                                        radius: 26,
                                        backgroundColor: caregiver.isBlocked
                                            ? Colors.red.shade100
                                            : (isWorking ? Colors.green.shade100 : AppTheme.primary.withOpacity(0.1)),
                                        child: Icon(
                                          caregiver.isBlocked ? Icons.person_off : Icons.medical_services_rounded,
                                          color: caregiver.isBlocked
                                              ? Colors.red
                                              : (isWorking ? Colors.green : AppTheme.primary),
                                          size: 28,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      // Name & Title
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              caregiver.name,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                fontFamily: 'Cairo',
                                                color: Color(0xFF0F172A),
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              children: [
                                                // Code badge (تكويد مقدم الخدمة)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.indigo.shade50,
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(color: Colors.indigo.shade200),
                                                  ),
                                                  child: Text(
                                                    caregiver.code,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.bold,
                                                      fontFamily: 'Cairo',
                                                      color: Colors.indigo,
                                                    ),
                                                  ),
                                                ),
                                                if (caregiver.isRecommended && !caregiver.isNotRecommended && !caregiver.isBlocked)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFEF3C7),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFF59E0B)),
                                                    ),
                                                    child: Text(
                                                      caregiver.recommendationNote != null && caregiver.recommendationNote!.isNotEmpty
                                                          ? '⭐ مرشح • ${caregiver.recommendationNote}'
                                                          : '⭐ مرشح وموثوق',
                                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFF92400E)),
                                                    ),
                                                  ),
                                                if (caregiver.isNotRecommended && !caregiver.isBlocked)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFEF2F2),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFEF4444)),
                                                    ),
                                                    child: Text(
                                                      caregiver.notRecommendedReason != null && caregiver.notRecommendedReason!.isNotEmpty
                                                          ? '⚠️ غير مرشح • ${caregiver.notRecommendedReason}'
                                                          : '⚠️ غير مرشح',
                                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFFB91C1C)),
                                                    ),
                                                  ),
                                                if (!caregiver.isRecommended && !caregiver.isNotRecommended && !caregiver.isBlocked && !caregiver.isBlockedOffice)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFE0F2FE),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFF7DD3FC)),
                                                    ),
                                                    child: const Text(
                                                      'مقدم خدمة جديد',
                                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFF0369A1)),
                                                    ),
                                                  ),
                                                if (!caregiver.isBlocked && !caregiver.isBlockedOffice && provider.isCaregiverBlockedFromOffers(caregiver))
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFFF7ED),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFFB923C)),
                                                    ),
                                                    child: const Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.notifications_off_outlined, size: 11, color: Color(0xFFC2410C)),
                                                        SizedBox(width: 2),
                                                        Text(
                                                          'محجوب من الفرص',
                                                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFFC2410C)),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                if (!caregiver.isBlockedOffice)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: caregiver.isMale ? const Color(0xFFEFF6FF) : const Color(0xFFFDF2F8),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(
                                                        color: caregiver.isMale ? const Color(0xFF93C5FD) : const Color(0xFFF9A8D4),
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          caregiver.isMale ? Icons.male_rounded : Icons.female_rounded,
                                                          size: 12,
                                                          color: caregiver.isMale ? const Color(0xFF1D4ED8) : const Color(0xFFBE185D),
                                                        ),
                                                        const SizedBox(width: 2),
                                                        Text(
                                                          caregiver.isMale ? 'ولاد' : 'بنات',
                                                          style: TextStyle(
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.w900,
                                                            fontFamily: 'Cairo',
                                                            color: caregiver.isMale ? const Color(0xFF1D4ED8) : const Color(0xFFBE185D),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                if (caregiver.effectiveAcceptsQuickVisits && !caregiver.isBlocked)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFFF7ED),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFFDBA74)),
                                                    ),
                                                    child: const Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.bolt_rounded, size: 12, color: Color(0xFFC2410C)),
                                                        SizedBox(width: 2),
                                                        Text(
                                                          'زيارات سريعة',
                                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFFC2410C)),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                if (caregiver.isSmoker && !caregiver.isBlocked)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFEE2E2),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFF87171)),
                                                    ),
                                                    child: const Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.smoking_rooms_rounded, size: 12, color: Color(0xFF991B1B)),
                                                        SizedBox(width: 3),
                                                        Text(
                                                          'مدخن',
                                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFF991B1B)),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                if (caregiver.effectiveAge != null)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFF3E8FF),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFD8B4FE)),
                                                    ),
                                                    child: Text(
                                                      '${caregiver.effectiveAge} سنة',
                                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Color(0xFF6B21A8)),
                                                    ),
                                                  ),
                                                if (caregiver.workSystem.isNotEmpty)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFECFEFF),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFA5F3FC)),
                                                    ),
                                                    child: Text(
                                                      caregiver.workSystem,
                                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Color(0xFF0E7490)),
                                                    ),
                                                  ),
                                                if (caregiver.isBlockedOffice)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFEE2E2),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFFEF4444)),
                                                    ),
                                                    child: const Text(
                                                      '🏢 مكتب محظور',
                                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'Cairo', color: Color(0xFF991B1B)),
                                                    ),
                                                  ),
                                                if (caregiver.isOnline)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF059669).withOpacity(0.12),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: const Color(0xFF10B981), width: 1.2),
                                                    ),
                                                    child: const Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.circle, color: Color(0xFF10B981), size: 7),
                                                        SizedBox(width: 4),
                                                        Text(
                                                          'متواجد الآن 🟢',
                                                          style: TextStyle(
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.bold,
                                                            fontFamily: 'Cairo',
                                                            color: Color(0xFF059669),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                // Rating stars
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: List.generate(5, (starIdx) {
                                                    return Icon(
                                                      starIdx < caregiver.rating.floor() ? Icons.star : Icons.star_border,
                                                      color: Colors.amber.shade700,
                                                      size: 14,
                                                    );
                                                  }),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              caregiver.qualification.isNotEmpty
                                                  ? caregiver.qualification
                                                  : 'طاقم تمريض ورعاية صحية',
                                              style: TextStyle(fontSize: 12, color: Color(0xFF1E293B), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                            ),
                                            Builder(builder: (_) {
                                              final cNames = provider.getCaregiverClientNames(caregiver.name);
                                              if (cNames.isEmpty) return const SizedBox.shrink();
                                              return Padding(
                                                padding: const EdgeInsets.only(top: 5),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFF0FDFA),
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(color: const Color(0xFF5EEAD4)),
                                                  ),
                                                  child: Text(
                                                    '👤 العميل: ${cNames.join(' • ')}',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                                                  ),
                                                ),
                                              );
                                            }),
                                          ],
                                        ),
                                      ),

                                      // Edit / Actions for Wahdan & Shimaa
                                      if (canManage && !isZezo) ...[
                                        PopupMenuButton<String>(
                                          onSelected: (val) async {
                                            if (val == 'account') {
                                              showDialog(
                                                context: context,
                                                builder: (_) => NurseAccountDialog(caregiver: caregiver),
                                              );
                                            } else if (val == 'classify') {
                    showCaregiverClassificationDialog(context, caregiver);
                  } else if (val == 'edit') {
                                              showDialog(
                                                context: context,
                                                builder: (_) => AddEditCaregiverDialog(caregiver: caregiver),
                                              );
                                            } else if (val == 'block') {
                                              if (caregiver.isBlocked) {
                                                await provider.toggleCaregiverBlock(caregiver.id, isBlocked: false);
                                              } else {
                                                _showBlockDialog(context, provider, caregiver);
                                              }
                                            } else if (val == 'delete') {
                                              _showDeleteDialog(context, provider, caregiver);
                                            }
                                          },
                                          itemBuilder: (ctx) => [
                                            PopupMenuItem(
                                              value: 'account',
                                              child: Row(
                                                children: [
                                                  const Icon(Icons.sms_outlined, color: Colors.teal, size: 18),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    caregiver.hasLoginAccount ? 'حساب الدخول وإرسال SMS' : 'إنشاء حساب دخول + SMS',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.teal, fontWeight: FontWeight.bold),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const PopupMenuItem(
                                              value: 'edit',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.edit, color: Colors.blue, size: 18),
                                                  SizedBox(width: 8),
                                                  Text('تعديل البيانات', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                                                ],
                                              ),
                                            ),
                                            PopupMenuItem(
                                              value: 'block',
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    caregiver.isBlocked ? Icons.check_circle : Icons.block,
                                                    color: caregiver.isBlocked ? Colors.green : Colors.red,
                                                    size: 18,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    caregiver.isBlocked ? 'إلغاء الحظر' : 'حظر بسبب مشاكل',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const PopupMenuDivider(),
                                            const PopupMenuItem(
                                              value: 'delete',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.delete, color: Colors.red, size: 18),
                                                  SizedBox(width: 8),
                                                  Text('حذف من السجل', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.red, fontWeight: FontWeight.bold)),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),

                                  const SizedBox(height: 12),

                                  // Badge for self-registered caregivers awaiting daily price from management
                                  if (caregiver.createdBy == 'self_registration') ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      margin: const EdgeInsets.only(bottom: 8),
                                      decoration: BoxDecoration(
                                        color: caregiver.dailyPrice <= 0 ? const Color(0xFFFEF3C7) : const Color(0xFFCCFBF1),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: caregiver.dailyPrice <= 0 ? const Color(0xFFF59E0B) : const Color(0xFF14B8A6),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            caregiver.dailyPrice <= 0 ? Icons.new_releases_rounded : Icons.how_to_reg_rounded,
                                            size: 18,
                                            color: caregiver.dailyPrice <= 0 ? const Color(0xFFB45309) : const Color(0xFF0F766E),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              caregiver.dailyPrice <= 0
                                                  ? 'تسجيل ذاتي جديد • بانتظار تحديد سعر اليومية من الإدارة'
                                                  : 'مسجّل ذاتياً عبر رابط التقديم الإلكتروني',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: caregiver.dailyPrice <= 0 ? const Color(0xFF92400E) : const Color(0xFF115E59),
                                              ),
                                            ),
                                          ),
                                          if (canManage && !isZezo && caregiver.dailyPrice <= 0)
                                            TextButton(
                                              onPressed: () {
                                                showDialog(
                                                  context: context,
                                                  builder: (_) => AddEditCaregiverDialog(caregiver: caregiver),
                                                );
                                              },
                                              style: TextButton.styleFrom(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                minimumSize: const Size(0, 26),
                                                backgroundColor: const Color(0xFFD97706),
                                                foregroundColor: Colors.white,
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                              ),
                                              child: const Text('تحديد اليومية', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold)),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],

                                  // Status Banner: Working Now with Case Name (المطلوب: ولما يكون شغال معانا الآن تظهر بجوار اسمه اسم الحالة التي يعمل فيها)
                                  if (isWorking) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.green.shade300),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.check_circle, color: Colors.green, size: 18),
                                          const SizedBox(width: 8),
                                          const Text(
                                            'شغال معانا الآن مع الحالة: ',
                                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green, fontFamily: 'Cairo'),
                                          ),
                                          Expanded(
                                            child: Text(
                                              currentCase ?? caregiver.currentClientName ?? 'حالة نشطة',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF14532D),
                                                fontFamily: 'Cairo',
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],

                                  // Block Banner if Blacklisted
                                  if (caregiver.isBlocked) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.red.shade300),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.error_outline, color: Colors.red, size: 18),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: RichText(
                                              text: TextSpan(
                                                style: const TextStyle(fontFamily: 'Cairo', color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold),
                                                children: [
                                                  const TextSpan(text: 'محظور بسبب مشاكل: ', style: TextStyle(fontWeight: FontWeight.bold)),
                                                  TextSpan(text: caregiver.blockReason ?? 'غير محدد'),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],

                                   // GPS Location Banner with Clear Status
                                   Container(
                                     margin: const EdgeInsets.only(bottom: 10),
                                     padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                     decoration: BoxDecoration(
                                       color: caregiver.hasLocation ? Colors.green.shade50 : const Color(0xFFFFFBEB),
                                       borderRadius: BorderRadius.circular(10),
                                       border: Border.all(color: caregiver.hasLocation ? Colors.green.shade300 : const Color(0xFFFDE68A)),
                                     ),
                                     child: Row(
                                       children: [
                                         Icon(
                                           caregiver.hasLocation ? Icons.my_location_rounded : Icons.location_off_outlined,
                                           size: 18,
                                           color: caregiver.hasLocation ? Colors.green.shade700 : const Color(0xFFB45309),
                                         ),
                                         const SizedBox(width: 8),
                                         Expanded(
                                           child: Column(
                                             crossAxisAlignment: CrossAxisAlignment.start,
                                             children: [
                                               Row(
                                                 children: [
                                                   Flexible(
                                                     child: Text(
                                                       caregiver.hasLocation
                                                           ? 'موقع هاتف الممرض (GPS موثق) 📍'
                                                           : 'لم يسجل حضور بالـ GPS من هاتفه بعد ⏳',
                                                       maxLines: 1,
                                                       overflow: TextOverflow.ellipsis,
                                                       style: TextStyle(
                                                         fontFamily: 'Cairo',
                                                         fontSize: 11,
                                                         fontWeight: FontWeight.bold,
                                                         color: caregiver.hasLocation ? Colors.green.shade900 : const Color(0xFF92400E),
                                                       ),
                                                     ),
                                                   ),
                                                   if (caregiver.hasLocation && caregiver.lastLocationAccuracy != null) ...[
                                                     const SizedBox(width: 6),
                                                     Container(
                                                       padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                       decoration: BoxDecoration(color: Colors.green.shade100, borderRadius: BorderRadius.circular(4)),
                                                       child: Text(
                                                         '±${caregiver.lastLocationAccuracy!.toStringAsFixed(0)}م',
                                                         style: TextStyle(fontFamily: 'Cairo', fontSize: 9, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                                                       ),
                                                     ),
                                                   ],
                                                 ],
                                               ),
                                               Text(
                                                 caregiver.hasLocation
                                                     ? '${caregiver.locationSourceArabic} • توقيت: ${caregiver.lastLocationUpdate != null ? DateFormat('hh:mm a', 'ar').format(caregiver.lastLocationUpdate!) : ""}'
                                                     : (isWorking && currentCase != null
                                                         ? 'الحالة المسكن عليها: $currentCase'
                                                         : (caregiver.residenceArea.isNotEmpty ? "منطقة السكن: ${caregiver.residenceArea}" : "بانتظار تسجيل أول وردية")),
                                                 style: TextStyle(
                                                   fontFamily: 'Cairo',
                                                   fontSize: 10,
                                                   color: caregiver.hasLocation ? Colors.green.shade800 : const Color(0xFFB45309),
                                                  fontWeight: FontWeight.bold,),
                                                 overflow: TextOverflow.ellipsis,
                                               ),
                                             ],
                                           ),
                                         ),
                                         const SizedBox(width: 8),
                                         if (caregiver.hasLocation)
                                           ElevatedButton.icon(
                                             onPressed: () => LocationService.openMapUrl(caregiver.locationMapsUrl!),
                                             icon: const Icon(Icons.map, size: 14),
                                             label: const Text('موقع الممرض 🗺️', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold)),
                                             style: ElevatedButton.styleFrom(
                                               backgroundColor: Colors.green.shade700,
                                               foregroundColor: Colors.white,
                                               padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                             ),
                                           )
                                         else if (isWorking && currentCase != null)
                                           ElevatedButton.icon(
                                             onPressed: () {
                                               final client = provider.clients.where((c) => provider.isNurseNameMatch(c.name, currentCase)).firstOrNull;
                                               final query = client != null && client.address.isNotEmpty ? client.address : currentCase;
                                               LocationService.openMapUrl('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}');
                                             },
                                             icon: const Icon(Icons.local_hospital_outlined, size: 14),
                                             label: const Text('مقر الحالة 🏥', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold)),
                                             style: ElevatedButton.styleFrom(
                                               backgroundColor: Colors.indigo.shade700,
                                               foregroundColor: Colors.white,
                                               padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                             ),
                                           )
                                         else
                                           OutlinedButton.icon(
                                             onPressed: () => _showCaregiverLocationDialog(context, caregiver),
                                             icon: const Icon(Icons.info_outline, size: 14),
                                             label: const Text('تفاصيل', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold)),
                                             style: OutlinedButton.styleFrom(
                                               padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                             ),
                                           ),
                                       ],
                                     ),
                                   ),

                                  // Last Login & Login GPS Banner
                                  if (caregiver.hasLoginLocation || caregiver.lastLoginAt != null)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: caregiver.hasLoginLocation ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: caregiver.hasLoginLocation ? const Color(0xFF86EFAC) : const Color(0xFFFDE68A)),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.login_rounded, size: 16, color: caregiver.hasLoginLocation ? const Color(0xFF16A34A) : const Color(0xFFD97706)),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'آخر دخول للنظام: ${caregiver.lastLoginAt != null ? ArabicDateFmt.dateTime.format(caregiver.lastLoginAt!) : "مسجل"} ${caregiver.hasLoginLocation ? "(بالموقع الجغرافي 📍)" : "(بدون إذن GPS ⚠️)"}',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: caregiver.hasLoginLocation ? const Color(0xFF15803D) : const Color(0xFF92400E),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (caregiver.hasLoginLocation)
                                            ElevatedButton.icon(
                                              onPressed: () => LocationService.openMapUrl(caregiver.loginLocationMapsUrl!),
                                              icon: const Icon(Icons.map_outlined, size: 12),
                                              label: const Text('موقع الدخول 🗺️', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, fontWeight: FontWeight.bold)),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: const Color(0xFF16A34A),
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                minimumSize: Size.zero,
                                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),

                                  // Specs & Attributes Row
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                       // Live GPS Location
                                       _buildTag(
                                         icon: caregiver.hasLocation ? Icons.my_location_rounded : Icons.location_off_outlined,
                                         label: caregiver.hasLocation ? 'موقع GPS مباشر 📍' : 'GPS غير مسجل بعد 📍',
                                         color: caregiver.hasLocation ? Colors.green : Colors.blueGrey,
                                         bold: caregiver.hasLocation,
                                         onTap: () {
                                           if (caregiver.hasLocation) {
                                             LocationService.openMapUrl(caregiver.locationMapsUrl!);
                                           } else {
                                             _showCaregiverLocationDialog(context, caregiver);
                                           }
                                         },
                                       ),
                                       // Phone
                                      if (caregiver.phone.isNotEmpty) ...[
                                        _buildTag(
                                          icon: Icons.phone,
                                          label: caregiver.phone,
                                          color: Colors.teal,
                                        ),
                                        InkWell(
                                          onTap: () => _showCaregiverWhatsAppSheet(context, provider, caregiver),
                                          borderRadius: BorderRadius.circular(20),
                                          child: _buildTag(
                                            icon: Icons.chat_bubble_rounded,
                                            label: 'واتساب',
                                            color: const Color(0xFF16A34A),
                                            bold: true,
                                          ),
                                        ),
                                      ],
                                      // Shift Preference
                                      _buildTag(
                                        icon: Icons.schedule,
                                        label: caregiver.shiftPreferenceArabic,
                                        color: Colors.indigo,
                                      ),
                                      // Daily Price
                                      _buildTag(
                                        icon: Icons.payments_outlined,
                                        label: '${caregiver.dailyPrice.toStringAsFixed(0)} ج/يوم',
                                        color: Colors.green,
                                        bold: true,
                                      ),
                                      // Residence Area
                                      if (caregiver.residenceArea.isNotEmpty)
                                        _buildTag(
                                          icon: Icons.location_on_outlined,
                                          label: caregiver.residenceArea,
                                          color: Colors.orange,
                                        ),
                                      // Weight & Height
                                      if (caregiver.weight != null || caregiver.height != null)
                                        _buildTag(
                                          icon: Icons.accessibility,
                                          label: '${caregiver.weight != null ? "${caregiver.weight!.toStringAsFixed(0)} كجم" : ""} ${caregiver.height != null ? "| ${caregiver.height!.toStringAsFixed(0)} سم" : ""}',
                                          color: Colors.blueGrey,
                                        ),
                                      // Past clients count
                                      if (provider.getCaregiverPastClients(caregiver.name).isNotEmpty)
                                        _buildTag(
                                          icon: Icons.history,
                                          label: '${provider.getCaregiverPastClients(caregiver.name).length} عميل سابق',
                                          color: Colors.purple,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  const Divider(height: 1),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (caregiver.hasLoginAccount) ...[
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.verified_user, color: Colors.teal, size: 16),
                                            const SizedBox(width: 4),
                                            Text(
                                              'حساب النظام: ${caregiver.loginUsername ?? "مفعل"}',
                                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.teal),
                                            ),
                                          ],
                                        ),
                                        TextButton.icon(
                                          onPressed: () {
                                            showDialog(
                                              context: context,
                                              builder: (_) => NurseAccountDialog(caregiver: caregiver),
                                            );
                                          },
                                          icon: const Icon(Icons.sms, size: 14, color: Colors.teal),
                                          label: const Text('إرسال SMS / إدارة الحساب', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.teal, fontWeight: FontWeight.bold)),
                                        ),
                                      ] else ...[
                                        const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.no_accounts_outlined, color: Colors.grey, size: 16),
                                            SizedBox(width: 4),
                                            Text(
                                              'لم يتم إنشاء حساب دخول بعد',
                                              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                        if (canManage && !isZezo)
                                          OutlinedButton.icon(
                                            onPressed: () {
                                              showDialog(
                                                context: context,
                                                builder: (_) => NurseAccountDialog(caregiver: caregiver),
                                              );
                                            },
                                            icon: const Icon(Icons.person_add_alt_1, size: 14, color: Colors.teal),
                                            label: const Text('إنشاء حساب + SMS', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.teal, fontWeight: FontWeight.bold)),
                                            style: OutlinedButton.styleFrom(
                                              side: const BorderSide(color: Colors.teal),
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            ),
                                          ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  // Impersonation & Location Quick Actions
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      ElevatedButton.icon(
                                        onPressed: () async {
                                          await provider.loginAsCaregiver(caregiver);
                                          if (context.mounted) {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(builder: (_) => const NursePortalScreen()),
                                            );
                                          }
                                        },
                                        icon: const Icon(Icons.remove_red_eye_rounded, size: 15),
                                        label: const Text('دخول ومعاينة الشاشة 👁️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF6366F1),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                          elevation: 1,
                                        ),
                                      ),
                                      if (canManage && !isZezo && !caregiver.isBlockedOffice)
                                        ElevatedButton.icon(
                                          onPressed: () => showCaregiverClassificationDialog(context, caregiver),
                                          icon: const Icon(Icons.verified_user_outlined, size: 15),
                                          label: const Text('تصنيف / حظر الكادر', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: caregiver.isBlocked
                                                ? const Color(0xFFB91C1C)
                                                : (caregiver.isNotRecommended
                                                    ? const Color(0xFFEA580C)
                                                    : (caregiver.isRecommended ? const Color(0xFFD97706) : const Color(0xFF0284C7))),
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            elevation: 1,
                                          ),
                                        ),
                                      if (caregiver.hasLocation)
                                        ElevatedButton.icon(
                                          onPressed: () => LocationService.openMapUrl(caregiver.locationMapsUrl!),
                                          icon: const Icon(Icons.my_location_rounded, size: 15),
                                          label: const Text('موقع هاتف الممرض 📍', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.green.shade700,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            elevation: 1,
                                          ),
                                        )
                                      else if (isWorking && currentCase != null)
                                        ElevatedButton.icon(
                                          onPressed: () {
                                            final client = provider.clients.where((c) => provider.isNurseNameMatch(c.name, currentCase)).firstOrNull;
                                            final query = client != null && client.address.isNotEmpty ? client.address : currentCase;
                                            LocationService.openMapUrl('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}');
                                          },
                                          icon: const Icon(Icons.local_hospital_outlined, size: 15),
                                          label: const Text('مقر الحالة 🏥', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.indigo.shade700,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            elevation: 1,
                                          ),
                                        ),
                                      OutlinedButton.icon(
                                        onPressed: () => _showCaregiverLocationDialog(context, caregiver),
                                        icon: Icon(Icons.location_on, size: 15, color: caregiver.hasLocation ? Colors.green.shade700 : Colors.teal.shade700),
                                        label: Text(
                                          caregiver.hasLocation ? 'فحص GPS المباشر 📍' : 'تحديد موقع GPS 📍',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: caregiver.hasLocation ? Colors.green.shade800 : Colors.teal.shade800,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(color: caregiver.hasLocation ? Colors.green : Colors.teal),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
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

  /// بطاقة مختصرة ومجمّعة لمقدم الخدمة تتيح رؤية 6-7 كوادر معاً في شاشة واحدة مع فتح التفاصيل بضغطة واحدة
  Widget _buildCompactCaregiverTile({
    required BuildContext context,
    required AppProvider provider,
    required CaregiverModel caregiver,
    required String? currentCase,
    required bool isWorking,
    required bool canManage,
    required bool isZezo,
  }) {
    final caseTitle = currentCase ?? caregiver.currentClientName;
    final statusColor = caregiver.isBlocked
        ? Colors.red.shade700
        : (isWorking ? Colors.green.shade700 : Colors.blue.shade700);
    final statusText = caregiver.isBlocked
        ? 'محظور ⛔'
        : (isWorking
            ? (caseTitle != null && caseTitle.isNotEmpty ? 'شغال: $caseTitle' : 'شغال حالياً')
            : (caregiver.createdBy == 'self_registration' && caregiver.dailyPrice <= 0 ? 'تسجيل جديد 🆕' : 'متاح للتشغيل'));

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: caregiver.isBlocked
              ? Colors.red.shade300
              : (isWorking ? Colors.green.shade300 : const Color(0xFFCBD5E1)),
          width: 1.2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          showDialog(
            context: context,
            builder: (_) => CaregiverDetailDialog(caregiver: caregiver),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              // Code Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      caregiver.code.isNotEmpty ? caregiver.code : '—',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.primary),
                    ),
                    if (caregiver.isOnline)
                      const Text('أونلاين 🟢', style: TextStyle(fontFamily: 'Cairo', fontSize: 8.5, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Name + Status + Price/Area
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      caregiver.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                    ),
                    Builder(builder: (_) {
                      final cNames = provider.getCaregiverClientNames(caregiver.name);
                      if (cNames.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '👤 العميل: ${cNames.join(' • ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                        ),
                      );
                    }),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            statusText,
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: statusColor),
                          ),
                        ),
                        if (caregiver.dailyPrice > 0)
                          Text(
                            '${caregiver.dailyPrice.toStringAsFixed(0)} ج/يوم',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                          ),
                        Builder(builder: (_) {
                          final rem = provider.getNurseElapsedRemainingBalance(caregiver.name);
                          if (rem.abs() < 0.01) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFF6EE7B7)),
                              ),
                              child: const Text(
                                'خالص (0 ج)',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                              ),
                            );
                          }
                          final isDue = rem > 0;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: isDue ? const Color(0xFFFEF3C7) : const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: isDue ? const Color(0xFFFCD34D) : Colors.red.shade300),
                            ),
                            child: Text(
                              isDue ? 'له طرفنا: ${NumberFormat('#,##0').format(rem)} ج' : 'عليه سلف: ${NumberFormat('#,##0').format(rem.abs())} ج',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isDue ? const Color(0xFFB45309) : Colors.red.shade800,
                              ),
                            ),
                          );
                        }),
                        if (caregiver.residenceArea.isNotEmpty)
                          Text(
                            '• ${caregiver.residenceArea}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              // Quick WhatsApp + Full Actions Menu
              IconButton(
                icon: const Icon(Icons.chat_rounded, color: Color(0xFF16A34A), size: 20),
                tooltip: 'إرسال رابط البرنامج / كشف حساب واتساب',
                visualDensity: VisualDensity.compact,
                onPressed: () => _showCaregiverWhatsAppSheet(context, provider, caregiver),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: AppTheme.primary, size: 20),
                tooltip: 'خيارات الكادر',
                onSelected: (val) async {
                  if (val == 'details') {
                    showDialog(context: context, builder: (_) => CaregiverDetailDialog(caregiver: caregiver));
                  } else if (val == 'wa_statement') {
                    WhatsAppService.shareDetailedCaregiverStatement(context: context, provider: provider, nurseName: caregiver.name);
                  } else if (val == 'pdf_statement') {
                    PdfPrintService.printNurseAccountStatementPdf(provider, caregiver.name);
                  } else if (val == 'preview') {
                    await provider.loginAsCaregiver(caregiver);
                    if (context.mounted) {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const NursePortalScreen()));
                    }
                  } else if (val == 'account') {
                    showDialog(context: context, builder: (_) => NurseAccountDialog(caregiver: caregiver));
                  } else if (val == 'classify') {
                    showCaregiverClassificationDialog(context, caregiver);
                  } else if (val == 'edit') {
                    showDialog(context: context, builder: (_) => AddEditCaregiverDialog(caregiver: caregiver));
                  } else if (val == 'block') {
                    if (caregiver.isBlocked) {
                      await provider.toggleCaregiverBlock(caregiver.id, isBlocked: false);
                    } else {
                      _showBlockDialog(context, provider, caregiver);
                    }
                  } else if (val == 'delete') {
                    _showDeleteDialog(context, provider, caregiver);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'details',
                    child: Row(children: [Icon(Icons.badge_outlined, size: 18, color: AppTheme.primary), SizedBox(width: 8), Text('عرض الملف الكامل', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold))]),
                  ),
                  const PopupMenuItem(
                    value: 'wa_statement',
                    child: Row(children: [Icon(Icons.chat_rounded, size: 18, color: Color(0xFF15803D)), SizedBox(width: 8), Text('إرسال كشف حسابه واتساب 📲', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold))]),
                  ),
                  const PopupMenuItem(
                    value: 'pdf_statement',
                    child: Row(children: [Icon(Icons.picture_as_pdf_rounded, size: 18, color: Color(0xFFB91C1C)), SizedBox(width: 8), Text('طباعة كشف حسابه PDF 📄', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold))]),
                  ),
                  const PopupMenuItem(
                    value: 'preview',
                    child: Row(children: [Icon(Icons.remove_red_eye_rounded, size: 18, color: Color(0xFF4F46E5)), SizedBox(width: 8), Text('دخول ومعاينة شاشته 👁️', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold))]),
                  ),
                  if (canManage && !isZezo) ...[
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'account',
                      child: Row(children: [const Icon(Icons.sms_outlined, size: 18, color: Colors.teal), const SizedBox(width: 8), Text(caregiver.hasLoginAccount ? 'حساب الدخول + SMS' : 'إنشاء حساب دخول + SMS', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.teal))]),
                    ),
                    if (!caregiver.isBlockedOffice)
                      const PopupMenuItem(
                        value: 'classify',
                        child: Row(children: [Icon(Icons.verified_user_outlined, size: 18, color: Color(0xFFD97706)), SizedBox(width: 8), Text('تغيير التصنيف (مرشح / غير مرشح / محظور)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFFB45309)))]),
                      ),
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(children: [Icon(Icons.edit_outlined, size: 18, color: Colors.blue), SizedBox(width: 8), Text('تعديل البيانات', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold))]),
                    ),
                    PopupMenuItem(
                      value: 'block',
                      child: Row(children: [Icon(caregiver.isBlocked ? Icons.check_circle : Icons.block, size: 18, color: caregiver.isBlocked ? Colors.green : Colors.red), const SizedBox(width: 8), Text(caregiver.isBlocked ? 'إلغاء الحظر' : 'حظر لمشاكل', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold))]),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(children: [Icon(Icons.delete_outline, size: 18, color: Colors.red), SizedBox(width: 8), Text('حذف من السجل', style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.red))]),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showExcelExportDialog(
    BuildContext context,
    AppProvider provider, {
    required List<CaregiverModel> filtered,
    required bool hasFilter,
    required String filterLabel,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.table_view_rounded, color: Color(0xFF047857), size: 24),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تنزيل شيت إكسيل لكوادر التمريض',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 15.5, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'يتضمن الشيت كل بيانات الكادر، الملاحظات الكاملة، وهل اشتغل مع الشركة قبل كده وعدد الورديات والحالات السابقة والرصيد الصافي.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  ExportService.exportCaregiversToExcel(provider);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم تنزيل شيت الإكسيل الكامل المنظم (6 أوراق عمل) بنجاح ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      backgroundColor: Color(0xFF047857),
                    ),
                  );
                },
                icon: const Icon(Icons.download_rounded, size: 19),
                label: const Text(
                  'تنزيل السجل الكامل المنظم (6 أوراق عمل)',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF047857),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (hasFilter && filtered.isNotEmpty) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ExportService.exportCaregiversToExcel(
                      provider,
                      filteredOnly: filtered,
                      filterLabel: filterLabel,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('تم تنزيل شيت نتيجة التصفية الحالية (${filtered.length} كادر) بنجاح ✓', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: const Color(0xFF0284C7),
                      ),
                    );
                  },
                  icon: const Icon(Icons.filter_alt_outlined, size: 18),
                  label: Text(
                    'تنزيل نتيجة التصفية الحالية فقط (${filtered.length} كادر)',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0369A1),
                    side: const BorderSide(color: Color(0xFF0284C7)),
                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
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

  Widget _buildStatCard({
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.12) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : Colors.grey.shade300,
            width: isSelected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'Cairo',
                    color: isSelected ? color : Colors.grey.shade700,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.bold,
                  ),
                ),
                Text(
                  count.toString(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo',
                    color: color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterRow({required String title, required List<Widget> chips}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 8),
          child: SizedBox(
            width: 112,
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: Color(0xFF334155),
              ),
            ),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: chips,
          ),
        ),
      ],
    );
  }

  Widget _buildSmartChip({
    required String label,
    IconData? icon,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? activeColor : const Color(0xFFCBD5E1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: isSelected ? Colors.white : activeColor),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : const Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTag({
    required IconData icon,
    required String label,
    required Color color,
    bool bold = false,
    VoidCallback? onTap,
  }) {
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'Cairo',
              color: color,
              fontWeight: bold ? FontWeight.bold : FontWeight.bold,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(Icons.open_in_new, size: 11, color: color),
          ],
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: tag,
      );
    }
    return tag;
  }

  void _showBlockDialog(BuildContext context, AppProvider provider, CaregiverModel caregiver) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.block, color: Colors.red),
              SizedBox(width: 8),
              Expanded(child: Text('حظر مقدم الخدمة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('هل تريد حظر: ${caregiver.name} بسبب مشاكل؟', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'نوع المشكلة وسبب الحظر *',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
            ElevatedButton(
              onPressed: () async {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) return;
                Navigator.pop(ctx);
                await provider.toggleCaregiverBlock(caregiver.id, isBlocked: true, reason: reason);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              child: const Text('تأكيد الحظر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, AppProvider provider, CaregiverModel caregiver) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning, color: Colors.red),
            SizedBox(width: 8),
            Text('تأكيد الحذف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text('هل أنت متأكد من حذف مقدم الخدمة: ${caregiver.name} نهائياً من قاعدة البيانات؟', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.deleteCaregiver(caregiver.id);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('حذف نهائي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showCaregiverLocationDialog(BuildContext context, CaregiverModel rawCaregiver) {
    final dateFormat = ArabicDateFmt.dateTime;
    final provider = context.read<AppProvider>();
    final caregiver = provider.getEffectiveCaregiver(rawCaregiver);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: caregiver.hasLocation ? Colors.green.shade100 : Colors.teal.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.location_on, color: caregiver.hasLocation ? Colors.green.shade800 : Colors.teal.shade800, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الموقع الجغرافي: ${caregiver.name}',
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  Text(
                    'كود: ${caregiver.code} • تليفون: ${caregiver.phone}',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (caregiver.hasLocation) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.check_circle, color: Colors.green, size: 18),
                          SizedBox(width: 6),
                          Text(
                            'تم رصد إحداثيات GPS فعلية عبر هاتف مقدم الخدمة',
                            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF14532D)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'خط العرض: ${caregiver.lastLatitude!.toStringAsFixed(6)}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'خط الطول: ${caregiver.lastLongitude!.toStringAsFixed(6)}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      if (caregiver.lastLocationAccuracy != null)
                        Row(
                          children: [
                            Text(
                              caregiver.lastLocationAccuracy! <= 35
                                  ? '🎯 دقة ممتازة عبر الأقمار الصناعية: ±${caregiver.lastLocationAccuracy!.toStringAsFixed(0)} متر'
                                  : (caregiver.lastLocationAccuracy! <= 100
                                      ? '🟢 دقة جيدة: ±${caregiver.lastLocationAccuracy!.toStringAsFixed(0)} متر'
                                      : '⚠️ دقة تقريبية (شبكة اتصال/مبنى مغلق): ±${caregiver.lastLocationAccuracy!.toStringAsFixed(0)} متر'),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: caregiver.lastLocationAccuracy! <= 50 ? Colors.green.shade800 : Colors.amber.shade900,
                              ),
                            ),
                          ],
                        ),
                      if (caregiver.lastLocationUpdate != null)
                        Text(
                          'آخر توقيت تحديث: ${dateFormat.format(caregiver.lastLocationUpdate!)}',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.bold),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () {
                    LocationService.openMapUrl(caregiver.locationMapsUrl!);
                  },
                  icon: const Icon(Icons.map, size: 18),
                  label: const Text(
                    'فتح الخريطة (إحداثيات GPS المباشرة) 🗺️',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('إعادة ضبط ومسح الموقع المسجل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        content: const Text(
                          'هل تريد مسح إحداثيات هذا الموقع؟\n\nيُستخدم هذا الإجراء إذا تم تسجيل موقع غير دقيق بالخطأ من كمبيوتر الإدارة أثناء المعاينة.',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(c, true),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                            child: const Text('مسح الموقع'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await provider.clearCaregiverLocation(caregiver.id);
                      if (context.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('تم مسح وإعادة ضبط الموقع الجغرافي للممرض بنجاح 🗑️', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            backgroundColor: Colors.blueGrey,
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.delete_sweep_outlined, color: Colors.red, size: 16),
                  label: const Text('مسح هذا الموقع (إذا سُجّل بالخطأ من كمبيوتر الإدارة) 🗑️', style: TextStyle(fontFamily: 'Cairo', color: Colors.red, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.amber, size: 18),
                          SizedBox(width: 6),
                          Text(
                            'لم يسجل إثبات الحضور بالـ GPS من هاتفه بعد',
                            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF78350F)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '💡 كيف يعمل تتبع الممرض؟\n1. يقوم الممرض بفتح حسابه من هاتفه المحمول عند الوصول للحالة.\n2. يضغط على زر "تسجيل حضور الوردية (GPS)".\n3. يلتقط هاتفه إحداثياته الحقيقية ويرسلها للنظام لتظهر هنا فوراً.\n(النظام لا يلتقط موقع الممرض عن بعد دون أن يقوم الممرض بالدخول من هاتفه).',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'المنطقة السكنية المسجلة: ${caregiver.residenceArea.isNotEmpty ? caregiver.residenceArea : "غير محددة"}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (caregiver.isCurrentlyWorking || caregiver.currentClientName != null) ...[
                  ElevatedButton.icon(
                    onPressed: () {
                      final clientName = caregiver.currentClientName ?? '';
                      final client = provider.clients.where((c) => provider.isNurseNameMatch(c.name, clientName)).firstOrNull;
                      final query = client != null && client.address.isNotEmpty ? client.address : clientName;
                      LocationService.openMapUrl('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}');
                    },
                    icon: const Icon(Icons.local_hospital, size: 18),
                    label: Text(
                      'فتح مقر الحالة الحالية على الخريطة (${caregiver.currentClientName ?? "حالة نشطة"}) 🏥',
                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.indigo.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                ElevatedButton.icon(
                  onPressed: () {
                    final query = caregiver.residenceArea.isNotEmpty ? caregiver.residenceArea : caregiver.name;
                    final mapUrl = 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}';
                    LocationService.openMapUrl(mapUrl);
                  },
                  icon: const Icon(Icons.home_outlined, size: 18),
                  label: const Text(
                    'فتح خريطة منطقة السكن المسجلة للممرض 🏠',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
              if (caregiver.hasLoginLocation || caregiver.lastLoginAt != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.login_rounded, color: Color(0xFF16A34A), size: 18),
                          const SizedBox(width: 6),
                          const Text(
                            'موقع وتوقيت تسجيل الدخول للنظام 📍',
                            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF15803D)),
                          ),
                          const Spacer(),
                          if (caregiver.isOnline)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('متواجد الآن 🟢', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (caregiver.lastLoginAt != null)
                        Text(
                          'توقيت الدخول: ${dateFormat.format(caregiver.lastLoginAt!)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      if (caregiver.hasLoginLocation) ...[
                        Text(
                          'إحداثيات الدخول: ${caregiver.lastLoginLatitude!.toStringAsFixed(6)}, ${caregiver.lastLoginLongitude!.toStringAsFixed(6)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                        if (caregiver.lastLoginAccuracy != null)
                          Text(
                            'دقة الرصد: ±${caregiver.lastLoginAccuracy!.toStringAsFixed(0)} متر',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Color(0xFF1E293B), fontWeight: FontWeight.bold),
                          ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: () => LocationService.openMapUrl(caregiver.loginLocationMapsUrl!),
                          icon: const Icon(Icons.map_outlined, size: 16),
                          label: const Text('فتح موقع الدخول على خريطة Google 🗺️', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        const Text(
                          '⚠️ تم الدخول بدون إتاحة إذن تحديد الموقع GPS من الهاتف.',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await provider.loginAsCaregiver(caregiver);
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const NursePortalScreen()),
                    );
                  }
                },
                icon: const Icon(Icons.remove_red_eye_rounded, size: 16),
                label: const Text(
                  'دخول فوري ومعاينة شاشته في البوابة 👁️',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF6366F1),
                  side: const BorderSide(color: Color(0xFF6366F1)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showCaregiverWhatsAppSheet(BuildContext context, AppProvider provider, CaregiverModel caregiver) {
    final daysCount = provider.getNurseDaysCount(caregiver.name);
    final netDue = provider.getNurseElapsedRemainingBalance(caregiver.name);
    final username = (caregiver.loginUsername != null && caregiver.loginUsername!.trim().isNotEmpty)
        ? caregiver.loginUsername!.trim().toUpperCase()
        : (caregiver.code.trim().isNotEmpty ? caregiver.code.trim().toUpperCase() : 'CG-${caregiver.id.substring(caregiver.id.length - 3)}');
    final password = (caregiver.loginPassword != null && caregiver.loginPassword!.trim().isNotEmpty)
        ? caregiver.loginPassword!.trim()
        : '123456';

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF25D366).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.chat_rounded, color: Color(0xFF16A34A), size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('مراسلة مقدم الخدمة: ${caregiver.name}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
                        Text(
                          'كود: ${caregiver.code}${caregiver.phone.trim().isNotEmpty ? " • ${caregiver.phone}" : " • (سيتم اختيار الرقم من واتساب)"}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),
              ListTile(
                leading: const Icon(Icons.link_rounded, color: Color(0xFF1D4ED8)),
                title: const Text('إرسال رابط البرنامج وبيانات الدخول عبر واتساب 🌐', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text('الكود: $username • كلمة المرور: $password + رابط الدخول وفيديو الشرح', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  final text = SmsService.formatCredentialsMessage(
                    nurseName: caregiver.name,
                    username: username,
                    password: password,
                  );
                  WhatsAppService.shareMessage(
                    context: context,
                    phone: caregiver.phone,
                    message: text,
                  );
                  if (!caregiver.hasLoginAccount) {
                    provider.createOrUpdateNurseAccount(
                      caregiver: caregiver,
                      username: username,
                      password: password,
                      sendSms: false,
                    ).catchError((_) => false);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF0F766E)),
                title: const Text('إرسال كشف حساب ومستحقات رسمية عبر واتساب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text(
                  netDue > 0.01
                      ? 'له طرف الشركة: ${netDue.toStringAsFixed(0)} ج.م (منفذ: $daysCount يوم)'
                      : (netDue < -0.01
                          ? 'عليه للشركة (سلف): ${netDue.abs().toStringAsFixed(0)} ج.م (منفذ: $daysCount يوم)'
                          : 'حسابه خالص (0 ج.م) • منفذ: $daysCount يوم'),
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  WhatsAppService.shareDetailedCaregiverStatement(
                    context: context,
                    provider: provider,
                    nurseName: caregiver.name,
                    overridePhone: caregiver.phone,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline_rounded, color: Color(0xFF16A34A)),
                title: const Text('فتح محادثة واتساب عادية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: const Text('مراسلة فورية مباشرة بدون قالب جاهز', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  WhatsAppService.openChat(
                    context: context,
                    phone: caregiver.phone,
                    message: 'مرحباً زميلنا/تنا ${caregiver.name}، بخصوص جدول العمل بإيليت جراند:',
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_library_rounded, color: Color(0xFFD97706)),
                title: const Text('إرسال فيديو شرح التطبيق عبر واتساب 🎥', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: const Text('شرح فيديو لطريقة الدخول، متابعة الحسابات، طلب الفرص، وتثبيت التطبيق', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  final text = SmsService.formatTutorialOnlyMessage(nurseName: caregiver.name);
                  WhatsAppService.shareMessage(
                    context: context,
                    phone: caregiver.phone,
                    message: text,
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _showSelfRegistrationShareDialog(BuildContext context) {
    const registerUrl = 'https://mmhwahdan-ui.github.io/elite-grand/register.html';
    const shortPitch = '🏥 شغلك في التمريض المنزلي مستنيك بأعلى التزام ومواعيد صرف منتظمة!\n'
        'انضم الآن لفريق *شركة إيليت جراند للتمريض المنزلي* وسجّل بياناتك في دقيقة واحدة واحصل على كودك وحسابك فوراً لمتابعة فرص الحالات القريبة منك وحساباتك بشفافية كاملة:\n\n'
        '👇 رابط التسجيل الفوري:\n$registerUrl\n\n'
        '✅ حالات يومية مستمرة (12 ساعة / 24 ساعة)\n'
        '✅ صرف مستحقات منتظم وشفافية كاملة لحسابك على الموبايل\n'
        '✅ أولوية ترشيح للحالات الأقرب لسكنك\n'
        '⚡ التسجيل مجاني 100% — احجز كودك الآن!';

    const facebookPitch = '🩺 *فرص عمل مستمرة وفورية لطاقم التمريض المنزلي ومرافقي المسنين (ذكور وإناث)!*\n\n'
        'تعلن *شركة إيليت جراند للتمريض المنزلي والرعاية الصحية* عن فتح باب الانضمام لقاعدة بيانات الكوادر التمريضية المتميزة لتغطية حالات يومية جديدة في مختلف المناطق.\n\n'
        '✨ *مميزات العمل مع إيليت جراند:*\n'
        '• توفير حالات مستمرة (ورديات 12 ساعة أو إقامة 24 ساعة) حسب اختيارك.\n'
        '• تطبيق خاص بك على الموبايل لمتابعة وردياتك ومستحقاتك المالية أولاً بأول بشفافية تامة.\n'
        '• إشعارات فورية بفرص الحالات الجديدة القريبة من سكنك لتختار الأنسب لك.\n'
        '• انتظام تام في صرف المستحقات وتقدير كامل لطاقم التمريض.\n\n'
        '📲 *سجّل بياناتك الآن في أقل من دقيقة واحصل على كودك الرسمي فوراً:*\n'
        '$registerUrl\n\n'
        '⚠️ (التسجيل للكوادر الجديدة فقط — المتكودون مسبقاً يدخلون بكودهم الحالي).';

    void copyText(String text, String label) {
      Clipboard.setData(ClipboardData(text: text));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم نسخ $label بنجاح 📋', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: const Color(0xFF0F766E),
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.campaign_rounded, color: Color(0xFFD97706)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'رابط وإعلان تسجيل مقدمي الخدمة الجدد 📢',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('🌐 رابط التسجيل المباشر (يعمل 24 ساعة):', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                        const SizedBox(height: 4),
                        const SelectableText(registerUrl, style: TextStyle(fontSize: 12, color: Color(0xFF0F766E), fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: () => copyText(registerUrl, 'رابط التسجيل المباشر'),
                          icon: const Icon(Icons.link_rounded, size: 16),
                          label: const Text('نسخ الرابط فقط', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('💬 نص إعلاني مختصر (مثالي للواتساب والاستوري):', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
                    child: const SelectableText(shortPitch, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, height: 1.5, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: () => copyText(shortPitch, 'إعلان الواتساب المختصر'),
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text('نسخ إعلان الواتساب + الرابط 📋', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 14),
                  const Text('📣 نص إعلاني احترافي (مثالي لجروبات فيسبوك والتمريض):', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
                    child: const SelectableText(facebookPitch, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, height: 1.5, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: () => copyText(facebookPitch, 'إعلان فيسبوك التفصيلي'),
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text('نسخ إعلان فيسبوك + الرابط 📋', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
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
          ],
        ),
      ),
    );
  }
}