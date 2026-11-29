import 'package:go_router/go_router.dart';

import '../providers/auth_provider.dart';
import '../screens/welcome_screen.dart';
import '../screens/login_screen.dart';
import '../screens/invite_screen.dart';
import '../screens/venue_list_screen.dart';
import '../screens/map_screen.dart';
import '../screens/events_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/venue_detail_screen.dart';
import '../screens/saved_places_screen.dart';
import '../screens/event_detail_screen.dart';
import '../screens/suggest_event_screen.dart';
import '../screens/suggest_place_screen.dart';
import 'main_tab_scaffold.dart';

GoRouter createRouter(AuthProvider authProvider) {
  return GoRouter(
    initialLocation: '/welcome',
    refreshListenable: authProvider,
    routes: [
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        redirect: (context, state) => '/welcome',
      ),
      GoRoute(
        path: '/invite',
        builder: (context, state) => const InviteScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => MainTabScaffold(child: child),
        routes: [
          GoRoute(
            path: '/discover',
            builder: (context, state) => const VenueListScreen(),
          ),
          GoRoute(
            path: '/map',
            builder: (context, state) {
              final venueId = state.uri.queryParameters['venueId'];
              return MapScreen(selectedVenueId: venueId);
            },
          ),
          GoRoute(
            path: '/events',
            builder: (context, state) {
              final date = state.uri.queryParameters['selectedDate'];
              return EventsScreen(
                requestedDate: date == null ? null : DateTime.tryParse(date),
              );
            },
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: '/venue/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return VenueDetailScreen(venueId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/saved-places',
        builder: (context, state) => const SavedPlacesScreen(),
      ),
      GoRoute(
        path: '/suggest-place',
        builder: (context, state) => const SuggestPlaceScreen(),
      ),
      GoRoute(
        path: '/suggest-event',
        builder: (context, state) => const SuggestEventScreen(),
      ),
      GoRoute(
        path: '/event/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return EventDetailScreen(eventId: id);
        },
      ),
    ],
    redirect: (context, state) {
      final location = state.matchedLocation;
      final isPublicRoute =
          location == '/welcome' ||
          location == '/login' ||
          location == '/register';

      if (!authProvider.isAuthenticated && !isPublicRoute) {
        return '/welcome';
      }

      if (location == '/invite' && authProvider.user?.canInviteSpouse != true) {
        return '/profile';
      }

      if (authProvider.isAuthenticated && isPublicRoute) {
        return '/discover';
      }

      return null;
    },
  );
}
