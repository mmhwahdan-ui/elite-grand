import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

/// تطبيع سريع للبحث بالاسم العربي أو رقم التليفون أو الرقم القومي أو الكود
String normalizeUniversalSearch(String raw) {
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
  final buf = StringBuffer();
  for (int i = 0; i < raw.length; i++) {
    final ch = raw[i];
    final a = arabicDigits.indexOf(ch);
    if (a != -1) {
      buf.write(a);
      continue;
    }
    final p = persianDigits.indexOf(ch);
    if (p != -1) {
      buf.write(p);
      continue;
    }
    buf.write(ch);
  }
  return buf
      .toString()
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
}

/// هل يطابق كادر التمريض نص البحث (بالاسم / رقم التليفون / الرقم القومي / الكود / اسم الحالة)؟
bool matchesCaregiverQuery({
  required String query,
  required String nurseName,
  CaregiverModel? caregiver,
  String? activeClientName,
}) {
  final q = normalizeUniversalSearch(query);
  if (q.isEmpty) return true;
  final qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');

  final nameNorm = normalizeUniversalSearch(nurseName);
  if (nameNorm.contains(q)) return true;

  if (activeClientName != null && activeClientName.isNotEmpty) {
    if (normalizeUniversalSearch(activeClientName).contains(q)) return true;
  }

  if (caregiver != null) {
    if (normalizeUniversalSearch(caregiver.code).contains(q)) return true;
    if (normalizeUniversalSearch(caregiver.name).contains(q)) return true;
    if (normalizeUniversalSearch(caregiver.residenceArea).contains(q)) return true;
    if (normalizeUniversalSearch(caregiver.address).contains(q)) return true;
    if (caregiver.currentClientName != null &&
        normalizeUniversalSearch(caregiver.currentClientName!).contains(q)) {
      return true;
    }
    if (qDigits.isNotEmpty) {
      final phoneDigits = normalizeUniversalSearch(caregiver.phone).replaceAll(RegExp(r'[^0-9]'), '');
      final nidDigits = normalizeUniversalSearch(caregiver.nationalId).replaceAll(RegExp(r'[^0-9]'), '');
      if (phoneDigits.contains(qDigits)) return true;
      if (nidDigits.contains(qDigits)) return true;
    }
  }
  return false;
}

/// هل يطابق العميل نص البحث (بالاسم / رقم التليفون / العنوان / اسم الممرض المسند)؟
bool matchesClientQuery({
  required String query,
  required ClientModel client,
  CaregiverModel? assignedCaregiver,
}) {
  final q = normalizeUniversalSearch(query);
  if (q.isEmpty) return true;
  final qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');

  if (normalizeUniversalSearch(client.name).contains(q)) return true;
  if (normalizeUniversalSearch(client.address).contains(q)) return true;
  if (client.nurseAssigned != null &&
      normalizeUniversalSearch(client.nurseAssigned!).contains(q)) {
    return true;
  }
  if (qDigits.isNotEmpty) {
    final phoneDigits = normalizeUniversalSearch(client.phone).replaceAll(RegExp(r'[^0-9]'), '');
    if (phoneDigits.contains(qDigits)) return true;
  }
  if (assignedCaregiver != null) {
    return matchesCaregiverQuery(
      query: query,
      nurseName: assignedCaregiver.name,
      caregiver: assignedCaregiver,
    );
  }
  return false;
}

/// حقل اختيار مقدم خدمة (ممرض/جليس) إجباري أو اختياري مع بحث فوري بالاسم / التليفون / الرقم القومي / الكود
/// لا يختار أي ممرض تلقائياً أبداً لتفادي تسجيل حركات على ممرض خاطئ!
class SearchableCaregiverPickerField extends StatelessWidget {
  final String? selectedNurseName;
  final ValueChanged<String?> onSelected;
  final String labelText;
  final String hintText;
  final bool isRequired;
  final bool showError;
  final bool allowClear;
  final bool includeBlocked;

