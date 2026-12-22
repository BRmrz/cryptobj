import 'dart:math';

class PasswordTools {
  PasswordTools._();

  static const String _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final Random _rng = Random.secure();

  static String generate({int groups = 5, int groupSize = 5}) {
    final parts = List<String>.generate(
      groups,
      (_) => List.generate(
        groupSize,
        (_) => _alphabet[_rng.nextInt(_alphabet.length)],
      ).join(),
    );
    return parts.join('-');
  }

  static int strength(String p) {
    if (p.isEmpty) return 0;
    var classes = 0;
    if (RegExp(r'[a-z]').hasMatch(p)) classes++;
    if (RegExp(r'[A-Z]').hasMatch(p)) classes++;
    if (RegExp(r'[0-9]').hasMatch(p)) classes++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) classes++;
    final unique = p.split('').toSet().length;
    final bits = unique < 4 ? 0.0 : p.length * (log(classes * 13 + 10) / ln2);
    if (bits < 28) return 0;
    if (bits < 45) return 1;
    if (bits < 60) return 2;
    if (bits < 80) return 3;
    return 4;
  }

  static String strengthLabel(int s) =>
      const ['Muy débil', 'Débil', 'Aceptable', 'Buena', 'Excelente'][s];
}