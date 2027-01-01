import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'session.dart';

enum Accent {
  violeta('Violeta', Color(0xFF3F37A8), Color(0xFFB0AAFF)),
  azul('Azul', Color(0xFF1C4F9C), Color(0xFF9CC2FF)),
  verde('Verde', Color(0xFF17624A), Color(0xFF86D9B6)),
  bordeaux('Bordéus', Color(0xFF8A2447), Color(0xFFF7A6BC)),
  grafite('Grafite', Color(0xFF3A3F52), Color(0xFFC6CBDD));

  const Accent(this.label, this.light, this.dark);
  final String label;
  final Color light, dark;
}

@immutable
class Appearance {
  const Appearance({
    this.mode = ThemeMode.system,
    this.black = false,
    this.accent = Accent.violeta,
  });

  final ThemeMode mode;

  /// Fundo totalmente preto no modo escuro: poupa bateria em ecrãs OLED.
  final bool black;
  final Accent accent;

  Appearance copyWith({ThemeMode? mode, bool? black, Accent? accent}) =>
      Appearance(
        mode: mode ?? this.mode,
        black: black ?? this.black,
        accent: accent ?? this.accent,
      );
}

final appearanceProvider = NotifierProvider<AppearanceController, Appearance>(
  AppearanceController.new,
);

/// Guardada fora da base de dados cifrada, porque o ecrã do PIN já precisa
/// dela. Não contém nada pessoal.
class AppearanceController extends Notifier<Appearance> {
  File get _file =>
      File(p.join(ref.read(rootDirProvider).path, 'aspecto.json'));

  @override
  Appearance build() {
    try {
      final j = jsonDecode(_file.readAsStringSync()) as Map<String, dynamic>;
      return Appearance(
        mode: ThemeMode.values.byName(j['mode'] as String),
        black: j['black'] as bool,
        accent: Accent.values.byName(j['accent'] as String),
      );
    } on Object {
      // Ficheiro ausente ou ilegível: aspecto de origem.
      return const Appearance();
    }
  }

  void set(Appearance a) {
    state = a;
    _file.writeAsStringSync(
      jsonEncode({
        'mode': a.mode.name,
        'black': a.black,
        'accent': a.accent.name,
      }),
    );
  }
}
