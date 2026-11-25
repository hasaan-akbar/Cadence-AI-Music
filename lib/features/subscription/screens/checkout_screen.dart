import 'package:flutter/material.dart';

import '../widgets/payment_method_tile.dart';

/// Screen for completing subscription checkout.
class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: const PaymentMethodTile(
        title: 'Credit or Debit Card',
        isSelected: true,
      ),
    );
  }
}
