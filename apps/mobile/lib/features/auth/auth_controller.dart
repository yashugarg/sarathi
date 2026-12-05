import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_gateway.dart';

enum AuthStatus { loading, signedOut, needsChoice, ready }

enum PhoneStep { phone, code }

const resendAfterSeconds = 30;

class AuthState {
  const AuthState({
    this.status = AuthStatus.loading,
    this.farmerId,
    this.step = PhoneStep.phone,
    this.busy = false,
    this.error,
    this.verificationId,
    this.resendIn = 0,
  });

  final AuthStatus status;
  final String? farmerId;
  final PhoneStep step;
  final bool busy;
  final AuthFailure? error;
  final String? verificationId;
  final int resendIn;

  AuthState copyWith({
    AuthStatus? status,
    String? farmerId,
    PhoneStep? step,
    bool? busy,
    AuthFailure? error,
    bool clearError = false,
    String? verificationId,
    int? resendIn,
  }) => AuthState(
    status: status ?? this.status,
    farmerId: farmerId ?? this.farmerId,
    step: step ?? this.step,
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
    verificationId: verificationId ?? this.verificationId,
    resendIn: resendIn ?? this.resendIn,
  );
}

/// Overridden in `main`; tests pass fakes.
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => throw UnimplementedError('authGatewayProvider not overridden'),
);
final accountApiProvider = Provider<AccountApi>(
  (ref) => throw UnimplementedError('accountApiProvider not overridden'),
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// The signed-in farmer's id (the `farmer_id` ID-token claim); null until bootstrapped.
/// Firestore listeners (ticket 20) read it.
final currentFarmerIdProvider = Provider<String?>(
  (ref) => ref.watch(authControllerProvider.select((s) => s.farmerId)),
);

/// ID token getter for the live session (ticket 18's `idTokenProvider` is overridden with it).
final idTokenGetterProvider = Provider<Future<String?> Function()>(
  (ref) =>
      () => ref.read(authGatewayProvider).idToken(),
);

class AuthController extends Notifier<AuthState> {
  Timer? _timer;

  AuthGateway get _gw => ref.read(authGatewayProvider);
  AccountApi get _api => ref.read(accountApiProvider);

  @override
  AuthState build() {
    ref.onDispose(() => _timer?.cancel());
    Future.microtask(restore);
    return const AuthState();
  }

  /// App start: an existing claim means the farmer is already bootstrapped.
  Future<void> restore() async {
    try {
      await _gw.ensureSignedIn();
      final claim = await _gw.farmerIdClaim();
      state = claim != null
          ? state.copyWith(status: AuthStatus.ready, farmerId: claim)
          : state.copyWith(status: AuthStatus.signedOut);
    } on Object {
      state = state.copyWith(
        status: AuthStatus.signedOut,
        error: AuthFailure.network,
      );
    }
  }

  void sendCode(String nationalNumber) {
    state = state.copyWith(busy: true, clearError: true);
    _gw.verifyPhone(
      '+91$nationalNumber',
      onCodeSent: (id) {
        state = state.copyWith(
          busy: false,
          step: PhoneStep.code,
          verificationId: id,
        );
        _startResendTimer();
      },
      onAutoCredential: (cred) => _finish(() => _gw.applyCredential(cred)),
      onFailed: (f) => state = state.copyWith(busy: false, error: f),
    );
  }

  Future<void> submitCode(String code) async {
    final id = state.verificationId;
    if (id == null) return;
    await _finish(
      () async => _gw.applyCredential(await _gw.credentialFor(id, code)),
    );
  }

  void editPhone() {
    _timer?.cancel();
    state = state.copyWith(
      step: PhoneStep.phone,
      clearError: true,
      resendIn: 0,
    );
  }

  /// "Try the sample farm" straight from the login screen: no SMS needed (anonymous account).
  Future<void> trySampleFarmWithoutPhone() =>
      _finish(() async {}, sample: true);

  Future<void> chooseSampleFarm() => _run(() async {
    await _api.sampleFarm(await _token());
    await _refreshClaim();
    state = state.copyWith(status: AuthStatus.ready);
  });

  void chooseOwnFarm() => state = state.copyWith(status: AuthStatus.ready);

  /// Settings' "reset sample farm" (recopies the seed into this account).
  Future<void> resetSampleFarm() async {
    await _api.sampleFarm(await _token());
  }

  Future<void> signOut() async {
    _timer?.cancel();
    await _gw.signOut();
    state = const AuthState(status: AuthStatus.loading);
    await restore();
  }

  Future<String> _token({bool force = false}) async {
    final t = await _gw.idToken(forceRefresh: force);
    if (t == null) throw AuthException(AuthFailure.other);
    return t;
  }

  Future<void> _refreshClaim() async {
    final claim = await _gw.farmerIdClaim(forceRefresh: true);
    state = state.copyWith(farmerId: claim);
  }

  Future<void> _finish(
    Future<void> Function() signIn, {
    bool sample = false,
  }) async {
    await _run(() async {
      await signIn();
      final res = await _api.bootstrap(await _token(force: true));
      await _refreshClaim();
      if (sample) {
        await _api.sampleFarm(await _token(force: true));
        state = state.copyWith(status: AuthStatus.ready);
      } else {
        state = state.copyWith(
          status: res.isNew ? AuthStatus.needsChoice : AuthStatus.ready,
          farmerId: res.farmerId,
        );
      }
    });
  }

  Future<void> _run(Future<void> Function() body) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      await body();
      state = state.copyWith(busy: false);
    } on AuthException catch (e) {
      state = state.copyWith(busy: false, error: e.failure);
    } on Object {
      state = state.copyWith(busy: false, error: AuthFailure.network);
    }
  }

  void _startResendTimer() {
    _timer?.cancel();
    state = state.copyWith(resendIn: resendAfterSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = state.resendIn - 1;
      state = state.copyWith(resendIn: left < 0 ? 0 : left);
      if (left <= 0) t.cancel();
    });
  }
}
