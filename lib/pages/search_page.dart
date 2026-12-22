import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../data/models/models.dart';
import '../widgets/state_view.dart';
import '../widgets/thread_tile.dart';

/// 搜索页。
///
/// 论坛的 `search.php` 对游客会 302 到 Bing（站内搜索需要登录 + 搜索间隔限制），
/// 所以这里先做登录判定，未登录时直接引导去登录，避免用户看到「无结果」的假象。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  List<ThreadSummary> _results = const [];
  PageInfo _page = const PageInfo();
  bool _loading = false;
  Object? _error;
  bool _searched = false;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _search({int page = 1}) async {
    final keyword = _controller.text.trim();
    if (keyword.isEmpty) return;
    _focus.unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = AppScope.read(context).api;
      final result = await api.search(keyword: keyword, page: page);
      if (!mounted) return;
      setState(() {
        _results = result.threads;
        _page = result.page;
        _searched = true;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = AppScope.of(context).isLoggedIn;
    return Scaffold(
      appBar: AppBar(title: const Text('搜索')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: const InputDecoration(
                      hintText: '搜索主题标题',
                      prefixIcon: Icon(Icons.search, size: 20),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _search(),
                  child: const Text('搜索'),
                ),
              ],
            ),
          ),
          if (_searched && _page.total > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '共 ${_page.total} 个结果',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
          Expanded(child: _buildBody(loggedIn)),
        ],
      ),
    );
  }

  Widget _buildBody(bool loggedIn) {
    if (!loggedIn) {
      return ListView(
        children: [
          const StateView(
            isEmpty: true,
            emptyText: '站内搜索需要登录后才能使用\n（游客搜索会被站点重定向到外部搜索引擎）',
          ),
          Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(AppRoutes.login()),
              child: const Text('去登录'),
            ),
          ),
        ],
      );
    }
    if (_loading) {
      return const StateView(loading: true);
    }
    if (_error != null) {
      return StateView(error: _error!, onRetry: () => _search(page: _page.current));
    }
    if (!_searched) {
      return const StateView(isEmpty: true, emptyText: '输入关键词开始搜索');
    }
    if (_results.isEmpty) {
      return const StateView(isEmpty: true, emptyText: '没有找到相关主题');
    }
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 14, endIndent: 14),
      itemBuilder: (context, index) {
        final thread = _results[index];
        return ThreadTile(
          thread: thread,
          onTap: () => Navigator.of(context).push(
            AppRoutes.thread(thread.tid, title: thread.title),
          ),
        );
      },
    );
  }
}