  const SearchableCaregiverPickerField({
    super.key,
    required this.selectedNurseName,
    required this.onSelected,
    this.labelText = 'اختر مقدم الخدمة (التمريض / الجليس) *',
    this.hintText = 'اضغط للبحث بالاسم أو رقم التليفون أو الرقم القومي...',
    this.isRequired = true,
    this.showError = false,
    this.allowClear = false,
    this.includeBlocked = false,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final hasSelection = selectedNurseName != null && selectedNurseName!.trim().isNotEmpty;
    final cg = hasSelection ? provider.findCaregiverByName(selectedNurseName!) : null;
    final activeCase = hasSelection ? provider.getCaregiverCurrentCase(selectedNurseName!) : null;

    return InkWell(
      onTap: () async {
        final picked = await showSearchableCaregiverPickerDialog(
          context: context,
          initialSelected: selectedNurseName,
          includeBlocked: includeBlocked,
        );
        if (picked != null) {
          onSelected(picked);
        }
      },
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: labelText,
          labelStyle: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            color: showError ? Colors.red.shade700 : null,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: showError ? Colors.red.shade700 : Colors.grey.shade400),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: showError
                  ? Colors.red.shade700
                  : (hasSelection ? const Color(0xFF0F766E) : Colors.grey.shade400),
              width: showError || hasSelection ? 1.5 : 1,
            ),
          ),
          errorText: showError ? '⚠️ يجب تحديد اسم مقدم الخدمة أولاً — لا يُسمح بحفظ المعاملة بدونه' : null,
          errorStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11),
          prefixIcon: Icon(
            Icons.medical_services_rounded,
            color: showError ? Colors.red.shade700 : (hasSelection ? const Color(0xFF0F766E) : Colors.blueGrey),
          ),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (allowClear && hasSelection)
                IconButton(
                  tooltip: 'مسح الاختيار',
                  icon: const Icon(Icons.close_rounded, size: 18, color: Colors.red),
                  onPressed: () => onSelected(null),
                ),
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.search_rounded, size: 20, color: AppTheme.primary),
              ),
            ],
          ),
          filled: true,
          fillColor: hasSelection ? const Color(0xFFF0FDFA) : Colors.white,
        ),
        child: hasSelection
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${selectedNurseName!}${cg != null && cg.code.isNotEmpty ? " (${cg.code})" : ""}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (cg != null || activeCase != null)
                    Text(
                      [
                        if (activeCase != null && activeCase.isNotEmpty) '🩺 يعمل عند: $activeCase',
                        if (cg != null && cg.phone.isNotEmpty) '📞 ${cg.phone}',
                        if (cg != null && cg.nationalId.isNotEmpty) '🪪 ${cg.nationalId}',
                      ].join(' • '),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF475569),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              )
            : Text(
                hintText,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: showError ? Colors.red.shade600 : Colors.grey.shade600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
      ),
    );
  }
}

/// حقل اختيار عميل مع بحث فوري بالاسم / رقم التليفون / العنوان / الممرض المسند
/// لا يختار أي عميل تلقائياً أبداً!
class SearchableClientPickerField extends StatelessWidget {
  final String? selectedClientId;
  final ValueChanged<String?> onSelected;
  final List<ClientModel>? customClients;
  final String labelText;
  final String hintText;
  final bool isRequired;
  final bool showError;
  final bool allowClear;

  const SearchableClientPickerField({
    super.key,
    required this.selectedClientId,
    required this.onSelected,
    this.customClients,
    this.labelText = 'اختر العميل / الحالة *',
    this.hintText = 'اضغط للبحث باسم العميل أو رقم التليفون أو الممرض...',
    this.isRequired = true,
    this.showError = false,
    this.allowClear = false,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final pool = customClients ?? provider.clients;
    final ClientModel? selected = (selectedClientId != null && selectedClientId!.isNotEmpty)
        ? pool.where((c) => c.id == selectedClientId).firstOrNull
        : null;
    final hasSelection = selected != null;

    return InkWell(
      onTap: () async {
        final picked = await showSearchableClientPickerDialog(
          context: context,
          clients: pool,
          initialSelectedId: selectedClientId,
        );
        if (picked != null) {
          onSelected(picked);
        }
      },
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: labelText,
          labelStyle: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            color: showError ? Colors.red.shade700 : null,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: showError ? Colors.red.shade700 : Colors.grey.shade400),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: showError
                  ? Colors.red.shade700
                  : (hasSelection ? const Color(0xFF059669) : Colors.grey.shade400),
              width: showError || hasSelection ? 1.5 : 1,
            ),
          ),
          errorText: showError ? '⚠️ يجب تحديد اسم العميل / الحالة أولاً — لا يُسمح بحفظ المعاملة بدونه' : null,
          errorStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11),
          prefixIcon: Icon(
            Icons.person_rounded,
            color: showError ? Colors.red.shade700 : (hasSelection ? const Color(0xFF059669) : Colors.blueGrey),
          ),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (allowClear && hasSelection)
                IconButton(
                  tooltip: 'مسح الاختيار',
                  icon: const Icon(Icons.close_rounded, size: 18, color: Colors.red),
                  onPressed: () => onSelected(null),
                ),
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.search_rounded, size: 20, color: AppTheme.primary),
              ),
            ],
          ),
          filled: true,
          fillColor: hasSelection ? const Color(0xFFECFDF5) : Colors.white,
        ),
        child: hasSelection
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    selected.name,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [
                      if (selected.dailyPrice > 0) '${selected.dailyPrice.toStringAsFixed(0)} ج/يوم',
                      if ((selected.nurseAssigned ?? '').isNotEmpty) 'التمريض: ${selected.nurseAssigned}',
                      if (selected.phone.isNotEmpty) '📞 ${selected.phone}',
                    ].join(' • '),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF475569),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              )
            : Text(
                hintText,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: showError ? Colors.red.shade600 : Colors.grey.shade600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
      ),
    );
  }
}

