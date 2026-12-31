import 'package:intl/intl.dart' hide TextDirection;
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../models/settlement_report_model.dart';
import '../providers/app_provider.dart';
import 'export_stub.dart' if (dart.library.js_interop) 'export_web.dart';
import '../utils/arabic_date_format.dart';

/// خدمة توليد وطباعة وحفظ تقارير PDF العربية (نسخة الطوارئ الشاملة، سجل الكوادر، التقارير المالية، وكشوفات الحسابات)
class PdfPrintService {
  static const ArabicDateFmt _dateFmt = ArabicDateFmt.date;
  static const ArabicDateFmt _dateTimeFmt = ArabicDateFmt.dateTime;
  static final NumberFormat _moneyFmt = NumberFormat('#,##0');

  static String _esc(String? input) {
    if (input == null || input.isEmpty) return '-';
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;')
        .replaceAll('\n', '<br/>');
  }

  static String _m(double v) => '${_moneyFmt.format(v)} ج.م';

  static String _statusClientArabic(String status) {
    switch (status) {
      case 'active':
        return 'نشط ✅';
      case 'completed':
        return 'منتهي';
      case 'ready_to_start':
        return 'جاهز للبدء';
      case 'pending_pricing':
        return 'بانتظار التسعير';
      case 'stopped_by_accountant':
        return 'موقوف محاسبياً';
      default:
        return status;
    }
  }

