import 'package:flutter/material.dart';
import '../../providers/model_balance.dart';

class BalanceAmount extends StatelessWidget {
  const BalanceAmount(this.item, {super.key});
  final CurrencyBalance item;
  @override
  Widget build(BuildContext context) => Text(
    '${item.currency == 'CNY'
        ? '￥'
        : item.currency == 'USD'
        ? '\$'
        : '${item.currency} '}${double.parse(item.total).toStringAsFixed(2)}',
    style: TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      height: 1.2,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );
}
