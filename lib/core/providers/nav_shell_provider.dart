import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Shared bottom-navigation tab index across the 3 main screens:
/// 0 = Docs (اسناد), 1 = Manga (مانگا), 2 = Live Free Models (مدل‌های رایگان)
class NavigationIndexNotifier extends StateNotifier<int> {
  NavigationIndexNotifier() : super(0);

  void setState(int index) => state = index;
}

final navigationIndexProvider =
    StateNotifierProvider<NavigationIndexNotifier, int>((ref) {
  return NavigationIndexNotifier();
});

/// Holds the current GoRouter shell if mounted.
class NavShellNotifier extends StateNotifier<StatefulNavigationShell?> {
  NavShellNotifier() : super(null);
  void set(StatefulNavigationShell shell) => state = shell;
}

final navShellProvider =
    StateNotifierProvider<NavShellNotifier, StatefulNavigationShell?>(
  (ref) => NavShellNotifier(),
);

void goToBranch(
  WidgetRef ref, {
  required int index,
  String? path,
}) {
  ref.read(navigationIndexProvider.notifier).setState(index);
  final shell = ref.read(navShellProvider);
  if (shell != null) {
    shell.goBranch(index, initialLocation: path != null);
  }
}
