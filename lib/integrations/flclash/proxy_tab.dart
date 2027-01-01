import 'dart:async';
import 'dart:io';

import 'package:fl_clash/embedded.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show UncontrolledProviderScope;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/compact_navigation.dart';
import '../../onq/onq_measurement_store.dart';
import '../../onq/onq_probe_adapter.dart';

export 'package:fl_clash/embedded.dart' show EmbeddedTabs, PageLabel;

Future<void> exitDesktopProxy() => EmbeddedFlClash.exitDesktop();

const _channel = MethodChannel('win.huarun/flclash');

ProxyDashboard? createProxyTab({OnqMeasurementStore? onqStore}) {
  if (Platform.isAndroid) {
    final open = ValueNotifier(false);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') open.value = true;
    });
    unawaited(
      _channel.invokeMethod<bool>('consumeOpen').then((value) {
        if (value == true) open.value = true;
      }),
    );
    return (page: _ProxyTab(onqStore: onqStore), open: open);
  }
  if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
    return (page: _ProxyTab(onqStore: onqStore), open: null);
  }
  return null;
}

typedef ProxyDashboard = ({Widget page, ValueNotifier<bool>? open});

bool resumeProxy(SharedPreferences prefs) => EmbeddedFlClash.canResume(prefs);

class ProxyViewport extends StatelessWidget {
  const ProxyViewport({
    super.key,
    required this.active,
    required this.sidebar,
    required this.dock,
    this.tabs,
    this.banner,
    required this.child,
  });

  final EmbeddedTabs? tabs;
  final Widget? banner;
  final bool active;
  final Widget? sidebar;
  final Widget? dock;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final visible = active && (ModalRoute.isCurrentOf(context) ?? true);
    final inset = dock == null
        ? media.padding.bottom
        : CompactNavigation.insetOf(context);
    final control = sidebar ?? dock;
    final navigation = control == null
        ? null
        : Localizations.override(
            context: context,
            locale: Localizations.localeOf(context),
            child: MediaQuery(
              data: Platform.isMacOS && sidebar != null
                  ? media.removePadding(removeTop: true)
                  : media,
              child: Material(type: MaterialType.transparency, child: control),
            ),
          );
    return TickerMode(
      enabled: active,
      child: ExcludeFocus(
        excluding: !active,
        child: PrimaryScrollController.none(
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (_) => true,
            child: EmbeddedNavigation(
              visible: visible,
              tabs: tabs,
              frame: (page) => _ProxyHome(
                sidebar: sidebar == null ? null : navigation,
                dock: dock == null ? null : navigation,
                inset: inset,
                child: Column(
                  children: [
                    if (banner != null)
                      Localizations.override(context: context, child: banner!),
                    Expanded(child: page),
                  ],
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProxyHome extends StatelessWidget {
  const _ProxyHome({
    required this.sidebar,
    required this.dock,
    required this.inset,
    required this.child,
  });

  final Widget? sidebar;
  final Widget? dock;
  final double inset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Row(
          children: [
            if (sidebar case final bar?)
              SafeArea(top: false, right: false, child: bar),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => MediaQuery(
                  data: data.copyWith(
                    size: constraints.biggest,
                    padding: data.padding.copyWith(
                      left: sidebar == null ? data.padding.left : 0,
                      bottom: inset,
                    ),
                  ),
                  child: child,
                ),
              ),
            ),
          ],
        ),
        if (dock case final bar?)
          Positioned(left: 0, right: 0, bottom: 0, child: bar),
      ],
    );
  }
}

class _ProxyTab extends StatefulWidget {
  const _ProxyTab({this.onqStore});

  final OnqMeasurementStore? onqStore;

  @override
  State<_ProxyTab> createState() => _ProxyTabState();
}

class _ProxyTabState extends State<_ProxyTab> {
  Widget? _page;
  bool _closed = false;
  bool _directoryBusy = false;
  bool _starting = false;
  int _generation = 0;
  EmbeddedPalette? _palette;
  OnqProbeAdapter? _onqAdapter;
  late final EmbeddedFlClash _session = EmbeddedFlClash(
    caBundleAsset: 'assets/proxy/ca-certificates.crt',
    versionAsset: 'third_party/FlClash/pubspec.yaml',
    clearDataTip: '将删除代理模块的配置、设置和本地记录，保留华润赢其他数据。清理后可重新打开代理。',
    clearPreferencesTip: '代理设置无法读取。要重置代理设置吗？订阅文件和其他业务数据会保留。',
    onWindowReady: (ready) {
      if (Platform.isMacOS) {
        unawaited(
          const MethodChannel('win.huarun/window')
              .invokeMethod<void>('proxyWindowReady', ready),
        );
      }
    },
    onExit: _close,
  );

  void _close() {
    if (!mounted || _closed) return;
    _generation++;
    _onqAdapter?.detach();
    _onqAdapter = null;
    setState(() {
      _page = null;
      _closed = true;
      _starting = false;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final colors = Theme.of(context).colorScheme;
    final first = _palette == null;
    final palette = (
      brightness: colors.brightness,
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      primaryContainer: colors.primaryContainer,
      onPrimaryContainer: colors.onPrimaryContainer,
      surface: colors.surface,
      onSurface: colors.onSurface,
      onSurfaceVariant: colors.onSurfaceVariant,
      surfaceBright: colors.surfaceBright,
      surfaceContainerLowest: colors.surfaceContainerLowest,
      surfaceContainerLow: colors.surfaceContainerLow,
      surfaceContainer: colors.surfaceContainer,
      surfaceContainerHigh: colors.surfaceContainerHigh,
      surfaceContainerHighest: colors.surfaceContainerHighest,
    );
    if (_palette == palette) return;
    _palette = palette;
    if (first) {
      unawaited(_start());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_closed) _session.updatePalette(_palette!);
      });
    }
  }

  Future<void> _start() async {
    if (_starting) return;
    final generation = ++_generation;
    setState(() {
      _starting = true;
      _directoryBusy = false;
      _closed = false;
    });
    try {
      final page = await _session.initialize(_palette!);
      if (mounted && generation == _generation) {
        final store = widget.onqStore;
        if (store != null && page is UncontrolledProviderScope) {
          _onqAdapter = OnqProbeAdapter(store: store)..attach(page.container);
        }
        setState(() {
          _page = page;
          _starting = false;
        });
      }
    } on EmbeddedDirectoryBusy {
      if (mounted) setState(() => _directoryBusy = true);
    } catch (_) {
      if (mounted && generation == _generation) _close();
    }
  }

  @override
  void dispose() {
    _onqAdapter?.detach();
    _onqAdapter = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _page ??
        EmbeddedRoot(
          child: SafeArea(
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
    if (_closed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_directoryBusy ? '代理数据目录暂不可用，请检查其他华润赢实例后重试。' : '代理已关闭'),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.refresh),
            label: const Text('重新打开代理'),
          ),
        ],
      );
    }
    return const CircularProgressIndicator();
  }
}
