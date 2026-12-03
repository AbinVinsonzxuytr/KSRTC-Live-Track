import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../widgets/status_message.dart';

class ConductorSignupScreen extends StatefulWidget {
  const ConductorSignupScreen({super.key});

  @override
  State<ConductorSignupScreen> createState() => _ConductorSignupScreenState();
}

class _ConductorSignupScreenState extends State<ConductorSignupScreen> {
  final AuthService _authService = AuthService();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _loading = false;
  bool _obscure1 = true;
  bool _obscure2 = true;
  String? _errorMessage;
  String? _successMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _idController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  InputDecoration _inputDecoration(String label, {Widget? suffixIcon}) {
    return InputDecoration(
      labelText: label,
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );
  }

  Future<void> _signup() async {
    setState(() {
      _errorMessage = null;
      _successMessage = null;
    });

    if ([
      _nameController,
      _phoneController,
      _idController,
      _passwordController,
      _confirmPasswordController
    ].any((c) => c.text.trim().isEmpty)) {
      setState(() => _errorMessage = 'Please fill in all fields');
      return;
    }
    if (_phoneController.text.trim().length < 10) {
      setState(() => _errorMessage = 'Enter a valid 10-digit phone number');
      return;
    }
    if (_passwordController.text.trim().length < 6) {
      setState(() => _errorMessage = 'Password must be at least 6 characters');
      return;
    }
    if (_passwordController.text.trim() !=
        _confirmPasswordController.text.trim()) {
      setState(() => _errorMessage = 'Passwords do not match');
      return;
    }

    try {
      setState(() => _loading = true);
      await _authService.signUpConductor(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        conductorId: _idController.text.trim(),
        password: _passwordController.text.trim(),
      );
      setState(() {
        _loading = false;
        _successMessage = 'Account created successfully! Redirecting...';
      });
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
          context, '/conductor-dashboard', (route) => false);
    } catch (e) {
      setState(() {
        _loading = false;
        final msg = e.toString().replaceFirst('Exception: ', '');
        if (msg.contains('already exists')) {
          _errorMessage = 'This Conductor ID is already registered.';
        } else {
          _errorMessage = 'Account creation failed. Please try again.';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Conductor Sign Up')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 12,
                    offset: Offset(0, 4))
              ],
            ),
            child: Column(
              children: [
                TextField(
                    controller: _nameController,
                    decoration: _inputDecoration('Name')),
                const SizedBox(height: 16),
                TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: _inputDecoration('Phone Number')),
                const SizedBox(height: 16),
                TextField(
                    controller: _idController,
                    decoration: _inputDecoration('Conductor ID')),
                const SizedBox(height: 16),
                TextField(
                  controller: _passwordController,
                  obscureText: _obscure1,
                  decoration: _inputDecoration(
                    'Password',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure1 = !_obscure1),
                      icon: Icon(
                          _obscure1 ? Icons.visibility_off : Icons.visibility),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _confirmPasswordController,
                  obscureText: _obscure2,
                  decoration: _inputDecoration(
                    'Confirm Password',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure2 = !_obscure2),
                      icon: Icon(
                          _obscure2 ? Icons.visibility_off : Icons.visibility),
                    ),
                  ),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 14),
                  StatusMessage(message: _errorMessage!),
                ],
                if (_successMessage != null) ...[
                  const SizedBox(height: 14),
                  StatusMessage(
                      message: _successMessage!, type: StatusType.success),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _signup,
                    child: Text(_loading ? 'Please wait...' : 'Create Account'),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.pushReplacementNamed(
                      context, '/conductor-login'),
                  child: const Text('Already have an account? Login'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
