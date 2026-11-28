import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../models/venue.dart';
import '../models/user.dart';
import '../models/event.dart';
import '../models/venue_category.dart';
import '../models/invite.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  bool get rejectsSession => statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

class ApiService {
  ApiService(this._client, {String? baseUrl})
    : _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<http.Response> _request(
    String endpoint, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? form,
    Map<String, String>? queryParameters,
    bool authenticated = true,
    String? authToken,
    bool throwOnError = true,
  }) async {
    final endpointUri = Uri.parse('$_baseUrl$endpoint');
    final uri = queryParameters == null || queryParameters.isEmpty
        ? endpointUri
        : endpointUri.replace(queryParameters: queryParameters);
    final request = http.Request(method, uri);
    if (authenticated) {
      final token =
          authToken ??
          (await SharedPreferences.getInstance()).getString('auth_token');
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
    }
    if (form != null) {
      request.bodyFields = form;
    } else {
      request.headers['Content-Type'] = 'application/json';
      if (body != null) request.body = jsonEncode(body);
    }

    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (throwOnError &&
        (response.statusCode < 200 || response.statusCode >= 300)) {
      throw ApiException(response.statusCode, _errorMessage(response));
    }
    return response;
  }

  String _errorMessage(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic>) {
        final detail = data['detail'] ?? data['message'];
        if (detail is List && detail.isNotEmpty) {
          return detail
              .map((item) => item is Map ? item['msg'] ?? item : item)
              .join(', ');
        }
        if (detail != null) return detail.toString();
      }
    } on FormatException {
      // A proxy or server can return a non-JSON error response.
    }
    return 'Request failed with status ${response.statusCode}';
  }

  Future<String> login(String email, String password) async {
    final response = await _request(
      ApiConfig.login,
      method: 'POST',
      form: {'username': email, 'password': password},
      authenticated: false,
    );
    return jsonDecode(response.body)['access_token'] as String;
  }

  Future<String> register(
    String email,
    String password,
    String fullName,
  ) async {
    final response = await _request(
      ApiConfig.register,
      method: 'POST',
      body: {'email': email, 'password': password, 'full_name': fullName},
      authenticated: false,
    );
    return jsonDecode(response.body)['access_token'] as String;
  }

  Future<User> getCurrentUser({String? token}) async {
    final response = await _request(ApiConfig.me, authToken: token);
    return User.fromJson(jsonDecode(response.body));
  }

  // Venues API
  Future<List<Venue>> getVenues({
    String? search,
    String? category,
    double? lat,
    double? lng,
  }) async {
    final queryParams = <String, String>{};
    if (search != null) queryParams['search'] = search;
    if (category != null) queryParams['category'] = category;
    if (lat != null) queryParams['lat'] = lat.toString();
    if (lng != null) queryParams['lng'] = lng.toString();

    final response = await _request(
      ApiConfig.venues,
      queryParameters: queryParams,
    );
    final List<dynamic> data = jsonDecode(response.body);
    return data.map((json) => Venue.fromJson(json)).toList();
  }

  Future<List<Venue>> getVenuesGrouped({
    String? search,
    double? lat,
    double? lng,
    String? sortBy,
  }) async {
    final queryParams = <String, String>{};
    if (search != null) queryParams['search'] = search;
    if (lat != null) queryParams['lat'] = lat.toString();
    if (lng != null) queryParams['lng'] = lng.toString();
    if (sortBy != null) queryParams['sort_by'] = sortBy;

    final response = await _request(
      ApiConfig.venuesGrouped,
      queryParameters: queryParams,
    );
    final groups = List<Map<String, dynamic>>.from(jsonDecode(response.body));
    return [
      for (final group in groups)
        for (final venue in group['venues'] as List? ?? const [])
          Venue.fromJson(venue as Map<String, dynamic>),
    ];
  }

  Future<Venue> getVenue(String venueId, {double? lat, double? lng}) async {
    final queryParams = <String, String>{};
    if (lat != null) queryParams['lat'] = lat.toString();
    if (lng != null) queryParams['lng'] = lng.toString();

    final response = await _request(
      '${ApiConfig.venues}/$venueId',
      queryParameters: queryParams,
    );
    return Venue.fromJson(jsonDecode(response.body));
  }

  Future<List<VenueCategory>> getCategories() async {
    final response = await _request(ApiConfig.venuesCategories);
    final List<dynamic> data = jsonDecode(response.body);
    return data.map((json) => VenueCategory.fromJson(json)).toList();
  }

  // Favorites API
  Future<List<Venue>> getFavorites() async {
    final response = await _request(ApiConfig.favorites);
    final List<dynamic> data = jsonDecode(response.body);
    return data.map((json) => Venue.fromJson(json)).toList();
  }

  Future<void> addFavorite(String venueId) async {
    await _request('${ApiConfig.favorites}/$venueId', method: 'POST');
  }

  Future<void> removeFavorite(String venueId) async {
    await _request('${ApiConfig.favorites}/$venueId', method: 'DELETE');
  }

  // Events API
  Future<List<Event>> getEvents({
    String? startDate,
    String? endDate,
    String? eventType,
  }) async {
    final queryParams = <String, String>{};
    if (startDate != null) queryParams['start_date'] = startDate;
    if (endDate != null) queryParams['end_date'] = endDate;
    if (eventType != null) queryParams['event_type'] = eventType;

    final response = await _request(
      ApiConfig.events,
      queryParameters: queryParams,
    );
    final List<dynamic> data = jsonDecode(response.body);
    return data.map((json) => Event.fromJson(json)).toList();
  }

  Future<Event> getEvent(String eventId) async {
    final response = await _request('${ApiConfig.events}/$eventId');
    return Event.fromJson(jsonDecode(response.body));
  }

  // Invite API
  Future<void> sendInvite(String email) async {
    await _request(
      ApiConfig.invite,
      method: 'POST',
      body: {'email': email, 'role': 'Spouse'},
    );
  }

  Future<List<Invite>> getMyInvites() async {
    final response = await _request(ApiConfig.myInvites);
    final List<dynamic> data = jsonDecode(response.body);
    return data.map((json) => Invite.fromJson(json)).toList();
  }

  Future<void> revokeInvite(String inviteId) async {
    await _request(ApiConfig.revokeInvite(inviteId), method: 'DELETE');
  }

  // Venue requests API
  // Returns the HTTP status code: 201 = created, 409 = duplicate pending request
  Future<int> createVenueRequest({
    required String name,
    String? categoryId,
    required String locationName,
    required String address,
    String? comment,
  }) async {
    final response = await _request(
      ApiConfig.venueRequests,
      method: 'POST',
      throwOnError: false,
      body: {
        'name': name,
        if (categoryId != null) 'category_id': categoryId,
        'location_name': locationName,
        'address': address,
        if (comment != null) 'comment': comment,
      },
    );
    return response.statusCode;
  }

  // Event requests API
  // Returns the HTTP status code: 201 = created, 409 = duplicate pending request
  Future<int> createEventRequest({
    required String title,
    required String date,
    required String startTime,
    required String endTime,
    required String location,
    required String address,
    String? description,
  }) async {
    final response = await _request(
      ApiConfig.eventRequests,
      method: 'POST',
      throwOnError: false,
      body: {
        'title': title,
        'date': date,
        'start_time': startTime,
        'end_time': endTime,
        'location': location,
        'address': address,
        if (description != null) 'description': description,
      },
    );
    return response.statusCode;
  }
}
