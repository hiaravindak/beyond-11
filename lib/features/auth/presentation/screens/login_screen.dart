import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/beyond_logo.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../players/domain/player_profile.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../players/presentation/widgets/player_avatar.dart';
import '../providers/auth_providers.dart';

/// Form validators shared across Admin screens.
abstract final class AuthValidators {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Email address is required.';
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validateOptionalEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final pwd = value ?? '';
    if (pwd.isEmpty) return 'Password is required.';
    if (pwd.length < 6) return 'Password must be at least 6 characters.';
    return null;
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.onExitApp,
  });

  final Future<void> Function()? onExitApp;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with WidgetsBindingObserver {
  final _searchCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String _searchQuery = '';
  PlayerProfile? _selectedPlayer;
  bool _obscurePassword = true;
  bool _awaitingOAuthCallback = false;
  Timer? _oauthCancelTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _oauthCancelTimer?.cancel();
    _searchCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingOAuthCallback) {
      _oauthCancelTimer?.cancel();
      _oauthCancelTimer = Timer(const Duration(seconds: 2), () {
        if (!mounted || !_awaitingOAuthCallback) return;
        setState(() => _awaitingOAuthCallback = false);
        final currentUser = ref.read(authStateProvider).value;
        final existingError = ref.read(authErrorProvider);
        if (currentUser == null && existingError == null) {
          ref.read(authErrorProvider.notifier).setError(
                'Google Sign-In was cancelled or did not complete. Please try again.',
              );
        }
      });
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_awaitingOAuthCallback || ref.read(authControllerProvider).isLoading) {
      return;
    }
    _oauthCancelTimer?.cancel();
    final launched =
        await ref.read(authControllerProvider.notifier).signInWithGoogle();
    if (!mounted) return;
    if (launched) {
      setState(() => _awaitingOAuthCallback = true);
    }
  }

  Future<void> _submitPlayerLogin() async {
    final player = _selectedPlayer;
    if (player == null) return;
    if (!_formKey.currentState!.validate()) return;

    await ref.read(authControllerProvider.notifier).signInWithPlayer(
          playerId: player.id,
          password: _passwordCtrl.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(authErrorProvider, (_, next) {
      if (next != null && _awaitingOAuthCallback) {
        _oauthCancelTimer?.cancel();
        setState(() => _awaitingOAuthCallback = false);
      }
    });
    ref.listen(authStateProvider, (_, next) {
      if (next.value != null && _awaitingOAuthCallback) {
        _oauthCancelTimer?.cancel();
        setState(() => _awaitingOAuthCallback = false);
      }
    });

    final authController = ref.watch(authControllerProvider);
    final authStream = ref.watch(authStateProvider);
    final persistentError = ref.watch(authErrorProvider);
    final isMockMode = ref.watch(isMockModeProvider);
    final isLoading = authController.isLoading;
    final errorText = persistentError ??
        (authController.hasError
            ? authController.error.toString()
            : (authStream.hasError ? authStream.error.toString() : null));
    final theme = Theme.of(context);

    return DoubleBackExitScope(
      onExitApp: widget.onExitApp,
      onBeforeExit: () {
        if (_selectedPlayer != null) {
          setState(() {
            _selectedPlayer = null;
            _passwordCtrl.clear();
          });
          return true;
        }
        return false;
      },
      child: Scaffold(
        body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Column(
                      children: [
                        const BeyondLogo(size: 96),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          AppConstants.appName,
                          style: theme.textTheme.displayMedium?.copyWith(
                            letterSpacing: 2.0,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xxs,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.goldPrimary.withValues(alpha: 0.14),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                          ),
                          child: Text(
                            'OFFICIAL TEAM PORTAL',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: AppColors.goldPrimary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  if (errorText != null) ...[
                    EditorialNoticeBanner(
                      message: errorText,
                      icon: Icons.error_outline_rounded,
                      color: AppColors.error,
                      actionLabel: 'Dismiss',
                      onAction: () {
                        ref.read(authErrorProvider.notifier).clear();
                        ref.read(authControllerProvider.notifier).clearError();
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  if (!isMockMode)
                    _GoogleSignInCard(
                      isLoading: isLoading,
                      onSignIn: _handleGoogleSignIn,
                    )
                  else if (_selectedPlayer == null)
                    _PlayerIdentitySelector(
                      searchController: _searchCtrl,
                      searchQuery: _searchQuery,
                      onSearchChanged: (q) => setState(() => _searchQuery = q),
                      onSelectPlayer: (p) {
                        setState(() {
                          _selectedPlayer = p;
                          _passwordCtrl.clear();
                        });
                      },
                    )
                  else
                    _SelectedPlayerPasswordCard(
                      player: _selectedPlayer!,
                      formKey: _formKey,
                      passwordCtrl: _passwordCtrl,
                      obscurePassword: _obscurePassword,
                      isLoading: isLoading,
                      onToggleObscure: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      onChangePlayer: () => setState(() {
                        _selectedPlayer = null;
                        _passwordCtrl.clear();
                      }),
                      onSubmit: _submitPlayerLogin,
                    ),

                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Need access? Contact Super Admin ${AppConstants.superAdminName} (#${AppConstants.superAdminJerseyNumber}).',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _GoogleSignInCard extends StatelessWidget {
  const _GoogleSignInCard({
    required this.isLoading,
    required this.onSignIn,
  });

  final bool isLoading;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Squad Sign In', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Sign in securely with your Google account to access BEYOND 11.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: isLoading ? null : onSignIn,
              icon: isLoading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.login_rounded),
              label: Text(
                isLoading
                    ? 'Opening Google Sign-In...'
                    : 'Continue with Google',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerIdentitySelector extends ConsumerWidget {
  const _PlayerIdentitySelector({
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onSelectPlayer,
  });

  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<PlayerProfile> onSelectPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playersAsync = ref.watch(playersListProvider);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('SELECT YOUR IDENTITY', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 2),
            Text(
              'Choose your registered BEYOND 11 profile to continue.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search full name, jersey name, or #number',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                      )
                    : null,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            playersAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => ErrorStateView(message: 'Unable to load roster: $err'),
              data: (players) {
                final q = searchQuery.trim().toLowerCase();
                final filtered = players.where((p) {
                  if (q.isEmpty) return true;
                  return p.fullName.toLowerCase().contains(q) ||
                      p.jerseyName.toLowerCase().contains(q) ||
                      p.jerseyNumber.toString().contains(q) ||
                      p.formattedJerseyNumber.contains(q);
                }).toList();

                if (filtered.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: Text(
                      'No matching players found.',
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                return ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final p = filtered[index];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: 4,
                        ),
                        leading: PlayerAvatar(
                          name: p.displayName,
                          photoUrl: p.photoUrl,
                          jerseyNumber: p.jerseyNumber,
                          size: 44,
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.hasFullName ? p.fullName : p.jerseyName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (p.isSuperAdmin)
                              const StatusBadge(
                                label: 'Admin',
                                color: AppColors.goldPrimary,
                              ),
                          ],
                        ),
                        subtitle: Text(
                          p.hasFullName
                              ? '${p.jerseyName} • #${p.formattedJerseyNumber}'
                              : '${p.jerseyName} • #${p.formattedJerseyNumber} • Full name pending',
                          style: theme.textTheme.bodySmall,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => onSelectPlayer(p),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedPlayerPasswordCard extends StatelessWidget {
  const _SelectedPlayerPasswordCard({
    required this.player,
    required this.formKey,
    required this.passwordCtrl,
    required this.obscurePassword,
    required this.isLoading,
    required this.onToggleObscure,
    required this.onChangePlayer,
    required this.onSubmit,
  });

  final PlayerProfile player;
  final GlobalKey<FormState> formKey;
  final TextEditingController passwordCtrl;
  final bool obscurePassword;
  final bool isLoading;
  final VoidCallback onToggleObscure;
  final VoidCallback onChangePlayer;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PlayerAvatar(
                    name: player.displayName,
                    photoUrl: player.photoUrl,
                    jerseyNumber: player.jerseyNumber,
                    size: 56,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.hasFullName
                              ? player.fullName
                              : player.jerseyName,
                          style: theme.textTheme.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            JerseyBadge(
                              jerseyNumber: player.jerseyNumber,
                              compact: true,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                '${player.jerseyName} • ${player.primaryRole}',
                                style: theme.textTheme.bodySmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: isLoading ? null : onChangePlayer,
                    child: const Text('Switch'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              TextFormField(
                controller: passwordCtrl,
                obscureText: obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => onSubmit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  hintText: 'Enter your password',
                  suffixIcon: IconButton(
                    tooltip: obscurePassword ? 'Show password' : 'Hide password',
                    icon: Icon(
                      obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: onToggleObscure,
                  ),
                ),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Password is required.' : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Default format: Jersey Name + Jersey Number (e.g., AK33, HARI01)',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: isLoading ? null : onSubmit,
                child: isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Log In'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
