import 'package:flutter_riverpod/flutter_riverpod.dart';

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
