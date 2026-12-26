import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../adaptive/message.dart';
import '../brand.dart';
import '../engagement/review_prompt.dart';
import '../l10n/l10n.dart';
import '../legal/legal_content.dart';

/// Opens an email to support. Without a mail app, the address is copied
/// and the person told, rather than nothing happening.
Future<void> contactSupport(BuildContext context) async {
  final uri = Uri(
    scheme: 'mailto',
    path: legalContactEmail,
    queryParameters: {'subject': '$appName — support'},
  );
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (launched || !context.mounted) return;
    throw Exception('no mail app');
  } catch (_) {
    if (!context.mounted) return;
    // No mail app configured — hand over the address instead of failing.
    await Clipboard.setData(const ClipboardData(text: legalContactEmail));
    if (!context.mounted) return;
    showAppMessage(context, context.l10n.settingsEmailCopied(legalContactEmail));
  }
}

/// Opens the app's page in the store, to rate it.
Future<void> rateApp(BuildContext context) async {
  try {
    await ReviewPrompt.instance.openStorePage();
  } catch (e) {
    debugPrint('Store page unavailable: $e');
    if (!context.mounted) return;
    showAppMessage(context, context.l10n.settingsRateAppFailed);
  }
}
