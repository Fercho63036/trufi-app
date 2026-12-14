import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../l10n/app_localizations.dart';

/// A session decision only: no preference or credential is persisted.
Future<bool> requestTrufiBolSessionConsent() {
  final decision = Completer<bool>();
  runApp(TrufiBolConsentApp(onDecision: decision.complete));
  return decision.future;
}

class TrufiBolConsentApp extends StatefulWidget {
  const TrufiBolConsentApp({super.key, required this.onDecision});

  final ValueChanged<bool> onDecision;

  @override
  State<TrufiBolConsentApp> createState() => _TrufiBolConsentAppState();
}

class _TrufiBolConsentAppState extends State<TrufiBolConsentApp> {
  bool _decided = false;

  void _decide(bool accepted) {
    if (_decided) return;
    setState(() => _decided = true);
    widget.onDecision(accepted);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('es'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE1306C)),
    ),
    darkTheme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFE1306C),
        brightness: Brightness.dark,
      ),
    ),
    home: Builder(
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.trufiBolConsentTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 16),
                      Text(l10n.trufiBolConsentBody),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _decided ? null : () => _decide(true),
                        child: Text(l10n.trufiBolConsentAccept),
                      ),
                      TextButton(
                        onPressed: _decided ? null : () => _decide(false),
                        child: Text(l10n.trufiBolConsentDecline),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