/// نافذة البحث الشامل لاختيار مقدم خدمة (بالاسم / رقم التليفون / الرقم القومي / الكود / الحالة)
Future<String?> showSearchableCaregiverPickerDialog({
  required BuildContext context,
  String? initialSelected,
  bool includeBlocked = false,
}) {
  final searchCtrl = TextEditingController();
  bool activeOnly = false;

  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final provider = ctx.watch<AppProvider>();
        final query = searchCtrl.text.trim();

        // Build unified deduplicated candidate list (active working nurses first!)
        final allNames = provider.allNurseNames;
        final List<({String name, CaregiverModel? cg, String? activeClient, bool isActive})> items = [];
        for (final name in allNames) {
          final cg = provider.findCaregiverByName(name);
          if (!includeBlocked && cg != null && (cg.isBlocked || cg.isBlockedOffice)) continue;
          final activeCase = provider.getCaregiverCurrentCase(name);
          final isWorking = (activeCase != null && activeCase.isNotEmpty) || (cg?.isCurrentlyWorking == true);
          if (activeOnly && !isWorking) continue;
          if (!matchesCaregiverQuery(
            query: query,
            nurseName: name,
            caregiver: cg,
            activeClientName: activeCase,
          )) {
            continue;
          }
          items.add((name: name, cg: cg, activeClient: activeCase, isActive: isWorking));
        }

        items.sort((a, b) {
          if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
          return a.name.compareTo(b.name);
        });

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: const BoxDecoration(
                      color: AppTheme.primary,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.person_search_rounded, color: AppTheme.accentBright, size: 22),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'بحث واختيار مقدم الخدمة (الاسم / التليفون / القومي)',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Colors.white),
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
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    child: Column(
                      children: [
                        TextField(
                          controller: searchCtrl,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'اكتب الاسم أو رقم التليفون أو الرقم القومي أو الكود...',
                            hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: query.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      searchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            isDense: true,
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                          ),
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            FilterChip(
                              selected: activeOnly,
                              label: const Text('العاملون بحالات نشطة الآن فقط', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                              selectedColor: const Color(0xFFCCFBF1),
                              onSelected: (v) => setState(() => activeOnly = v),
                            ),
                            const Spacer(),
                            Text(
                              'النتائج: ${items.length}',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: items.isEmpty
                        ? const Center(
                            child: Text(
                              'لا يوجد مقدم خدمة مطابق لبحثك',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(10),
                            itemCount: items.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 6),
                            itemBuilder: (_, idx) {
                              final item = items[idx];
                              final isSel = initialSelected != null &&
                                  normalizeUniversalSearch(initialSelected) == normalizeUniversalSearch(item.name);
                              final cg = item.cg;
                              return InkWell(
                                onTap: () => Navigator.pop(ctx, item.name),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isSel ? const Color(0xFFECFDF5) : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isSel
                                          ? const Color(0xFF10B981)
                                          : (item.isActive ? const Color(0xFF99F6E4) : const Color(0xFFE2E8F0)),
                                      width: isSel ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 17,
                                        backgroundColor: item.isActive ? const Color(0xFF0F766E) : Colors.blueGrey.shade100,
                                        child: Icon(
                                          Icons.medical_services_rounded,
                                          size: 16,
                                          color: item.isActive ? Colors.white : Colors.blueGrey.shade700,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    item.name,
                                                    style: const TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w900,
                                                      color: Color(0xFF0F172A),
                                                    ),
                                                  ),
                                                ),
                                                if (cg != null && cg.code.isNotEmpty)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: Colors.blueGrey.shade50,
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      cg.code,
                                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 2,
                                              children: [
                                                if (item.activeClient != null && item.activeClient!.isNotEmpty)
                                                  Text(
                                                    '🟢 يعمل عند: ${item.activeClient}',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF059669)),
                                                  ),
                                                if (cg != null && cg.phone.isNotEmpty)
                                                  Text(
                                                    '📞 ${cg.phone}',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                                  ),
                                                if (cg != null && cg.nationalId.isNotEmpty)
                                                  Text(
                                                    '🪪 ${cg.nationalId}',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSel) const Icon(Icons.check_circle, color: Color(0xFF059669), size: 20),
                                    ],
                                  ),
                                ),
                              );
                            },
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

