/// Formatação angolana, feita à mão para não depender de dados de localização.
abstract final class Fmt {
  static const months = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho',
    'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro', //
  ];

  /// 15000050 -> "150.000,50"
  static String number(int cents) {
    final n = cents.abs();
    final whole = (n ~/ 100).toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+$)'),
      (_) => '.',
    );
    return '${cents < 0 ? '-' : ''}$whole,${(n % 100).toString().padLeft(2, '0')}';
  }

  static String kz(int cents) => '${number(cents)} Kz';

  /// Aceita "150000", "150.000", "150.000,5" e "150000.50".
  /// Devolve null se o texto não for um valor positivo sem ambiguidade.
  static int? parse(String text) {
    var s = text.replaceAll(RegExp(r'[\sKkZz]'), '');
    if (RegExp(r'^\d{1,3}(\.\d{3})+(,\d{1,2})?$').hasMatch(s)) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^\d+,\d{1,2}$').hasMatch(s)) {
      s = s.replaceAll(',', '.');
    } else if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s)) {
      return null;
    }
    final parts = s.split('.');
    if (parts[0].length > 13) return null;
    final cents =
        int.parse(parts[0]) * 100 +
        (parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0);
    return cents > 0 ? cents : null;
  }

  static String date(DateTime d) =>
      '${d.day} de ${months[d.month - 1]} de ${d.year}';

  static String month(DateTime d) => '${months[d.month - 1]} ${d.year}';

  static String size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
}
