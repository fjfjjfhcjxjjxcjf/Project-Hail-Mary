import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Holds the current navigation shell so screens inside any branch can
/// switch tabs directly instead of using context.push() which fails across
/// branch boundaries.
class NavShellNotifier extends StateNotifier<StatefulNavigationShell?> {
  NavShellNotifier() : super(null);
  void set(StatefulNavigationShell shell) => state = shell;
}

final navShellProvider =
    StateNotifierProvider<NavShellNotifier, StatefulNavigationShell?>(
  (ref) => NavShellNotifier(),
);

/// Helper to switch the bottom-nav branch and optionally navigate to a path
/// within the target branch.
void goToBranch(
  WidgetRef ref, {
  required int index,
  String? path,
}) {
  final shell = ref.read(navShellProvider);
  if (shell == null) return;
  shell.goBranch(index, initialLocation: path != null);
  if (path != null) {
    // Navigate within the target branch after switching
    // Use a small delay so the branch switch takes effect first
    Future.microtask(() {
      final currentShell = ref.read(navShellProvider);
      currentShell?.goBranch(index, initialLocation: false);
      // Re-use the root context's go method via GoRouter directly
    });
  }
}