  static String _wrapDocument({
    required String title,
    required String subtitle,
    required String fileName,
    required String companyName,
    required String generatedBy,
    required String bodyHtml,
    bool landscape = false,
  }) {
    final nowStr = _dateTimeFmt.format(DateTime.now());
    final safeFileName = _esc(fileName);
    return '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${_esc(title)} - ${_esc(companyName)}</title>
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Cairo:wght@700;800;900&display=swap" rel="stylesheet" />
  <style>
    @page {
      size: A4 ${landscape ? 'landscape' : 'portrait'};
      margin: 10mm;
    }
    * { box-sizing: border-box; }
    body {
      font-family: 'Cairo', 'Segoe UI', Tahoma, Arial, sans-serif;
      font-weight: 700;
      color: #060B14;
      background: #F1F5F9;
      margin: 0;
      padding: 0;
      direction: rtl;
      font-size: 12px;
      line-height: 1.45;
    }
    .toolbar {
      position: sticky;
      top: 0;
      z-index: 999;
      background: #0A2540;
      color: #FFFFFF;
      padding: 12px 18px;
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      justify-content: space-between;
      gap: 10px;
      box-shadow: 0 4px 12px rgba(0,0,0,0.2);
    }
    .toolbar-title {
      font-size: 14px;
      font-weight: 900;
    }
    .toolbar-actions {
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
    }
    .btn {
      font-family: 'Cairo', sans-serif;
      font-weight: 800;
      font-size: 13px;
      border: none;
      border-radius: 10px;
      padding: 9px 16px;
      cursor: pointer;
      display: inline-flex;
      align-items: center;
      gap: 6px;
    }
    .btn-primary { background: #00D09C; color: #060B14; }
    .btn-secondary { background: #2563EB; color: #FFFFFF; }
    .btn-close { background: #475569; color: #FFFFFF; }
    .page {
      max-width: ${landscape ? '1180px' : '900px'};
      margin: 16px auto;
      background: #FFFFFF;
      padding: 20px 22px;
      border-radius: 12px;
      box-shadow: 0 2px 14px rgba(15, 23, 42, 0.08);
    }
    .header-box {
      border: 2px solid #0A2540;
      border-radius: 12px;
      padding: 14px 16px;
      margin-bottom: 16px;
      background: #F8FAFC;
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      align-items: center;
      gap: 10px;
    }
    .header-box h1 {
      margin: 0 0 4px 0;
      font-size: 20px;
      font-weight: 900;
      color: #0A2540;
    }
    .header-box .sub {
      font-size: 12.5px;
      color: #1E293B;
    }
    .meta-box {
      text-align: left;
      font-size: 11.5px;
      color: #1E293B;
    }
    h2 {
      font-size: 15px;
      font-weight: 900;
      color: #FFFFFF;
      background: #0A2540;
      padding: 8px 12px;
      border-radius: 8px;
      margin: 18px 0 10px 0;
      page-break-after: avoid;
    }
    .kpi-grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(155px, 1fr));
      gap: 8px;
      margin-bottom: 14px;
      page-break-inside: avoid;
    }
    .kpi {
      border: 1.5px solid #CBD5E1;
      border-radius: 10px;
      padding: 10px;
      background: #F8FAFC;
    }
    .kpi .label { font-size: 11px; color: #334155; }
    .kpi .val { font-size: 16px; font-weight: 900; color: #0A2540; margin-top: 2px; }
    .kpi.green { background: #ECFDF5; border-color: #6EE7B7; }
    .kpi.green .val { color: #047857; }
    .kpi.red { background: #FEF2F2; border-color: #FCA5A5; }
    .kpi.red .val { color: #B91C1C; }
    .kpi.amber { background: #FFFBEB; border-color: #FCD34D; }
    .kpi.amber .val { color: #B45309; }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-bottom: 14px;
      font-size: 11px;
    }
    thead { display: table-header-group; }
    tr { page-break-inside: avoid; }
    th, td {
      border: 1px solid #94A3B8;
      padding: 6px 7px;
      text-align: right;
      vertical-align: top;
    }
    th {
      background: #E2E8F0;
      color: #060B14;
      font-weight: 900;
      font-size: 11px;
    }
    tbody tr:nth-child(even) { background: #F8FAFC; }
    .num { text-align: center; white-space: nowrap; }
    .pos { color: #047857; font-weight: 900; }
    .neg { color: #B91C1C; font-weight: 900; }
    .badge {
      display: inline-block;
      padding: 2px 7px;
      border-radius: 12px;
      font-size: 10px;
      font-weight: 800;
      border: 1px solid #CBD5E1;
      background: #F1F5F9;
    }
    .badge-ok { background: #ECFDF5; color: #047857; border-color: #6EE7B7; }
    .badge-warn { background: #FFFBEB; color: #B45309; border-color: #FCD34D; }
    .badge-danger { background: #FEF2F2; color: #B91C1C; border-color: #FCA5A5; }
    .section-break { page-break-before: always; }
    .footer-note {
      margin-top: 20px;
      padding-top: 10px;
      border-top: 1.5px dashed #94A3B8;
      font-size: 11px;
      color: #334155;
      display: flex;
      justify-content: space-between;
      flex-wrap: wrap;
      gap: 8px;
    }
    @media print {
      body { background: #FFFFFF; }
      .toolbar { display: none !important; }
      .page {
        margin: 0;
        padding: 0;
        box-shadow: none;
        max-width: 100%;
        border-radius: 0;
      }
    }
  </style>
</head>
<body>
  <div class="toolbar">
    <div class="toolbar-title">📄 ${_esc(title)} — جاهز للحفظ كملف PDF أو الطباعة الفورية</div>
    <div class="toolbar-actions">
      <button class="btn btn-primary" onclick="window.print()">🖨️ حفظ كملف PDF / طباعة</button>
      <button class="btn btn-secondary" onclick="downloadOfflineCopy()">💾 حفظ نسخة للعمل بدون إنترنت</button>
      <button class="btn btn-close" onclick="window.close()">✖ إغلاق</button>
    </div>
  </div>
  <div class="page">
    <div class="header-box">
      <div>
        <h1>🏥 ${_esc(companyName)}</h1>
        <div class="sub"><strong>${_esc(title)}</strong> — ${_esc(subtitle)}</div>
      </div>
      <div class="meta-box">
        <div><strong>تاريخ الإصدار:</strong> $nowStr</div>
        <div><strong>صدر بواسطة:</strong> ${_esc(generatedBy)}</div>
      </div>
    </div>
    $bodyHtml
    <div class="footer-note">
      <span>وثيقة رسمية صادرة من نظام ${_esc(companyName)} — جميع الأرقام مدققة تلقائياً</span>
      <span>التاريخ: $nowStr</span>
    </div>
  </div>
  <script>
    function downloadOfflineCopy() {
      var html = '<!DOCTYPE html>\\n' + document.documentElement.outerHTML;
      var blob = new Blob([html], { type: 'text/html;charset=utf-8' });
      var a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = '$safeFileName.html';
      a.click();
    }
  </script>
</body>
</html>''';
  }

  /// 1. ملف الطوارئ الشامل للنظام بالكامل على آخر وضع (PDF / طباعة + نسخة أوفلاين)
  static void printFullEmergencyBackupPdf(AppProvider provider) {
    final now = DateTime.now();
    final stamp = DateFormat('yyyy-MM-dd_HH-mm').format(now);
    final cycle23 = provider.calculateCycle23Settlement(settlementDate: now);

    // 1. Treasury & Profit KPIs
    final kpiHtml = '''
<h2>1️⃣ الموقف المالي العام والخزائن والأرباح (على آخر وضع)</h2>
<div class="kpi-grid">
  <div class="kpi green"><div class="label">إجمالي السيولة بالخزائن</div><div class="val">${_m(provider.totalTreasuryBalance)}</div></div>
  <div class="kpi"><div class="label">رصيد البنك (افتتاحي: ${_m(provider.bankOpeningBalance)})</div><div class="val">${_m(provider.currentBankBalance)}</div></div>
  <div class="kpi"><div class="label">رصيد المحفظة (افتتاحي: ${_m(provider.walletOpeningBalance)})</div><div class="val">${_m(provider.currentWalletBalance)}</div></div>
  <div class="kpi"><div class="label">رصيد الكاش (افتتاحي: ${_m(provider.cashOpeningBalance)})</div><div class="val">${_m(provider.currentCashBalance)}</div></div>
  <div class="kpi amber"><div class="label">أمانات مقدم العملاء</div><div class="val">${_m(provider.totalClientAdvancesHeldByCompany)}</div></div>
  <div class="kpi red"><div class="label">مديونيات عند العملاء</div><div class="val">${_m(provider.totalClientDebtsOwedToCompany)}</div></div>
  <div class="kpi"><div class="label">إجمالي إيرادات الخدمة المستحقة</div><div class="val">${_m(provider.totalAccruedRevenues)}</div></div>
  <div class="kpi"><div class="label">إجمالي مستحقات التمريض</div><div class="val">${_m(provider.totalNurseAccruedCosts)}</div></div>
  <div class="kpi"><div class="label">المصروفات التشغيلية الفعلية</div><div class="val">${_m(provider.totalOperatingExpenses)}</div></div>
  <div class="kpi green"><div class="label">صافي الربح التشغيلي للشركة</div><div class="val">${_m(provider.netAccruedProfit)}</div></div>
  <div class="kpi"><div class="label">الرصيد الافتتاحي المحجوز (36,000 − قرض ${_m(provider.capitalLoanOutstanding)})</div><div class="val">${_m(provider.effectiveCashReserveInTreasury)}</div></div>
  <div class="kpi amber"><div class="label">مستحقات تمريض غير منصرفة</div><div class="val">${_m(provider.totalUnpaidCaregiverDues)}</div></div>
  <div class="kpi green"><div class="label">صافي الأرباح النقدية بالخزينة حتى اليوم</div><div class="val">${_m(provider.totalDistributableTreasuryCash)}</div></div>
  <div class="kpi"><div class="label">إجمالي الأرباح التراكمية (نقدي + حقوق)</div><div class="val">${_m(provider.totalCumulativeEquityProfit)}</div></div>
  <div class="kpi"><div class="label">أرباح مؤجلة عن أيام قادمة مدفوعة مقدم</div><div class="val">${_m(provider.totalCompanyAdvanceMarginHeld)}</div></div>
</div>
<table>
  <thead>
    <tr>
      <th>معاينة توزيع أرباح دورة 23 الحالية</th>
      <th class="num">أ/ وهدان (40%)</th>
      <th class="num">أ/ شيماء (40% - حد أدنى 6,000)</th>
      <th class="num">أ/ زيزو (20%)</th>
      <th class="num">صافي ربح الدورة</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>صافي الصرف بعد خصم أقساط السلف</td>
      <td class="num pos">${_m((cycle23['wahdanNet'] as num?)?.toDouble() ?? 0.0)}</td>
      <td class="num pos">${_m((cycle23['shimaaNet'] as num?)?.toDouble() ?? 0.0)}</td>
      <td class="num pos">${_m((cycle23['zezoNet'] as num?)?.toDouble() ?? 0.0)}</td>
      <td class="num">${_m((cycle23['profit'] as num?)?.toDouble() ?? 0.0)}</td>
    </tr>
  </tbody>
</table>
''';

    // 2. Clients Table
    final clientRows = StringBuffer();
    for (int i = 0; i < provider.clients.length; i++) {
      final c = provider.clients[i];
      final days = provider.getClientServedDaysCount(c);
      final accrued = provider.getClientAccruedCost(c);
      final paid = provider.getClientTotalPaid(c.id);
      final bal = provider.getClientBalance(c);
      final balClass = bal < 0 ? 'neg' : (bal > 0 ? 'pos' : '');
      final balLabel = bal < 0
          ? 'عليه ${_m(bal.abs())}'
          : (bal > 0 ? 'له ${_m(bal)}' : 'خالص 0');
      clientRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td>${_esc(c.name)}<br/><small>${_esc(c.healthCondition)}</small></td>
  <td class="num">${_esc(c.phone)}</td>
  <td>${_esc(c.address)}</td>
  <td class="num">${_statusClientArabic(c.status)}</td>
  <td>${_esc(c.nurseAssigned)}<br/><small>${_esc(c.scheduleDescriptionArabic)}</small></td>
  <td class="num">${_m(c.dailyPrice)} / ${_m(c.nurseDailyPrice)}</td>
  <td class="num">$days يوم</td>
  <td class="num">${_m(c.openingBalance)}</td>
  <td class="num">${_m(accrued)}</td>
  <td class="num">${_m(paid)}</td>
  <td class="num $balClass">$balLabel</td>
</tr>''');
    }
    final clientsHtml = '''
<h2>2️⃣ سجل العملاء والحالات والحسابات (${provider.clients.length} حالة)</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th>العميل / الحالة</th>
      <th class="num">الهاتف</th>
      <th>العنوان</th>
      <th class="num">الوضع</th>
      <th>الممرض المسند / الجدول</th>
      <th class="num">سعر العميل / الممرض</th>
      <th class="num">الأيام</th>
      <th class="num">افتتاحي</th>
      <th class="num">المستحق</th>
      <th class="num">المدفوع</th>
      <th class="num">الرصيد الصافي</th>
    </tr>
  </thead>
  <tbody>
    ${clientRows.isEmpty ? '<tr><td colspan="12" class="num">لا توجد حالات مسجلة</td></tr>' : clientRows.toString()}
  </tbody>
</table>
''';

    // 3. Nurse Accounts Table
    final nurseNames = provider.allNurseNames;
    final nurseAccRows = StringBuffer();
    double sumEarned = 0, sumAdv = 0, sumPay = 0, sumRem = 0;
    for (int i = 0; i < nurseNames.length; i++) {
      final n = nurseNames[i];
      final cg = provider.findCaregiverByName(n);
      final days = provider.getNurseDaysCount(n);
      final earned = provider.getNurseTotalEarned(n);
      final adv = provider.getNurseTotalAdvances(n);
      final pay = provider.getNurseTotalPayouts(n);
      final rem = provider.getNurseRemainingBalance(n);
      if (days == 0 && earned == 0 && adv == 0 && pay == 0 && rem.abs() < 0.01) continue;
      sumEarned += earned;
      sumAdv += adv;
      sumPay += pay;
      sumRem += rem;
      final remClass = rem > 0 ? 'pos' : (rem < 0 ? 'neg' : '');
      final remText = rem > 0
          ? 'له ${_m(rem)}'
          : (rem < 0 ? 'عليه ${_m(rem.abs())}' : 'خالص 0');
      nurseAccRows.writeln('''
<tr>
  <td class="num">${_esc(cg?.code)}</td>
  <td>${_esc(n)}</td>
  <td class="num">${_esc(cg?.phone)}</td>
  <td class="num">$days يوم</td>
  <td class="num">${_m(cg?.openingBalance ?? 0)}</td>
  <td class="num">${_m(earned)}</td>
  <td class="num">${_m(adv)}</td>
  <td class="num">${_m(pay)}</td>
  <td class="num $remClass">$remText</td>
</tr>''');
    }
    final nurseAccHtml = '''
<h2 class="section-break">3️⃣ كشف حسابات ومستحقات مقدمي الخدمة والتمريض</h2>
<table>
  <thead>
    <tr>
      <th class="num">الكود</th>
      <th>اسم مقدم الخدمة</th>
      <th class="num">الهاتف</th>
      <th class="num">الأيام</th>
      <th class="num">رصيد سابق</th>
      <th class="num">إجمالي المستحق</th>
      <th class="num">السلف</th>
      <th class="num">المنصرف</th>
      <th class="num">الصافي المتبقي</th>
    </tr>
  </thead>
  <tbody>
    ${nurseAccRows.isEmpty ? '<tr><td colspan="9" class="num">لا توجد حسابات تمريض حالياً</td></tr>' : nurseAccRows.toString()}
    <tr style="background:#E2E8F0;font-weight:900;">
      <td colspan="5">الإجمالي العام لحسابات التمريض</td>
      <td class="num">${_m(sumEarned)}</td>
      <td class="num">${_m(sumAdv)}</td>
      <td class="num">${_m(sumPay)}</td>
      <td class="num">${_m(sumRem)}</td>
    </tr>
  </tbody>
</table>
''';

    // 4. Full Caregivers Directory
    final cgSectionHtml = _buildCaregiversTableHtml(provider.caregivers, titleHeading: '4️⃣ سجل الكوادر الكامل بالأكواد وأرقام التليفونات والعناوين (${provider.caregivers.length} كادر)');

    // 5. Effective Daily Shifts
    final effectiveShifts = provider.allEffectiveServiceDays;
    final shiftRows = StringBuffer();
    for (int i = 0; i < effectiveShifts.length; i++) {
      final s = effectiveShifts[i];
      shiftRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(s.date)}</td>
  <td>${_esc(s.clientName)}</td>
  <td>${_esc(s.nurseName)}</td>
  <td class="num">${_esc(s.shiftTypeArabic)}</td>
  <td class="num">${_m(s.clientPrice)}</td>
  <td class="num">${_m(s.nursePrice)}</td>
  <td class="num pos">${_m(s.companyDayProfit)}</td>
  <td>${_esc(s.notes)}</td>
</tr>''');
    }
    final shiftsHtml = '''
<h2 class="section-break">5️⃣ سجل الورديات وأيام الخدمة الفعلية (${effectiveShifts.length} وردية)</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th>العميل</th>
      <th>مقدم الخدمة</th>
      <th class="num">الوردية</th>
      <th class="num">سعر العميل</th>
      <th class="num">أجر الممرضة</th>
      <th class="num">ربح اليوم</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${shiftRows.isEmpty ? '<tr><td colspan="9" class="num">لا توجد ورديات مسجلة</td></tr>' : shiftRows.toString()}
  </tbody>
</table>
''';

    // 6. Payments
    final payRows = StringBuffer();
    for (int i = 0; i < provider.payments.length; i++) {
      final p = provider.payments[i];
      payRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(p.paymentDate)}</td>
  <td>${_esc(p.clientName)}</td>
  <td class="num pos">${_m(p.amount)}</td>
  <td class="num">${_esc(p.channelArabic)}</td>
  <td class="num">${_esc(p.receivedBy)}</td>
  <td>${_esc(p.notes)}</td>
</tr>''');
    }
    final paymentsHtml = '''
<h2>6️⃣ سجل سندات القبض والتحصيلات (${provider.payments.length} حركة — إجمالي ${_m(provider.totalPaymentsCollected)})</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th>العميل</th>
      <th class="num">المبلغ</th>
      <th class="num">القناة</th>
      <th class="num">المستلم</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${payRows.isEmpty ? '<tr><td colspan="7" class="num">لا توجد تحصيلات مسجلة</td></tr>' : payRows.toString()}
  </tbody>
</table>
''';

    // 7. Expenses
    final expRows = StringBuffer();
    for (int i = 0; i < provider.expenses.length; i++) {
      final e = provider.expenses[i];
      expRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(e.expenseDate)}</td>
  <td>${_esc(e.title)}</td>
  <td class="num">${_esc(e.categoryArabic)}</td>
  <td class="num neg">${_m(e.amount)}</td>
  <td class="num">${_esc(e.channelArabic)}</td>
  <td class="num">${_esc(e.recordedBy)}</td>
  <td>${_esc(e.notes)}</td>
</tr>''');
    }
    final expensesHtml = '''
<h2>7️⃣ سجل المصروفات (${provider.expenses.length} حركة — إجمالي ${_m(provider.totalExpenses)})</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th>البند</th>
      <th class="num">التصنيف</th>
      <th class="num">المبلغ</th>
      <th class="num">الخزينة</th>
      <th class="num">بواسطة</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${expRows.isEmpty ? '<tr><td colspan="8" class="num">لا توجد مصروفات مسجلة</td></tr>' : expRows.toString()}
  </tbody>
</table>
''';

    // 8. Nurse Transactions
    final ntRows = StringBuffer();
    for (int i = 0; i < provider.nurseTransactions.length; i++) {
      final t = provider.nurseTransactions[i];
      ntRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(t.date)}</td>
  <td>${_esc(t.nurseName)}</td>
  <td class="num">${_esc(t.typeArabic)}</td>
  <td class="num">${_m(t.amount)}</td>
  <td class="num">${_esc(t.channelArabic)}</td>
  <td>${_esc(t.clientName)}</td>
  <td>${_esc(t.notes)}</td>
</tr>''');
    }
    final ntHtml = '''
<h2>8️⃣ سجل سلف وصرف مستحقات التمريض (${provider.nurseTransactions.length} حركة)</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th>مقدم الخدمة</th>
      <th class="num">النوع</th>
      <th class="num">المبلغ</th>
      <th class="num">الخزينة</th>
      <th>الحالة المرتبطة</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${ntRows.isEmpty ? '<tr><td colspan="8" class="num">لا توجد حركات تمريض مسجلة</td></tr>' : ntRows.toString()}
  </tbody>
</table>
''';

    // 9. Partner Loans & Settlements
    final loanRows = StringBuffer();
    for (final l in provider.partnerLoans) {
      loanRows.writeln('''
<tr>
  <td>${_esc(l.partnerName)}</td>
  <td class="num">${_dateFmt.format(l.date)}</td>
  <td class="num">${_m(l.totalAmount)}</td>
  <td class="num">${_m(l.paidAmount)}</td>
  <td class="num neg">${_m(l.remainingAmount)}</td>
  <td class="num">${_m(l.monthlyDeduction)} / شهر</td>
  <td>${_esc(l.notes)}</td>
</tr>''');
    }
    final settRows = StringBuffer();
    for (final s in provider.partnerSettlements) {
      settRows.writeln('''
<tr>
  <td>${_esc(s.cycleTitle)}</td>
  <td class="num">${_dateFmt.format(s.settlementDate)}</td>
  <td class="num">${_m(s.companyNetProfit)}</td>
  <td class="num">${_m(s.wahdanNetPayout)}</td>
  <td class="num">${_m(s.shimaaNetPayout)}</td>
  <td class="num">${_m(s.zezoNetPayout)}</td>
  <td class="num pos">${_m(s.totalDisbursed)}</td>
</tr>''');
    }
    final partnerHtml = '''
<h2>9️⃣ سلف وتسويات أرباح الشركاء</h2>
<table>
  <thead>
    <tr>
      <th>الشريك</th>
      <th class="num">التاريخ</th>
      <th class="num">إجمالي السلفة</th>
      <th class="num">المسدد</th>
      <th class="num">المتبقي</th>
      <th class="num">الخصم الشهري</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${loanRows.isEmpty ? '<tr><td colspan="7" class="num">لا توجد سلف شركاء</td></tr>' : loanRows.toString()}
  </tbody>
</table>
<table>
  <thead>
    <tr>
      <th>الدورة</th>
      <th class="num">تاريخ التصفية</th>
      <th class="num">صافي الربح</th>
      <th class="num">وهدان</th>
      <th class="num">شيماء</th>
      <th class="num">زيزو</th>
      <th class="num">إجمالي المنصرف</th>
    </tr>
  </thead>
  <tbody>
    ${settRows.isEmpty ? '<tr><td colspan="7" class="num">لا توجد تصفيات شركاء مسجلة بعد</td></tr>' : settRows.toString()}
  </tbody>
</table>
''';

    final html = _wrapDocument(
      title: 'ملف الطوارئ والنسخة الشاملة للنظام بالكامل 🛡️',
      subtitle: 'كشف متكامل لجميع الحركات والمعاملات والعملاء والكوادر والأرباح على آخر وضع',
      fileName: 'EliteGrand_Full_Backup_$stamp',
      companyName: provider.companyName,
      generatedBy: provider.currentUser?.displayName ?? 'الإدارة',
      bodyHtml: '$kpiHtml$clientsHtml$nurseAccHtml$cgSectionHtml$shiftsHtml$paymentsHtml$expensesHtml$ntHtml$partnerHtml',
      landscape: true,
    );
    openPrintableHtmlReport(html, 'EliteGrand_Full_Backup_$stamp');
  }

  static String _buildCaregiversTableHtml(List<CaregiverModel> list, {required String titleHeading}) {
    final sorted = List<CaregiverModel>.from(list)..sort((a, b) => a.code.compareTo(b.code));
    final rows = StringBuffer();
    for (int i = 0; i < sorted.length; i++) {
      final cg = sorted[i];
      final statusHtml = cg.isBlocked
          ? '<span class="badge badge-danger">محظور</span>'
          : (cg.isCurrentlyWorking
              ? '<span class="badge badge-warn">يعمل: ${_esc(cg.currentClientName)}</span>'
              : '<span class="badge badge-ok">متاح للعمل</span>');
      final fullAddress = [
        if (cg.residenceArea.trim().isNotEmpty) cg.residenceArea.trim(),
        if (cg.address.trim().isNotEmpty && cg.address.trim() != cg.residenceArea.trim()) cg.address.trim(),
      ].join(' - ');
      final loginInfo = cg.hasLoginAccount
          ? '${_esc(cg.loginUsername)} / ${_esc(cg.loginPassword)}'
          : '-';
      rows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num"><strong>${_esc(cg.code)}</strong></td>
  <td><strong>${_esc(cg.name)}</strong><br/><small>${_esc(cg.qualification)}</small></td>
  <td class="num">${_esc(cg.phone)}</td>
  <td class="num">${_esc(cg.nationalId)}</td>
  <td>${_esc(fullAddress)}</td>
  <td class="num">${cg.dailyPrice > 0 ? _m(cg.dailyPrice) : '-'}</td>
  <td class="num">$statusHtml</td>
  <td class="num"><small>$loginInfo</small></td>
  <td><small>${_esc(cg.notes)}</small></td>
</tr>''');
    }
    return '''
<h2 class="section-break">$titleHeading</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">الكود</th>
      <th>الاسم والمؤهل</th>
      <th class="num">التليفون</th>
      <th class="num">الرقم القومي</th>
      <th>المنطقة والعنوان</th>
      <th class="num">اليومية</th>
      <th class="num">الحالة الحالية</th>
      <th class="num">بيانات الدخول</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${rows.isEmpty ? '<tr><td colspan="10" class="num">لا توجد كوادر مسجلة</td></tr>' : rows.toString()}
  </tbody>
</table>
''';
  }

  /// 2. طباعة وحفظ PDF لسجل الكوادر بالكامل (بالأكواد والتليفونات والعناوين وكامل البيانات)
  static void printCaregiversDirectoryPdf(AppProvider provider, {List<CaregiverModel>? customList}) {
    final list = customList ?? provider.caregivers;
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final working = list.where((c) => c.isCurrentlyWorking && !c.isBlocked).length;
    final available = list.where((c) => !c.isCurrentlyWorking && !c.isBlocked).length;
    final blocked = list.where((c) => c.isBlocked).length;

    final body = '''
<div class="kpi-grid">
  <div class="kpi"><div class="label">إجمالي الكوادر بالسجل</div><div class="val">${list.length} كادر</div></div>
  <div class="kpi green"><div class="label">متاحون للعمل فوراً</div><div class="val">$available كادر</div></div>
  <div class="kpi amber"><div class="label">شغالون حالياً بحالات</div><div class="val">$working كادر</div></div>
  <div class="kpi red"><div class="label">محظورون</div><div class="val">$blocked</div></div>
</div>
${_buildCaregiversTableHtml(list, titleHeading: '📋 جدول بيانات الكوادر الكامل (${list.length} كادر)').replaceFirst('class="section-break"', '')}
''';

    final html = _wrapDocument(
      title: 'سجل الكوادر ومقدمي الخدمة الكامل 📋',
      subtitle: 'كشف رسمي بالأكواد وأرقام الهواتف والعناوين والرقم القومي والحالة',
      fileName: 'EliteGrand_Caregivers_Directory_$stamp',
      companyName: provider.companyName,
      generatedBy: provider.currentUser?.displayName ?? 'الإدارة',
      bodyHtml: body,
      landscape: true,
    );
    openPrintableHtmlReport(html, 'EliteGrand_Caregivers_Directory_$stamp');
  }

  /// 3. طباعة وحفظ PDF للتقرير المالي الشامل والأرباح
  static void printFinancialReportPdf(AppProvider provider) {
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final now = DateTime.now();
    final todaySummary = provider.getFinancialSummaryForRange(
      startDate: now,
      endDate: now,
      periodType: 'daily',
      periodTitle: 'ملخص اليوم',
    );
    final monthStart = DateTime(now.year, now.month, 1);
    final monthSummary = provider.getFinancialSummaryForRange(
      startDate: monthStart,
      endDate: now,
      periodType: 'monthly',
      periodTitle: 'الشهر الحالي',
    );
    final cycle23 = provider.calculateCycle23Settlement(settlementDate: now);

    final body = '''
<h2>📊 ملخص الخزائن والموقف المالي الشامل</h2>
<div class="kpi-grid">
  <div class="kpi green"><div class="label">إجمالي الخزائن الآن</div><div class="val">${_m(provider.totalTreasuryBalance)}</div></div>
  <div class="kpi"><div class="label">البنك</div><div class="val">${_m(provider.currentBankBalance)}</div></div>
  <div class="kpi"><div class="label">المحفظة</div><div class="val">${_m(provider.currentWalletBalance)}</div></div>
  <div class="kpi"><div class="label">الكاش</div><div class="val">${_m(provider.currentCashBalance)}</div></div>
  <div class="kpi"><div class="label">إيرادات الخدمة المستحقة</div><div class="val">${_m(provider.totalAccruedRevenues)}</div></div>
  <div class="kpi"><div class="label">تكلفة أجور التمريض</div><div class="val">${_m(provider.totalNurseAccruedCosts)}</div></div>
  <div class="kpi"><div class="label">المصروفات التشغيلية</div><div class="val">${_m(provider.totalOperatingExpenses)}</div></div>
  <div class="kpi green"><div class="label">صافي الربح التشغيلي</div><div class="val">${_m(provider.netAccruedProfit)}</div></div>
  <div class="kpi amber"><div class="label">دفعات مقدمة للعملاء</div><div class="val">${_m(provider.totalClientAdvancesHeldByCompany)}</div></div>
  <div class="kpi red"><div class="label">مديونيات عند العملاء</div><div class="val">${_m(provider.totalClientDebtsOwedToCompany)}</div></div>
  <div class="kpi amber"><div class="label">مستحقات تمريض غير منصرفة</div><div class="val">${_m(provider.totalUnpaidCaregiverDues)}</div></div>
  <div class="kpi"><div class="label">الرصيد الافتتاحي المحجوز بالبنك</div><div class="val">${_m(provider.effectiveCashReserveInTreasury)}</div></div>
  <div class="kpi green"><div class="label">صافي الأرباح النقدية المحققة بالخزينة</div><div class="val">${_m(provider.totalDistributableTreasuryCash)}</div></div>
  <div class="kpi"><div class="label">أرباح مؤجلة عن شغل لم يتم بعد</div><div class="val">${_m(provider.totalCompanyAdvanceMarginHeld)}</div></div>
</div>

<h2>📅 مقارنة الأداء (اليوم vs الشهر الحالي vs دورة 23)</h2>
<table>
  <thead>
    <tr>
      <th>الفترة</th>
      <th class="num">الورديات</th>
      <th class="num">إيرادات الخدمة</th>
      <th class="num">أجور التمريض</th>
      <th class="num">هامش الربح</th>
      <th class="num">المصروفات التشغيلية</th>
      <th class="num">صافي الربح</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>اليوم (${_dateFmt.format(now)})</td>
      <td class="num">${todaySummary.shiftsCount}</td>
      <td class="num">${_m(todaySummary.revenues)}</td>
      <td class="num">${_m(todaySummary.nurseCosts)}</td>
      <td class="num">${_m(todaySummary.grossProfit)}</td>
      <td class="num">${_m(todaySummary.expenses)}</td>
      <td class="num pos">${_m(todaySummary.netProfit)}</td>
    </tr>
    <tr>
      <td>الشهر الحالي (${_dateFmt.format(monthStart)} - ${_dateFmt.format(now)})</td>
      <td class="num">${monthSummary.shiftsCount}</td>
      <td class="num">${_m(monthSummary.revenues)}</td>
      <td class="num">${_m(monthSummary.nurseCosts)}</td>
      <td class="num">${_m(monthSummary.grossProfit)}</td>
      <td class="num">${_m(monthSummary.expenses)}</td>
      <td class="num pos">${_m(monthSummary.netProfit)}</td>
    </tr>
    <tr style="background:#ECFDF5;">
      <td>دورة 23 الحالية (حصة وهدان: ${_m((cycle23['wahdanNet'] as num?)?.toDouble() ?? 0)} | شيماء: ${_m((cycle23['shimaaNet'] as num?)?.toDouble() ?? 0)} | زيزو: ${_m((cycle23['zezoNet'] as num?)?.toDouble() ?? 0)})</td>
      <td class="num">-</td>
      <td class="num">-</td>
      <td class="num">-</td>
      <td class="num">${_m((cycle23['grossProfit'] as num?)?.toDouble() ?? 0)}</td>
      <td class="num">${_m((cycle23['totalExpenses'] as num?)?.toDouble() ?? 0)}</td>
      <td class="num pos">${_m((cycle23['profit'] as num?)?.toDouble() ?? 0)}</td>
    </tr>
  </tbody>
</table>
''';

    final html = _wrapDocument(
      title: 'التقرير المالي الشامل وصافي الأرباح 📊',
      subtitle: 'موقف الخزائن والربحية وتوزيع الشركاء',
      fileName: 'EliteGrand_Financial_Report_$stamp',
      companyName: provider.companyName,
      generatedBy: provider.currentUser?.displayName ?? 'الإدارة',
      bodyHtml: body,
    );
    openPrintableHtmlReport(html, 'EliteGrand_Financial_Report_$stamp');
  }

  /// 4. طباعة وحفظ PDF لكشف التقفيل الأسبوعي / الشهري
  static void printSettlementReportPdf(AppProvider provider, WeeklyMonthlySettlementReport report) {
    final stamp = DateFormat('yyyy-MM-dd').format(report.endDate);
    final nurseRows = StringBuffer();
    for (int i = 0; i < report.caregivers.length; i++) {
      final c = report.caregivers[i];
      nurseRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td>${_esc(c.nurseName)} <small>${c.nurseCode != null ? '(${_esc(c.nurseCode)})' : ''}</small></td>
  <td>${_esc(c.clientNames.join('، '))}</td>
  <td class="num">${c.shiftsCount} يوم</td>
  <td class="num">${_m(c.totalEarned)}</td>
  <td class="num">${_m(c.advances)}</td>
  <td class="num">${_m(c.payouts)}</td>
  <td class="num ${c.periodNetDue >= 0 ? 'pos' : 'neg'}">${_m(c.periodNetDue)}</td>
  <td class="num ${c.allTimeRemaining >= 0 ? 'pos' : 'neg'}">${_m(c.allTimeRemaining)}</td>
</tr>''');
    }

    final clientRows = StringBuffer();
    for (int i = 0; i < report.clients.length; i++) {
      final c = report.clients[i];
      clientRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td>${_esc(c.client.name)}</td>
  <td class="num">${c.daysServedInPeriod} يوم</td>
  <td class="num">${_m(c.periodAccruedCost)}</td>
  <td class="num pos">${_m(c.periodCollected)}</td>
  <td class="num ${c.periodRemaining > 0 ? 'neg' : 'pos'}">${_m(c.periodRemaining)}</td>
  <td class="num ${c.allTimeBalance < -0.01 ? 'neg' : 'pos'}">${c.allTimeBalance < -0.01 ? 'عليه ${_m(c.allTimeBalance.abs())}' : (c.allTimeBalance > 0.01 ? 'له ${_m(c.allTimeBalance)}' : 'خالص 0')}</td>
</tr>''');
    }

    final body = '''
<div class="kpi-grid">
  <div class="kpi"><div class="label">الفترة</div><div class="val" style="font-size:13px;">${_dateFmt.format(report.startDate)} ← ${_dateFmt.format(report.endDate)}</div></div>
  <div class="kpi green"><div class="label">إجمالي مستحق العملاء</div><div class="val">${_m(report.totalClientAccruedCost)}</div></div>
  <div class="kpi"><div class="label">إجمالي المحصل من العملاء</div><div class="val">${_m(report.totalClientCollected)}</div></div>
  <div class="kpi amber"><div class="label">إجمالي مستحقات التمريض</div><div class="val">${_m(report.totalCaregiverEarned)}</div></div>
  <div class="kpi green"><div class="label">صافي المستحق صرفه للتمريض</div><div class="val">${_m(report.totalCaregiverNetPayable)}</div></div>
</div>

<h2>👩‍⚕️ كشف مستحقات مقدمي الخدمة (${report.caregivers.length})</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th>مقدم الخدمة</th>
      <th>الحالات</th>
      <th class="num">الأيام</th>
      <th class="num">المستحق</th>
      <th class="num">السلف</th>
      <th class="num">المنصرف</th>
      <th class="num">صافي الفترة</th>
      <th class="num">الرصيد التراكمي</th>
    </tr>
  </thead>
  <tbody>
    ${nurseRows.isEmpty ? '<tr><td colspan="9" class="num">لا توجد بيانات</td></tr>' : nurseRows.toString()}
  </tbody>
</table>

<h2>👥 كشف حسابات العملاء خلال الفترة (${report.clients.length})</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th>العميل</th>
      <th class="num">أيام الفترة</th>
      <th class="num">مستحق الفترة</th>
      <th class="num">المحصل</th>
      <th class="num">متبقي الفترة</th>
      <th class="num">الرصيد الكلي</th>
    </tr>
  </thead>
  <tbody>
    ${clientRows.isEmpty ? '<tr><td colspan="7" class="num">لا توجد بيانات</td></tr>' : clientRows.toString()}
  </tbody>
</table>
''';

    final html = _wrapDocument(
      title: report.title,
      subtitle: 'من ${_dateFmt.format(report.startDate)} حتى ${_dateFmt.format(report.endDate)}',
      fileName: 'EliteGrand_Settlement_$stamp',
      companyName: provider.companyName,
      generatedBy: provider.currentUser?.displayName ?? 'الإدارة',
      bodyHtml: body,
      landscape: true,
    );
    openPrintableHtmlReport(html, 'EliteGrand_Settlement_$stamp');
  }

  /// 5. كشف حساب تفصيلي لمقدم خدمة (PDF / طباعة)
  static void printNurseAccountStatementPdf(AppProvider provider, String nurseName) {
    final cg = provider.findCaregiverByName(nurseName);
    final shifts = provider.getNurseShifts(nurseName);
    final trans = provider.getNurseTransactions(nurseName);
    final earned = provider.getNurseTotalEarned(nurseName);
    final adv = provider.getNurseTotalAdvances(nurseName);
    final pay = provider.getNurseTotalPayouts(nurseName);
    final rem = provider.getNurseRemainingBalance(nurseName);
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final shiftRows = StringBuffer();
    for (int i = 0; i < shifts.length; i++) {
      final s = shifts[i];
      shiftRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(s.date)}</td>
  <td>${_esc(s.clientName)}</td>
  <td class="num">${_esc(s.shiftTypeArabic)}</td>
  <td class="num pos">${_m(s.nursePrice)}</td>
  <td>${_esc(s.notes)}</td>
</tr>''');
    }

    final transRows = StringBuffer();
    for (int i = 0; i < trans.length; i++) {
      final t = trans[i];
      transRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(t.date)}</td>
  <td class="num">${_esc(t.typeArabic)}</td>
  <td class="num neg">${_m(t.amount)}</td>
  <td class="num">${_esc(t.channelArabic)}</td>
  <td>${_esc(t.notes)}</td>
</tr>''');
    }

    final body = '''
<div class="kpi-grid">
  <div class="kpi"><div class="label">مقدم الخدمة</div><div class="val" style="font-size:14px;">${_esc(nurseName)} ${cg?.code.isNotEmpty == true ? '(${_esc(cg!.code)})' : ''}</div></div>
  <div class="kpi"><div class="label">إجمالي أيام العمل</div><div class="val">${shifts.length} يوم</div></div>
  <div class="kpi"><div class="label">إجمالي المستحق</div><div class="val">${_m(earned)}</div></div>
  <div class="kpi amber"><div class="label">السلف المخصومة</div><div class="val">${_m(adv)}</div></div>
  <div class="kpi"><div class="label">ما تم صرفه</div><div class="val">${_m(pay)}</div></div>
  <div class="kpi ${rem > 0.01 ? 'amber' : (rem < -0.01 ? 'red' : 'green')}"><div class="label">${rem > 0.01 ? 'له طرف الشركة الآن' : (rem < -0.01 ? 'عليه للشركة (سلف)' : 'حسابه خالص الآن')}</div><div class="val">${rem.abs() < 0.01 ? '0 ج.م' : _m(rem.abs())}</div></div>
</div>

<h2>📅 تفاصيل الأيام والورديات المنفذة (${shifts.length} يوم)</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th>الحالة / العميل</th>
      <th class="num">نوع الوردية</th>
      <th class="num">الأجر اليومي</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${shiftRows.isEmpty ? '<tr><td colspan="6" class="num">لا توجد ورديات مسجلة</td></tr>' : shiftRows.toString()}
  </tbody>
</table>

<h2>💸 سجل السلف والمستحقات المنصرفة (${trans.length} حركة)</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th class="num">النوع</th>
      <th class="num">المبلغ</th>
      <th class="num">طريقة الصرف</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${transRows.isEmpty ? '<tr><td colspan="6" class="num">لا توجد سلف أو مدفوعات مسجلة</td></tr>' : transRows.toString()}
  </tbody>
</table>
''';

    final html = _wrapDocument(
      title: 'كشف حساب مقدم الخدمة: $nurseName',
      subtitle: cg?.phone.isNotEmpty == true ? 'هاتف: ${cg!.phone}' : 'كشف مستحقات وأيام وسلف مفصل',
      fileName: 'Nurse_Statement_${nurseName.replaceAll(' ', '_')}_$stamp',
      companyName: provider.companyName,
      generatedBy: provider.currentUser?.displayName ?? 'الإدارة',
      bodyHtml: body,
    );
    openPrintableHtmlReport(html, 'Nurse_Statement_$stamp');
  }

  /// 6. كشف حساب تفصيلي لعميل (PDF / طباعة)
  static void printClientAccountStatementPdf(AppProvider provider, ClientModel client) {
    final days = provider.getEffectiveClientServiceDays(client);
    final payments = provider.payments.where((p) => p.clientId == client.id).toList()
      ..sort((a, b) => b.paymentDate.compareTo(a.paymentDate));
    final accrued = provider.getClientAccruedCost(client);
    final paid = provider.getClientTotalPaid(client.id);
    final bal = provider.getClientBalance(client);
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final dayRows = StringBuffer();
    for (int i = 0; i < days.length; i++) {
      final d = days[i];
      dayRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(d.date)}</td>
  <td class="num">${_esc(d.shiftTypeArabic)}</td>
  <td class="num">${_m(d.clientPrice)}</td>
  <td>${_esc(d.notes)}</td>
</tr>''');
    }

    final payRows = StringBuffer();
    for (int i = 0; i < payments.length; i++) {
      final p = payments[i];
      payRows.writeln('''
<tr>
  <td class="num">${i + 1}</td>
  <td class="num">${_dateFmt.format(p.paymentDate)}</td>
  <td class="num pos">${_m(p.amount)}</td>
  <td class="num">${_esc(p.channelArabic)}</td>
  <td>${_esc(p.notes)}</td>
</tr>''');
    }

    final body = '''
<div class="kpi-grid">
  <div class="kpi"><div class="label">العميل</div><div class="val" style="font-size:14px;">${_esc(client.name)}</div></div>
  <div class="kpi"><div class="label">أيام الخدمة الفعلية</div><div class="val">${days.length} يوم</div></div>
  <div class="kpi"><div class="label">الرصيد الافتتاحي</div><div class="val">${_m(client.openingBalance)}</div></div>
  <div class="kpi"><div class="label">إجمالي قيمة الخدمة</div><div class="val">${_m(accrued)}</div></div>
  <div class="kpi green"><div class="label">إجمالي المدفوع</div><div class="val">${_m(paid)}</div></div>
  <div class="kpi ${bal < -0.01 ? 'red' : 'green'}"><div class="label">${bal < -0.01 ? 'عليه للشركة (متأخر)' : (bal > 0.01 ? 'له رصيد مقدم' : 'حسابه خالص')}</div><div class="val">${bal.abs() < 0.01 ? '0 ج.م' : _m(bal.abs())}</div></div>
</div>

<h2>📅 سجل أيام الخدمة التمريضية (${days.length} يوم) — تعاقد خدمة وفق النظام والسعر المتفق عليه</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th class="num">نظام الخدمة</th>
      <th class="num">تكلفة اليوم</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${dayRows.isEmpty ? '<tr><td colspan="5" class="num">لا توجد أيام مسجلة</td></tr>' : dayRows.toString()}
  </tbody>
</table>

<h2>💵 سجل الدفعات المسددة (${payments.length} دفعة)</h2>
<table>
  <thead>
    <tr>
      <th class="num">#</th>
      <th class="num">التاريخ</th>
      <th class="num">المبلغ</th>
      <th class="num">طريقة الدفع</th>
      <th>ملاحظات</th>
    </tr>
  </thead>
  <tbody>
    ${payRows.isEmpty ? '<tr><td colspan="5" class="num">لا توجد دفعات مسجلة</td></tr>' : payRows.toString()}
  </tbody>
</table>
''';

    final html = _wrapDocument(
      title: 'كشف حساب العميل: ${client.name}',
      subtitle: 'هاتف: ${client.phone} • العنوان: ${client.address}',
      fileName: 'Client_Statement_$stamp',
      companyName: provider.companyName,
      generatedBy: provider.currentUser?.displayName ?? 'الإدارة',
      bodyHtml: body,
    );
    openPrintableHtmlReport(html, 'Client_Statement_$stamp');
  }
}
