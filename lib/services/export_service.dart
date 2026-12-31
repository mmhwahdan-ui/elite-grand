import 'dart:convert';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../models/expense_model.dart';
import '../models/payment_model.dart';
import '../models/partner_settlement_model.dart';
import '../models/period_financial_summary.dart';
import '../models/settlement_report_model.dart';
import '../providers/app_provider.dart';

import 'export_stub.dart'
    if (dart.library.js_interop) 'export_web.dart';
import '../utils/arabic_date_format.dart';

class ExportService {
  static const ArabicDateFmt _dateFormat = ArabicDateFmt.date;
  static const String _xlsxMimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  // Styles
  static final CellStyle _headerStyle = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: ExcelColor.fromHexString('#0A2540'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _subHeaderStyle = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: ExcelColor.fromHexString('#1E5180'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _titleStyle = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: ExcelColor.fromHexString('#0052CC'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _totalRowStyle = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.fromHexString('#E3F2FD'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );

  static CellValue _cell(dynamic val) {
    if (val == null) return TextCellValue('');
    if (val is int) return IntCellValue(val);
    if (val is double) {
      if (val == val.roundToDouble()) {
        return IntCellValue(val.toInt());
      }
      return DoubleCellValue(double.parse(val.toStringAsFixed(2)));
    }
    if (val is bool) return TextCellValue(val ? 'نعم' : 'لا');
    return TextCellValue(val.toString());
  }

  static void _styleRow(Sheet sheet, int rowIndex, int colCount, CellStyle style) {
    for (int col = 0; col < colCount; col++) {
      final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: rowIndex));
      cell.cellStyle = style;
    }
  }

  static Sheet _createSheet(Excel excel, String sheetName) {
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != sheetName) {
      excel.rename(defaultSheet, sheetName);
    }
    final sheet = excel[sheetName];
    sheet.isRTL = true;
    return sheet;
  }

  static void _saveExcel(Excel excel, String fileName) {
    final bytes = excel.save();
    if (bytes != null) {
      saveAndDownloadBytes(bytes, fileName, _xlsxMimeType);
    }
  }

