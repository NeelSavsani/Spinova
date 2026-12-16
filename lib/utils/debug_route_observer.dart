import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Centralized [NavigatorObserver] for Spinova that logs navigation lifecycle
/// transitions (`PUSH`, `POP`, `REPLACE`, `REMOVE`) in debug builds.
class DebugRouteObserver extends NavigatorObserver {
  DebugRouteObserver({
    this.enableInRelease = false,
    void Function(String message)? logger,
  }) : _logger = logger ?? debugPrint;

  /// When `false` (default), logs only when [kDebugMode] is `true`.
  final bool enableInRelease;

  final void Function(String message) _logger;

  static const String _fallbackUnnamedRoute = 'Unnamed Route';

  bool get _shouldLog => kDebugMode || enableInRelease;

  String _formatRouteName(Route<dynamic>? route) {
    if (route == null) return 'None';
    final String? name = route.settings.name;
    if (name == null || name.trim().isEmpty) {
      return _fallbackUnnamedRoute;
    }
    return name;
  }

  String _formatRouteType(Route<dynamic>? route) {
    if (route == null) return 'Unknown';
    return route.runtimeType.toString();
  }

  void _emitLog(List<String> lines) {
    if (!_shouldLog) return;
    final StringBuffer buffer = StringBuffer()
      ..writeln('========== SPINOVA NAVIGATION DEBUG ==========');
    for (final String line in lines) {
      buffer.writeln(line);
    }
    buffer.write('==============================================');
    _logger(buffer.toString());
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _emitLog(<String>[
      'Event       : PUSH',
      'Current     : ${_formatRouteName(route)}',
      'Previous    : ${_formatRouteName(previousRoute)}',
      'Route Type  : ${_formatRouteType(route)}',
    ]);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _emitLog(<String>[
      'Event       : POP',
      'Closed      : ${_formatRouteName(route)}',
      'Destination : ${_formatRouteName(previousRoute)}',
      'Route Type  : ${_formatRouteType(route)}',
    ]);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _emitLog(<String>[
      'Event       : REPLACE',
      'Old         : ${_formatRouteName(oldRoute)}',
      'New         : ${_formatRouteName(newRoute)}',
      'Route Type  : ${_formatRouteType(newRoute ?? oldRoute)}',
    ]);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _emitLog(<String>[
      'Event       : REMOVE',
      'Removed     : ${_formatRouteName(route)}',
      'Previous    : ${_formatRouteName(previousRoute)}',
      'Route Type  : ${_formatRouteType(route)}',
    ]);
  }
}
