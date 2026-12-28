import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';

/// نافذة سريعة لتغيير تصنيف مقدم الخدمة مباشرة من على كارته (متاحة لـ أ/ شيماء و أ/ وهدان):
/// مرشح ↔ مقدم خدمة جديد ↔ غير مرشح ↔ محظور (البلوك العام) والعكس، مع كتابة الأسباب والملاحظات
Future<void> showCaregiverClassificationDialog(
  BuildContext context,
  CaregiverModel caregiver,
) {
  return showDialog(
    context: context,
    builder: (_) => _CaregiverClassificationDialog(caregiver: caregiver),
  );
}

class _CaregiverClassificationDialog extends StatefulWidget {
  final CaregiverModel caregiver;

  const _CaregiverClassificationDialog({required this.caregiver});

  @override
  State<_CaregiverClassificationDialog> createState() => _CaregiverClassificationDialogState();
}

class _CaregiverClassificationDialogState extends State<_CaregiverClassificationDialog> {
  // 'new_caregiver' | 'recommended' | 'not_recommended' | 'blocked'
  late String _status;
  late TextEditingController _reasonCtrl;
  late TextEditingController _notesCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.caregiver;
    if (c.isBlocked) {
      _status = 'blocked';
      _reasonCtrl = TextEditingController(text: c.blockReason ?? '');
    } else if (c.isNotRecommended) {
      _status = 'not_recommended';
      _reasonCtrl = TextEditingController(text: c.notRecommendedReason ?? '');
    } else if (c.isRecommended) {
      _status = 'recommended';
      _reasonCtrl = TextEditingController(text: c.recommendationNote ?? '');
    } else {
      _status = 'new_caregiver';
      _reasonCtrl = TextEditingController();
    }
    _notesCtrl = TextEditingController(text: c.notes ?? '');
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _selectStatus(String nextStatus) {
    final c = widget.caregiver;
    setState(() {
      _status = nextStatus;
      if (nextStatus == 'blocked' && _reasonCtrl.text.trim().isEmpty && (c.blockReason ?? '').isNotEmpty) {
        _reasonCtrl.text = c.blockReason!;
      } else if (nextStatus == 'not_recommended' && _reasonCtrl.text.trim().isEmpty && (c.notRecommendedReason ?? '').isNotEmpty) {
        _reasonCtrl.text = c.notRecommendedReason!;
      } else if (nextStatus == 'recommended' && _reasonCtrl.text.trim().isEmpty && (c.recommendationNote ?? '').isNotEmpty) {
        _reasonCtrl.text = c.recommendationNote!;
      }
    });
  }

  String get _reasonLabel {
    switch (_status) {
      case 'recommended':
        return 'سبب الترشيح / مميزات الكادر';
      case 'not_recommended':
        return 'سبب عدم الترشيح';
      case 'blocked':
        return 'سبب الحظر / المشكلة *';
      default:
        return 'ملاحظة التغيير (اختياري)';
    }
  }

  String get _reasonHint {
    switch (_status) {
      case 'recommended':
        return 'مثال: كويسة - مش خاينة - بتسد دروبات...';
      case 'not_recommended':
        return 'مثال: طماعة / غير ملتزمة بالمواعيد / ملاحظة تعامل...';
      case 'blocked':
        return 'مثال: مشكلة مع الحالة / عدم أمانة / ترك الحالة فجأة...';
      default:
        return 'مثال: تم فك الحظر / إعادة للتقييم كمقدم خدمة جديد...';
    }
  }

  Color get _headerColor {
    switch (_status) {
      case 'recommended':
        return const Color(0xFFD97706);
      case 'not_recommended':
        return const Color(0xFFEA580C);
      case 'blocked':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFF0284C7);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.caregiver;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  color: _headerColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user_rounded, color: Colors.white, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'تصنيف وحالة مقدم الخدمة',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                          Text(
                            '${c.name} (${c.code})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.white70, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),

              // Body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'اختر التصنيف المطلوب (يمكنك التبديل بين جميع الحالات والعكس):',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                      ),
                      const SizedBox(height: 10),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 2.35,
                        children: [
                          _buildOptionTile(
                            value: 'recommended',
                            title: 'مرشح وموثوق',
                            subtitle: 'نخبة الكوادر المجربة',
                            icon: Icons.star_rounded,
                            color: const Color(0xFFD97706),
                          ),
                          _buildOptionTile(
                            value: 'new_caregiver',
                            title: 'مقدم خدمة جديد',
                            subtitle: 'عادي / فك حظر أو إلغاء',
                            icon: Icons.fiber_new_rounded,
                            color: const Color(0xFF0284C7),
                          ),
                          _buildOptionTile(
                            value: 'not_recommended',
                            title: 'غير مرشح',
                            subtitle: 'لا يُرشح مع حفظ السبب',
                            icon: Icons.thumb_down_alt_rounded,
                            color: const Color(0xFFEA580C),
                          ),
                          _buildOptionTile(
                            value: 'blocked',
                            title: 'محظور (البلوك العام)',
                            subtitle: 'القائمة السوداء بمشاكل',
                            icon: Icons.block_rounded,
                            color: const Color(0xFFB91C1C),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _reasonCtrl,
                        maxLines: 2,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: _reasonLabel,
                          hintText: _reasonHint,
                          prefixIcon: Icon(Icons.edit_note_rounded, color: _headerColor),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                        decoration: InputDecoration(
                          labelText: 'ملاحظات عامة على ملف الكادر',
                          prefixIcon: const Icon(Icons.notes_rounded, color: Colors.blueGrey),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Footer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  border: Border(top: BorderSide(color: Colors.grey.shade300)),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.save_rounded, size: 17),
                      label: Text(
                        _saving ? 'جارٍ الحفظ...' : 'حفظ التصنيف',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _headerColor,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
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

  Widget _buildOptionTile({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    final isSelected = _status == value;
    return InkWell(
      onTap: () => _selectStatus(value),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.14) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : const Color(0xFFCBD5E1),
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: isSelected ? color : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final reason = _reasonCtrl.text.trim();
    if (_status == 'blocked' && reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى كتابة سبب الحظر قبل نقل الكادر للبلوك العام', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await context.read<AppProvider>().updateCaregiverClassification(
            caregiverId: widget.caregiver.id,
            status: _status,
            reason: reason,
            notes: _notesCtrl.text.trim(),
          );
      if (mounted) {
        Navigator.pop(context);
        final statusArabic = switch (_status) {
          'recommended' => 'مرشح وموثوق',
          'not_recommended' => 'غير مرشح',
          'blocked' => 'محظور (البلوك العام)',
          _ => 'مقدم خدمة جديد',
        };
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تحديث تصنيف «${widget.caregiver.name}» إلى: $statusArabic بنجاح',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: _headerColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
        );
      }
    }
  }
}
