import 'package:flutter/foundation.dart';

/// Titular da conta. Vive dentro da base de dados cifrada: o ecrã de bloqueio
/// não mostra o nome porque, nesse momento, a app ainda não o consegue ler.
@immutable
class Profile {
  const Profile({this.name = '', this.nif = ''});
  final String name;
  final String nif;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    if (parts.isEmpty) return '';
    final last = parts.length > 1 ? parts.last[0] : '';
    return (parts.first[0] + last).toUpperCase();
  }

  static String? nameError(String? v) =>
      RegExp(r'\p{L}{2}', unicode: true).hasMatch(v ?? '')
      ? null
      : 'Escreve o teu nome.';

  /// O NIF de uma pessoa singular é o número do BI (9 algarismos, 2 letras,
  /// 3 algarismos). Aceita também só algarismos, usado por estrangeiros.
  static String? nifError(String? v) {
    final s = cleanNif(v ?? '');
    if (s.isEmpty || RegExp(r'^(\d{9}[A-Z]{2}\d{3}|\d{9,10})$').hasMatch(s)) {
      return null;
    }
    return 'Confirma o NIF. Exemplo: 001234567LA012';
  }

  static String cleanNif(String v) =>
      v.toUpperCase().replaceAll(RegExp(r'\s'), '');
}
