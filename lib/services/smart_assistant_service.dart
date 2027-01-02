import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/app_guide_data.dart';
import '../models/caregiver_model.dart';
import '../models/client_model.dart';
import '../providers/app_provider.dart';
import '../utils/arabic_date_format.dart';

/// نوع العملية التنفيذية المقترحة من المساعد الذكي (تُعرض للمعاينة والتأكيد قبل التنفيذ!)
enum AssistantActionType {
  swapCaregiver,
  adjustClientBalance,
  adjustCaregiverBalance,
  cancelServiceDayNoBalanceIncrease,
  recordClientPayment,
  recordNurseTransaction,
  updateCaregiverClassification,
  addClient,
}

/// خطوة تنفيذية واحدة قابلة للتنفيذ الآمن عبر AppProvider
class AssistantAction {
  final AssistantActionType type;
  final String title;
  final String summary;
  final bool affectsTreasury;
  final double treasuryDelta;
  final Map<String, dynamic> params;

  const AssistantAction({
    required this.type,
    required this.title,
    required this.summary,
    required this.affectsTreasury,
    this.treasuryDelta = 0.0,
    required this.params,
  });
}

/// جدول منظم يُعرض داخل شاشة المساعد الذكي ويمكن إرساله مباشرة على واتساب للإدارة
class AssistantTableData {
  final String title;
  final List<String> columns;
  final List<List<String>> rows;
  final String? footer;

  const AssistantTableData({
    required this.title,
    required this.columns,
    required this.rows,
    this.footer,
  });
}

/// رسالة داخل محادثة المساعد الذكي
class AssistantMessage {
  final String id;
  final bool isUser;
  final String text;
  final DateTime timestamp;
  final AssistantTableData? table;
  final String? mapUrl;
  final String? mapLabel;
  final List<AssistantAction> proposedActions;
  bool isExecuted;
  bool isCancelled;
  String? executionResult;

  AssistantMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.timestamp,
    this.table,
    this.mapUrl,
    this.mapLabel,
    this.proposedActions = const [],
    this.isExecuted = false,
    this.isCancelled = false,
    this.executionResult,
  });
}

class _DateRangeQuery {
  final String label;
  final DateTime start;
  final DateTime end;
  const _DateRangeQuery(this.label, this.start, this.end);
}

/// محرك المساعد الذكي الشامل لإيليت هوم كير (v89):
/// - يفهم كل الفترات الزمنية: اليوم / امبارح / هذا الأسبوع (دورة الخميس) / الأسبوع الماضي / هذا الشهر / الشهر الماضي / دورة يوم 23 / تاريخ محدد.
/// - يقرأ ويجيب عن كل العملاء، كل الكوادر الـ 284، الورديات، الإيرادات، المصروفات، منصرف وسلف التمريض، الشركاء، الرادار، طلبات المستحقات، وملخص اليوم.
/// - ينشئ جداول منظمة قابلة للإرسال الفوري على واتساب للإدارة (وهدان / زيزو / شيماء).
/// - ينفّذ تعديلات وإضافات بأمان كامل بعد معاينة واضحة وتأكيد المستخدم.
class SmartAssistantService {
  static const String _geminiKeyPref = 'eg_smart_assistant_gemini_key';
  static final NumberFormat _money = NumberFormat('#,##0', 'en_US');

