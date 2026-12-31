import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:web/web.dart' as web;
import '../models/settlement_report_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

class WhatsAppService {
  /// تحويل الأرقام العربية/الهندية والفارسية إلى أرقام إنجليزية (0-9)
  static String _normalizeDigits(String input) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    final buf = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      final aIdx = arabic.indexOf(ch);
      if (aIdx != -1) {
        buf.write(aIdx);
        continue;
      }
      final pIdx = persian.indexOf(ch);
      if (pIdx != -1) {
        buf.write(pIdx);
        continue;
      }
      buf.write(ch);
    }
    return buf.toString();
  }

  /// تنظيف وتنسيق رقم الهاتف المصري إلى الصيغة الدولية لواتساب (201xxxxxxxxx)
  static String formatPhoneNumber(String phone) {
    String clean = _normalizeDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.startsWith('+')) {
      clean = clean.substring(1);
    }
    if (clean.startsWith('00')) {
      clean = clean.substring(2);
    }
    // إذا كان يبدأ بـ 01 (أرقام مصرية 11 رقم)
    if (clean.startsWith('01') && clean.length == 11) {
      clean = '2$clean';
    } else if (clean.startsWith('1') && clean.length == 10) {
      clean = '20$clean';
    }
    return clean;
  }

  /// إرسال أي رسالة نصية مباشرة عبر واتساب (لرقم محدد أو باختيار جهة الاتصال)
  static void sendDirectMessage({
    required BuildContext context,
    String? phone,
    required String message,
  }) {
    _launchWhatsApp(context: context, phone: phone, message: message);
  }

  /// المحرك الموحد لفتح واتساب بأمان على جميع المتصفحات (مع بديل تلقائي عند حظر النوافذ المنبثقة + نسخ النص)
  static void _launchWhatsApp({
    required BuildContext context,
    String? phone,
    required String message,
  }) {
    final trimmedMsg = message.trim();
    final cleanPhone = (phone != null && phone.trim().isNotEmpty) ? formatPhoneNumber(phone) : '';
    final encodedMsg = Uri.encodeComponent(trimmedMsg);
    final waUrl = cleanPhone.isNotEmpty
        ? 'https://api.whatsapp.com/send?phone=$cleanPhone&text=$encodedMsg'
        : 'https://api.whatsapp.com/send?text=$encodedMsg';

    try {
      final win = web.window.open(waUrl, '_blank');
      if (win == null) {
        // Fallback via synthetic anchor click if browser blocked window.open
        final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
        anchor.href = waUrl;
        anchor.target = '_blank';
        anchor.rel = 'noopener noreferrer';
        web.document.body?.append(anchor);
        anchor.click();
        anchor.remove();

        // Also copy text to clipboard as instant backup
        Clipboard.setData(ClipboardData(text: trimmedMsg));
      }

      if (cleanPhone.isEmpty && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'لا يوجد رقم هاتف مسجل — تم فتح واتساب لاختيار جهة الاتصال مباشرة (وتم نسخ النص كنسخة احتياطية)',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: Color(0xFF0F766E),
          ),
        );
      }
    } catch (e) {
      Clipboard.setData(ClipboardData(text: trimmedMsg));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تعذر فتح واتساب تلقائياً (تم نسخ الرسالة للحافظة للصقها مباشرة): $e',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  /// فتح محادثة الواتساب مباشرة مع نص الرسالة (أو اختيار جهة الاتصال إذا كان الرقم فارغاً)
  static void openChat({required BuildContext context, required String phone, required String message}) {
    _launchWhatsApp(context: context, phone: phone, message: message);
  }

  /// 1. إيصال استلام نقدية رسمي للعميل
  static void sharePaymentReceipt({
    required BuildContext context,
    required String phone,
    required String clientName,
    required double amount,
    required String channel,
    required double remainingBalance,
    DateTime? date,
    String? receiverName,
  }) {
    final paymentDate = ArabicDateFmt.dateTime.format(date ?? DateTime.now());
    final channelName = channel == 'bank'
        ? 'تحويل بنكي'
        : channel == 'wallet'
            ? 'فودافون كاش / محفظة'
            : 'نقداً (كاش)';

    final balanceText = remainingBalance < 0
        ? 'المتبقي مستحق على العميل: ${(-remainingBalance).toStringAsFixed(0)} ج.م'
        : remainingBalance > 0
            ? 'رصيد مقدم دائن للعميل: ${remainingBalance.toStringAsFixed(0)} ج.م'
            : 'الحساب خالص بالكامل (0 ج.م)';

    final message = '''
*شركة إيليت جراند للتمريض المنزلي والرعاية الصحية 🏥*
━━━━━━━━━━━━━━━━━━━
*إيصال استلام نقدية رسمي 🧾*

• *العميل:* $clientName
• *المبلغ المستلم:* ${amount.toStringAsFixed(0)} ج.م
• *طريقة السداد:* $channelName
• *التاريخ والوقت:* $paymentDate
• *مستلم النقدية:* ${receiverName ?? 'إدارة الحسابات'}
• *الموقف المالي:* $balanceText
━━━━━━━━━━━━━━━━━━━
شكراً لثقتكم بشركة إيليت جراند، ونتمنى لكم ولمريضكم دوام الصحة والعافية 🌸
_خدمة عملاء إيليت جراند - تم التوليد آلياً من النظام_
''';

    openChat(context: context, phone: phone, message: message.trim());
  }

  /// 2. كشف حساب ومطالبة مالية مختصرة للعميل
  static void shareAccountStatement({
    required BuildContext context,
    required String phone,
    required String clientName,
    required String serviceType,
    required double dailyPrice,
    required int daysCount,
    required double totalDue,
    required double totalPaid,
    required double remainingBalance,
    String? patientName,
  }) {
    final serviceTypeName = serviceType == 'hours24'
        ? 'إقامة كاملة (24 ساعة)'
        : serviceType == 'hours12'
            ? 'وردية نهارية/ليلية (12 ساعة)'
            : 'زيارة وتمريض منزلي';

    final balanceText = remainingBalance < 0
        ? 'المتبقي المطلوب تحصيله: ${(-remainingBalance).toStringAsFixed(0)} ج.م'
        : remainingBalance > 0
            ? 'رصيد دائن مسبق للعميل: ${remainingBalance.toStringAsFixed(0)} ج.م'
            : 'الحساب خالص بالكامل (0 ج.م)';

    final message = '''
*شركة إيليت جراند للتمريض المنزلي والرعاية الصحية 🏥*
━━━━━━━━━━━━━━━━━━━
*كشف حساب وموقف خدمة مالي 📋*

• *العميل:* $clientName ${patientName != null && patientName.isNotEmpty ? '($patientName)' : ''}
• *نوع الخدمة:* $serviceTypeName
• *سعر اليومية:* ${dailyPrice.toStringAsFixed(0)} ج.م
• *إجمالي أيام العمل:* $daysCount يوم
• *إجمالي قيمة الخدمة:* ${totalDue.toStringAsFixed(0)} ج.م
• *إجمالي المسدد:* ${totalPaid.toStringAsFixed(0)} ج.م
• *الموقف المالي:* $balanceText
━━━━━━━━━━━━━━━━━━━
برجاء التكرم بمراجعة الحساب وتأكيد السداد في الموعد المحدد.
شاكرين حسن تعاونكم معنا، إدارة إيليت جراند 🌸
''';

    openChat(context: context, phone: phone, message: message.trim());
  }

  /// 3. إرسال تكليف وردية وتفاصيل الحالة للممرض
  static void shareShiftAssignment({
    required BuildContext context,
    required String phone,
    required String nurseName,
    required String clientName,
    required String address,
    required String serviceType,
    required double nursePrice,
    required DateTime startDate,
    String? healthCondition,
    String? notes,
  }) {
    final startFormatted = ArabicDateFmt.date.format(startDate);
    final shiftType = serviceType == 'hours24'
        ? 'إقامة كاملة (24 ساعة)'
        : serviceType == 'hours12'
            ? 'وردية (12 ساعة)'
            : 'خدمة تمريض';

    final message = '''
*شركة إيليت جراند للتمريض المنزلي والرعاية الصحية 🏥*
━━━━━━━━━━━━━━━━━━━
*تكليف وردية عمل جديدة 📋*

الزميل/ة العزيز/ة: *$nurseName*
تحية طيبة، تم إسناد الحالة التالية لحضرتك:

• *اسم الحالة / العميل:* $clientName
• *العنوان بالتفصيل:* $address
• *نظام الوردية:* $shiftType
• *تاريخ بدء العمل:* $startFormatted
• *يومية التمريض المعتمدة:* ${nursePrice.toStringAsFixed(0)} ج.م
${healthCondition != null && healthCondition.isNotEmpty ? '• *التشخيص والحالة الصحية:* $healthCondition\n' : ''}${notes != null && notes.isNotEmpty ? '• *تعليمات وملاحظات:* $notes\n' : ''}━━━━━━━━━━━━━━━━━━━
*تنبيه هام:*
1. برجاء تسجيل الحضور من التطبيق فور الوصول لمقر الحالة.
2. الالتزام بالزي الطبي والتعليمات السريرية للشركة.

مع تمنياتنا بالتوفيق والتميز دائماً ✨
_إدارة التشغيل والمتابعة - إيليت جراند_
''';

    openChat(context: context, phone: phone, message: message.trim());
  }

  /// 4. إرسال كشف حساب مالي للممرض (المستحقات والسلف)
  static void shareCaregiverStatement({
    required BuildContext context,
    required String phone,
    required String nurseName,
    required int daysCount,
    required double totalEarned,
    required double totalAdvances,
    required double netDue,
  }) {
    final message = '''
*شركة إيليت جراند للتمريض المنزلي 🏥*
━━━━━━━━━━━━━━━━━━━
*كشف حساب مستحقات مقدم الخدمة 💰*

الزميل/ة: *$nurseName*
• *عدد الأيام المنفذة:* $daysCount يوم
• *إجمالي أجر العمل المستحق:* ${totalEarned.toStringAsFixed(0)} ج.م
• *إجمالي السلف والمنصرفات:* ${totalAdvances.toStringAsFixed(0)} ج.م
• *صافي المستحق للصرف:* ${netDue.toStringAsFixed(0)} ج.م
━━━━━━━━━━━━━━━━━━━
_إدارة الحسابات - شركة إيليت جراند_
''';

    openChat(context: context, phone: phone, message: message.trim());
  }

  /// 5. إرسال خطاب إخلاء المسؤولية الطبية والجنائية والتحذير القانوني للعميل عند إنهاء الخدمة
  static void shareLegalTerminationNotice({
    required BuildContext context,
    required String phone,
    required String clientName,
    String? patientName,
    String? companyName,
  }) {
    final company = companyName?.trim().isNotEmpty == true ? companyName! : 'شركة إيليت للتمريض المنزلي والرعاية الصحية';
    final message = '''
*إخطار رسمي وإخلاء مسؤولية طبية وقانونية 📄⚖️*
*صادر عن إدارة: $company*
━━━━━━━━━━━━━━━━━━━
السيد/ة المحترم/ة: *$clientName*
تحية طيبة وبعد،،
بناءً على طلبكم بإنهاء الخدمة التمريضية للمريض: *${patientName ?? clientName}*.

⚠️ *تنويه وإخلاء مسؤولية قانوني في غاية الأهمية:*
تُحيط إدارة الشركة سيادتكم علماً بأنه:
١. *يُحظر تماماً التعامل المباشر أو تشغيل أي ممرض/ة من أطقم الشركة بدون عقد رسمي عبر إدارة الشركة*.
٢. في حال استمرار أو تشغيل أي ممرض تابع لنا بشكل منفرد:
   • *تسقط الشركة تماماً وتتبرأ من أي مسؤولية طبية، جنائية، أو مدنية* عن صحة وسلامة الحالة ومسار العلاج.
   • لا تتحمل الشركة أي مسؤولية تجاه أي خطأ طبي، مضاعفات سريرية، أو وقائع فقد وسرقة لا قدر الله.
   • يُعتبر ذلك مخالفة صريحة لبنود التعاقد ولوائح العمل المنظمة لحقوق الشركة.

نسأل الله العظيم دوام الشفاء وتمام الصحة والعافية لمريضكم الكريم 🌸
_إدارة الشؤون القانونية والمتابعة - ${company}_
''';

    openChat(context: context, phone: phone, message: message.trim());
  }

  /// 6. إنذار إداري ومواجهة فورية للممرض عند رصده جغرافياً بجوار حالة ملغاة (رادار التسريب)
  static void shareNurseLeakageWarning({
    required BuildContext context,
    required String phone,
    required String nurseName,
    required String clientName,
    required int distanceMeters,
    String? companyName,
  }) {
    final company = companyName?.trim().isNotEmpty == true ? companyName! : 'شركة إيليت للتمريض المنزلي';
    final nowFormatted = ArabicDateFmt.dateTime.format(DateTime.now());

    final message = '''
*⚠️ إنذار إداري وتحذير قانوني عاجل ⚠️*
*صادر عن إدارة المتابعة والرقابة - $company*
━━━━━━━━━━━━━━━━━━━
الزميل/ة: *$nurseName*
بناءً على إحداثيات الرصد الجغرافي المسجلة بالنظام بتاريخ: *$nowFormatted*:

تم رصد تواجدك جغرافياً على مسافة قريبة جداً (*$distanceMeters متر*) من النطاق السكني للحالة: *$clientName* (والتي تم إنهاء خدمتها رسمياً بالشركة).

نُحيطك علماً بالآتي:
١. يُحظر حظراً باتاً التعامل أو تقديم أي خدمات تمريضية مباشرة لأي حالة تم التعرف عليها عن طريق الشركة.
٢. أي اتفاق فردي من وراء الشركة يُعرضك فوراً لتطبيق *الشرط الجزائي*، ومصادرة كافة المستحقات المالية، وحظر الكود الخاص بك وإدراجك بالقائمة السوداء لنقابة ومكاتب التمريض.
٣. يرجى توضيح موقفك كتابياً لإدارة العمليات فور استلام هذه الرسالة.

_إدارة المتابعة القانونية والرقابة الميدانية - ${company}_
''';

    openChat(context: context, phone: phone, message: message.trim());
  }

  /// فتح واتساب لرقم محدد أو لاختيار أي محادثة / جروب إدارة مباشرة عند ترك الرقم فارغاً
  static void shareMessage({
    required BuildContext context,
    String? phone,
    required String message,
  }) {
    _launchWhatsApp(context: context, phone: phone, message: message);
  }

  /// 7. بناء رسالة التقرير الإداري والمالي الشامل لإرسالها لطاقم الإدارة على واتساب
  static String buildManagementReportMessage(AppProvider provider) {
    final now = DateTime.now();
    final dateFmt = ArabicDateFmt.dateTime;
    final money = NumberFormat('#,##0');
    final todaySummary = provider.getFinancialSummaryForRange(
      startDate: now,
      endDate: now,
      periodType: 'daily',
      periodTitle: 'اليوم',
    );
    final monthStart = DateTime(now.year, now.month, 1);
    final monthSummary = provider.getFinancialSummaryForRange(
      startDate: monthStart,
      endDate: now,
      periodType: 'monthly',
      periodTitle: 'الشهر الحالي',
    );
    final cycle23 = provider.calculateCycle23Settlement(settlementDate: now);

    return '''
*🏥 تقرير الإدارة والموقف المالي الشامل*
*${provider.companyName}*
📅 التاريخ: ${dateFmt.format(now)}
━━━━━━━━━━━━━━━━━━━
*🏦 موقف الخزائن الآن:*
• إجمالي السيولة: *${money.format(provider.totalTreasuryBalance)} ج.م*
• البنك: ${money.format(provider.currentBankBalance)} ج.م | المحفظة: ${money.format(provider.currentWalletBalance)} ج.م | الكاش: ${money.format(provider.currentCashBalance)} ج.م
• أمانات مقدم العملاء: ${money.format(provider.totalClientAdvancesHeldByCompany)} ج.م
• مديونيات عند العملاء: ${money.format(provider.totalClientDebtsOwedToCompany)} ج.م
• مستحقات تمريض غير منصرفة: ${money.format(provider.totalUnpaidCaregiverDues)} ج.م
• الرصيد الافتتاحي المحجوز (36,000 − قرض ${money.format(provider.capitalLoanOutstanding)}): ${money.format(provider.effectiveCashReserveInTreasury)} ج.م
• صافي الأرباح النقدية المحققة بالخزينة: *${money.format(provider.totalDistributableTreasuryCash)} ج.م*
• أرباح مؤجلة عن أيام قادمة مدفوعة مقدم: ${money.format(provider.totalCompanyAdvanceMarginHeld)} ج.م
• إجمالي الأرباح التراكمية (نقدي + حقوق بالخارج): *${money.format(provider.totalCumulativeEquityProfit)} ج.م*

*📈 ملخص الأرباح والتشغيل:*
• الحالات النشطة حالياً: ${provider.activeClients.length} حالة | إجمالي الكوادر: ${provider.caregivers.length}
• صافي ربح اليوم (${todaySummary.shiftsCount} وردية): *${money.format(todaySummary.netProfit)} ج.م*
• صافي ربح الشهر الحالي: *${money.format(monthSummary.netProfit)} ج.م*
• إجمالي صافي الربح التشغيلي التراكمي: *${money.format(provider.netAccruedProfit)} ج.م*

*🤝 معاينة أنصبة الشركاء (دورة 23):*
• أ/ وهدان: ${money.format((cycle23['wahdanNet'] as num?)?.toDouble() ?? 0)} ج.م
• أ/ شيماء: ${money.format((cycle23['shimaaNet'] as num?)?.toDouble() ?? 0)} ج.م
• أ/ زيزو: ${money.format((cycle23['zezoNet'] as num?)?.toDouble() ?? 0)} ج.م
━━━━━━━━━━━━━━━━━━━
_صدر آلياً من نظام ${provider.companyName} — يمكن حفظ النسخة الكاملة PDF من زر الطباعة._
''';
  }

  /// 8. بناء رسالة ملخص التقفيل الأسبوعي / الشهري لإرسالها لطاقم الإدارة
  static String buildSettlementReportMessage(AppProvider provider, WeeklyMonthlySettlementReport report) {
    final dateFmt = ArabicDateFmt.date;
    final money = NumberFormat('#,##0');
    final topNurses = report.caregivers.take(15).map((c) {
      final remLabel = c.allTimeRemaining > 0.01
          ? 'له طرفنا: ${money.format(c.allTimeRemaining)} ج'
          : (c.allTimeRemaining < -0.01 ? 'عليه سلف: ${money.format(c.allTimeRemaining.abs())} ج' : 'حسابه خالص (0 ج)');
      return '• ${c.nurseName} (${c.shiftsCount} يوم): أجر شغله ${money.format(c.totalEarned)} ج | سلف ${money.format(c.advances)} ج | *$remLabel*';
    }).join('\n');

    return '''
*📊 ${report.title}*
*${provider.companyName}*
📅 الفترة: ${dateFmt.format(report.startDate)} ← ${dateFmt.format(report.endDate)}
━━━━━━━━━━━━━━━━━━━
• مستحق العملاء بالفترة: *${money.format(report.totalClientAccruedCost)} ج.م*
• المحصل من العملاء: *${money.format(report.totalClientCollected)} ج.م*
• إجمالي مستحقات التمريض: *${money.format(report.totalCaregiverEarned)} ج.م*
• صافي المطلوب صرفه للتمريض: *${money.format(report.totalCaregiverNetPayable)} ج.م*

*👩‍⚕️ ملخص حسابات مقدمي الخدمة:*
${topNurses.isEmpty ? 'لا توجد حركات تمريض خلال هذه الفترة' : topNurses}
━━━━━━━━━━━━━━━━━━━
_إدارة الحسابات — ${provider.companyName}_
''';
  }

  /// 9. إرسال كشف حساب تفصيلي لمقدم خدمة محدد على الواتساب الخاص به (شامل تفاصيل الأيام والأجور والسلف)
  static void shareDetailedCaregiverStatement({
    required BuildContext context,
    required AppProvider provider,
    required String nurseName,
    String? overridePhone,
  }) {
    final cg = provider.findCaregiverByName(nurseName);
    final phone = (overridePhone != null && overridePhone.trim().isNotEmpty)
        ? overridePhone.trim()
        : (cg?.phone.trim() ?? '');
    final shifts = provider.getNurseShifts(nurseName);
    final earned = provider.getNurseTotalEarned(nurseName);
    final adv = provider.getNurseTotalAdvances(nurseName);
    final pay = provider.getNurseTotalPayouts(nurseName);
    final rem = provider.getNurseRemainingBalance(nurseName);
    final money = NumberFormat('#,##0');
    final dateFmt = ArabicDateFmt.date;

    final shiftsBreakdown = shifts.take(15).map((s) {
      return '• ${dateFmt.format(s.date)} — ${s.clientName} (${money.format(s.nursePrice)} ج.م)';
    }).join('\n');
    final extraShiftsNote = shifts.length > 15 ? '\n... وعدد ${shifts.length - 15} أيام إضافية' : '';

    final remText = rem > 0
        ? '*صافي المستحق لك طرف الشركة: ${money.format(rem)} ج.م* ✅'
        : (rem < 0
            ? '*رصيد سلف متبقي عليك للشركة: ${money.format(rem.abs())} ج.م* ⚠️'
            : '*الحساب خالص بالكامل (0 ج.م)* ✅');

    final openingLine = (cg != null && cg.openingBalance != 0)
        ? (cg.openingBalance > 0
            ? '• رصيد سابق مستحق لك: ${money.format(cg.openingBalance)} ج.م\n'
            : '• رصيد سلف سابقة عليك: ${money.format(cg.openingBalance.abs())} ج.م\n')
        : '';

    final message = '''
*🏥 ${provider.companyName}*
━━━━━━━━━━━━━━━━━━━
*📋 كشف حساب مقدم الخدمة التفصيلي*
الزميل/ة: *$nurseName* ${cg?.code.isNotEmpty == true ? '(${cg!.code})' : ''}
📅 بتاريخ: ${dateFmt.format(DateTime.now())}

*📊 ملخص الحساب:*
• عدد الأيام المنفذة: *${shifts.length} يوم*
$openingLine• إجمالي المستحق: *${money.format(earned)} ج.م*
• إجمالي السلف المخصومة: ${money.format(adv)} ج.م
• ما تم صرفه لك: ${money.format(pay)} ج.م
• $remText

${shiftsBreakdown.isNotEmpty ? '*📅 تفاصيل الأيام الأخيرة:*\n$shiftsBreakdown$extraShiftsNote\n' : ''}━━━━━━━━━━━━━━━━━━━
برجاء المراجعة والتأكيد مع إدارة الحسابات 🌸
_${provider.companyName}_
''';

    shareMessage(context: context, phone: phone.isNotEmpty ? phone : null, message: message);
  }
}
