import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../domain/models/user_profile.dart';

/// Manages authentication state and profile loading across the app.
class AuthViewModel extends ChangeNotifier {
  AuthViewModel({required this._authRepository});

  final AuthRepository _authRepository;
  StreamSubscription<UserProfile?>? _authSubscription;

  UserProfile? _currentUser;
  bool _isInitializing = true;
  bool _isDisposed = false;

  UserProfile? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isInitializing => _isInitializing;

  /// Loads any persisted session and subscribes to live auth state changes.
  Future<void> initialize() async {
    await _authSubscription?.cancel();
    bool receivedAuthEvent = false;
    _authSubscription = _authRepository.watchAuthState().listen((
      UserProfile? profile,
    ) {
      if (_isDisposed) {
        return;
      }
      receivedAuthEvent = true;
      _currentUser = profile;
      _isInitializing = false;
      notifyListeners();
    });

    try {
      final UserProfile? existing = await _authRepository.getCurrentProfile();
      if (_isDisposed || receivedAuthEvent) {
        return;
      }
      _currentUser = existing;
    } finally {
      if (!_isDisposed) {
        _isInitializing = false;
        notifyListeners();
      }
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    final UserProfile profile = await _authRepository.signIn(
      email: email,
      password: password,
    );
    if (!_isDisposed) {
      _currentUser = profile;
      notifyListeners();
    }
  }

  Future<void> signUp({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String password,
  }) async {
    final UserProfile profile = await _authRepository.signUp(
      fullName: fullName,
      email: email,
      phoneNumber: phoneNumber,
      password: password,
    );
    if (!_isDisposed) {
      _currentUser = profile;
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    await _authRepository.signInWithGoogle();
  }

  Future<void> resetPassword(String email) {
    return _authRepository.resetPassword(email);
  }

  /// Bypasses authentication with a local dev profile for testing.
  void skipLoginForDev() {
    if (_isDisposed) {
      return;
    }
    _currentUser = const UserProfile(
      id: 'dev_local_user',
      email: 'dev@local.test',
      fullName: 'Dev Tester',
    );
    _isInitializing = false;
    notifyListeners();
  }

  Future<void> signOut() async {
    await _authRepository.signOut();
    if (!_isDisposed) {
      _currentUser = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }
}
