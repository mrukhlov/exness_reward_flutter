import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user.dart';
import '../services/api_service.dart';

class AuthProvider with ChangeNotifier {
  AuthProvider(this._apiService) {
    restoreSession();
  }

  final ApiService _apiService;
  User? _user;
  bool _isLoading = false;
  bool _disposed = false;
  String? _restoreError;

  User? get user => _user;
  bool get isAuthenticated => _user != null;
  bool get isLoading => _isLoading;
  String? get restoreError => _restoreError;

  Future<void> restoreSession() async {
    if (_isLoading) return;
    _isLoading = true;
    _restoreError = null;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      if (token != null) {
        try {
          _user = await _apiService.getCurrentUser(token: token);
        } on ApiException catch (error) {
          if (!error.rejectsSession) rethrow;
          await _clearToken(prefs);
          _user = null;
        }
      }
    } catch (error) {
      debugPrint('Could not restore session: $error');
      _restoreError = 'Could not check your session. Try again.';
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    await _startSession(await _apiService.login(email, password));
  }

  Future<void> register(String email, String password, String fullName) async {
    await _startSession(await _apiService.register(email, password, fullName));
  }

  Future<void> _startSession(String token) async {
    final user = await _apiService.getCurrentUser(token: token);
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString('auth_token', token)) {
      throw StateError('Could not save your session');
    }
    _user = user;
    if (!_disposed) notifyListeners();
  }

  Future<void> logout() async {
    await _clearToken(await SharedPreferences.getInstance());
    _user = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> _clearToken(SharedPreferences prefs) async {
    await prefs.remove('auth_token');
    await prefs.remove('exness_user');
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
