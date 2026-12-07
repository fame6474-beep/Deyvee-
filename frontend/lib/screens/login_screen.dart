import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _userIdController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;
  Timer? _lockoutTicker;

  @override
  void dispose() {
    _lockoutTicker?.cancel();
    _userIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _syncLockoutTicker(bool isLocked) {
    if (isLocked && (_lockoutTicker == null || !_lockoutTicker!.isActive)) {
      _lockoutTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final locked = context.read<POSStore>().isLoginLocked;
        setState(() {
          if (!locked) {
            _lockoutTicker?.cancel();
            _error = null;
          }
        });
      });
    } else if (!isLocked && _lockoutTicker != null) {
      _lockoutTicker?.cancel();
      _lockoutTicker = null;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _error = null;
      _submitting = true;
    });
    final store = context.read<POSStore>();
    final err = await store.loginWithCredentials(
      userId: _userIdController.text.trim(),
      password: _passwordController.text,
    );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _error = err;
    });
    _syncLockoutTicker(store.isLoginLocked);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final locked = store.isLoginLocked;
    if (locked && (_lockoutTicker == null || !_lockoutTicker!.isActive)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncLockoutTicker(true);
      });
    }

    return Scaffold(
      backgroundColor: StitchColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: StitchColors.surfaceWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: StitchColors.outlineVariant,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: StitchColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.restaurant,
                      size: 34,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Deyvee Hotel Restaurant',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: StitchColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Waiter · Kitchen · Billing Counter · Admin',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: StitchColors.textMuted,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: store.isOnline
                          ? StitchColors.successBg
                          : StitchColors.warningBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: store.isOnline
                                ? StitchColors.success
                                : StitchColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            !store.isOnline
                                ? 'Offline Mode · Network Required'
                                : (store.firebase.isConnected
                                    ? 'Online Mode · Firebase Sync Active'
                                    : 'Online Mode · Instant Sync Ready'),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: store.isOnline
                                  ? StitchColors.successText
                                  : StitchColors.primaryDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Staff Login',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: StitchColors.textDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Enter your assigned User ID and Password to continue.',
                      style: TextStyle(
                        fontSize: 13,
                        color: StitchColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    key: const ValueKey('login_user_id_field'),
                    controller: _userIdController,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'User ID or Email',
                      hintText: 'e.g. admin, waiter1, waiter2',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      filled: true,
                      fillColor: StitchColors.surfaceLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                            color: StitchColors.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                            color: StitchColors.outlineVariant),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const ValueKey('login_password_field'),
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? 'Show password'
                            : 'Hide password',
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword),
                      ),
                      filled: true,
                      fillColor: StitchColors.surfaceLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                            color: StitchColors.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                            color: StitchColors.outlineVariant),
                      ),
                    ),
                  ),
                  if (_error != null || store.isLoginLocked) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: StitchColors.errorBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: StitchColors.error.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              size: 18, color: StitchColors.error),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              store.isLoginLocked
                                  ? 'Too many failed attempts. Try again in ${store.loginLockRemainingSeconds}s.'
                                  : _error!,
                              style: const TextStyle(
                                color: StitchColors.errorText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      key: const ValueKey('login_submit_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: StitchColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: (_submitting || store.isLoginLocked)
                          ? null
                          : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.login, size: 20),
                      label: Text(
                        _submitting ? 'Signing In...' : 'Sign In to POS',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Need access or a password reset? Contact your Admin.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: StitchColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
