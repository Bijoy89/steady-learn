import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';

class AuthForm extends StatefulWidget {
  const AuthForm({
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    required this.footer,
    this.showName = false,
    this.notice,
    super.key,
  });

  final String title;
  final String submitLabel;
  final bool showName;
  final String? notice;
  final Widget footer;
  final Future<void> Function(String name, String email, String password)
  onSubmit;

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  Map<String, String> _fieldErrors = const {};
  String? _error;
  bool _isSubmitting = false;
  bool _isPasswordHidden = true;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      await widget.onSubmit(
        _name.text.trim(),
        _email.text.trim(),
        _password.text,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = friendlyMessage(error);
        if (error is ApiException) _fieldErrors = error.fieldErrors;
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = _error ?? widget.notice;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(widget.title, style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 24),
                    if (message != null) ...[
                      Text(
                        message,
                        style: TextStyle(
                          color: _error == null
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (widget.showName) ...[
                      TextFormField(
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        decoration: InputDecoration(
                          labelText: 'Full name',
                          errorText: _fieldErrors['name'],
                        ),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Enter your name'
                            : null,
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: 'Email',
                        errorText: _fieldErrors['email'],
                      ),
                      validator: (value) => (value ?? '').contains('@')
                          ? null
                          : 'Enter a valid email',
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _password,
                      obscureText: _isPasswordHidden,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        errorText: _fieldErrors['password'],
                        suffixIcon: IconButton(
                          tooltip: _isPasswordHidden
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _isPasswordHidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _isPasswordHidden = !_isPasswordHidden,
                          ),
                        ),
                      ),
                      validator: (value) => (value ?? '').length < 8
                          ? 'Use at least 8 characters'
                          : null,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _isSubmitting ? null : _submit,
                      child: _isSubmitting
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(widget.submitLabel),
                    ),
                    const SizedBox(height: 8),
                    widget.footer,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
