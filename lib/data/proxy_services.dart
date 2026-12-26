import 'package:shared_preferences/shared_preferences.dart';

const serviceNames = {
  'google': 'Google',
  'github': 'GitHub',
  'youtube': 'YouTube',
  'chatgpt': 'ChatGPT',
  'claude': 'Claude',
  'gemini': 'Gemini',
  'netflix': 'Netflix',
  'disney-plus': 'Disney+',
  'prime-video': 'Prime Video',
  'spotify': 'Spotify',
  'tiktok': 'TikTok',
  'discord': 'Discord',
  'bilibili': 'Bilibili',
};

/// One ordered list stores both choices so an interrupted save cannot split them.
/// A leading '!' marks a disabled service. IDs are fixed by the pinned core.
class ProxyServiceLayout {
  ProxyServiceLayout(this.order, this.disabled);

  factory ProxyServiceLayout.read(SharedPreferences preferences) {
    final values = preferences.get(_key);
    final order = <String>{};
    final disabled = <String>{};
    if (values is List) {
      for (final value in values.whereType<String>()) {
        final id = value.startsWith('!') ? value.substring(1) : value;
        if (!serviceNames.containsKey(id) || !order.add(id)) continue;
        if (id != value) disabled.add(id);
      }
    }
    order.addAll(serviceNames.keys);
    if (disabled.length == order.length) disabled.remove(order.first);
    return ProxyServiceLayout(order.toList(), disabled);
  }

  static const _key = 'proxy.serviceOrder';
  final List<String> order;
  final Set<String> disabled;
  List<String> get enabled =>
      order.where((id) => !disabled.contains(id)).toList();

  Future<bool> save(SharedPreferences preferences) => preferences.setStringList(
    _key,
    [for (final id in order) disabled.contains(id) ? '!$id' : id],
  );
}
