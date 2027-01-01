import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../services/app_controller.dart';
import '../services/downloads.dart';
import '../services/favorites.dart';
import 'adaptive_dialog.dart';
import 'catalog_controls.dart';
import 'components.dart';
import 'detail.dart';
import 'favorite_button.dart';
import 'page_components.dart';
import 'site_page.dart';

enum _Sort {
  recent('最近收藏'),
  oldest('最早收藏'),
  name('按名称');

  const _Sort(this.label);
  final String label;
}

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({
    super.key,
    required this.controller,
    required this.downloads,
  });

  final AppController controller;
  final DownloadManager downloads;

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  Favorites get favorites => widget.controller.favorites;
  final _search = TextEditingController();
  FavoriteKind? _kind;
  _Sort _sort = _Sort.recent;
  Set<String>? _selection;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _select(String key) => setState(() {
    final selected = _selection ??= {};
    if (!selected.add(key)) selected.remove(key);
  });

  Future<void> _removeSelected() async {
    final selected = _selection!;
    final confirmed = await showAdaptiveForm<bool>(
      context: context,
      builder: (context) => AdaptiveDialog(
        title: '取消收藏 ${selected.length} 项？',
        content: const Text('只移除本机收藏，已下载的文件和已安装的应用都会保留。'),
        actions: DialogActionsRow(
          confirmLabel: '取消收藏',
          destructive: true,
          onCancel: () => Navigator.pop(context, false),
          onConfirm: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    final success = await favorites.remove(selected);
    if (!mounted) return;
    if (success) {
      setState(() => _selection = null);
    } else {
      showFavoriteError(context);
    }
  }

  void _open(Favorite item, CatalogApp? app) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => app == null
            ? SitePage(
                url: item.url,
                controller: widget.controller,
                downloads: widget.downloads,
              )
            : DetailPage(
                app: app,
                controller: widget.controller,
                downloads: widget.downloads,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageSafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: ListenableBuilder(
            listenable: Listenable.merge([favorites, widget.controller]),
            builder: (context, _) => _list(context),
          ),
        ),
      ),
    ),
  );

  Widget _list(BuildContext context) {
    final apps = {
      for (final app
          in widget.controller.snapshot?.apps ?? const <CatalogApp>[])
        app.key: app,
    };
    final query = _search.text.trim().toLowerCase();
    final kinds = favorites.items.map((item) => item.kind).toSet();
    final kind = kinds.contains(_kind) ? _kind : null;
    final items =
        favorites.items.where((item) {
          if (kind != null && kind != item.kind) return false;
          final app = apps[item.key] ?? item.app;
          return query.isEmpty ||
              [
                item.title,
                item.summary,
                item.kind.label,
                item.url,
                if (app != null) ...[
                  app.name,
                  app.alias,
                  app.description,
                  app.type.label,
                ],
              ].join(' ').toLowerCase().contains(query);
        }).toList()..sort(
          (a, b) => switch (_sort) {
            _Sort.recent => b.savedAt.compareTo(a.savedAt),
            _Sort.oldest => a.savedAt.compareTo(b.savedAt),
            _Sort.name =>
              (apps[a.key]?.name ?? a.title).toLowerCase().compareTo(
                (apps[b.key]?.name ?? b.title).toLowerCase(),
              ),
          },
        );
    final compact = MediaQuery.sizeOf(context).width < 600;
    final inset = compact ? 16.0 : 32.0;
    final selection = _selection;
    final empty = favorites.items.isEmpty;

    return PopScope(
      canPop: selection == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && mounted) setState(() => _selection = null);
      },
      child: PageRefreshIndicator(
        onRefresh: () async => setState(() {}),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            inset,
            (compact ? 16 : 28) + PageSafeArea.topInsetOf(context),
            inset,
            32,
          ),
          itemCount: items.isEmpty ? 2 : items.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return _header(items, kinds, kind);
            }
            if (items.isEmpty) {
              return EmptyState(
                icon: empty
                    ? Icons.star_outline_rounded
                    : Icons.search_off_rounded,
                title: empty ? '还没有收藏' : '没有匹配的收藏',
                message: empty ? '点按详情页右上角的星标，即可在这里找到它。' : '试试其他关键词或分类。',
              );
            }
            final item = items[index - 1];
            return _row(item, apps[item.key] ?? item.app);
          },
        ),
      ),
    );
  }

  Widget _header(
    List<Favorite> items,
    Set<FavoriteKind> kinds,
    FavoriteKind? kind,
  ) {
    final selection = _selection;
    final empty = favorites.items.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: selection == null ? '我的收藏' : '已选 ${selection.length} 项',
          showBackButton: true,
          actions: [
            if (selection != null)
              IconButton(
                tooltip: '退出多选',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() => _selection = null),
              )
            else if (items.isNotEmpty)
              IconButton(
                tooltip: '多选',
                icon: const Icon(Icons.checklist_rounded),
                onPressed: () => setState(() => _selection = {}),
              ),
          ],
        ),
        if (selection != null)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: () => setState(() {
                  _selection = selection.length == items.length
                      ? {}
                      : items.map((e) => e.key).toSet();
                }),
                child: Text(selection.length == items.length ? '取消全选' : '全选'),
              ),
              FilledButton(
                onPressed: selection.isEmpty || favorites.saving
                    ? null
                    : _removeSelected,
                child: const Text('取消收藏'),
              ),
            ],
          )
        else if (!empty) ...[
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: '搜索收藏',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空搜索',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CatalogMenu<String>(
                label: kind?.label ?? '全部',
                tooltip: '收藏分类',
                selected: kind?.name ?? '',
                values: [
                  '',
                  for (final k in FavoriteKind.values)
                    if (kinds.contains(k)) k.name,
                ],
                labelFor: (key) =>
                    key.isEmpty ? '全部' : FavoriteKind.values.byName(key).label,
                onSelected: (key) => setState(
                  () => _kind = key.isEmpty
                      ? null
                      : FavoriteKind.values.byName(key),
                ),
              ),
              CatalogMenu<_Sort>(
                label: _sort.label,
                tooltip: '排序方式',
                selected: _sort,
                values: _Sort.values,
                labelFor: (sort) => sort.label,
                onSelected: (sort) => setState(() => _sort = sort),
              ),
              Text(
                '共 ${items.length} 项',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _row(Favorite item, CatalogApp? app) {
    final selected = _selection?.contains(item.key);
    final type = app?.type.label ?? item.kind.label;
    final meta = [
      type,
      if (app?.unavailable == true) app!.unavailableLabel,
      if (item.kind == FavoriteKind.vps &&
          Uri.parse(item.url).pathSegments.length == 2)
        '厂商',
      item.savedAt.toString().substring(0, 10),
    ];
    return Padding(
      key: ValueKey(item.key),
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfacePanel(
        child: ListTile(
          leading: selected == null
              ? IconWell(
                  app == null
                      ? siteIcon(Uri.parse(item.url).path)
                      : Icons.apps_rounded,
                  size: 40,
                )
              : Checkbox(value: selected, onChanged: (_) => _select(item.key)),
          title: Text(
            app?.name ?? item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(meta.join(' · ')),
          trailing: selected == null
              ? FavoriteButton(favorites: favorites, item: item)
              : null,
          onLongPress: () => _select(item.key),
          onTap: () => selected == null ? _open(item, app) : _select(item.key),
        ),
      ),
    );
  }
}
