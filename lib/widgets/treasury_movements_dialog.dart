import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../models/expense_model.dart';
import '../models/payment_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import 'daily_reconciliation_dialog.dart';
import 'expense_dialog.dart';
import 'payment_dialog.dart';
import '../utils/arabic_date_format.dart';

class _TreasuryEntry {
  final String id;
  final bool isIncome; // true = Payment (وارد), false = Expense (منصرف)
  final String title;
  final String categoryLabel;
  final double amount;
  final DateTime date;
  final DateTime createdAt;
  final String channel; // 'bank' | 'wallet' | 'cash'
  final String notes;
  final String recordedBy;
  final PaymentModel? payment;
  final ExpenseModel? expense;
  double balanceAfter = 0.0;

  _TreasuryEntry({
    required this.id,
    required this.isIncome,
    required this.title,
    required this.categoryLabel,
    required this.amount,
    required this.date,
    required this.createdAt,
    required this.channel,
    required this.notes,
    required this.recordedBy,
    this.payment,
    this.expense,
  });
}

class TreasuryMovementsDialog extends StatefulWidget {
  final String initialChannel; // 'all' | 'bank' | 'wallet' | 'cash'

  const TreasuryMovementsDialog({
    super.key,
    this.initialChannel = 'all',
  });

  @override
  State<TreasuryMovementsDialog> createState() => _TreasuryMovementsDialogState();
}

class _TreasuryMovementsDialogState extends State<TreasuryMovementsDialog> {
  late String _selectedChannel; // 'all' | 'bank' | 'wallet' | 'cash'
  String _selectedType = 'all'; // 'all' | 'in' | 'out'
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedChannel = widget.initialChannel;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _fmtMoney(double v) => '${NumberFormat('#,##0', 'ar').format(v.round())} ج.م';

  String _channelLabel(String ch) {
    switch (ch) {
      case 'bank':
        return '🏦 بنك';
      case 'wallet':
        return '📱 محفظة';
      case 'cash':
      default:
        return '💵 كاش';
    }
  }

