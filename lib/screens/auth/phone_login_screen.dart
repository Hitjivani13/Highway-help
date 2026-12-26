import 'package:highway_help/models/app_user.dart';
import 'package:highway_help/screens/customer/customer_home_screen.dart';
import 'package:highway_help/screens/mechanic/mechanic_home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:highway_help/services/phone_auth_service.dart';
import 'package:highway_help/services/request_repository.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({
    super.key,
    required this.role,
    this.authGateway,
    this.requestRepository,
  });

  final String role;
  final PhoneAuthGateway? authGateway;
  final RequestRepository? requestRepository;

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  late final PhoneAuthGateway _authGateway;
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _nameController = TextEditingController();
  final _vehicleController = TextEditingController();
  bool _otpSent = false;
  bool _isSending = false;
  bool _isVerifying = false;
  bool _autoVerified = false;
  String? _verificationId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _authGateway = widget.authGateway ?? FirebasePhoneAuthService();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    _nameController.dispose();
    _vehicleController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    final phone = _phoneController.text.trim();
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
      setState(() => _error = 'Enter a valid 10-digit Indian mobile number');
      return;
    }
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      await _authGateway.sendCode(
        phoneNumber: '+91$phone',
        onCodeSent: (verificationId) {
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _otpSent = true;
            _isSending = false;
            _error = null;
          });
        },
        onVerificationCompleted: () {
          if (!mounted) return;
          setState(() {
            _autoVerified = true;
            _otpSent = true;
            _isSending = false;
            _error = null;
          });
        },
        onError: (message) {
          if (!mounted) return;
          setState(() {
            _isSending = false;
            _error = message;
          });
        },
      );
      if (mounted && _isSending) {
        setState(() => _isSending = false);
      }
    } on PhoneAuthException catch (error) {
      if (mounted) {
        setState(() {
          _isSending = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    if (!_autoVerified &&
        (_verificationId == null || _otpController.text.trim().isEmpty)) {
      setState(() => _error = 'Enter the OTP sent to your phone');
      return;
    }
    if (_nameController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter your name');
      return;
    }

    setState(() {
      _isVerifying = true;
      _error = null;
    });
    final phone = '+91${_phoneController.text.trim()}';
    final vehicle = _vehicleController.text.trim();
    try {
      if (!_autoVerified) {
        await _authGateway.verifyCode(
          verificationId: _verificationId!,
          smsCode: _otpController.text.trim(),
        );
      }
      await _authGateway.saveUserProfile(
        name: _nameController.text.trim(),
        phoneNumber: phone,
        role: widget.role,
        vehicle: vehicle.isEmpty ? null : vehicle,
      );
    } on PhoneAuthException catch (error) {
      if (mounted) {
        setState(() {
          _isVerifying = false;
          _error = error.message;
        });
      }
      return;
    }
    if (!mounted) return;

    final user = AppUser(
      name: _nameController.text.trim(),
      phone: phone,
      role: widget.role,
      vehicle: widget.role == 'customer' ? vehicle : null,
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => user.isCustomer
            ? CustomerHomeScreen(
                user: user,
                repository: widget.requestRepository,
              )
            : MechanicHomeScreen(user: user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCustomer = widget.role == 'customer';

    return Scaffold(
      appBar: AppBar(
        title: Text(isCustomer ? 'Customer login' : 'Mechanic login'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _otpSent ? 'Enter the OTP' : 'Mobile number',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _otpSent
                    ? _autoVerified
                          ? 'Phone number verified automatically'
                          : 'Enter the verification code sent by SMS'
                    : 'We will send a one-time password to this number',
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _phoneController,
                enabled: !_otpSent,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                decoration: const InputDecoration(
                  labelText: 'Mobile number',
                  prefixText: '+91 ',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_otpSent) ...[
                if (!_autoVerified) ...[
                  TextField(
                    controller: _otpController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: '6-digit OTP',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (isCustomer) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _vehicleController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Vehicle (optional)',
                      hintText: 'Example: Swift or Activa',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isSending || _isVerifying
                    ? null
                    : _otpSent
                    ? _verifyOtp
                    : _sendOtp,
                child: Text(
                  _isSending
                      ? 'Sending code...'
                      : _isVerifying
                      ? 'Verifying...'
                      : _otpSent
                      ? 'Verify and continue'
                      : 'Send OTP',
                ),
              ),
              if (_otpSent && !_autoVerified)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _otpSent = false;
                      _verificationId = null;
                      _autoVerified = false;
                      _otpController.clear();
                      _error = null;
                    });
                  },
                  child: const Text('Change mobile number'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
