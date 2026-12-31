import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import 'searchable_entity_picker.dart';
import '../utils/arabic_date_format.dart';

/// شباك تسجيل حركة موحّد بنفس بساطة وسرعة شيت الإكسيل:
/// - تحصيل عميل (أو زيارة سريعة) مع من/إلى تاريخ وعدد الأيام
/// - حساب تمريض مع خصم السلفة التلقائي (الصافي = المبلغ − خصم السلفة)
/// - سلفة تمريض
/// - سلفة شريك
/// - مصروفات (دعاية وتسويق / تحويلات وإدارية / أخرى)
/// - سداد مديونية التأسيس
class QuickExcelTransactionDialog extends StatefulWidget {
  /// 'client_payment' | 'nurse_payout' | 'nurse_advance' | 'partner_loan' | 'expense' | 'establishment_debt'
  final String initialType;
  final String? preSelectedClientId;
  final String? preSelectedNurseName;

  const QuickExcelTransactionDialog({
    super.key,
    this.initialType = 'client_payment',
    this.preSelectedClientId,
    this.preSelectedNurseName,
  });

  @override
  State<QuickExcelTransactionDialog> createState() => _QuickExcelTransactionDialogState();
}

class _QuickExcelTransactionDialogState extends State<QuickExcelTransactionDialog> {
  late String _txType;
  DateTime _date = DateTime.now();
  DateTime? _periodFrom;
  DateTime? _periodTo;
  String _channel = 'bank';

  String? _selectedClientId;
  String? _selectedNurseName;
  String _selectedPartner = 'shimaa';
  String _partnerRepayType = 'single';
  String _expenseCategory = 'marketing';
  String _estDebtMethod = 'from_distribution';
  String _estDebtType = 'payment';

  final _amountCtrl = TextEditingController();
  final _advanceDeductCtrl = TextEditingController(text: '0');
  final _daysCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _monthsCtrl = TextEditingController(text: '1');
  final _notesCtrl = TextEditingController();
  final _monthLabelCtrl = TextEditingController();

  bool _isSaving = false;
  bool _clientSelectionError = false;
  bool _nurseSelectionError = false;

  @override
  void initState() {
    super.initState();
    _txType = widget.initialType;
    _selectedClientId = widget.preSelectedClientId;
    _selectedNurseName = widget.preSelectedNurseName;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _prefillNurseAdvanceIfNeeded();
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _advanceDeductCtrl.dispose();
    _daysCtrl.dispose();
    _titleCtrl.dispose();
    _monthsCtrl.dispose();
    _notesCtrl.dispose();
    _monthLabelCtrl.dispose();
    super.dispose();
  }

  void _prefillNurseAdvanceIfNeeded() {
    if (_txType != 'nurse_payout' || _selectedNurseName == null) return;
    final provider = context.read<AppProvider>();
    // Only suggest advances recorded AFTER the nurse's last payout so old settled advances are NEVER double-deducted!
    final unsettledAdv = provider.getNurseUnsettledAdvanceSuggestion(_selectedNurseName!);
    if (unsettledAdv > 0 && (_advanceDeductCtrl.text.trim().isEmpty || _advanceDeductCtrl.text.trim() == '0')) {
      setState(() {
        _advanceDeductCtrl.text = unsettledAdv.toStringAsFixed(0);
      });
    }
  }

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج.م';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final mq = MediaQuery.of(context);
    final isMobile = mq.size.width < 600;
    final dateFmt = ArabicDateFmt.date;

    final activeAndQuickClients = provider.clients
        .where((c) => c.status == 'active' || c.id == 'cli_quick_visit')
        .toList();

    // STRICT: NEVER auto-select the first client or first nurse!
    // Must be explicitly chosen by the user (or pre-passed from a specific card).
    final String? validClientId = (_selectedClientId != null &&
            provider.clients.any((c) => c.id == _selectedClientId))
        ? _selectedClientId
        : null;
    final ClientModel? selectedClient = validClientId != null
        ? provider.clients.where((c) => c.id == validClientId).firstOrNull
        : null;

    final String? validNurseName = (_selectedNurseName != null && _selectedNurseName!.trim().isNotEmpty)
        ? _selectedNurseName!.trim()
        : null;

