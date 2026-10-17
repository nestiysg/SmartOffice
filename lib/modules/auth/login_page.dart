import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/config.dart';
import '../../app/theme.dart';
import '../../services/auth_service.dart';
import '../../services/theme_controller.dart';
import '../../widgets/country_picker.dart';
import '../../widgets/fairy.dart';

/// Sign in or create an account. Accounts are the same as on the Smart Office website.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _auth = Get.find<AuthService>();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;
  String? _country = deviceCountry();
  bool _countryMissing = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
      // Opened from guest mode: back to the app once signed in.
      if (mounted && _auth.signedIn && !_auth.isGuest && Navigator.of(context).canPop()) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    final formOk = _form.currentState!.validate();
    setState(() => _countryMissing = _register && (_country ?? '').isEmpty);
    if (!formOk || _countryMissing) return;
    _run(
      () => _register
          ? _auth.register(name: _name.text, email: _email.text, password: _password.text, country: _country!)
          : _auth.login(_email.text, _password.text),
    );
  }

  void _forgotPassword() {
    launchUrl(
      Uri(
        scheme: 'mailto',
        path: AppConfig.supportEmail,
        queryParameters: {
          'subject': 'Smart Office password reset',
          'body': 'Please help me reset the password for my Smart Office account: ${_email.text.trim()}',
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FairyBackdrop(
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(child: _signInForm()),
              const Positioned(top: 4, right: 4, child: ThemeButton()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _signInForm() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The official Nestiy logo stays the brand mark; Nestiy the character is the assistant.
                Center(child: SvgPicture.asset('assets/images/logo.svg', height: 72)),
                const SizedBox(height: 14),
                Text(
                  'Smart Office',
                  textAlign: TextAlign.center,
                  style: heading(32, weight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                const Center(child: Nestiy(NestiyPose.hello, size: 92)),
                const SizedBox(height: 8),
                const SizedBox(height: 24),
                GlassCard(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_register) ...[
                        TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Your name (optional)'),
                          textInputAction: TextInputAction.next,
                          maxLength: 40,
                        ),
                        const SizedBox(height: 4),
                        CountryField(
                          value: _country,
                          errorText: _countryMissing ? 'Please choose your country.' : null,
                          onChanged: (c) => setState(() {
                            _country = c;
                            _countryMissing = false;
                          }),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'Email'),
                        textInputAction: TextInputAction.next,
                        validator: (v) => (v ?? '').contains('@') ? null : 'Please enter a valid email address.',
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _password,
                        obscureText: _hidePassword,
                        autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          helperText: _register ? 'At least 6 characters.' : null,
                          suffixIcon: IconButton(
                            icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _hidePassword = !_hidePassword),
                          ),
                        ),
                        onFieldSubmitted: (_) => _submit(),
                        validator: (v) => (v ?? '').length < 6 ? 'Password must be at least 6 characters.' : null,
                      ),
                      if (!_register)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(onPressed: _forgotPassword, child: const Text('Forgot password?')),
                        )
                      else
                        const SizedBox(height: 16),
                      if (_error != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: AppColors.errorFill, borderRadius: BorderRadius.circular(14)),
                          child: Text(_error!, style: TextStyle(color: AppColors.danger)),
                        ),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.onPrimary))
                            : Text(_register ? 'Create account' : 'Sign in'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('or', style: TextStyle(color: AppColors.muted)),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 20),
                if (AppConfig.appleSignInAvailable) ...[
                  SignInWithAppleButton(
                    onPressed: _busy ? () {} : () => _run(() => _auth.signInWithApple()),
                    height: 54,
                    borderRadius: const BorderRadius.all(Radius.circular(27)),
                  ),
                  const SizedBox(height: 12),
                ],
                if (AppConfig.googleSignInAvailable)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _run(() => _auth.signInWithGoogle()),
                    icon: SvgPicture.asset('assets/images/google.svg', width: 20, height: 20),
                    label: const Text('Continue with Google'),
                  ),
                const SizedBox(height: 24),
                Center(
                  child: Text.rich(
                    TextSpan(
                      text: _register ? 'Already have an account? ' : 'New to Smart Office? ',
                      style: TextStyle(color: AppColors.muted),
                      children: [
                        TextSpan(
                          text: _register ? 'Sign in' : 'Create an account',
                          style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                          recognizer: TapGestureRecognizer()
                            ..onTap = () => setState(() {
                              _register = !_register;
                              _error = null;
                            }),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!Navigator.of(context).canPop()) ...[
                  const SizedBox(height: 18),
                  Center(
                    child: TextButton.icon(
                      key: const ValueKey('guest'),
                      onPressed: _busy ? null : () => _run(_auth.continueAsGuest),
                      icon: const Icon(Icons.explore_outlined),
                      label: const Text('Try it without an account'),
                    ),
                  ),
                  Text(
                    'As a guest your work stays on this phone only until you close the app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: () => launchUrl(Uri.parse(AppConfig.privacyUrl)),
                    child: Text('Privacy policy', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
