import 'package:flutter/material.dart';

/// List tile representing a selectable payment method.
class PaymentMethodTile extends StatelessWidget {
  const PaymentMethodTile({
    super.key,
    required this.title,
    this.isSelected = false,
    this.onTap,
  });

  final String title;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: const Icon(Icons.payment),
      title: Text(title),
      trailing: isSelected ? const Icon(Icons.check_circle) : null,
    );
  }
}
