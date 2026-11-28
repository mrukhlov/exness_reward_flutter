import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reward_flutter/providers/auth_provider.dart';
import 'package:reward_flutter/providers/events_provider.dart';
import 'package:reward_flutter/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('calendar tracks in-flight requests and cached data by month', () async {
    SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
    final marchResponse = Completer<http.Response>();
    final aprilResponse = Completer<http.Response>();
    final mayResponse = Completer<http.Response>();
    final client = MockClient((request) async {
      if (request.url.path == '/auth/me') {
        return http.Response(
          jsonEncode({
            'id': 'user',
            'name': 'User',
            'email': 'user@example.com',
          }),
          200,
        );
      }
      expect(request.url.path, '/events');
      switch (request.url.queryParameters['start_date']) {
        case '2026-03-01':
          expect(request.url.queryParameters['end_date'], '2026-03-31');
          return marchResponse.future;
        case '2026-04-01':
          return aprilResponse.future;
        case '2026-05-01':
          return mayResponse.future;
        default:
          throw StateError('Unexpected request: ${request.url}');
      }
    });
    addTearDown(client.close);

    final api = ApiService(client, baseUrl: 'https://rewards.test');
    final auth = AuthProvider(api);
    addTearDown(auth.dispose);
    final restored = Completer<void>();
    auth.addListener(() {
      if (!auth.isLoading && !restored.isCompleted) restored.complete();
    });
    await restored.future;
    expect(auth.isAuthenticated, isTrue);

    final provider = EventsProvider(api, auth);
    addTearDown(provider.dispose);
    final march = DateTime(2026, 3, 15);
    final april = DateTime(2026, 4, 1);
    final marchFetch = provider.fetchEventsForMonth(date: march);
    final aprilFetch = provider.fetchEventsForMonth(date: april);
    expect(provider.eventsForMonth(march).isLoading, isTrue);
    expect(provider.eventsForMonth(april).isLoading, isTrue);

    aprilResponse.complete(http.Response('[]', 503));
    await aprilFetch;
    expect(provider.eventsForMonth(april).error, isNotNull);
    expect(provider.eventsForMonth(march).isLoading, isTrue);
    expect(provider.eventsForMonth(march).error, isNull);

    marchResponse.complete(http.Response('[]', 200));
    await marchFetch;
    expect(provider.eventsForMonth(march).fetchedAt, isNotNull);
    expect(provider.eventsForMonth(april).error, isNotNull);

    final may = DateTime(2026, 5);
    final mayFetch = provider.fetchEventsForMonth(date: may);
    await auth.logout();
    mayResponse.complete(http.Response('[]', 200));
    await mayFetch;
    expect(provider.eventsForMonth(march).fetchedAt, isNull);
    expect(provider.eventsForMonth(may).fetchedAt, isNull);
  });
}
