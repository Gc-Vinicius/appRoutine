import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/services/local_storage_service.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../providers/routine_provider.dart';

/// Tela para Autenticação (Login/Cadastro) e Gestão de Perfil do Usuário
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool _isSignUp = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  // Controllers para Login / Cadastro
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();

  // Controller para Edição de Perfil
  final _editNameController = TextEditingController();
  File? _selectedImageFile;
  String? _initialName;

  @override
  void initState() {
    super.initState();
    _editNameController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final profile = ref.read(userProfileProvider).value;
      if (profile != null && profile.nome.isNotEmpty && _initialName == null) {
        _initialName = profile.nome;
        _editNameController.text = profile.nome;
      }
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _editNameController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(String userId, String? fallbackEmail) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 85,
      );

      if (picked != null) {
        setState(() {
          _selectedImageFile = File(picked.path);
          _isLoading = true;
          _errorMessage = null;
        });

        final publicUrl = await SupabaseService().uploadAvatar(
          userId: userId,
          imageFile: _selectedImageFile!,
        );

        if (publicUrl != null) {
          final profile = ref.read(userProfileProvider).value;
          final resolvedName = _resolveNonEmptyName(
            profile?.nome,
            _editNameController.text,
            fallbackEmail,
          );
          await SupabaseService().updateProfile(
            userId: userId,
            nome: resolvedName,
            fotoUrl: publicUrl,
          );
          ref.invalidate(userProfileProvider);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Foto de perfil atualizada com sucesso!'),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _selectedImageFile = null;
          _errorMessage = SupabaseService.translateAuthError(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _resolveNonEmptyName(
    String? profileName,
    String editorText,
    String? email,
  ) {
    if (profileName != null && profileName.trim().isNotEmpty) {
      return profileName.trim();
    }
    if (editorText.trim().isNotEmpty) {
      return editorText.trim();
    }
    if (email != null && email.contains('@')) {
      return email.split('@').first;
    }
    return 'Usuário';
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();

    if (_isSignUp && name.isEmpty) {
      setState(() => _errorMessage = 'Informe seu nome completo.');
      return;
    }
    if (!_emailRegex.hasMatch(email)) {
      setState(() => _errorMessage = 'Informe um endereço de e-mail válido.');
      return;
    }
    if (password.length < 6) {
      setState(
        () => _errorMessage = 'A senha deve ter no mínimo 6 caracteres.',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_isSignUp) {
        final res = await SupabaseService().signUp(
          email: email,
          password: password,
          nome: name,
        );
        if (mounted) {
          if (res?.session == null) {
            setState(() {
              _isSignUp = false;
              _errorMessage = null;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Conta criada! Verifique seu e-mail para confirmar antes de entrar.',
                ),
                duration: Duration(seconds: 5),
              ),
            );
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Conta criada e conectada com sucesso!')),
          );
        }
      } else {
        await SupabaseService().signIn(
          email: email,
          password: password,
        );
      }

      ref.invalidate(currentUserProvider);
      ref.invalidate(userProfileProvider);

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = SupabaseService.translateAuthError(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleForgotPassword(AppPaletteData palette) async {
    final prefilledEmail = _emailController.text.trim();
    final emailToReset = await showDialog<String>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: prefilledEmail,
        palette: palette,
      ),
    );
    if (emailToReset == null || !mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await SupabaseService().sendPasswordResetEmail(emailToReset);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Se o e-mail "$emailToReset" estiver cadastrado, enviamos um link de redefinição.',
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = SupabaseService.translateAuthError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleSaveProfile(String userId) async {
    final newName = _editNameController.text.trim();
    if (newName.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      FocusScope.of(context).unfocus();
      final profile = ref.read(userProfileProvider).value;
      await SupabaseService().updateProfile(
        userId: userId,
        nome: newName,
        fotoUrl: profile?.fotoUrl,
      );
      _initialName = newName;
      ref.invalidate(userProfileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perfil atualizado com sucesso!')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = SupabaseService.translateAuthError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleSignOut(AppPaletteData palette) async {
    bool clearLocalData = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          title: const Text('Sair da Conta?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Seus alarmes e rotinas permanecem salvos localmente no aparelho por padrão.',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: clearLocalData,
                onChanged: (val) =>
                    setDialogState(() => clearLocalData = val ?? false),
                title: const Text(
                  'Limpar dados locais deste aparelho',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Recomendado se outra pessoa for entrar com outra conta neste celular.',
                  style: TextStyle(fontSize: 11, color: palette.textMuted),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sair', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      await SupabaseService().signOut();
      if (clearLocalData) {
        final existing = ref.read(routineListProvider);
        for (final r in existing) {
          if (r.id != null) {
            await ref.read(routineListProvider.notifier).deleteRoutine(r.id!);
          }
        }
        await LocalStorageService.saveCheckins(const []);
        await ref.read(habitCheckinProvider.notifier).loadCheckins();
      }
      ref.invalidate(currentUserProvider);
      ref.invalidate(userProfileProvider);
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final user = ref.watch(currentUserProvider);
    final profileAsync = ref.watch(userProfileProvider);

    ref.listen<AsyncValue<UserProfile?>>(userProfileProvider, (_, next) {
      final profile = next.value;
      if (_initialName == null && profile != null && profile.nome.isNotEmpty) {
        _initialName = profile.nome;
        _editNameController.text = profile.nome;
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          user != null
              ? 'Minha Conta'
              : (_isSignUp ? 'Criar Conta' : 'Entrar no AppRoutine'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: user != null
            ? _buildProfileView(context, palette, user, profileAsync.value)
            : _buildAuthForm(context, palette),
      ),
    );
  }

  Widget _buildProfileView(
    BuildContext context,
    AppPaletteData palette,
    dynamic user,
    UserProfile? profile,
  ) {
    final displayName = profile?.nome ?? user.email ?? 'Usuário';
    final photoUrl = profile?.fotoUrl;
    final currentText = _editNameController.text.trim();
    final savedName = (profile?.nome ?? _initialName ?? '').trim();
    final bool hasChanges = currentText.isNotEmpty && currentText != savedName;
    final bool canSave = hasChanges && !_isLoading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 10),
        Stack(
          alignment: Alignment.bottomRight,
          children: [
            CircleAvatar(
              radius: 54,
              backgroundColor: palette.surfaceVariant,
              backgroundImage: _selectedImageFile != null
                  ? FileImage(_selectedImageFile!) as ImageProvider
                  : (photoUrl != null && photoUrl.isNotEmpty
                      ? NetworkImage(photoUrl)
                      : null),
              onBackgroundImageError:
                  (_selectedImageFile == null && photoUrl != null && photoUrl.isNotEmpty)
                      ? (_, __) {}
                      : null,
              child: (_selectedImageFile == null &&
                      (photoUrl == null || photoUrl.isEmpty))
                  ? Text(
                      displayName.isNotEmpty
                          ? displayName[0].toUpperCase()
                          : 'U',
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: palette.primary,
                      ),
                    )
                  : null,
            ),
            InkWell(
              onTap: _isLoading
                  ? null
                  : () => _pickImage(user.id as String, user.email as String?),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.surface, width: 2),
                ),
                child: Icon(
                  Icons.camera_alt,
                  size: 18,
                  color: palette.onPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          displayName,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: palette.textPrimary,
          ),
        ),
        Text(
          user.email ?? '',
          style: TextStyle(fontSize: 13, color: palette.textMuted),
        ),
        const SizedBox(height: 24),

        if (_errorMessage != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
            ),
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.red, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),

        TextField(
          controller: _editNameController,
          decoration: InputDecoration(
            labelText: 'Nome de Exibição',
            prefixIcon: const Icon(Icons.person_outline),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 16),

        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed:
                canSave ? () => _handleSaveProfile(user.id as String) : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              disabledBackgroundColor: palette.surfaceVariant,
              disabledForegroundColor: palette.textMuted.withValues(alpha: 0.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isLoading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.onPrimary,
                    ),
                  )
                : Text(
                    hasChanges ? 'Salvar Alterações' : 'Alterações Salvas',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: canSave ? palette.onPrimary : palette.textMuted,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 10),

        // Sincronização em nuvem marcada claramente como Beta (foco atual offline-first)
        Consumer(
          builder: (context, ref, _) {
            final syncState = ref.watch(syncProvider);
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.cloud_sync_outlined, color: palette.primary),
              title: const Text('Sincronizar com Nuvem (Beta)'),
              subtitle: Text(
                syncState.isSyncing
                    ? 'Sincronizando agora...'
                    : (syncState.lastSyncTime != null
                        ? 'Último sync: ${syncState.lastSyncTime!.hour.toString().padLeft(2, '0')}:${syncState.lastSyncTime!.minute.toString().padLeft(2, '0')} • Em revisão'
                        : 'Recurso experimental — seus dados principais ficam salvos offline.'),
                style: TextStyle(fontSize: 12, color: palette.textMuted),
              ),
              trailing: syncState.isSyncing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Sincronizar agora (Beta)',
                      onPressed: () =>
                          ref.read(syncProvider.notifier).triggerSync(),
                    ),
            );
          },
        ),
        const SizedBox(height: 16),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _handleSignOut(palette),
            icon: const Icon(Icons.logout, color: Colors.red),
            label: const Text(
              'Desconectar da Conta',
              style: TextStyle(color: Colors.red),
            ),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: Colors.red.withValues(alpha: 0.5)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuthForm(BuildContext context, AppPaletteData palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.primary.withValues(alpha: 0.15),
            ),
            child: Icon(Icons.cloud_outlined, size: 40, color: palette.primary),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            _isSignUp ? 'Crie sua Conta' : 'Bem-vindo de Volta',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: palette.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Conecte sua conta para salvar seu perfil e usar o backup na nuvem (Beta).',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: palette.textMuted),
          ),
        ),
        const SizedBox(height: 24),

        if (_errorMessage != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
            ),
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.red, fontSize: 13),
            ),
          ),

        if (_isSignUp) ...[
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Nome Completo',
              prefixIcon: const Icon(Icons.badge_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: 'E-mail',
            prefixIcon: const Icon(Icons.email_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 14),

        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'Senha (mínimo 6 caracteres)',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off : Icons.visibility,
              ),
              tooltip: _obscurePassword ? 'Mostrar senha' : 'Ocultar senha',
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),

        if (!_isSignUp) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed:
                  _isLoading ? null : () => _handleForgotPassword(palette),
              child: const Text(
                'Esqueci minha senha',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
        ] else
          const SizedBox(height: 20),

        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isLoading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.onPrimary,
                    ),
                  )
                : Text(
                    _isSignUp ? 'Criar Conta' : 'Entrar',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: TextButton(
            onPressed: _isLoading
                ? null
                : () {
                    setState(() {
                      _isSignUp = !_isSignUp;
                      _errorMessage = null;
                    });
                  },
            child: Text(
              _isSignUp
                  ? 'Já tem uma conta? Entrar'
                  : 'Ainda não tem conta? Criar agora',
            ),
          ),
        ),
      ],
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;
  final AppPaletteData palette;

  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.palette,
  });

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  late final TextEditingController _emailCtrl;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return AlertDialog(
      backgroundColor: palette.surface,
      title: const Text('Recuperar Senha'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Informe o e-mail da sua conta para receber o link de redefinição:',
            style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'E-mail',
              errorText: _inlineError,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancelar', style: TextStyle(color: palette.textMuted)),
        ),
        ElevatedButton(
          onPressed: () {
            final email = _emailCtrl.text.trim();
            if (!_emailRegex.hasMatch(email)) {
              setState(() => _inlineError = 'Informe um e-mail válido.');
              return;
            }
            Navigator.pop(context, email);
          },
          child: const Text('Enviar'),
        ),
      ],
    );
  }
}
