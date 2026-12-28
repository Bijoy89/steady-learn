import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/network/api_endpoints.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({required this.url, super.key});

  final Uri url;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _hasFinished = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: _checkResult,
          onUrlChange: (change) => _checkResult(change.url ?? ''),
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      )
      ..loadRequest(widget.url);
  }

  void _checkResult(String url) {
    final path = Uri.tryParse(url)?.path ?? '';
    if (_hasFinished || !path.endsWith(ApiEndpoints.paymentResultPath)) return;
    _hasFinished = true;
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payment')),
    body: SafeArea(
      child: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading) const LinearProgressIndicator(),
        ],
      ),
    ),
  );
}
