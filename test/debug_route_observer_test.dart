import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spinova/main.dart';
import 'package:spinova/services/qr_session_service.dart';
import 'package:spinova/services/spin_history_service.dart';
import 'package:spinova/utils/debug_route_observer.dart';

class _TestQrSessionService extends QrSessionService {
  _TestQrSessionService()
      : super(client: MockClient((_) async => http.Response('{}', 200)));

  @override
  Future<QrSession> createSession() async {
    return const QrSession(
      token: 'observer_test_token',
      scanUrl: 'https://spinova-app-9482.web.app/scan?token=observer_test_token',
    );
  }

  @override
  Stream<bool> watchSessionScanned(
    String token, {
    Duration pollInterval = const Duration(milliseconds: 900),
  }) {
    return const Stream<bool>.empty();
  }
}

void main() {
  group('DebugRouteObserver', () {
    testWidgets(
      'logs startup, splash->home replace, push, pop, remove, dialog, and unnamed route',
      (WidgetTester tester) async {
        final List<String> logs = <String>[];
        final DebugRouteObserver observer = DebugRouteObserver(logger: logs.add);

        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: <NavigatorObserver>[observer],
            initialRoute: '/splash',
            routes: <String, WidgetBuilder>{
              '/splash': (BuildContext context) => const Scaffold(
                    body: Text('Splash Screen'),
                  ),
              '/home': (BuildContext context) => const Scaffold(
                    body: Text('Home Screen'),
                  ),
              '/admin': (BuildContext context) => const Scaffold(
                    body: Text('Admin Screen'),
                  ),
            },
          ),
        );

        // 1. Startup -> PUSH /splash
        expect(logs.length, 1);
        expect(logs.last, contains('SPINOVA NAVIGATION DEBUG'));
        expect(logs.last, contains('Event       : PUSH'));
        expect(logs.last, contains('Current     : /splash'));
        expect(logs.last, contains('Previous    : None'));
        expect(logs.last, contains('Route Type  : MaterialPageRoute<dynamic>'));

        final NavigatorState navigator =
            tester.state<NavigatorState>(find.byType(Navigator));

        // 2 & 5. Splash -> Home (REPLACE)
        navigator.pushReplacementNamed('/home');
        await tester.pumpAndSettle();
        expect(logs.last, contains('Event       : REPLACE'));
        expect(logs.last, contains('Old         : /splash'));
        expect(logs.last, contains('New         : /home'));

        // 3. Opening a new named screen (PUSH)
        navigator.pushNamed('/admin');
        await tester.pumpAndSettle();
        expect(logs.last, contains('Event       : PUSH'));
        expect(logs.last, contains('Current     : /admin'));
        expect(logs.last, contains('Previous    : /home'));

        // 4. Navigating back (POP)
        navigator.pop();
        await tester.pumpAndSettle();
        expect(logs.last, contains('Event       : POP'));
        expect(logs.last, contains('Closed      : /admin'));
        expect(logs.last, contains('Destination : /home'));

        // 6. Removing a route (REMOVE)
        final MaterialPageRoute<void> removableRoute = MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/history'),
          builder: (_) => const Scaffold(body: Text('History')),
        );
        navigator.push(removableRoute);
        await tester.pumpAndSettle();
        navigator.removeRoute(removableRoute);
        await tester.pump();
        expect(logs.last, contains('Event       : REMOVE'));
        expect(logs.last, contains('Removed     : /history'));

        // 7a. Opening and closing a named dialog (PUSH + POP)
        showDialog<void>(
          context: navigator.context,
          routeSettings: const RouteSettings(name: '/dialog/confirm'),
          builder: (BuildContext dialogContext) => AlertDialog(
            title: const Text('Confirm'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(logs.last, contains('Event       : PUSH'));
        expect(logs.last, contains('Current     : /dialog/confirm'));
        expect(logs.last, contains('Route Type  : DialogRoute<void>'));

        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(logs.last, contains('Event       : POP'));
        expect(logs.last, contains('Closed      : /dialog/confirm'));
        expect(logs.last, contains('Destination : /home'));

        // 8. Unnamed route fallback includes 'Unnamed Route' and Route Type
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('No Name')),
          ),
        );
        await tester.pumpAndSettle();
        expect(logs.last, contains('Current     : Unnamed Route'));
        expect(logs.last, contains('Route Type  : MaterialPageRoute<void>'));
      },
    );

    testWidgets(
      'SpinovaApp automatically tracks newly added routes without registering another observer',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final List<String> logs = <String>[];
        final DebugRouteObserver observer = DebugRouteObserver(logger: logs.add);
        final _TestQrSessionService qrService = _TestQrSessionService();

        await tester.pumpWidget(
          SpinovaApp(
            qrSessionService: qrService,
            historyService: SpinHistoryService(),
            routeObserver: observer,
            routes: <String, WidgetBuilder>{
              '/wheel-editor': (_) => const Scaffold(
                    body: Text('Future Wheel Editor Screen'),
                  ),
            },
          ),
        );
        await tester.pump();

        // Single global observer tracked app startup ('/')
        final MaterialApp app =
            tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(app.navigatorObservers?.length, 1);
        expect(logs.first, contains('Event       : PUSH'));
        expect(logs.first, contains('Current     : /'));

        // Navigating to a new route '/wheel-editor' is tracked automatically
        final NavigatorState navigator = tester.state<NavigatorState>(
          find.byType(Navigator),
        );
        navigator.pushNamed('/wheel-editor');
        await tester.pumpAndSettle();

        expect(find.text('Future Wheel Editor Screen'), findsOneWidget);
        expect(logs.last, contains('Event       : PUSH'));
        expect(logs.last, contains('Current     : /wheel-editor'));
        expect(logs.last, contains('Previous    : /'));

        navigator.pop();
        await tester.pumpAndSettle();
        expect(logs.last, contains('Event       : POP'));
        expect(logs.last, contains('Closed      : /wheel-editor'));
        expect(logs.last, contains('Destination : /'));

        qrService.dispose();
      },
    );
  });
}
