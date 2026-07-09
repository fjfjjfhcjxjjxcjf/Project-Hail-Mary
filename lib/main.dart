import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:doclingo/core/router/app_router.dart';

void main() {
  debugPrintRebuildDirtyWidgets = true;
  runApp(const ProviderScope(child: DocLingoApp()));
}

class DocLingoApp extends ConsumerWidget {
  const DocLingoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      routerConfig: ref.watch(appRouterProvider),
      title: 'DocLingo',
      debugShowCheckedModeBanner: false,
    );
  }
}