import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/user_profile.dart';

/// User-facing authentication error whose [toString] returns a clean message.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Persistence & authentication contract for user login and profile loading.
abstract interface class AuthRepository {
  /// Emits the authenticated [UserProfile], or `null` when signed out.
  Stream<UserProfile?> watchAuthState();

  /// Loads the currently authenticated user's profile, or `null` if signed out.
  Future<UserProfile?> getCurrentProfile();

  /// Signs in an existing user with [email] and [password].
  Future<UserProfile> signIn({required String email, required String password});

  /// Creates a new user account and profile row.
  Future<UserProfile> signUp({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String password,
  });

  /// Sends a password reset email to [email].
  Future<void> resetPassword(String email);

  /// Signs out the current user.
  Future<void> signOut();
}

/// Supabase Auth + Postgres `profiles` implementation of [AuthRepository].
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository({required this._client});

  final SupabaseClient _client;

  @override
  Stream<UserProfile?> watchAuthState() {
    return _client.auth.onAuthStateChange.asyncMap((AuthState state) async {
      final User? user = state.session?.user;
      if (user == null) {
        return null;
      }
      return _loadProfileForUser(user);
    });
  }

  @override
  Future<UserProfile?> getCurrentProfile() async {
    final User? user = _client.auth.currentUser;
    if (user == null) {
      return null;
    }
    return _loadProfileForUser(user);
  }

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final AuthResponse response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final User? user = response.user ?? _client.auth.currentUser;
      if (user == null) {
        throw const AuthFailure('Sign in failed. Please try again.');
      }
      return await _loadProfileForUser(user);
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  @override
  Future<UserProfile> signUp({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String password,
  }) async {
    try {
      final AuthResponse response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: <String, Object>{
          'full_name': fullName.trim(),
          'phone_number': phoneNumber.trim(),
        },
      );
      final User? user = response.user;
      if (user == null) {
        throw const AuthFailure('Account creation failed. Please try again.');
      }
      if (response.session == null) {
        throw const AuthFailure(
          'Account created! Please check your email to confirm before signing in.',
        );
      }
      return await _loadProfileForUser(
        user,
        fallbackName: fullName.trim(),
        fallbackPhone: phoneNumber.trim(),
      );
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  @override
  Future<void> resetPassword(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email.trim());
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  Future<UserProfile> _loadProfileForUser(
    User user, {
    String? fallbackName,
    String? fallbackPhone,
  }) async {
    try {
      final Map<String, dynamic>? row = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      if (row != null) {
        return UserProfile.fromMap(row);
      }
    } catch (_) {
      // Fall back to Auth metadata if the profiles row is not yet readable.
    }

    final Map<String, dynamic>? metadata = user.userMetadata;
    return UserProfile(
      id: user.id,
      email: user.email ?? '',
      fullName: fallbackName ?? (metadata?['full_name'] as String?) ?? '',
      phoneNumber:
          fallbackPhone ?? (metadata?['phone_number'] as String?) ?? '',
    );
  }
}

/// Offline in-memory implementation of [AuthRepository] for tests and local
/// runs without Supabase credentials configured.
class InMemoryAuthRepository implements AuthRepository {
  InMemoryAuthRepository({UserProfile? initialUser})
    : _currentUser = initialUser;

  final Map<String, ({UserProfile profile, String password})> _usersByEmail =
      {};
  final StreamController<UserProfile?> _controller =
      StreamController<UserProfile?>.broadcast();
  UserProfile? _currentUser;
  int _nextId = 1;

  @override
  Stream<UserProfile?> watchAuthState() => _controller.stream;

  @override
  Future<UserProfile?> getCurrentProfile() async => _currentUser;

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    final String key = email.trim().toLowerCase();
    final ({UserProfile profile, String password})? entry = _usersByEmail[key];
    if (entry == null || entry.password != password) {
      throw const AuthFailure('Invalid email or password.');
    }
    _currentUser = entry.profile;
    _controller.add(_currentUser);
    return entry.profile;
  }

  @override
  Future<UserProfile> signUp({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String password,
  }) async {
    final String key = email.trim().toLowerCase();
    if (_usersByEmail.containsKey(key)) {
      throw const AuthFailure('An account with this email already exists.');
    }
    final UserProfile profile = UserProfile(
      id: 'local_user_${_nextId++}',
      email: email.trim(),
      fullName: fullName.trim(),
      phoneNumber: phoneNumber.trim(),
    );
    _usersByEmail[key] = (profile: profile, password: password);
    _currentUser = profile;
    _controller.add(_currentUser);
    return profile;
  }

  @override
  Future<void> resetPassword(String email) async {}

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    unawaited(_controller.close());
  }
}
