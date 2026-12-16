# Spinova Project Rules

## Navigation & Global NavigatorObserver

GLOBAL NAVIGATION OBSERVER RULE:

Spinova uses a centralized NavigatorObserver for navigation debugging.

Whenever a new screen, route, or navigation flow is added or modified:

- Assign meaningful route names.
- Ensure the route is connected to the existing global navigation observer.
- Ensure PUSH, POP, REPLACE, and REMOVE events are logged.
- Do not bypass the centralized routing configuration.
- Do not create duplicate NavigatorObserver instances.
- Preserve the existing navigation architecture.

All future navigation-related implementations must follow this convention automatically.

### Project Convention Details

- **Observer Implementation**: [lib/utils/debug_route_observer.dart](lib/utils/debug_route_observer.dart) (`DebugRouteObserver`).
- **Central Registration**: Registered once in `MaterialApp.navigatorObservers` inside `SpinovaApp` ([lib/main.dart](lib/main.dart)).
- **Route Naming Convention**: Use clear, unique leading-slash route names (for example: `/splash`, `/home`, `/tv-display`, `/admin`, `/settings`, `/wheel-editor`, `/history`, `/winning-chances`, `/dialog/<name>`). Avoid unnamed routes wherever possible.
- **No Bypassing**: Always navigate through the root `MaterialApp` `Navigator` (or centrally registered routes) so every `PUSH`, `POP`, `REPLACE`, and `REMOVE` transition is logged automatically without creating separate `Navigator` widgets or duplicate observers.
