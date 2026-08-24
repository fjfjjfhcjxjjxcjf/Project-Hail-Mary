import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';

/// Widget that only loads content when it's visible on screen
class LazyLoadingWidget extends ConsumerStatefulWidget {
  final Widget Function(BuildContext context, dynamic snapshot) builder;
  final Future<dynamic> Function() loader;
  final Widget? placeholder;
  final Widget? errorWidget;
  final double threshold;

  const LazyLoadingWidget({
    super.key,
    required this.builder,
    required this.loader,
    this.placeholder,
    this.errorWidget,
    this.threshold = 100,
  });

  @override
  ConsumerState<LazyLoadingWidget> createState() => _LazyLoadingWidgetState();
}

class _LazyLoadingWidgetState extends ConsumerState<LazyLoadingWidget>
    with WidgetsBindingObserver {
  dynamic _snapshot;
  Timer? _debounceTimer;
  bool _isVisible = false;
  final _controller = StreamController<void>.broadcast();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleLoad();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.close();
    _debounceTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // Check if widget is visible
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox) {
      final position = renderObject.localToGlobal(Offset.zero);
      final isVisible = position.dy > -widget.threshold &&
                        position.dy < (MediaQuery.of(context).size.height + widget.threshold);
      
      if (isVisible != _isVisible) {
        _isVisible = isVisible;
        if (_isVisible) {
          _scheduleLoad();
        }
      }
    }
  }

  void _scheduleLoad() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 100), () {
      if (_isVisible && _snapshot == null) {
        _loadData();
      }
    });
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() {
        _snapshot = const AsyncSnapshot<String>(
          ConnectionState.waiting,
          null,
          null,
          false,
        );
      });
    }

    try {
      final data = await widget.loader();
      if (mounted) {
        setState(() {
          _snapshot = AsyncSnapshot<String>(
            ConnectionState.done,
            data,
            null,
            false,
          );
        });
        _controller.add(null);
      }
    } catch (e, stackTrace) {
      if (mounted) {
        setState(() {
          _snapshot = AsyncSnapshot<String>(
            ConnectionState.done,
            null,
            e,
            stackTrace,
          );
        });
        _controller.addError(e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_snapshot == null) {
      return widget.placeholder ?? 
        const Center(child: CircularProgressIndicator());
    }

    if (_snapshot is AsyncSnapshot && (_snapshot as AsyncSnapshot).hasError) {
      return widget.errorWidget ?? 
        const Center(child: Icon(Icons.error_outline, color: Colors.red));
    }

    return widget.builder(context, _snapshot);
  }
}

/// Provider for lazy loading state
final lazyLoadingProvider = StateProvider<Map<String, dynamic>>((ref) => {});

/// Mixin for lazy loading in stateful widgets
mixin LazyLoadMixin<T extends StatefulWidget> on State<T> {
  final Map<String, Future<dynamic>?> _loadingFutures = {};
  final Map<String, bool> _loaded = {};

  Future<T?> loadLazyData(String key, Future<T> Function() loader) async {
    if (_loaded[key] == true) return null;
    if (_loadingFutures[key] != null) return null;

    _loadingFutures[key] = loader();
    
    try {
      final result = await _loadingFutures[key];
      _loaded[key] = true;
      return result;
    } finally {
      _loadingFutures.remove(key);
    }
  }

  void resetLazyLoad(String key) {
    _loaded[key] = false;
    _loadingFutures.remove(key);
  }

  void resetAllLazyLoads() {
    _loaded.clear();
    _loadingFutures.clear();
  }
}
