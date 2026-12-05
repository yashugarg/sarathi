import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../app/flavor.dart';

/// Why a sign-in step failed; each maps to one localised message.
enum AuthFailure {
  invalidCode,
  expiredCode,
  network,
  tooManyRequests,
  invalidPhone,
  other,
}

class AuthException implements Exception {
  AuthException(this.failure);
  final AuthFailure failure;
  @override
  String toString() => 'AuthException($failure)';
}

/// Firebase Auth seam (PRD O-1). Fakes replace it in tests.
abstract class AuthGateway {
  /// Signs in anonymously when nobody is signed in yet.
  Future<void> ensureSignedIn();
  bool get isAnonymous;

  /// ID token, optionally force-refreshed (needed after the `farmer_id` claim changes).
  Future<String?> idToken({bool forceRefresh = false});

  /// The `farmer_id` custom claim of the current token, if any.
  Future<String?> farmerIdClaim({bool forceRefresh = false});

  /// Sends the OTP. Android may read it itself, which arrives as [onAutoCredential].
  void verifyPhone(
    String e164, {
    required void Function(String verificationId) onCodeSent,
    required void Function(Object credential) onAutoCredential,
    required void Function(AuthFailure failure) onFailed,
  });

  Future<Object> credentialFor(String verificationId, String smsCode);

  /// Links the credential to the anonymous account so the uid never changes. When the number
  /// already belongs to an account (a returning user on a new phone), signs in to that one (O-6).
  Future<void> applyCredential(Object credential);

  Future<void> signOut();
}

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuthGateway([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;
  final FirebaseAuth _auth;

  @override
  bool get isAnonymous => _auth.currentUser?.isAnonymous ?? true;

  @override
  Future<void> ensureSignedIn() async {
    if (_auth.currentUser == null) await _auth.signInAnonymously();
  }

  @override
  Future<String?> idToken({bool forceRefresh = false}) async =>
      _auth.currentUser?.getIdToken(forceRefresh);

  @override
  Future<String?> farmerIdClaim({bool forceRefresh = false}) async {
    final result = await _auth.currentUser?.getIdTokenResult(forceRefresh);
    return result?.claims?['farmer_id'] as String?;
  }

  @override
  void verifyPhone(
    String e164, {
    required void Function(String verificationId) onCodeSent,
    required void Function(Object credential) onAutoCredential,
    required void Function(AuthFailure failure) onFailed,
  }) {
    _auth.verifyPhoneNumber(
      phoneNumber: e164,
      timeout: const Duration(seconds: 60),
      verificationCompleted: onAutoCredential,
      verificationFailed: (e) => onFailed(_failureOf(e)),
      codeSent: (id, _) => onCodeSent(id),
      codeAutoRetrievalTimeout: (_) {},
    );
  }

  @override
  Future<Object> credentialFor(String verificationId, String smsCode) async =>
      PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );

  @override
  Future<void> applyCredential(Object credential) async {
    final cred = credential as AuthCredential;
    final user = _auth.currentUser;
    try {
      if (user != null && user.isAnonymous) {
        await user.linkWithCredential(cred);
      } else {
        await _auth.signInWithCredential(cred);
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use' ||
          e.code == 'provider-already-linked') {
        await _auth.signInWithCredential(e.credential ?? cred);
        return;
      }
      throw AuthException(_failureOf(e));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  static AuthFailure _failureOf(FirebaseAuthException e) => switch (e.code) {
    'invalid-verification-code' => AuthFailure.invalidCode,
    'session-expired' || 'code-expired' => AuthFailure.expiredCode,
    'network-request-failed' => AuthFailure.network,
    'too-many-requests' => AuthFailure.tooManyRequests,
    'invalid-phone-number' => AuthFailure.invalidPhone,
    _ => AuthFailure.other,
  };
}

class BootstrapResult {
  const BootstrapResult({required this.farmerId, required this.isNew});
  final String farmerId;
  final bool isNew;
}

/// `/v1/me/*` on sarathi-api (HLD §16).
abstract class AccountApi {
  Future<BootstrapResult> bootstrap(String idToken);
  Future<void> sampleFarm(String idToken);
}

class HttpAccountApi implements AccountApi {
  HttpAccountApi({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _base = baseUrl ?? apiBaseUrl;
  final http.Client _client;
  final String _base;

  Future<Map<String, dynamic>> _post(String path, String token) async {
    final http.Response r;
    try {
      r = await _client.post(
        Uri.parse('$_base$path'),
        headers: {'Authorization': 'Bearer $token'},
      );
    } on Exception {
      throw AuthException(AuthFailure.network);
    }
    if (r.statusCode == 429) throw AuthException(AuthFailure.tooManyRequests);
    if (r.statusCode != 200) throw AuthException(AuthFailure.other);
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  @override
  Future<BootstrapResult> bootstrap(String idToken) async {
    final j = await _post('/v1/me/bootstrap', idToken);
    return BootstrapResult(
      farmerId: j['farmer_id'] as String,
      isNew: j['is_new'] as bool,
    );
  }

  @override
  Future<void> sampleFarm(String idToken) async {
    await _post('/v1/me/sample-farm', idToken);
  }
}
