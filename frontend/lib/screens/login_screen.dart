import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _pinController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _useEmailMode = false;
  UserRole? _selectedRole;
  String? _selectedRoleHint;
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitPin(String pin) async {
    final trimmed = pin.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 'Please enter your Staff PIN.');
      return;
    }
    final store = context.read<POSStore>();
    final ok = await store.loginWithPin(
      trimmed,
      expectedRole: _selectedRole,
    );
    if (!ok && mounted) {
      setState(() {
        if (store.isLoginLocked) {
          _error =
              'Too many failed attempts. Terminal locked for ${store.loginLockRemainingSeconds}s.';
        } else {
          _error = _selectedRole != null
              ? 'PIN does not match selected role ($_selectedRoleHint). Please check role or PIN.'
              : 'Invalid Staff PIN. Please check and try again.';
        }
      });
    }
  }

  Future<void> _submitEmail() async {
    final err = await context.read<POSStore>().loginWithEmail(
          _emailController.text.trim(),
          _passwordController.text,
        );
    if (err != null && mounted) {
      setState(() => _error = err);
    }
  }

  IconData _roleIcon(UserRole role) {
    switch (role) {
      case UserRole.waiter:
        return Icons.room_service;
      case UserRole.kitchen:
        return Icons.soup_kitchen;
      case UserRole.billing:
        return Icons.point_of_sale;
      case UserRole.admin:
      case UserRole.superAdmin:
        return Icons.admin_panel_settings;
    }
  }

  Color _roleIconColor(UserRole role) {
    switch (role) {
      case UserRole.waiter:
        return StitchColors.primary;
      case UserRole.kitchen:
        return StitchColors.warning;
      case UserRole.billing:
        return StitchColors.success;
      case UserRole.admin:
      case UserRole.superAdmin:
        return StitchColors.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final visibleStaff =
        store.staffAccounts.where((s) => !s.role.isHidden).toList();

    return Scaffold(
      backgroundColor: StitchColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 512),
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
                  // Brand Header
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
                      fontSize: 15,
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

                  // Sign-In Method Toggle
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: StitchColors.surfaceLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: StitchColors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _MethodToggleButton(
                            selected: !_useEmailMode,
                            icon: Icons.pin,
                            label: 'Staff PIN',
                            onTap: () => setState(() {
                              _useEmailMode = false;
                              _error = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _MethodToggleButton(
                            selected: _useEmailMode,
                            icon: Icons.mail_outline,
                            label: 'Email Sign In',
                            onTap: () => setState(() {
                              _useEmailMode = true;
                              _error = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                    if (!_useEmailMode) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Enter Staff PIN',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: StitchColors.textDark,
                          ),
                        ),
                        if (_selectedRoleHint != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Role: $_selectedRoleHint',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: StitchColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _pinController,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 24,
                        letterSpacing: 12,
                        fontWeight: FontWeight.w800,
                        color: StitchColors.textDark,
                      ),
                      decoration: const InputDecoration(
                        hintText: '••••',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: 16, vertical: 16),
                      ),
                      onSubmitted: _submitPin,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _submitPin(_pinController.text.trim()),
                        icon: const Icon(Icons.lock_open, size: 22),
                        label: const Text(
                          'Unlock POS Terminal',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Divider(color: StitchColors.surfaceHigh),
                    const SizedBox(height: 12),
                    const Text(
                      'Select Role, then enter your PIN above to unlock',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: StitchColors.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        mainAxisExtent: 54,
                      ),
                      itemCount: visibleStaff.length,
                      itemBuilder: (_, idx) {
                        final staff = visibleStaff[idx];
                        final isPicked = _selectedRoleHint == staff.role.label;
                        return OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: isPicked
                                ? StitchColors.primaryContainer
                                    .withValues(alpha: 0.45)
                                : StitchColors.surfaceLow,
                            foregroundColor: StitchColors.textDark,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            side: BorderSide(
                              color: isPicked
                                  ? StitchColors.primary
                                  : StitchColors.outlineVariant,
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () {
                            setState(() {
                              if (_selectedRole == staff.role) {
                                _selectedRole = null;
                                _selectedRoleHint = null;
                              } else {
                                _selectedRole = staff.role;
                                _selectedRoleHint = staff.role.label;
                              }
                              _pinController.clear();
                              _error = null;
                            });
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(
                                      _roleIcon(staff.role),
                                      size: 20,
                                      color: _roleIconColor(staff.role),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        staff.role.label,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.lock_outline,
                                size: 16,
                                color: StitchColors.textMuted,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ] else ...[
                    TextField(
                      controller: _emailController,
                      decoration: const InputDecoration(
                        labelText: 'Staff Email Address',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _submitEmail,
                        child: const Text(
                          'Sign In',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: StitchColors.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MethodToggleButton extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MethodToggleButton({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? StitchColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.white : StitchColors.textDark,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : StitchColors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
