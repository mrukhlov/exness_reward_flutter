import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'app/app_router.dart';
import 'app/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/events_provider.dart';
import 'providers/favorites_provider.dart';
import 'providers/location_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/venues_provider.dart';
import 'services/api_service.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.apiService});

  final ApiService? apiService;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider(
          create: (_) => http.Client(),
          dispose: (_, client) => client.close(),
        ),
        Provider(
          create: (context) =>
              apiService ?? ApiService(context.read<http.Client>()),
        ),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(
          create: (context) => AuthProvider(context.read<ApiService>()),
        ),
        ChangeNotifierProvider(create: (_) => LocationProvider()),
        ChangeNotifierProvider(
          create: (context) => VenuesProvider(context.read<ApiService>()),
        ),
        ChangeNotifierProvider(
          create: (context) => EventsProvider(
            context.read<ApiService>(),
            context.read<AuthProvider>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => FavoritesProvider(
            context.read<AuthProvider>(),
            context.read<ApiService>(),
          ),
        ),
      ],
      child: const _AppView(),
    );
  }
}

class _AppView extends StatefulWidget {
  const _AppView();

  @override
  State<_AppView> createState() => _AppViewState();
}

class _AppViewState extends State<_AppView> {
  GoRouter? _router;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final themeMode = context.select((ThemeProvider theme) => theme.themeMode);

    if (auth.isLoading || auth.restoreError != null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        // Leave the initial deep link for GoRouter when session restore finishes.
        builder: (context, _) => Scaffold(
          body: Center(
            child: auth.isLoading
                ? const CircularProgressIndicator(color: AppTheme.accent)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(auth.restoreError!),
                      TextButton(
                        onPressed: auth.restoreSession,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    return MaterialApp.router(
      title: 'Exness Rewards',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: _router ??= createRouter(auth),
    );
  }

  @override
  void dispose() {
    _router?.dispose();
    super.dispose();
  }
}
