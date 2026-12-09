import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../domain/friend_profile.dart';
import '../providers/social_provider.dart';

class AddFriendScreen extends ConsumerStatefulWidget {
  const AddFriendScreen({super.key});

  @override
  ConsumerState<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends ConsumerState<AddFriendScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<FriendProfile> _results = const [];
  bool _isSearching = false;
  final Set<String> _sentIds = <String>{};
  String? _searchError;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() {
        _results = const [];
        _searchError = null;
        _isSearching = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      setState(() {
        _isSearching = true;
        _searchError = null;
      });
      try {
        final found = await ref.read(socialServiceProvider).searchUsers(trimmed);
        if (mounted) {
          setState(() {
            _results = found;
            _isSearching = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _isSearching = false;
            _searchError = e.toString().replaceAll('Exception:', '').trim();
          });
        }
      }
    });
  }

  Future<void> _sendRequest(FriendProfile target) async {
    try {
      await ref.read(socialServiceProvider).sendFriendRequest(target.id);
      ref.invalidate(friendshipsProvider);
      if (mounted) {
        setState(() => _sentIds.add(target.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Convite enviado para ${target.displayName}!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception:', '').trim()),
          ),
        );
      }
    }
  }

  Future<void> _showEditUsernameDialog(
    AppPaletteData palette,
    String? currentUsername,
  ) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _UsernameDialog(
        initialUsername: currentUsername ?? '',
        palette: palette,
      ),
    );
    if (result == null || !mounted) return;

    try {
      await ref.read(socialServiceProvider).updateMyUsername(result);
      ref.invalidate(mySocialProfileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Seu @username agora é @$result')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception:', '').trim()),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final myProfile = ref.watch(mySocialProfileProvider).value;
    final friendships = ref.watch(friendshipsProvider).value ?? const [];
    final existingMap = {
      for (final f in friendships) f.otherUser.id: f,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Adicionar Amigos')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Card com o próprio código de convite e @username
            if (myProfile != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.qr_code_rounded,
                          size: 18,
                          color: palette.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'SEU CÓDIGO DE AMIGO',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.6,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                myProfile.friendCode ?? '---',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.5,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                myProfile.username != null
                                    ? '@${myProfile.username}'
                                    : 'Defina um @username para ser encontrado fácil',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copiar código',
                          icon: Icon(Icons.copy_rounded, color: palette.primary),
                          onPressed: myProfile.friendCode == null
                              ? null
                              : () {
                                  Clipboard.setData(
                                    ClipboardData(text: myProfile.friendCode!),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Código ${myProfile.friendCode} copiado!',
                                      ),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                },
                        ),
                        TextButton(
                          onPressed: () => _showEditUsernameDialog(
                            palette,
                            myProfile.username,
                          ),
                          child: Text(
                            myProfile.username != null ? 'Editar @' : 'Criar @',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Campo de busca por nome, @username ou friend_code
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                labelText: 'Buscar por nome, @username ou código',
                hintText: 'Ex: @vini ou VINI-4821',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 14),

            if (_isSearching)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_searchError != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _searchError!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                ),
              )
            else if (_searchController.text.trim().length >= 2 &&
                _results.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    'Nenhum usuário encontrado para "${_searchController.text.trim()}".',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.textMuted, fontSize: 13),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final user = _results[index];
                    final existing = existingMap[user.id];
                    final alreadySent = _sentIds.contains(user.id) ||
                        (existing != null && !existing.isAccepted);
                    final isFriend = existing?.isAccepted ?? false;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: palette.surfaceVariant,
                            backgroundImage: (user.fotoUrl != null &&
                                    user.fotoUrl!.isNotEmpty)
                                ? NetworkImage(user.fotoUrl!)
                                : null,
                            onBackgroundImageError: (user.fotoUrl != null &&
                                    user.fotoUrl!.isNotEmpty)
                                ? (_, __) {}
                                : null,
                            child: (user.fotoUrl == null ||
                                    user.fotoUrl!.isEmpty)
                                ? Text(
                                    user.initial,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: palette.primary,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.displayName,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                if (user.handleLabel.isNotEmpty)
                                  Text(
                                    user.handleLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: palette.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (isFriend)
                            Chip(
                              label: const Text('Amigos'),
                              backgroundColor:
                                  palette.primary.withValues(alpha: 0.14),
                              labelStyle: TextStyle(
                                color: palette.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          else if (alreadySent)
                            Chip(
                              label: const Text('Pendente'),
                              backgroundColor: palette.surfaceVariant,
                              labelStyle: TextStyle(
                                color: palette.textMuted,
                                fontSize: 11,
                              ),
                            )
                          else
                            ElevatedButton(
                              onPressed: () => _sendRequest(user),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                              ),
                              child: const Text(
                                'Adicionar',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UsernameDialog extends StatefulWidget {
  final String initialUsername;
  final AppPaletteData palette;

  const _UsernameDialog({
    required this.initialUsername,
    required this.palette,
  });

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialUsername);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return AlertDialog(
      backgroundColor: palette.surface,
      title: const Text('Definir @username'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        autocorrect: false,
        decoration: InputDecoration(
          prefixText: '@',
          hintText: 'seu.nome',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancelar', style: TextStyle(color: palette.textMuted)),
        ),
        ElevatedButton(
          onPressed: () {
            final clean = _ctrl.text
                .trim()
                .replaceAll(RegExp(r'^@+'), '')
                .toLowerCase();
            if (clean.length < 3 || !RegExp(r'^[a-z0-9._]+$').hasMatch(clean)) {
              setState(
                () => _error = 'Use 3-24 chars: letras, números, . ou _',
              );
              return;
            }
            Navigator.pop(context, clean);
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
