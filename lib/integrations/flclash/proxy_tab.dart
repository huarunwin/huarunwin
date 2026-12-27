import 'dart:async';
import 'dart:io';

import 'package:fl_clash/embedded.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/page_components.dart';

const _channel = MethodChannel('win.huarun/flclash');

ProxyDashboard? createProxyTab() {
  if (Platform.isAndroid) {
    final connected = ValueNotifier(false);
    final open = ValueNotifier(false);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') open.value = true;
    });
    unawaited(
      _channel.invokeMethod<bool>('consumeOpen').then((value) {
        if (value == true) open.value = true;
      }),
    );
    return (
      page: _ProxyTab(connected: connected),
      connected: connected,
      open: open,
    );
  }
  return null;
}

/// Navigation observes only the connection, not per-second dashboard metrics.
typedef ProxyDashboard = ({
  Widget page,
  ValueListenable<bool>? connected,
  ValueNotifier<bool>? open,
});

bool resumeProxy(SharedPreferences prefs) => EmbeddedFlClash.canResume(prefs);

class _ProxyTab extends StatefulWidget {
  const _ProxyTab({required this.connected});
  final ValueNotifier<bool> connected;

  @override
  State<_ProxyTab> createState() => _ProxyTabState();
}

class _ProxyTabState extends State<_ProxyTab> {
  Widget? _page;
  String? _problem;
  late final EmbeddedFlClash _session = EmbeddedFlClash(
    onConnected: (value) => widget.connected.value = value,
    onExit: () {
      if (!mounted) return;
      widget.connected.value = false;
      setState(() {
        _page = null;
        _problem = '代理已关闭。请重新启动华润赢后再打开代理。';
      });
    },
  );

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final page = await _session.initialize();
      if (mounted) setState(() => _page = page);
    } catch (_) {
      if (mounted) {
        setState(() => _problem = '代理初始化失败，请重启华润赢后重试。');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: PageBottomInset.of(context)),
      child:
          _page ??
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _startupContent(),
              ),
            ),
          ),
    );
  }

  Widget _startupContent() {
    if (_problem case final message?) return Text(message);
    return const CircularProgressIndicator();
  }
}
