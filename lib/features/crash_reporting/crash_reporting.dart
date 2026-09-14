import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'domain/services/crash_reporting_service.dart';
import 'presentation/screens/crash_reporting_screen.dart';

/// Setup crash reporting in the app
class CrashReportingSetup extends ConsumerWidget {
  const CrashReportingSetup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Initialize crash reporting
    ref.read(crashReportingServiceProvider).init();

    return const SizedBox.shrink();
  }
}

/// Extension to easily access crash reporting
extension CrashReportingExtension on WidgetRef {
  CrashReportingService get crashReporting =>
      read(crashReportingServiceProvider);
}
