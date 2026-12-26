import 'package:material_ui/material_ui.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/services/demo_repository.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.offer});

  final MechanicOffer offer;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  static const _testKeyId = String.fromEnvironment('RAZORPAY_TEST_KEY_ID');
  late final Razorpay _razorpay;

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess);
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  int get _baseAmount =>
      widget.offer.visitCharge +
      widget.offer.repairCharge +
      (DemoRepository.extraChargeApproved.value
          ? DemoRepository.extraCharge.value
          : 0);

  void _onPaymentSuccess(PaymentSuccessResponse response) {
    DemoRepository.setRazorpayPending();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(
        title: Text('Checkout completed'),
        content: Text(
          'This is not payment proof. A server must verify the Razorpay signature.',
        ),
      ),
    );
  }

  void _payCash() {
    DemoRepository.setCashPaid();
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Cash payment recorded as demo paid')),
    );
  }

  void _payWithRazorpay() {
    if (_testKeyId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Add RAZORPAY_TEST_KEY_ID using --dart-define. No secret key is embedded.',
          ),
        ),
      );
      return;
    }

    final options = <String, Object>{
      'key': _testKeyId,
      'amount': _baseAmount * 100,
      'currency': 'INR',
      'name': 'Highway Help',
      'description': 'Roadside help test payment',
      'prefill': <String, String>{
        'contact': '9876543210',
        'email': 'test@example.com',
      },
    };
    _razorpay.open(options);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payment')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Amount due',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text('Visit: ₹${widget.offer.visitCharge}'),
                  Text('Repair: ₹${widget.offer.repairCharge}'),
                  if (DemoRepository.extraChargeApproved.value)
                    Text('Approved extra: ₹${DemoRepository.extraCharge.value}')
                  else
                    Text(
                      'Extra charge: ₹${DemoRepository.extraCharge.value}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const Divider(),
                  Text(
                    'Total: ₹$_baseAmount',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _payCash,
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Pay cash'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _payWithRazorpay,
            icon: const Icon(Icons.credit_card),
            label: const Text('Razorpay test checkout'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Test mode only. Never enter live card details or UPI PIN here.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
