import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../state/app_state.dart' show apiUrl;
import '../widgets/common.dart';

/// Opens the Terms (`terms`) or Privacy policy (`privacy`) page that the API serves, in the browser.
/// Without a server there is no page to open.
Future<void> openLegal(BuildContext context, String page) async {
  if (apiUrl.isEmpty) {
    showYLSnack(context, 'These pages are available when the app is connected to the server', icon: Icons.info_outline_rounded);
    return;
  }
  final uri = Uri.parse('${apiUrl.replaceFirst(RegExp(r'/+$'), '')}/$page');
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
    showYLSnack(context, 'Couldn’t open the page', icon: Icons.error_outline_rounded);
  }
}
