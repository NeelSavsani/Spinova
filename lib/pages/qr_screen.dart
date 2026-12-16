import 'dart:async';

import 'package:flutter/material.dart';

import '../services/qr_session_service.dart';
import '../widgets/qr_code_view.dart';

/// Screen displaying a single live QR code that disappears automatically once
/// another device scans it (which sees "Scanned" on the opened page).
class QrScreen extends StatefulWidget {
  const QrScreen({
    super.key,
    this.sessionService,
  });

  /// Optional service override for testing.
  final QrSessionService? sessionService;

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  late final QrSessionService _service;
  late final bool _ownsService;

  StreamSubscription<bool>? _scanSubscription;
  QrSession? _session;
  bool _isLoading = true;
  bool _isScanned = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.sessionService == null;
    _service = widget.sessionService ?? QrSessionService();
    _initSession();
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }

  Future<void> _initSession() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;

    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _isScanned = false;
      _errorMessage = null;
      _session = null;
    });

    try {
      final QrSession session = await _service.createSession();
      if (!mounted) return;
      setState(() {
        _session = session;
        _isLoading = false;
      });
      _scanSubscription =
          _service.watchSessionScanned(session.token).listen((bool scanned) {
        if (!mounted || !scanned) return;
        setState(() {
          _isScanned = true;
          _session = null;
        });
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Could not create QR session. Check your internet connection and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1B4B),
        foregroundColor: Colors.white,
        title: const Text(
          'QR Code',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.1),
            radius: 1.15,
            colors: [
              Color(0xFF1E1B4B),
              Color(0xFF0F172A),
              Color(0xFF020617),
            ],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _buildBody(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Column(
        key: ValueKey<String>('loading'),
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: Color(0xFFFACC15)),
          SizedBox(height: 16),
          Text(
            'Generating QR code...',
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ],
      );
    }

    if (_errorMessage != null) {
      return Column(
        key: const ValueKey<String>('error'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            color: Color(0xFFF87171),
            size: 54,
          ),
          const SizedBox(height: 14),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _initSession,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFACC15),
              foregroundColor: const Color(0xFF0F172A),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      );
    }

    if (_isScanned) {
      return Column(
        key: const ValueKey<String>('scanned'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF34D399).withValues(alpha: 0.16),
              border: Border.all(color: const Color(0xFF34D399), width: 2.5),
            ),
            child: const Icon(
              Icons.check_rounded,
              color: Color(0xFF34D399),
              size: 48,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'QR Scanned',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The QR code has been scanned by another device.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _initSession,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFACC15),
              foregroundColor: const Color(0xFF0F172A),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            ),
            icon: const Icon(Icons.qr_code_2_rounded),
            label: const Text(
              'Generate New QR',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
    }

    final QrSession session = _session!;
    return Column(
      key: ValueKey<String>('qr_${session.token}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Scan QR Code',
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Scan this QR with another device.\nIt will disappear once scanned.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 28),
        QrCodeView(data: session.scanUrl, size: 248),
      ],
    );
  }
}
