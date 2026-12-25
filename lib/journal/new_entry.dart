import 'package:flutter/material.dart';

import '../adaptive/sheets.dart';
import 'journal_editor_screen.dart';

/// Opens a new journal entry: from the journal list, the hub's blank page,
/// a prompt, or the end of a session.
///
/// Writing is free and unlimited. It used to stop free users at five
/// entries, which put a wall in front of the one thing someone having a
/// hard week most needs to do.
Future<void> openNewJournalEntry(
  BuildContext context, {
  String? title,
  String? content,
}) async {
  await pushEditor<bool>(
    context,
    (_) => JournalEditorScreen(initialTitle: title, initialContent: content),
  );
}