  // 1. Export Clients Ledger to Excel (.xlsx)
  static void exportClientsToExcel(AppProvider provider) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'العملاء والحالات');

    final headers = [
      'اسم العميل',
      'نوع العميل',
      'الرصيد الافتتاحي (ج.م)',
      'رقم الهاتف',
      'العنوان',
      'الحالة الصحية',
      'نوع الشيفت',
      'سعر العميل (ج.م)',
      'يومية الممرض (ج.م)',
      'مكسب الشركة اليومي (ج.م)',
      'تاريخ البدء',
      'تاريخ الإنهاء',
      'عدد الأيام المنفذة',
      'إجمالي تعاقد العميل (ج.م)',
      'إجمالي أجر وتكلفة التمريض (ج.م)',
      'إجمالي مكسب الشركة (ج.م)',
      'المدفوع نقداً (ج.م)',
      'الرصيد ومستحقات الشركة',
      'حالة الخدمة',
      'الممرض المسند',
      'ملاحظات',
    ];

    sheet.appendRow(headers.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _headerStyle);

    for (var c in provider.clients) {
      final paid = provider.getClientTotalPaid(c.id);
      final bal = provider.getClientBalance(c);
      final servedDays = provider.getClientServedDaysCount(c);
      final clientCost = provider.getClientAccruedCost(c);
      final nurseCost = provider.getClientNurseCost(c);
      final profit = provider.getClientCompanyProfit(c);

      final balanceText = bal < 0
          ? 'مستحق على العميل: ${bal.abs().toStringAsFixed(0)} ج.م'
          : (bal > 0 ? 'مستحق للعميل: ${bal.toStringAsFixed(0)} ج.م' : 'خالص');

      final row = [
        c.name,
        c.isExistingClient ? 'عميل حالي' : 'عميل جديد',
        c.openingBalance,
        c.phone,
        c.address,
        c.healthCondition,
        c.serviceTypeArabic,
        c.dailyPrice,
        c.nurseDailyPrice,
        c.dailyCompanyProfit,
        c.startDate != null ? _dateFormat.format(c.startDate!) : 'لم تبدأ',
        c.endDate != null ? _dateFormat.format(c.endDate!) : (c.startDate != null ? 'مستمرة' : '-'),
        servedDays,
        clientCost,
        nurseCost,
        profit,
        paid,
        balanceText,
        c.statusArabic,
        c.nurseAssigned ?? '-',
        c.notes,
      ];

      sheet.appendRow(row.map(_cell).toList());
    }

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'تقرير_حالات_وعملاء_إيليت_جراند_$dateStr.xlsx');
  }

  // 2. Export Payments Ledger to Excel (.xlsx)
  static void exportPaymentsToExcel(AppProvider provider) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'المقبوضات والتحصيلات');

    final headers = [
      'التاريخ',
      'اسم العميل',
      'المبلغ المحصل (ج.م)',
      'مكان التحصيل والإيداع',
      'المستلم',
      'ملاحظات',
    ];

    sheet.appendRow(headers.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _headerStyle);

    double totalAmount = 0;
    for (var p in provider.payments) {
      totalAmount += p.amount;
      final row = [
        _dateFormat.format(p.paymentDate),
        p.clientName,
        p.amount,
        p.channelArabic,
        p.receivedBy,
        p.notes,
      ];
      sheet.appendRow(row.map(_cell).toList());
    }

    // Total Row
    final totalRow = ['الإجمالي', '', totalAmount, '', '', ''];
    sheet.appendRow(totalRow.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _totalRowStyle);

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'سجل_مقبوضات_وتحصيلات_إيليت_جراند_$dateStr.xlsx');
  }

  // 3. Export Expenses to Excel (.xlsx)
  static void exportExpensesToExcel(AppProvider provider) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'المصروفات');

    final headers = [
      'التاريخ',
      'بند المصروف',
      'بيان وتفاصيل المصروف',
      'المبلغ (ج.م)',
      'قناة الدفع والصرف',
      'سُجل بواسطة',
      'يخص مريض',
      'ملاحظات',
    ];

    sheet.appendRow(headers.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _headerStyle);

    double totalAmount = 0;
    for (var exp in provider.expenses) {
      totalAmount += exp.amount;
      String clientName = 'عام للشركة';
      if (exp.relatedClientId != null) {
        final matches = provider.clients.where((c) => c.id == exp.relatedClientId);
        if (matches.isNotEmpty) {
          clientName = matches.first.name;
        }
      }

      final row = [
        _dateFormat.format(exp.expenseDate),
        exp.categoryArabic,
        exp.title,
        exp.amount,
        exp.channelArabic,
        exp.recordedBy,
        clientName,
        exp.notes,
      ];
      sheet.appendRow(row.map(_cell).toList());
    }

    // Total Row
    final totalRow = ['الإجمالي', '', '', totalAmount, '', '', '', ''];
    sheet.appendRow(totalRow.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _totalRowStyle);

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'تقرير_مصروفات_إيليت_جراند_$dateStr.xlsx');
  }

  // 4. Export Comprehensive Financial Statement to Excel (.xlsx)
  static void exportFinancialReportToExcel(AppProvider provider) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'التقرير المالي الشامل');

    final nowStr = ArabicDateFmt.dateTime.format(DateTime.now());

    // Title
    sheet.appendRow([_cell('تقرير المركز المالي والأرباح التشغيلية وحسابات البنوك - شركة إيليت جراند')]);
    _styleRow(sheet, sheet.maxRows - 1, 5, _titleStyle);
    sheet.appendRow([_cell('تاريخ استخراج التقرير: $nowStr')]);
    sheet.appendRow([_cell('')]);

    // Section 1: Treasury & Liquidity
    sheet.appendRow([_cell('أرصدة الحسابات ومصادر السيولة النقدية والبنكية')]);
    _styleRow(sheet, sheet.maxRows - 1, 5, _subHeaderStyle);

    final treasuryHeaders = [
      'الحساب / القناة',
      'رصيد أول المدة (ج.م)',
      'إجمالي التحصيلات (الوارد)',
      'إجمالي المصروفات (المنصرف)',
      'الرصيد الفعلي الحالي (ج.م)',
    ];
    sheet.appendRow(treasuryHeaders.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 5, _headerStyle);

    sheet.appendRow([
      '📱 المحفظة الإلكترونية (فودافون كاش / إنستاباي)',
      provider.walletOpeningBalance,
      provider.walletCollections,
      provider.walletExpenses,
      provider.currentWalletBalance,
    ].map(_cell).toList());

    sheet.appendRow([
      '🏦 الحساب البنكي (تحويلات وإيداعات)',
      provider.bankOpeningBalance,
      provider.bankCollections,
      provider.bankExpenses,
      provider.currentBankBalance,
    ].map(_cell).toList());

    sheet.appendRow([
      '💵 الخزينة النقدية (كاش المقر والمندوبين)',
      provider.cashOpeningBalance,
      provider.cashCollections,
      provider.cashExpenses,
      provider.currentCashBalance,
    ].map(_cell).toList());

    sheet.appendRow([
      '💰 إجمالي السيولة المتاحة للشركة',
      '',
      '',
      '',
      provider.totalTreasuryBalance,
    ].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 5, _totalRowStyle);

    sheet.appendRow([_cell('')]);

    // Section 2: Case Profitability
    sheet.appendRow([_cell('تصفية أرباح الحالات وفروق الأسعار (العميل vs التمريض)')]);
    _styleRow(sheet, sheet.maxRows - 1, 3, _subHeaderStyle);

    sheet.appendRow(['البيان المالي', 'المبلغ (ج.م)', 'ملاحظات'].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _headerStyle);

    sheet.appendRow([
      'إجمالي تعاقدات العملاء (إيرادات الخدمة المحققة)',
      provider.totalAccruedRevenues,
      'مجموع الأيام × سعر العميل',
    ].map(_cell).toList());

    sheet.appendRow([
      'إجمالي مستحقات ويوميات التمريض المنقضية',
      provider.totalNurseAccruedCosts,
      'مجموع الأيام × يومية الممرض',
    ].map(_cell).toList());

    sheet.appendRow([
      '💎 صافي مكسب الشركة من فروق الأسعار',
      provider.totalCompanyGrossProfit,
      'إيرادات العملاء - مستحقات التمريض',
    ].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _totalRowStyle);

    sheet.appendRow([_cell('')]);

    // Section 3: Summary Indicators
    sheet.appendRow([_cell('المؤشرات المالية الإجمالية')]);
    _styleRow(sheet, sheet.maxRows - 1, 3, _subHeaderStyle);

    sheet.appendRow(['البند المالي', 'القيمة بالجنيه المصري (ج.م)', 'التفاصيل والملاحظات'].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _headerStyle);

    sheet.appendRow(['إجمالي المقبوضات النقدية والبنكية المحصلة', provider.totalPaymentsCollected, 'المبالغ المستلمة فعلياً من العملاء'].map(_cell).toList());
    sheet.appendRow(['إجمالي المصروفات التشغيلية والرواتب', provider.totalExpenses, 'كافة المصروفات المسجلة'].map(_cell).toList());
    sheet.appendRow(['صافي الأرباح التشغيلية المحققة', provider.netAccruedProfit, 'إيرادات الخدمة - المصروفات'].map(_cell).toList());
    sheet.appendRow(['صافي التدفق النقدي الفعلي', provider.netCashFlow, 'المقبوضات - المصروفات'].map(_cell).toList());
    sheet.appendRow(['مستحقات الشركة طرف العملاء (مديونيات)', provider.totalClientDebtsOwedToCompany, 'ديون سابقة ومستحقات خدمة جاري تحصيلها'].map(_cell).toList());
    sheet.appendRow(['مستحقات العملاء مقدماً لدى الشركة (أرصدة دائنة)', provider.totalClientAdvancesHeldByCompany, 'أرصدة افتتاحية ودفعات مقدمة تغطي أيام قادمة'].map(_cell).toList());

    sheet.appendRow([_cell('')]);

    // Section 4: Expenses by Category
    sheet.appendRow([_cell('تفصيل المصروفات حسب البند')]);
    _styleRow(sheet, sheet.maxRows - 1, 3, _subHeaderStyle);

    sheet.appendRow(['بند المصروف', 'المبلغ (ج.م)', 'النوع'].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _headerStyle);

    final Map<String, double> expensesByCategory = {};
    for (var exp in provider.expenses) {
      expensesByCategory[exp.categoryArabic] = (expensesByCategory[exp.categoryArabic] ?? 0) + exp.amount;
    }
    for (var entry in expensesByCategory.entries) {
      sheet.appendRow([entry.key, entry.value, 'مصروفات تشغيلية'].map(_cell).toList());
    }

    sheet.appendRow([_cell('')]);

    // Section 5: Periodic Net Profits (Daily, Weekly, Monthly Cycle 23)
    sheet.appendRow([_cell('مؤشرات صافي الأرباح الدورية (اليومي، الأسبوعي، ودورة نهاية الشهر حتى يوم 23)')]);
    _styleRow(sheet, sheet.maxRows - 1, 9, _subHeaderStyle);

    final periodicHeaders = [
      'الفترة المحاسبية',
      'إيراد التعاقدات (ج.م)',
      'مستحقات التمريض (ج.م)',
      'ربح فروق الأسعار (ج.م)',
      'المصروفات التشغيلية (ج.م)',
      'صافي الربح الفعلي (ج.م)',
      'هامش الربح',
      'الورديات المنفذة',
      'الحالات المخدومة',
    ];
    sheet.appendRow(periodicHeaders.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, periodicHeaders.length, _headerStyle);

    final daily = provider.getDailyNetProfitSummary();
    final weekly = provider.getWeeklyNetProfitSummary();
    final monthly = provider.getMonthlyNetProfitSummary();

    sheet.appendRow([
      'اليومي (اليوم)',
      daily.revenues,
      daily.nurseCosts,
      daily.grossProfit,
      daily.expenses,
      daily.netProfit,
      '${daily.profitMargin.toStringAsFixed(1)}%',
      daily.shiftsCount,
      daily.activeClientsCount,
    ].map(_cell).toList());

    sheet.appendRow([
      'الأسبوعي (آخر 7 أيام)',
      weekly.revenues,
      weekly.nurseCosts,
      weekly.grossProfit,
      weekly.expenses,
      weekly.netProfit,
      '${weekly.profitMargin.toStringAsFixed(1)}%',
      weekly.shiftsCount,
      weekly.activeClientsCount,
    ].map(_cell).toList());

    sheet.appendRow([
      'الشهري (${monthly.periodTitle})',
      monthly.revenues,
      monthly.nurseCosts,
      monthly.grossProfit,
      monthly.expenses,
      monthly.netProfit,
      '${monthly.profitMargin.toStringAsFixed(1)}%',
      monthly.shiftsCount,
      monthly.activeClientsCount,
    ].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, periodicHeaders.length, _totalRowStyle);

    sheet.appendRow([_cell('')]);

    // Monthly Partner Distributions Summary
    sheet.appendRow([_cell('توزيع أرباح دورة يوم 23 الشهرية على الشركاء:')]);
    _styleRow(sheet, sheet.maxRows - 1, 4, _subHeaderStyle);

    final partnerHeaders = ['الشريك والصفة', 'النسبة المعتمدة', 'مبلغ صافي الربح المستحق (ج.م)', 'ملاحظات الضمان'];
    sheet.appendRow(partnerHeaders.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, partnerHeaders.length, _headerStyle);

    sheet.appendRow([
      'أ/ وهدان (المدير العام)',
      '40%',
      monthly.wahdanShare,
      'حصة أساسية بعد المصروفات',
    ].map(_cell).toList());

    sheet.appendRow([
      'أ/ شيماء (المتابعة والتشغيل)',
      '40%',
      monthly.shimaaShare,
      monthly.netProfit > 0 && (monthly.netProfit * 0.40 < 6000)
          ? 'تم تطبيق الحد الأدنى للضمان (6000 ج.م)'
          : 'حصة أساسية 40%',
    ].map(_cell).toList());

    sheet.appendRow([
      'أ/ زيزو (الحسابات والمالية)',
      '20%',
      monthly.zezoShare,
      'حصة أساسية 20%',
    ].map(_cell).toList());

    sheet.appendRow([
      'حالة تصفية دورة الشهر (يوم 23)',
      monthly.daysRemainingUntil23 != null && monthly.daysRemainingUntil23! > 0
          ? 'متبقي ${monthly.daysRemainingUntil23} يوم على التصفية'
          : 'موعد تصفية الشهر اليوم',
      monthly.netProfit,
      'الدورة من 24 الشهر السابق إلى 23 الشهر الحالي',
    ].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, partnerHeaders.length, _totalRowStyle);

    final fileDateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'التقرير_المالي_الشامل_والأرصدة_إيليت_جراند_$fileDateStr.xlsx');
  }

  // 5. Export Detailed Service Days / Shifts Log to Excel (.xlsx)
  static void exportServiceDaysToExcel(AppProvider provider) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'سجل الورديات');

    final headers = [
      'التاريخ',
      'اسم العميل / الحالة',
      'اسم الممرض',
      'نوع الوردية',
      'سعر اليوم للعميل (ج.م)',
      'يومية الممرض (ج.م)',
      'مكسب الشركة من اليومية (ج.م)',
      'سُجل بواسطة',
      'ملاحظات',
    ];

    sheet.appendRow(headers.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _headerStyle);

    for (var day in provider.serviceDays) {
      final row = [
        _dateFormat.format(day.date),
        day.clientName,
        day.nurseName,
        day.shiftTypeArabic,
        day.clientPrice,
        day.nursePrice,
        day.companyDayProfit,
        day.recordedBy,
        day.notes,
      ];
      sheet.appendRow(row.map(_cell).toList());
    }

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'سجل_أيام_الخدمة_والشفتات_إيليت_جراند_$dateStr.xlsx');
  }

  // 6. Export All Nurses Comprehensive Ledger to Excel (.xlsx)
  static void exportNursesReportToExcel(AppProvider provider) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'حسابات أطقم التمريض');

    final headers = [
      'اسم الممرض',
      'إجمالي عدد أيام العمل',
      'إجمالي الأجر المستحق (ج.م)',
      'إجمالي السلف المنصرفة (ج.م)',
      'إجمالي دفعات المستحقات (ج.م)',
      'إجمالي ما استلمه (ج.م)',
      'صافي باقي المستحق للممرض (ج.م)',
      'الحالات التي عمل معها',
    ];

    sheet.appendRow(headers.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _headerStyle);

    double totalDays = 0;
    double totalEarned = 0;
    double totalAdvances = 0;
    double totalPayouts = 0;
    double totalReceivedAll = 0;
    double totalRemaining = 0;

    final nurseNames = provider.allNurseNames;
    for (var nurseName in nurseNames) {
      final days = provider.getNurseDaysCount(nurseName);
      final earned = provider.getNurseTotalEarned(nurseName);
      final advances = provider.getNurseTotalAdvances(nurseName);
      final payouts = provider.getNurseTotalPayouts(nurseName);
      final totalReceived = provider.getNurseTotalReceived(nurseName);
      final remaining = provider.getNurseRemainingBalance(nurseName);
      final shifts = provider.getNurseShifts(nurseName);
      final clientsSet = shifts.map((s) => s.clientName).toSet().join(' - ');

      totalDays += days;
      totalEarned += earned;
      totalAdvances += advances;
      totalPayouts += payouts;
      totalReceivedAll += totalReceived;
      totalRemaining += remaining;

      final row = [
        nurseName,
        days,
        earned,
        advances,
        payouts,
        totalReceived,
        remaining,
        clientsSet,
      ];
      sheet.appendRow(row.map(_cell).toList());
    }

    // Total Row
    final totalRow = [
      'الإجمالي',
      totalDays,
      totalEarned,
      totalAdvances,
      totalPayouts,
      totalReceivedAll,
      totalRemaining,
      '',
    ];
    sheet.appendRow(totalRow.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _totalRowStyle);

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'كشف_حسابات_ومستحقات_وسلف_التمريض_إيليت_جراند_$dateStr.xlsx');
  }

  // 7. Export Single Nurse Detailed Statement to Excel (.xlsx)
  static void exportSingleNurseStatementToExcel(AppProvider provider, String nurseName) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'كشف حساب $nurseName');

    final days = provider.getNurseDaysCount(nurseName);
    final earned = provider.getNurseTotalEarned(nurseName);
    final advances = provider.getNurseTotalAdvances(nurseName);
    final payouts = provider.getNurseTotalPayouts(nurseName);
    final totalReceived = provider.getNurseTotalReceived(nurseName);
    final remaining = provider.getNurseRemainingBalance(nurseName);

    // Title
    sheet.appendRow([_cell('كشف حساب تفصيلي للممرض: $nurseName - شركة إيليت جراند')]);
    _styleRow(sheet, sheet.maxRows - 1, 6, _titleStyle);
    sheet.appendRow([_cell('تاريخ التقرير: ${_dateFormat.format(DateTime.now())}')]);
    sheet.appendRow([_cell('')]);

    // Summary Block
    sheet.appendRow([_cell('الملخص المالي للممرض')]);
    _styleRow(sheet, sheet.maxRows - 1, 3, _subHeaderStyle);

    sheet.appendRow(['البيان', 'القيمة', 'الوحدة'].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _headerStyle);

    sheet.appendRow(['إجمالي أيام العمل المنفذة', days, 'يوم'].map(_cell).toList());
    sheet.appendRow(['إجمالي المستحقات والأجر عن الورديات', earned, 'ج.م'].map(_cell).toList());
    sheet.appendRow(['إجمالي السلف المأخوذة', advances, 'ج.م'].map(_cell).toList());
    sheet.appendRow(['إجمالي الدفعات المنصرفة', payouts, 'ج.م'].map(_cell).toList());
    sheet.appendRow(['إجمالي ما تم استلامه (سلف + دفعات)', totalReceived, 'ج.م'].map(_cell).toList());
    sheet.appendRow(['صافي باقي المستحق للممرض طرف الشركة', remaining, 'ج.م'].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _totalRowStyle);

    sheet.appendRow([_cell('')]);

    // Table 1: Shifts worked
    sheet.appendRow([_cell('جدول الورديات وأيام العمل المنفذة')]);
    _styleRow(sheet, sheet.maxRows - 1, 6, _subHeaderStyle);

    final shiftHeaders = [
      'التاريخ',
      'اسم العميل / الحالة',
      'نوع الشيفت',
      'سعر اليوم للممرض (ج.م)',
      'سُجل بواسطة',
      'ملاحظات',
    ];
    sheet.appendRow(shiftHeaders.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 6, _headerStyle);

    final shifts = provider.getNurseShifts(nurseName);
    for (var s in shifts) {
      final row = [
        _dateFormat.format(s.date),
        s.clientName,
        s.shiftTypeArabic,
        s.nursePrice,
        s.recordedBy,
        s.notes,
      ];
      sheet.appendRow(row.map(_cell).toList());
    }

    sheet.appendRow([_cell('')]);

    // Table 2: Advances and payouts
    sheet.appendRow([_cell('جدول السلف والدفعات المالية المنصرفة للممرض')]);
    _styleRow(sheet, sheet.maxRows - 1, 6, _subHeaderStyle);

    final transHeaders = [
      'التاريخ',
      'نوع العملية',
      'المبلغ (ج.م)',
      'طريقة الصرف',
      'سُجل بواسطة',
      'ملاحظات',
    ];
    sheet.appendRow(transHeaders.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 6, _headerStyle);

    final trans = provider.getNurseTransactions(nurseName);
    for (var t in trans) {
      final row = [
        _dateFormat.format(t.date),
        t.typeArabic,
        t.amount,
        t.channelArabic,
        t.recordedBy,
        t.notes,
      ];
      sheet.appendRow(row.map(_cell).toList());
    }

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'كشف_حساب_الممرض_${nurseName}_$dateStr.xlsx');
  }

  // 8. Export Partner Settlements (Day 23 Cycle) to Excel (.xlsx)
  static void exportPartnerSettlementToExcel(
    AppProvider provider,
    Map<String, dynamic> calc,
    DateTime settlementDate,
  ) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'تصفية دورة 23');

    final cycleTitle = 'تصفية أرباح دورة 23 ${_dateFormat.format(settlementDate)}';

    // Title
    sheet.appendRow([_cell('تقرير $cycleTitle - شركة إيليت جراند للتمريض المنزلي')]);
    _styleRow(sheet, sheet.maxRows - 1, 7, _titleStyle);
    sheet.appendRow([_cell('تاريخ التصفية: ${_dateFormat.format(settlementDate)}')]);
    sheet.appendRow([_cell('الفترة المحاسبية: من ${_dateFormat.format(calc['startDate'] as DateTime)} إلى ${_dateFormat.format(calc['endDate'] as DateTime)}')]);
    sheet.appendRow([_cell('')]);

    // Treasury & Profit Summary
    sheet.appendRow([_cell('ملخص أرباح الشركة والسيولة بالخزينة')]);
    _styleRow(sheet, sheet.maxRows - 1, 3, _subHeaderStyle);

    sheet.appendRow(['البيان', 'المبلغ (ج.م)', 'ملاحظات'].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _headerStyle);

    sheet.appendRow(['صافي أرباح الشركة في هذه الدورة (المنفذ فعلياً)', calc['profit'], 'صافي الدورة المنتهية'].map(_cell).toList());
    sheet.appendRow(['إجمالي السيولة بالخزائن حالياً', calc['treasuryBefore'], 'كاش + بنك + محافظ'].map(_cell).toList());
    sheet.appendRow(['الرصيد الافتتاحي / الاحتياطي المحجوز بالخزينة', calc['mandatoryReserve'] ?? 36000.0, 'مبلغ مجمد لحماية الشركة'].map(_cell).toList());
    sheet.appendRow(['أمانات العملاء والتمريض عن الدفعات المقدمة', calc['totalClientAdvances'] ?? 0.0, 'أمانات خدمات مستقبلية لم تنفذ'].map(_cell).toList());
    sheet.appendRow(['صافي السيولة المتاحة فعلياً للتوزيع', calc['safeTreasuryCash'] ?? 0.0, 'الخزينة - الاحتياطي - الأمانات'].map(_cell).toList());
    sheet.appendRow(['إجمالي المبالغ المنصرفة للشركاء', calc['totalDisbursed'], 'المبالغ المعتمدة للتوزيع'].map(_cell).toList());
    sheet.appendRow(['باقي النقدية والسيولة بالخزينة بعد الصرف', calc['remainingTreasury'], 'الرصيد المتبقي بالخزينة'].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 3, _totalRowStyle);

    sheet.appendRow([_cell('')]);

    // Partners Share Table
    sheet.appendRow([_cell('جدول تصفية أرباح الشركاء وتوزيع الأرباح وخصم السلف')]);
    _styleRow(sheet, sheet.maxRows - 1, 7, _subHeaderStyle);

    final partnerHeaders = [
      'الشريك',
      'النسبة المئوية',
      'الربح الأساسي (ج.م)',
      'تعديل ضمان شيماء (6000 ج.م)',
      'الربح بعد الضمان (ج.م)',
      'استقطاع سلف الشريك (ج.م)',
      'صافي المستحق للصرف للشريك (ج.م)',
    ];
    sheet.appendRow(partnerHeaders.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 7, _headerStyle);

    // Wahdan (40%)
    sheet.appendRow([
      'أ/ وهدان (المدير العام)',
      '40%',
      calc['wahdanBase'],
      calc['wahdanAdminDeduction'] > 0
          ? 'خصم إداري: -${(calc['wahdanAdminDeduction'] as double).toStringAsFixed(0)} ج.م'
          : 'لا يوجد خصم',
      calc['wahdanFinal'],
      calc['wahdanLoan'],
      calc['wahdanNet'],
    ].map(_cell).toList());

    // Shimaa (40% with minimum guarantee)
    sheet.appendRow([
      'أ/ شيماء (المتابعة والتشغيل)',
      '40% (ضمان 6000)',
      calc['shimaaBase'],
      calc['shimaaSubsidy'] > 0
          ? 'دعم ضمان: +${(calc['shimaaSubsidy'] as double).toStringAsFixed(0)} ج.م'
          : 'حصة أصلية كاملة',
      calc['shimaaFinal'],
      calc['shimaaLoan'],
      calc['shimaaNet'],
    ].map(_cell).toList());

    // Zezo (20%)
    sheet.appendRow([
      'أ/ زيزو (الحسابات والمالية)',
      '20%',
      calc['zezoBase'],
      calc['zezoAdminDeduction'] > 0
          ? 'خصم إداري: -${(calc['zezoAdminDeduction'] as double).toStringAsFixed(0)} ج.م'
          : 'لا يوجد خصم',
      calc['zezoFinal'],
      calc['zezoLoan'],
      calc['zezoNet'],
    ].map(_cell).toList());

    // Total Row
    sheet.appendRow([
      'الإجمالي المنصرف',
      '100%',
      '',
      '',
      '',
      '',
      calc['totalDisbursed'],
    ].map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, 7, _totalRowStyle);

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'تصفية_أرباح_الشركاء_دورة_23_$dateStr.xlsx');
  }

  // 9. Export Partner Loans Ledger to Excel (.xlsx)
  static void exportPartnerLoansToExcel(AppProvider provider) {
    final excel = Excel.createExcel();
    final sheet = _createSheet(excel, 'سجل سلف الشركاء');

    final headers = [
      'اسم الشريك',
      'تاريخ السلفة',
      'إجمالي مبلغ السلفة (ج.م)',
      'نظام السداد',
      'القسط الشهري (ج.م)',
      'المبلغ المسدد (ج.م)',
      'المتبقي طرف الشريك (ج.م)',
      'حالة السلفة',
      'وسيلة الصرف',
      'ملاحظات',
    ];

    sheet.appendRow(headers.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _headerStyle);

    double totalLoans = 0;
    double totalPaid = 0;
    double totalRemaining = 0;

    for (var loan in provider.partnerLoans) {
      totalLoans += loan.totalAmount;
      totalPaid += loan.paidAmount;
      totalRemaining += loan.remainingAmount;

      final row = [
        loan.partnerName,
        _dateFormat.format(loan.date),
        loan.totalAmount,
        loan.repaymentTypeArabic,
        loan.monthlyDeduction,
        loan.paidAmount,
        loan.remainingAmount,
        loan.isFullyPaid ? 'تم السداد بالكامل' : 'جاري السداد',
        loan.channelArabic,
        loan.notes,
      ];
      sheet.appendRow(row.map(_cell).toList());
    }

    // Total Row
    final totalRow = [
      'الإجمالي',
      '',
      totalLoans,
      '',
      '',
      totalPaid,
      totalRemaining,
      '',
      '',
      '',
    ];
    sheet.appendRow(totalRow.map(_cell).toList());
    _styleRow(sheet, sheet.maxRows - 1, headers.length, _totalRowStyle);

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _saveExcel(excel, 'سجل_سلف_الشركاء_إيليت_جراند_$dateStr.xlsx');
  }

  static Future<void> exportSettlementReportToExcel(WeeklyMonthlySettlementReport report) async {
    final excel = Excel.createExcel();

    // Sheet 1: تقفيل التمريض
    final nurseSheet = _createSheet(excel, 'تقفيل مستحقات التمريض');
    final nurseHeaders = [
      'اسم الممرض',
      'كود الممرض',
      'رقم الهاتف',
      'الحالات المنفذة',
      'عدد الورديات',
      'اليومية (ج.م)',
      'إجمالي المستحق (ج.م)',
      'السلف المنصرفة (ج.م)',
      'المسدد في الفترة (ج.م)',
      'صافي المتبقي للصرف (ج.م)',
      'الرصيد التراكمي الشامل (ج.م)',
    ];
    nurseSheet.appendRow(nurseHeaders.map(_cell).toList());
    _styleRow(nurseSheet, nurseSheet.maxRows - 1, nurseHeaders.length, _headerStyle);

    for (var cg in report.caregivers) {
      final row = [
        cg.nurseName,
        cg.nurseCode ?? '',
        cg.nursePhone ?? '',
        cg.clientNames.join('، '),
        cg.shiftsCount,
        cg.dailyRate,
        cg.totalEarned,
        cg.advances,
        cg.payouts,
        cg.periodNetDue,
        cg.allTimeRemaining,
      ];
      nurseSheet.appendRow(row.map(_cell).toList());
    }

    final nurseTotalRow = [
      'الإجمالي',
      '',
      '',
      '',
      report.totalShiftsCount,
      '',
      report.totalCaregiverEarned,
      report.totalCaregiverAdvances,
      report.totalCaregiverPayouts,
      report.totalCaregiverNetPayable,
      '',
    ];
    nurseSheet.appendRow(nurseTotalRow.map(_cell).toList());
    _styleRow(nurseSheet, nurseSheet.maxRows - 1, nurseHeaders.length, _totalRowStyle);

    // Sheet 2: تقفيل العملاء
    final clientSheet = _createSheet(excel, 'تقفيل حسابات العملاء');
    final clientHeaders = [
      'اسم العميل',
      'رقم الهاتف',
      'العنوان',
      'نظام الخدمة',
      'دورة التقفيل',
      'الممرض المسند',
      'أيام الخدمة بالفترة',
      'سعر اليوم (ج.م)',
      'قيمة الخدمة للفترة (ج.م)',
      'التحصيلات المسددة (ج.م)',
      'باقي الحساب للفترة (ج.م)',
      'الرصيد التراكمي الشامل (ج.م)',
    ];
    clientSheet.appendRow(clientHeaders.map(_cell).toList());
    _styleRow(clientSheet, clientSheet.maxRows - 1, clientHeaders.length, _headerStyle);

    for (var cl in report.clients) {
      final row = [
        cl.client.name,
        cl.client.phone,
        cl.client.address,
        cl.client.scheduleDescriptionArabic,
        cl.client.settlementFrequencyArabic,
        cl.client.nurseAssigned ?? '',
        cl.daysServedInPeriod,
        cl.dailyPrice,
        cl.periodAccruedCost,
        cl.periodCollected,
        cl.periodRemaining,
        cl.allTimeBalance,
      ];
      clientSheet.appendRow(row.map(_cell).toList());
    }

    final clientTotalRow = [
      'الإجمالي',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      report.totalClientAccruedCost,
      report.totalClientCollected,
      report.totalClientRemaining,
      '',
    ];
    clientSheet.appendRow(clientTotalRow.map(_cell).toList());
    _styleRow(clientSheet, clientSheet.maxRows - 1, clientHeaders.length, _totalRowStyle);

    final dateStr = DateFormat('yyyyMMdd').format(report.endDate);
    final prefix = report.periodType == 'weekly' ? 'كشف_تقفيل_الخميس_الأسبوعي' : 'كشف_التقفيل_الشهري';
    _saveExcel(excel, '${prefix}_إيليت_جراند_$dateStr.xlsx');
  }

  /// تصدير نسخة احتياطية كاملة من الحسابات والبيانات المالية بصيغة JSON قبل التصفير
  static void exportFullFinancialBackupJson(AppProvider provider) {
    try {
      final now = DateTime.now();
      final dateStr = DateFormat('yyyyMMdd_HHmmss').format(now);
      final fileName = 'elite_grand_financial_backup_$dateStr.json';

      final Map<String, dynamic> backupData = {
        'exportDate': now.toIso8601String(),
        'appName': 'Elite Grand Medical Management System',
        'openingBalances': provider.openingBalances,
        'payments': provider.payments.map((p) => p.toMap()).toList(),
        'expenses': provider.expenses.map((e) => e.toMap()).toList(),
        'nurseTransactions': provider.nurseTransactions.map((t) => t.toMap()).toList(),
        'serviceDays': provider.serviceDays.map((d) => d.toMap()).toList(),
        'partnerLoans': provider.partnerLoans.map((l) => l.toMap()).toList(),
        'partnerSettlements': provider.partnerSettlements.map((s) => s.toMap()).toList(),
        'clientsCount': provider.clients.length,
        'caregiversCount': provider.caregivers.length,
        'usersCount': provider.users.length,
      };

      final jsonStr = const JsonEncoder.withIndent('  ').convert(backupData);
      final bytes = utf8.encode(jsonStr);
      saveAndDownloadBytes(bytes, fileName, 'application/json');
    } catch (_) {}
  }

  /// تصدير سجل كوادر التمريض المنظم إلى ملف إكسيل (.xlsx) حقيقي متعدد الأوراق لمستخدمي الإدارة
  /// يتضمن كافة بيانات مقدم الخدمة، الملاحظات الكاملة، وهل اشتغل مع الشركة قبل كده مع الحالات السابقة والورديات والرصيد
  static void exportCaregiversToExcel(
    AppProvider provider, {
    List<CaregiverModel>? filteredOnly,
    String? filterLabel,
  }) {
    final excel = Excel.createExcel();
    final now = DateTime.now();
    final dateFileStr = DateFormat('yyyy-MM-dd').format(now);
    final dateTimeDisplay = ArabicDateFmt.dateTime.format(now);

    final rowAltStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F8FAFC'),
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final rowNormalStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final recHeaderStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      backgroundColorHex: ExcelColor.fromHexString('#B45309'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final notRecHeaderStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      backgroundColorHex: ExcelColor.fromHexString('#C2410C'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final blockHeaderStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      backgroundColorHex: ExcelColor.fromHexString('#991B1B'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final greenHeaderStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      backgroundColorHex: ExcelColor.fromHexString('#047857'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    String specialtyArabic(String cat) {
      switch (cat) {
        case 'gov_nurse':
          return 'تمريض حكومي';
        case 'priv_nurse':
          return 'تمريض خاص';
        case 'sitter':
          return 'جليس / جليسة';
        default:
          return 'أخرى';
      }
    }

    const List<String> fullHeaders = [
      'الكود',
      'الاسم بالكامل',
      'النوع',
      'التخصص',
      'الفئة',
      'نظام الشفت',
      'زيارات سريعة',
      'نظام الشغل',
      'السن',
      'الرقم القومي',
      'رقم الموبايل',
      'منطقة السكن',
      'العنوان التفصيلي',
      'المستوى التعليمي',
      'الوزن / الطول',
      'اليومية الافتراضية (ج.م)',
      'التقييم (من 5)',
      'التصنيف الإداري',
      'سبب التصنيف / التقييم',
      'التدخين',
      'اشتغل معانا قبل كده؟',
      'عدد الورديات المنفذة معنا',
      'الحالات السابقة معنا',
      'الوضع الحالي',
      'استقبال الفرص الجديدة',
      'الرصيد الصافي (ج.م)',
      'حساب الدخول بالنظام',
      'تاريخ التسجيل / التحديث',
      'الملاحظات الكاملة',
    ];

    const List<double> fullWidths = [
      11, 28, 9, 20, 15, 22, 13, 22, 8, 19, 16, 18, 28, 18, 15, 16, 11, 18, 24, 12, 18, 16, 26, 24, 24, 18, 18, 18, 36,
    ];

    List<CellValue> buildFullRow(CaregiverModel c) {
      final currentCase = provider.getCaregiverCurrentCase(c.name);
      final isWorking = !c.isBlocked && (c.isCurrentlyWorking || currentCase != null);
      final pastSet = <String>{
        ...c.pastClients.where((e) => e.trim().isNotEmpty),
        ...provider.getCaregiverPastClients(c.name).where((e) => e.trim().isNotEmpty),
      };
      if (currentCase != null && currentCase.trim().isNotEmpty) pastSet.add(currentCase.trim());
      if (c.currentClientName != null && c.currentClientName!.trim().isNotEmpty) {
        pastSet.add(c.currentClientName!.trim());
      }
      final shiftsCount = provider.getNurseShifts(c.name).length;
      final workedWithUs = c.hasWorkedWithUs || pastSet.isNotEmpty || shiftsCount > 0 || isWorking;

      final String classification;
      final String classReason;
      if (c.isBlocked) {
        classification = 'محظور (البلوك العام)';
        classReason = (c.blockReason ?? '').trim();
      } else if (c.isNotRecommended) {
        classification = 'غير مرشح';
        classReason = (c.notRecommendedReason ?? '').trim();
      } else if (c.isRecommended) {
        classification = 'مرشح وموثوق';
        classReason = (c.recommendationNote ?? '').trim();
      } else {
        classification = 'مقدم خدمة جديد';
        classReason = '';
      }

      final String currentStatus;
      if (c.isBlocked) {
        currentStatus = 'محظور';
      } else if (isWorking) {
        final cName = currentCase ?? c.currentClientName ?? '';
        currentStatus = cName.isNotEmpty ? 'يعمل الآن مع: $cName' : 'يعمل الآن';
      } else {
        currentStatus = 'متاح للتشغيل';
      }

      final offersBlocked = provider.isCaregiverBlockedFromOffers(c);
      final offersText = offersBlocked ? 'محجوب (${provider.getCaregiverOffersBlockReason(c)})' : 'مفتوح';

      final rem = provider.getNurseElapsedRemainingBalance(c.name);
      final balanceText = rem > 0.5
          ? 'له ${rem.toStringAsFixed(0)} ج'
          : (rem < -0.5 ? 'عليه ${rem.abs().toStringAsFixed(0)} ج' : 'خالص (0 ج)');

      final bodySpecs = [
        if (c.weight != null && c.weight! > 0) '${c.weight!.toStringAsFixed(0)} كجم',
        if (c.height != null && c.height! > 0) '${c.height!.toStringAsFixed(0)} سم',
      ].join(' / ');

      final loginStr = c.hasLoginAccount
          ? 'مفعل (${c.loginUsername ?? c.code})'
          : 'لا يوجد';

      return [
        TextCellValue(c.code),
        TextCellValue(c.name),
        TextCellValue(c.isMale ? 'ولاد' : 'بنات'),
        TextCellValue(c.qualification),
        TextCellValue(specialtyArabic(c.specialtyCategory)),
        TextCellValue(c.shiftPreferenceArabic),
        TextCellValue(c.effectiveAcceptsQuickVisits ? 'نعم' : 'لا'),
        TextCellValue(c.workSystem),
        c.effectiveAge != null ? IntCellValue(c.effectiveAge!) : TextCellValue(''),
        // الرقم القومي والموبايل كنص صريح دائماً لحماية الصفر الأول ومنع التحويل العلمي
        TextCellValue(c.nationalId),
        TextCellValue(c.phone),
        TextCellValue(c.residenceArea),
        TextCellValue(c.address),
        TextCellValue(c.educationLevel),
        TextCellValue(bodySpecs),
        _cell(c.dailyPrice),
        _cell(c.rating),
        TextCellValue(classification),
        TextCellValue(classReason),
        TextCellValue(c.isSmoker ? 'مدخن' : 'غير مدخن'),
        TextCellValue(workedWithUs ? 'نعم' : 'لا'),
        IntCellValue(shiftsCount),
        TextCellValue(pastSet.join('، ')),
        TextCellValue(currentStatus),
        TextCellValue(offersText),
        TextCellValue(balanceText),
        TextCellValue(loginStr),
        TextCellValue(_dateFormat.format(c.updatedAt)),
        TextCellValue(c.notes ?? ''),
      ];
    }

    void populateCaregiversSheet(
      Sheet sheet,
      String titleText,
      List<CaregiverModel> rows,
      CellStyle headerStyle,
    ) {
      sheet.isRTL = true;
      sheet.appendRow([TextCellValue(titleText)]);
      _styleRow(sheet, 0, fullHeaders.length, _titleStyle);
      sheet.appendRow(fullHeaders.map((h) => TextCellValue(h)).toList());
      _styleRow(sheet, 1, fullHeaders.length, headerStyle);
      for (int i = 0; i < rows.length; i++) {
        sheet.appendRow(buildFullRow(rows[i]));
        _styleRow(sheet, i + 2, fullHeaders.length, i.isEven ? rowNormalStyle : rowAltStyle);
      }
      for (int col = 0; col < fullWidths.length; col++) {
        sheet.setColumnWidth(col, fullWidths[col]);
      }
    }

    // Mode A: Export ONLY current filtered slice
    if (filteredOnly != null) {
      final sheet = _createSheet(excel, 'نتيجة التصفية');
      final title = 'سجل كوادر التمريض — إيليت هوم كير (${filterLabel != null && filterLabel.isNotEmpty ? filterLabel : 'نتيجة البحث'}) • العدد: ${filteredOnly.length} • بتاريخ $dateTimeDisplay';
      populateCaregiversSheet(sheet, title, filteredOnly, greenHeaderStyle);
      _saveExcel(excel, 'كوادر_مصفاة_إيليت_جراند_$dateFileStr.xlsx');
      return;
    }

    // Mode B: Full 6-Sheet Executive Caregivers Directory
    final allCgs = provider.caregivers;
    final nonOffice = allCgs.where((c) => !c.isBlockedOffice).toList();
    final activePool = nonOffice.where((c) => !c.isBlocked).toList()
      ..sort((a, b) {
        if (a.isRecommended != b.isRecommended) return a.isRecommended ? -1 : 1;
        if (a.isNotRecommended != b.isNotRecommended) return a.isNotRecommended ? 1 : -1;
        return a.code.compareTo(b.code);
      });
    final recommended = activePool.where((c) => c.isRecommended && !c.isNotRecommended).toList();
    final newCaregivers = activePool.where((c) => !c.isRecommended && !c.isNotRecommended).toList();
    final notRecommended = activePool.where((c) => c.isNotRecommended).toList();
    final blockedList = nonOffice.where((c) => c.isBlocked).toList()
      ..sort((a, b) => a.code.compareTo(b.code));
    final blockedOffices = allCgs.where((c) => c.isBlockedOffice).toList()
      ..sort((a, b) => a.code.compareTo(b.code));

    final workingCount = activePool
        .where((c) => c.isCurrentlyWorking || provider.getCaregiverCurrentCase(c.name) != null)
        .length;
    final workedBeforeCount = activePool.where((c) =>
        c.hasWorkedWithUs ||
        c.pastClients.isNotEmpty ||
        provider.getCaregiverPastClients(c.name).isNotEmpty ||
        provider.getNurseShifts(c.name).isNotEmpty ||
        c.isCurrentlyWorking).length;

    // Sheet 1: ملخص وإحصائيات
    final summarySheet = _createSheet(excel, 'ملخص وإحصائيات');
    summarySheet.appendRow([TextCellValue('ملخص قاعدة بيانات كوادر التمريض — إيليت هوم كير ($dateTimeDisplay)')]);
    _styleRow(summarySheet, 0, 3, _titleStyle);
    summarySheet.appendRow([TextCellValue('البند / التصنيف'), TextCellValue('العدد'), TextCellValue('تفاصيل')]);
    _styleRow(summarySheet, 1, 3, _headerStyle);

    final summaryRows = [
      ['إجمالي الكوادر للتشغيل (غير محظورين)', activePool.length, 'متاحين + يعملون حالياً'],
      ['بنات (إناث)', activePool.where((c) => c.isFemale).length, 'ضمن الكوادر للتشغيل'],
      ['ولاد (ذكور)', activePool.where((c) => c.isMale).length, 'ضمن الكوادر للتشغيل'],
      ['تمريض خاص', activePool.where((c) => c.specialtyCategory == 'priv_nurse').length, ''],
      ['تمريض حكومي', activePool.where((c) => c.specialtyCategory == 'gov_nurse').length, ''],
      ['جليس / جليسة مسنين', activePool.where((c) => c.specialtyCategory == 'sitter').length, ''],
      ['تخصصات أخرى (نظافة / طبخ)', activePool.where((c) => c.specialtyCategory == 'other').length, ''],
      ['يقبلون شفت 12 ساعة', activePool.where((c) => c.supports12h).length, ''],
      ['يقبلون إقامة 24 ساعة', activePool.where((c) => c.supports24h).length, ''],
      ['يقبلون زيارات سريعة', activePool.where((c) => c.effectiveAcceptsQuickVisits).length, ''],
      ['مرشحون وموثوقون ⭐', recommended.length, 'ورقة مستقلة بالملف'],
      ['مقدمو خدمة جدد', newCaregivers.length, 'لم يُصنفوا بعد كمرشح أو غير مرشح'],
      ['غير مرشحين ⚠️', notRecommended.length, 'ورقة مستقلة بالأسباب'],
      ['مدخنون', activePool.where((c) => c.isSmoker).length, ''],
      ['غير مدخنين', activePool.where((c) => !c.isSmoker).length, ''],
      ['اشتغلوا معانا قبل كده (نعم)', workedBeforeCount, 'لهم سجل حالات أو ورديات مع الشركة'],
      ['لم يشتغلوا معانا بعد (لا)', activePool.length - workedBeforeCount, 'كوادر مسجلة جديدة'],
      ['يعملون بحالات الآن', workingCount, 'محجوبون تلقائياً عن الفرص الجديدة'],
      ['متاحون للتشغيل حالياً', activePool.length - workingCount, 'جاهزون للتسكين'],
      ['البلوك العام (محظورون بمشاكل)', blockedList.length, 'ورقة مستقلة بالملف'],
      ['المكاتب المحظورة', blockedOffices.length, 'ورقة مستقلة بالملف'],
    ];
    for (int i = 0; i < summaryRows.length; i++) {
      summarySheet.appendRow(summaryRows[i].map(_cell).toList());
      _styleRow(summarySheet, i + 2, 3, i.isEven ? rowNormalStyle : rowAltStyle);
    }
    summarySheet.setColumnWidth(0, 34);
    summarySheet.setColumnWidth(1, 14);
    summarySheet.setColumnWidth(2, 38);

    // Sheet 2: جميع الكوادر
    populateCaregiversSheet(
      excel['جميع الكوادر'],
      'جميع كوادر التمريض للتشغيل — العدد: ${activePool.length} • بتاريخ $dateTimeDisplay',
      activePool,
      _headerStyle,
    );

    // Sheet 3: المرشحون والموثوقون
    populateCaregiversSheet(
      excel['المرشحون والموثوقون'],
      'قائمة المرشحين والموثوقين من الإدارة — العدد: ${recommended.length} • بتاريخ $dateTimeDisplay',
      recommended,
      recHeaderStyle,
    );

    // Sheet 4: غير المرشحين
    populateCaregiversSheet(
      excel['غير المرشحين'],
      'قائمة الكوادر غير المرشحين وأسباب عدم الترشيح — العدد: ${notRecommended.length} • بتاريخ $dateTimeDisplay',
      notRecommended,
      notRecHeaderStyle,
    );

    // Sheet 5: البلوك العام
    final blSheet = excel['البلوك العام'];
    blSheet.isRTL = true;
    const blHeaders = [
      'الكود',
      'الاسم',
      'النوع',
      'الرقم القومي',
      'رقم الموبايل',
      'سبب الحظر والمشكلة',
      'اشتغل معانا قبل كده؟',
      'الحالات السابقة معنا',
      'الملاحظات الكاملة',
    ];
    blSheet.appendRow([TextCellValue('البلوك العام (القائمة السوداء للكوادر) — العدد: ${blockedList.length} • بتاريخ $dateTimeDisplay')]);
    _styleRow(blSheet, 0, blHeaders.length, blockHeaderStyle);
    blSheet.appendRow(blHeaders.map((h) => TextCellValue(h)).toList());
    _styleRow(blSheet, 1, blHeaders.length, _subHeaderStyle);
    for (int i = 0; i < blockedList.length; i++) {
      final c = blockedList[i];
      final pastList = <String>{...c.pastClients, ...provider.getCaregiverPastClients(c.name)}.where((e) => e.trim().isNotEmpty).toList();
      final worked = c.hasWorkedWithUs || pastList.isNotEmpty || provider.getNurseShifts(c.name).isNotEmpty;
      blSheet.appendRow([
        TextCellValue(c.code),
        TextCellValue(c.name),
        TextCellValue(c.isMale ? 'ولاد' : 'بنات'),
        TextCellValue(c.nationalId),
        TextCellValue(c.phone),
        TextCellValue(c.blockReason ?? ''),
        TextCellValue(worked ? 'نعم' : 'لا'),
        TextCellValue(pastList.join('، ')),
        TextCellValue(c.notes ?? ''),
      ]);
      _styleRow(blSheet, i + 2, blHeaders.length, i.isEven ? rowNormalStyle : rowAltStyle);
    }
    const blWidths = [12.0, 28.0, 10.0, 19.0, 16.0, 36.0, 18.0, 24.0, 34.0];
    for (int col = 0; col < blWidths.length; col++) {
      blSheet.setColumnWidth(col, blWidths[col]);
    }

    // Sheet 6: المكاتب المحظورة
    final boSheet = excel['المكاتب المحظورة'];
    boSheet.isRTL = true;
    const boHeaders = ['الكود', 'اسم المكتب / الجهة', 'رقم التليفون', 'سبب الحظر', 'الملاحظات'];
    boSheet.appendRow([TextCellValue('المكاتب والأرقام المحظورة — العدد: ${blockedOffices.length} • بتاريخ $dateTimeDisplay')]);
    _styleRow(boSheet, 0, boHeaders.length, blockHeaderStyle);
    boSheet.appendRow(boHeaders.map((h) => TextCellValue(h)).toList());
    _styleRow(boSheet, 1, boHeaders.length, _subHeaderStyle);
    for (int i = 0; i < blockedOffices.length; i++) {
      final c = blockedOffices[i];
      boSheet.appendRow([
        TextCellValue(c.code),
        TextCellValue(c.name),
        TextCellValue(c.phone),
        TextCellValue(c.blockReason ?? ''),
        TextCellValue(c.notes ?? ''),
      ]);
      _styleRow(boSheet, i + 2, boHeaders.length, i.isEven ? rowNormalStyle : rowAltStyle);
    }
    const boWidths = [12.0, 30.0, 18.0, 36.0, 32.0];
    for (int col = 0; col < boWidths.length; col++) {
      boSheet.setColumnWidth(col, boWidths[col]);
    }

    _saveExcel(excel, 'سجل_كوادر_التمريض_إيليت_جراند_$dateFileStr.xlsx');
  }
}