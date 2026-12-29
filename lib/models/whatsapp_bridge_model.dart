class WhatsAppSessionStatus {
  final String userId; // 'wahdan' | 'shimaa' | 'zezo'
  final String displayName;
  final String status; // 'disconnected' | 'connecting' | 'qr' | 'connected'
  final String phone;
  final String qrDataUrl;
  final String lastError;
  final int updatedAt;

  const WhatsAppSessionStatus({
    required this.userId,
    required this.displayName,
    this.status = 'disconnected',
    this.phone = '',
    this.qrDataUrl = '',
    this.lastError = '',
    this.updatedAt = 0,
  });

  bool get isConnected => status == 'connected';
  bool get hasQr => status == 'qr' && qrDataUrl.isNotEmpty;
  bool get isConnecting => status == 'connecting';

  factory WhatsAppSessionStatus.fromMap(String fallbackUserId, Map<String, dynamic> map) {
    final uid = (map['userId']?.toString() ?? fallbackUserId).toLowerCase().trim();
    return WhatsAppSessionStatus(
      userId: uid,
      displayName: map['displayName']?.toString() ?? _defaultName(uid),
      status: map['status']?.toString() ?? 'disconnected',
      phone: map['phone']?.toString() ?? '',
      qrDataUrl: map['qrDataUrl']?.toString() ?? '',
      lastError: map['lastError']?.toString() ?? '',
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  static String _defaultName(String uid) {
    switch (uid) {
      case 'wahdan':
        return 'أ/ وهدان';
      case 'shimaa':
        return 'أ/ شيماء';
      case 'zezo':
        return 'أ/ زيزو';
      default:
        return uid;
    }
  }
}

class WhatsAppAvailableGroup {
  final String jid;
  final String subject;
  final int size;
  final String ownerUserId;
  final int updatedAt;

  const WhatsAppAvailableGroup({
    required this.jid,
    required this.subject,
    this.size = 0,
    this.ownerUserId = '',
    this.updatedAt = 0,
  });

  factory WhatsAppAvailableGroup.fromMap(Map<String, dynamic> map) {
    return WhatsAppAvailableGroup(
      jid: map['jid']?.toString() ?? '',
      subject: map['subject']?.toString() ?? '',
      size: (map['size'] as num?)?.toInt() ?? 0,
      ownerUserId: map['ownerUserId']?.toString() ?? '',
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class WhatsAppGroupRoom {
  final String id; // e.g. 'wag_xxxxx'
  final String name;
  final String groupJid;
  final bool twoWaySync;
  final List<String> autoNotifyCategories;
  final String addedBy;
  final String createdAt;

  const WhatsAppGroupRoom({
    required this.id,
    required this.name,
    required this.groupJid,
    this.twoWaySync = true,
    this.autoNotifyCategories = const [],
    this.addedBy = '',
    this.createdAt = '',
  });

  WhatsAppGroupRoom copyWith({
    String? name,
    bool? twoWaySync,
    List<String>? autoNotifyCategories,
  }) {
    return WhatsAppGroupRoom(
      id: id,
      name: name ?? this.name,
      groupJid: groupJid,
      twoWaySync: twoWaySync ?? this.twoWaySync,
      autoNotifyCategories: autoNotifyCategories ?? this.autoNotifyCategories,
      addedBy: addedBy,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'groupJid': groupJid,
      'twoWaySync': twoWaySync,
      'autoNotifyCategories': autoNotifyCategories,
      'addedBy': addedBy,
      'createdAt': createdAt,
    };
  }

  factory WhatsAppGroupRoom.fromMap(Map<String, dynamic> map) {
    final catsRaw = map['autoNotifyCategories'];
    final List<String> cats = catsRaw is List
        ? catsRaw.map((e) => e.toString()).toList()
        : const [];
    return WhatsAppGroupRoom(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'جروب واتساب',
      groupJid: map['groupJid']?.toString() ?? '',
      twoWaySync: map['twoWaySync'] != false,
      autoNotifyCategories: cats,
      addedBy: map['addedBy']?.toString() ?? '',
      createdAt: map['createdAt']?.toString() ?? '',
    );
  }
}

class WhatsAppBridgeState {
  final int bridgeHeartbeatAt;
  final bool whitelistOnly;
  final Map<String, WhatsAppSessionStatus> sessions;
  final List<WhatsAppAvailableGroup> availableGroups;
  final List<WhatsAppGroupRoom> groupRooms;

  const WhatsAppBridgeState({
    this.bridgeHeartbeatAt = 0,
    this.whitelistOnly = true,
    this.sessions = const {},
    this.availableGroups = const [],
    this.groupRooms = const [],
  });

  factory WhatsAppBridgeState.empty() => const WhatsAppBridgeState();

  bool get isBridgeOnline {
    if (bridgeHeartbeatAt <= 0) return false;
    final ageMs = DateTime.now().millisecondsSinceEpoch - bridgeHeartbeatAt;
    return ageMs < 90000;
  }

  int get connectedSessionsCount =>
      sessions.values.where((s) => s.isConnected).length;

  WhatsAppSessionStatus sessionFor(String username) {
    final key = username.toLowerCase().trim();
    return sessions[key] ??
        WhatsAppSessionStatus(
          userId: key,
          displayName: WhatsAppSessionStatus.fromMap(key, const {}).displayName,
        );
  }

  factory WhatsAppBridgeState.fromMap(Map<String, dynamic>? map) {
    if (map == null) return WhatsAppBridgeState.empty();

    final Map<String, WhatsAppSessionStatus> sessMap = {};
    final rawSessions = map['sessions'];
    if (rawSessions is Map) {
      rawSessions.forEach((k, v) {
        if (v is Map) {
          final key = k.toString().toLowerCase().trim();
          sessMap[key] = WhatsAppSessionStatus.fromMap(key, Map<String, dynamic>.from(v));
        }
      });
    }

    final List<WhatsAppAvailableGroup> avail = [];
    final rawAvail = map['availableGroups'];
    final availIter = rawAvail is List
        ? rawAvail
        : (rawAvail is Map ? rawAvail.values.toList() : const []);
    for (final item in availIter) {
      if (item is Map) {
        final g = WhatsAppAvailableGroup.fromMap(Map<String, dynamic>.from(item));
        if (g.jid.isNotEmpty) avail.add(g);
      }
    }
    avail.sort((a, b) => a.subject.compareTo(b.subject));

    final List<WhatsAppGroupRoom> rooms = [];
    final rawRooms = map['groupRooms'];
    final roomsIter = rawRooms is List
        ? rawRooms
        : (rawRooms is Map ? rawRooms.values.toList() : const []);
    for (final item in roomsIter) {
      if (item is Map) {
        final r = WhatsAppGroupRoom.fromMap(Map<String, dynamic>.from(item));
        if (r.id.isNotEmpty && r.groupJid.isNotEmpty) rooms.add(r);
      }
    }

    return WhatsAppBridgeState(
      bridgeHeartbeatAt: (map['bridgeHeartbeatAt'] as num?)?.toInt() ?? 0,
      whitelistOnly: map['whitelistOnly'] != false,
      sessions: sessMap,
      availableGroups: avail,
      groupRooms: rooms,
    );
  }
}
