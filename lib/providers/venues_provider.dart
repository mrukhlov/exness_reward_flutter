import 'package:flutter/foundation.dart';

import '../models/venue.dart';
import '../services/api_service.dart';

typedef _DiscoverQuery = ({
  String? search,
  double? lat,
  double? lng,
  String sortBy,
});

class VenuesProvider with ChangeNotifier {
  VenuesProvider(this._apiService);

  static const _cacheLifetime = Duration(minutes: 5);
  final ApiService _apiService;
  bool _disposed = false;

  List<String> _categories = const ['All'];
  Future<void>? _categoriesRequest;
  DateTime? _categoriesFetchedAt;

  List<Venue> _mapVenues = const [];
  bool _isMapLoading = false;
  String? _mapError;
  DateTime? _mapFetchedAt;

  List<Venue> _discoverVenues = const [];
  bool _isDiscoverLoading = false;
  String? _discoverError;
  _DiscoverQuery? _discoverQuery;
  DateTime? _discoverFetchedAt;
  int _discoverRequest = 0;

  List<String> get categories => _categories;
  List<Venue> get mapVenues => _mapVenues;
  bool get isMapLoading => _isMapLoading;
  String? get mapError => _mapError;
  List<Venue> get discoverVenues => _discoverVenues;
  bool get isDiscoverLoading => _isDiscoverLoading;
  String? get discoverError => _discoverError;

  bool _isFresh(DateTime? fetchedAt) =>
      fetchedAt != null &&
      DateTime.now().difference(fetchedAt) < _cacheLifetime;

  Future<void> _loadCategories({bool forceRefresh = false}) {
    if (!forceRefresh && _isFresh(_categoriesFetchedAt)) return Future.value();
    return _categoriesRequest ??= _fetchCategories();
  }

  Future<void> _fetchCategories() async {
    try {
      final categories = await _apiService.getCategories();
      _categories = List.unmodifiable([
        'All',
        ...categories.map((category) => category.name),
      ]);
      _categoriesFetchedAt = DateTime.now();
      if (!_disposed) notifyListeners();
    } finally {
      _categoriesRequest = null;
    }
  }

  Future<void> loadMapVenues({bool forceRefresh = false}) async {
    if (_isMapLoading ||
        (!forceRefresh && _mapError == null && _isFresh(_mapFetchedAt))) {
      return;
    }
    _isMapLoading = true;
    _mapError = null;
    notifyListeners();

    try {
      final (venues, _) = await (
        _apiService.getVenues(),
        _loadCategories(forceRefresh: forceRefresh),
      ).wait;
      _mapVenues = List.unmodifiable(venues);
      _mapFetchedAt = DateTime.now();
    } catch (error) {
      debugPrint('Could not load map venues: $error');
      _mapError = 'Could not load map venues.';
    } finally {
      _isMapLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> loadDiscoverVenues({
    String? search,
    double? lat,
    double? lng,
    String sortBy = 'name',
    bool forceRefresh = false,
  }) async {
    final query = (search: search, lat: lat, lng: lng, sortBy: sortBy);
    if (query == _discoverQuery) {
      if (_isDiscoverLoading ||
          (!forceRefresh &&
              _discoverError == null &&
              _isFresh(_discoverFetchedAt))) {
        return;
      }
    } else {
      _discoverQuery = query;
      _discoverVenues = const [];
      _discoverFetchedAt = null;
    }

    final request = ++_discoverRequest;
    _isDiscoverLoading = true;
    _discoverError = null;
    notifyListeners();

    try {
      final (venues, _) = await (
        _apiService.getVenuesGrouped(
          search: search,
          lat: lat,
          lng: lng,
          sortBy: sortBy,
        ),
        _loadCategories(forceRefresh: forceRefresh),
      ).wait;
      if (request != _discoverRequest) return;
      _discoverVenues = List.unmodifiable(venues);
      _discoverFetchedAt = DateTime.now();
    } catch (error) {
      if (request != _discoverRequest) return;
      debugPrint('Could not load Discover venues: $error');
      _discoverError = 'Could not load venues.';
    } finally {
      if (request == _discoverRequest) {
        _isDiscoverLoading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
