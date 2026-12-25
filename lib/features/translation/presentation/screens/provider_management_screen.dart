/// Unified Provider Management Screen (v2.0.0)
/// Re-exports Screen 1 (Live Free Models Finder) for all routes & imports.
export '../../../providers/presentation/screens/live_models_finder_screen.dart'
    show LiveModelsFinderScreen;

import 'package:flutter/widgets.dart';
import '../../../providers/presentation/screens/live_models_finder_screen.dart';

class ProviderManagementScreen extends StatelessWidget {
  const ProviderManagementScreen({super.key});

  @override
  Widget build(BuildContext context) => const LiveModelsFinderScreen();
}
