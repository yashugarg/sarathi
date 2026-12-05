import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/router.dart';
import 'auth_controller.dart';
import 'auth_gateway.dart';

String authErrorText(AppLocalizations l, AuthFailure f) => switch (f) {
  AuthFailure.invalidCode => l.authErrorInvalidCode,
  AuthFailure.expiredCode => l.authErrorExpiredCode,
  AuthFailure.network => l.authErrorNetwork,
  AuthFailure.tooManyRequests => l.authErrorTooMany,
  AuthFailure.invalidPhone => l.authErrorInvalidPhone,
  AuthFailure.other => l.authErrorOther,
};

/// Phone OTP login (PRD O-1) plus a no-SMS "try the sample farm" path for demos.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(authControllerProvider);
    final c = ref.read(authControllerProvider.notifier);
    final onCode = s.step == PhoneStep.code;
    final style = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(l.authPrompt, style: style.headlineMedium),
            const SizedBox(height: 24),
            if (!onCode) ...[
              TextField(
                key: const Key('phoneField'),
                controller: _phone,
                onChanged: (_) => setState(() {}),
                enabled: !s.busy,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                style: style.headlineMedium,
                decoration: InputDecoration(
                  prefixText: '+91 ',
                  prefixIcon: const Icon(Icons.phone),
                  labelText: l.authPhoneLabel,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('sendCode'),
                onPressed: s.busy || _phone.text.length != 10
                    ? null
                    : () => c.sendCode(_phone.text),
                icon: const Icon(Icons.sms),
                label: Text(l.authSendCode),
              ),
            ] else ...[
              Text(
                l.authCodeSent('+91 ${_phone.text}'),
                style: style.bodyLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('codeField'),
                controller: _code,
                enabled: !s.busy,
                autofillHints: const [AutofillHints.oneTimeCode],
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                style: style.headlineMedium,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.lock),
                  labelText: l.authCodeLabel,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('verifyCode'),
                onPressed: s.busy ? null : () => c.submitCode(_code.text),
                icon: const Icon(Icons.check),
                label: Text(l.authVerify),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('resend'),
                onPressed: s.busy || s.resendIn > 0
                    ? null
                    : () => c.sendCode(_phone.text),
                icon: const Icon(Icons.refresh),
                label: Text(
                  s.resendIn > 0 ? l.authResendIn(s.resendIn) : l.authResend,
                ),
              ),
              TextButton.icon(
                onPressed: s.busy ? null : c.editPhone,
                icon: const Icon(Icons.edit),
                label: Text(l.authChangeNumber),
              ),
            ],
            if (s.busy)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (s.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  authErrorText(l, s.error!),
                  key: const Key('authError'),
                  style: style.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              key: const Key('trySample'),
              onPressed: s.busy ? null : c.trySampleFarmWithoutPhone,
              icon: const Icon(Icons.agriculture),
              label: Text(l.authTrySample),
            ),
          ],
        ),
      ),
    );
  }
}

/// First-run choice for a new account: sample farm or voice onboarding.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(authControllerProvider);
    final c = ref.read(authControllerProvider.notifier);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              l.authWelcome,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('chooseSample'),
              onPressed: s.busy ? null : c.chooseSampleFarm,
              icon: const Icon(Icons.agriculture),
              label: Text(l.authTrySample),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('chooseOwn'),
              onPressed: s.busy
                  ? null
                  : () {
                      c.chooseOwnFarm();
                      context.go(Routes.orb);
                    },
              icon: const Icon(Icons.mic),
              label: Text(l.authSetupOwn),
            ),
            if (s.busy)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (s.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(authErrorText(l, s.error!)),
              ),
          ],
        ),
      ),
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
