import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import 'widgets/auth_shared_widgets.dart';

/// Dark-mode fintech Sign Up screen ("Create Account").
///
/// Designed for Supabase Auth + Postgres `profiles` integration: pass
/// [onSignUp] to persist the new user and [onSignInTap] to return to Login.
class SignUpView extends StatefulWidget {
  const SignUpView({
    super.key,
    this.onSignUp,
    this.onSignInTap,
    this.onBack,
    this.onAppleSignUp,
    this.onGoogleSignUp,
  });

  final Future<void> Function({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String password,
  })?
  onSignUp;
  final VoidCallback? onSignInTap;
  final VoidCallback? onBack;
  final VoidCallback? onAppleSignUp;
  final Future<void> Function()? onGoogleSignUp;

  @override
  State<SignUpView> createState() => _SignUpViewState();
}

enum _PasswordStrength { empty, weak, medium, strong }

class _SignUpViewState extends State<SignUpView> {
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _agreedToTerms = true;
  bool _isSubmitting = false;
  String? _errorText;

  bool get _isEmailValid => isValidAuthEmail(_emailController.text);

  _PasswordStrength get _passwordStrength {
    final String pwd = _passwordController.text;
    if (pwd.isEmpty) {
      return _PasswordStrength.empty;
    }
    int score = 0;
    if (pwd.length >= 8) score++;
    if (RegExp(r'[A-Z]').hasMatch(pwd) && RegExp(r'[a-z]').hasMatch(pwd)) {
      score++;
    }
    if (RegExp(r'[0-9]').hasMatch(pwd) ||
        RegExp(r'[^A-Za-z0-9]').hasMatch(pwd)) {
      score++;
    }
    if (pwd.length < 6) {
      return _PasswordStrength.weak;
    }
    if (score >= 3) {
      return _PasswordStrength.strong;
    }
    if (score == 2) {
      return _PasswordStrength.medium;
    }
    return _PasswordStrength.weak;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    final String fullName = _fullNameController.text.trim();
    final String email = _emailController.text.trim();
    final String phone = _phoneController.text.trim();
    final String password = _passwordController.text;

    if (fullName.isEmpty) {
      setState(() => _errorText = 'Please enter your full name.');
      return;
    }
    if (!isValidAuthEmail(email)) {
      setState(() => _errorText = 'Please enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setState(
        () => _errorText = 'Password must be at least 6 characters long.',
      );
      return;
    }
    if (!_agreedToTerms) {
      setState(
        () => _errorText =
            'Please agree to the Terms of Service & Privacy Policy.',
      );
      return;
    }

    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    try {
      await widget.onSignUp?.call(
        fullName: fullName,
        email: email,
        phoneNumber: phone.isEmpty ? '' : '+94 $phone',
        password: password,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _handleGoogleSignUp() async {
    final Future<void> Function()? callback = widget.onGoogleSignUp;
    if (callback == null) {
      _showPlaceholderMessage('Google Sign-Up will connect to Supabase OAuth.');
      return;
    }
    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });
    try {
      await callback();
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showPlaceholderMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: AuthBackButton(
                  onTap:
                      widget.onBack ?? () => Navigator.of(context).maybePop(),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const AuthBrandLogo(size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Create Account',
                      style: textTheme.headlineSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const _FieldSectionLabel('FULL NAME'),
              const SizedBox(height: 8),
              AuthInputField(
                controller: _fullNameController,
                hintText: 'Your Name',
                leadingIcon: Icons.person_outline_rounded,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                onChanged: (_) => setState(() => _errorText = null),
              ),
              const SizedBox(height: 16),
              const _FieldSectionLabel('EMAIL ADDRESS'),
              const SizedBox(height: 8),
              AuthInputField(
                controller: _emailController,
                hintText: 'yourname@email.com',
                leadingIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                onChanged: (_) => setState(() => _errorText = null),
                trailingWidget: _isEmailValid
                    ? const AuthValidCheckBadge()
                    : null,
              ),
              const SizedBox(height: 16),
              const _FieldSectionLabel('MOBILE NUMBER (FOR OTP & ALERTS)'),
              const SizedBox(height: 8),
              AuthInputField(
                controller: _phoneController,
                hintText: '77 458 9210',
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                onChanged: (_) => setState(() => _errorText = null),
                leadingWidget: const _CountryCodePrefix(),
              ),
              const SizedBox(height: 16),
              const _FieldSectionLabel('CREATE PASSWORD'),
              const SizedBox(height: 8),
              AuthInputField(
                controller: _passwordController,
                hintText: '••••••••••',
                leadingIcon: Icons.lock_outline_rounded,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onChanged: (_) => setState(() => _errorText = null),
                onSubmitted: (_) => _handleSignUp(),
                trailingWidget: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _PasswordStrengthBar(strength: _passwordStrength),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AuthCheckbox(
                    value: _agreedToTerms,
                    onChanged: (bool value) => setState(() {
                      _agreedToTerms = value;
                      _errorText = null;
                    }),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _agreedToTerms = !_agreedToTerms;
                        _errorText = null;
                      }),
                      child: Text.rich(
                        TextSpan(
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                          children: [
                            const TextSpan(text: 'I agree to the '),
                            TextSpan(
                              text: 'Terms of Service',
                              style: TextStyle(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const TextSpan(text: ' & '),
                            TextSpan(
                              text: 'Privacy Policy',
                              style: TextStyle(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorText!,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 22),
              AuthPrimaryButton(
                label: 'Create Account',
                isLoading: _isSubmitting,
                onPressed: _handleSignUp,
              ),
              const SizedBox(height: 24),
              const AuthSocialDivider(label: 'or sign up with'),
              const SizedBox(height: 18),
              AuthSocialButtonsRow(
                onAppleTap:
                    widget.onAppleSignUp ??
                    () => _showPlaceholderMessage(
                      'Apple Sign-Up will connect to Supabase OAuth.',
                    ),
                onGoogleTap: _handleGoogleSignUp,
              ),
              const SizedBox(height: 22),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Already have an account? ',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  GestureDetector(
                    onTap:
                        widget.onSignInTap ??
                        () => Navigator.of(context).maybePop(),
                    child: Text(
                      'Sign In',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldSectionLabel extends StatelessWidget {
  const _FieldSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Text(
      text,
      style: textTheme.labelSmall?.copyWith(
        color: colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        fontSize: 11,
      ),
    );
  }
}

class _CountryCodePrefix extends StatelessWidget {
  const _CountryCodePrefix();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            color: colorScheme.surfaceContainerHighest,
            shape: AppShapes.squircle(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Text(
              '+94 🇱🇰',
              style: textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 1,
          height: 22,
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : colorScheme.outlineVariant,
        ),
      ],
    );
  }
}

class _PasswordStrengthBar extends StatelessWidget {
  const _PasswordStrengthBar({required this.strength});

  final _PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;

    final int filledSegments = switch (strength) {
      _PasswordStrength.empty => 0,
      _PasswordStrength.weak => 1,
      _PasswordStrength.medium => 2,
      _PasswordStrength.strong => 3,
    };

    final Color activeColor = switch (strength) {
      _PasswordStrength.empty => colorScheme.outlineVariant,
      _PasswordStrength.weak => colorScheme.error,
      _PasswordStrength.medium => const Color(0xFFF59E0B),
      _PasswordStrength.strong => colorScheme.primary,
    };

    final String statusLabel = switch (strength) {
      _PasswordStrength.empty => 'Use 8+ chars, upper & numbers',
      _PasswordStrength.weak => 'Weak password',
      _PasswordStrength.medium => 'Medium strength',
      _PasswordStrength.strong => 'Strong password ✓',
    };

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Row(
            children: [
              for (int i = 0; i < 3; i++) ...[
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: i < filledSegments
                          ? activeColor
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : colorScheme.outlineVariant),
                      borderRadius: const BorderRadius.all(Radius.circular(2)),
                    ),
                  ),
                ),
                if (i < 2) const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            statusLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: textTheme.labelSmall?.copyWith(
              color: strength == _PasswordStrength.empty
                  ? colorScheme.onSurfaceVariant
                  : activeColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
