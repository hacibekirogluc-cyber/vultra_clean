import 'dart:math';

import 'package:flutter/material.dart';

/// Bankalar; marka logoları yerine baş harf ve banka rengi gösterilir.
class Bank {
  final String name;
  final Color color;
  final bool isOther;
  const Bank(this.name, this.color, {this.isOther = false});

  String get initials => bankInitials(name);
}

String bankInitials(String name) {
  final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, min(2, parts.first.length)).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

const Color otherBankColor = Color(0xFF34407A);

const List<Bank> turkishBanks = [
  Bank('Akbank', Color(0xFFE30613)),
  Bank('Garanti BBVA', Color(0xFF007A33)),
  Bank('İş Bankası', Color(0xFF1B4FB8)),
  Bank('Yapı Kredi', Color(0xFF5A2D81)),
  Bank('QNB', Color(0xFF2E3F8F)),
  Bank('Ziraat Bankası', Color(0xFFC8102E)),
  Bank('Enpara', Color(0xFF75237C)),
  Bank('VakıfBank', Color(0xFFC79100)),
  Bank('Halkbank', Color(0xFF0096D1)),
  Bank('Denizbank', Color(0xFF1666B8)),
  Bank('TEB', Color(0xFF008136)),
];

const List<Bank> usBanks = [
  Bank('Chase', Color(0xFF117ACA)),
  Bank('Bank of America', Color(0xFFE31837)),
  Bank('Wells Fargo', Color(0xFFD71E28)),
  Bank('Citi', Color(0xFF056DAE)),
  Bank('Capital One', Color(0xFF00497A)),
  Bank('American Express', Color(0xFF006FCF)),
  Bank('Discover', Color(0xFFFF6000)),
  Bank('U.S. Bank', Color(0xFF2A3F9E)),
  Bank('PNC', Color(0xFFEF7622)),
  Bank('Truist', Color(0xFF4B2C7A)),
];

Color bankColor(String name) {
  for (final b in [...turkishBanks, ...usBanks]) {
    if (name.contains(b.name)) return b.color;
  }
  return otherBankColor;
}

/// Bankanın renginde, baş harfli kare.
class BankAvatar extends StatelessWidget {
  const BankAvatar(this.name, {super.key, this.size = 40});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = bankColor(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.18)!, Color.lerp(color, Colors.black, 0.3)!],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 0.5),
      ),
      child: Text(
        bankInitials(name),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.34, letterSpacing: -0.3),
      ),
    );
  }
}
