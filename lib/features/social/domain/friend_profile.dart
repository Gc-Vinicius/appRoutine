/// Perfil público/social de um usuário do appRoutine (tabela `usuarios`)
class FriendProfile {
  final String id;
  final String nome;
  final String? username;
  final String? friendCode;
  final String? fotoUrl;
  final int currentStreak;
  final int bestStreak;

  const FriendProfile({
    required this.id,
    required this.nome,
    this.username,
    this.friendCode,
    this.fotoUrl,
    this.currentStreak = 0,
    this.bestStreak = 0,
  });

  String get displayName => nome.trim().isNotEmpty ? nome.trim() : 'Usuário';

  String get handleLabel =>
      (username != null && username!.trim().isNotEmpty)
          ? '@${username!.trim()}'
          : (friendCode ?? '');

  String get initial =>
      displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';

  factory FriendProfile.fromMap(Map<String, dynamic> map) {
    return FriendProfile(
      id: (map['id'] as String?) ?? '',
      nome: (map['nome'] as String?) ?? 'Usuário',
      username: map['username'] as String?,
      friendCode: map['friend_code'] as String?,
      fotoUrl: map['foto_url'] as String?,
      currentStreak: (map['current_streak'] as num?)?.toInt() ?? 0,
      bestStreak: (map['best_streak'] as num?)?.toInt() ?? 0,
    );
  }
}