    final double grossVal = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    final double advDedVal = double.tryParse(_advanceDeductCtrl.text.trim()) ?? 0.0;
    final double netPayoutVal = (grossVal - advDedVal).clamp(0.0, double.infinity);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 28, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 640, maxHeight: mq.size.height * 0.90),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF0F766E)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.bolt_rounded, color: Colors.amberAccent, size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تسجيل حركة سريعة (اعتماد وصرف فوري ⚡)',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          Text(
                            'تحصيل عميل • حساب تمريض (بخصم سلفة) • سلف • مصاريف • تأسيس',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),

              // Body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Movement Type Selector (Excel style 1-tap chips)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _typeChip('client_payment', '💰 تحصيل عميل', const Color(0xFF059669)),
                          _typeChip('nurse_payout', '👩‍⚕️ حساب تمريض', const Color(0xFF0F766E)),
                          _typeChip('nurse_advance', '💵 سلفة تمريض', const Color(0xFFD97706)),
                          _typeChip('partner_loan', '🤝 سلفة شريك', const Color(0xFF4F46E5)),
                          _typeChip('expense', '📉 مصروف / دعاية', const Color(0xFFDC2626)),
                          _typeChip('establishment_debt', '🏛️ مديونية التأسيس', const Color(0xFF0A2540)),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // 1. CLIENT PAYMENT FORM
                      if (_txType == 'client_payment') ...[
                        SearchableClientPickerField(
                          selectedClientId: validClientId,
                          customClients: provider.clients,
                          labelText: 'اختر العميل (أو زيارة سريعة) *',
                          hintText: 'اضغط للبحث باسم العميل أو رقم التليفون أو الممرض...',
                          isRequired: true,
                          showError: _clientSelectionError,
                          onSelected: (v) {
                            setState(() {
                              _selectedClientId = v;
                              _clientSelectionError = false;
                              final days = int.tryParse(_daysCtrl.text.trim()) ?? 0;
                              final cl = provider.clients.where((c) => c.id == v).firstOrNull;
                              if (cl != null && days > 0 && cl.dailyPrice > 0) {
                                _amountCtrl.text = (days * cl.dailyPrice).toStringAsFixed(0);
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _amountCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 15),
                                decoration: const InputDecoration(
                                  labelText: 'المبلغ المحصّل (ج.م) *',
                                  border: OutlineInputBorder(),
                                  prefixIcon: Icon(Icons.payments_rounded, color: Color(0xFF059669)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _daysCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                onChanged: (val) {
                                  final days = int.tryParse(val.trim()) ?? 0;
                                  if (selectedClient != null && days > 0 && selectedClient.dailyPrice > 0) {
                                    setState(() {
                                      _amountCtrl.text = (days * selectedClient.dailyPrice).toStringAsFixed(0);
                                    });
                                  }
                                },
                                decoration: const InputDecoration(
                                  labelText: 'عدد الأيام',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildPeriodDateRow(dateFmt),
                      ],

                      // 2. NURSE PAYOUT FORM (with Excel-exact Auto Advance Deduction!)
                      if (_txType == 'nurse_payout') ...[
                        SearchableCaregiverPickerField(
                          selectedNurseName: validNurseName,
                          labelText: 'اختر مقدم الخدمة (التمريض / الجليس) *',
                          hintText: 'اضغط للبحث بالاسم أو رقم التليفون أو الرقم القومي...',
                          isRequired: true,
                          showError: _nurseSelectionError,
                          onSelected: (v) {
                            setState(() {
                              _selectedNurseName = v;
                              _nurseSelectionError = false;
                              if (v != null) {
                                final adv = provider.getNurseUnsettledAdvanceSuggestion(v);
                                _advanceDeductCtrl.text = adv.toStringAsFixed(0);
                                // Suggest active assigned client ONLY if exact match exists
                                if (_selectedClientId == null) {
                                  final activeCaseName = provider.getCaregiverCurrentCase(v);
                                  if (activeCaseName != null) {
                                    final matchedCl = activeAndQuickClients
                                        .where((c) => c.name.trim() == activeCaseName.trim())
                                        .firstOrNull;
                                    if (matchedCl != null) {
                                      _selectedClientId = matchedCl.id;
                                      _clientSelectionError = false;
                                    }
                                  }
                                }
                              }
                            });
                          },
                        ),
                        if (validNurseName != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDFA),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFF99F6E4)),
                            ),
                            child: Wrap(
                              spacing: 14,
                              runSpacing: 6,
                              children: [
                                _inlineInfo('إجمالي مستحق الممرض', _fmtMoney(provider.getNurseElapsedEarned(validNurseName)), const Color(0xFF0F766E)),
                                _inlineInfo('سلف حديثة بعد آخر صرف', _fmtMoney(provider.getNurseUnsettledAdvanceSuggestion(validNurseName)), const Color(0xFFD97706)),
                                _inlineInfo('الصافي المتبقي له', _fmtMoney(provider.getNurseElapsedRemainingBalance(validNurseName)), const Color(0xFF0A2540)),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _amountCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
                                decoration: const InputDecoration(
                                  labelText: 'إجمالي المستحق (ج.م) *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _advanceDeductCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
                                decoration: const InputDecoration(
                                  labelText: 'خصم سلفة (ج.م)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF10B981)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'الصافي المنصرف فعلياً من الخزينة (المبلغ − السلفة):',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                              ),
                              Text(
                                _fmtMoney(netPayoutVal),
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: SearchableClientPickerField(
                                selectedClientId: validClientId,
                                customClients: provider.clients,
                                labelText: 'عن العميل / الحالة * (إجباري)',
                                hintText: 'ابحث واختر العميل...',
                                isRequired: true,
                                showError: _clientSelectionError,
                                onSelected: (v) => setState(() {
                                  _selectedClientId = v;
                                  _clientSelectionError = false;
                                }),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _daysCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                decoration: const InputDecoration(labelText: 'عدد الأيام', border: OutlineInputBorder()),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildPeriodDateRow(dateFmt),
                      ],

                      // 3. NURSE ADVANCE FORM
                      if (_txType == 'nurse_advance') ...[
                        SearchableCaregiverPickerField(
                          selectedNurseName: validNurseName,
                          labelText: 'اختر مقدم الخدمة المستلف * (إجباري)',
                          hintText: 'اضغط للبحث بالاسم أو رقم التليفون أو الرقم القومي...',
                          isRequired: true,
                          showError: _nurseSelectionError,
                          onSelected: (v) {
                            setState(() {
                              _selectedNurseName = v;
                              _nurseSelectionError = false;
                              if (v != null && _selectedClientId == null) {
                                final activeCaseName = provider.getCaregiverCurrentCase(v);
                                if (activeCaseName != null) {
                                  final matchedCl = activeAndQuickClients
                                      .where((c) => c.name.trim() == activeCaseName.trim())
                                      .firstOrNull;
                                  if (matchedCl != null) {
                                    _selectedClientId = matchedCl.id;
                                    _clientSelectionError = false;
                                  }
                                }
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 15),
                          decoration: const InputDecoration(
                            labelText: 'مبلغ السلفة (ج.م) *',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.attach_money_rounded, color: Color(0xFFD97706)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SearchableClientPickerField(
                          selectedClientId: validClientId,
                          customClients: provider.clients,
                          labelText: 'عن العميل / الحالة * (إجباري)',
                          hintText: 'اضغط للبحث باسم العميل أو رقم التليفون...',
                          isRequired: true,
                          showError: _clientSelectionError,
                          onSelected: (v) => setState(() {
                            _selectedClientId = v;
                            _clientSelectionError = false;
                          }),
                        ),
                      ],

                      // 4. PARTNER LOAN FORM
                      if (_txType == 'partner_loan') ...[
                        DropdownButtonFormField<String>(
                          initialValue: _selectedPartner,
                          decoration: const InputDecoration(labelText: 'اختر الشريك', border: OutlineInputBorder()),
                          items: const [
                            DropdownMenuItem(value: 'wahdan', child: Text('م. محمد وهدان (40%)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'shimaa', child: Text('أ/ شيماء (40%)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'zezo', child: Text('أ/ محمد عبدالعزيز (20%)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                          ],
                          onChanged: (v) => setState(() => _selectedPartner = v ?? 'shimaa'),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _amountCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
                                decoration: const InputDecoration(labelText: 'مبلغ السلفة (ج.م) *', border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _partnerRepayType,
                                decoration: const InputDecoration(labelText: 'السداد', border: OutlineInputBorder()),
                                items: const [
                                  DropdownMenuItem(value: 'single', child: Text('دفعة واحدة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))),
                                  DropdownMenuItem(value: 'installments', child: Text('أقساط', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold))),
                                ],
                                onChanged: (v) => setState(() => _partnerRepayType = v ?? 'single'),
                              ),
                            ),
                          ],
                        ),
                        if (_partnerRepayType == 'installments') ...[
                          const SizedBox(height: 10),
                          TextField(
                            controller: _monthsCtrl,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            decoration: const InputDecoration(labelText: 'عدد أشهر الأقساط', border: OutlineInputBorder()),
                          ),
                        ],
                      ],

                      // 5. EXPENSE FORM
                      if (_txType == 'expense') ...[
                        DropdownButtonFormField<String>(
                          initialValue: _expenseCategory,
                          decoration: const InputDecoration(labelText: 'نوع المصروف', border: OutlineInputBorder()),
                          items: const [
                            DropdownMenuItem(value: 'marketing', child: Text('📣 دعاية وتسويق وإعلانات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'admin', child: Text('🏢 مصاريف تحويلات وإدارية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'transportation', child: Text('🚗 انتقالات ومواصلات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'medical_supplies', child: Text('🩺 مستلزمات وأدوات طبية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'other', child: Text('📦 منصرف آخر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                          ],
                          onChanged: (v) => setState(() => _expenseCategory = v ?? 'marketing'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _titleCtrl,
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(labelText: 'البيان / وصف المصروف *', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
                          decoration: const InputDecoration(labelText: 'المبلغ (ج.م) *', border: OutlineInputBorder()),
                        ),
                      ],

                      // 6. ESTABLISHMENT DEBT FORM
                      if (_txType == 'establishment_debt') ...[
                        DropdownButtonFormField<String>(
                          initialValue: _selectedPartner == 'zezo' ? 'zezo' : 'shimaa',
                          decoration: const InputDecoration(labelText: 'الشريك المدين (لـ م. محمد وهدان)', border: OutlineInputBorder()),
                          items: [
                            DropdownMenuItem(
                              value: 'shimaa',
                              child: Text(
                                'أ/ شيماء (متبقي: ${_fmtMoney(provider.establishmentDebt.remainingFor('shimaa'))})',
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'zezo',
                              child: Text(
                                'أ/ محمد عبدالعزيز (متبقي: ${_fmtMoney(provider.establishmentDebt.remainingFor('zezo'))})',
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                          onChanged: (v) => setState(() => _selectedPartner = v ?? 'shimaa'),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _estDebtType,
                                decoration: const InputDecoration(labelText: 'النوع', border: OutlineInputBorder()),
                                items: const [
                                  DropdownMenuItem(value: 'payment', child: Text('سداد مديونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                  DropdownMenuItem(value: 'addition', child: Text('إضافة على المديونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                                ],
                                onChanged: (v) => setState(() => _estDebtType = v ?? 'payment'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _estDebtMethod,
                                decoration: const InputDecoration(labelText: 'طريقة السداد', border: OutlineInputBorder()),
                                items: const [
                                  DropdownMenuItem(value: 'from_distribution', child: Text('من التوزيع (تلقائي)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                                  DropdownMenuItem(value: 'direct_transfer', child: Text('تحويل مباشر', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold))),
                                ],
                                onChanged: (v) => setState(() => _estDebtMethod = v ?? 'from_distribution'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _amountCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
                                decoration: const InputDecoration(labelText: 'المبلغ (ج.م) *', border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _monthLabelCtrl,
                                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                decoration: const InputDecoration(labelText: 'عن شهر (مثلاً ديسمبر)', border: OutlineInputBorder()),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 10),

                      // Common Date + Channel Row
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _date,
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime(2030),
                                );
                                if (picked != null) setState(() => _date = picked);
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'تاريخ الحركة',
                                  border: OutlineInputBorder(),
                                  prefixIcon: Icon(Icons.calendar_today_rounded, size: 17),
                                ),
                                child: Text(dateFmt.format(_date), style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ),
                          if (_txType != 'establishment_debt') ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _channel,
                                decoration: const InputDecoration(labelText: 'الحساب / الخزينة', border: OutlineInputBorder()),
                                items: const [
                                  DropdownMenuItem(value: 'bank', child: Text('🏦 بنك / إنستاباي', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold))),
                                  DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold))),
                                  DropdownMenuItem(value: 'cash', child: Text('💵 كاش الدرج', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold))),
                                ],
                                onChanged: (v) => setState(() => _channel = v ?? 'bank'),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Notes
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        decoration: const InputDecoration(
                          labelText: 'البيان / ملاحظات إضافية',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Footer Actions
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isSaving ? null : () => Navigator.pop(context),
                      child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () => _submit(provider, validClientId, selectedClient, validNurseName),
                      icon: _isSaving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle_rounded, size: 18),
                      label: const Text('اعتماد وحفظ الحركة ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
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

  Widget _typeChip(String value, String label, Color color) {
    final selected = _txType == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: selected ? Colors.white : color,
        ),
      ),
      selected: selected,
      selectedColor: color,
      backgroundColor: color.withValues(alpha: 0.08),
      side: BorderSide(color: color.withValues(alpha: 0.35)),
      onSelected: (_) {
        setState(() {
          _txType = value;
        });
        _prefillNurseAdvanceIfNeeded();
      },
    );
  }

  Widget _inlineInfo(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }

  Widget _buildPeriodDateRow(ArabicDateFmt dateFmt) {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () async {
              final p = await showDatePicker(
                context: context,
                initialDate: _periodFrom ?? _date,
                firstDate: DateTime(2024),
                lastDate: DateTime(2030),
              );
              if (p != null) setState(() => _periodFrom = p);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'من تاريخ (اختياري)', border: OutlineInputBorder(), isDense: true),
              child: Text(
                _periodFrom != null ? dateFmt.format(_periodFrom!) : '—',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: InkWell(
            onTap: () async {
              final p = await showDatePicker(
                context: context,
                initialDate: _periodTo ?? _date,
                firstDate: DateTime(2024),
                lastDate: DateTime(2030),
              );
              if (p != null) setState(() => _periodTo = p);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'إلى تاريخ (اختياري)', border: OutlineInputBorder(), isDense: true),
              child: Text(
                _periodTo != null ? dateFmt.format(_periodTo!) : '—',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _submit(
    AppProvider provider,
    String? validClientId,
    ClientModel? selectedClient,
    String? validNurseName,
  ) async {
    // STRICT MANDATORY REJECTION: Refuse transaction if required Client or Nurse is NOT explicitly chosen!
    if (_txType == 'client_payment' && validClientId == null) {
      setState(() => _clientSelectionError = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⛔ تم رفض المعاملة: يجب اختيار اسم العميل أولاً!', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }
    if ((_txType == 'nurse_payout' || _txType == 'nurse_advance') && (validNurseName == null || validClientId == null)) {
      setState(() {
        _nurseSelectionError = validNurseName == null;
        _clientSelectionError = validClientId == null;
      });
      final missing = [
        if (validNurseName == null) 'اسم مقدم الخدمة',
        if (validClientId == null) 'اسم العميل / الحالة',
      ].join(' و ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⛔ تم رفض المعاملة: يجب تحديد $missing أولاً قبل الحفظ!', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    if (amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال مبلغ صحيح أكبر من صفر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final dateFmt = ArabicDateFmt.date;
      final daysCount = int.tryParse(_daysCtrl.text.trim());

      if (_txType == 'client_payment') {
        if (validClientId == null) return;
        final noteParts = <String>[];
        if (_periodFrom != null && _periodTo != null) {
          noteParts.add('الفترة: ${dateFmt.format(_periodFrom!)} ← ${dateFmt.format(_periodTo!)}');
        } else if (_periodTo != null) {
          noteParts.add('مسدد حتى: ${dateFmt.format(_periodTo!)}');
        }
        if (daysCount != null && daysCount > 0) {
          noteParts.add('$daysCount يوم');
        }
        if (_notesCtrl.text.trim().isNotEmpty) {
          noteParts.add(_notesCtrl.text.trim());
        }
        await provider.recordPayment(
          clientId: validClientId,
          amount: amt,
          paymentDate: _date,
          paymentChannel: _channel,
          notes: noteParts.join(' | '),
        );
      } else if (_txType == 'nurse_payout') {
        if (validNurseName == null) return;
        final advDed = double.tryParse(_advanceDeductCtrl.text.trim()) ?? 0.0;
        final netCheck = (amt - advDed).clamp(0.0, double.infinity);
        final dup = provider.findDuplicateSameDayNurseTx(
          nurseName: validNurseName,
          amount: netCheck > 0 ? netCheck : amt,
          date: _date,
          type: 'payout',
        );
        if (dup != null && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (c) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.orange),
                    SizedBox(width: 8),
                    Expanded(child: Text('تنبيه: احتمال صرف مكرر في نفس اليوم!', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900))),
                  ],
                ),
                content: Text(
                  'تم تسجيل صرف مستحقات للممرض "$validNurseName" بنفس المبلغ (${dup.amount.toStringAsFixed(0)} ج.م) في نفس التاريخ (${ArabicDateFmt.date.format(_date)}) بالفعل!\nهل أنت متأكد أنها حركة جديدة وليست تكراراً بالخطأ؟',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('تراجع (منع التكرار)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('نعم، سجلها كحركة جديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          );
          if (proceed != true) {
            if (mounted) setState(() => _isSaving = false);
            return;
          }
        }
        await provider.recordNursePayoutWithAdvanceDeduction(
          nurseName: validNurseName,
          grossAmount: amt,
          advanceDeducted: advDed,
          date: _date,
          paymentChannel: _channel,
          notes: _notesCtrl.text.trim(),
          clientId: _selectedClientId,
          clientName: selectedClient?.name,
          periodFrom: _periodFrom,
          periodTo: _periodTo,
          daysCount: daysCount,
        );
      } else if (_txType == 'nurse_advance') {
        if (validNurseName == null) return;
        final dupAdv = provider.findDuplicateSameDayNurseTx(
          nurseName: validNurseName,
          amount: amt,
          date: _date,
          type: 'advance',
        );
        if (dupAdv != null && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (c) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.orange),
                    SizedBox(width: 8),
                    Expanded(child: Text('تنبيه: احتمال سلفة مكررة في نفس اليوم!', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900))),
                  ],
                ),
                content: Text(
                  'تم تسجيل سلفة للممرض "$validNurseName" بنفس المبلغ (${dupAdv.amount.toStringAsFixed(0)} ج.م) في نفس التاريخ (${ArabicDateFmt.date.format(_date)}) بالفعل!\nهل أنت متأكد أنها سلفة جديدة وليست تكراراً بالخطأ؟',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('تراجع (منع التكرار)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('نعم، سجلها كسلفة جديدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          );
          if (proceed != true) {
            if (mounted) setState(() => _isSaving = false);
            return;
          }
        }
        await provider.recordNurseTransaction(
          nurseName: validNurseName,
          amount: amt,
          date: _date,
          type: 'advance',
          paymentChannel: _channel,
          notes: _notesCtrl.text.trim(),
          clientId: _selectedClientId,
          clientName: selectedClient?.name,
        );
      } else if (_txType == 'partner_loan') {
        final months = _partnerRepayType == 'installments' ? (int.tryParse(_monthsCtrl.text.trim()) ?? 1) : 1;
        final pName = _selectedPartner == 'shimaa'
            ? 'أ/ شيماء (المتابعة والتشغيل)'
            : (_selectedPartner == 'zezo' ? 'أ/ محمد عبدالعزيز (الحسابات)' : 'م. محمد وهدان');
        await provider.recordPartnerLoan(
          partnerUsername: _selectedPartner,
          partnerName: pName,
          totalAmount: amt,
          date: _date,
          repaymentType: _partnerRepayType,
          installmentMonths: months > 0 ? months : 1,
          paymentChannel: _channel,
          notes: _notesCtrl.text.trim(),
        );
      } else if (_txType == 'expense') {
        final title = _titleCtrl.text.trim().isNotEmpty ? _titleCtrl.text.trim() : 'مصروف عام';
        await provider.recordExpense(
          title: title,
          category: _expenseCategory,
          amount: amt,
          expenseDate: _date,
          paymentChannel: _channel,
          notes: _notesCtrl.text.trim(),
        );
      } else if (_txType == 'establishment_debt') {
        final partnerKey = _selectedPartner == 'zezo' ? 'zezo' : 'shimaa';
        await provider.addEstablishmentDebtTransaction(
          date: _date,
          partnerUsername: partnerKey,
          amount: amt,
          type: _estDebtType,
          method: _estDebtMethod,
          monthLabel: _monthLabelCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم اعتماد وحفظ الحركة وتحديث جميع الأرصدة والتحليلات بنجاح ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            backgroundColor: Color(0xFF059669),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
