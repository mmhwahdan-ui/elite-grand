import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';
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

/// رسالة داخل محادثة المساعد الذكي
class AssistantMessage {
  final String id;
  final bool isUser;
  final String text;
  final DateTime timestamp;
  final List<AssistantAction> proposedActions;
  bool isExecuted;
  bool isCancelled;
  String? executionResult;

  AssistantMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.timestamp,
    this.proposedActions = const [],
    this.isExecuted = false,
    this.isCancelled = false,
    this.executionResult,
  });
}

/// محرك المساعد الذكي الشامل لإيليت هوم كير:
/// - يقرأ ويفهم كل بيانات وقواعد البرنامج لحظياً (حالات، كوادر، ورديات، خزينة، أرباح، سلف، قاعدة الـ 24 ساعة).
/// - يحلل أوامر وأسئلة الإدارة بالعامية المصرية ويحوّل طلبات التصحيح لخطة تنفيذية واضحة (قبل ← بعد).
/// - يدعم اختيارياً ربط مفتاح Google Gemini لفهم صياغات أكثر تعقيداً مع نفس طبقة الأمان والتأكيد.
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
    return s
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

  /// ملخص ما تعلّمه المساعد الذكي من البرنامج لحظياً
  static String buildKnowledgeDigest(AppProvider provider) {
    final activeClients = provider.clients.where((c) => c.status == 'active').length;
    final b49 = provider.totalDistributableTreasuryCash;
    final treasury = provider.totalTreasuryBalance;
    final unpaidNurses = provider.totalUnpaidCaregiverDues;
    final clientDebts = provider.totalClientDebtsOwedToCompany;
    final uncoded = provider.uncodedNurseNames.length;
    return '🧠 **أنا مُلِم بكل بيانات وقواعد إيليت هوم كير لحظياً:**\n'
        '• **الخزينة الفعلية:** ${_fmtM(treasury)} (بنك: ${_fmtM(provider.currentBankBalance)} | محفظة: ${_fmtM(provider.currentWalletBalance)} | كاش: ${_fmtM(provider.currentCashBalance)})\n'
        '• **الربح القابل للتوزيع (B49):** ${_fmtM(b49)} | **الربح التشغيلي:** ${_fmtM(provider.netAccruedProfit)}\n'
        '• **الحالات:** $activeClients حالة نشطة (من إجمالي ${provider.clients.length}) | متأخرات العملاء: ${_fmtM(clientDebts)}\n'
        '• **التمريض والكوادر:** ${provider.caregivers.length} كادر مسجل | مستحقات تمريض معلقة: ${_fmtM(unpaidNurses)}${uncoded > 0 ? ' | كوادر بدون تكويد: $uncoded' : ''}\n'
        '• **القواعد المحفوظة عندي:** قاعدة الـ 24 ساعة للورديات، قروض الشركاء من الاحتياطي (${_fmtM(provider.capitalLoanOutstanding)})، إلغاء الحد الأدنى لشيماء، نسب 40/40/20، وحماية الخزينة من أي تعديل غير مقصود.\n\n'
        'اكتب لي أي استفسار أو طلب تصحيح بالعامية (مثلاً: *"في خطأ في حساب ابتسام، المفروض الممرضة بسنت من يوم 28/12 بأجر 350 وسعر العميل 450 وحساب بسنت 1400"*) وهعرضلك المعاينة قبل التنفيذ فوراً.';
  }

  /// فحص شامل للنظام كله واكتشاف أي ملاحظات أو أخطاء حسابية
  static String buildFullSystemAudit(AppProvider provider) {
    final buf = StringBuffer();
    buf.writeln('🔍 **تقرير المراجعة الشاملة للبرنامج (لحظياً):**\n');
    buf.writeln('💰 **1. موقف الخزينة والأرباح:**');
    buf.writeln('• رصيد الخزائن الفعلي: **${_fmtM(provider.totalTreasuryBalance)}**');
    buf.writeln('• الاحتياطي النقدي المحجوز: **${_fmtM(provider.effectiveCashReserveInTreasury)}** (36,000 − قروض الشركاء ${_fmtM(provider.capitalLoanOutstanding)})');
    buf.writeln('• الربح القابل للتوزيع (B49): **${_fmtM(provider.totalDistributableTreasuryCash)}**');
    buf.writeln('• صافي الربح التشغيلي التراكمي: **${_fmtM(provider.netAccruedProfit)}**\n');

    // Clients with debts
    final debtClients = provider.clients.where((c) => provider.getClientBalance(c) < -0.5).toList();
    buf.writeln('👥 **2. متأخرات العملاء (${debtClients.length} عميل | ${_fmtM(provider.totalClientDebtsOwedToCompany)}):**');
    if (debtClients.isEmpty) {
      buf.writeln('• ممتاز! لا توجد متأخرات قائمة على العملاء حالياً ✓');
    } else {
      for (final c in debtClients) {
        buf.writeln('• **${c.name}**: عليه ${_fmtM(provider.getClientBalance(c).abs())} (الممرض: ${c.nurseAssigned ?? 'غير محدد'})');
      }
    }
    buf.writeln('');

    // Nurses with unpaid dues & overpaid advances
    final unpaid = <String, double>{};
    final overpaid = <String, double>{};
    final inProgress = <String, double>{};
    for (final name in provider.allNurseNames) {
      final rem = provider.getNurseElapsedRemainingBalance(name);
      if (rem > 0.5) unpaid[name] = rem;
      if (rem < -0.5) overpaid[name] = rem.abs();
      final ip = provider.getNurseInProgress24hAmount(name);
      if (ip > 0) inProgress[name] = ip;
    }

    buf.writeln('🩺 **3. مستحقات التمريض المعلقة (${unpaid.length} كادر | ${_fmtM(provider.totalUnpaidCaregiverDues)}):**');
    final sortedUnpaid = unpaid.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    for (final e in sortedUnpaid.take(8)) {
      buf.writeln('• **${e.key}**: له ${_fmtM(e.value)}');
    }
    if (sortedUnpaid.length > 8) buf.writeln('• ...و ${sortedUnpaid.length - 8} كوادر أخرى.');

    if (overpaid.isNotEmpty) {
      buf.writeln('\n⚠️ **4. كوادر برصيد سالب / سلف زائدة (${overpaid.length} كادر — يُنصح بمراجعتهم):**');
      for (final e in overpaid.entries) {
        buf.writeln('• **${e.key}**: رصيد سالب (${_fmtM(e.value)})');
      }
    }

    if (inProgress.isNotEmpty) {
      buf.writeln('\n⏳ **5. ورديات 24 ساعة جارية حالياً (لم تكمل 24 ساعة بعد):**');
      for (final e in inProgress.entries) {
        buf.writeln('• **${e.key}**: ${_fmtM(e.value)} (تُضاف للمستحق تلقائياً فور تمام 24 ساعة)');
      }
    }

    final uncoded = provider.uncodedNurseNames;
    if (uncoded.isNotEmpty) {
      buf.writeln('\n📝 **6. كوادر بدون تكويد (${uncoded.length}):** ${uncoded.join('، ')}');
    }

    if (provider.activeLeakageAlertsCount > 0) {
      buf.writeln('\n🚨 **تنبيه رادار التسريب:** يوجد ${provider.activeLeakageAlertsCount} إنذار نشط يحتاج متابعة!');
    }

    buf.writeln('\nلو عايزني أصحّح أي رقم من دول، اكتبلي اسمه والمبلغ الصح فوراً.');
    return buf.toString();
  }

  /// استخراج التاريخ من الجملة العربية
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

    // YYYY/MM/DD or YYYY-MM-DD
    final isoMatch = RegExp(r'(20\d{2})[/\-.](\d{1,2})[/\-.](\d{1,2})').firstMatch(text);
    if (isoMatch != null) {
      final y = int.parse(isoMatch.group(1)!);
      final mo = int.parse(isoMatch.group(2)!);
      final d = int.parse(isoMatch.group(3)!);
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) return DateTime(y, mo, d);
    }

    // DD/MM/YYYY or DD/MM
    final dmyMatch = RegExp(r'(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](20\d{2}))?').firstMatch(text);
    if (dmyMatch != null) {
      final d = int.parse(dmyMatch.group(1)!);
      final mo = int.parse(dmyMatch.group(2)!);
      int y = dmyMatch.group(3) != null ? int.parse(dmyMatch.group(3)!) : now.year;
      if (dmyMatch.group(3) == null) {
        // Smart year inference (e.g., if today is Jan 2027 and user mentions 28/12 -> Dec 2026!)
        if (mo == 12 && now.month == 1) y = now.year - 1;
        if (mo == 1 && now.month == 12) y = now.year + 1;
      }
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) return DateTime(y, mo, d);
    }

    // "من يوم 28" / "يوم 28"
    final dayOnlyMatch = RegExp(r'(?:من\s+)?يوم\s+(\d{1,2})(?!\d)').firstMatch(text);
    if (dayOnlyMatch != null) {
      final d = int.parse(dayOnlyMatch.group(1)!);
      if (d >= 1 && d <= 31) {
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

  /// استخراج رقم مرتبط بكلمة مفتاحية (مثلاً: "سعر العميل 450" أو "أجر 350" أو "حساب حسناء 800")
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

  /// مطابقة أفضل عميل مذكور في النص
  static ClientModel? _findMentionedClient(AppProvider provider, String rawText) {
    final normText = _norm(rawText);
    ClientModel? best;
    int bestLen = 0;
    for (final c in provider.clients) {
      final cn = _norm(c.name);
      if (cn.length < 3) continue;
      if (normText.contains(cn) && cn.length > bestLen) {
        best = c;
        bestLen = cn.length;
      }
    }
    if (best != null) return best;
    // Try first word match for 2-word client names if unique (e.g. "ياسر" -> "ياسر اسماعيل")
    for (final c in provider.clients) {
      final first = _norm(c.name).split(' ').first;
      if (first.length >= 4 && RegExp('(^|\\s)${RegExp.escape(first)}(\\s|\$)').hasMatch(normText)) {
        final sameFirst = provider.clients.where((x) => _norm(x.name).split(' ').first == first).length;
        if (sameFirst == 1) return c;
      }
    }
    return null;
  }

  /// مطابقة أفضل مقدم خدمة مذكور في النص (مع مراعاة الكود أو الاسم الكامل أو الاسم الأول الفريد)
  static String? _findMentionedNurse(AppProvider provider, String rawText, {ClientModel? excludeClient}) {
    final normText = _norm(rawText);
    final excludeNorm = excludeClient != null ? _norm(excludeClient.name) : '';

    // 1. Check caregiver code like CG-206
    final codeMatch = RegExp(r'\b(cg-\d+|bl-\d+)\b', caseSensitive: false).firstMatch(rawText);
    if (codeMatch != null) {
      final code = codeMatch.group(1)!.toLowerCase();
      final byCode = provider.caregivers.where((c) => c.code.toLowerCase() == code).firstOrNull;
      if (byCode != null) return byCode.name;
    }

    // 2. Full name match (longest first) across allNurseNames & caregivers
    final candidates = <String>{
      ...provider.allNurseNames,
      ...provider.caregivers.map((c) => c.name.trim()),
    }.where((n) => n.isNotEmpty).toList()
      ..sort((a, b) => b.length.compareTo(a.length));

    for (final n in candidates) {
      final nn = _norm(n);
      if (nn.length < 3 || nn == excludeNorm) continue;
      if (normText.contains(nn)) return provider.getCanonicalNurseName(n);
    }

    // 3. First + second token match
    for (final n in candidates) {
      final parts = _norm(n).split(' ').where((w) => w.isNotEmpty).toList();
      if (parts.length >= 2) {
        final two = '${parts[0]} ${parts[1]}';
        if (two.length >= 5 && two != excludeNorm && normText.contains(two)) {
          return provider.getCanonicalNurseName(n);
        }
      }
    }

    // 4. Single first-name match prioritizing nurses who have worked with us / active accounting nurses!
    final accountingList = provider.allNurseNames;
    for (final n in accountingList) {
      final first = _norm(n).split(' ').first;
      if (first.length < 3 || first == excludeNorm) continue;
      if (RegExp('(^|\\s|ل|ب|عند)${RegExp.escape(first)}(\\s|\$)').hasMatch(normText)) {
        return provider.getCanonicalNurseName(n);
      }
    }
    return null;
  }

  /// تحليل رسالة المستخدم وإرجاع رد ذكي + أي إجراءات تنفيذية مقترحة (معاينة قبل التنفيذ!)
  static Future<AssistantMessage> processMessage({
    required AppProvider provider,
    required String userText,
  }) async {
    final trimmed = userText.trim();
    final norm = _norm(trimmed);
    final now = DateTime.now();
    final msgId = 'msg_${now.microsecondsSinceEpoch}';

    // Optional Gemini enhancement ONLY if user saved a Gemini API key
    final apiKey = await loadGeminiApiKey();
    if (apiKey.isNotEmpty) {
      final geminiReply = await _tryGeminiParse(provider, trimmed, apiKey);
      if (geminiReply != null) return geminiReply;
    }

    // =====================================================================
    // A. Built-in Full-Knowledge Q&A & Audit Queries
    // =====================================================================
    if (norm.contains('راجع الحسابات') ||
        norm.contains('مراجعه شامله') ||
        norm.contains('في اي اخطاء') ||
        norm.contains('في اخطاء') ||
        norm.contains('فحص النظام') ||
        norm.contains('فحص البرنامج')) {
      return AssistantMessage(
        id: msgId,
        isUser: false,
        text: buildFullSystemAudit(provider),
        timestamp: now,
      );
    }

    if ((norm.contains('الخزينه') || norm.contains('الربح') || norm.contains('الميزانيه') || norm.contains('نصيب') || norm.contains('الشركاء') || norm.contains('التاسيس')) &&
        !norm.contains('عدل') &&
        !norm.contains('صحح') &&
        !norm.contains('غير') &&
        !norm.contains('سجل')) {
      final b49 = provider.totalDistributableTreasuryCash;
      final fs = provider.financialSettings;
      final wShare = b49 > 0 ? b49 * (fs.wahdanSharePct / 100.0) : 0.0;
      final sShare = b49 > 0 ? b49 * (fs.shimaaSharePct / 100.0) : 0.0;
      final zShare = b49 > 0 ? b49 * (fs.zezoSharePct / 100.0) : 0.0;
      final text = '💼 **الموقف المالي والتنفيذي الآن:**\n'
          '• **إجمالي الخزائن:** ${_fmtM(provider.totalTreasuryBalance)} (بنك: ${_fmtM(provider.currentBankBalance)} | محفظة: ${_fmtM(provider.currentWalletBalance)} | كاش: ${_fmtM(provider.currentCashBalance)})\n'
          '• **متأخرات العملاء:** ${_fmtM(provider.totalClientDebtsOwedToCompany)} | **أمانات العملاء المقدمة:** ${_fmtM(provider.totalClientAdvancesHeldByCompany)}\n'
          '• **مستحقات التمريض المعلقة:** ${_fmtM(provider.totalUnpaidCaregiverDues)} | **أمانة التمريض المقدمة:** ${_fmtM(provider.totalNurseAdvanceEscrowHeld)}\n'
          '• **الاحتياطي المحجوز نقداً:** ${_fmtM(provider.effectiveCashReserveInTreasury)} (قروض الشركاء من رأس المال: ${_fmtM(provider.capitalLoanOutstanding)})\n'
          '• **✨ الربح القابل للتوزيع (B49):** **${_fmtM(b49)}**\n'
          '• **💎 صافي الربح التشغيلي التراكمي:** **${_fmtM(provider.netAccruedProfit)}**\n'
          '• **أنصبة الشركاء التقديرية (${fs.wahdanSharePct.toInt()}/${fs.shimaaSharePct.toInt()}/${fs.zezoSharePct.toInt()}):** وهدان ${_fmtM(wShare)} | شيماء ${_fmtM(sShare)} | زيزو ${_fmtM(zShare)}\n'
          '• **متبقي مديونية مصاريف التأسيس لـ أ/ وهدان:** ${_fmtM(provider.establishmentDebt.totalRemaining)}';
      return AssistantMessage(id: msgId, isUser: false, text: text, timestamp: now);
    }

    // Smart Caregiver Search query ("مين متاح..." / "عايز بنت 24 ساعة غير مدخن")
    if (norm.contains('مين متاح') || norm.contains('ابحث عن كوادر') || norm.contains('كوادر متاحه') || norm.contains('مرشحين')) {
      final wantFemale = norm.contains('بنت') || norm.contains('بنات') || norm.contains('ممرضه') || norm.contains('جليسه');
      final wantMale = norm.contains('ولد') || norm.contains('ولاد') || norm.contains('شاب') || norm.contains('ممرض ');
      final wantNonSmoker = norm.contains('غير مدخن');
      final want24 = norm.contains('24') || norm.contains('اقامه');
      final want12 = norm.contains('12') || norm.contains('شفت') || norm.contains('شيفت');

      final matched = provider.caregivers.where((c) {
        if (c.isBlocked || c.isBlockedOffice || c.isNotRecommended) return false;
        if (provider.isCaregiverBlockedFromOffers(c)) return false;
        if (wantFemale && c.isMale) return false;
        if (wantMale && !c.isMale) return false;
        if (wantNonSmoker && c.isSmoker) return false;
        final pref = _norm('${c.shiftPreference} ${c.shiftPreferenceArabic} ${c.notes}');
        if (want24 && c.shiftPreference != 'hours24' && c.shiftPreference != 'both' && !pref.contains('اقام') && !pref.contains('24')) return false;
        if (want12 && c.shiftPreference != 'hours12' && c.shiftPreference != 'both' && !pref.contains('شفت') && !pref.contains('شيفت') && !pref.contains('12')) return false;
        return true;
      }).toList();

      final buf = StringBuffer();
      buf.writeln('👩‍⚕️ **نتائج البحث الذكي في الكوادر المتاحة والمرشحة (${matched.length} كادر):**\n');
      for (final c in matched.take(12)) {
        buf.writeln('• **${c.name}** (${c.code}) — ${c.qualification.isNotEmpty ? c.qualification : 'تمريض'} | 📞 ${c.phone.isNotEmpty ? c.phone : '—'}');
      }
      if (matched.length > 12) {
        buf.writeln('\n...و ${matched.length - 12} كادر آخر (تقدر تفتح سجل الكوادر وتبعتلهم على واتساب مباشرة).');
      }
      return AssistantMessage(id: msgId, isUser: false, text: buf.toString(), timestamp: now);
    }

    // =====================================================================
    // B. Parse Executable Edit / Correction Commands (Single OR Compound!)
    // =====================================================================
    final client = _findMentionedClient(provider, trimmed);
    final nurse = _findMentionedNurse(provider, trimmed, excludeClient: client);
    final date = _extractDate(trimmed);
    final List<AssistantAction> actions = [];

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
        (norm.contains('سجل تحصيل') || norm.contains('تحصيل') || norm.contains('دفع') || norm.contains('استلمنا')) &&
        !norm.contains('المفروض');

    final bool wantsRecordNurseTx = nurse != null &&
        (norm.contains('سجل سلفه') || norm.contains('اعمل سلفه') || norm.contains('صرف مستحقات') || norm.contains('سجل صرف')) &&
        !norm.contains('المفروض');

    final bool wantsClassifyCaregiver = nurse != null &&
        (norm.contains('غير مرشح') || norm.contains('خليها محظور') || norm.contains('احظر') || norm.contains('خليها مرشح'));

    // 1. Cancel service day without increasing client balance
    if (wantsCancelDay) {
      actions.add(AssistantAction(
        type: AssistantActionType.cancelServiceDayNoBalanceIncrease,
        title: 'إلغاء يوم خدمة بدون زيادة رصيد العميل',
        summary: 'إلغاء يوم ${ArabicDateFmt.date.format(date)} لحالة «${client.name}» بدون إضافة رصيد دائن للعميل.',
        affectsTreasury: false,
        params: {
          'clientId': client.id,
          'clientName': client.name,
          'date': date.toIso8601String(),
        },
      ));
    }

    // 2. Swap / assign caregiver on client from a date (with optional nurse rate & client price!)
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

    // 3. Adjust Caregiver Balance (works standalone OR right after swap in the SAME sentence!)
    final bool mentionsNurseBalance = nurse != null &&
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
          params: {
            'nurseName': nurse,
            'targetBalance': targetNurseBal,
            'currentBalance': curBal,
          },
        ));
      }
    }

    // 4. Adjust Client Balance (e.g., "في خطأ في حساب ابتسام المفروض رصيدها 0" / "صفّر حساب عمرو")
    final bool mentionsClientBalance = client != null &&
        (norm.contains('صفر حساب') ||
            norm.contains('تصفير حساب') ||
            norm.contains('رصيد العميل') ||
            norm.contains('رصيدها') ||
            norm.contains('رصيده') ||
            norm.contains('عليها') ||
            norm.contains('عليه') ||
            (!mentionsNurseBalance && (norm.contains('حساب') && (norm.contains('عدل') || norm.contains('صحح') || norm.contains('خلي') || norm.contains('المفروض')))));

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
          params: {
            'clientId': client.id,
            'clientName': client.name,
            'targetBalance': targetClientBal,
            'currentBalance': curBal,
          },
        ));
      }
    }

    // 5. Record Client Payment
    if (wantsRecordPayment) {
      final amt = _extractNumberNear(trimmed, [
        RegExp(r'(?:تحصيل|دفع|دفعت|استلمنا|مبلغ)\s*(\d+(?:\.\d+)?)'),
        RegExp(r'(\d{3,6})'),
      ]);
      if (amt != null && amt > 0) {
        final channel = norm.contains('محفظ') || norm.contains('فودافون') || norm.contains('انستا')
            ? 'wallet'
            : (norm.contains('كاش') || norm.contains('نقد') ? 'cash' : 'bank');
        actions.add(AssistantAction(
          type: AssistantActionType.recordClientPayment,
          title: 'تسجيل تحصيل دفعة من عميل',
          summary: 'تسجيل تحصيل ${_fmtM(amt)} من العميل «${client.name}» بتاريخ ${ArabicDateFmt.date.format(date ?? now)} في ${channel == 'bank' ? 'الحساب البنكي' : (channel == 'wallet' ? 'المحفظة' : 'الخزينة النقدية')}.',
          affectsTreasury: true,
          treasuryDelta: amt,
          params: {
            'clientId': client.id,
            'clientName': client.name,
            'amount': amt,
            'date': (date ?? now).toIso8601String(),
            'channel': channel,
          },
        ));
      }
    }

    // 6. Record Nurse Advance / Payout
    if (wantsRecordNurseTx) {
      final amt = _extractNumberNear(trimmed, [
        RegExp(r'(?:سلف[ةه]|صرف|مستحقات|مبلغ)\s*(\d+(?:\.\d+)?)'),
        RegExp(r'(\d{2,6})'),
      ]);
      if (amt != null && amt > 0) {
        final isAdv = norm.contains('سلف');
        actions.add(AssistantAction(
          type: AssistantActionType.recordNurseTransaction,
          title: isAdv ? 'تسجيل سلفة لمقدم خدمة' : 'صرف مستحقات لمقدم خدمة',
          summary: '${isAdv ? 'تسجيل سلفة' : 'صرف مستحقات'} بقيمة ${_fmtM(amt)} لـ «$nurse»${client != null ? ' (حالة: ${client.name})' : ''} من الحساب البنكي.',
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

    // 7. Caregiver Classification Update
    if (wantsClassifyCaregiver) {
      final cg = provider.findCaregiverByName(nurse);
      if (cg != null) {
        final newStatus = norm.contains('محظور') || norm.contains('احظر')
            ? 'blocked'
            : (norm.contains('غير مرشح') ? 'not_recommended' : 'recommended');
        actions.add(AssistantAction(
          type: AssistantActionType.updateCaregiverClassification,
          title: 'تحديث تصنيف مقدم الخدمة',
          summary: 'تحويل «${cg.name}» (${cg.code}) إلى حالة: ${newStatus == 'blocked' ? 'محظور ⛔' : (newStatus == 'not_recommended' ? 'غير مرشح ⚠️' : 'مرشح ⭐')}.',
          affectsTreasury: false,
          params: {
            'caregiverId': cg.id,
            'caregiverName': cg.name,
            'status': newStatus,
            'reason': 'تعديل عبر المساعد الذكي',
          },
        ));
      }
    }

    // If we extracted 1+ concrete actions -> Return interactive Confirmation Plan!
    if (actions.isNotEmpty) {
      final buf = StringBuffer();
      buf.writeln('✅ **فهمت طلبك بالكامل وجهّزت خطة التعديل (${actions.length} ${actions.length == 1 ? 'خطوة' : 'خطوات'}):**\n');
      for (int i = 0; i < actions.length; i++) {
        buf.writeln('${i + 1}. **${actions[i].title}:** ${actions[i].summary}');
      }
      buf.writeln('\nراجع المعاينة بالأسفل واضغط **«✅ اعتماد وتنفيذ»** علشان أطبّق التعديل وأحدّث السحابة وشيت الإكسيل أوتوماتيك (ومسجّل في ملخص اليوم لو حبيت تتراجع عنه).');
      return AssistantMessage(
        id: msgId,
        isUser: false,
        text: buf.toString(),
        timestamp: now,
        proposedActions: actions,
      );
    }

    // =====================================================================
    // C. Detailed Inspection of a Mentioned Client or Caregiver!
    // =====================================================================
    if (client != null) {
      final days = provider.getEffectiveClientServiceDays(client);
      final cost = provider.getClientAccruedCost(client);
      final paid = provider.getClientTotalPaid(client.id);
      final bal = provider.getClientBalance(client);
      final nurseMap = provider.getNurseDaysBreakdownForClient(client.id);
      final nurseCostMap = provider.getNurseCostBreakdownForClient(client.id);

      final buf = StringBuffer();
      buf.writeln('📋 **كشف ومراجعة حالة العميل «${client.name}»:**\n');
      buf.writeln('• **الحالة:** ${client.status} | **النظام:** ${client.serviceType} | **الممرض الحالي:** ${client.nurseAssigned ?? 'غير محدد'}');
      buf.writeln('• **الأسعار:** العميل ${_fmtM(client.dailyPrice)} / يوم | التمريض ${_fmtM(client.nurseDailyPrice)} / يوم | مكسب اليوم ${_fmtM(client.dailyPrice - client.nurseDailyPrice)}');
      buf.writeln('• **الأيام المنفذة:** ${days.length} يوم | **تكلفة الخدمة:** ${_fmtM(cost)} | **المدفوع:** ${_fmtM(paid)} | **رصيد افتتاحي:** ${_fmtM(client.openingBalance)}');
      buf.writeln('• **صافي الرصيد الآن:** **${_fmtM(bal)}** (${bal < 0 ? 'مديونية على العميل' : (bal > 0 ? 'رصيد دائن مقدم' : 'خالص ✓')})');
      if (nurseMap.isNotEmpty) {
        buf.writeln('\n🩺 **مقدمو الخدمة اللي اشتغلوا عنده:**');
        for (final entry in nurseMap.entries) {
          buf.writeln('• **${entry.key}**: ${entry.value} يوم = ${_fmtM(nurseCostMap[entry.key] ?? 0)}');
        }
      }
      buf.writeln('\n💡 لو عايز تعدّل أي حاجة في الحالة دي، اكتبلي مثلاً:\n*"بدّل الممرضة عند ${client.name} بـ [الاسم] من يوم [28/12] بأجر [350]"* أو *"عدّل رصيد ${client.name} خليه [0]"*');
      return AssistantMessage(id: msgId, isUser: false, text: buf.toString(), timestamp: now);
    }

    if (nurse != null) {
      final shifts = provider.getNurseElapsedShifts(nurse);
      final earned = provider.getNurseElapsedEarned(nurse);
      final advances = provider.getNurseTotalAdvances(nurse);
      final payouts = provider.getNurseTotalPayouts(nurse);
      final rem = provider.getNurseElapsedRemainingBalance(nurse);
      final inProg = provider.getNurseInProgress24hAmount(nurse);
      final activeCase = provider.getCaregiverCurrentCase(nurse);
      final cg = provider.findCaregiverByName(nurse);

      final buf = StringBuffer();
      buf.writeln('🩺 **كشف ومراجعة حساب مقدم الخدمة «$nurse»${cg != null && cg.code.isNotEmpty ? ' (${cg.code})' : ''}:**\n');
      buf.writeln('• **الحالة الحالية:** ${activeCase ?? 'غير مسكن حالياً'}');
      buf.writeln('• **الورديات المكتملة:** ${shifts.length} وردية | **إجمالي المستحق:** ${_fmtM(earned)}');
      buf.writeln('• **السلف:** ${_fmtM(advances)} | **المنصرف:** ${_fmtM(payouts)}');
      buf.writeln('• **صافي المتبقي الآن:** **${_fmtM(rem)}** (${rem > 0 ? 'له طرف الشركة' : (rem < 0 ? 'عليه سلف زائدة' : 'خالص ✓')})');
      if (inProg > 0) {
        buf.writeln('• **⏳ وردية 24 ساعة جارية حالياً:** ${_fmtM(inProg)} (تُضاف تلقائياً بعد تمام 24 ساعة)');
      }
      buf.writeln('\n💡 لو عايز تصحّح الحساب ده فوراً، اكتبلي: *"حساب $nurse المفروض [المبلغ]"* أو *"صفّر حساب $nurse"*');
      return AssistantMessage(id: msgId, isUser: false, text: buf.toString(), timestamp: now);
    }

    // Fallback helpful guidance
    return AssistantMessage(
      id: msgId,
      isUser: false,
      text: 'فهمتك يا فندم! عشان أقدر أنفّذ التعديل أو المراجعة بدقة 100% بدون أي غلط، اذكرلي **اسم العميل أو مقدم الخدمة** المطلوب.\n\n'
          '**أمثلة سريعة تقدر تكتبها:**\n'
          '• *"راجع الحسابات كلها"*\n'
          '• *"راجع حساب ابتسام"* أو *"راجع حساب حسناء"*\n'
          '• *"في خطأ في حساب ابتسام والمفروض مقدم الخدمة عندها بسنت من يوم 28/12 بأجر 350 وحساب بسنت المفروض 1400"*\n'
          '• *"صفّر حساب عمرو"* أو *"حساب حسناء المفروض 800"*\n'
          '• *"الغي يوم 31/12 عند منال بدون زيادة رصيد"*\n'
          '• *"مين متاح 24 ساعة غير مدخن؟"*',
      timestamp: now,
    );
  }

  /// تنفيذ خطة التعديلات المعتمدة بأمان كامل عبر دوال AppProvider الرسمية (مع تسجيل في ملخص اليوم ومزامنة السحابة)
  static Future<String> executeActions({
    required AppProvider provider,
    required List<AssistantAction> actions,
  }) async {
    final results = <String>[];
    for (final act in actions) {
      switch (act.type) {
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
            // Balance = openingBalance + paid - cost  ==>  openingBalance = targetBal - paid + cost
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
          // Remaining = (shiftsEarned + max(0, opening)) - (actualTx + max(0, -opening)) = shiftsEarned - actualTx + opening
          // ==> newOpening = targetBal - shiftsEarned + actualTx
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

  /// ربط اختياري بـ Google Gemini API إذا أدخل المدير مفتاح API
  static Future<AssistantMessage?> _tryGeminiParse(
    AppProvider provider,
    String userText,
    String apiKey,
  ) async {
    try {
      final clientsSummary = provider.clients
          .map((c) => '${c.name} (id:${c.id}, status:${c.status}, nurse:${c.nurseAssigned ?? ''}, clientPrice:${c.dailyPrice}, nursePrice:${c.nurseDailyPrice}, balance:${provider.getClientBalance(c).round()})')
          .join('\n');
      final nursesSummary = provider.allNurseNames
          .take(40)
          .map((n) => '$n (bal:${provider.getNurseElapsedRemainingBalance(n).round()})')
          .join(', ');

      final systemPrompt = '''
أنت المساعد الذكي المالي والتشغيلي الرسمي لشركة إيليت هوم كير للتمريض المنزلي.
تتحدث بالعامية المصرية المهذبة والمختصرة.
البيانات الحية الآن:
- الخزينة: ${provider.totalTreasuryBalance.round()} ج.م | الربح القابل للتوزيع B49: ${provider.totalDistributableTreasuryCash.round()} ج.م | الربح التشغيلي: ${provider.netAccruedProfit.round()} ج.م
- العملاء:
$clientsSummary
- أبرز الممرضين وحساباتهم: $nursesSummary

أجب بصيغة JSON فقط بدون أي نص خارجي:
{
  "reply": "ردك المختصر الواضح بالعربية",
  "actions": [
    // اختياري: فقط إذا طلب المستخدم تعديلاً فعلياً!
    // أنواع العمليات المسموحة:
    // {"type":"swapCaregiver","clientId":"...","newNurseName":"...","effectiveDate":"YYYY-MM-DD","newNurseDailyPrice":350,"newClientDailyPrice":450}
    // {"type":"adjustClientBalance","clientId":"...","targetBalance":0}
    // {"type":"adjustCaregiverBalance","nurseName":"...","targetBalance":800}
    // {"type":"cancelServiceDayNoBalanceIncrease","clientId":"...","date":"YYYY-MM-DD"}
    // {"type":"recordClientPayment","clientId":"...","amount":2000,"date":"YYYY-MM-DD","channel":"bank"}
    // {"type":"recordNurseTransaction","nurseName":"...","amount":500,"type":"advance","date":"YYYY-MM-DD"}
  ]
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
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode != 200) return null;
      final body = jsonDecode(resp.body);
      final rawText = body['candidates']?[0]?['content']?['parts']?[0]?['text']?.toString();
      if (rawText == null || rawText.trim().isEmpty) return null;

      final parsed = jsonDecode(rawText) as Map<String, dynamic>;
      final reply = (parsed['reply'] ?? '').toString().trim();
      final rawActions = (parsed['actions'] is List) ? parsed['actions'] as List : [];
      final List<AssistantAction> mappedActions = [];

      for (final item in rawActions) {
        if (item is! Map) continue;
        final t = item['type']?.toString() ?? '';
        if (t == 'swapCaregiver') {
          final cid = item['clientId']?.toString() ?? '';
          final cl = provider.clients.where((c) => c.id == cid).firstOrNull;
          final nn = provider.getCanonicalNurseName(item['newNurseName']?.toString() ?? '');
          final dt = DateTime.tryParse(item['effectiveDate']?.toString() ?? '') ?? DateTime.now();
          if (cl != null && nn.isNotEmpty) {
            mappedActions.add(AssistantAction(
              type: AssistantActionType.swapCaregiver,
              title: 'تبديل / تثبيت مقدم الخدمة',
              summary: 'حالة «${cl.name}» ← تعيين «$nn» من ${ArabicDateFmt.date.format(dt)}',
              affectsTreasury: false,
              params: {
                'clientId': cl.id,
                'clientName': cl.name,
                'oldNurseName': cl.nurseAssigned ?? '',
                'newNurseName': nn,
                'effectiveDate': dt.toIso8601String(),
                if (item['newNurseDailyPrice'] != null) 'newNurseDailyPrice': (item['newNurseDailyPrice'] as num).toDouble(),
                if (item['newClientDailyPrice'] != null) 'newClientDailyPrice': (item['newClientDailyPrice'] as num).toDouble(),
              },
            ));
          }
        } else if (t == 'adjustClientBalance') {
          final cid = item['clientId']?.toString() ?? '';
          final cl = provider.clients.where((c) => c.id == cid).firstOrNull;
          final tb = (item['targetBalance'] as num?)?.toDouble();
          if (cl != null && tb != null) {
            mappedActions.add(AssistantAction(
              type: AssistantActionType.adjustClientBalance,
              title: 'تصحيح رصيد العميل (بدون مساس بالخزينة)',
              summary: '«${cl.name}»: تعديل الرصيد إلى ${_fmtM(tb)}',
              affectsTreasury: false,
              params: {'clientId': cl.id, 'clientName': cl.name, 'targetBalance': tb},
            ));
          }
        } else if (t == 'adjustCaregiverBalance') {
          final nn = provider.getCanonicalNurseName(item['nurseName']?.toString() ?? '');
          final tb = (item['targetBalance'] as num?)?.toDouble();
          if (nn.isNotEmpty && tb != null) {
            mappedActions.add(AssistantAction(
              type: AssistantActionType.adjustCaregiverBalance,
              title: 'تصحيح حساب مقدم الخدمة (بدون مساس بالخزينة)',
              summary: '«$nn»: تعديل صافي المستحق إلى ${_fmtM(tb)}',
              affectsTreasury: false,
              params: {'nurseName': nn, 'targetBalance': tb},
            ));
          }
        } else if (t == 'cancelServiceDayNoBalanceIncrease') {
          final cid = item['clientId']?.toString() ?? '';
          final cl = provider.clients.where((c) => c.id == cid).firstOrNull;
          final dt = DateTime.tryParse(item['date']?.toString() ?? '');
          if (cl != null && dt != null) {
            mappedActions.add(AssistantAction(
              type: AssistantActionType.cancelServiceDayNoBalanceIncrease,
              title: 'إلغاء يوم خدمة بدون زيادة رصيد العميل',
              summary: 'إلغاء ${ArabicDateFmt.date.format(dt)} لـ «${cl.name}»',
              affectsTreasury: false,
              params: {'clientId': cl.id, 'clientName': cl.name, 'date': dt.toIso8601String()},
            ));
          }
        }
      }

      if (reply.isNotEmpty || mappedActions.isNotEmpty) {
        return AssistantMessage(
          id: 'msg_${DateTime.now().microsecondsSinceEpoch}',
          isUser: false,
          text: reply.isNotEmpty ? reply : 'جهّزتلك خطة التعديل، راجعها واضغط تنفيذ.',
          timestamp: DateTime.now(),
          proposedActions: mappedActions,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
