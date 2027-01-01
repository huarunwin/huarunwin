import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../data/models.dart';
import '../data/catalog_filters.dart';
import '../data/site_parser.dart';
import '../integrations/flclash/proxy_tab.dart'
    show EmbeddedTabs, PageLabel, ProxyDashboard, ProxyViewport, resumeProxy;
import '../services/app_controller.dart';
import '../services/app_library.dart';
import '../services/download_platform.dart';
import '../services/downloads.dart';
import 'components.dart';
import 'catalog_controls.dart';
import 'detail.dart';
import 'app_library_page.dart';
import 'settings.dart';
import 'theme.dart';
import 'app_download_button.dart';
import 'mac_window.dart';
import 'site_page.dart';
import 'local_search.dart';
import 'sidebar.dart';
import 'compact_navigation.dart';
import 'navigation_icon.dart';
import 'navigation_mode.dart';
import 'page_components.dart';
import '../onq/onq_measurement_store.dart';
import '../onq/onq_quality_page.dart';
import '../onq/onq_panels.dart';

export '../integrations/flclash/proxy_tab.dart' show ProxyDashboard;

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.downloads,
    this.libraryRequests,
    this.proxyDashboard,
    this.onqStore,
  });
  final AppController controller;
  final DownloadManager downloads;
  final Listenable? libraryRequests;
  final ProxyDashboard? proxyDashboard;
  final OnqMeasurementStore? onqStore;
  @override
  State<HomePage> createState() => _HomePageState();
}

enum _Section {
  discover,
  library,
  vps,
  airport,
  proxy,
  settings,
  other,
  proxies,
  profiles,
  requests,
  logs,
  usage,
  quality,
  resources,
  dns;

  PageLabel? get page => switch (this) {
    proxy => PageLabel.dashboard,
    settings => PageLabel.tools,
    proxies => PageLabel.proxies,
    profiles => PageLabel.profiles,
    requests => PageLabel.requests,
    logs => PageLabel.logs,
    usage => PageLabel.usage,
    resources => PageLabel.resources,
    dns => PageLabel.dns,
    _ => null,
  };

  static _Section fromPage(PageLabel page) =>
      values.firstWhere((section) => section.page == page);
}

class _HomePageState extends State<HomePage> {
  static const _proxyIcon = NavigationIcon.cat(key: ValueKey('nav-proxy-cat'));
  static const _modeKey = 'navigationMode';
  HomeNavigationMode _mode = HomeNavigationMode.regular;
  bool _wide = false;
  bool get _showProxyTabs => _hasProxy && (_wide || _priority);
  bool get _priority => _hasProxy && _mode == HomeNavigationMode.proxyFirst;
  String get _lastTabKey => _priority ? 'lastProxyHomeTab' : 'lastHomeTab';
  List<PageLabel>? _pages;
  bool get _proxyActive =>
      section == _Section.proxy ||
      (_showProxyTabs &&
          section.page != null &&
          (section != _Section.settings || _pages != null));
  _Section get _destination =>
      _priority && !_wide && _isMobileContent ? _Section.discover : section;
  static const _proxyDestinations = {
    _Section.proxy: NavigationDestination(icon: _proxyIcon, label: '仪表盘'),
    _Section.proxies: NavigationDestination(
      icon: Icon(Icons.hub_outlined),
      label: '代理',
    ),
    _Section.profiles: NavigationDestination(
      icon: Icon(Icons.description_outlined),
      label: '配置',
    ),
    _Section.requests: NavigationDestination(
      icon: Icon(Icons.swap_vert_rounded),
      label: '请求',
    ),
    _Section.logs: NavigationDestination(
      icon: Icon(Icons.receipt_long_outlined),
      label: '日志',
    ),
    _Section.usage: NavigationDestination(
      icon: Icon(Icons.bar_chart_rounded),
      label: '流量统计',
    ),
    _Section.resources: NavigationDestination(
      icon: Icon(Icons.folder_outlined),
      label: '资源',
    ),
    _Section.dns: NavigationDestination(
      icon: Icon(Icons.dns_outlined),
      label: 'DNS',
    ),
  };
  Map<_Section, NavigationDestination> get _primaryPages {
    final pages =
        _pages ??
        [
          PageLabel.dashboard,
          PageLabel.profiles,
          if (_wide) PageLabel.requests,
        ];
    return {
      for (final tab in pages.map(_Section.fromPage))
        if (tab != _Section.settings) tab: _proxyDestinations[tab]!,
    };
  }

  static const _homeTabs = {
    _Section.discover,
    _Section.vps,
    _Section.airport,
    _Section.proxy,
    _Section.settings,
  };
  _Section section = _Section.discover;
  _Section _beforeLibrary = _Section.discover;
  bool _proxyVisited = false;
  bool get _hasProxy =>
      widget.proxyDashboard != null &&
      defaultTargetPlatform != TargetPlatform.iOS;
  String sitePath = '/vps';
  String query = '', source = '全部';
  String core = '全部', price = '全部';
  ApplicationType? applicationType;
  bool _siteSearch = false;
  final _searchFocus = FocusNode();
  final _searchResults = GlobalKey<SiteSearchResultsState>();
  bool get _searchesAllApplications =>
      applicationType == null && query.trim().isNotEmpty;
  bool get _usesClientFilters =>
      !_siteSearch &&
      !_searchesAllApplications &&
      (applicationType == null || applicationType == ApplicationType.client);
  CatalogDevice? get device => _usesClientFilters
      ? CatalogDevice.fromLabel(widget.controller.catalogPlatform)
      : null;
  String get platform => _usesClientFilters && device == null
      ? widget.controller.catalogPlatform
      : '全部';
  CatalogSort sort = CatalogSort.comprehensive;
  ProjectOrder projectOrder = ProjectOrder.earliest;
  CatalogStarPeriod starPeriod = CatalogStarPeriod.week;
  CatalogStarMetric starMetric = CatalogStarMetric.count;
  late bool _sidebarExpanded;
  int _mobileTab = 0;
  final _directoriesKey = GlobalKey(debugLabel: 'home-directories');
  final _vpsKey = GlobalKey<SitePageState>();
  final _airportKey = GlobalKey<SitePageState>();
  final _visitedMobileTabs = <int>{0};
  String _historyPath = '/people';
  bool _libraryVisited = false;
  LibrarySection _librarySection = LibrarySection.all;
  int _librarySelectionRevision = 0;
  static const _mobilePaths = ['/', '/vps', '/jichang', '/feed', '/people'];
  static const _historySections = {
    '/people': '人物',
    '/history/protocols': '协议',
    '/history/cores': '内核',
    '/history/apps': '应用',
    '/articles': '文章',
  };
  bool get _isMobileContent =>
      section == _Section.discover ||
      section == _Section.vps ||
      section == _Section.airport ||
      section == _Section.other &&
          (_mobilePaths.contains(sitePath) ||
              _historySections.containsKey(sitePath));
  bool get _usesMobileTabs {
    final width = MediaQuery.sizeOf(context).width;
    return width < 900 &&
        (defaultTargetPlatform != TargetPlatform.iOS ||
            width < compactLayoutBreakpoint);
  }

