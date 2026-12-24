import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The icons people read as the phone's own symbols — a tick, a chevron,
/// close, delete, share, play — drawn the way each platform draws them:
/// Material's on Android, as before, Apple's (SF-style) on iPhone. The
/// app's own illustrative icons (moods, sleep, breathing, therapy) stay
/// Material everywhere: they're part of its look, not the system's.
abstract final class SysIcons {
  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  static IconData get check =>
      _ios ? CupertinoIcons.checkmark : Icons.check_rounded;
  static IconData get checkCircle =>
      _ios ? CupertinoIcons.checkmark_circle_fill : Icons.check_circle_rounded;

  /// The chevron at the end of a row that opens something.
  static IconData get forward =>
      _ios ? CupertinoIcons.chevron_forward : Icons.arrow_forward_ios_rounded;
  static IconData get chevronRight =>
      _ios ? CupertinoIcons.chevron_forward : Icons.chevron_right_rounded;
  static IconData get back =>
      _ios ? CupertinoIcons.chevron_back : Icons.arrow_back_rounded;
  static IconData get backIos =>
      _ios ? CupertinoIcons.chevron_back : Icons.arrow_back_ios_new_rounded;
  static IconData get expandMore =>
      _ios ? CupertinoIcons.chevron_down : Icons.expand_more_rounded;
  static IconData get expandLess =>
      _ios ? CupertinoIcons.chevron_up : Icons.expand_less_rounded;
  static IconData get arrowDown =>
      _ios ? CupertinoIcons.chevron_down : Icons.keyboard_arrow_down_rounded;
  static IconData get arrowUp =>
      _ios ? CupertinoIcons.chevron_up : Icons.keyboard_arrow_up_rounded;

  static IconData get add => _ios ? CupertinoIcons.add : Icons.add_rounded;
  static IconData get remove =>
      _ios ? CupertinoIcons.minus : Icons.remove_rounded;
  static IconData get close => _ios ? CupertinoIcons.xmark : Icons.close_rounded;
  static IconData get delete =>
      _ios ? CupertinoIcons.delete : Icons.delete_outline_rounded;
  static IconData get edit => _ios ? CupertinoIcons.pencil : Icons.edit_outlined;
  static IconData get editFilled =>
      _ios ? CupertinoIcons.pencil : Icons.edit_rounded;

  /// A new journal entry: iOS's compose symbol.
  static IconData get compose =>
      _ios ? CupertinoIcons.square_pencil : Icons.add_rounded;
  static IconData get more =>
      _ios ? CupertinoIcons.ellipsis_circle : Icons.more_vert_rounded;
  static IconData get search =>
      _ios ? CupertinoIcons.search : Icons.search_rounded;
  static IconData get settings =>
      _ios ? CupertinoIcons.gear_alt : Icons.settings_outlined;
  static IconData get settingsFilled =>
      _ios ? CupertinoIcons.gear_alt_fill : Icons.settings_rounded;
  static IconData get copy => _ios ? CupertinoIcons.doc_on_doc : Icons.copy_rounded;
  static IconData get openInNew =>
      _ios ? CupertinoIcons.arrow_up_right_square : Icons.open_in_new_rounded;
  static IconData get refresh =>
      _ios ? CupertinoIcons.refresh : Icons.refresh_rounded;
  static IconData get help =>
      _ios ? CupertinoIcons.question_circle : Icons.help_outline_rounded;
  static IconData get error =>
      _ios ? CupertinoIcons.exclamationmark_circle : Icons.error_outline_rounded;
  static IconData get logout =>
      _ios ? CupertinoIcons.square_arrow_right : Icons.logout_rounded;
  static IconData get download =>
      _ios ? CupertinoIcons.arrow_down_circle : Icons.download_rounded;

  static IconData get play =>
      _ios ? CupertinoIcons.play_fill : Icons.play_arrow_rounded;
  static IconData get pause =>
      _ios ? CupertinoIcons.pause_fill : Icons.pause_rounded;
  static IconData get stop => _ios ? CupertinoIcons.stop_fill : Icons.stop_rounded;
  static IconData get volumeUp =>
      _ios ? CupertinoIcons.speaker_3_fill : Icons.volume_up_rounded;
  static IconData get volumeDown =>
      _ios ? CupertinoIcons.speaker_1_fill : Icons.volume_down_rounded;
  static IconData get shuffle =>
      _ios ? CupertinoIcons.shuffle : Icons.shuffle_rounded;
}
