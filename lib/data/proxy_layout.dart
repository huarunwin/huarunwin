// SPDX-License-Identifier: GPL-3.0-only
// FlClash 0.9.7 grid.dart, adapted 2026-12-27. See assets/licenses/flclash.txt.
import 'package:shared_preferences/shared_preferences.dart';

enum ProxyCard {
  status('状态'),
  speed('网络速度'),
  mode('出站模式'),
  vpn('VPN'),
  takeover('网络接管'),
  services('服务状态'),
  profiles('配置'),
  groups('策略组'),
  connections('连接统计'),
  address('内网 IP'),
  memory('内存信息'),
  traffic('流量统计');

  const ProxyCard(this.label);
  final String label;

  bool get spansBothColumns => switch (this) {
    status || speed || mode || vpn || takeover => true,
    _ => false,
  };
}

/// Pair each half-width card with the first free slot, even past full rows.
List<List<ProxyCard>> proxyFlowRows(Iterable<ProxyCard> cards) {
  final rows = <List<ProxyCard>>[];
  List<ProxyCard>? pending;
  for (final card in cards) {
    if (card.spansBothColumns) {
      rows.add([card]);
    } else if (pending != null) {
      pending.add(card);
      pending = null;
    } else {
      pending = [card];
      rows.add(pending);
    }
  }
  return rows;
}

class ProxyLayout {
  const ProxyLayout({required this.android, required this.grid});

  final bool android;
  final bool grid;

  static const _slots = [
    ProxyCard.address,
    ProxyCard.profiles,
    ProxyCard.services,
    ProxyCard.memory,
    ProxyCard.traffic,
  ];

  List<ProxyCard> get options => grid
      ? _slots
      : ProxyCard.values
            .where(
              (card) => card != (android ? ProxyCard.takeover : ProxyCard.vpn),
            )
            .toList();

  List<ProxyCard> get defaults => grid
      ? _slots.take(4).toList()
      : [
          ProxyCard.status,
          ProxyCard.speed,
          ProxyCard.mode,
          if (!android) ...[
            ProxyCard.takeover,
            ProxyCard.address,
            ProxyCard.services,
          ],
          ProxyCard.profiles,
          ProxyCard.groups,
          if (!android) ProxyCard.connections,
        ];

  String get preferenceKey => grid ? 'proxy.gridSlots' : 'proxy.cards';

  List<ProxyCard> read(SharedPreferences preferences) {
    final saved = preferences.get(preferenceKey);
    if (saved is! List) return defaults;
    final available = {for (final card in options) card.name: card};
    final cards = <ProxyCard>{for (final name in saved) ?available[name]};
    if (grid) return {...cards, ..._slots}.take(4).toList();
    // The status card owns the only start/stop control.
    if (!cards.contains(ProxyCard.status)) return defaults;
    return cards.toList();
  }

  Future<bool> save(SharedPreferences preferences, List<ProxyCard> cards) =>
      preferences.setStringList(preferenceKey, [
        for (final card in cards) card.name,
      ]);
}
