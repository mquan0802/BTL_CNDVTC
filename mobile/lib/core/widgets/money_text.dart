import 'package:flutter/material.dart';

import '../format/formatters.dart';

class MoneyText extends StatelessWidget {
  const MoneyText(
    this.moneyString, {
    super.key,
    this.style,
    this.textAlign,
  });

  final String moneyString;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final amount = BigInt.parse(moneyString);
    final color = amount == BigInt.zero
        ? null
        : amount.isNegative
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary;

    return Text(
      formatVndForDisplay(moneyString),
      textAlign: textAlign,
      style: style?.copyWith(color: color) ?? TextStyle(color: color),
    );
  }
}