  int _filterRun = 0;
  late int _sourceRevision;
  bool _sourceNeedsMetadata = false;
  final search = TextEditingController();
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_searchShortcut);
    _sourceRevision = widget.controller.sources.revision;
    widget.controller.addListener(_contentChanged);
    _sidebarExpanded =
        widget.controller.preferences.getBool('sidebarExpanded') ?? true;
    widget.libraryRequests?.addListener(_showDownloads);
    _proxyVisited =
        _hasProxy &&
        (defaultTargetPlatform != TargetPlatform.android ||
            resumeProxy(widget.controller.preferences));
    if (_hasProxy &&
        widget.controller.preferences.get(_modeKey) ==
            HomeNavigationMode.proxyFirst.name) {
      _mode = HomeNavigationMode.proxyFirst;
      _proxyVisited = true;
    }
    _restoreTab();
    _listenForProxyRequest();
    if (device != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadMetadata());
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wide = MediaQuery.sizeOf(context).width >= 900;
    if (_showProxyTabs && section == _Section.settings) _proxyVisited = true;
    if (!_wide && section == _Section.quality) section = _Section.settings;
    if (!_showProxyTabs) {
      _pages = null;
      section = _compactTab(section);
      _beforeLibrary = _compactTab(_beforeLibrary);
    }
  }

  _Section _compactTab(_Section tab) =>
      tab.page != null && tab != _Section.settings ? _Section.proxy : tab;

  void _restoreTab() {
    if (!_hasProxy && defaultTargetPlatform != TargetPlatform.android) return;
    if (_hasProxy && widget.proxyDashboard?.open?.value == true) {
      _activateTab(_Section.proxy);
      return;
    }
    final saved = widget.controller.preferences.get(_lastTabKey);
    final tab = _Section.values.where((tab) {
      if (tab.name != saved) return false;
      if (tab.page != null && tab != _Section.settings) return _hasProxy;
      return _homeTabs.contains(tab);
    }).firstOrNull;
    _activateTab(tab ?? (_priority ? _Section.proxy : _Section.discover));
  }

  void _rememberTab() {
    if ((!_hasProxy && defaultTargetPlatform != TargetPlatform.android) ||
        !(_homeTabs.contains(section) ||
            _showProxyTabs && section.page != null)) {
      return;
    }
    final prefs = widget.controller.preferences;
    if (prefs.get(_lastTabKey) != _destination.name) {
      unawaited(prefs.setString(_lastTabKey, _destination.name));
    }
  }

  void _changeMode(HomeNavigationMode mode) {
    if (!_hasProxy || mode == _mode) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _mode = mode;
      if (!_showProxyTabs) _pages = null;
      if (_showProxyTabs) _proxyVisited = true;
    });
    unawaited(widget.controller.preferences.setString(_modeKey, mode.name));
  }

  void _updatePages(List<PageLabel>? pages) {
    if (!mounted || !_showProxyTabs || listEquals(_pages, pages)) return;
    setState(() {
      _pages = pages;
      bool missing(_Section tab) =>
          tab.page != null &&
          tab != _Section.settings &&
          !(pages?.contains(tab.page) ?? false);
      if (missing(section)) section = _Section.proxy;
      if (missing(_beforeLibrary)) _beforeLibrary = _Section.proxy;
    });
  }

  void _listenForProxyRequest() {
    final open = widget.proxyDashboard?.open;
    open?.addListener(_showProxy);
    if (open?.value == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showProxy();
      });
    }
  }

  void _showProxy() {
    final open = widget.proxyDashboard?.open;
    if (!_hasProxy || open == null || !open.value) return;
    open.value = false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _selectTab(_Section.proxy, remember: false);
  }

  void _contentChanged() {
    if (!mounted) return;
    final controller = widget.controller;
    if (_sourceRevision != controller.sources.revision) {
      _sourceRevision = controller.sources.revision;
      _filterRun++;
      _sourceNeedsMetadata = true;
    }
    if (_sourceNeedsMetadata &&
        !controller.loading &&
        controller.snapshot != null) {
      _sourceNeedsMetadata = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadMetadata(refreshScopes: true));
      });
    }
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.proxyDashboard?.open != widget.proxyDashboard?.open) {
      oldWidget.proxyDashboard?.open?.removeListener(_showProxy);
      _listenForProxyRequest();
    }
    if (!_hasProxy && _proxyVisited) {
      _proxyVisited = false;
      _pages = null;
      _mode = HomeNavigationMode.regular;
      if (section.page != null && section != _Section.settings) {
        section = _Section.discover;
        _mobileTab = 0;
      }
      if (_beforeLibrary.page != null && _beforeLibrary != _Section.settings) {
        _beforeLibrary = _Section.discover;
      }
    }
    if (oldWidget.libraryRequests != widget.libraryRequests) {
      oldWidget.libraryRequests?.removeListener(_showDownloads);
      widget.libraryRequests?.addListener(_showDownloads);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_contentChanged);
      widget.controller.addListener(_contentChanged);
      _contentChanged();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_searchShortcut);
    widget.controller.removeListener(_contentChanged);
    widget.libraryRequests?.removeListener(_showDownloads);
    widget.proxyDashboard?.open?.removeListener(_showProxy);
    widget.controller.stopDateLoading();
    _searchFocus.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.controller, widget.downloads]),
    builder: (context, _) {
      final desktop = _wide;
      final mobileTabs = _usesMobileTabs;
      final standaloneLibrary =
          !desktop && _hasProxy && section == _Section.library;
      final floatingDock =
          !desktop &&
          !standaloneLibrary &&
          MediaQuery.viewInsetsOf(context).bottom == 0;
      final proxyActive = _proxyActive;
      final host = Scaffold(
        extendBody: floatingDock,
        body: PageBottomInset(
          inset: floatingDock ? CompactNavigation.insetOf(context) : 0,
          child: MediaQuery.removePadding(
            context: context,
            removeTop: hasMacWindowControls && desktop,
            removeBottom: floatingDock,
            child: PageSafeArea(
              bottom: !floatingDock,
              child: Row(
                children: [
                  if (desktop) _sidebar(context),
                  Expanded(
                    child: Builder(
                      builder: (context) => _contentPages(
                        context,
                        desktop,
                        mobileTabs: mobileTabs,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: floatingDock ? _navigation(mobileTabs) : null,
      );
      return PopScope(
        canPop: !standaloneLibrary,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && standaloneLibrary) _leaveLibrary();
        },
        child: IndexedStack(
          sizing: StackFit.expand,
          index: proxyActive ? 1 : 0,
          children: [
            TickerMode(
              enabled: !proxyActive,
              child: ExcludeFocus(excluding: proxyActive, child: host),
            ),
            if (_proxyVisited)
              ProxyViewport(
                active: proxyActive,
                banner: widget.onqStore == null
                    ? null
                    : OnqPromptListener(
                        store: widget.onqStore!,
                        host: context,
                        enabled:
                            section == _Section.proxy ||
                            section == _Section.proxies,
                        child: OnqInvite(
                          store: widget.onqStore!,
                          host: context,
                          compact: !desktop,
                          proxies: section == _Section.proxies,
                          openQuality: _openQuality,
                        ),
                      ),
                tabs: !_showProxyTabs
                    ? null
                    : EmbeddedTabs(
                        selected: section.page ?? PageLabel.dashboard,
                        wide: desktop,
                        onItems: _updatePages,
                        onSelected: (page) => _selectTab(
                          _Section.fromPage(page),
                          remember: false,
                        ),
                        settingsBuilder: _combinedSettings,
                      ),
                sidebar: desktop ? _sidebar(context) : null,
                dock: floatingDock ? _navigation(mobileTabs) : null,
                child: widget.proxyDashboard!.page,
              ),
          ],
        ),
      );
    },
  );

  Widget _navigation(bool mobileTabs) {
    final destinations = <_Section, NavigationDestination>{
      if (_priority) ..._primaryPages,
      _Section.discover: const NavigationDestination(
        icon: NavigationIcon.discovery(),
        label: '发现',
      ),
      if (!_hasProxy) _Section.library: _libraryDestination(),
      if (mobileTabs && !_priority) ...{
        _Section.vps: const NavigationDestination(
          icon: NavigationIcon.cloud(),
          label: 'VPS',
        ),
        _Section.airport: const NavigationDestination(
          icon: NavigationIcon.airplane(),
          label: '机场',
        ),
      },
      if (_hasProxy && !_priority)
        _Section.proxy: const NavigationDestination(
          icon: _proxyIcon,
          label: proxyNavigationLabel,
        ),
      _Section.settings: const NavigationDestination(
        icon: NavigationIcon.settings(),
        label: '设置',
      ),
    };
    final tabs = destinations.keys.toList();
    return CompactNavigation(
      selectedIndex: destinations.containsKey(_destination)
          ? tabs.indexOf(_destination)
          : 0,
      destinations: destinations.values.toList(),
      onSelected: (index) => _selectPrimary(tabs[index]),
    );
  }

  // Keep the same page tree across navigation layouts so resizing does not
  // discard a directory's search, filters, loaded pages or scroll position.
  Widget _contentPages(
    BuildContext context,
    bool desktop, {
    required bool mobileTabs,
  }) {
    final libraryIndex = _mobilePaths.length;
    final secondaryIndex = libraryIndex + 1;
    final activeIndex = switch (section) {
      _ when _proxyActive => null,
      _Section.library => libraryIndex,
      _ when _isMobileContent => _mobileTab,
      _ => secondaryIndex,
    };
    // The three directories share one slot. Other destinations keep their path IDs.
    final slots = [0, for (var i = 3; i <= secondaryIndex; i++) i];
    final activeSlot = activeIndex != null && activeIndex <= 2
        ? 0
        : activeIndex;
    return IndexedStack(
      index: activeSlot == null ? null : slots.indexOf(activeSlot),
      sizing: StackFit.expand,
      children: [
        for (final index in slots)
          TickerMode(
            enabled: index == activeSlot,
            child: ExcludeFocus(
              excluding: index != activeSlot,
              child: PrimaryScrollController.none(
                child: switch (index) {
                  0 => _directories(context, desktop, activeIndex),
                  _ when index == libraryIndex =>
                    _libraryVisited
                        ? AppLibraryPage(
                            controller: widget.controller,
                            manager: widget.downloads,
                            active: index == activeIndex,
                            onBack: !desktop && _hasProxy
                                ? _leaveLibrary
                                : null,
                            initialSection: _librarySection,
                            selectionRevision: _librarySelectionRevision,
                          )
                        : const SizedBox.shrink(),
                  _ when index == secondaryIndex => _secondaryPage(),
                  _ when !_visitedMobileTabs.contains(index) =>
                    const SizedBox.shrink(),
                  _ => SitePage(
                    key: ValueKey(
                      index == 4 ? _historyPath : _mobilePaths[index],
                    ),
                    url:
                        '${SiteRoutes.origin}${index == 4 ? _historyPath : _mobilePaths[index]}',
                    embedded: true,
                    active: index == activeIndex,
                    controller: widget.controller,
                    downloads: widget.downloads,
                    sectionNavigation: mobileTabs && index == 4
                        ? _historyNavigation()
                        : null,
                  ),
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _directories(BuildContext context, bool desktop, int? activeIndex) {
    final shared = _priority && !desktop;
    final selected = _mobileTab <= 2 ? _mobileTab : 0;
    final directories = IndexedStack(
      key: _directoriesKey,
      index: selected,
      sizing: StackFit.expand,
      children: [
        for (var index = 0; index < 3; index++)
          TickerMode(
            enabled: index == selected,
            child: ExcludeFocus(
              excluding: index != selected,
              child: _directory(context, desktop, index, activeIndex, shared),
            ),
          ),
      ],
    );
    if (!shared) return directories;
    final compact = MediaQuery.sizeOf(context).width < compactLayoutBreakpoint;
    final padding = compact ? 16.0 : 32.0;
    final inset = PageSafeArea.topInsetOf(context);
    return RefreshIndicator(
      edgeOffset: inset,
      // The outer view starts the drag, but the inner list receives overscroll.
      notificationPredicate: (notification) =>
          notification.depth == 0 ||
          (notification.depth == 1 &&
              notification is OverscrollNotification &&
              notification.metrics.axis == Axis.vertical),
      onRefresh: () async {
        switch (selected) {
          case 1:
            await _vpsKey.currentState?.refresh();
          case 2:
            await _airportKey.currentState?.refresh();
          default:
            await _refresh();
        }
      },
      child: NestedScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                padding,
                inset + (compact ? 16 : 34),
                padding,
                12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: '发现',
                    titleStyle: Theme.of(context).textTheme.headlineMedium,
                    actions: [_libraryAction()],
                  ),
                  _discoverTabs(selected),
                ],
              ),
            ),
          ),
        ],
        body: directories,
      ),
    );
  }

  Widget _directory(
    BuildContext context,
    bool desktop,
    int index,
    int? activeIndex,
    bool shared,
  ) {
    if (!_visitedMobileTabs.contains(index)) return const SizedBox.shrink();
    final page = index == 0
        ? _catalog(context, desktop, shared: shared)
        : KeyedSubtree(
            key: PageStorageKey(_mobilePaths[index]),
            child: SitePage(
              key: index == 1 ? _vpsKey : _airportKey,
              url: '${SiteRoutes.origin}${_mobilePaths[index]}',
              embedded: true,
              active: index == activeIndex,
              controller: widget.controller,
              downloads: widget.downloads,
              showCatalogHeader: !shared,
            ),
          );
    // Only the selected list participates in the shared header's scrolling.
    return Builder(
      builder: (context) => shared && index == _mobileTab
          ? PrimaryScrollController(
              controller: PrimaryScrollController.of(context),
              child: page,
            )
          : PrimaryScrollController.none(child: page),
    );
  }

  final _settingsStorage = PageStorageBucket();

  Widget _settings({Widget? tools}) => PageStorage(
    bucket: _settingsStorage,
    child: SettingsPage(
      key: const PageStorageKey('home-settings'),
      controller: widget.controller,
      downloads: widget.downloads,
      mode: _mode,
      wideNavigation: _wide,
      onModeChanged: _hasProxy ? _changeMode : null,
      hostContext: tools == null ? null : context,
      proxyTools: tools,
      onqStore: widget.onqStore,
      onQuality: _openQuality,
    ),
  );

  Widget _combinedSettings(BuildContext proxyContext, Widget tools) {
    final hostMedia = MediaQuery.of(context);
    final proxyMedia = MediaQuery.of(proxyContext);
    final inset = proxyMedia.padding.bottom;
    return Localizations.override(
      context: context,
      child: MediaQuery(
        data: proxyMedia.copyWith(textScaler: hostMedia.textScaler),
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: PageBottomInset(
            inset: inset,
            child: PageSafeArea(
              bottom: false,
              child: _settings(
                tools: Localizations.override(
                  context: proxyContext,
                  child: MediaQuery(data: proxyMedia, child: tools),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openQuality() {
    final store = widget.onqStore;
    if (store == null) return;
    if (_wide && _hasProxy) {
      _selectTab(_Section.quality);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => OnqQualityPage(
          store: store,
          openProxy: !_hasProxy
              ? null
              : () {
                  Navigator.pop(ctx);
                  _selectTab(_Section.proxy);
                },
        ),
      ),
    );
  }

  Widget _secondaryPage() => switch (section) {
    _Section.quality when widget.onqStore != null => OnqQualityPage(
      store: widget.onqStore!,
      embedded: true,
      openProxy: () => _selectTab(
        _primaryPages.containsKey(_Section.proxies)
            ? _Section.proxies
            : _Section.proxy,
      ),
    ),
    _Section.settings when !_proxyActive => _settings(),
    _Section.other when !_isMobileContent => SitePage(
      key: ValueKey(sitePath),
      url: '${SiteRoutes.origin}$sitePath',
      embedded: true,
      active: true,
      controller: widget.controller,
      downloads: widget.downloads,
    ),
    _ => const SizedBox.shrink(),
  };

  void _selectPrimary(_Section tab) {
    if (_priority && tab == _Section.discover) {
      tab = switch (_mobileTab) {
        1 => _Section.vps,
        2 => _Section.airport,
        _ => _Section.discover,
      };
    }
    _selectTab(tab);
  }

  void _selectTab(_Section tab, {bool remember = true}) {
    if (tab == section) return;
    if (tab == _Section.library) {
      _selectLibrary();
      return;
    }
    FocusScope.of(context).unfocus();
    _changeFilters(() => _activateTab(tab));
    if (remember) _rememberTab();
  }

  void _activateTab(_Section tab) {
    switch (tab) {
      case _Section.vps:
        _setSitePath('/vps');
      case _Section.airport:
        _setSitePath('/jichang');
      case _Section.discover:
        _mobileTab = 0;
        section = tab;
      case _Section.settings:
        if (_showProxyTabs) _proxyVisited = true;
        section = tab;
      case _Section.library:
      case _Section.other:
        throw ArgumentError.value(tab);
      default:
        _proxyVisited = true;
        section = tab;
    }
  }

  void _leaveLibrary() {
    FocusScope.of(context).unfocus();
    _changeFilters(() => section = _beforeLibrary);
  }

  Widget _discoverTabs(int index) {
    const segments = [
      (_Section.discover, '应用'),
      (_Section.vps, 'VPS'),
      (_Section.airport, '机场'),
    ];
    final colors = Theme.of(context).colorScheme;
    final theme = prism.Theme.of(context);
    return prism.Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: colors.primary,
          onPrimary: colors.onPrimary,
          onSurfaceVariant: colors.onSurfaceVariant,
          surfaceBright: colors.surfaceContainerHigh,
          surfaceContainer: colors.surfaceContainer,
        ),
      ),
      child: prism.SegmentedControl<_Section>(
        segments: segments,
        value: segments[index].$1,
        onChanged: _selectTab,
      ),
    );
  }

  bool _searchShortcut(KeyEvent event) {
    if (event is! KeyDownEvent ||
        (event.logicalKey != LogicalKeyboardKey.keyK &&
            event.logicalKey != LogicalKeyboardKey.slash) ||
        _proxyActive ||
        !mounted ||
        ModalRoute.isCurrentOf(context) != true) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed || keyboard.isShiftPressed) return false;
    final modified = keyboard.isMetaPressed || keyboard.isControlPressed;
    if (event.logicalKey == LogicalKeyboardKey.slash) {
      // Leave ordinary slash input to the focused editor.
      final focus = FocusManager.instance.primaryFocus;
      if (modified ||
          focus?.context?.findAncestorStateOfType<EditableTextState>() !=
              null) {
        return false;
      }
    } else if (!modified) {
      return false;
    }
    _searchAll();
    return true;
  }

  void _searchAll() {
    _changeFilters(() {
      _siteSearch = true;
      _activateTab(_Section.discover);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_siteSearch || section != _Section.discover) return;
      _searchFocus.requestFocus();
      final field = _searchFocus.context;
      if (field != null) {
        Scrollable.ensureVisible(
          field,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
    });
  }

  Widget _libraryAction() => IconButton(
    tooltip: '应用库',
    onPressed: _selectLibrary,
    icon: _libraryIcon(),
  );

  Widget _historyNavigation() => Semantics(
    container: true,
    label: '纪事分区',
    child: SingleChildScrollView(
      key: const PageStorageKey('android-history-section-scroll'),
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final entry in _historySections.entries)
            Semantics(
              selected: entry.key == _historyPath,
              child: TextButton(
                key: ValueKey('history-section-${entry.key}'),
                style: TextButton.styleFrom(
                  backgroundColor: entry.key == _historyPath
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.surfaceContainer,
                  foregroundColor: entry.key == _historyPath
                      ? Theme.of(context).colorScheme.onPrimary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  shape: surfaceShape(1000),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 40),
                ),
                onPressed: () {
                  if (entry.key == _historyPath) return;
                  _changeFilters(() {
                    _historyPath = sitePath = entry.key;
                  });
                },
                child: Text(entry.value),
              ),
            ),
        ],
      ),
    ),
  );

  int get _activeDownloads =>
      widget.downloads.tasks.where((task) => task.busy).length;

  Widget _libraryIcon() => Badge.count(
    count: _activeDownloads,
    isLabelVisible: _activeDownloads > 0,
    child: const NavigationIcon.library(),
  );

  NavigationDestination _libraryDestination() =>
      NavigationDestination(icon: _libraryIcon(), label: '应用库');

  void _selectLibrary({LibrarySection? filter}) {
    FocusScope.of(context).unfocus();
    _changeFilters(() {
      if (section != _Section.library) _beforeLibrary = section;
      section = _Section.library;
      _libraryVisited = true;
      if (filter != null) {
        _librarySection = filter;
        _librarySelectionRevision++;
      }
    });
  }

  void _showDownloads() => _selectLibrary(filter: LibrarySection.downloads);

  void _toggleSidebar() {
    setState(() => _sidebarExpanded = !_sidebarExpanded);
    unawaited(
      widget.controller.preferences.setBool(
        'sidebarExpanded',
        _sidebarExpanded,
      ),
    );
  }

  Widget _sidebar(BuildContext context) => AppSidebar(
    key: const ValueKey('desktop-sidebar'),
    expanded: _sidebarExpanded,
    onToggle: _toggleSidebar,
    entries: [
      if (_priority) ..._proxyEntries(),
      if (_hasProxy)
        SidebarHeading(resourcesNavigationLabel, divider: _priority),
      _nav(
        '发现',
        const Icon(Icons.grid_view_rounded),
        section == _Section.discover,
        () => _selectTab(_Section.discover),
        key: const ValueKey('nav-applications'),
      ),
      _nav(
        '应用库',
        const Icon(Icons.inventory_2_outlined),
        section == _Section.library,
        _selectLibrary,
        key: const ValueKey('nav-library'),
        count: _activeDownloads,
      ),
      _siteNav('/vps'),
      _siteNav('/jichang'),
      if (_hasProxy && !_priority) ..._proxyEntries(),
    ],
    footer: [
      _nav(
        _hasProxy ? '设置' : '偏好设置',
        const Icon(Icons.tune_rounded),
        section == _Section.settings,
        () => _selectTab(_Section.settings),
      ),
      _nav(
        '访问 huarun.win',
        const Icon(Icons.north_east_rounded),
        false,
        () => openLink(context, 'https://huarun.win/'),
      ),
    ],
  );

  List<Widget> _proxyEntries() => [
    SidebarHeading(proxyNavigationLabel, divider: !_priority),
    for (final entry in _primaryPages.entries)
      _nav(
        entry.value.label,
        entry.value.icon,
        section == entry.key,
        () => _selectTab(entry.key),
        key: ValueKey('nav-${entry.key.name}'),
      ),
    if (widget.onqStore != null)
      _nav(
        '网络质量',
        const Icon(Icons.monitor_heart_outlined),
        section == _Section.quality,
        _openQuality,
        key: const ValueKey('nav-quality'),
      ),
  ];

  Widget _siteNav(String path) => _nav(
    SiteRoutes.sections[path]!,
    Icon(siteIcon(path)),
    section == _siteSection(path) && sitePath == path,
    () => _selectSitePath(path),
    key: ValueKey('nav-site-$path'),
  );

  Widget _nav(
    String title,
    Widget icon,
    bool selected,
    VoidCallback tap, {
    Key? key,
    int count = 0,
  }) => Semantics(
    key: key,
    container: true,
    selected: selected,
    button: true,
    child: SidebarItem(
      title: title,
      icon: icon,
      selected: selected,
      onTap: tap,
      count: count,
    ),
  );

  Widget _catalog(BuildContext context, bool desktop, {required bool shared}) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final currentPlatform = runningDownloadPlatform;
    final platformOptions = List.of(catalogPlatforms);
    if (currentPlatform != null && platformOptions.remove(currentPlatform)) {
      platformOptions.insert(1, currentPlatform);
    }
    final inlineFilters = useInlineCatalogFilters(context, wide: desktop);
    final clientFilters = _usesClientFilters;
    final selectedCore = clientFilters ? core : '全部';
    final hasFilters =
        !_siteSearch &&
        ((!desktop && applicationType != null) ||
            (clientFilters &&
                (device != null ||
                    platform != '全部' ||
                    core != '全部' ||
                    source != '全部' ||
                    price != '全部')) ||
            query.isNotEmpty);
    final controller = widget.controller;
    final all = controller.snapshot?.apps ?? [];
    final filtered = _siteSearch ? const <CatalogApp>[] : _matchingApps();
    final useGrid = !compact && (controller.catalogGrid ?? desktop);
    final corePending =
        selectedCore != '全部' &&
        !controller.coreCatalogs.containsKey(selectedCore);
    final devicePending =
        device != null && !controller.deviceCatalogs.containsKey(device);
    final scopeLoading =
        controller.loadingCores.contains(selectedCore) ||
        controller.loadingDevices.contains(device);
    final scopeWarning =
        controller.deviceCatalogs[device]?.warning ??
        controller.coreCatalogs[selectedCore]?.warning;
    final scopeError =
        controller.deviceErrors[device] ?? controller.coreErrors[selectedCore];
    final title = compact || _siteSearch
        ? '发现'
        : applicationType?.label ?? '发现';
    final padding = compact ? 16.0 : 32.0;
    final filters = CatalogFilterControls(
      inline: inlineFilters,
      compact: compact,
      siteSearch: _siteSearch,
      onSiteSearch: _searchAll,
      showClientFilters: clientFilters,
      onReset: !compact && !desktop && hasFilters ? _resetFilters : null,
      type: applicationType,
      platform: device?.label ?? platform,
      platforms: platformOptions,
      core: selectedCore,
      source: clientFilters ? source : '全部',
      price: clientFilters ? price : '全部',
      onPlatformChanged: (value) =>
          _changeFilters(() => controller.selectCatalogPlatform(value)),
      onChanged: (nextType, nextCore, nextSource, nextPrice) =>
          _changeFilters(() {
            if (_siteSearch) {
              _siteSearch = false;
              if (applicationType == nextType) return;
            }
            if (applicationType != nextType) {
              if (nextType == null) {
                controller.restoreCatalogPlatform();
              } else {
                controller.clearCatalogPlatform();
              }
            }
            applicationType = nextType;
            core = nextCore;
            source = nextSource;
            price = nextPrice;
          }),
    );
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            padding,
            shared ? 0 : (compact ? 16 : 34) + PageSafeArea.topInsetOf(context),
            padding,
            16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!shared)
                PageHeader(
                  title: title,
                  titleStyle: Theme.of(context).textTheme.headlineMedium,
                  actions: [
                    if (!desktop && _hasProxy) _libraryAction(),
                    RefreshIconButton(
                      tooltip: '刷新目录',
                      loading: controller.loading || scopeLoading,
                      onPressed: _refresh,
                    ),
                  ],
                ),
              CatalogSearchPanel(
                grouped: !compact,
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CatalogSearchField(
                      controller: search,
                      compact: compact,
                      focusNode: _searchFocus,
                      hintText: _siteSearch
                          ? '搜索应用、机场、VPS、百科等'
                          : applicationType != null
                          ? '搜索${applicationType!.label}'
                          : compact
                          ? '搜索应用、工具或规则'
                          : '搜索客户端、服务端、订阅工具、规则与配置及其他应用',
                      onChanged: (value) => _changeFilters(() => query = value),
                    ),
                    const SizedBox(height: 12),
                    if (compact)
                      CompactCatalogFilters(
                        type: applicationType,
                        siteSearch: _siteSearch,
                        onSiteSearch: _searchAll,
                        showClientFilters: clientFilters,
                        platform: device?.label ?? platform,
                        platforms: platformOptions,
                        core: selectedCore,
                        source: clientFilters ? source : '全部',
                        price: clientFilters ? price : '全部',
                        onPlatformChanged: (value) => _changeFilters(
                          () => controller.selectCatalogPlatform(value),
                        ),
                        onChanged: filters.onChanged,
                      ),
                    if (!compact) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: filters),
                          if (desktop && hasFilters)
                            TextButton(
                              onPressed: () => _resetFilters(clearType: false),
                              child: const Text('重置筛选'),
                            ),
                        ],
                      ),
                      if (!_siteSearch) const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
              if (!_siteSearch) ...[
                if (usesMobileDesign(context)) const SizedBox(height: 12),
                _resultToolbar(filtered.length, useGrid),
                if (scopeWarning != null)
                  Text(
                    scopeWarning,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (scopeError != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          scopeError,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () => _loadMetadata(refreshScopes: true),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                if (sort == CatalogSort.projectStart &&
                    filtered.isNotEmpty &&
                    filtered.every((a) => a.projectStart == null))
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('当前目录暂未提供项目日期，仅按已查看的详情排序。'),
                  ),
                if (sort == CatalogSort.updated) _dateLoading(),
              ],
            ],
          ),
        ),
        if (!_siteSearch &&
            (controller.snapshot?.warning != null ||
                (controller.error != null && all.isNotEmpty)))
          Padding(
            padding: EdgeInsets.fromLTRB(padding, 0, padding, 8),
            child: Text(
              controller.snapshot?.warning ?? controller.error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
    final list = CustomScrollView(
      key: PageStorageKey(
        'catalog-$applicationType-${controller.catalogPlatform}',
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: header),
        if (_siteSearch)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              padding,
              0,
              padding,
              28 + PageBottomInset.of(context),
            ),
            sliver: SiteSearchResults(
              key: _searchResults,
              controller: controller,
              downloads: widget.downloads,
              query: query.trim(),
              active: section == _Section.discover,
            ),
          )
        else if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child:
                (controller.loading && all.isEmpty) ||
                    ((corePending || devicePending) && scopeLoading)
                ? const Center(child: CircularProgressIndicator())
                : controller.error != null && all.isEmpty
                ? EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: '暂时无法连接',
                    message: controller.error!,
                    action: FilledButton(
                      onPressed: () => controller.load(refresh: true),
                      child: const Text('重新加载'),
                    ),
                  )
                : sort == CatalogSort.stars &&
                      _matchingApps(unsorted: true).isNotEmpty
                ? EmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: '暂无所选周期的开源统计',
                    message:
                        '当前筛选范围没有可用的${starPeriod.label}新增 Star${starMetric == CatalogStarMetric.share ? '比例' : '数'}，可选择其他周期或切换排序。',
                    action: TextButton(
                      onPressed: () => _changeFilters(
                        () => sort = CatalogSort.comprehensive,
                      ),
                      child: const Text('切回综合'),
                    ),
                  )
                : EmptyState(
                    icon: Icons.search_off_rounded,
                    title: '没有找到匹配的应用',
                    message: '试试其他关键词，或调整筛选条件。',
                    action: TextButton(
                      onPressed: () => _resetFilters(clearType: !desktop),
                      child: const Text('清除筛选'),
                    ),
                  ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              padding,
              0,
              padding,
              28 + PageBottomInset.of(context),
            ),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                if (!desktop) {
                  return SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => usesMobileDesign(context)
                        ? _mobileAppItem(filtered[index], expanded: useGrid)
                        : useGrid
                        ? _appCard(filtered[index], bounded: false)
                        : _compactAppItem(filtered[index]),
                  );
                }
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: useGrid
                        ? (constraints.crossAxisExtent / 290).floor().clamp(
                            2,
                            5,
                          )
                        : 1,
                    mainAxisExtent: useGrid ? 266 : 150,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => useGrid
                        ? _appCard(filtered[index])
                        : _appListItem(filtered[index]),
                    childCount: filtered.length,
                  ),
                );
              },
            ),
          ),
      ],
    );
    if (shared) return list;
    return RefreshIndicator(
      edgeOffset: PageSafeArea.topInsetOf(context),
      onRefresh: _refresh,
      child: list,
    );
  }

  List<CatalogApp> _matchingApps({bool unsorted = false}) {
    final controller = widget.controller;
    return filterCatalog(
      controller.snapshot?.apps ?? [],
      type: applicationType,
      platform: platform,
      source: _usesClientFilters ? source : '全部',
      price: _usesClientFilters ? price : '全部',
      query: query,
      coreIds: !_usesClientFilters || core == '全部'
          ? null
          : controller.coreCatalogs[core]?.apps.map((app) => app.key).toSet() ??
                <String>{},
      deviceIds: device == null
          ? null
          : controller.deviceCatalogs[device]?.apps
                    .map((app) => app.key)
                    .toSet() ??
                <String>{},
      sort: unsorted ? CatalogSort.comprehensive : sort,
      knownStarts: widget.controller.knownStarts,
      projectOrder: projectOrder,
      starPeriod: starPeriod,
      starMetric: starMetric,
      updateDates: controller.updateDates,
    );
  }

  void _changeFilters(VoidCallback change) {
    _filterRun++;
    widget.controller.stopDateLoading();
    setState(() {
      change();
      if (section == _Section.discover) _mobileTab = 0;
    });
    if (section == _Section.discover) unawaited(_loadMetadata());
  }

  _Section _siteSection(String path) => switch (path) {
    '/vps' => _Section.vps,
    '/jichang' => _Section.airport,
    _ => _Section.other,
  };

  void _selectSitePath(String path) {
    FocusScope.of(context).unfocus();
    _changeFilters(() => _setSitePath(path));
    _rememberTab();
  }

  void _setSitePath(String path) {
    sitePath = path;
    section = _siteSection(path);
    final index = _mobilePaths.indexOf(path);
    if (index > 0 || _historySections.containsKey(path)) {
      _mobileTab = index > 0 ? index : 4;
      _visitedMobileTabs.add(_mobileTab);
      if (_mobileTab == 4) _historyPath = path;
    }
  }

  Future<void> _loadMetadata({
    bool refreshScopes = false,
    bool retryDates = false,
  }) async {
    if (_siteSearch || section != _Section.discover) return;
    final run = _filterRun;
    await Future.wait([
      if (_usesClientFilters && core != '全部')
        widget.controller.loadCore(core, refresh: refreshScopes),
      if (device != null)
        widget.controller.loadDevice(device!, refresh: refreshScopes),
    ]);
    if (!mounted || run != _filterRun || section != _Section.discover) {
      return;
    }
    if (sort == CatalogSort.updated) {
      await widget.controller.loadUpdateDates(
        _matchingApps(unsorted: true),
        retry: retryDates,
      );
    }
  }

  Future<void> _refresh() async {
    if (widget.controller.loading) return;
    if (runningDownloadPlatform == 'Android') {
      widget.downloads.installedApps.invalidate();
    }
    _filterRun++;
    widget.controller.stopDateLoading();
    await Future.wait([
      widget.controller.load(refresh: true),
      if (_searchResults.currentState case final results?) results.refresh(),
    ]);
    if (mounted) await _loadMetadata(refreshScopes: true);
  }

  void _resetFilters({bool clearType = true}) {
    search.clear();
    _changeFilters(() {
      query = '';
      if (clearType) applicationType = null;
      core = source = price = '全部';
      widget.controller.selectCatalogPlatform('全部');
    });
  }

  /// Per-button widths that fill the compact sort row: every button keeps its
  /// content width and shares the leftover space equally, so labels with more
  /// characters stay wider while every button gains the same left and right
  /// spacing. A lone sort button instead matches the filter row's button
  /// width, or its content plus one character of air per side when the label
  /// is longer. Null when the row cannot hold the computed widths.
  List<double>? _sortButtonFillWidths(double rowWidth, double reserved) {
    final contents = [
      CompactCatalogMenu.widthOf(context, sort.label),
      if (sort == CatalogSort.projectStart)
        CompactCatalogMenu.widthOf(context, projectOrder.label),
      if (sort == CatalogSort.stars) ...[
        CompactCatalogMenu.widthOf(context, starPeriod.label),
        CompactCatalogMenu.widthOf(context, starMetric.label),
      ],
    ];
    if (contents.length == 1) {
      final base = _usesClientFilters ? (rowWidth - 6 * 4) / 5 : 120.0;
      final content = contents.single;
      final width = content + 26 > base ? content + 26 : base;
      return width <= rowWidth - reserved ? [width] : null;
    }
    final extra =
        rowWidth -
        reserved -
        6 * (contents.length - 1) -
        contents.fold<double>(0, (sum, width) => sum + width);
    if (extra <= 0) return null;
    final share = extra / contents.length;
    return [for (final content in contents) content + share];
  }

  Widget _resultToolbar(int count, bool useGrid) {
    final controller = widget.controller;
    final showCacheStatus =
        !usesMobileDesign(context) && controller.snapshot?.cached == true;
    final countLabel = '$count 款应用${showCacheStatus ? ' · 已缓存' : ''}';
    CatalogSortControls sorting({
      Widget? trailing,
      List<double>? buttonWidths,
    }) => CatalogSortControls(
      sort: sort,
      starPeriod: starPeriod,
      starMetric: starMetric,
      projectOrder: projectOrder,
      onOrderChanged: (value) => _changeFilters(() => projectOrder = value),
      onSortChanged: (value) => _changeFilters(() => sort = value),
      onPeriodChanged: (value) => _changeFilters(() => starPeriod = value),
      onMetricChanged: (value) => _changeFilters(() => starMetric = value),
      trailing: trailing,
      buttonWidths: buttonWidths,
    );
    if (MediaQuery.sizeOf(context).width < 600) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final count = CatalogResultCount(countLabel);
          final rowWidth = constraints.maxWidth;
          final fillInline = _sortButtonFillWidths(
            rowWidth,
            count.widthOf(context) + 8,
          );
          final inlineCount =
              fillInline != null ||
              sorting().compactWidthOf(context) + count.widthOf(context) + 8 <=
                  rowWidth;
          final buttonWidths =
              fillInline ??
              (inlineCount ? null : _sortButtonFillWidths(rowWidth, 0));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              sorting(
                trailing: inlineCount ? count : null,
                buttonWidths: buttonWidths,
              ),
              if (!inlineCount) ...[
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: count),
              ],
            ],
          );
        },
      );
    }
    return CatalogToolbar(
      count: countLabel,
      grid: useGrid,
      onGridChanged: controller.setCatalogGrid,
      sort: sorting(),
    );
  }

  Widget _dateLoading() {
    final controller = widget.controller;
    if (controller.loadingDates) {
      return const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: '加载中',
            ),
          ),
        ),
      );
    }
    final hasPendingDates = _matchingApps(unsorted: true)
        .any((app) => !controller.updateDates.containsKey(app.key));
    if (!hasPendingDates) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: () => _loadMetadata(retryDates: true),
        child: const Text('重试加载'),
      ),
    );
  }

  String _sortValue(CatalogApp app) => switch (sort) {
    CatalogSort.updated =>
      widget.controller.updateDates[app.key]?.toIso8601String().substring(
            0,
            10,
          ) ??
          (widget.controller.updateDates.containsKey(app.key)
              ? '日期未记录'
              : '日期未读取'),
    _ => '',
  };

  // The website only renders a 7-day change when a baseline exists, so the
  // default view keeps that statistic row for those apps; rating sorting
  // still shows the published count on its own for apps without a baseline.
  bool _showTrailingMetrics(CatalogApp app) =>
      sort != CatalogSort.comprehensive || app.ratingChange7Days != null;

  Widget _sortMetadata(CatalogApp app) {
    if (sort == CatalogSort.projectStart) {
      final date = app.projectStart ?? widget.controller.knownStarts[app.key];
      return UpdateDateMetric(
        label: '起始时间',
        value: date ?? '未知',
        hasDate: date != null,
      );
    }
    if (sort == CatalogSort.stars) {
      return OpenSourceGrowthMetrics(app: app, period: starPeriod);
    }
    if (sort == CatalogSort.ratings ||
        (sort == CatalogSort.comprehensive && app.ratingChange7Days != null)) {
      return StoreRatingMetrics(app: app);
    }
    if (sort == CatalogSort.updated) {
      return UpdateDateMetric(
        value: _sortValue(app),
        hasDate: widget.controller.updateDates[app.key] != null,
      );
    }
    return const SizedBox.shrink();
  }

  String _appSubtitle(CatalogApp app) => [
    app.type.label,
    if (app.type.hasAppPage) ...[app.core, app.source] else ...app.badges,
  ].where((value) => value.isNotEmpty).join(' · ');

  String _appEnvironment(CatalogApp app) => app.type.hasAppPage
      ? app.platforms.map((p) => p == 'macOS' ? 'Mac' : p).join(' · ')
      : app.environments.isEmpty
      ? ''
      : '${app.type.environmentLabel}：${app.environments.join(' · ')}';

  bool _hasDownloadAction(CatalogApp app) =>
      !app.unavailable && app.supportsLibrary && app.platforms.isNotEmpty;

  Widget _appListItem(CatalogApp app) {
    final metrics = _showTrailingMetrics(app) ? _sortMetadata(app) : null;
    final action = _hasDownloadAction(app)
        ? AppDownloadButton(
            app: app,
            selectedPlatform: platform,
            compact: true,
            loadDetails: () async =>
                (await widget.controller.repository.detail(app)).details,
            manager: widget.downloads,
            onStarted: _showDownloads,
          )
        : Pill(
            app.unavailable
                ? app.unavailableLabel
                : app.price.isEmpty
                ? '查看详情'
                : app.price,
            accent: !app.unavailable && app.priceCategory == '免费',
          );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showDetails(app),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // In list view the figures sit immediately left of the action
              // and share its vertical centre, instead of adding a fourth
              // line under the description. Reserve the icon, the gaps and
              // the action so a narrow window or a large system text size
              // still lets the metrics fall back to equal columns.
              final scale = MediaQuery.textScalerOf(context).scale(1);
              const leading = 58.0 + 18.0 + 16.0 + 16.0;
              final room =
                  (constraints.hasBoundedWidth ? constraints.maxWidth : 900.0) -
                  leading -
                  120.0 * scale;
              final preferred = 3 * 84.0 * scale + 2 * 14.0;
              final metricsWidth = room.clamp(0.0, preferred);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AppIcon(app, size: 58),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          app.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          app.highRisk ? clientRiskMessage : app.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          [
                            _appSubtitle(app),
                            _appEnvironment(app),
                          ].where((s) => s.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (metrics != null) ...[
                    const SizedBox(width: 16),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: metricsWidth),
                      child: metrics,
                    ),
                  ],
                  const SizedBox(width: 16),
                  action,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _showDetails(CatalogApp app) async {
    _filterRun++;
    widget.controller.stopDateLoading();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailPage(
          app: app,
          selectedPlatform: platform,
          controller: widget.controller,
          downloads: widget.downloads,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _mobileAppItem(CatalogApp app, {required bool expanded}) {
    final compact = MediaQuery.sizeOf(context).width < compactLayoutBreakpoint;
    final environment = _appEnvironment(app);
    final hasDownload = _hasDownloadAction(app);
    final priceLabel = app.unavailable
        ? app.unavailableLabel
        : hasDownload
        ? ''
        : app.price;
    final subtitle = compact && app.unavailable
        ? '${app.unavailableLabel} · ${_appSubtitle(app)}'
        : _appSubtitle(app);
    return SurfacePanel(
      key: ValueKey('android-app-${app.key}'),
      child: InkWell(
        onTap: () => _showDetails(app),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Builder(
            builder: (context) {
              final theme = Theme.of(context);
              final secondary = theme.textTheme.bodySmall!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              );
              Widget fact(String label, String value) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: secondary.copyWith(fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: theme.textTheme.bodySmall!.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppIcon(app, size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              app.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                            if (subtitle.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: secondary.copyWith(fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (hasDownload)
                        AppDownloadButton(
                          app: app,
                          selectedPlatform: platform,
                          compact: true,
                          loadDetails: () async =>
                              (await widget.controller.repository.detail(app))
                                  .details,
                          manager: widget.downloads,
                          onStarted: _showDownloads,
                        )
                      else
                        Icon(
                          Icons.chevron_right_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  if (app.description.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      app.highRisk ? clientRiskMessage : app.description,
                      maxLines: expanded ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: secondary,
                    ),
                  ],
                  if (!compact &&
                      (environment.isNotEmpty || priceLabel.isNotEmpty)) ...[
                    const SizedBox(height: 16),
                    SurfacePanel(
                      radius: 22,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (environment.isNotEmpty)
                            Expanded(
                              flex: 3,
                              child: fact(
                                app.type.hasAppPage ? '支持平台' : '运行环境',
                                environment,
                              ),
                            ),
                          if (environment.isNotEmpty && priceLabel.isNotEmpty)
                            const SizedBox(width: 16),
                          if (priceLabel.isNotEmpty)
                            Flexible(flex: 2, child: fact('费用', priceLabel)),
                        ],
                      ),
                    ),
                  ],
                  if (_showTrailingMetrics(app)) ...[
                    const SizedBox(height: 18),
                    _sortMetadata(app),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _compactAppItem(CatalogApp app) {
    final colors = Theme.of(context).colorScheme;
    final hasDownload = _hasDownloadAction(app);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showDetails(app),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppIcon(app, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (_appSubtitle(app).isNotEmpty)
                          Text(
                            _appSubtitle(app),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (hasDownload)
                    AppDownloadButton(
                      app: app,
                      selectedPlatform: platform,
                      compact: true,
                      loadDetails: () async =>
                          (await widget.controller.repository.detail(app))
                              .details,
                      manager: widget.downloads,
                      onStarted: _showDownloads,
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant,
                      size: 20,
                    ),
                ],
              ),
              if (app.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  app.highRisk ? clientRiskMessage : app.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _appEnvironment(app),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (app.unavailable ||
                      !hasDownload && app.price.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        app.unavailable ? app.unavailableLabel : app.price,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (_showTrailingMetrics(app)) ...[
                const SizedBox(height: 6),
                _sortMetadata(app),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _appCard(CatalogApp app, {bool bounded = true}) {
    final colors = Theme.of(context).colorScheme;
    final priceTag = Pill(
      app.unavailable
          ? app.unavailableLabel
          : app.price.isEmpty
          ? '查看详情'
          : app.price,
      accent: !app.unavailable && app.price == '免费',
    );
    final download = _hasDownloadAction(app)
        ? AppDownloadButton(
            app: app,
            selectedPlatform: platform,
            compact: true,
            loadDetails: () async =>
                (await widget.controller.repository.detail(app)).details,
            manager: widget.downloads,
            onStarted: _showDownloads,
          )
        : null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showDetails(app),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppIcon(app, size: 52),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.name,
                          maxLines: bounded ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _appSubtitle(app),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              Text(
                app.highRisk ? clientRiskMessage : app.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 12,
                  height: 1.65,
                ),
              ),
              if (bounded) const Spacer() else const SizedBox(height: 20),
              if (_showTrailingMetrics(app)) ...[
                _sortMetadata(app),
                const SizedBox(height: 8),
              ],
              if (!bounded) ...[
                Text(
                  _appEnvironment(app),
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: download == null
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: download ?? priceTag,
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _appEnvironment(app),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    download ?? priceTag,
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