  static Future<String> loadGeminiApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getString(_geminiKeyPref) ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  static Future<void> saveGeminiApiKey(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final clean = key.trim();
      if (clean.isEmpty) {
        await prefs.remove(_geminiKeyPref);
      } else {
        await prefs.setString(_geminiKeyPref, clean);
      }
    } catch (_) {}
  }

  static String _norm(String s) {
    return _toWesternDigits(s)
        .trim()
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
  }

  static String _toWesternDigits(String input) {
    const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    String out = input;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(ar[i], i.toString());
    }
    return out;
  }

  static String _fmtM(num v) => '${_money.format(v.round())} ج.م';

  static String formatReplyForWhatsApp(AssistantMessage msg) {
    final buf = StringBuffer();
    buf.writeln('🩺 إيليت هوم كير — تقرير المساعد الذكي');
    buf.writeln('━━━━━━━━━━━━━━━━━━━━');
    buf.writeln(msg.text);
    if (msg.table != null) {
      final t = msg.table!;
      buf.writeln('');
      buf.writeln('📊 ${t.title}:');
      for (int i = 0; i < t.rows.length; i++) {
        final r = t.rows[i];
        final parts = <String>[];
        for (int c = 0; c < r.length && c < t.columns.length; c++) {
          if (r[c].trim().isEmpty) continue;
          parts.add('${t.columns[c]}: ${r[c]}');
        }
        buf.writeln('${i + 1}) ${parts.join(' | ')}');
      }
      if (t.footer != null && t.footer!.trim().isNotEmpty) {
        buf.writeln('────────────────────');
        buf.writeln(t.footer!);
      }
    }
    return buf.toString().trim();
  }

  /// ملخص ما تعلّمه المساعد الذكي من البرنامج لحظياً
  static String buildKnowledgeDigest(AppProvider provider) {
    final activeClients = provider.clients.where((c) => c.status == 'active').length;
    final b49 = provider.totalDistributableTreasuryCash;
    final treasury = provider.totalTreasuryBalance;
    final unpaidNurses = provider.totalUnpaidCaregiverDues;
    final clientDebts = provider.totalClientDebtsOwedToCompany;
    return '🧠 أهلاً يا فندم! أنا متعلّم كل بيانات وقواعد إيليت هوم كير لحظياً:\n'
        '• الخزينة الفعلية: ${_fmtM(treasury)} (بنك: ${_fmtM(provider.currentBankBalance)} | محفظة: ${_fmtM(provider.currentWalletBalance)} | كاش: ${_fmtM(provider.currentCashBalance)})\n'
        '• الربح القابل للتوزيع (B49): ${_fmtM(b49)} | الربح التشغيلي: ${_fmtM(provider.netAccruedProfit)}\n'
        '• الحالات: $activeClients نشطة من ${provider.clients.length} | متأخرات العملاء: ${_fmtM(clientDebts)}\n'
        '• الكوادر والتمريض: ${provider.caregivers.length} كادر مسجل | مستحقات تمريض معلقة: ${_fmtM(unpaidNurses)}\n\n'
        'اسألني بصوتك (🎤) أو بالكتابة عن أي فترة (اليوم / هذا الأسبوع / هذا الشهر / دورة يوم 23)، أو عن أي عميل أو كادر من الـ ${provider.caregivers.length}، أو اطلب جدول وإرساله على واتساب، أو أمر تعديل مباشر وهعرضلك المعاينة قبل التنفيذ.';
  }

  /// استخراج الفترة الزمنية من أي سؤال عربي (اليوم / امبارح / الأسبوع / الشهر / دورة 23 / تاريخ معين)
  static _DateRangeQuery? _extractDateRange(String rawText) {
    final norm = _norm(rawText);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final endToday = DateTime(now.year, now.month, now.day, 23, 59, 59);

    // 1. دورة يوم 23 المالية (23 الشهر السابق ← 22 الشهر الحالي، أو 23 الحالي ← اليوم لو عدّينا 23)
    if (norm.contains('دوره 23') ||
        norm.contains('يوم 23') ||
        norm.contains('الدوره الماليه') ||
        norm.contains('الدوره الحاليه') ||
        norm.contains('دوره التقفيل') ||
        norm.contains('دوره الشهر')) {
      DateTime start;
      DateTime end;
      if (now.day >= 23) {
        start = DateTime(now.year, now.month, 23);
        end = endToday;
      } else {
        int prevM = now.month - 1;
        int prevY = now.year;
        if (prevM == 0) {
          prevM = 12;
          prevY -= 1;
        }
        start = DateTime(prevY, prevM, 23);
        end = endToday;
      }
      return _DateRangeQuery(
        'الدورة المالية (دورة يوم 23: ${ArabicDateFmt.date.format(start)} ← ${ArabicDateFmt.date.format(end)})',
        start,
        end,
      );
    }

    // 2. هذا الأسبوع / الأسبوع ده / دورة الخميس (آخر 7 أيام تشمل دورة الخميس الحالية!)
    if (norm.contains('هذا الاسبوع') ||
        norm.contains('الاسبوع ده') ||
        norm.contains('الاسبوع الحالي') ||
        norm.contains('خلال الاسبوع') ||
        norm.contains('في الاسبوع') ||
        norm.contains('دوره الخميس')) {
      // دورة الخميس: من الجمعة السابقة إلى الخميس (أو آخر 7 أيام حتى اليوم)
      // If today is Friday (weekday == 5), show the Thursday cycle that JUST closed yesterday (last Friday -> yesterday Thursday + today)!
      final start = today.subtract(const Duration(days: 7));
      return _DateRangeQuery(
        'هذا الأسبوع / دورة الخميس (${ArabicDateFmt.date.format(start)} ← ${ArabicDateFmt.date.format(today)})',
        start,
        endToday,
      );
    }

    // 3. الأسبوع الماضي / اللي فات
    if (norm.contains('الاسبوع الماضي') || norm.contains('الاسبوع اللي فات') || norm.contains('الاسبوع السابق')) {
      final end = today.subtract(const Duration(days: 7));
      final start = end.subtract(const Duration(days: 6));
      return _DateRangeQuery(
        'الأسبوع الماضي (${ArabicDateFmt.date.format(start)} ← ${ArabicDateFmt.date.format(end)})',
        start,
        DateTime(end.year, end.month, end.day, 23, 59, 59),
      );
    }

    // 4. هذا الشهر / الشهر ده
    if (norm.contains('هذا الشهر') || norm.contains('الشهر ده') || norm.contains('الشهر الحالي') || norm.contains('خلال الشهر')) {
      // لو النهاردة أول الشهر (يوم 1 أو 2) نعرض الشهر الحالي لو فيه حركات أو آخر 30 يوم لو المستخدم بيقصد الشهر الأخير
      final start = now.day <= 2 ? today.subtract(const Duration(days: 30)) : DateTime(now.year, now.month, 1);
      final lbl = now.day <= 2
          ? 'آخر 30 يوم (${ArabicDateFmt.date.format(start)} ← ${ArabicDateFmt.date.format(today)})'
          : 'هذا الشهر (${ArabicDateFmt.date.format(start)} ← ${ArabicDateFmt.date.format(today)})';
      return _DateRangeQuery(lbl, start, endToday);
    }

    // 5. الشهر الماضي / اللي فات
    if (norm.contains('الشهر الماضي') || norm.contains('الشهر اللي فات') || norm.contains('الشهر السابق') || norm.contains('ديسمبر')) {
      int prevM = norm.contains('ديسمبر') ? 12 : now.month - 1;
      int prevY = now.year;
      if (prevM == 0) {
        prevM = 12;
        prevY -= 1;
      } else if (norm.contains('ديسمبر') && now.month == 1) {
        prevY = now.year - 1;
      }
      final start = DateTime(prevY, prevM, 1);
      final lastDay = DateTime(prevY, prevM + 1, 0, 23, 59, 59);
      return _DateRangeQuery(
        'شهر $prevM/$prevY (${ArabicDateFmt.date.format(start)} ← ${ArabicDateFmt.date.format(lastDay)})',
        start,
        lastDay,
      );
    }

    // 6. أول امبارح / امبارح / اليوم
    if (norm.contains('اول امبارح') || norm.contains('اول امس')) {
      final d = today.subtract(const Duration(days: 2));
      return _DateRangeQuery('أول أمس (${ArabicDateFmt.date.format(d)})', d, DateTime(d.year, d.month, d.day, 23, 59, 59));
    }
    if (norm.contains('امبارح') || norm.contains('امس')) {
      final d = today.subtract(const Duration(days: 1));
      return _DateRangeQuery('أمس (${ArabicDateFmt.date.format(d)})', d, DateTime(d.year, d.month, d.day, 23, 59, 59));
    }
    if (norm.contains('النهارده') || norm.contains('اليوم')) {
      return _DateRangeQuery('اليوم (${ArabicDateFmt.date.format(today)})', today, endToday);
    }

    // 7. تاريخ صريح في الجملة
    final singleDate = _extractDate(rawText);
    if (singleDate != null) {
      return _DateRangeQuery(
        'تاريخ ${ArabicDateFmt.date.format(singleDate)}',
        singleDate,
        DateTime(singleDate.year, singleDate.month, singleDate.day, 23, 59, 59),
      );
    }

    return null;
  }

  static bool _inRange(DateTime dt, _DateRangeQuery? range) {
    if (range == null) return true;
    final local = dt.toLocal();
    return !local.isBefore(range.start) && !local.isAfter(range.end);
  }

  static DateTime? _extractDate(String rawText) {
    final text = _toWesternDigits(rawText);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (text.contains('اول امبارح') || text.contains('أول امبارح') || text.contains('أول أمس')) {
      return today.subtract(const Duration(days: 2));
    }
    if (text.contains('امبارح') || text.contains('أمس') || text.contains('امس')) {
      return today.subtract(const Duration(days: 1));
    }
    if (text.contains('النهارده') || text.contains('النهاردة') || text.contains('اليوم')) {
      return today;
    }

    final isoMatch = RegExp(r'(20\d{2})[/\-.](\d{1,2})[/\-.](\d{1,2})').firstMatch(text);
    if (isoMatch != null) {
      final y = int.parse(isoMatch.group(1)!);
      final mo = int.parse(isoMatch.group(2)!);
      final d = int.parse(isoMatch.group(3)!);
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) return DateTime(y, mo, d);
    }

    final dmyMatch = RegExp(r'(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](20\d{2}))?').firstMatch(text);
    if (dmyMatch != null) {
      final d = int.parse(dmyMatch.group(1)!);
      final mo = int.parse(dmyMatch.group(2)!);
      int y = dmyMatch.group(3) != null ? int.parse(dmyMatch.group(3)!) : now.year;
      if (dmyMatch.group(3) == null) {
        if (mo == 12 && now.month == 1) y = now.year - 1;
        if (mo == 1 && now.month == 12) y = now.year + 1;
      }
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) return DateTime(y, mo, d);
    }

    final dayOnlyMatch = RegExp(r'(?:من\s+)?يوم\s+(\d{1,2})(?!\d)').firstMatch(text);
    if (dayOnlyMatch != null) {
      final d = int.parse(dayOnlyMatch.group(1)!);
      if (d >= 1 && d <= 31 && d != 23) {
        int y = now.year;
        int mo = now.month;
        if (d > now.day + 3) {
          mo -= 1;
          if (mo == 0) {
            mo = 12;
            y -= 1;
          }
        }
        return DateTime(y, mo, d);
      }
    }

    return null;
  }

  static double? _extractNumberNear(String text, List<RegExp> patterns) {
    final clean = _toWesternDigits(text).replaceAll(',', '');
    for (final p in patterns) {
      final m = p.firstMatch(clean);
      if (m != null && m.groupCount >= 1) {
        final v = double.tryParse(m.group(1)!);
        if (v != null) return v;
      }
    }
    return null;
  }

  /// كلمات استفهام وحروف جر شائعة لا يجوز مطابقتها كاسم فردي إلا بسياق صريح (مثل "ايه" ↔ "آية" أو "علي" ↔ "على")
  static const Set<String> _ambiguousFirstWords = {
    'ايه',
    'علي',
    'مني',
    'عمر',
    'عمل',
    'يوم',
    'شهر',
    'اسبوع',
    'حاله',
    'عميل',
    'كادر',
    'طيب',
    'تمام',
    'خلاص',
    'فين',
    'مين',
    'كام',
    'كامل',
    'شامل',
    'صافي',
    'جديد',
    'حالي',
    'نشط',
    'ناشط',
    'عام',
    'خاص',
    'سريع',
    'عادي',
    'توزيع',
    'ورديه',
    'حساب',
    'سلفه',
  };

  static bool _canMatchSingleWordName(String rawText, String normText, String word) {
    if (!_ambiguousFirstWords.contains(word)) return true;
    if (word == 'ايه' && (rawText.contains('آية') || rawText.contains('آيه') || rawText.contains('أية'))) {
      return true;
    }
    final personCue = RegExp(
      '(حساب|ملف|بيانات|معلومات|كادر|الممرضه|الممرض|ممرضه|ممرض|مقدم الخدمه|سلفه|سلف|مستحقات|موقف|اسمها|اسمه|عميل|العميل|عند|للممرضه|للممرض)\\s+${RegExp.escape(word)}(\\s|\$)',
    );
    return personCue.hasMatch(normText);
  }

  /// إجابة فورية من دليل الاستخدام الشامل (تعمل حتى بدون إنترنت أو مفتاح Gemini)
  static AssistantMessage? _tryAnswerFromAppGuide(String normText) {
    final wantsGuide = normText.contains('دليل الاستخدام') ||
        normText.contains('علمني') ||
        normText.contains('ازاي ') ||
        normText.startsWith('ازاي') ||
        normText.contains('كيف ') ||
        normText.startsWith('كيف') ||
        normText.contains('طريقه عمل') ||
        normText.contains('فين زر') ||
        normText.contains('منين اعمل') ||
        normText.contains('منين اعدل') ||
        normText.contains('اشرحلي');
    if (!wantsGuide) return null;

    final queryWords = normText
        .split(' ')
        .where((w) => w.length >= 3 && !const {'ازاي', 'كيف', 'اعمل', 'عمل', 'طريقه', 'علمني', 'عايز', 'اعرف', 'فين', 'منين', 'علي', 'في', 'من', 'عن', 'البرنامج', 'النظام'}.contains(w))
        .toList();
    if (queryWords.isEmpty) return null;

    AppGuideTopic? bestTopic;
    int bestScore = 0;
    for (final topic in AppGuideData.topics) {
      final haystack = _norm(
        '${topic.title} ${topic.subtitle} ${topic.steps.map((s) => '${s.buttonName} ${s.text}').join(' ')} ${topic.editWays.join(' ')}',
      );
      int score = 0;
      for (final w in queryWords) {
        if (haystack.contains(w)) score++;
      }
      if (score > bestScore) {
        bestScore = score;
        bestTopic = topic;
      }
    }

    if (bestTopic == null || bestScore == 0) return null;
    final buf = StringBuffer();
    buf.writeln('${bestTopic.iconEmoji} ${bestTopic.title}:');
    for (int i = 0; i < bestTopic.steps.length; i++) {
      final s = bestTopic.steps[i];
      buf.writeln('${i + 1}. «${s.buttonName}»: ${s.text}');
    }
    if (bestTopic.editWays.isNotEmpty) {
      buf.writeln('\n🛠️ طرق التعديل والتغيير:');
      for (final e in bestTopic.editWays) {
        buf.writeln('• $e');
      }
    }
    return AssistantMessage(
      id: 'guide_${DateTime.now().microsecondsSinceEpoch}',
      isUser: false,
      text: buf.toString().trim(),
      timestamp: DateTime.now(),
    );
  }

  static ClientModel? _findMentionedClient(AppProvider provider, String rawText) {
    final normText = _norm(rawText);
    ClientModel? best;
    int bestLen = 0;
    for (final c in provider.clients) {
      final cn = _norm(c.name);
      if (cn.length < 3) continue;
      if (!cn.contains(' ') && !_canMatchSingleWordName(rawText, normText, cn)) continue;
      if (RegExp('(^|\\s|ل|ب|عن|عند)${RegExp.escape(cn)}(\\s|\$)').hasMatch(normText) && cn.length > bestLen) {
        best = c;
        bestLen = cn.length;
      }
    }
    if (best != null) return best;
    for (final c in provider.clients) {
      final first = _norm(c.name).split(' ').first;
      if (first.length >= 4 &&
          _canMatchSingleWordName(rawText, normText, first) &&
          RegExp('(^|\\s|ل|ب|عن|عند)${RegExp.escape(first)}(\\s|\$)').hasMatch(normText)) {
        final sameFirst = provider.clients.where((x) => _norm(x.name).split(' ').first == first).length;
        if (sameFirst == 1) return c;
      }
    }
    return null;
  }

  /// مطابقة أي كادر من الـ 284 كادر (بالاسم الكامل، اسم ثنائي، الكود، الهاتف، الرقم القومي، أو الاسم الأول)
  static CaregiverModel? _findMentionedCaregiverFull(AppProvider provider, String rawText, {ClientModel? excludeClient}) {
    final normText = _norm(rawText);
    final excludeNorm = excludeClient != null ? _norm(excludeClient.name) : '';
    final digitsOnly = _toWesternDigits(rawText).replaceAll(RegExp(r'[^0-9]'), '');

    // 1. Code match (CG-083 / BL-012 / BO-001)
    final codeMatch = RegExp(r'\b(cg-\d+|bl-\d+|bo-\d+)\b', caseSensitive: false).firstMatch(rawText);
    if (codeMatch != null) {
      final code = codeMatch.group(1)!.toLowerCase();
      final byCode = provider.caregivers.where((c) => c.code.toLowerCase() == code).firstOrNull;
      if (byCode != null) return byCode;
    }

    // 2. Phone or National ID match
    if (digitsOnly.length >= 10) {
      for (final c in provider.caregivers) {
        final cp = _toWesternDigits(c.phone).replaceAll(RegExp(r'[^0-9]'), '');
        final cnid = _toWesternDigits(c.nationalId).replaceAll(RegExp(r'[^0-9]'), '');
        if ((cp.length >= 10 && digitsOnly.contains(cp)) || (cnid.length >= 12 && digitsOnly.contains(cnid))) {
          return c;
        }
      }
    }

    // 3. Longest full name match across ALL 284 caregivers
    final sorted = List<CaregiverModel>.from(provider.caregivers)
      ..sort((a, b) => b.name.length.compareTo(a.name.length));
    for (final c in sorted) {
      final nn = _norm(c.name);
      if (nn.length < 3 || nn == excludeNorm) continue;
      if (!nn.contains(' ') && !_canMatchSingleWordName(rawText, normText, nn)) continue;
      if (RegExp('(^|\\s|ل|ب|عن|عند)${RegExp.escape(nn)}(\\s|\$)').hasMatch(normText)) return c;
    }

    // 4. First + second name match across ALL 284 caregivers
    for (final c in sorted) {
      final parts = _norm(c.name).split(' ').where((w) => w.isNotEmpty).toList();
      if (parts.length >= 2) {
        final two = '${parts[0]} ${parts[1]}';
        if (two.length >= 5 && two != excludeNorm && normText.contains(two)) {
          return c;
        }
      }
    }

    // 5. Unique first-name match across ALL caregivers (preferring those who worked with us!)
    final matchedFirst = <CaregiverModel>[];
    for (final c in sorted) {
      final first = _norm(c.name).split(' ').first;
      if (first.length < 3 || first == excludeNorm) continue;
      if (!_canMatchSingleWordName(rawText, normText, first)) continue;
      if (RegExp('(^|\\s|ل|ب|عن|عند)${RegExp.escape(first)}(\\s|\$)').hasMatch(normText)) {
        matchedFirst.add(c);
      }
    }
    if (matchedFirst.length == 1) return matchedFirst.first;
    if (matchedFirst.length > 1) {
      final active = matchedFirst.where((c) => provider.getCaregiverCurrentCase(c.name) != null || provider.getNurseElapsedShifts(c.name).isNotEmpty).toList();
      if (active.length == 1) return active.first;
    }
    return null;
  }

  static String? _findMentionedNurse(AppProvider provider, String rawText, {ClientModel? excludeClient}) {
    final cg = _findMentionedCaregiverFull(provider, rawText, excludeClient: excludeClient);
    if (cg != null) return cg.name;

    final normText = _norm(rawText);
    final excludeNorm = excludeClient != null ? _norm(excludeClient.name) : '';
    final sortedNames = List<String>.from(provider.allNurseNames)..sort((a, b) => b.length.compareTo(a.length));
    for (final n in sortedNames) {
      final nn = _norm(n);
      if (nn.length < 3 || nn == excludeNorm) continue;
      if (!nn.contains(' ') && !_canMatchSingleWordName(rawText, normText, nn)) continue;
      if (RegExp('(^|\\s|ل|ب|عن|عند)${RegExp.escape(nn)}(\\s|\$)').hasMatch(normText)) {
        return provider.getCanonicalNurseName(n);
      }
    }
    for (final n in sortedNames) {
      final first = _norm(n).split(' ').first;
      if (first.length < 3 || first == excludeNorm) continue;
      if (!_canMatchSingleWordName(rawText, normText, first)) continue;
      if (RegExp('(^|\\s|ل|ب|عن|عند)${RegExp.escape(first)}(\\s|\$)').hasMatch(normText)) {
        return provider.getCanonicalNurseName(n);
      }
    }
    return null;
  }

  /// فحص شامل للنظام كله
  static AssistantMessage buildFullSystemAudit(AppProvider provider) {
    final now = DateTime.now();
    final buf = StringBuffer();
    buf.writeln('🔍 تقرير المراجعة الشاملة للبرنامج (لحظياً):');
    buf.writeln('• رصيد الخزائن الفعلي: ${_fmtM(provider.totalTreasuryBalance)}');
    buf.writeln('• الاحتياطي النقدي المحجوز: ${_fmtM(provider.effectiveCashReserveInTreasury)} (36,000 − قروض الشركاء ${_fmtM(provider.capitalLoanOutstanding)})');
    buf.writeln('• الربح القابل للتوزيع (B49): ${_fmtM(provider.totalDistributableTreasuryCash)}');
    buf.writeln('• صافي الربح التشغيلي التراكمي: ${_fmtM(provider.netAccruedProfit)}');
    buf.writeln('• متأخرات العملاء: ${_fmtM(provider.totalClientDebtsOwedToCompany)} | مستحقات تمريض معلقة: ${_fmtM(provider.totalUnpaidCaregiverDues)}');

    final rows = <List<String>>[];
    for (final c in provider.clients) {
      final bal = provider.getClientBalance(c);
      if (bal < -0.5) {
        rows.add(['مديونية عميل', c.name, _fmtM(bal.abs()), 'الممرض: ${c.nurseAssigned ?? '—'}']);
      }
    }
    for (final name in provider.allNurseNames) {
      final rem = provider.getNurseElapsedRemainingBalance(name);
      if (rem > 0.5) {
        rows.add(['مستحق تمريض', name, _fmtM(rem), 'له طرف الشركة']);
      } else if (rem < -0.5) {
        rows.add(['سلفة زائدة ⚠️', name, _fmtM(rem.abs()), 'رصيد سالب للمراجعة']);
      }
      final ip = provider.getNurseInProgress24hAmount(name);
      if (ip > 0) {
        rows.add(['وردية جارية 24س ⏳', name, _fmtM(ip), 'لم تكمل 24 ساعة بعد']);
      }
    }
    if (provider.uncodedNurseNames.isNotEmpty) {
      rows.add(['بدون تكويد 📝', '${provider.uncodedNurseNames.length} كادر', '—', provider.uncodedNurseNames.join('، ')]);
    }
    if (provider.activeLeakageAlertsCount > 0) {
      rows.add(['رادار التسريب 🚨', '${provider.activeLeakageAlertsCount} إنذار نشط', '—', 'يحتاج مراجعة فورية']);
    }

    return AssistantMessage(
      id: 'audit_${now.microsecondsSinceEpoch}',
      isUser: false,
      text: buf.toString().trim(),
      timestamp: now,
      table: AssistantTableData(
        title: 'ملخص النقاط المالية والتنبيهات الفورية (${rows.length} بند)',
        columns: const ['النوع', 'الاسم', 'المبلغ', 'التوضيح'],
        rows: rows,
        footer: 'الخزينة: ${_fmtM(provider.totalTreasuryBalance)} | القابل للتوزيع B49: ${_fmtM(provider.totalDistributableTreasuryCash)}',
      ),
    );
  }

  static Future<String?> _reverseGeocodeArabic(double lat, double lng) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lng&zoom=16&accept-language=ar',
      );
      final resp = await http.get(uri, headers: {'Accept': 'application/json'}).timeout(const Duration(seconds: 3));
      if (resp.statusCode != 200) return null;
      final map = jsonDecode(resp.body) as Map<String, dynamic>;
      final addr = map['address'];
      if (addr is Map<String, dynamic>) {
        final parts = <String>[
          if ((addr['road'] ?? '').toString().trim().isNotEmpty) addr['road'].toString().trim(),
          if ((addr['suburb'] ?? addr['neighbourhood'] ?? addr['quarter'] ?? '').toString().trim().isNotEmpty)
            (addr['suburb'] ?? addr['neighbourhood'] ?? addr['quarter']).toString().trim(),
          if ((addr['city'] ?? addr['town'] ?? addr['state'] ?? '').toString().trim().isNotEmpty)
            (addr['city'] ?? addr['town'] ?? addr['state']).toString().trim(),
        ];
        if (parts.isNotEmpty) return parts.join('، ');
      }
      final disp = (map['display_name'] ?? '').toString().trim();
      if (disp.isNotEmpty) return disp.split('،').take(3).join('،');
    } catch (_) {}
    return null;
  }

  static String _arabicizeAmPm(String s) {
    return s.replaceAll('AM', 'ص').replaceAll('PM', 'م').replaceAll('am', 'ص').replaceAll('pm', 'م');
  }

  /// بناء بطاقة تعريف كاملة لأي كادر من الـ 284 كادر (شامل الموقع الجغرافي بالعربي وزر خرائط جوجل)
  static Future<AssistantMessage> _buildCaregiverProfileReply(AppProvider provider, CaregiverModel? cg, String nurseName) async {
    final now = DateTime.now();
    final canonical = provider.getCanonicalNurseName(nurseName);
    final effCg = cg != null ? provider.getEffectiveCaregiver(cg) : null;
    final shifts = provider.getNurseElapsedShifts(canonical);
    final earned = provider.getNurseElapsedEarned(canonical);
    final advances = provider.getNurseTotalAdvances(canonical);
    final payouts = provider.getNurseTotalPayouts(canonical);
    final rem = provider.getNurseElapsedRemainingBalance(canonical);
    final inProg = provider.getNurseInProgress24hAmount(canonical);
    final activeCase = provider.getCaregiverCurrentCase(canonical);

    final workedClients = <String>{
      if (activeCase != null && activeCase.trim().isNotEmpty) activeCase.trim(),
      if (effCg != null) ...effCg.pastClients.where((e) => e.trim().isNotEmpty).map((e) => e.trim()),
      ...shifts.map((s) => s.clientName.trim()).where((e) => e.isNotEmpty),
    }.toList();

    String statusLabel = 'مرشح ومتاح ✓';
    if (effCg != null) {
      if (effCg.isBlocked || effCg.isBlockedOffice) {
        final br = effCg.blockReason ?? '';
        statusLabel = 'محظور ⛔ (${br.isNotEmpty ? br : 'القائمة السوداء'})';
      } else if (effCg.isNotRecommended) {
        final nr = effCg.notRecommendedReason ?? '';
        statusLabel = 'غير مرشح ⚠️ (${nr.isNotEmpty ? nr : 'بدون سبب'})';
      } else if (activeCase != null) {
        statusLabel = 'يعمل حالياً عند: $activeCase 🟢';
      }
    }

    String? mapUrl;
    String? mapLabel;
    String? placeNameAr;
    if (effCg != null && (effCg.hasLocation || effCg.hasLoginLocation)) {
      final lat = effCg.hasLocation ? effCg.lastLatitude! : effCg.lastLoginLatitude!;
      final lng = effCg.hasLocation ? effCg.lastLongitude! : effCg.lastLoginLongitude!;
      mapUrl = 'https://www.google.com/maps?q=$lat,$lng';
      mapLabel = effCg.isOnline ? '📍 موقع مقدم الخدمة الآن (خرائط جوجل)' : '📍 آخر موقع لمقدم الخدمة (خرائط جوجل)';
      placeNameAr = await _reverseGeocodeArabic(lat, lng);
    }

    final buf = StringBuffer();
    buf.writeln('🩺 ملف الكادر الكامل: $canonical${effCg != null && effCg.code.isNotEmpty ? ' (${effCg.code})' : ''}');
    if (effCg != null) {
      buf.writeln('• الحالة: $statusLabel');
      buf.writeln('• النوع: ${effCg.isMale ? 'شاب' : 'بنت'} | المؤهل: ${effCg.qualification.isNotEmpty ? effCg.qualification : '—'} | الشيفت: ${effCg.shiftPreferenceArabic} | ${effCg.isSmoker ? 'مدخن 🚬' : 'غير مدخن ✓'}');
      buf.writeln('• الهاتف: ${effCg.phone.isNotEmpty ? effCg.phone : 'غير مسجل'} | الرقم القومي: ${effCg.nationalId.isNotEmpty ? effCg.nationalId : 'غير مسجل'}');
      if (effCg.address.isNotEmpty) buf.writeln('• العنوان: ${effCg.address}');
      if (effCg.hasLocation || effCg.hasLoginLocation) {
        final locAt = effCg.lastLocationUpdate ?? effCg.lastLoginAt;
        final acc = effCg.lastLocationAccuracy ?? effCg.lastLoginAccuracy;
        buf.writeln(
          '• ${effCg.isOnline ? "🟢 الموقع الآن (أونلاين)" : "📍 آخر موقع GPS"}: ${placeNameAr != null ? "$placeNameAr — " : ""}${locAt != null ? ArabicDateFmt.dateTime.format(locAt) : 'مسجل'}${acc != null ? ' (±${acc.round()}م)' : ''}',
        );
      }
      if ((effCg.notes ?? '').isNotEmpty) buf.writeln('• الملاحظات: ${effCg.notes}');
    }
    buf.writeln('• العملاء الذين عمل معهم: ${workedClients.isNotEmpty ? workedClients.join('، ') : 'لم يعمل على حالات مسجلة بعد'}');
    buf.writeln('• الموقف المالي: ${shifts.length} وردية مكتملة | المستحق: ${_fmtM(earned)} | السلف: ${_fmtM(advances)} | المنصرف: ${_fmtM(payouts)} | صافي المتبقي: ${_fmtM(rem)}');
    if (inProg > 0) {
      buf.writeln('• ⏳ وردية 24 ساعة جارية حالياً: ${_fmtM(inProg)} (تُضاف تلقائياً بعد تمام 24 ساعة)');
    }

    final txs = provider.getNurseTransactions(canonical);
    AssistantTableData? table;
    if (shifts.isNotEmpty || txs.isNotEmpty) {
      final rows = <List<String>>[];
      for (final s in shifts.take(10)) {
        rows.add([
          ArabicDateFmt.date.format(s.date),
          'وردية (${s.clientName})',
          '+${_fmtM(s.nursePrice)}',
          _arabicizeAmPm(s.timeRangeDisplay.isNotEmpty ? s.timeRangeDisplay : s.shiftTypeArabic),
        ]);
      }
      for (final t in txs.take(10)) {
        rows.add([ArabicDateFmt.date.format(t.date), t.type == 'advance' ? 'سلفة' : 'صرف مستحقات', '-${_fmtM(t.amount)}', t.clientName ?? t.notes]);
      }
      table = AssistantTableData(
        title: 'آخر الورديات والحركات المالية لـ $canonical',
        columns: const ['التاريخ', 'البيان', 'المبلغ', 'التفاصيل'],
        rows: rows,
        footer: 'صافي المتبقي الآن: ${_fmtM(rem)} (${rem > 0 ? 'له طرف الشركة' : (rem < 0 ? 'عليه سلف' : 'خالص ✓')})',
      );
    }

    return AssistantMessage(
      id: 'cg_${now.microsecondsSinceEpoch}',
      isUser: false,
      text: buf.toString().trim(),
      timestamp: now,
      table: table,
      mapUrl: mapUrl,
      mapLabel: mapLabel,
    );
  }

  /// تحليل رسالة المستخدم والرد الفوري على أي سؤال أو تجهيز خطة تعديل آمنة
  static Future<AssistantMessage> processMessage({
    required AppProvider provider,
    required String userText,
  }) async {
    final trimmed = userText.trim();
    final norm = _norm(trimmed);
    final now = DateTime.now();
    final msgId = 'msg_${now.microsecondsSinceEpoch}';

    // Load optional Gemini API key (used smartly for open-ended / how-to / analytical queries
    // AFTER our exact local structured-table & edit-action engine so tables & edits ALWAYS work!)
    final apiKey = await loadGeminiApiKey();

    final bool isHowToIntent = norm.contains('ازاي ') ||
        norm.startsWith('ازاي') ||
        norm.contains('كيف ') ||
        norm.startsWith('كيف') ||
        norm.contains('علمني') ||
        norm.contains('طريقه عمل') ||
        norm.contains('اشرحلي') ||
        norm.contains('منين اعمل') ||
        norm.contains('فين زر');

    if (isHowToIntent) {
      if (apiKey.isNotEmpty) {
        final geminiGuide = await _tryGeminiParse(provider, trimmed, apiKey);
        if (geminiGuide != null) return geminiGuide;
      }
      final localGuide = _tryAnswerFromAppGuide(norm);
      if (localGuide != null) return localGuide;
    }

    final range = _extractDateRange(trimmed);
    final client = _findMentionedClient(provider, trimmed);
    final cgFull = _findMentionedCaregiverFull(provider, trimmed, excludeClient: client);
    final nurse = cgFull?.name ?? _findMentionedNurse(provider, trimmed, excludeClient: client);

    final bool isEditIntent = norm.contains('عدل') ||
        norm.contains('صحح') ||
        norm.contains('بدل') ||
        norm.contains('تبديل') ||
        norm.contains('صفر حساب') ||
        norm.contains('تصفير') ||
        norm.contains('الغي يوم') ||
        norm.contains('احذف يوم') ||
        norm.contains('سجل تحصيل') ||
        norm.contains('سجل سلفه') ||
        norm.contains('سجل صرف') ||
        norm.contains('ضيف عميل') ||
        norm.contains('اضف عميل') ||
        norm.contains('خليها غير مرشح') ||
        norm.contains('خليها محظور') ||
        norm.contains('احظر') ||
        norm.contains('في خطا في حساب') ||
        norm.contains('المفروض');

    // =====================================================================
    // 1. FULL TIME-PERIOD & TABLE QUERIES (أسبوع / شهر / اليوم / دورة 23 / الكل!)
    // =====================================================================
    if (!isEditIntent) {
      // 1A. ما تم صرفه من مستحقات وسلف التمريض (اليوم / هذا الأسبوع / الشهر / دورة 23 / الكل)
      final asksNursePayouts = (norm.contains('صرف') || norm.contains('اتصرف') || norm.contains('منصرف') || norm.contains('سلف')) &&
          (norm.contains('تمريض') || norm.contains('مستحقات') || norm.contains('ممرض') || norm.contains('كادر') || norm.contains('كوادر')) &&
          !norm.contains('شركاء');
      if (asksNursePayouts) {
        final txs = provider.nurseTransactions
            .where((t) => t.amount > 0 && _inRange(t.date, range))
            .where((t) => nurse == null || provider.isNurseNameMatch(t.nurseName, nurse))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));

        double sumPayout = 0;
        double sumAdv = 0;
        final rows = <List<String>>[];
        for (final t in txs) {
          if (t.type == 'advance') {
            sumAdv += t.amount;
          } else {
            sumPayout += t.amount;
          }
          rows.add([
            ArabicDateFmt.date.format(t.date),
            provider.getCanonicalNurseName(t.nurseName),
            t.type == 'advance' ? 'سلفة' : 'صرف مستحقات',
            t.clientName ?? '—',
            _fmtM(t.amount),
          ]);
        }

        final periodLbl = range?.label ?? 'كل الفترات المسجلة';
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '💸 كشف ما تم صرفه للتمريض خلال $periodLbl:\n'
              '• عدد الحركات: ${txs.length} حركة\n'
              '• إجمالي صرف المستحقات: ${_fmtM(sumPayout)}\n'
              '• إجمالي السلف المنصرفة: ${_fmtM(sumAdv)}\n'
              '• الإجمالي الكلي المنصرف: ${_fmtM(sumPayout + sumAdv)}',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'منصرف وسلف التمريض — $periodLbl',
                  columns: const ['التاريخ', 'مقدم الخدمة', 'النوع', 'الحالة', 'المبلغ'],
                  rows: rows,
                  footer: 'صرف مستحقات: ${_fmtM(sumPayout)} | سلف: ${_fmtM(sumAdv)} | الإجمالي: ${_fmtM(sumPayout + sumAdv)}',
                ),
        );
      }

      // 1B. التحصيلات والإيرادات من العملاء (خلال فترة أو الكل)
      if (norm.contains('تحصيل') || norm.contains('ايراد') || norm.contains('دفعو') || norm.contains('اللي دخل') || norm.contains('مقبوضات')) {
        final pays = provider.payments
            .where((p) => _inRange(p.paymentDate, range))
            .where((p) => client == null || p.clientId == client.id)
            .toList()
          ..sort((a, b) => b.paymentDate.compareTo(a.paymentDate));
        final total = pays.fold<double>(0.0, (s, p) => s + p.amount);
        final rows = pays
            .map((p) => [
                  ArabicDateFmt.date.format(p.paymentDate),
                  p.clientName,
                  p.channelShortArabic,
                  p.receivedBy,
                  _fmtM(p.amount),
                ])
            .toList();
        final periodLbl = range?.label ?? 'كل الفترات المسجلة';
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '💰 كشف الإيرادات وتحصيلات العملاء خلال $periodLbl:\n'
              '• عدد الدفعات المحصّلة: ${pays.length} دفعة\n'
              '• إجمالي المحصّل: ${_fmtM(total)}',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'تحصيلات العملاء — $periodLbl',
                  columns: const ['التاريخ', 'العميل', 'القناة', 'المستلم', 'المبلغ'],
                  rows: rows,
                  footer: 'إجمالي التحصيلات: ${_fmtM(total)}',
                ),
        );
      }

      // 1C. المصروفات العامة والتشغيلية خلال أي فترة
      if (norm.contains('مصروف') || norm.contains('مصاريف')) {
        final exps = provider.expenses.where((e) => _inRange(e.expenseDate, range)).toList()
          ..sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
        double totalAll = 0;
        double totalOp = 0;
        final rows = <List<String>>[];
        for (final e in exps) {
          totalAll += e.amount;
          final isOp = !AppProvider.isNonOperatingExpenseCategory(e.category);
          if (isOp) totalOp += e.amount;
          if (!norm.contains('تشغيل') || isOp) {
            rows.add([
              ArabicDateFmt.date.format(e.expenseDate),
              e.title,
              e.categoryArabic,
              isOp ? 'تشغيلي' : 'تمريض/شركاء',
              _fmtM(e.amount),
            ]);
          }
        }
        final periodLbl = range?.label ?? 'كل الفترات المسجلة';
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '🧾 كشف المصروفات خلال $periodLbl:\n'
              '• المصروفات التشغيلية فقط (إعلانات/تحويلات/إداريات): ${_fmtM(totalOp)}\n'
              '• إجمالي كافة المنصرفات من الخزينة (شامل التمريض والشركاء): ${_fmtM(totalAll)}',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'سجل المصروفات — $periodLbl',
                  columns: const ['التاريخ', 'البيان', 'البند', 'التصنيف', 'المبلغ'],
                  rows: rows.take(40).toList(),
                  footer: 'التشغيلية فقط: ${_fmtM(totalOp)} | الإجمالي الكلي: ${_fmtM(totalAll)}',
                ),
        );
      }

      // 1D-0. جدول توزيع الورديات والحالات النشطة / الناشطة / الشغالة حالياً
      final asksShiftDistribution = norm.contains('توزيع الورديات') ||
          norm.contains('توزيع التمريض') ||
          norm.contains('توزيع الحالات') ||
          norm.contains('الحالات النشطه') ||
          norm.contains('الحالات الناشطه') ||
          norm.contains('حالات نشطه') ||
          norm.contains('حالات ناشطه') ||
          norm.contains('الحالات الشغاله') ||
          norm.contains('الحالات الحاليه') ||
          norm.contains('الحالات اللي شغاله') ||
          norm.contains('حالاتنا النشطه') ||
          (norm.contains('توزيع') && (norm.contains('ورديات') || norm.contains('عملاء') || norm.contains('ناشط') || norm.contains('نشط')));
      if (asksShiftDistribution) {
        final onlyActive = norm.contains('نشط') || norm.contains('ناشط') || norm.contains('حاليا') || !norm.contains('الكل');
        final list = provider.clients.where((c) => onlyActive ? c.status == 'active' : true).toList();
        double sumDailyClient = 0;
        double sumDailyNurse = 0;
        final rows = list.map((c) {
          final profit = c.dailyPrice - c.nurseDailyPrice;
          if (c.status == 'active') {
            sumDailyClient += c.dailyPrice;
            sumDailyNurse += c.nurseDailyPrice;
          }
          final shiftLbl = c.serviceType == 'hours24'
              ? 'إقامة 24س'
              : (c.serviceType == 'hours12' ? 'شيفت 12س' : c.serviceType);
          return <String>[
            c.name,
            c.nurseAssigned ?? 'غير معيّن',
            shiftLbl,
            '${c.dailyPrice.round()}/${c.nurseDailyPrice.round()}',
            _fmtM(profit),
            _fmtM(provider.getClientBalance(c)),
          ];
        }).toList();

        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '📋 جدول توزيع الورديات للعملاء ${onlyActive ? 'النشطين حالياً' : 'بالكامل'} (${list.length} حالة):\n'
              '• إجمالي تعاقدات اليوم: ${_fmtM(sumDailyClient)} | أجور التمريض اليومية: ${_fmtM(sumDailyNurse)}\n'
              '• صافي الربح اليومي المتوقع من الحالات النشطة: ${_fmtM(sumDailyClient - sumDailyNurse)}',
          timestamp: now,
          table: AssistantTableData(
            title: 'جدول توزيع الورديات (${list.length} حالة)',
            columns: const ['العميل', 'مقدم الخدمة', 'النظام', 'عميل/تمريض', 'ربح اليوم', 'الرصيد'],
            rows: rows,
            footer: '${list.length} حالة | صافي الربح اليومي: ${_fmtM(sumDailyClient - sumDailyNurse)}',
          ),
        );
      }

      // 1D. الورديات اليومية / الأسبوعية / الشهرية / دورة 23 وأرباحها
      if (norm.contains('ورديات') ||
          norm.contains('مين شغال') ||
          norm.contains('شغالين') ||
          norm.contains('ربح اليوم') ||
          norm.contains('الربح اليومي') ||
          norm.contains('ارباح الاسبوع') ||
          norm.contains('ارباح الشهر') ||
          norm.contains('ارباح الدوره')) {
        final effectiveRange = range ?? _DateRangeQuery('اليوم (${ArabicDateFmt.date.format(now)})', DateTime(now.year, now.month, now.day), DateTime(now.year, now.month, now.day, 23, 59, 59));
        final days = provider.allEffectiveServiceDays
            .where((d) => _inRange(d.date, effectiveRange))
            .where((d) => client == null || d.clientId == client.id)
            .where((d) => nurse == null || provider.isNurseNameMatch(d.nurseName, nurse))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));

        final sumClient = days.fold<double>(0.0, (s, d) => s + d.clientPrice);
        final sumNurse = days.fold<double>(0.0, (s, d) => s + d.nursePrice);
        final sumProfit = sumClient - sumNurse;
        final rows = days
            .take(50)
            .map((d) => [
                  ArabicDateFmt.date.format(d.date),
                  d.clientName,
                  provider.getCanonicalNurseName(d.nurseName),
                  _fmtM(d.clientPrice),
                  _fmtM(d.nursePrice),
                  _fmtM(d.companyDayProfit),
                ])
            .toList();

        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '📅 كشف الورديات والأرباح خلال ${effectiveRange.label}:\n'
              '• عدد الورديات الفعلية: ${days.length} وردية\n'
              '• إجمالي تعاقدات العملاء: ${_fmtM(sumClient)}\n'
              '• إجمالي أجور التمريض: ${_fmtM(sumNurse)}\n'
              '• صافي ربح الشركة من الفروق: ${_fmtM(sumProfit)}',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'جدول الورديات والأرباح — ${effectiveRange.label}',
                  columns: const ['التاريخ', 'العميل', 'مقدم الخدمة', 'العميل', 'التمريض', 'الربح'],
                  rows: rows,
                  footer: '${days.length} وردية | ربح الشركة: ${_fmtM(sumProfit)}',
                ),
        );
      }

      // 1E. جدول العملاء / المتأخرات / الأمانات المقدمة
      if ((norm.contains('جدول') && norm.contains('عملاء')) ||
          norm.contains('العملاء النشطين') ||
          norm.contains('العملاء الناشطين') ||
          norm.contains('العملاء النشطون') ||
          norm.contains('مين العملاء') ||
          norm.contains('متاخرات') ||
          norm.contains('مديونيات العملاء') ||
          norm.contains('رصيد مقدم') ||
          norm.contains('امانات العملاء')) {
        final onlyDebts = norm.contains('متاخر') || norm.contains('مديون');
        final onlyAdv = norm.contains('مقدم') || norm.contains('امانات');
        final wantActive = norm.contains('نشط') || norm.contains('ناشط');
        final list = provider.clients.where((c) {
          final b = provider.getClientBalance(c);
          if (onlyDebts) return b < -0.5;
          if (onlyAdv) return b > 0.5 && c.id != 'cli_quick_visit';
          return wantActive ? c.status == 'active' : true;
        }).toList();

        final rows = list.map((c) {
          final b = provider.getClientBalance(c);
          return [
            c.name,
            c.nurseAssigned ?? '—',
            '${c.dailyPrice.round()}/${c.nurseDailyPrice.round()}',
            '${provider.getClientServedDaysCount(c)} يوم',
            _fmtM(b),
            b < -0.5 ? 'عليه مديونية' : (b > 0.5 ? 'رصيد مقدم' : 'خالص ✓'),
          ];
        }).toList();

        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '👥 كشف العملاء (${list.length} عميل):\n'
              '• إجمالي متأخرات العملاء: ${_fmtM(provider.totalClientDebtsOwedToCompany)}\n'
              '• إجمالي أمانات العملاء المقدمة: ${_fmtM(provider.totalClientAdvancesHeldByCompany)}',
          timestamp: now,
          table: AssistantTableData(
            title: 'جدول العملاء والحالات (${list.length})',
            columns: const ['العميل', 'الممرض', 'عميل/تمريض', 'الأيام', 'الرصيد', 'الحالة'],
            rows: rows,
            footer: 'متأخرات: ${_fmtM(provider.totalClientDebtsOwedToCompany)} | أمانات: ${_fmtM(provider.totalClientAdvancesHeldByCompany)}',
          ),
        );
      }

      // 1F. جدول مستحقات التمريض المعلقة ("مين ليه فلوس" / "مستحقات التمريض")
      if (norm.contains('مين ليه فلوس') ||
          norm.contains('مستحقات التمريض') ||
          norm.contains('جدول التمريض') ||
          norm.contains('حسابات التمريض') ||
          norm.contains('المستحق للتمريض')) {
        final rows = <List<String>>[];
        double totalPos = 0;
        for (final name in provider.allNurseNames) {
          final rem = provider.getNurseElapsedRemainingBalance(name);
          final ip = provider.getNurseInProgress24hAmount(name);
          if (rem.abs() < 0.5 && ip == 0) continue;
          if (rem > 0) totalPos += rem;
          rows.add([
            name,
            provider.getCaregiverCurrentCase(name) ?? '—',
            '${provider.getNurseElapsedShifts(name).length}',
            _fmtM(provider.getNurseElapsedEarned(name)),
            _fmtM(provider.getNurseTotalReceived(name)),
            _fmtM(rem),
          ]);
        }
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '🩺 جدول حسابات ومستحقات التمريض الحالية:\n'
              '• إجمالي المستحقات المعلقة لهم طرف الشركة: ${_fmtM(totalPos)}\n'
              '• السلف الزائدة لصالح الشركة: ${_fmtM(provider.totalCaregiverOverpaidAdvances)}',
          timestamp: now,
          table: AssistantTableData(
            title: 'حسابات التمريض المفتوحة (${rows.length} كادر)',
            columns: const ['مقدم الخدمة', 'الحالة', 'ورديات', 'المستحق', 'المستلم', 'الصافي'],
            rows: rows,
            footer: 'صافي المستحق المعلق للتمريض: ${_fmtM(totalPos)}',
          ),
        );
      }

      // 1G. تصفية الشركاء ودورة يوم 23 وسلف الشركاء ومديونية التأسيس والخزينة
      if (norm.contains('دوره 23') ||
          norm.contains('الدوره الماليه') ||
          norm.contains('الخزينه') ||
          norm.contains('الربح') ||
          norm.contains('الميزانيه') ||
          norm.contains('نصيب') ||
          norm.contains('الشركاء') ||
          norm.contains('التاسيس')) {
        final b49 = provider.totalDistributableTreasuryCash;
        final fs = provider.financialSettings;
        final wShare = b49 > 0 ? b49 * (fs.wahdanSharePct / 100.0) : 0.0;
        final sShare = b49 > 0 ? b49 * (fs.shimaaSharePct / 100.0) : 0.0;
        final zShare = b49 > 0 ? b49 * (fs.zezoSharePct / 100.0) : 0.0;
        final calc23 = provider.calculateCycle23Settlement(settlementDate: DateTime(now.year, now.month, 23));

        final rows = <List<String>>[
          ['رصيد الخزائن الفعلي (بنك+محفظة+كاش)', _fmtM(provider.totalTreasuryBalance), 'سيولة حالية'],
          ['متأخرات العملاء القائمة (+)', _fmtM(provider.totalClientDebtsOwedToCompany), 'حقوق عند العملاء'],
          ['مستحقات التمريض المعلقة (−)', _fmtM(provider.totalUnpaidCaregiverDues), 'التزام للتمريض'],
          ['أمانة التمريض المقدمة (−)', _fmtM(provider.totalNurseAdvanceEscrowHeld), 'عن دفعات مقدمة'],
          ['الاحتياطي النقدي المحجوز (−)', _fmtM(provider.effectiveCashReserveInTreasury), '36,000 − قروض ${_fmtM(provider.capitalLoanOutstanding)}'],
          ['✨ الربح القابل للتوزيع (B49)', _fmtM(b49), 'صافي قابل للتوزيع'],
          ['💎 صافي الربح التشغيلي التراكمي', _fmtM(provider.netAccruedProfit), 'إيرادات − تمريض − تشغيلية'],
          ['حصة أ/ وهدان (${fs.wahdanSharePct.toInt()}%)', _fmtM(wShare), 'قسط شهري: 1,000 ج'],
          ['حصة أ/ شيماء (${fs.shimaaSharePct.toInt()}%)', _fmtM(sShare), 'قسط شهري: 1,000 ج'],
          ['حصة أ/ زيزو (${fs.zezoSharePct.toInt()}%)', _fmtM(zShare), 'قسط شهري: 650 ج'],
          ['متبقي مديونية التأسيس لـ أ/ وهدان', _fmtM(provider.establishmentDebt.totalRemaining), 'شيماء + زيزو'],
        ];

        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '💼 الموقف المالي التنفيذي وتصفية دورة يوم 23:\n'
              '• الفترة المحاسبية للدورة: ${ArabicDateFmt.date.format(calc23['startDate'] as DateTime)} ← ${ArabicDateFmt.date.format(calc23['endDate'] as DateTime)}\n'
              '• إجمالي الخزينة: ${_fmtM(provider.totalTreasuryBalance)} | الربح القابل للتوزيع B49: ${_fmtM(b49)}',
          timestamp: now,
          table: AssistantTableData(
            title: 'ملخص الخزينة ودورة يوم 23 وتوزيع الشركاء',
            columns: const ['البند', 'المبلغ', 'ملاحظة'],
            rows: rows,
            footer: 'تم إلغاء الحد الأدنى لشيماء • قروض الشركاء مخصومة من الاحتياطي ✓',
          ),
        );
      }

      // 1H. فحص شامل للنظام
      if (norm.contains('راجع الحسابات') ||
          norm.contains('مراجعه شامله') ||
          norm.contains('في اي اخطاء') ||
          norm.contains('في اخطاء') ||
          norm.contains('فحص النظام') ||
          norm.contains('فحص البرنامج')) {
        return buildFullSystemAudit(provider);
      }

      // 1I. ملخص اليوم / الأونلاين / طلبات المستحقات / رادار التسريب
      if (norm.contains('ملخص اليوم') || norm.contains('مين عمل ايه') || norm.contains('حركات اليوم')) {
        final today = DateTime(now.year, now.month, now.day);
        final logs = provider.notifications.where((l) {
          final d = l.timestamp.toLocal();
          return d.year == today.year && d.month == today.month && d.day == today.day;
        }).toList();
        final rows = logs
            .take(30)
            .map((l) => [ArabicDateFmt.time.format(l.timestamp), l.userName, l.title, l.description])
            .toList();
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '📋 ملخص حركات اليوم (${logs.length} حركة مسجلة في سجل الرقابة):',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'سجل حركات اليوم',
                  columns: const ['الوقت', 'المستخدم', 'العملية', 'التفاصيل'],
                  rows: rows,
                ),
        );
      }

      if (norm.contains('اونلاين') || norm.contains('متواجد') || norm.contains('فاتح البرنامج')) {
        final online = provider.onlineCaregivers;
        final rows = online
            .map((c) => [c.name, c.code, provider.getCaregiverCurrentCase(c.name) ?? '—', c.lastLocationUpdate != null ? ArabicDateFmt.time.format(c.lastLocationUpdate!) : 'متصل'])
            .toList();
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '🟢 مقدمو الخدمة المتواجدون أونلاين الآن: ${online.length} كادر.',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'المتواجدون أونلاين الآن',
                  columns: const ['الاسم', 'الكود', 'الحالة', 'آخر تحديث'],
                  rows: rows,
                ),
        );
      }

      if (norm.contains('طلبات المستحقات') || norm.contains('طالب مستحقات') || norm.contains('طلب مستحقات')) {
        final pending = provider.duesRequests.where((r) => r.status == 'pending').toList();
        final rows = pending
            .map((r) => [r.nurseName, _fmtM(r.requestedAmount), ArabicDateFmt.dateTime.format(r.requestedAt), r.clientName.isNotEmpty ? r.clientName : '—'])
            .toList();
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '💰 طلبات صرف المستحقات المعلقة من التمريض: ${pending.length} طلب.',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'طلبات مستحقات التمريض المعلقة',
                  columns: const ['مقدم الخدمة', 'المبلغ', 'التوقيت', 'الحالة'],
                  rows: rows,
                ),
        );
      }

      if (norm.contains('تسريب') || norm.contains('رادار')) {
        final alerts = provider.activeLeakageAlerts;
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: alerts.isEmpty
              ? '🛡️ رادار تسريب الحالات: آمن 100% — لا توجد أي إنذارات تسريب نشطة حالياً.'
              : '🚨 يوجد ${alerts.length} إنذار تسريب نشط الآن:\n${alerts.map((a) => '• ${a.nurseName} عند ${a.clientName} (${a.distanceMeters.round()}م)').join('\n')}',
          timestamp: now,
        );
      }

      // 1J. البحث في الكوادر (الكل / متاح / محظور / غير مرشح / بنات / ولاد / 24 / 12 / غير مدخن)
      if (norm.contains('مين متاح') ||
          norm.contains('كوادر متاحه') ||
          norm.contains('بنات') ||
          norm.contains('ولاد') ||
          norm.contains('غير مدخن') ||
          norm.contains('مدخن') ||
          norm.contains('مين محظور') ||
          norm.contains('المحظورين') ||
          norm.contains('غير مرشح') ||
          norm.contains('كام كادر') ||
          norm.contains('عدد الكوادر')) {
        final onlyBlocked = norm.contains('محظور');
        final onlyNotRec = norm.contains('غير مرشح');
        final wantFemale = norm.contains('بنت') || norm.contains('بنات') || norm.contains('ممرضه') || norm.contains('جليسه');
        final wantMale = norm.contains('ولد') || norm.contains('ولاد') || norm.contains('شاب');
        final wantNonSmoker = norm.contains('غير مدخن');
        final wantSmokerOnly = !wantNonSmoker && norm.contains('مدخن');
        final want24 = norm.contains('24') || norm.contains('اقامه');
        final want12 = norm.contains('12') || norm.contains('شفت') || norm.contains('شيفت');

        final matched = provider.caregivers.where((c) {
          if (onlyBlocked) return c.isBlocked || c.isBlockedOffice;
          if (onlyNotRec) return c.isNotRecommended;
          if (c.isBlocked || c.isBlockedOffice || c.isNotRecommended) return false;
          if (norm.contains('متاح') && provider.isCaregiverBlockedFromOffers(c)) return false;
          if (wantFemale && c.isMale) return false;
          if (wantMale && !c.isMale) return false;
          if (wantNonSmoker && c.isSmoker) return false;
          if (wantSmokerOnly && !c.isSmoker) return false;
          final pref = _norm('${c.shiftPreference} ${c.shiftPreferenceArabic} ${c.notes}');
          if (want24 && c.shiftPreference != 'hours24' && c.shiftPreference != 'both' && !pref.contains('اقام') && !pref.contains('24')) return false;
          if (want12 && c.shiftPreference != 'hours12' && c.shiftPreference != 'both' && !pref.contains('شفت') && !pref.contains('شيفت') && !pref.contains('12')) return false;
          return true;
        }).toList();

        final rows = matched.take(30).map((c) {
          final reason = (onlyBlocked
                  ? c.blockReason
                  : (onlyNotRec ? c.notRecommendedReason : (c.qualification.isNotEmpty ? c.qualification : c.shiftPreferenceArabic))) ??
              '';
          return <String>[c.code, c.name, c.phone.isNotEmpty ? c.phone : '—', reason.isNotEmpty ? reason : '—'];
        }).toList();

        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '👩‍⚕️ نتائج البحث في سجل الكوادر (إجمالي المطابق: ${matched.length} من أصل ${provider.caregivers.length} كادر):',
          timestamp: now,
          table: rows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'نتائج الكوادر (${matched.length} كادر)',
                  columns: const ['الكود', 'الاسم', 'الهاتف', 'التصنيف / السبب'],
                  rows: rows,
                  footer: matched.length > 30 ? 'معروض أول 30 كادر من ${matched.length}' : 'إجمالي ${matched.length} كادر',
                ),
        );
      }
    }

    // =====================================================================
    // 2. EXECUTABLE EDIT / ADD / CORRECTION COMMANDS (Single OR Compound!)
    // =====================================================================
    final date = _extractDate(trimmed);
    final List<AssistantAction> actions = [];

    // 2A. Add new client ("ضيف عميل جديد اسمه ... تليفون ... سعر العميل ... أجر التمريض ...")
    if (norm.contains('ضيف عميل') || norm.contains('اضف عميل') || norm.contains('عميل جديد اسمه') || norm.contains('حاله جديده باسم')) {
      final nameMatch = RegExp(r'(?:اسمه[ا]?|باسم)\s+([^\d،,\n]+)').firstMatch(trimmed);
      final newClientName = nameMatch?.group(1)?.replaceAll(RegExp(r'(تليفون|هاتف|رقم|سعر|اجر|أجر|عنوان).*'), '').trim() ?? '';
      if (newClientName.isNotEmpty) {
        final phoneMatch = RegExp(r'(01\d{9})').firstMatch(_toWesternDigits(trimmed));
        final cPrice = _extractNumberNear(trimmed, [RegExp(r'سعر\s*(?:العميل|الحال[ةه])?\s*(\d+)')]) ?? 0.0;
        final nPrice = _extractNumberNear(trimmed, [RegExp(r'(?:اجر|أجر|يوميه|يومية)\s*(?:التمريض|الممرض[ةه]?)?\s*(\d+)')]) ?? 0.0;
        final sType = norm.contains('24') || norm.contains('اقامه') ? 'hours24' : 'hours12';
        actions.add(AssistantAction(
          type: AssistantActionType.addClient,
          title: 'إضافة عميل / حالة جديدة',
          summary: 'إضافة العميل «$newClientName» | هاتف: ${phoneMatch?.group(1) ?? 'غير محدد'} | ${sType == 'hours24' ? 'إقامة 24 ساعة' : 'شيفت 12 ساعة'} | سعر العميل: ${_fmtM(cPrice)} | أجر التمريض: ${_fmtM(nPrice)}',
          affectsTreasury: false,
          params: {
            'name': newClientName,
            'phone': phoneMatch?.group(1) ?? '',
            'dailyPrice': cPrice,
            'nurseDailyPrice': nPrice,
            'serviceType': sType,
          },
        ));
      }
    }

    final bool wantsSwapOrAssign = client != null &&
        nurse != null &&
        (norm.contains('مقدم الخدمه') ||
            norm.contains('الممرض') ||
            norm.contains('بدل') ||
            norm.contains('تبديل') ||
            norm.contains('عندها') ||
            norm.contains('عنده') ||
            norm.contains('اللي عند') ||
            norm.contains('استلمت') ||
            norm.contains('راحت'));

    final bool wantsCancelDay = client != null &&
        date != null &&
        (norm.contains('الغي يوم') || norm.contains('احذف يوم') || norm.contains('شيل يوم') || norm.contains('اجازه يوم'));

    final bool wantsRecordPayment = client != null &&
        (norm.contains('سجل تحصيل') || norm.contains('سجل دفعه') || norm.contains('استلمنا')) &&
        !norm.contains('المفروض');

    final bool wantsRecordNurseTx = nurse != null &&
        (norm.contains('سجل سلفه') || norm.contains('اعمل سلفه') || norm.contains('سجل صرف')) &&
        !norm.contains('المفروض');

    final bool wantsClassifyCaregiver = nurse != null &&
        (norm.contains('خليها غير مرشح') || norm.contains('خليه غير مرشح') || norm.contains('خليها محظور') || norm.contains('احظر') || norm.contains('خليها مرشح'));

    if (wantsCancelDay) {
      actions.add(AssistantAction(
        type: AssistantActionType.cancelServiceDayNoBalanceIncrease,
        title: 'إلغاء يوم خدمة بدون زيادة رصيد العميل',
        summary: 'إلغاء يوم ${ArabicDateFmt.date.format(date)} لحالة «${client.name}» بدون إضافة رصيد دائن للعميل.',
        affectsTreasury: false,
        params: {'clientId': client.id, 'clientName': client.name, 'date': date.toIso8601String()},
      ));
    }

    if (wantsSwapOrAssign) {
      final effDate = date ?? DateTime(now.year, now.month, now.day);
      final nurseRate = _extractNumberNear(trimmed, [
        RegExp(r'(?:اجر|أجر|يوميه|يومية|بأجر|باجر)\s*(?:الممرض[ةه]?|مقدم\s*الخدم[ةه]|ها|ه)?\s*(?:بـ?|هو|هي|=|:)?\s*(\d+(?:\.\d+)?)'),
        RegExp(r'بـ?\s*(\d{3,4})\s*(?:جنيه|ج\.?م|ج)?\s*(?:للممرض|يوميه|يومية)'),
      ]);
      final clientRate = _extractNumberNear(trimmed, [
        RegExp(r'سعر\s*(?:العميل|الحال[ةه])\s*(?:بـ?|هو|=|:)?\s*(\d+(?:\.\d+)?)'),
      ]);
      final oldNurse = (client.nurseAssigned ?? '').trim();

      actions.add(AssistantAction(
        type: AssistantActionType.swapCaregiver,
        title: 'تبديل / تثبيت مقدم الخدمة على الحالة',
        summary: 'حالة «${client.name}»: تعيين «$nurse» بدل «${oldNurse.isEmpty ? 'غير محدد' : oldNurse}» اعتباراً من ${ArabicDateFmt.date.format(effDate)}'
            '${nurseRate != null ? ' • أجر التمريض: ${_fmtM(nurseRate)}' : ' • أجر التمريض: ${_fmtM(client.nurseDailyPrice)}'}'
            '${clientRate != null ? ' • سعر العميل: ${_fmtM(clientRate)}' : ' • سعر العميل ثابت (${_fmtM(client.dailyPrice)})'}',
        affectsTreasury: false,
        params: {
          'clientId': client.id,
          'clientName': client.name,
          'oldNurseName': oldNurse,
          'newNurseName': nurse,
          'effectiveDate': effDate.toIso8601String(),
          if (nurseRate != null) 'newNurseDailyPrice': nurseRate,
          if (clientRate != null) 'newClientDailyPrice': clientRate,
        },
      ));
    }

    final bool mentionsNurseBalance = nurse != null &&
        isEditIntent &&
        (norm.contains('حساب مقدم الخدمه') ||
            norm.contains('حساب الممرض') ||
            norm.contains('مستحقات') ||
            norm.contains('صفر حساب') ||
            norm.contains('المفروض حساب') ||
            (client == null && (norm.contains('حساب') || norm.contains('رصيد') || norm.contains('خلي'))));

    if (mentionsNurseBalance && !wantsRecordNurseTx) {
      double? targetNurseBal;
      if (norm.contains('صفر حساب') || norm.contains('تصفير حساب')) {
        targetNurseBal = 0.0;
      } else {
        targetNurseBal = _extractNumberNear(trimmed, [
          RegExp(r'(?:حساب|مستحقات|رصيد)\s*(?:مقدم\s*الخدم[ةه]|الممرض[ةه]?|ها|ه)?\s*(?:المفروض|يبقى|يكون|خليه|خليها|يساوي|=|:)?\s*(-?\d+(?:\.\d+)?)'),
          RegExp(r'(?:المفروض|خليه|خليها|يبقى|يكون)\s*(?:مستحقاته[ا]?|حسابه[ا]?|رصيده[ا]?)?\s*(-?\d+(?:\.\d+)?)'),
        ]);
      }
      if (targetNurseBal != null) {
        final curBal = provider.getNurseElapsedRemainingBalance(nurse);
        actions.add(AssistantAction(
          type: AssistantActionType.adjustCaregiverBalance,
          title: 'تصحيح صافي حساب مقدم الخدمة (بدون مساس بالخزينة)',
          summary: 'مقدم الخدمة «$nurse»: تعديل صافي المستحق من (${_fmtM(curBal)}) إلى (${_fmtM(targetNurseBal)}) دون تغيير رصيد الخزينة.',
          affectsTreasury: false,
          params: {'nurseName': nurse, 'targetBalance': targetNurseBal, 'currentBalance': curBal},
        ));
      }
    }

    final bool mentionsClientBalance = client != null &&
        isEditIntent &&
        (norm.contains('صفر حساب') ||
            norm.contains('تصفير حساب') ||
            norm.contains('رصيد العميل') ||
            norm.contains('رصيدها') ||
            norm.contains('رصيده') ||
            norm.contains('عليها') ||
            norm.contains('عليه') ||
            (!mentionsNurseBalance && norm.contains('حساب')));

    if (mentionsClientBalance && !wantsRecordPayment) {
      double? targetClientBal;
      if (norm.contains('صفر حساب') || norm.contains('تصفير حساب')) {
        targetClientBal = 0.0;
      } else {
        targetClientBal = _extractNumberNear(trimmed, [
          RegExp(r'(?:رصيد\s*(?:العميل|الحال[ةه])?|رصيده[ا]?|حساب\s*(?:العميل|الحال[ةه]))\s*(?:المفروض|يبقى|يكون|خليه|خليها|=|:)?\s*(-?\d+(?:\.\d+)?)'),
          RegExp(r'(?:المفروض|خليه|خليها)\s*(?:عليه[ا]?|له[ا]?|رصيد)?\s*(-?\d+(?:\.\d+)?)'),
        ]);
        if (targetClientBal != null && targetClientBal > 0 && (norm.contains('عليه ') || norm.contains('عليها ') || norm.contains('مديونيه'))) {
          targetClientBal = -targetClientBal;
        }
      }
      if (targetClientBal != null && (!wantsSwapOrAssign || norm.contains('رصيد'))) {
        final curBal = provider.getClientBalance(client);
        actions.add(AssistantAction(
          type: AssistantActionType.adjustClientBalance,
          title: 'تصحيح صافي رصيد العميل (بدون مساس بالخزينة)',
          summary: 'العميل «${client.name}»: تعديل صافي الرصيد من (${_fmtM(curBal)}) إلى (${_fmtM(targetClientBal)}) بدون تغيير رصيد الخزينة.',
          affectsTreasury: false,
          params: {'clientId': client.id, 'clientName': client.name, 'targetBalance': targetClientBal, 'currentBalance': curBal},
        ));
      }
    }

    if (wantsRecordPayment) {
      final amt = _extractNumberNear(trimmed, [RegExp(r'(?:تحصيل|دفعه|دفعة|استلمنا|مبلغ)\s*(\d+(?:\.\d+)?)'), RegExp(r'(\d{3,6})')]);
      if (amt != null && amt > 0) {
        final channel = norm.contains('محفظ') || norm.contains('فودافون') || norm.contains('انستا')
            ? 'wallet'
            : (norm.contains('كاش') || norm.contains('نقد') ? 'cash' : 'bank');
        actions.add(AssistantAction(
          type: AssistantActionType.recordClientPayment,
          title: 'تسجيل تحصيل دفعة من عميل',
          summary: 'تسجيل تحصيل ${_fmtM(amt)} من العميل «${client.name}» بتاريخ ${ArabicDateFmt.date.format(date ?? now)}.',
          affectsTreasury: true,
          treasuryDelta: amt,
          params: {'clientId': client.id, 'clientName': client.name, 'amount': amt, 'date': (date ?? now).toIso8601String(), 'channel': channel},
        ));
      }
    }

    if (wantsRecordNurseTx) {
      final amt = _extractNumberNear(trimmed, [RegExp(r'(?:سلف[ةه]|صرف|مستحقات|مبلغ)\s*(\d+(?:\.\d+)?)'), RegExp(r'(\d{2,6})')]);
      if (amt != null && amt > 0) {
        final isAdv = norm.contains('سلف');
        actions.add(AssistantAction(
          type: AssistantActionType.recordNurseTransaction,
          title: isAdv ? 'تسجيل سلفة لمقدم خدمة' : 'صرف مستحقات لمقدم خدمة',
          summary: '${isAdv ? 'تسجيل سلفة' : 'صرف مستحقات'} بقيمة ${_fmtM(amt)} لـ «$nurse» من الحساب البنكي.',
          affectsTreasury: true,
          treasuryDelta: -amt,
          params: {
            'nurseName': nurse,
            'amount': amt,
            'type': isAdv ? 'advance' : 'payout',
            'date': (date ?? now).toIso8601String(),
            'clientId': client?.id,
            'clientName': client?.name ?? provider.getCaregiverCurrentCase(nurse),
          },
        ));
      }
    }

    if (wantsClassifyCaregiver) {
      final cg = cgFull ?? provider.findCaregiverByName(nurse);
      if (cg != null) {
        final newStatus = norm.contains('محظور') || norm.contains('احظر')
            ? 'blocked'
            : (norm.contains('غير مرشح') ? 'not_recommended' : 'recommended');
        actions.add(AssistantAction(
          type: AssistantActionType.updateCaregiverClassification,
          title: 'تحديث تصنيف مقدم الخدمة',
          summary: 'تحويل «${cg.name}» (${cg.code}) إلى حالة: ${newStatus == 'blocked' ? 'محظور ⛔' : (newStatus == 'not_recommended' ? 'غير مرشح ⚠️' : 'مرشح ⭐')}.',
          affectsTreasury: false,
          params: {'caregiverId': cg.id, 'caregiverName': cg.name, 'status': newStatus, 'reason': 'تعديل عبر المساعد الذكي'},
        ));
      }
    }

    if (actions.isNotEmpty) {
      final buf = StringBuffer();
      buf.writeln('✅ فهمت طلبك بالكامل وجهّزت خطة التعديل (${actions.length} ${actions.length == 1 ? 'خطوة' : 'خطوات'}):');
      for (int i = 0; i < actions.length; i++) {
        buf.writeln('${i + 1}. ${actions[i].title}: ${actions[i].summary}');
      }
      buf.writeln('\nراجع المعاينة بالأسفل واضغط «اعتماد وتنفيذ التعديل» لتحديث السحابة وشيت الإكسيل فوراً.');
      return AssistantMessage(id: msgId, isUser: false, text: buf.toString().trim(), timestamp: now, proposedActions: actions);
    }

    // =====================================================================
    // 3. DETAILED PROFILE FOR ANY CLIENT OR ANY OF THE 284 CAREGIVERS!
    // =====================================================================
    if (client != null) {
      final days = provider.getEffectiveClientServiceDays(client);
      final cost = provider.getClientAccruedCost(client);
      final paid = provider.getClientTotalPaid(client.id);
      final bal = provider.getClientBalance(client);

      if (range != null) {
        final periodDays = days.where((d) => _inRange(d.date, range)).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final periodCost = periodDays.fold<double>(0.0, (s, d) => s + d.clientPrice);
        final periodNurse = periodDays.fold<double>(0.0, (s, d) => s + d.nursePrice);
        final periodRows = periodDays
            .map((d) => [
                  ArabicDateFmt.date.format(d.date),
                  provider.getCanonicalNurseName(d.nurseName),
                  _fmtM(d.clientPrice),
                  _fmtM(d.nursePrice),
                  _fmtM(d.companyDayProfit),
                ])
            .toList();
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '📅 كشف أيام خدمة العميل «${client.name}» خلال ${range.label}:\n'
              '• عدد أيام الخدمة الفعلية في الفترة: ${periodDays.length} يوم (من إجمالي ${days.length} يوم)\n'
              '• تكلفة العميل في الفترة: ${_fmtM(periodCost)} | أجور التمريض: ${_fmtM(periodNurse)} | ربح الشركة: ${_fmtM(periodCost - periodNurse)}\n'
              '• صافي رصيد العميل الإجمالي الآن: ${_fmtM(bal)}',
          timestamp: now,
          table: periodRows.isEmpty
              ? null
              : AssistantTableData(
                  title: 'أيام خدمة «${client.name}» — ${range.label}',
                  columns: const ['التاريخ', 'مقدم الخدمة', 'العميل', 'التمريض', 'الربح'],
                  rows: periodRows,
                  footer: '${periodDays.length} يوم | إجمالي الفترة: ${_fmtM(periodCost)}',
                ),
        );
      }

      final nurseMap = provider.getNurseDaysBreakdownForClient(client.id);
      final nurseCostMap = provider.getNurseCostBreakdownForClient(client.id);

      final rows = <List<String>>[];
      for (final entry in nurseMap.entries) {
        rows.add([entry.key, '${entry.value} يوم', _fmtM(nurseCostMap[entry.key] ?? 0)]);
      }

      return AssistantMessage(
        id: msgId,
        isUser: false,
        text: '📋 كشف حالة العميل «${client.name}»:\n'
            '• الحالة: ${client.status} | الممرض الحالي: ${client.nurseAssigned ?? 'غير محدد'} | الهاتف: ${client.phone.isNotEmpty ? client.phone : '—'}\n'
            '• الأسعار: العميل ${_fmtM(client.dailyPrice)} / يوم | التمريض ${_fmtM(client.nurseDailyPrice)} / يوم | مكسب اليوم: ${_fmtM(client.dailyPrice - client.nurseDailyPrice)}\n'
            '• الأيام المنفذة: ${days.length} يوم | تكلفة الخدمة: ${_fmtM(cost)} | المدفوع: ${_fmtM(paid)} | رصيد افتتاحي: ${_fmtM(client.openingBalance)}\n'
            '• صافي الرصيد الآن: ${_fmtM(bal)} (${bal < 0 ? 'مديونية على العميل' : (bal > 0 ? 'رصيد دائن مقدم' : 'خالص ✓')})',
        timestamp: now,
        table: rows.isEmpty
            ? null
            : AssistantTableData(
                title: 'مقدمو الخدمة الذين عملوا عند «${client.name}»',
                columns: const ['مقدم الخدمة', 'الأيام', 'إجمالي الأجر'],
                rows: rows,
                footer: 'صافي رصيد العميل الآن: ${_fmtM(bal)}',
              ),
      );
    }

    if (cgFull != null || nurse != null) {
      return await _buildCaregiverProfileReply(provider, cgFull, nurse ?? cgFull!.name);
    }

    // =====================================================================
    // 4. GEMINI SMART AI FALLBACK (Open-ended questions, custom tables & app guide!)
    // =====================================================================
    if (apiKey.isNotEmpty) {
      final geminiReply = await _tryGeminiParse(provider, trimmed, apiKey);
      if (geminiReply != null) return geminiReply;
    }

    // =====================================================================
    // 5. UNIVERSAL SMART SEARCH ACROSS ALL DATA (Offline fallback)
    // =====================================================================
    final words = norm.split(' ').where((w) => w.length >= 3 && !['عايز', 'اعرف', 'ايه', 'كام', 'ممكن', 'قولي', 'هات', 'جدول', 'بتاع', 'علي', 'على', 'في', 'من', 'عن', 'هذا', 'اللي'].contains(w)).toList();
    if (words.isNotEmpty) {
      final hits = <List<String>>[];
      for (final w in words.take(3)) {
        for (final c in provider.caregivers) {
          if (_norm('${c.name} ${c.code} ${c.phone} ${c.address} ${c.notes ?? ''} ${c.qualification}').contains(w)) {
            hits.add(['كادر (${c.code})', c.name, c.phone.isNotEmpty ? c.phone : '—', c.qualification.isNotEmpty ? c.qualification : ((c.notes ?? '').isNotEmpty ? c.notes! : '—')]);
          }
          if (hits.length >= 15) break;
        }
        for (final e in provider.expenses) {
          if (_norm('${e.title} ${e.notes}').contains(w)) {
            hits.add(['مصروف', e.title, _fmtM(e.amount), ArabicDateFmt.date.format(e.expenseDate)]);
          }
          if (hits.length >= 20) break;
        }
      }
      if (hits.isNotEmpty) {
        return AssistantMessage(
          id: msgId,
          isUser: false,
          text: '🔎 لقيت ${hits.length} نتيجة مطابقة لبحثك في قاعدة البيانات:',
          timestamp: now,
          table: AssistantTableData(
            title: 'نتائج البحث الشامل',
            columns: const ['النوع', 'الاسم / البيان', 'الرقم / المبلغ', 'التفاصيل'],
            rows: hits,
          ),
        );
      }
    }

    return AssistantMessage(
      id: msgId,
      isUser: false,
      text: 'لم أجد سجلاً مطابقاً تماماً لصياغة السؤال ده — تقدر تسألني عن أي من دول مباشرة:\n'
          '• «ما تم صرفه من مستحقات التمريض هذا الأسبوع / هذا الشهر / دورة 23»\n'
          '• «تحصيلات العملاء هذا الأسبوع» أو «المصروفات هذا الشهر» أو «ورديات وأرباح اليوم»\n'
          '• «جدول العملاء» أو «جدول مستحقات التمريض» أو «موقف الخزينة ودورة 23»\n'
          '• اسم أو كود أو رقم تليفون أي كادر من الـ ${provider.caregivers.length} كادر (مثلاً: «بيانات حسناء» أو «CG-145»)\n'
          '• أو اضغط ⚙️ فوق لربط مفتاح Gemini API مجاني لفهم أي سؤال حر غير مألوف.',
      timestamp: now,
    );
  }

  /// تنفيذ خطة التعديلات المعتمدة بأمان كامل عبر AppProvider
  static Future<String> executeActions({
    required AppProvider provider,
    required List<AssistantAction> actions,
  }) async {
    final results = <String>[];
    for (final act in actions) {
      switch (act.type) {
        case AssistantActionType.addClient:
          await provider.addClient(
            name: act.params['name'] as String,
            phone: act.params['phone'] as String? ?? '',
            address: '',
            healthCondition: '',
            dailyPrice: (act.params['dailyPrice'] as num?)?.toDouble() ?? 0.0,
            nurseDailyPrice: (act.params['nurseDailyPrice'] as num?)?.toDouble() ?? 0.0,
            serviceType: act.params['serviceType'] as String? ?? 'hours12',
            notes: 'أُضيف عبر المساعد الذكي',
          );
          results.add('✓ تم إضافة العميل «${act.params['name']}» بنجاح');
          break;

        case AssistantActionType.swapCaregiver:
          final clientId = act.params['clientId'] as String;
          final oldNurse = act.params['oldNurseName'] as String? ?? '';
          final newNurse = act.params['newNurseName'] as String;
          final effDate = DateTime.parse(act.params['effectiveDate'] as String);
          final nurseRate = (act.params['newNurseDailyPrice'] as num?)?.toDouble();
          final clientRate = (act.params['newClientDailyPrice'] as num?)?.toDouble();
          await provider.swapCaregiverMidWeek(
            clientId: clientId,
            oldNurseName: oldNurse,
            newNurseName: newNurse,
            effectiveDate: effDate,
            newNurseDailyPrice: nurseRate,
            newClientDailyPrice: clientRate,
            clientPriceEffectiveDate: clientRate != null ? effDate : null,
            reason: 'تصحيح / تبديل عبر المساعد الذكي',
          );
          results.add('✓ تم تعيين «$newNurse» على حالة «${act.params['clientName']}» من ${ArabicDateFmt.date.format(effDate)}');
          break;

        case AssistantActionType.adjustClientBalance:
          final clientId = act.params['clientId'] as String;
          final targetBal = (act.params['targetBalance'] as num).toDouble();
          final client = provider.clients.where((c) => c.id == clientId).firstOrNull;
          if (client != null) {
            final paid = provider.getClientTotalPaid(client.id);
            final cost = provider.getClientAccruedCost(client);
            final newOpening = targetBal - paid + cost;
            await provider.manuallyAdjustClientBalance(
              clientId: client.id,
              newOpeningBalance: newOpening,
              reason: 'تصحيح رصيد عبر المساعد الذكي إلى ${_fmtM(targetBal)} (بدون تأثير على الخزينة)',
            );
            results.add('✓ تم ضبط رصيد «${client.name}» ليصبح ${_fmtM(targetBal)} بدون مساس بالخزينة');
          }
          break;

        case AssistantActionType.adjustCaregiverBalance:
          final nurseName = act.params['nurseName'] as String;
          final targetBal = (act.params['targetBalance'] as num).toDouble();
          final shiftsEarned = provider.getNurseElapsedShifts(nurseName).fold<double>(0.0, (s, d) => s + d.nursePrice);
          final actualTx = provider.getNurseActualTransactionsTotal(nurseName);
          final newOpening = targetBal - shiftsEarned + actualTx;
          await provider.manuallyAdjustCaregiverBalance(
            nurseName: nurseName,
            newOpeningBalance: newOpening,
            reason: 'تصحيح حساب مقدم الخدمة عبر المساعد الذكي إلى ${_fmtM(targetBal)} (بدون تأثير على الخزينة)',
          );
          results.add('✓ تم ضبط حساب «$nurseName» ليصبح ${_fmtM(targetBal)} بدون مساس بالخزينة');
          break;

        case AssistantActionType.cancelServiceDayNoBalanceIncrease:
          final clientId = act.params['clientId'] as String;
          final dt = DateTime.parse(act.params['date'] as String);
          await provider.cancelServiceDayWithoutIncreasingClientBalance(
            clientId: clientId,
            date: dt,
            notes: 'إلغاء يوم خدمة عبر المساعد الذكي بدون زيادة رصيد العميل',
          );
          results.add('✓ تم إلغاء يوم ${ArabicDateFmt.date.format(dt)} لحالة «${act.params['clientName']}» بدون زيادة الرصيد');
          break;

        case AssistantActionType.recordClientPayment:
          final clientId = act.params['clientId'] as String;
          final amt = (act.params['amount'] as num).toDouble();
          final dt = DateTime.parse(act.params['date'] as String);
          final channel = act.params['channel'] as String? ?? 'bank';
          await provider.recordPayment(
            clientId: clientId,
            amount: amt,
            paymentDate: dt,
            paymentChannel: channel,
            notes: 'تحصيل مسجّل عبر المساعد الذكي',
          );
          results.add('✓ تم تسجيل تحصيل ${_fmtM(amt)} من «${act.params['clientName']}»');
          break;

        case AssistantActionType.recordNurseTransaction:
          final nurseName = act.params['nurseName'] as String;
          final amt = (act.params['amount'] as num).toDouble();
          final type = act.params['type'] as String? ?? 'advance';
          final dt = DateTime.parse(act.params['date'] as String);
          await provider.recordNurseTransaction(
            nurseName: nurseName,
            amount: amt,
            date: dt,
            type: type,
            paymentChannel: 'bank',
            notes: 'حركة مسجّلة عبر المساعد الذكي',
            clientId: act.params['clientId'] as String?,
            clientName: act.params['clientName'] as String?,
          );
          results.add('✓ تم تسجيل ${type == 'advance' ? 'سلفة' : 'صرف مستحقات'} ${_fmtM(amt)} لـ «$nurseName»');
          break;

        case AssistantActionType.updateCaregiverClassification:
          final cgId = act.params['caregiverId'] as String;
          final status = act.params['status'] as String;
          await provider.updateCaregiverClassification(
            caregiverId: cgId,
            status: status,
            reason: act.params['reason'] as String? ?? 'تحديث عبر المساعد الذكي',
          );
          results.add('✓ تم تحديث تصنيف «${act.params['caregiverName']}» بنجاح');
          break;
      }
    }
    return '${results.join('\n')}\n\n☁️ تم الحفظ والمزامنة في السحابة فوراً (ومسجّل في ملخص اليوم للتراجع في أي وقت).';
  }

  /// ربط اختياري بـ Google Gemini API مع دعم الجداول المرسومة + دليل الاستخدام الكامل
  static Future<AssistantMessage?> _tryGeminiParse(
    AppProvider provider,
    String userText,
    String apiKey,
  ) async {
    try {
      final now = DateTime.now();
      final clientsSummary = provider.clients
          .map((c) => '${c.name} | status:${c.status} | shift:${c.serviceType} | nurse:${c.nurseAssigned ?? 'غير معيّن'} | clientPrice:${c.dailyPrice.round()} | nursePrice:${c.nurseDailyPrice.round()} | servedDays:${provider.getClientServedDaysCount(c)} | balance:${provider.getClientBalance(c).round()}')
          .join('\n');

      final recentShifts = provider.allEffectiveServiceDays.toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      final shiftsSummary = recentShifts
          .take(40)
          .map((s) => '${ArabicDateFmt.date.format(s.date)} | ${s.clientName} | ${provider.getCanonicalNurseName(s.nurseName)} | عميل:${s.clientPrice.round()} | تمريض:${s.nursePrice.round()} | ربح:${s.companyDayProfit.round()}')
          .join('\n');

      final recentTx = provider.nurseTransactions
          .where((t) => t.amount > 0)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      final txSummary = recentTx
          .take(30)
          .map((t) => '${ArabicDateFmt.date.format(t.date)} | ${t.type == 'advance' ? 'سلفة' : 'صرف مستحقات'} | ${provider.getCanonicalNurseName(t.nurseName)} | ${t.amount.round()} ج.م | ${t.clientName ?? ''}')
          .join('\n');

      final nurseBalancesSummary = provider.allNurseNames
          .map((n) => '$n | حالة:${provider.getCaregiverCurrentCase(n) ?? '—'} | مستحق:${provider.getNurseElapsedEarned(n).round()} | مستلم:${provider.getNurseTotalReceived(n).round()} | صافي:${provider.getNurseElapsedRemainingBalance(n).round()}')
          .join('\n');

      final fullGuideSummary = AppGuideData.topics.map((t) {
        final stepsText = t.steps.map((s) => '(${s.buttonName}: ${s.text})').join(' | ');
        final editsText = t.editWays.join(' • ');
        return '[${t.title}]: $stepsText | طرق التعديل: $editsText';
      }).join('\n');

      final systemPrompt = '''
أنت المساعد الذكي المالي والتشغيلي الرسمي لشركة إيليت هوم كير (إيليت جراند) للتمريض المنزلي.
تاريخ اليوم: ${ArabicDateFmt.date.format(now)}.
تتحدث بالعامية المصرية المهذبة والواضحة وبدون استخدام أي رموز markdown مثل النجوم * أو #.

قواعد العمل الأساسية:
- نسب الشركاء: أ/ وهدان 40%، أ/ شيماء 40% (تم إلغاء الحد الأدنى 6000)، أ/ زيزو 20%.
- الدورة المالية الشهرية تبدأ وتنتهي يوم 23 من كل شهر.
- قروض وسلف الشركاء مخصومة من الاحتياطي النقدي (36,000 ج.م)، الأقساط الشهرية: وهدان 1000، شيماء 1000، زيزو 650.
- ورديات الـ 24 ساعة تنضج مالياً بعد مرور 24 ساعة كاملة من الاستلام.

دليل الاستخدام الكامل والمحدّث لبرنامج إيليت هوم كير (استخدمه بدقة عند أي سؤال عن كيفية استخدام البرنامج أو التعديل فيه):
$fullGuideSummary

البيانات الحية الآن:
- الخزينة: ${provider.totalTreasuryBalance.round()} ج.م | الاحتياطي: ${provider.effectiveCashReserveInTreasury.round()} ج.م | الربح القابل للتوزيع B49: ${provider.totalDistributableTreasuryCash.round()} ج.م | الربح التشغيلي: ${provider.netAccruedProfit.round()} ج.م | متبقي مديونية التأسيس: ${provider.establishmentDebt.totalRemaining.round()} ج.م
- إجمالي الكوادر المسجلة: ${provider.caregivers.length} كادر
- العملاء والحالات:
$clientsSummary
- حسابات التمريض:
$nurseBalancesSummary
- آخر 40 وردية فعلية:
$shiftsSummary
- آخر 30 حركة صرف وسلف للتمريض:
$txSummary

قاعدة مهمة جداً للجداول:
إذا طلب المستخدم «جدول» أو قائمة مقارنة أو كشف بيانات (عملاء، ورديات، تمريض، سلف، أرباح، مصروفات)، يجب إرجاع كائن "table" كامل بالأعمدة والصفوف الحقيقية، مع كتابة ملخص قصير (سطر أو سطرين) فقط في "reply" بدلاً من سرد الجدول كفقرة نصية!

أجب بصيغة JSON صالحة فقط بدون أي نص خارجي:
{
  "reply": "ردك الواضح بالعربية بدون أي نجوم *",
  "table": {
    "title": "عنوان الجدول (أو اجعل table: null لو السؤال لا يحتاج جدول)",
    "columns": ["عمود 1", "عمود 2"],
    "rows": [["قيمة 1", "قيمة 2"]],
    "footer": "ملخص أسفل الجدول"
  }
}
''';

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
      );
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': '$systemPrompt\n\nرسالة المستخدم:\n$userText'},
                  ],
                },
              ],
              'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.1},
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (resp.statusCode != 200) return null;
      final body = jsonDecode(resp.body);
      final rawText = body['candidates']?[0]?['content']?['parts']?[0]?['text']?.toString();
      if (rawText == null || rawText.trim().isEmpty) return null;

      final parsed = jsonDecode(rawText) as Map<String, dynamic>;
      final reply = (parsed['reply'] ?? '').toString().replaceAll('*', '').replaceAll('#', '').trim();

      AssistantTableData? tableData;
      final rawTable = parsed['table'];
      if (rawTable is Map<String, dynamic>) {
        final cols = (rawTable['columns'] as List?)
                ?.map((e) => e.toString().replaceAll('*', '').trim())
                .where((e) => e.isNotEmpty)
                .toList() ??
            <String>[];
        final rawRows = rawTable['rows'] as List?;
        if (cols.isNotEmpty && rawRows != null && rawRows.isNotEmpty) {
          final safeRows = <List<String>>[];
          for (final r in rawRows) {
            if (r is List) {
              final cells = r.map((c) => c.toString().replaceAll('*', '').trim()).toList();
              while (cells.length < cols.length) {
                cells.add('—');
              }
              safeRows.add(cells.take(cols.length).toList());
            }
          }
          if (safeRows.isNotEmpty) {
            tableData = AssistantTableData(
              title: (rawTable['title'] ?? 'جدول البيانات').toString().replaceAll('*', '').trim(),
              columns: cols,
              rows: safeRows,
              footer: rawTable['footer'] != null ? rawTable['footer'].toString().replaceAll('*', '').trim() : null,
            );
          }
        }
      }

      if (reply.isNotEmpty || tableData != null) {
        return AssistantMessage(
          id: 'msg_${DateTime.now().microsecondsSinceEpoch}',
          isUser: false,
          text: reply.isNotEmpty ? reply : 'تم تجهيز الجدول المطلوب:',
          timestamp: DateTime.now(),
          table: tableData,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