  Color _channelColor(String ch) {
    switch (ch) {
      case 'bank':
        return const Color(0xFF1E3A8A);
      case 'wallet':
        return const Color(0xFF0F766E);
      case 'cash':
      default:
        return const Color(0xFF047857);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final mq = MediaQuery.of(context);
    final isMobile = mq.size.width < 600;
    final dateFmt = ArabicDateFmt.date;
    final canEdit = provider.canEditAnyData || provider.isAccountant || provider.isManager;

    // 1. Determine opening balance for the chosen channel scope
    final double openingBase;
    switch (_selectedChannel) {
      case 'bank':
        openingBase = provider.bankOpeningBalance;
        break;
      case 'wallet':
        openingBase = provider.walletOpeningBalance;
        break;
      case 'cash':
        openingBase = provider.cashOpeningBalance;
        break;
      default:
        openingBase = provider.bankOpeningBalance +
            provider.walletOpeningBalance +
            provider.cashOpeningBalance;
    }

    // 2. Build unified ledger (Payments = وارد +, Expenses = منصرف -)
    final List<_TreasuryEntry> channelEntries = [];
    for (final p in provider.payments) {
      if (_selectedChannel != 'all' && p.paymentChannel != _selectedChannel) continue;
      final isRefund = p.amount < 0;
      channelEntries.add(_TreasuryEntry(
        id: p.id,
        isIncome: !isRefund,
        title: isRefund ? 'رد رصيد للعميل: ${p.clientName}' : 'تحصيل من العميل: ${p.clientName}',
        categoryLabel: isRefund ? 'منصرف / رد رصيد عميل' : 'وارد / تحصيل عملاء',
        amount: p.amount.abs(),
        date: p.paymentDate,
        createdAt: p.createdAt,
        channel: p.paymentChannel,
        notes: p.notes,
        recordedBy: p.receivedBy,
        payment: p,
      ));
    }
    for (final e in provider.expenses) {
      if (_selectedChannel != 'all' && e.paymentChannel != _selectedChannel) continue;
      channelEntries.add(_TreasuryEntry(
        id: e.id,
        isIncome: false,
        title: e.title,
        categoryLabel: e.categoryArabic,
        amount: e.amount,
        date: e.expenseDate,
        createdAt: e.createdAt,
        channel: e.paymentChannel,
        notes: e.notes,
        recordedBy: e.recordedBy,
        expense: e,
      ));
    }

    // 3. Compute exact chronological running balance from openingBase
    channelEntries.sort((a, b) {
      final dCmp = a.date.compareTo(b.date);
      if (dCmp != 0) return dCmp;
      return a.createdAt.compareTo(b.createdAt);
    });
    double running = openingBase;
    double totalIn = 0.0;
    double totalOut = 0.0;
    for (final item in channelEntries) {
      if (item.isIncome) {
        running += item.amount;
        totalIn += item.amount;
      } else {
        running -= item.amount;
        totalOut += item.amount;
      }
      item.balanceAfter = running;
    }

    // 4. Reverse to newest-first and apply type/search display filters
    final q = _searchQuery.trim().toLowerCase();
    final visibleEntries = channelEntries.reversed.where((item) {
      if (_selectedType == 'in' && !item.isIncome) return false;
      if (_selectedType == 'out' && item.isIncome) return false;
      if (q.isNotEmpty) {
        final hay = '${item.title} ${item.categoryLabel} ${item.notes} ${item.recordedBy}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 24, vertical: isMobile ? 14 : 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 780,
            maxHeight: mq.size.height * 0.90,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Navy Header
              Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 18, vertical: 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A2540), Color(0xFF0F766E)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'حركة الخزينة والسيولة النقدية 💵',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          Text(
                            'كشف تفصيلي لجميع الوارد والمنصرف والأرصدة مع إمكانية التعديل الفوري',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white.withValues(alpha: 0.9)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'مطابقة رصيد البرنامج مع البنك الفعلي واكتشاف أي فرق',
                      child: InkWell(
                        onTap: () => _showBankReconciliationChecker(context, provider),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF6EE7B7).withValues(alpha: 0.6)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.balance_rounded, color: Color(0xFFA7F3D0), size: 15),
                              SizedBox(width: 4),
                              Text(
                                'مطابقة البنك',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'مطابقة وتقفيل الدرج اليومي',
                      child: InkWell(
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (_) => const DailyReconciliationDialog(),
                          );
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_clock_rounded, color: Colors.amberAccent, size: 15),
                              SizedBox(width: 4),
                              Text(
                                'تقفيل الدرج',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      tooltip: 'إغلاق',
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: ListView(
                  padding: EdgeInsets.all(isMobile ? 10 : 14),
                  children: [
                    // 1. Live Channel Cards (clickable to filter by channel)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildChannelKpiCard(
                          label: '💰 إجمالي السيولة',
                          value: _fmtMoney(provider.totalTreasuryBalance),
                          sub: 'افتتاحي: ${_fmtMoney(provider.bankOpeningBalance + provider.walletOpeningBalance + provider.cashOpeningBalance)}',
                          color: const Color(0xFF0A2540),
                          isSelected: _selectedChannel == 'all',
                          onTap: () => setState(() => _selectedChannel = 'all'),
                          width: isMobile ? (mq.size.width - 48) / 2 : 176,
                        ),
                        _buildChannelKpiCard(
                          label: '🏦 البنك',
                          value: _fmtMoney(provider.currentBankBalance),
                          sub: 'افتتاحي: ${_fmtMoney(provider.bankOpeningBalance)}',
                          color: const Color(0xFF1E3A8A),
                          isSelected: _selectedChannel == 'bank',
                          onTap: () => setState(() => _selectedChannel = 'bank'),
                          width: isMobile ? (mq.size.width - 48) / 2 : 176,
                        ),
                        _buildChannelKpiCard(
                          label: '📱 المحفظة',
                          value: _fmtMoney(provider.currentWalletBalance),
                          sub: 'افتتاحي: ${_fmtMoney(provider.walletOpeningBalance)}',
                          color: const Color(0xFF0F766E),
                          isSelected: _selectedChannel == 'wallet',
                          onTap: () => setState(() => _selectedChannel = 'wallet'),
                          width: isMobile ? (mq.size.width - 48) / 2 : 176,
                        ),
                        _buildChannelKpiCard(
                          label: '💵 الكاش',
                          value: _fmtMoney(provider.currentCashBalance),
                          sub: 'افتتاحي: ${_fmtMoney(provider.cashOpeningBalance)}',
                          color: const Color(0xFF047857),
                          isSelected: _selectedChannel == 'cash',
                          onTap: () => setState(() => _selectedChannel = 'cash'),
                          width: isMobile ? (mq.size.width - 48) / 2 : 176,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 2. Quick Actions Row (Add Income / Add Expense / Edit Opening Balances)
                    if (canEdit || provider.canRecordPayment || provider.canRecordExpense)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (provider.canRecordPayment || canEdit)
                            ElevatedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => const PaymentDialog(),
                                );
                              },
                              icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                              label: const Text('تسجيل وارد (تحصيل)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          if (provider.canRecordExpense || canEdit)
                            ElevatedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => const ExpenseDialog(),
                                );
                              },
                              icon: const Icon(Icons.remove_circle_outline_rounded, size: 16),
                              label: const Text('تسجيل منصرف (مصروف)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          if (canEdit)
                            OutlinedButton.icon(
                              onPressed: () => _showEditOpeningBalancesDialog(context, provider),
                              icon: const Icon(Icons.edit_rounded, size: 15),
                              label: const Text('تعديل الأرصدة الافتتاحية', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0A2540),
                                side: const BorderSide(color: Color(0xFF0A2540)),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 10),

                    // 3. Summary Bar for Selected Channel
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          _miniStat('الرصيد الافتتاحي', _fmtMoney(openingBase), const Color(0xFF334155)),
                          _miniStat('إجمالي الوارد (+)', '+${_fmtMoney(totalIn)}', const Color(0xFF059669)),
                          _miniStat('إجمالي المنصرف (-)', '-${_fmtMoney(totalOut)}', const Color(0xFFDC2626)),
                          _miniStat('الرصيد الحالي', _fmtMoney(running), const Color(0xFF0A2540)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 4. Filter Pills + Search Box
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceChip(
                          label: Text('الكل (${channelEntries.length})', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          selected: _selectedType == 'all',
                          onSelected: (_) => setState(() => _selectedType = 'all'),
                        ),
                        ChoiceChip(
                          label: const Text('وارد فقط (+)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          selected: _selectedType == 'in',
                          selectedColor: const Color(0xFFDCFCE7),
                          onSelected: (_) => setState(() => _selectedType = 'in'),
                        ),
                        ChoiceChip(
                          label: const Text('منصرف فقط (-)', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                          selected: _selectedType == 'out',
                          selectedColor: const Color(0xFFFEE2E2),
                          onSelected: (_) => setState(() => _selectedType = 'out'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم عميل، مصروف، سلفة، أو ملاحظة...',
                        hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 5. Movements List
                    if (visibleEntries.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Center(
                          child: Text(
                            'لا توجد حركات مسجلة تطابق الفلتر الحالي',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                          ),
                        ),
                      )
                    else
                      ...visibleEntries.map((item) => _buildMovementCard(
                            context: context,
                            provider: provider,
                            item: item,
                            dateFmt: dateFmt,
                            canEdit: canEdit,
                          )),

                    const SizedBox(height: 8),
                    // 6. Opening Balance Anchor Row
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.flag_rounded, color: Color(0xFF0A2540), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedChannel == 'all'
                                  ? 'الرصيد الافتتاحي المبدئي للخزينة (بنك + محفظة + كاش)'
                                  : 'الرصيد الافتتاحي (${_channelLabel(_selectedChannel)})',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                            ),
                          ),
                          Text(
                            _fmtMoney(openingBase),
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0A2540)),
                          ),
                          if (canEdit) ...[
                            const SizedBox(width: 6),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.edit_outlined, size: 17, color: Color(0xFF0F766E)),
                              tooltip: 'تعديل الرصيد الافتتاحي',
                              onPressed: () => _showEditOpeningBalancesDialog(context, provider),
                            ),
                          ],
                        ],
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

  Widget _buildChannelKpiCard({
    required String label,
    required String value,
    required String sub,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
    required double width,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.12) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : const Color(0xFFE2E8F0),
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w800, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              sub,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }

  Widget _buildMovementCard({
    required BuildContext context,
    required AppProvider provider,
    required _TreasuryEntry item,
    required ArabicDateFmt dateFmt,
    required bool canEdit,
  }) {
    final accent = item.isIncome ? const Color(0xFF059669) : const Color(0xFFDC2626);
    final bg = item.isIncome ? const Color(0xFFF0FDF4) : const Color(0xFFFEF2F2);
    final chColor = _channelColor(item.channel);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withValues(alpha: 0.25)),
                ),
                child: Icon(
                  item.isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                  color: accent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.categoryLabel,
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: accent),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: chColor.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _channelLabel(item.channel),
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: chColor),
                          ),
                        ),
                        Text(
                          '📅 ${dateFmt.format(item.date)}',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                      ],
                    ),
                    if (item.notes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        '📝 ${item.notes}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${item.isIncome ? "+" : "-"}${_fmtMoney(item.amount)}',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: accent),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'الرصيد: ${_fmtMoney(item.balanceAfter)}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0A2540)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (canEdit) ...[
            const Divider(height: 14, color: Color(0xFFF1F5F9)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'بواسطة: ${item.recordedBy}',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        if (item.isIncome && item.payment != null) {
                          _showEditPaymentDialog(context, provider, item.payment!);
                        } else if (!item.isIncome && item.expense != null) {
                          _showEditExpenseDialog(context, provider, item.expense!);
                        }
                      },
                      icon: const Icon(Icons.edit_rounded, size: 13),
                      label: const Text('تعديل', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F766E),
                        side: const BorderSide(color: Color(0xFF0F766E)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _confirmDeleteEntry(context, provider, item),
                      icon: const Icon(Icons.delete_outline_rounded, size: 14),
                      label: const Text('حذف', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        backgroundColor: const Color(0xFFFEF2F2),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // =========================================================================
  // Edit Payment Dialog (تعديل حركة وارد)
  // =========================================================================
  void _showEditPaymentDialog(BuildContext context, AppProvider provider, PaymentModel payment) {
    final amountCtrl = TextEditingController(text: payment.amount.toStringAsFixed(0));
    final notesCtrl = TextEditingController(text: payment.notes);
    DateTime selectedDate = payment.paymentDate;
    String selectedChannel = payment.paymentChannel;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              'تعديل حركة وارد (${payment.clientName})',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ (ج.م)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.payments_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedChannel,
                    decoration: const InputDecoration(
                      labelText: 'قناة الاستلام (الخزينة)',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 الخزينة النقدية (كاش)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => selectedChannel = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) setDlgState(() => selectedDate = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'تاريخ التحصيل',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.calendar_today_rounded),
                      ),
                      child: Text(
                        ArabicDateFmt.date.format(selectedDate),
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                onPressed: () async {
                  final amt = double.tryParse(amountCtrl.text.trim());
                  if (amt == null || amt <= 0) return;
                  Navigator.pop(ctx);
                  await provider.updatePayment(
                    paymentId: payment.id,
                    amount: amt,
                    paymentDate: selectedDate,
                    paymentChannel: selectedChannel,
                    notes: notesCtrl.text,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تعديل حركة الوارد وتحديث رصيد الخزينة بنجاح ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: Color(0xFF059669),
                      ),
                    );
                  }
                },
                child: const Text('حفظ التعديل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // Edit Expense Dialog (تعديل حركة منصرف مع تزامن تلقائي للسلف والمستحقات)
  // =========================================================================
  void _showEditExpenseDialog(BuildContext context, AppProvider provider, ExpenseModel expense) {
    final titleCtrl = TextEditingController(text: expense.title);
    final amountCtrl = TextEditingController(text: expense.amount.toStringAsFixed(0));
    final notesCtrl = TextEditingController(text: expense.notes);
    DateTime selectedDate = expense.expenseDate;
    String selectedChannel = expense.paymentChannel;
    String selectedCategory = expense.category;

    final catLower = expense.category.toLowerCase().trim();
    final bool isPartnerSettlement = catLower == 'partner_settlement';
    final bool isLinkedAccount = catLower == 'nurse_advance' || catLower == 'nurse_dues' || catLower == 'partner_loan';

    const standardCategories = <String, String>{
      'marketing': 'إعلانات وتسويق',
      'nurse_salary': 'رواتب تمريض',
      'nurse_dues': 'صرف مستحقات تمريض',
      'nurse_advance': 'سلفة تمريض',
      'transportation': 'انتقالات ومواصلات',
      'medical_supplies': 'مستلزمات وأدوات طبية',
      'advances': 'سلف وعُهد تمريض',
      'admin': 'مصاريف إدارية ومقر',
      'partner_loan': 'سلفة شريك',
      'partner_settlement': 'تصفية أرباح الشركاء',
      'other': 'مصروفات أخرى',
    };
    if (!standardCategories.containsKey(selectedCategory)) {
      selectedCategory = 'other';
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text(
              'تعديل حركة منصرف بالخزينة',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isLinkedAccount)
                    Container(
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: const Text(
                        'ملاحظة: هذه الحركة مرتبطة بحساب ممرض/شريك — أي تعديل هنا سيتحدث تلقائياً في كشف حسابه أيضاً لمنع أي فرق محاسبي.',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                      ),
                    ),
                  if (isPartnerSettlement)
                    Container(
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: const Text(
                        'حركة تصفية أرباح شركاء: يمكنك تعديل القناة أو التاريخ أو الملاحظات، ولتعديل المبلغ يرجى حذف التصفية وإعادة اعتمادها.',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                      ),
                    ),
                  TextField(
                    controller: titleCtrl,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      labelText: 'البيان / العنوان',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    enabled: !isPartnerSettlement,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ (ج.م)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.money_off_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (!isLinkedAccount && !isPartnerSettlement) ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'التصنيف',
                        border: OutlineInputBorder(),
                      ),
                      items: standardCategories.entries
                          .where((e) => e.key != 'partner_settlement' && e.key != 'partner_loan' && e.key != 'nurse_advance' && e.key != 'nurse_dues')
                          .map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDlgState(() => selectedCategory = v);
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: selectedChannel,
                    decoration: const InputDecoration(
                      labelText: 'قناة الصرف (الخزينة)',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('🏦 الحساب البنكي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'wallet', child: Text('📱 محفظة إلكترونية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                      DropdownMenuItem(value: 'cash', child: Text('💵 الخزينة النقدية (كاش)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold))),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => selectedChannel = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) setDlgState(() => selectedDate = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'تاريخ الصرف',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.calendar_today_rounded),
                      ),
                      child: Text(
                        ArabicDateFmt.date.format(selectedDate),
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
                onPressed: () async {
                  final amt = double.tryParse(amountCtrl.text.trim());
                  if (amt == null || amt <= 0) return;
                  Navigator.pop(ctx);
                  await provider.updateExpense(
                    expenseId: expense.id,
                    title: titleCtrl.text,
                    category: selectedCategory,
                    amount: amt,
                    expenseDate: selectedDate,
                    paymentChannel: selectedChannel,
                    notes: notesCtrl.text,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تعديل حركة المنصرف وتحديث رصيد الخزينة بنجاح ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        backgroundColor: Color(0xFF0F766E),
                      ),
                    );
                  }
                },
                child: const Text('حفظ التعديل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // Delete Movement Confirmation
  // =========================================================================
  void _confirmDeleteEntry(BuildContext context, AppProvider provider, _TreasuryEntry item) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('تأكيد حذف الحركة من الخزينة', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
          content: Text(
            'هل أنت متأكد من حذف حركة «${item.title}» بقيمة ${_fmtMoney(item.amount)}؟\nسيتم تعديل رصيد الخزينة وأي حساب مرتبط تلقائياً.',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
              onPressed: () async {
                Navigator.pop(ctx);
                if (item.isIncome) {
                  await provider.deletePayment(item.id);
                } else {
                  await provider.deleteExpense(item.id);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم حذف الحركة وتحديث رصيد الخزينة بنجاح ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      backgroundColor: Color(0xFFDC2626),
                    ),
                  );
                }
              },
              child: const Text('تأكيد الحذف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // Edit Opening Balances Dialog (تعديل الأرصدة الافتتاحية للبنك والمحفظة والكاش)
  // =========================================================================
  void _showEditOpeningBalancesDialog(BuildContext context, AppProvider provider) {
    final bankCtrl = TextEditingController(text: provider.bankOpeningBalance.toStringAsFixed(0));
    final walletCtrl = TextEditingController(text: provider.walletOpeningBalance.toStringAsFixed(0));
    final cashCtrl = TextEditingController(text: provider.cashOpeningBalance.toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('تعديل الأرصدة الافتتاحية للخزينة', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: bankCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(
                    labelText: '🏦 الرصيد الافتتاحي للبنك (ج.م)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: walletCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(
                    labelText: '📱 الرصيد الافتتاحي للمحفظة (ج.م)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: cashCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(
                    labelText: '💵 الرصيد الافتتاحي للكاش (ج.م)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
              onPressed: () async {
                final b = double.tryParse(bankCtrl.text.trim()) ?? provider.bankOpeningBalance;
                final w = double.tryParse(walletCtrl.text.trim()) ?? provider.walletOpeningBalance;
                final c = double.tryParse(cashCtrl.text.trim()) ?? provider.cashOpeningBalance;
                Navigator.pop(ctx);
                await provider.updateOpeningBalances(bank: b, wallet: w, cash: c);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم تحديث الأرصدة الافتتاحية بنجاح ✓', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      backgroundColor: AppTheme.primary,
                    ),
                  );
                }
              },
              child: const Text('حفظ الأرصدة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showBankReconciliationChecker(BuildContext context, AppProvider provider) {
    final actualCtrl = TextEditingController(
      text: provider.totalTreasuryBalance.toStringAsFixed(0),
    );
    final dateFmt = ArabicDateFmt.date;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final appBank = provider.currentBankBalance;
          final appTotal = provider.totalTreasuryBalance;
          final actualVal = double.tryParse(actualCtrl.text.trim().replaceAll(',', '')) ?? appTotal;
          final diff = appTotal - actualVal; // موجب = البرنامج أزيد، سالب = البنك الفعلي أزيد
          final absDiff = diff.abs();
          final isMatched = absDiff < 0.5;

          final matchingExpenses = !isMatched
              ? provider.expenses
                  .where((e) => (e.amount - absDiff).abs() < 1.0)
                  .toList()
              : <ExpenseModel>[];
          final matchingPayments = !isMatched
              ? provider.payments
                  .where((p) => (p.amount.abs() - absDiff).abs() < 1.0)
                  .toList()
              : <PaymentModel>[];

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Row(
                children: [
                  Icon(Icons.balance_rounded, color: Color(0xFF0F766E)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'مطابقة رصيد الخزينة مع البنك الفعلي ⚖️',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('رصيد الخزينة في البرنامج الآن:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                Text(_fmtMoney(appTotal), style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                              ],
                            ),
                            if ((appBank - appTotal).abs() >= 1) ...[
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('منها الحساب البنكي:', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                                  Text(_fmtMoney(appBank), style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A))),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: actualCtrl,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w900),
                        decoration: InputDecoration(
                          labelText: 'اكتب الرصيد الفعلي الموجود في البنك الآن (ج.م)',
                          labelStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                          suffixText: 'ج.م',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isMatched ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isMatched ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isMatched
                                  ? '✅ الرصيد مطابق للبنك الفعلي 100% (فرق 0 ج.م)'
                                  : (diff > 0
                                      ? '⚠️ البرنامج أزيد من الفعلي بمبلغ: +${_fmtMoney(absDiff)}'
                                      : '⚠️ البنك الفعلي أزيد من البرنامج بمبلغ: +${_fmtMoney(absDiff)}'),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: isMatched ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                              ),
                            ),
                            if (!isMatched) ...[
                              const SizedBox(height: 4),
                              Text(
                                diff > 0
                                    ? 'احتمال وجود مصروف أو صرف تمريض خرج من البنك ولم يُسجّل في البرنامج (أو تحصيل مسجّل بالزيادة).'
                                    : 'احتمال وجود تحصيل دخل البنك ولم يُسجّل في البرنامج (أو مصروف مسجّل مرتين بالخطأ).',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7F1D1D)),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!isMatched && (matchingExpenses.isNotEmpty || matchingPayments.isNotEmpty)) ...[
                        const SizedBox(height: 12),
                        Text(
                          '🔎 حركات مسجلة بنفس مبلغ الفرق (${_fmtMoney(absDiff)}) لمراجعتها فوراً:',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 6),
                        ...matchingExpenses.take(5).map((e) => Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFDE68A)),
                              ),
                              child: Text(
                                'منصرف • ${dateFmt.format(e.expenseDate)} • ${e.title} (${_fmtMoney(e.amount)})',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                              ),
                            )),
                        ...matchingPayments.take(5).map((p) => Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFA7F3D0)),
                              ),
                              child: Text(
                                'تحصيل • ${dateFmt.format(p.paymentDate)} • ${p.clientName} (${_fmtMoney(p.amount)})',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                              ),
                            )),
                      ],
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
          );
        },
      ),
    );
  }
}
