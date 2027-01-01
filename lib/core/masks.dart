import 'package:flutter/services.dart';

import 'format.dart';

TextEditingValue _end(String s) => TextEditingValue(
  text: s,
  selection: TextSelection.collapsed(offset: s.length),
);

/// Valores em kwanzas: só algarismos, com os cêntimos a entrar pela direita,
/// como num terminal de pagamento. Escrever 41250000 dá 412.500,00.
class MoneyMask extends TextInputFormatter {
  const MoneyMask();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    // Texto colado de uma vez: "412500" são kwanzas, não cêntimos.
    if (v.text.length - old.text.length > 1) {
      final pasted = Fmt.parse(v.text);
      if (pasted != null) return _end(Fmt.number(pasted));
    }
    var digits = v.text.replaceAll(RegExp(r'\D'), '');
    digits = digits.replaceFirst(RegExp('^0+'), '');
    if (digits.isEmpty) return _end('');
    if (digits.length > 13) return old;
    return _end(Fmt.number(int.parse(digits)));
  }
}

/// Aplica uma posição a cada carácter; o que não couber é ignorado.
/// 0 = algarismo, A = letra, * = algarismo ou letra, outro = separador fixo.
class PatternMask extends TextInputFormatter {
  const PatternMask(this.pattern);
  final String pattern;

  static final _digit = RegExp('[0-9]');
  static final _letter = RegExp('[A-Z]');

  String apply(String input) {
    final chars = input.toUpperCase().split('');
    final out = StringBuffer();
    var pending = '';
    var i = 0;
    for (final slot in pattern.split('')) {
      if ('0A*'.contains(slot)) {
        while (i < chars.length &&
            !switch (slot) {
              '0' => _digit.hasMatch(chars[i]),
              'A' => _letter.hasMatch(chars[i]),
              _ => _digit.hasMatch(chars[i]) || _letter.hasMatch(chars[i]),
            }) {
          i++;
        }
        if (i >= chars.length) break;
        // O separador só aparece quando há algo depois dele; assim é
        // sempre possível apagar para trás.
        out
          ..write(pending)
          ..write(chars[i++]);
        pending = '';
      } else {
        pending += slot;
      }
    }
    return out.toString();
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final s = apply(v.text);
    // A meio do texto, mantém o cursor onde o utilizador está a corrigir.
    final atEnd = v.selection.baseOffset >= v.text.length;
    return atEnd || v.selection.baseOffset < 0
        ? _end(s)
        : TextEditingValue(
            text: s,
            selection: TextSelection.collapsed(
              offset: v.selection.baseOffset.clamp(0, s.length),
            ),
          );
  }
}

/// NIF: número do BI (9 algarismos, 2 letras, 3 algarismos) ou 10 algarismos.
class NifMask extends TextInputFormatter {
  const NifMask();
  static const _person = PatternMask('000000000AA000');
  static const _company = PatternMask('0000000000');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final raw = v.text.replaceAll(RegExp('[^0-9A-Za-z]'), '');
    final onlyDigits = !RegExp('[A-Za-z]').hasMatch(raw);
    return (onlyDigits ? _company : _person).formatEditUpdate(old, v);
  }
}

abstract final class Masks {
  static const money = [MoneyMask()];
  static const nif = [NifMask()];
  static const dayMonth = [PatternMask('00/00')];
  static const recovery = [PatternMask('****-****-****-****-****-****')];
  static const recoveryTail = [PatternMask('****')];

  /// Letras com acentos, espaços, hífen, apóstrofo e ponto.
  static final personName = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[\p{L}\p{M} '’.\-]", unicode: true),
    ),
    LengthLimitingTextInputFormatter(80),
  ];

  static final reference = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9A-Za-z\-/. ]')),
    LengthLimitingTextInputFormatter(40),
  ];

  static List<TextInputFormatter> digits(int max) => [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(max),
  ];

  static List<TextInputFormatter> text(int max) => [
    FilteringTextInputFormatter.singleLineFormatter,
    LengthLimitingTextInputFormatter(max),
  ];

  static String? dayMonthError(String v) {
    final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(v);
    if (m == null) return 'Escreve o dia e o mês. Exemplo: 15/03';
    final day = int.parse(m[1]!);
    final month = int.parse(m[2]!);
    // 2027 não é bissexto: 29/02 não serve como prazo anual.
    final d = DateTime(2027, month, day);
    return month < 1 || month > 12 || d.day != day || d.month != month
        ? 'Esse dia não existe.'
        : null;
  }
}
