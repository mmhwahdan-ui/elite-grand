class EstablishmentDebtTransaction {
  final String id;
  final DateTime date;
  /// 'shimaa' | 'zezo'
  final String partnerUsername;
  final String partnerName;
  /// 'payment' (سداد) | 'addition' (إضافة على المديونية)
  final String type;
  final double amount;
  /// 'from_distribution' (من التوزيع) | 'direct_transfer' (تحويل مباشر)
  final String method;
  final String monthLabel;
  final String notes;

  EstablishmentDebtTransaction({
    required this.id,
    required this.date,
    required this.partnerUsername,
    required this.partnerName,
    this.type = 'payment',
    required this.amount,
    this.method = 'from_distribution',
    this.monthLabel = '',
    this.notes = '',
  });

  String get typeArabic => type == 'addition' ? 'إضافة على المديونية' : 'سداد';

  String get methodArabic =>
      method == 'from_distribution' ? 'من التوزيع' : 'تحويل مباشر';

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'partnerUsername': partnerUsername,
        'partnerName': partnerName,
        'type': type,
        'amount': amount,
        'method': method,
        'monthLabel': monthLabel,
        'notes': notes,
      };

  factory EstablishmentDebtTransaction.fromMap(Map<String, dynamic> map) {
    return EstablishmentDebtTransaction(
      id: map['id']?.toString() ?? '',
      date: map['date'] != null
          ? DateTime.tryParse(map['date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      partnerUsername: map['partnerUsername']?.toString() ?? 'shimaa',
      partnerName: map['partnerName']?.toString() ?? '',
      type: map['type']?.toString() ?? 'payment',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      method: map['method']?.toString() ?? 'from_distribution',
      monthLabel: map['monthLabel']?.toString() ?? '',
      notes: map['notes']?.toString() ?? '',
    );
  }
}

class EstablishmentDebtLedger {
  final String creditorName;
  final double shimaaPrincipal;
  final double zezoPrincipal;
  final List<EstablishmentDebtTransaction> transactions;

  const EstablishmentDebtLedger({
    this.creditorName = 'م. محمد وهدان',
    this.shimaaPrincipal = 64000.0,
    this.zezoPrincipal = 32000.0,
    this.transactions = const [],
  });

  static EstablishmentDebtLedger defaultSeeded() {
    return EstablishmentDebtLedger(
      creditorName: 'م. محمد وهدان',
      shimaaPrincipal: 64000.0,
      zezoPrincipal: 32000.0,
      transactions: [
        EstablishmentDebtTransaction(
          id: 'est_20260923_sh',
          date: DateTime(2026, 9, 23),
          partnerUsername: 'shimaa',
          partnerName: 'أ/ شيماء',
          type: 'payment',
          amount: 3500,
          method: 'from_distribution',
          monthLabel: 'سبتمبر',
          notes: 'خصم من توزيع أرباح سبتمبر',
        ),
        EstablishmentDebtTransaction(
          id: 'est_20260923_zz',
          date: DateTime(2026, 9, 23),
          partnerUsername: 'zezo',
          partnerName: 'أ/ محمد عبدالعزيز',
          type: 'payment',
          amount: 1500,
          method: 'from_distribution',
          monthLabel: 'سبتمبر',
          notes: 'خصم من توزيع أرباح سبتمبر',
        ),
        EstablishmentDebtTransaction(
          id: 'est_20261023_zz',
          date: DateTime(2026, 10, 23),
          partnerUsername: 'zezo',
          partnerName: 'أ/ محمد عبدالعزيز',
          type: 'payment',
          amount: 1000,
          method: 'from_distribution',
          monthLabel: 'أكتوبر',
          notes: 'خصم من توزيع أرباح أكتوبر',
        ),
        EstablishmentDebtTransaction(
          id: 'est_20261123_sh',
          date: DateTime(2026, 11, 23),
          partnerUsername: 'shimaa',
          partnerName: 'أ/ شيماء',
          type: 'payment',
          amount: 1812,
          method: 'from_distribution',
          monthLabel: 'نوفمبر',
          notes: 'خصم من توزيع أرباح نوفمبر',
        ),
        EstablishmentDebtTransaction(
          id: 'est_20261123_zz',
          date: DateTime(2026, 11, 23),
          partnerUsername: 'zezo',
          partnerName: 'أ/ محمد عبدالعزيز',
          type: 'payment',
          amount: 1500,
          method: 'from_distribution',
          monthLabel: 'نوفمبر',
          notes: 'خصم من توزيع أرباح نوفمبر',
        ),
      ],
    );
  }

  double principalFor(String partnerUsername) {
    if (partnerUsername == 'shimaa') return shimaaPrincipal;
    if (partnerUsername == 'zezo') return zezoPrincipal;
    return 0.0;
  }

  double paidFor(String partnerUsername) {
    return transactions
        .where((t) => t.partnerUsername == partnerUsername && t.type == 'payment')
        .fold(0.0, (s, t) => s + t.amount);
  }

  double additionsFor(String partnerUsername) {
    return transactions
        .where((t) => t.partnerUsername == partnerUsername && t.type == 'addition')
        .fold(0.0, (s, t) => s + t.amount);
  }

  double remainingFor(String partnerUsername) {
    final rem = principalFor(partnerUsername) +
        additionsFor(partnerUsername) -
        paidFor(partnerUsername);
    return rem < 0 ? 0.0 : rem;
  }

  double paidRatioFor(String partnerUsername) {
    final total = principalFor(partnerUsername) + additionsFor(partnerUsername);
    if (total <= 0) return 0.0;
    return (paidFor(partnerUsername) / total).clamp(0.0, 1.0);
  }

  /// السداد المسجل بطريقة 'from_distribution' بنفس تاريخ التوزيع
  double distributionDeductionOnDate(String partnerUsername, DateTime settlementDate) {
    return transactions.where((t) {
      if (t.partnerUsername != partnerUsername) return false;
      if (t.type != 'payment' || t.method != 'from_distribution') return false;
      final dl = t.date.toLocal();
      return dl.year == settlementDate.year &&
          dl.month == settlementDate.month &&
          dl.day == settlementDate.day;
    }).fold(0.0, (s, t) => s + t.amount);
  }

  double get totalPrincipal => shimaaPrincipal + zezoPrincipal;
  double get totalPaid => paidFor('shimaa') + paidFor('zezo');
  double get totalAdditions => additionsFor('shimaa') + additionsFor('zezo');
  double get totalRemaining => remainingFor('shimaa') + remainingFor('zezo');

  Map<String, dynamic> toMap() => {
        'creditorName': creditorName,
        'partners': {
          'shimaa': {'name': 'أ/ شيماء', 'principal': shimaaPrincipal},
          'zezo': {'name': 'أ/ محمد عبدالعزيز', 'principal': zezoPrincipal},
        },
        'transactions': transactions.map((t) => t.toMap()).toList(),
      };

  factory EstablishmentDebtLedger.fromMap(Map<String, dynamic>? map) {
    if (map == null) return defaultSeeded();
    final partners = map['partners'] is Map ? Map<String, dynamic>.from(map['partners']) : {};
    final sh = partners['shimaa'] is Map ? Map<String, dynamic>.from(partners['shimaa']) : {};
    final zz = partners['zezo'] is Map ? Map<String, dynamic>.from(partners['zezo']) : {};
    final txList = (map['transactions'] is List)
        ? (map['transactions'] as List)
            .whereType<Map>()
            .map((e) => EstablishmentDebtTransaction.fromMap(Map<String, dynamic>.from(e)))
            .toList()
        : <EstablishmentDebtTransaction>[];

    return EstablishmentDebtLedger(
      creditorName: map['creditorName']?.toString() ?? 'م. محمد وهدان',
      shimaaPrincipal: (sh['principal'] as num?)?.toDouble() ?? 64000.0,
      zezoPrincipal: (zz['principal'] as num?)?.toDouble() ?? 32000.0,
      transactions: txList,
    );
  }

  EstablishmentDebtLedger copyWith({
    double? shimaaPrincipal,
    double? zezoPrincipal,
    List<EstablishmentDebtTransaction>? transactions,
  }) {
    return EstablishmentDebtLedger(
      creditorName: creditorName,
      shimaaPrincipal: shimaaPrincipal ?? this.shimaaPrincipal,
      zezoPrincipal: zezoPrincipal ?? this.zezoPrincipal,
      transactions: transactions ?? this.transactions,
    );
  }
}
