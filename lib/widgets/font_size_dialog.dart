import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

/// نافذة التحكم الفوري في حجم خط النظام بالكامل (تُحفظ تلقائياً على الجهاز لكل مستخدم)
class FontSizeDialog extends StatelessWidget {
  const FontSizeDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final scale = provider.fontScale;
    final pct = (scale * 100).round();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: const BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.format_size_rounded, color: Color(0xFF00D09C), size: 22),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'التحكم في حجم الخط 🅰️',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            Text(
                              'يتطبق فوراً على كامل البرنامج ويُحفظ تلقائياً على جهازك',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFCCFBF1)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Live Sample Preview Box
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'معاينة فورية — الحجم الحالي: $pct%',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: AppTheme.primary),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'إيليت هوم كير للتمريض المنزلي • رصيد الخزينة: 65,111 ج.م • الحالات النشطة والتقارير واضحة ومريحة للعين.',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 4 Quick Presets
                      const Text(
                        'اختر مستوى جاهز:',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.primary),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _presetChip(provider, 'صغير (90%)', 0.90),
                          _presetChip(provider, 'عادي (100%)', 1.00),
                          _presetChip(provider, 'كبير (112%)', 1.12),
                          _presetChip(provider, 'كبير جداً (125%)', 1.25),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Fine-grained - / Slider / + Control
                      Row(
                        children: [
                          IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: const Color(0xFFE2E8F0), foregroundColor: AppTheme.primary),
                            onPressed: scale > 0.86 ? () => provider.setFontScale(scale - 0.05) : null,
                            icon: const Icon(Icons.remove_rounded),
                            tooltip: 'تصغير الخط',
                          ),
                          Expanded(
                            child: Slider(
                              value: scale.clamp(0.85, 1.30),
                              min: 0.85,
                              max: 1.30,
                              divisions: 9,
                              activeColor: const Color(0xFF0F766E),
                              label: '$pct%',
                              onChanged: (v) => provider.setFontScale(v),
                            ),
                          ),
                          IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
                            onPressed: scale < 1.29 ? () => provider.setFontScale(scale + 0.05) : null,
                            icon: const Icon(Icons.add_rounded),
                            tooltip: 'تكبير الخط',
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Footer buttons
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => provider.setFontScale(1.0),
                              child: const Text('الوضع الافتراضي (100%)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
                              onPressed: () => Navigator.pop(context),
                              child: const Text('تم ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _presetChip(AppProvider provider, String label, double targetScale) {
    final isSelected = (provider.fontScale - targetScale).abs() < 0.025;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: isSelected ? Colors.white : AppTheme.primary,
        ),
      ),
      selected: isSelected,
      selectedColor: const Color(0xFF0F766E),
      backgroundColor: const Color(0xFFF1F5F9),
      onSelected: (_) => provider.setFontScale(targetScale),
    );
  }
}
