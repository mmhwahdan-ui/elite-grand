import 'package:flutter/material.dart';

/// رسومات مصغّرة ومطابقة لشاشات برنامج إيليت هوم كير
/// مع تحديد الزر المطلوب بإطار أحمر ساطع + سهم + أرقام الخطوات الحمراء التفاعلية!
class GuideVisualScreen extends StatelessWidget {
  final String screenKey;
  final String activeTargetKey;
  final List<String> allStepTargets;
  final ValueChanged<int>? onTapStepIndex;

  const GuideVisualScreen({
    super.key,
    required this.screenKey,
    required this.activeTargetKey,
    required this.allStepTargets,
    this.onTapStepIndex,
  });

  int _stepNumberFor(String key) {
    final idx = allStepTargets.indexOf(key);
    return idx == -1 ? 0 : idx + 1;
  }

  /// غلاف التعليم الأحمر الساطع على أي زر أو كارت في الصورة!
  Widget _mark(String key, Widget child, {bool fillWidth = false}) {
    final isActive = key == activeTargetKey;
    final stepNum = _stepNumberFor(key);
    final idx = allStepTargets.indexOf(key);

    Widget content = child;
    if (isActive || stepNum > 0) {
      content = InkWell(
        onTap: idx != -1 && onTapStepIndex != null ? () => onTapStepIndex!(idx) : null,
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: fillWidth ? double.infinity : null,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isActive ? const Color(0xFFDC2626) : const Color(0xFFEF4444).withValues(alpha: 0.65),
                  width: isActive ? 2.8 : 1.5,
                ),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.38),
                          blurRadius: 10,
                          spreadRadius: 1.5,
                        ),
                      ]
                    : null,
              ),
              child: child,
            ),
            // رقم الخطوة بالدائرة الحمراء
            if (stepNum > 0)
              Positioned(
                top: -10,
                right: -8,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: isActive ? 7 : 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white, width: 1.5),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 4),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$stepNum',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1),
                      ),
                      if (isActive) ...[
                        const SizedBox(width: 3),
                        const Text(
                          'اضغط هنا',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return content;
  }

  Widget _mockFrame({required String windowTitle, required Widget body, List<Widget>? topButtons}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF94A3B8), width: 1.3),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Miniature Elite Grand Navy AppBar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            color: const Color(0xFF0B192C),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0xFF00D09C), borderRadius: BorderRadius.circular(6)),
                      child: const Text('EG', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF060B14))),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      windowTitle,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ],
                ),
                if (topButtons != null && topButtons.isNotEmpty)
                  Wrap(spacing: 6, runSpacing: 6, children: topButtons),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: body,
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, Color bg, {Color fg = Colors.white, IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 4)],
          Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: fg)),
        ],
      ),
    );
  }

  Widget _miniKpi(String title, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: accent)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    switch (screenKey) {
      case 'home_desktop':
        return _buildHomeDesktop();
      case 'quick_tx':
        return _buildQuickTx();
      case 'client_card':
        return _buildClientCard();
      case 'swap_dialog':
        return _buildSwapDialog();
      case 'shift_ledger':
        return _buildShiftLedger();
      case 'caregivers_dir':
        return _buildCaregiversDir();
      case 'dues_requests':
        return _buildDuesRequests();
      case 'financial_panel':
        return _buildFinancialPanel();
      case 'treasury_summary':
        return _buildTreasurySummary();
      case 'nurse_portal':
        return _buildNursePortal();
      case 'smart_assistant':
        return _buildSmartAssistant();
      default:
        return _buildHomeDesktop();
    }
  }

  // 1. الشاشة الرئيسية وكروت النتائج
  Widget _buildHomeDesktop() {
    return _mockFrame(
      windowTitle: 'إيليت هوم كير — الشاشة الرئيسية',
      topButtons: [
        _pill('⚙️ القواعد المالية', const Color(0xFF0F766E)),
        _pill('📋 ملخص اليوم', const Color(0xFF92400E)),
        _pill('📖 الدليل', const Color(0xFF1E3A5F)),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              _mark('btn_quick_tx', _pill('⚡ تسجيل حركة سريعة', const Color(0xFF00A87E))),
              _mark('btn_pull_cloud', _pill('☁️ سحب السحابة', Colors.white, fg: const Color(0xFF0F172A))),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _mark('card_treasury', _miniKpi('رصيد الخزينة والبنك', '48,264 ج.م', const Color(0xFF0A2540)), fillWidth: true)),
              const SizedBox(width: 8),
              Expanded(child: _miniKpi('الحالات النشطة', '10 حالات نشطة', const Color(0xFF0F766E))),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _mark('card_cycle_profit', _miniKpi('صافي ربح الدورة الحالية', '+7,821 ج.م', const Color(0xFF047857)), fillWidth: true)),
              const SizedBox(width: 8),
              Expanded(child: _mark('card_dist_profit', _miniKpi('الربح القابل للتوزيع', 'كاش حر للتوزيع', const Color(0xFF6D28D9)), fillWidth: true)),
            ],
          ),
        ],
      ),
    );
  }

  // 2. تسجيل حركة سريعة
  Widget _buildQuickTx() {
    return _mockFrame(
      windowTitle: '⚡ تسجيل حركة سريعة (اعتماد وصرف فوري)',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _mark(
            'tx_type_chips',
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _pill('💰 تحصيل عميل', const Color(0xFF059669)),
                _pill('👩‍⚕️ حساب تمريض', const Color(0xFF0F766E)),
                _pill('💵 سلفة تمريض', const Color(0xFFD97706)),
                _pill('📈 مصروف / دعاية', const Color(0xFFDC2626)),
              ],
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 12),
          _mark(
            'tx_entity_picker',
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF94A3B8))),
              child: const Row(
                children: [
                  Icon(Icons.search_rounded, size: 16, color: Color(0xFF0F766E)),
                  SizedBox(width: 6),
                  Expanded(child: Text('ابحث عن العميل أو الممرض (بالاسم أو الموبايل أو الرقم القومي)...', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                ],
              ),
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          _mark(
            'tx_amount_channel',
            Row(
              children: [
                Expanded(child: _miniKpi('المبلغ (ج.م)', '2,400 ج.م', const Color(0xFF0A2540))),
                const SizedBox(width: 8),
                Expanded(child: _miniKpi('الخزينة', '🏦 بنك / إنستاباي', const Color(0xFF1D4ED8))),
              ],
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _mark('tx_save_btn', _pill('✓ اعتماد وحفظ الحركة', const Color(0xFF0A2540))),
          ),
        ],
      ),
    );
  }

  // 3. ملف وكارت العميل
  Widget _buildClientCard() {
    return _mockFrame(
      windowTitle: 'ملف الحالة: منال (إقامة 24 ساعة • 500 ج/يوم)',
      topButtons: [
        _mark('btn_client_adjust', _pill('⚖️ ضبط الرصيد', const Color(0xFF1D4ED8))),
        _mark('btn_client_dates', _pill('⚙️ التواريخ والوضع', const Color(0xFFD97706))),
        _mark('btn_client_swap', _pill('⇄ تبديل التمريض', const Color(0xFFB45309))),
        _mark('btn_client_edit', _pill('✏️ تعديل', const Color(0xFF334155))),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _miniKpi('حساب العميل', '12,500 ج.م', const Color(0xFF0F172A))),
              const SizedBox(width: 8),
              Expanded(child: _miniKpi('المدفوع', '10,000 ج.م', const Color(0xFF059669))),
              const SizedBox(width: 8),
              Expanded(child: _miniKpi('أيام الخدمة', '25 يوم', const Color(0xFF1D4ED8))),
            ],
          ),
          const SizedBox(height: 12),
          _mark(
            'client_nurses_cards',
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF34D399))),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('👩‍⚕️ كروت مقدمي الخدمة على هذه الحالة:', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF065F46))),
                  SizedBox(height: 4),
                  Text('• حسناء (الحالي ✓): 3 أيام • 1,200 ج', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold)),
                  Text('• كوثر عرابي (سابق): 6 أيام • 2,400 ج • خالصة 0 ج', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            fillWidth: true,
          ),
        ],
      ),
    );
  }

  // 4. نافذة تبديل التمريض ويوم التبديل المشترك
  Widget _buildSwapDialog() {
    return _mockFrame(
      windowTitle: '🔄 تبديل التمريض من داخل الحالة',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _mark(
            'swap_date_time',
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFFCD34D))),
              child: const Text('📅 تاريخ التبديل: 2026/12/31  •  🕒 توقيت التبديل: 08:00 م', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF78350F))),
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          _mark(
            'swap_split_toggle',
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFFF5F3FF), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFA78BFA))),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('🔄 إظهار الممرضتين في يوم التبديل وحساب الأجر أوتوماتيك بالساعة [مفعّل ✓]', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF4C1D95))),
                  Text('• المغادرة (08:00 ص ← 08:00 م • 12 س) = 175 ج | • الجديدة (08:00 م ← 08:00 ص • 12 س) = 200 ج', style: TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                ],
              ),
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          _mark(
            'swap_search_nurse',
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFCBD5E1))),
              child: const Text('🔍 ابحث عن الممرضة الجديدة بالاسم أو الرقم القومي أو الموبايل...', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          _mark(
            'swap_client_price',
            Row(
              children: [
                Expanded(child: _miniKpi('سعر العميل', 'نفس السعر (ثابت)', const Color(0xFF0F766E))),
                const SizedBox(width: 8),
                Expanded(child: _miniKpi('أو تغيير السعر', 'سعر جديد من تاريخ التبديل', const Color(0xFFB45309))),
              ],
            ),
            fillWidth: true,
          ),
        ],
      ),
    );
  }

  // 5. دفتر توزيع الورديات اليومي
  Widget _buildShiftLedger() {
    return _mockFrame(
      windowTitle: '📅 دفتر توزيع الورديات اليومي',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _mark(
            'shift_pick_client',
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF94A3B8))),
              child: const Text('👤 اختر الحالة: منال — (نشطة • 500 ج/يوم)  ▾', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900)),
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF86EFAC))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الخميس • 2026/12/31  |  حسناء (400 ج)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _mark('shift_change_nurse', _pill('📅 تغيير الممرضة / الأجر', const Color(0xFF0A2540))),
                    _mark('shift_day_off', _pill('🚫 إجازة (0 ج)', const Color(0xFFDC2626))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _mark(
            'shift_continue_toggle',
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFFF0FDFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF5EEAD4))),
              child: const Text('🔄 استمرار هذا الممرض للأيام التالية لحين تبديله يدوياً [مفعّل ✓] — أو اقفله لـ «سد إجازة ليوم واحد فقط»', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F766E))),
            ),
            fillWidth: true,
          ),
        ],
      ),
    );
  }

  // 6. سجل الكوادر والتصفية الذكية
  Widget _buildCaregiversDir() {
    return _mockFrame(
      windowTitle: '👩‍⚕️ سجل الكوادر ومقدمي الخدمة',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _mark(
            'cg_smart_filters',
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                _pill('بنات', const Color(0xFFBE185D)),
                _pill('تمريض خاص', const Color(0xFF0284C7)),
                _pill('إقامة 24 ساعة', const Color(0xFF4F46E5)),
                _pill('غير مدخن', const Color(0xFF059669)),
                _pill('⭐ مرشح', const Color(0xFFD97706)),
              ],
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFCBD5E1))),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('بسنت صلاح أحمد رمضان', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      _mark('cg_client_badge', _pill('👤 العميل: ابتسام', const Color(0xFFF0FDFA), fg: const Color(0xFF0F766E))),
                    ],
                  ),
                ),
                _mark('cg_classify_menu', _pill('⋮ تصنيف / تعديل', const Color(0xFF334155))),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _mark('cg_wa_dispatch', _pill('💬 إرسال حالة جديدة على واتساب (للمرشحين المتاحين)', const Color(0xFF16A34A))),
          ),
        ],
      ),
    );
  }

  // 7. طلبات مستحقات التمريض + رادار الساعتين الذكي
  Widget _buildDuesRequests() {
    return _mockFrame(
      windowTitle: '💰 طلبات صرف مستحقات التمريض',
      topButtons: [
        _mark('dues_top_pill', _pill('💰 1 طلب مستحقات', const Color(0xFFF59E0B), fg: const Color(0xFF060B14))),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _mark(
            'dues_client_breakdown',
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFF59E0B))),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('شيماء أيمن — المطلوب: 614 ج.م (⏳ قيد الانتظار)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.w900)),
                  SizedBox(height: 3),
                  Text('👤 العميل: ابتسام (2 يوم • أجر 614 ج) • إنستاباي: 010...', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                ],
              ),
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          _mark(
            'dues_radar_switch',
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFF87171))),
              child: const Text('🛡️ تشغيل رادار تسريب الحالات أوتوماتيك بعد ساعتين من الصرف [تشغيل ذكي ✓]', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF991B1B))),
            ),
            fillWidth: true,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _mark('dues_approve_btn', _pill('💸 اعتماد وإرسال المستحقات', const Color(0xFF059669))),
          ),
        ],
      ),
    );
  }

  // 8. لوحة القواعد المالية وتقفيل يوم 23
  Widget _buildFinancialPanel() {
    return _mockFrame(
      windowTitle: '⚙️ لوحة التحكم والقواعد المالية (وهدان + زيزو)',
      topButtons: [
        _mark('fin_btn_appbar', _pill('⚙️ القواعد المالية', const Color(0xFF0F766E))),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 8,
            children: [
              _mark('fin_tab_rules', _pill('📊 1. قواعد الأرباح والاحتياطي', const Color(0xFF0A2540))),
              _mark('fin_tab_loans', _pill('🤝 2. قروض وأقساط الشركاء', const Color(0xFF6D28D9))),
              _mark('fin_tab_zero', _pill('⚖️ 3. تصفير وضبط الأرصدة', const Color(0xFF0F766E))),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFCBD5E1))),
            child: const Text(
              'احتياطي رأس المال: 36,000 ج • النسب: 40% / 40% / 20% • أقساط الشركاء موحّدة (شيماء 1,000 | وهدان 1,000 | زيزو 650) • زر تصفير رصيد أي عميل أو ممرض بدون لمس الخزينة',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
            ),
          ),
        ],
      ),
    );
  }

  // 9. ملخص اليوم والتراجع + الخزينة والمطابقة
  Widget _buildTreasurySummary() {
    return _mockFrame(
      windowTitle: '📋 ملخص اليوم والتراجع + مطابقة الخزينة',
      topButtons: [
        _mark('btn_daily_summary', _pill('📋 ملخص اليوم', const Color(0xFFB45309))),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFCD34D))),
            child: Row(
              children: [
                const Expanded(
                  child: Text('10:15 ص • أ/ زيزو • صرف مستحقات كوثر (2,400 ج)', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900)),
                ),
                _mark('btn_undo_single', _pill('↩️ إلغاء وإعادة لأصله', const Color(0xFFDC2626))),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _mark('btn_send_wa_summary', _pill('📲 إرسال الملخص لجروب واتساب', const Color(0xFF16A34A))),
              _mark('btn_treasury_reconcile', _pill('🏦 سجل وتعديل الخزينة ومطابقة البنك', const Color(0xFF0A2540))),
            ],
          ),
        ],
      ),
    );
  }

  // 10. بوابة التمريض (مقدم الخدمة)
  Widget _buildNursePortal() {
    return _mockFrame(
      windowTitle: '🩺 بوابة مقدم الخدمة (تطبيق التمريض)',
      topButtons: [
        _mark('np_dues_btn', _pill('💰 طلب مستحقات', const Color(0xFFF59E0B), fg: const Color(0xFF060B14))),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _mark('np_checkin_btn', _pill('📍 تسجيل حضور الوردية (GPS)', const Color(0xFF0F766E))),
              _mark('np_checkout_btn', _pill('🏁 إثبات انصراف وتسليم الوردية', const Color(0xFF1D4ED8))),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF6EE7B7))),
            child: Row(
              children: [
                const Expanded(
                  child: Text('صافي مستحقاتك المتاحة الآن: 1,400 ج.م (4 ورديات)', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF065F46))),
                ),
                _mark('np_confirm_dues', _pill('✅ تأكيد طلب المستحقات', const Color(0xFF059669))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 11. المساعد الذكي لإيليت هوم كير
  Widget _buildSmartAssistant() {
    return _mockFrame(
      windowTitle: '⚡ المساعد الذكي لإيليت هوم كير (Gemini + Live)',
      topButtons: [
        _mark('sa_quick_edit', _pill('📝 تعديل سريع', const Color(0xFF0F766E))),
        _mark('sa_settings_btn', _pill('🎛️ إعدادات وصلاحيات', const Color(0xFF1E3A5F))),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _mark('sa_fab_btn', _pill('⚡ المساعد الذكي (زر عائم)', const Color(0xFF0F766E))),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'متصل حياً بكل الحالات والـ 284 كادر ودليل الاستخدام',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFCBD5E1))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('📋 جدول الحالات النشطة / منصرف التمريض / كشف الكادر', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: _mark('sa_table_wa', _pill('📲 إرسال واتساب للإدارة + نسخ', const Color(0xFF16A34A))),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _mark(
            'sa_voice_input',
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF0F766E))),
              child: const Row(
                children: [
                  Text('🎤', style: TextStyle(fontSize: 14)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text('اسألني بالكتابة أو بصوتك عن أي حاجة في البرنامج...', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                  ),
                  Text('◀ إرسال', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F766E))),
                ],
              ),
            ),
            fillWidth: true,
          ),
        ],
      ),
    );
  }
}
