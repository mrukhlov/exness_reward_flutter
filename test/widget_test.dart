import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reward_flutter/main.dart';
import 'package:reward_flutter/screens/event_detail_screen.dart';
import 'package:reward_flutter/screens/invite_screen.dart';
import 'package:reward_flutter/screens/map_screen.dart';
import 'package:reward_flutter/screens/profile_screen.dart';
import 'package:reward_flutter/screens/welcome_screen.dart';
import 'package:reward_flutter/services/api_service.dart';
import 'package:reward_flutter/widgets/map/google_map_view.dart';
import 'package:reward_flutter/widgets/map/unified_map_controller.dart';
import 'package:reward_flutter/widgets/map/venue_detail_card.dart';
import 'package:reward_flutter/widgets/saved_places/saved_places_list_item.dart';
import 'package:reward_flutter/widgets/venue_list/venue_list_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a signed-out user opening Map goes to Welcome', (tester) async {
    await pumpApp(tester, '/map', (request) {
      throw StateError('Unexpected request: ${request.url}');
    });

    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(MapScreen), findsNothing);
  });

  for (final (role, canInvite) in [
    ('Employee', true),
    ('Admin', true),
    ('Partner', false),
    ('Spouse', false),
  ]) {
    testWidgets('$role opens an invite link after session restore', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
      var inviteListRequests = 0;
      await pumpApp(tester, '/invite', (request) async {
        switch (request.url.path) {
          case '/auth/me':
            return jsonResponse({...user, 'role': role});
          case '/invite':
            inviteListRequests++;
            return jsonResponse([]);
          case '/users/favorites':
            return jsonResponse([]);
          default:
            throw StateError('Unexpected request: ${request.url}');
        }
      });

      await tester.pumpAndSettle();
      expect(
        find.byType(canInvite ? InviteScreen : ProfileScreen),
        findsOneWidget,
      );
      expect(inviteListRequests, canInvite ? 1 : 0);
    });
  }

  testWidgets(
    'session recovery preserves the token until the server rejects it',
    (tester) async {
      SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
      var status = 503;
      await pumpApp(tester, '/map', (request) async {
        expect(request.url.path, '/auth/me');
        expect(request.headers['Authorization'], 'Bearer session-token');
        return jsonResponse({'detail': 'Unavailable'}, status: status);
      });

      await tester.pumpAndSettle();
      expect(
        find.text('Could not check your session. Try again.'),
        findsOneWidget,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('auth_token'), 'session-token');
      expect(find.byType(MapScreen), findsNothing);

      status = 401;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(prefs.getString('auth_token'), isNull);
      expect(find.byType(WelcomeScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Map pans to a deep-linked venue and then to a tapped marker',
    (tester) async {
      SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
      final catalog = Completer<http.Response>();
      final requests = <String>[];
      final controller = RecordingMapController();

      await pumpApp(tester, '/map?venueId=harbor', (request) async {
        requests.add(request.url.path);
        switch (request.url.path) {
          case '/auth/me':
            return jsonResponse(user);
          case '/venues':
            return catalog.future;
          case '/venues/categories':
            return jsonResponse(categories);
          case '/users/favorites':
            return jsonResponse([]);
          default:
            throw StateError('Unexpected request: ${request.url}');
        }
      });

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(MapScreen), findsOneWidget);
      expect(requests, contains('/venues'));
      expect(find.byType(VenueDetailCard), findsNothing);

      tester
          .widget<GoogleMapView>(find.byType(GoogleMapView))
          .onMapCreated(controller);
      final garden = {...harbor, 'id': 'garden', 'lat': 34.70, 'lng': 33.08};
      catalog.complete(jsonResponse([harbor, garden]));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final card = tester.widget<VenueDetailCard>(find.byType(VenueDetailCard));
      expect(card.venue.id, 'harbor');
      expect(requests, isNot(contains('/venues/grouped')));
      expect(controller.moves, [(harbor['lat'], harbor['lng'], null)]);

      tester
          .widget<GoogleMapView>(find.byType(GoogleMapView))
          .onVenueSelected('garden');
      await tester.pump();
      expect(
        tester.widget<VenueDetailCard>(find.byType(VenueDetailCard)).venue.id,
        'garden',
      );
      expect(controller.moves, [
        (harbor['lat'], harbor['lng'], null),
        (garden['lat'], garden['lng'], null),
      ]);
    },
    variant: TargetPlatformVariant({TargetPlatform.linux}),
  );

  testWidgets(
    'Map keeps clusters stable until the camera finishes zooming',
    (tester) async {
      SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
      final nearby = {...harbor, 'id': 'nearby', 'lat': 34.671};
      final catalog = Completer<http.Response>();
      await pumpApp(tester, '/map', (request) async {
        switch (request.url.path) {
          case '/auth/me':
            return jsonResponse(user);
          case '/venues':
            return catalog.future;
          case '/venues/categories':
            return jsonResponse(categories);
          default:
            throw StateError('Unexpected request: ${request.url}');
        }
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      catalog.complete(jsonResponse([harbor, nearby]));
      await tester.pump();
      await tester.pump();

      gmaps.GoogleMap map() =>
          tester.widget<gmaps.GoogleMap>(find.byType(gmaps.GoogleMap));
      Set<String> markerIds() =>
          map().markers.map((marker) => marker.markerId.value).toSet();

      expect(markerIds().single, startsWith('cluster_'));
      map().onCameraMove!(
        const gmaps.CameraPosition(
          target: gmaps.LatLng(34.67, 33.04),
          zoom: 14.5,
        ),
      );
      await tester.pump();
      expect(markerIds().single, startsWith('cluster_'));

      map().onCameraIdle!();
      await tester.pump();
      expect(markerIds(), {'harbor', 'nearby'});
    },
    variant: TargetPlatformVariant({TargetPlatform.linux}),
  );

  testWidgets('Discover clears a search and disregards a late response', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1100);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final oldSearch = Completer<http.Response>();
    final garden = {...harbor, 'id': 'garden', 'name': 'Garden'};
    await pumpApp(tester, '/discover', (request) async {
      switch (request.url.path) {
        case '/auth/me':
          return jsonResponse(user);
        case '/venues/categories':
          return jsonResponse(categories);
        case '/venues/grouped':
          switch (request.url.queryParameters['search']) {
            case 'Harbor':
              return oldSearch.future;
            case 'Garden':
              return groupedVenues([garden]);
            case null:
              return groupedVenues([harbor, garden]);
          }
      }
      throw StateError('Unexpected request: ${request.url}');
    });

    List<String> visibleVenues() => tester
        .widgetList<VenueListItem>(find.byType(VenueListItem))
        .map((item) => item.venue.id)
        .toList();

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(visibleVenues(), ['harbor', 'garden']);
    await tester.enterText(find.byType(TextField), 'Harbor');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), 'Garden');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(visibleVenues(), ['garden']);

    oldSearch.complete(groupedVenues([harbor]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(visibleVenues(), ['garden']);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(visibleVenues(), ['harbor', 'garden']);
  });

  testWidgets('leaving event details discards the pending result', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
    final event = Completer<http.Response>();
    var eventRequested = false;
    await pumpApp(tester, '/event/late', (request) async {
      switch (request.url.path) {
        case '/auth/me':
          return jsonResponse(user);
        case '/events/late':
          eventRequested = true;
          return event.future;
        case '/users/favorites':
          return jsonResponse([]);
        default:
          throw StateError('Unexpected request: ${request.url}');
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(eventRequested, isTrue);
    GoRouter.of(tester.element(find.byType(EventDetailScreen))).go('/profile');
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);

    event.complete(jsonResponse({'detail': 'Event unavailable'}, status: 404));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Saved Places updates only when removal succeeds', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'auth_token': 'session-token'});
    final removal = Completer<http.Response>();
    var reads = 0;
    var deletes = 0;
    await pumpApp(tester, '/saved-places', (request) async {
      switch (request.url.path) {
        case '/auth/me':
          return jsonResponse(user);
        case '/users/favorites':
          reads++;
          return jsonResponse([harbor]);
        case '/users/favorites/harbor':
          expect(request.method, 'DELETE');
          deletes++;
          return deletes == 1
              ? removal.future
              : jsonResponse({'status': 'removed'});
        default:
          throw StateError('Unexpected request: ${request.url}');
      }
    });

    await tester.pumpAndSettle();
    final row = find.byType(SavedPlacesListItem);
    final heart = find.descendant(
      of: row,
      matching: find.byIcon(Icons.favorite),
    );
    expect(row, findsOneWidget);
    await tester.tap(heart);
    await tester.pump();
    expect(tester.widget<SavedPlacesListItem>(row).onToggleFavorite, isNull);
    expect(reads, 1);

    removal.complete(jsonResponse({}, status: 503));
    await tester.pumpAndSettle();
    expect(row, findsOneWidget);
    expect(
      find.text('Could not update saved places. Try again.'),
      findsOneWidget,
    );
    await tester.tap(heart);
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    expect(deletes, 2);
    expect(reads, 2);
  });
}

Future<void> pumpApp(
  WidgetTester tester,
  String path,
  MockClientHandler handler,
) async {
  final dispatcher = tester.binding.platformDispatcher;
  dispatcher.defaultRouteNameTestValue = path;
  addTearDown(dispatcher.clearDefaultRouteNameTestValue);
  final client = MockClient(handler);
  addTearDown(client.close);
  await tester.pumpWidget(
    MyApp(apiService: ApiService(client, baseUrl: 'https://rewards.test')),
  );
}

class RecordingMapController implements UnifiedMapController {
  final moves = <(double, double, double?)>[];

  @override
  Future<void> animateTo(double lat, double lng, {double? zoom}) async {
    moves.add((lat, lng, zoom));
  }

  @override
  Future<void> zoomIn() async {}

  @override
  Future<void> zoomOut() async {}
}

http.Response jsonResponse(Object data, {int status = 200}) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response groupedVenues(List<Map<String, Object>> venues) => jsonResponse([
  {'venues': venues},
]);

const user = {
  'id': 'user',
  'name': 'Rewards User',
  'email': 'user@example.com',
};
const categories = [
  {'id': 'dining', 'name': 'Dining'},
];
const harbor = {
  'id': 'harbor',
  'name': 'Harbor',
  'type': 'Restaurant',
  'category': 'Dining',
  'lat': 34.67,
  'lng': 33.04,
};
