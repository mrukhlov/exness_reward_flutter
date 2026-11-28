import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../models/event.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import 'auth_provider.dart';

class MonthEvents {
  const MonthEvents({
    this.events = const [],
    this.isLoading = false,
    this.error,
    this.fetchedAt,
  });

  final List<Event> events;
  final bool isLoading;
  final String? error;
  final DateTime? fetchedAt;
}

class EventsProvider with ChangeNotifier {
  EventsProvider(this._apiService, this._authProvider)
    : _user = _authProvider.user {
    _authProvider.addListener(_onAuthChanged);
  }

  static const _cacheLifetime = Duration(minutes: 5);
  final ApiService _apiService;
  final AuthProvider _authProvider;
  final _months = <DateTime, MonthEvents>{};
  User? _user;
  DateTime? _lastSelectedDate;

  DateTime? get lastSelectedDate => _lastSelectedDate;

  MonthEvents eventsForMonth(DateTime date) =>
      _months[DateTime(date.year, date.month)] ?? const MonthEvents();

  Future<void> fetchEventsForMonth({
    required DateTime date,
    bool forceRefresh = false,
  }) async {
    if (_user == null) return;
    final month = DateTime(date.year, date.month);
    final current = eventsForMonth(month);
    final fetchedAt = current.fetchedAt;
    if (current.isLoading ||
        (!forceRefresh &&
            current.error == null &&
            fetchedAt != null &&
            DateTime.now().difference(fetchedAt) < _cacheLifetime)) {
      return;
    }

    final loading = MonthEvents(events: current.events, isLoading: true);
    _months[month] = loading;
    notifyListeners();

    MonthEvents result;
    try {
      final formatter = DateFormat('yyyy-MM-dd');
      final events = await _apiService.getEvents(
        startDate: formatter.format(month),
        endDate: formatter.format(DateTime(month.year, month.month + 1, 0)),
      );
      result = MonthEvents(
        events: List.unmodifiable(events),
        fetchedAt: DateTime.now(),
      );
    } catch (error) {
      debugPrint('Could not load events: $error');
      result = MonthEvents(
        events: current.events,
        error: 'Could not load events.',
      );
    }

    if (!identical(_months[month], loading)) return;
    _months[month] = result;
    notifyListeners();
  }

  void setLastSelectedDate(DateTime date) {
    _lastSelectedDate = date;
  }

  void _onAuthChanged() {
    final user = _authProvider.user;
    if (identical(user, _user)) return;
    _user = user;
    _months.clear();
    _lastSelectedDate = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _months.clear();
    super.dispose();
  }
}
