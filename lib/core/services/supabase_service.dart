import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

/// Modelo simples para representar o perfil público do usuário
class UserProfile {
  final String id;
  final String nome;
  final String? fotoUrl;

  const UserProfile({
    required this.id,
    required this.nome,
    this.fotoUrl,
  });

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'] as String,
      nome: (map['nome'] as String?) ?? 'Usuário',
      fotoUrl: map['foto_url'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'foto_url': fotoUrl,
    };
  }
}

/// Serviço de integração e autenticação com o Supabase
class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  bool _initialized = false;
  bool get isInitialized => _initialized;

  /// Inicializa o Supabase com resiliência a falhas de rede e ambiente offline
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.supabaseUrl,
        publishableKey: SupabaseConfig.supabasePublishableKey,
      );
      _initialized = true;
      debugPrint('[SupabaseService] Inicializado com sucesso.');
    } catch (e) {
      // Se já foi inicializado previamente pelo SDK, recupera a instância
      try {
        Supabase.instance.client;
        _initialized = true;
        return;
      } catch (_) {}
      _initialized = false;
      debugPrint('[SupabaseService] Falha ao inicializar (modo offline ativado): $e');
    }
  }

  /// Tenta reconectar o Supabase caso tenha falhado no boot offline
  Future<SupabaseClient?> ensureClient() async {
    if (!_initialized) {
      await initialize();
    }
    return client;
  }

  /// Traduz mensagens técnicas de autenticação do Supabase para português claro
  static String translateAuthError(Object error) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('invalid login credentials')) {
      return 'E-mail ou senha incorretos.';
    }
    if (raw.contains('email not confirmed')) {
      return 'Confirme seu e-mail antes de entrar.';
    }
    if (raw.contains('user already registered')) {
      return 'Este e-mail já está cadastrado. Tente entrar na sua conta.';
    }
    if (raw.contains('password should be at least')) {
      return 'A senha deve ter pelo menos 6 caracteres.';
    }
    if (raw.contains('invalid email') || raw.contains('unable to validate email')) {
      return 'Informe um endereço de e-mail válido.';
    }
    if (raw.contains('socketexception') ||
        raw.contains('failed host lookup') ||
        raw.contains('offline') ||
        raw.contains('não inicializado')) {
      return 'Sem conexão com a internet no momento. Verifique sua rede e tente novamente.';
    }
    if (raw.contains('rate limit') || raw.contains('too many requests')) {
      return 'Muitas tentativas seguidas. Aguarde alguns instantes e tente novamente.';
    }
    return 'Não foi possível concluir a operação. Tente novamente.';
  }

  SupabaseClient? get client {
    if (!_initialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  User? get currentUser => client?.auth.currentUser;
  bool get isAuthenticated => currentUser != null;

  Stream<AuthState>? get authStateChanges => client?.auth.onAuthStateChange;

  /// Carrega o perfil complementar do usuário da tabela `usuarios`
  Future<UserProfile?> loadUserProfile(String userId) async {
    final c = await ensureClient();
    if (c == null) return null;
    try {
      final res = await c
          .from('usuarios')
          .select('id, nome, foto_url')
          .eq('id', userId)
          .maybeSingle();
      if (res != null) {
        return UserProfile.fromMap(res);
      }
      return null;
    } catch (e) {
      debugPrint('[SupabaseService] Erro ao carregar perfil: $e');
      return null;
    }
  }

  /// Cadastro com e-mail, senha e nome
  Future<AuthResponse?> signUp({
    required String email,
    required String password,
    required String nome,
  }) async {
    final c = await ensureClient();
    if (c == null) throw Exception('Supabase não inicializado ou offline');
    return await c.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'nome': nome.trim()},
    );
  }

  /// Login com e-mail e senha
  Future<AuthResponse?> signIn({
    required String email,
    required String password,
  }) async {
    final c = await ensureClient();
    if (c == null) throw Exception('Supabase não inicializado ou offline');
    return await c.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Envia e-mail de recuperação de senha
  Future<void> sendPasswordResetEmail(String email) async {
    final c = await ensureClient();
    if (c == null) throw Exception('Supabase não inicializado ou offline');
    await c.auth.resetPasswordForEmail(email.trim());
  }

  /// Desconectar conta
  Future<void> signOut() async {
    final c = client;
    if (c != null) {
      await c.auth.signOut();
    }
  }

  /// Atualiza nome e/ou foto na tabela `usuarios`
  Future<void> updateProfile({
    required String userId,
    required String nome,
    String? fotoUrl,
  }) async {
    final c = await ensureClient();
    if (c == null) {
      throw Exception('Sem conexão com o servidor (offline).');
    }
    try {
      await c.from('usuarios').upsert({
        'id': userId,
        'nome': nome.trim(),
        'foto_url': fotoUrl,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('[SupabaseService] Erro ao atualizar perfil: $e');
      rethrow;
    }
  }

  /// Faz upload da foto para o bucket `avatars` no Supabase Storage sem vazar arquivos órfãos
  Future<String?> uploadAvatar({
    required String userId,
    required File imageFile,
  }) async {
    final c = await ensureClient();
    if (c == null) {
      throw Exception('Sem conexão com o servidor (offline).');
    }
    try {
      final rawExt = imageFile.path.split('.').last.toLowerCase();
      final String normalizedExt;
      final String mimeType;
      switch (rawExt) {
        case 'png':
          normalizedExt = 'png';
          mimeType = 'image/png';
          break;
        case 'webp':
          normalizedExt = 'webp';
          mimeType = 'image/webp';
          break;
        case 'jpg':
        case 'jpeg':
        default:
          normalizedExt = 'jpg';
          mimeType = 'image/jpeg';
          break;
      }

      // Caminho fixo por usuário com upsert evita acúmulo de arquivos órfãos no bucket
      final path = '$userId/avatar.$normalizedExt';
      final bytes = await imageFile.readAsBytes();

      await c.storage.from(SupabaseConfig.avatarsBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: mimeType,
              upsert: true,
            ),
          );

      final basePublicUrl =
          c.storage.from(SupabaseConfig.avatarsBucket).getPublicUrl(path);
      return '$basePublicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
    } catch (e) {
      debugPrint('[SupabaseService] Erro no upload de avatar: $e');
      rethrow;
    }
  }
}
