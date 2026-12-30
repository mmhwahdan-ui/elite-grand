import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/financial_settings_model.dart';
import '../models/partner_loan_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import 'searchable_entity_picker.dart';

/// لوحة التحكم الكاملة في القواعد المالية وقروض الشركاء وتصفير الأرصدة
/// متاحة حصرياً لـ أ/ وهدان (المدير العام) و أ/ زيزو (المدير المالي) — تمنحهما سلطة التعديل الذاتي الكامل مستقبلاً!
class FinancialControlPanelDialog extends StatefulWidget {
  final int initialTab;

  const FinancialControlPanelDialog({super.key, this.initialTab = 0});

  @override
  State<FinancialControlPanelDialog> createState() => _FinancialControlPanelDialogState();
}

class _FinancialControlPanelDialogState extends State<FinancialControlPanelDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  // Tab 1: Financial Rules controllers
  late TextEditingController _reserveCtrl;
  late TextEditingController _wahdanPctCtrl;
  late TextEditingController _shimaaPctCtrl;
  late TextEditingController _zezoPctCtrl;
  late TextEditingController _shimaaMinCtrl;
  bool _shimaaMinEnabled = false;
  bool _allLoansFromReserve = true;
  bool _singleInstallment = true;

  // Tab 3: Zero/Adjust Balances controllers
  String? _selectedClientId;
  String? _selectedNurseName;
  late TextEditingController _bankOpenCtrl;
  late TextEditingController _walletOpenCtrl;
  late TextEditingController _cashOpenCtrl;

  bool _saving = false;
  String? _feedback;
  bool _feedbackIsErr = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this, initialIndex: widget.initialTab);
    final p = context.read<AppProvider>();
    final fs = p.financialSettings;
    _reserveCtrl = TextEditingController(text: fs.mandatoryReserve.toStringAsFixed(0));
    _wahdanPctCtrl = TextEditingController(text: fs.wahdanSharePct.toStringAsFixed(0));
    _shimaaPctCtrl = TextEditingController(text: fs.shimaaSharePct.toStringAsFixed(0));
    _zezoPctCtrl = TextEditingController(text: fs.zezoSharePct.toStringAsFixed(0));
    _shimaaMinCtrl = TextEditingController(text: fs.shimaaMinGuaranteeAmount.toStringAsFixed(0));
    _shimaaMinEnabled = fs.shimaaMinGuaranteeEnabled;
    _allLoansFromReserve = fs.allPartnerLoansFromReserve;
    _singleInstallment = fs.singleInstallmentPerPartner;

    _bankOpenCtrl = TextEditingController(text: (p.openingBalances['bank'] ?? 0).toStringAsFixed(0));
    _walletOpenCtrl = TextEditingController(text: (p.openingBalances['wallet'] ?? 0).toStringAsFixed(0));
    _cashOpenCtrl = TextEditingController(text: (p.openingBalances['cash'] ?? 0).toStringAsFixed(0));
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _reserveCtrl.dispose();
    _wahdanPctCtrl.dispose();
    _shimaaPctCtrl.dispose();
    _zezoPctCtrl.dispose();
    _shimaaMinCtrl.dispose();
    _bankOpenCtrl.dispose();
    _walletOpenCtrl.dispose();
    _cashOpenCtrl.dispose();
    super.dispose();
  }

  void _setMsg(String msg, {bool isErr = false}) {
    if (!mounted) return;
    setState(() {
      _feedback = msg;
      _feedbackIsErr = isErr;
    });
  }

  String _fmt(double v) => '${NumberFormat('#,##0', 'en_US').format(v.round())} ج.م';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    if (!provider.canManageFinancialRules) {
      return const AlertDialog(
        title: Text('غير مصرح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        content: Text('لوحة القواعد المالية وضبط القروض والأرصدة مخصصة لـ أ/ وهدان و أ/ زيزو فقط.', style: TextStyle(fontFamily: 'Cairo')),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 770),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF0F766E)],
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.tune_rounded, color: Colors.amberAccent, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '⚙️ لوحة التحكم والقواعد المالية (سلطة أ/ وهدان و أ/ زيزو)',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 15.5, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                              Text(
                                'تحكم كامل في نسب الأرباح، الاحتياطي، قروض وأقساط الشركاء، وتصفير أي رصيد فوراً بدون كود',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white.withValues(alpha: 0.88)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TabBar(
                      controller: _tabCtrl,
                      indicatorColor: Colors.amberAccent,
                      indicatorWeight: 3,
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white70,
                      labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900),
                      tabs: const [
                        Tab(text: '📊 قواعد الأرباح والاحتياطي'),
                        Tab(text: '🤝 قروض وأقساط الشركاء'),
                        Tab(text: '⚖️ تصفير وضبط الأرصدة'),
                      ],
                    ),
                  ],
                ),
              ),

              if (_feedback != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: _feedbackIsErr ? Colors.red.shade50 : const Color(0xFFECFDF5),
                  child: Row(
                    children: [
                      Icon(
                        _feedbackIsErr ? Icons.error_outline : Icons.check_circle_rounded,
                        size: 18,
                        color: _feedbackIsErr ? Colors.red.shade700 : const Color(0xFF059669),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _feedback!,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: _feedbackIsErr ? Colors.red.shade900 : const Color(0xFF065F46),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _feedback = null),
                        child: const Icon(Icons.close, size: 16),
                      ),
                    ],
                  ),
                ),

              Expanded(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildRulesTab(provider),
                    _buildPartnerLoansTab(provider),
                    _buildBalancesTab(provider),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 1: Financial Rules (Reserve, Shares, Minimum Guarantee, Loan Policy)
  // =========================================================================
  Widget _buildRulesTab(AppProvider provider) {
    final cap = double.tryParse(_reserveCtrl.text.trim()) ?? provider.effectiveMandatoryReserve;
    final loansOut = provider.totalActivePartnerLoans;
    final cashRes = (cap - (_allLoansFromReserve ? loansOut : 0)).clamp(0.0, cap);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live Reserve Equation Preview
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF14B8A6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'معادلة احتياطي رأس المال الحية الآن:',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                ),
                const SizedBox(height: 4),
                Text(
                  'أصل الاحتياطي (${_fmt(cap)}) − إجمالي قروض الشركاء المعلقة (${_fmt(_allLoansFromReserve ? loansOut : 0)}) = الاحتياطي النقدي المحجوز حالياً (${_fmt(cashRes)})',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0A2540)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Reserve input
          TextField(
            controller: _reserveCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'أصل احتياطي رأس المال الإجباري (ج.م)',
              prefixIcon: const Icon(Icons.shield_rounded, color: AppTheme.primary),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 14),
          ),
          const SizedBox(height: 14),

          const Text(
            'نسب توزيع صافي الربح بين الشركاء (يجب أن يكون المجموع 100%):',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: AppTheme.primary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _wahdanPctCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'أ/ وهدان (%)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _shimaaPctCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'أ/ شيماء (%)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _zezoPctCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'أ/ زيزو (%)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Toggle: Shimaa Minimum Guarantee
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'تفعيل بند الحد الأدنى لنصيب أ/ شيماء',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900),
                  ),
                  subtitle: Text(
                    _shimaaMinEnabled
                        ? 'مفعّل — يُرفع نصيب شيماء للحد الأدنى المحدد أدناه'
                        : 'ملغى حالياً — التوزيع يتم بالنسب المباشرة الصافية (40% / 40% / 20%) فقط',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                  ),
                  value: _shimaaMinEnabled,
                  activeColor: AppTheme.primary,
                  onChanged: (v) => setState(() => _shimaaMinEnabled = v),
                ),
                if (_shimaaMinEnabled) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _shimaaMinCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'مبلغ الحد الأدنى لـ أ/ شيماء (ج.م)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Toggles: Partner Loans Policy
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'اعتبار كل سلف الشركاء المعلقة قروض طويلة الأجل تُخصم من احتياطي رأس المال',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                  ),
                  subtitle: const Text(
                    'يخصم كل السلف المعلقة من احتياطي الـ 36,000 ج ويزيد الاحتياطي تلقائياً مع كل قسط يُسدد',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                  ),
                  value: _allLoansFromReserve,
                  activeColor: const Color(0xFF0F766E),
                  onChanged: (v) => setState(() => _allLoansFromReserve = v),
                ),
                const Divider(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'الخصم بقسط واحد موحّد شهرياً لكل شريك',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                  ),
                  subtitle: const Text(
                    'حتى لو كان على الشريك أكثر من قرض، يُخصم منه قسط شهري واحد فقط في التقفيل',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                  ),
                  value: _singleInstallment,
                  activeColor: const Color(0xFF0F766E),
                  onChanged: (v) => setState(() => _singleInstallment = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          ElevatedButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    final r = double.tryParse(_reserveCtrl.text.trim()) ?? 36000.0;
                    final w = double.tryParse(_wahdanPctCtrl.text.trim()) ?? 40.0;
                    final s = double.tryParse(_shimaaPctCtrl.text.trim()) ?? 40.0;
                    final z = double.tryParse(_zezoPctCtrl.text.trim()) ?? 20.0;
                    if ((w + s + z - 100.0).abs() > 0.01) {
                      _setMsg('⚠️ يجب أن يكون مجموع نسب الشركاء 100% بالضبط (الحالي: ${(w + s + z).toStringAsFixed(1)}%).', isErr: true);
                      return;
                    }
                    final minAmt = _shimaaMinEnabled ? (double.tryParse(_shimaaMinCtrl.text.trim()) ?? 0.0) : 0.0;
                    setState(() => _saving = true);
                    await provider.updateFinancialSettings(
                      FinancialSettingsModel(
                        mandatoryReserve: r,
                        wahdanSharePct: w,
                        shimaaSharePct: s,
                        zezoSharePct: z,
                        shimaaMinGuaranteeEnabled: _shimaaMinEnabled,
                        shimaaMinGuaranteeAmount: minAmt,
                        allPartnerLoansFromReserve: _allLoansFromReserve,
                        singleInstallmentPerPartner: _singleInstallment,
                      ),
                    );
                    if (mounted) {
                      setState(() => _saving = false);
                      _setMsg('✅ تم حفظ القواعد المالية ومزامنتها لحظياً على كل الأجهزة بنجاح!');
                    }
                  },
            icon: const Icon(Icons.save_rounded),
            label: const Text('حفظ القواعد المالية وتطبيقها فوراً ✓', style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.w900)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // TAB 2: Partner Loans & Unified Monthly Installments (Edit & Merge)
  // =========================================================================
  Widget _buildPartnerLoansTab(AppProvider provider) {
    final partners = [
      ('wahdan', 'أ/ وهدان (المدير العام)', const Color(0xFF0A2540)),
      ('shimaa', 'أ/ شيماء (المتابعة والتشغيل)', const Color(0xFF0F766E)),
      ('zezo', 'أ/ زيزو (الحسابات والمالية)', const Color(0xFF6D28D9)),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: Text(
              '💡 أي تعديل أو دمج لقروض الشركاء هنا لا يمس رصيد الخزينة (${_fmt(provider.totalTreasuryBalance)}) — يعدّل فقط جدول الأقساط والمتبقي على كل شريك.',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.brown.shade900),
            ),
          ),
          const SizedBox(height: 12),
          ...partners.map((p) {
            final uname = p.$1;
            final label = p.$2;
            final color = p.$3;
            final activeLoans = provider.partnerLoans
                .where((l) => l.partnerUsername == uname && !l.isFullyPaid)
                .toList();
            final totalRem = activeLoans.fold(0.0, (s, l) => s + l.remainingAmount);
            final monthlyDed = provider.getPartnerMonthlyLoanDeduction(uname);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withValues(alpha: 0.35), width: 1.3),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: color),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: totalRem > 0 ? Colors.red.shade50 : Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          totalRem > 0
                              ? 'متبقي: ${_fmt(totalRem)} • قسط شهري: ${_fmt(monthlyDed)}'
                              : 'خالص (0 ج)',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: totalRem > 0 ? Colors.red.shade800 : Colors.green.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (activeLoans.length > 1) ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: () => _showMergeLoansDialog(provider, uname, label, totalRem, monthlyDed),
                      icon: const Icon(Icons.merge_type_rounded, size: 17),
                      label: Text(
                        'دمج الـ ${activeLoans.length} قروض في قرض واحد طويل الأجل بقسط شهري موحّد',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: color,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                  if (activeLoans.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ...activeLoans.map((l) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'متبقي ${_fmt(l.remainingAmount)} (من أصل ${_fmt(l.totalAmount)}) • قسط: ${_fmt(l.monthlyDeduction)}/شهر',
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900),
                                    ),
                                    if (l.notes.isNotEmpty)
                                      Text(
                                        l.notes,
                                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                                      ),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _showEditLoanDialog(provider, l),
                                icon: const Icon(Icons.edit_rounded, size: 15),
                                label: const Text('تعديل القسط', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        )),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _showEditLoanDialog(AppProvider provider, PartnerLoanModel loan) async {
    final totalCtrl = TextEditingController(text: loan.totalAmount.toStringAsFixed(0));
    final paidCtrl = TextEditingController(text: loan.paidAmount.toStringAsFixed(0));
    final monthlyCtrl = TextEditingController(text: loan.monthlyDeduction.toStringAsFixed(0));
    final notesCtrl = TextEditingController(text: loan.notes);
    String repayType = loan.repaymentType;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('تعديل قرض ${loan.partnerName}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 15)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: totalCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'إجمالي القرض (ج.م)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: paidCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'المسدّد حتى الآن (ج.م)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: repayType,
                    decoration: const InputDecoration(labelText: 'نظام السداد', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'installments', child: Text('قرض طويل الأجل (أقساط شهرية)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'single', child: Text('دفعة واحدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) => setD(() => repayType = v ?? 'installments'),
                  ),
                  if (repayType == 'installments') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: monthlyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'قيمة القسط الشهري الواحد (ج.م)', border: OutlineInputBorder()),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'ملاحظات القرض', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo'))),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
                child: const Text('حفظ التعديل ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    await provider.updatePartnerLoan(
      loanId: loan.id,
      totalAmount: double.tryParse(totalCtrl.text.trim()) ?? loan.totalAmount,
      paidAmount: double.tryParse(paidCtrl.text.trim()) ?? loan.paidAmount,
      monthlyDeduction: double.tryParse(monthlyCtrl.text.trim()) ?? loan.monthlyDeduction,
      repaymentType: repayType,
      notes: notesCtrl.text.trim(),
    );
    _setMsg('✅ تم تعديل قرض ${loan.partnerName} بدون التأثير على الخزينة.');
  }

  Future<void> _showMergeLoansDialog(
    AppProvider provider,
    String uname,
    String label,
    double totalRem,
    double currentMonthly,
  ) async {
    final instCtrl = TextEditingController(text: (currentMonthly > 0 ? currentMonthly : 1000).toStringAsFixed(0));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('دمج قروض $label', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('سيتم دمج جميع القروض المعلقة بإجمالي ${_fmt(totalRem)} في قرض واحد طويل الأجل بقسط شهري واحد:',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              TextField(
                controller: instCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'قيمة القسط الشهري الموحّد (ج.م)', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo'))),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
              child: const Text('تنفيذ الدمج ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final inst = double.tryParse(instCtrl.text.trim()) ?? 1000.0;
    await provider.mergePartnerLoansForPartner(
      partnerUsername: uname,
      unifiedMonthlyDeduction: inst,
    );
    _setMsg('✅ تم دمج قروض $label في قرض واحد بقسط ${_fmt(inst)}/شهر بنجاح.');
  }

  // =========================================================================
  // TAB 3: Zero / Adjust Any Client, Caregiver, or Opening Treasury Balances
  // =========================================================================
  Widget _buildBalancesTab(AppProvider provider) {
    final selectedClient = _selectedClientId != null
        ? provider.clients.where((c) => c.id == _selectedClientId).firstOrNull
        : null;
    final clientBal = selectedClient != null ? provider.getClientBalance(selectedClient) : 0.0;
    final nurseBal = (_selectedNurseName != null && _selectedNurseName!.isNotEmpty)
        ? provider.getNurseElapsedRemainingBalance(_selectedNurseName!)
        : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Zero / Adjust Client Balance
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '1) تصفير أو تسوية رصيد أي عميل (بدون التأثير على الخزينة)',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                ),
                const SizedBox(height: 8),
                SearchableClientPickerField(
                  selectedClientId: _selectedClientId,
                  customClients: provider.clients,
                  labelText: 'ابحث واختر العميل لتصفير أو ضبط رصيده',
                  isRequired: false,
                  allowClear: true,
                  onSelected: (id) => setState(() => _selectedClientId = id),
                ),
                if (selectedClient != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'الرصيد الحالي لـ «${selectedClient.name}»: ${clientBal > 0 ? "له مقدم ${_fmt(clientBal)}" : (clientBal < 0 ? "عليه ${_fmt(clientBal.abs())}" : "خالص (0 ج)")}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _saving
                            ? null
                            : () async {
                                setState(() => _saving = true);
                                await provider.zeroClientBalance(selectedClient.id);
                                if (mounted) {
                                  setState(() => _saving = false);
                                  _setMsg('✅ تم تصفير رصيد العميل «${selectedClient.name}» إلى 0 ج.م بدون لمس الخزينة!');
                                }
                              },
                        icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                        label: const Text('تصفير الرصيد (0 ج)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Zero / Adjust Caregiver Balance
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '2) تصفير أو تسوية رصيد أي ممرض/مقدم خدمة (بدون التأثير على الخزينة)',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFFD97706)),
                ),
                const SizedBox(height: 8),
                SearchableCaregiverPickerField(
                  selectedNurseName: _selectedNurseName,
                  labelText: 'ابحث واختر الممرض بالاسم أو التليفون أو الرقم القومي',
                  isRequired: false,
                  allowClear: true,
                  onSelected: (n) => setState(() => _selectedNurseName = n),
                ),
                if (_selectedNurseName != null && _selectedNurseName!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'الرصيد الحالي لـ «$_selectedNurseName»: ${nurseBal > 0 ? "له طرفنا ${_fmt(nurseBal)}" : (nurseBal < 0 ? "عليه/بالزيادة ${_fmt(nurseBal.abs())}" : "خالص (0 ج)")}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _saving
                            ? null
                            : () async {
                                setState(() => _saving = true);
                                await provider.zeroCaregiverBalance(_selectedNurseName!);
                                if (mounted) {
                                  setState(() => _saving = false);
                                  _setMsg('✅ تم تصفير رصيد الممرض «$_selectedNurseName» إلى 0 ج.م بدون لمس الخزينة!');
                                }
                              },
                        icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                        label: const Text('تصفير الرصيد (0 ج)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Treasury Opening Balances
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '3) ضبط الأرصدة الافتتاحية للخزينة (الرصيد الفعلي الحالي: ${_fmt(provider.totalTreasuryBalance)})',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: AppTheme.primary),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _bankOpenCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'بداية البنك', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _walletOpenCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'بداية المحفظة', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _cashOpenCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'بداية الكاش', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            setState(() => _saving = true);
                            await provider.updateOpeningBalances(
                              bank: double.tryParse(_bankOpenCtrl.text.trim()) ?? 0.0,
                              wallet: double.tryParse(_walletOpenCtrl.text.trim()) ?? 0.0,
                              cash: double.tryParse(_cashOpenCtrl.text.trim()) ?? 0.0,
                            );
                            if (mounted) {
                              setState(() => _saving = false);
                              _setMsg('✅ تم تحديث الأرصدة الافتتاحية للخزينة بنجاح!');
                            }
                          },
                    icon: const Icon(Icons.account_balance_wallet_rounded, size: 16),
                    label: const Text('حفظ أرصدة بداية الخزينة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
