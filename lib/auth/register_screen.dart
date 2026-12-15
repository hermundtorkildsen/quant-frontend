import 'package:flutter/material.dart';
import '../backend/quant_backend.dart';
import '../api/api_exceptions.dart';
import '../screens/quant_home_screen.dart';
import 'auth_api.dart';
import 'auth_service.dart';
import 'token_store.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _usernameController = TextEditingController();

  bool _loading = false;
  String? _error;

  late final TokenStore _tokenStore;
  late final AuthService _auth;

  @override
  void initState() {
    super.initState();

    final baseUrl = useCloudBackend
        ? 'https://quant-backend-aism.onrender.com'
        : 'http://10.0.2.2:8080';

    _tokenStore = tokenStore;
    _auth = AuthService(
      api: AuthApi(baseUrl: baseUrl),
      tokenStore: _tokenStore,
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _doRegister() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      final username = _usernameController.text.trim().toLowerCase();

      if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) {
        throw ApiException(
          'Bruk 3–20 tegn. Du kan bruke a–z, tall og understrek.',
        );
      }
      if (password.length < 10) {
        throw ApiException('Passord må være minst 10 tegn.');
      }

      await _auth.register(email, password, username);
      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const QuantHomeScreen()),
        (_) => false,
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = recipeRequestMessage(
            e,
            'Kunne ikke opprette konto. Prøv igjen.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Opprett konto')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'E-post'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Passord (min 10 tegn)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _usernameController,
            decoration: const InputDecoration(
              labelText: 'Brukernavn',
              helperText: '3–20 tegn. Bruk a–z, tall eller understrek.',
            ),
          ),
          const SizedBox(height: 16),

          if (_error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: 8),
          ],

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _loading ? null : _doRegister,
              child: _loading
                  ? const Text('Oppretter konto …')
                  : const Text('Opprett konto'),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
            child: const Text('Tilbake til innlogging'),
          ),
        ],
      ),
    );
  }
}
