import 'package:flutter/material.dart';

import '../pages/forum_display_page.dart';
import '../pages/log_page.dart';
import '../pages/login_page.dart';
import '../pages/ranklist_page.dart';
import '../pages/settings_page.dart';
import '../pages/thread_detail_page.dart';
import '../pages/user_page.dart';

/// 全站页面跳转集中在这里，避免各页面互相 import 造成环。
abstract final class AppRoutes {
  static Route<void> thread(int tid, {String? title}) {
    return MaterialPageRoute<void>(
      builder: (_) => ThreadDetailPage(tid: tid, initialTitle: title),
    );
  }

  static Route<void> board(int fid, String name) {
    return MaterialPageRoute<void>(
      builder: (_) => ForumDisplayPage(fid: fid, boardName: name),
    );
  }

  static Route<void> ranklist() {
    return MaterialPageRoute<void>(builder: (_) => const RanklistPage());
  }

  static Route<void> login() {
    return MaterialPageRoute<void>(builder: (_) => const LoginPage());
  }

  static Route<void> settings() {
    return MaterialPageRoute<void>(builder: (_) => const SettingsPage());
  }

  static Route<void> logs() {
    return MaterialPageRoute<void>(builder: (_) => const LogPage());
  }

  static Route<void> user(int uid, {String? name}) {
    return MaterialPageRoute<void>(
      builder: (_) => UserPage(uid: uid, initialName: name),
    );
  }
}
