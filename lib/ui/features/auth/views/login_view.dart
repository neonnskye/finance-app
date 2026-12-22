import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import 'widgets/auth_shared_widgets.dart';

/// Dark-mode fintech Sign In screen ("Welcome Back").
///
/// Designed for Supabase Auth integration: pass [onSignIn] to connect email +
/// password authentication, and [onSignUpTap] to navigate to [SignUpView].
class LoginView extends StatefulWidget {
  const LoginView({
    super.key,
    this.onSignIn,
    this.onSignUpTap,
    this.onBack,
    this.onForgotPasswordTap,
    this.onAppleSignIn,
    this.onGoogleSignIn,
    this.onSkipLogin,
  });

  final Future<void> Function({
    required String email,
    required String password,
    required bool rememberMe,
  })?
  onSignIn;
  final VoidCallback? onSignUpTap;
  final VoidCallback? onBack;
  final VoidCallback? onForgotPasswordTap;
  final VoidCallback? onAppleSignIn;
  final Future<void> Function()? onGoogleSignIn;
  final VoidCallback? onSkipLogin;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _isSubmitting = false;
  String? _errorText;

  bool get _isEmailValid => isValidAuthEmail(_emailController.text);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn() async {
    final String email = _emailController.text.trim();
    final String password = _passwordController.text;

    if (!isValidAuthEmail(email)) {
      setState(() => _errorText = 'Please enter a valid email address.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorText = 'Please enter your password.');
      return;
    }

    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    try {
      await widget.onSignIn?.call(
        email: email,
        password: password,
        rememberMe: _rememberMe,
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

  Future<void> _handleGoogleSignIn() async {
    final Future<void> Function()? callback = widget.onGoogleSignIn;
    if (callback == null) {
      _showPlaceholderMessage('Google Sign-In will connect to Supabase OAuth.');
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
    final bool showBackButton =
        widget.onBack != null || Navigator.of(context).canPop();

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
                child: showBackButton
                    ? AuthBackButton(
                        onTap:
                            widget.onBack ??
                            () => Navigator.of(context).maybePop(),
                      )
                    : const SizedBox(height: 40),
              ),
              const SizedBox(height: 12),
              const Center(child: AuthBrandLogo(size: 64, showHalo: true)),
              const SizedBox(height: 18),
              Text(
                'Welcome Back',
                textAlign: TextAlign.center,
                style: textTheme.headlineMedium?.copyWith(
                  color: AppColors.darkOnSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Sign in to manage your finances',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.darkOnSurfaceVariant,
                ),
              ),
              const SizedBox(height: 30),
              Text(
                'Email Address',
                style: textTheme.labelLarge?.copyWith(
                  color: AppColors.darkOnSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
              const SizedBox(height: 18),
              Text(
                'Password',
                style: textTheme.labelLarge?.copyWith(
                  color: AppColors.darkOnSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              AuthInputField(
                controller: _passwordController,
                hintText: '••••••••••',
                leadingIcon: Icons.lock_outline_rounded,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onChanged: (_) => setState(() => _errorText = null),
                onSubmitted: (_) => _handleSignIn(),
                trailingWidget: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: AppColors.darkOnSurfaceVariant,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AuthCheckbox(
                        value: _rememberMe,
                        onChanged: (bool value) =>
                            setState(() => _rememberMe = value),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => setState(() => _rememberMe = !_rememberMe),
                        child: Text(
                          'Remember me',
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.darkOnSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed:
                        widget.onForgotPasswordTap ??
                        () => _showPlaceholderMessage(
                          'Password reset will connect to Supabase Auth.',
                        ),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Forgot Password?',
                      style: textTheme.labelLarge?.copyWith(
                        color: AppColors.lime,
                        fontWeight: FontWeight.w600,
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
                    color: AppColors.darkError,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              AuthPrimaryButton(
                label: 'Sign In',
                showArrow: true,
                isLoading: _isSubmitting,
                onPressed: _handleSignIn,
              ),
              const SizedBox(height: 28),
              const AuthSocialDivider(label: 'or continue with'),
              const SizedBox(height: 22),
              AuthSocialButtonsRow(
                onAppleTap:
                    widget.onAppleSignIn ??
                    () => _showPlaceholderMessage(
                      'Apple Sign-In will connect to Supabase OAuth.',
                    ),
                onGoogleTap: _handleGoogleSignIn,
              ),
              const SizedBox(height: 28),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    "Don't have an account? ",
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  GestureDetector(
                    onTap: widget.onSignUpTap,
                    child: Text(
                      'Sign Up',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.onSkipLogin != null) ...[
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    onPressed: widget.onSkipLogin,
                    icon: Icon(
                      Icons.fast_forward_rounded,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    label: Text(
                      'Skip Login (Dev)',
                      style: textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
