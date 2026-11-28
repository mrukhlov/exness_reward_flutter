import 'package:flutter/foundation.dart';

import '../models/user.dart';
import '../models/venue.dart';
import '../services/api_service.dart';
import 'auth_provider.dart';

class FavoritesProvider with ChangeNotifier {
  FavoritesProvider(this._authProvider, this._apiService) {
    _authProvider.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthProvider _authProvider;
  final ApiService _apiService;
  final _venues = <String, Venue>{};
  final _pending = <String>{};
  User? _user;
  bool _isLoading = false;
  bool _needsRefresh = false;
  String? _error;

  List<Venue> get venues => List.unmodifiable(_venues.values);
  int get count => _venues.length;
  bool get isLoading => _isLoading;
  String? get error => _error;

  bool isFavorite(String id) => _venues.containsKey(id);
  bool isUpdating(String id) => _pending.contains(id);

  void _onAuthChanged() {
    final user = _authProvider.user;
    if (identical(_user, user)) return;

    _user = user;
    _venues.clear();
    _pending.clear();
    _isLoading = false;
    _needsRefresh = false;
    _error = null;
    if (user != null) {
      loadFavorites();
    } else {
      notifyListeners();
    }
  }

  Future<void> loadFavorites() async {
    final user = _user;
    if (user == null || _isLoading || _pending.isNotEmpty) return;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final venues = await _apiService.getFavorites();
      if (!identical(user, _user)) return;
      _venues
        ..clear()
        ..addEntries(venues.map((venue) => MapEntry(venue.id, venue)));
      _needsRefresh = false;
    } catch (error) {
      if (!identical(user, _user)) return;
      debugPrint('Could not load saved places: $error');
      _error = 'Could not load saved places.';
    } finally {
      if (identical(user, _user)) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> toggleFavorite(Venue venue) async {
    final user = _user;
    final id = venue.id;
    if (user == null || _isLoading || isUpdating(id)) return;

    final shouldSave = !isFavorite(id);
    if (_needsRefresh || _error != null) {
      if (_pending.isNotEmpty) return;
      await loadFavorites();
      if (!identical(user, _user) || isUpdating(id)) return;
      if (_error != null) throw StateError(_error!);
      if (shouldSave == isFavorite(id)) return;
    }

    _pending.add(id);
    notifyListeners();
    try {
      if (shouldSave) {
        await _apiService.addFavorite(id);
      } else {
        await _apiService.removeFavorite(id);
      }
      if (!identical(user, _user)) return;
      if (shouldSave) {
        _venues[id] = venue;
      } else {
        _venues.remove(id);
      }
    } catch (_) {
      if (identical(user, _user)) _needsRefresh = true;
      rethrow;
    } finally {
      if (identical(user, _user)) {
        _pending.remove(id);
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _user = null;
    super.dispose();
  }
}