/// نافذة البحث الشامل لاختيار عميل / حالة (بالاسم / رقم التليفون / العنوان / الممرض المسند)
Future<String?> showSearchableClientPickerDialog({
  required BuildContext context,
  required List<ClientModel> clients,
  String? initialSelectedId,
}) {
  final searchCtrl = TextEditingController();
  bool activeOnly = false;

  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final provider = ctx.watch<AppProvider>();
        final query = searchCtrl.text.trim();

        final filtered = clients.where((c) {
          if (activeOnly && c.status != 'active' && c.id != 'cli_quick_visit') return false;
          final assignedCg = (c.nurseAssigned ?? '').isNotEmpty
              ? provider.findCaregiverByName(c.nurseAssigned!)
              : null;
          return matchesClientQuery(
            query: query,
            client: c,
            assignedCaregiver: assignedCg,
          );
        }).toList()
          ..sort((a, b) {
            final aAct = a.status == 'active' ? 0 : 1;
            final bAct = b.status == 'active' ? 0 : 1;
            if (aAct != bAct) return aAct.compareTo(bAct);
            return a.name.compareTo(b.name);
          });

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: const BoxDecoration(
                      color: Color(0xFF0F766E),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search_rounded, color: Colors.white, size: 22),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'بحث واختيار العميل / الحالة (الاسم / التليفون / الممرض)',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900, color: Colors.white),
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
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    child: Column(
                      children: [
                        TextField(
                          controller: searchCtrl,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'ابحث باسم العميل أو رقم التليفون أو العنوان أو اسم/قومي الممرض...',
                            hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5),
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: query.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      searchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            isDense: true,
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                          ),
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            FilterChip(
                              selected: activeOnly,
                              label: const Text('الحالات النشطة فقط', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                              selectedColor: const Color(0xFFDCFCE7),
                              onSelected: (v) => setState(() => activeOnly = v),
                            ),
                            const Spacer(),
                            Text(
                              'النتائج: ${filtered.length}',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(
                            child: Text(
                              'لا يوجد عميل مطابق لبحثك',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(10),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 6),
                            itemBuilder: (_, idx) {
                              final c = filtered[idx];
                              final isSel = initialSelectedId == c.id;
                              final isAct = c.status == 'active';
                              return InkWell(
                                onTap: () => Navigator.pop(ctx, c.id),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isSel ? const Color(0xFFECFDF5) : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isSel
                                          ? const Color(0xFF059669)
                                          : (isAct ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0)),
                                      width: isSel ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 17,
                                        backgroundColor: isAct ? const Color(0xFF059669) : Colors.grey.shade300,
                                        child: Icon(
                                          Icons.person_rounded,
                                          size: 17,
                                          color: isAct ? Colors.white : Colors.grey.shade700,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    c.name,
                                                    style: const TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w900,
                                                      color: Color(0xFF0F172A),
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                  decoration: BoxDecoration(
                                                    color: isAct ? const Color(0xFFDCFCE7) : Colors.grey.shade100,
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    c.statusArabic,
                                                    style: TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w900,
                                                      color: isAct ? const Color(0xFF166534) : Colors.blueGrey,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 2,
                                              children: [
                                                if ((c.nurseAssigned ?? '').isNotEmpty)
                                                  Text(
                                                    '🩺 ${c.nurseAssigned}',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                                                  ),
                                                if (c.phone.isNotEmpty)
                                                  Text(
                                                    '📞 ${c.phone}',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                                  ),
                                                if (c.dailyPrice > 0)
                                                  Text(
                                                    '💰 ${c.dailyPrice.toStringAsFixed(0)} ج/يوم',
                                                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSel) const Icon(Icons.check_circle, color: Color(0xFF059669), size: 20),
                                    ],
                                  ),
                                ),
                              );
                            },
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
