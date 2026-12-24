import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/haptics.dart';
import '../adaptive/icons.dart';
import '../adaptive/menus.dart';
import '../adaptive/message.dart';
import '../adaptive/sheets.dart';
import '../auth/auth_ui.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../l10n/l10n.dart';

/// Edit profile: name and profile picture.
///
/// The photo is uploaded to the public `avatars` bucket at
/// `<user-id>/avatar.jpg` (migration 0005) and its public URL — with a
/// cache-busting `?v=` — is kept in auth metadata as `avatar_url`,
/// alongside the existing `full_name`.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late final TextEditingController _name;

  Uint8List? _pickedBytes; // newly chosen photo, not yet uploaded
  bool _removePhoto = false; // remove the current photo on save
  bool _saving = false;

  SupabaseClient get _client => Supabase.instance.client;

  String? get _currentAvatarUrl {
    final url =
        _client.auth.currentUser?.userMetadata?['avatar_url'] as String?;
    return (url == null || url.isEmpty) ? null : url;
  }

  bool get _hasPhoto =>
      _pickedBytes != null || (!_removePhoto && _currentAvatarUrl != null);

  @override
  void initState() {
    super.initState();
    final meta = _client.auth.currentUser?.userMetadata;
    _name = TextEditingController(
      text: (meta?['full_name'] as String?)?.trim() ?? '',
    );
    // The initial-letter fallback avatar tracks the name as it's typed.
    _name.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 82,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedBytes = bytes;
        _removePhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      showAppMessage(context, source == ImageSource.camera
              ? context.l10n.profileCameraUnavailable
              : context.l10n.profileLibraryUnavailable);
    }
  }

  Future<void> _showPhotoSheet() async {
    if (context.isCupertino) {
      final l10n = context.l10n;
      final choice = await showActionMenu<_PhotoChoice>(
        context,
        actions: [
          MenuAction(l10n.profileChooseFromLibrary, _PhotoChoice.library),
          MenuAction(l10n.profileTakePhoto, _PhotoChoice.camera),
          if (_hasPhoto)
            MenuAction(
              l10n.profileRemovePhoto,
              _PhotoChoice.remove,
              destructive: true,
            ),
        ],
      );
      if (!mounted) return;
      switch (choice) {
        case _PhotoChoice.library:
          _pick(ImageSource.gallery);
        case _PhotoChoice.camera:
          _pick(ImageSource.camera);
        case _PhotoChoice.remove:
          setState(() {
            _pickedBytes = null;
            _removePhoto = true;
          });
        case null:
          break;
      }
      return;
    }
    final c = context.brand;
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.photo_library_outlined,
                    color: c.textMuted),
                title: Text(sheetContext.l10n.profileChooseFromLibrary,
                    style: TextStyle(fontSize: 14.5, color: c.ink)),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pick(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: Icon(Icons.photo_camera_outlined,
                    color: c.textMuted),
                title: Text(sheetContext.l10n.profileTakePhoto,
                    style: TextStyle(fontSize: 14.5, color: c.ink)),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pick(ImageSource.camera);
                },
              ),
              if (_hasPhoto)
                ListTile(
                  leading: Icon(SysIcons.delete, color: c.red),
                  title: Text(sheetContext.l10n.profileRemovePhoto,
                      style: TextStyle(fontSize: 14.5, color: c.red)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() {
                      _pickedBytes = null;
                      _removePhoto = true;
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) throw StateError('Not signed in');
      final path = '$uid/avatar.jpg';
      String? avatarUrl = _removePhoto ? null : _currentAvatarUrl;

      if (_pickedBytes != null) {
        await _client.storage.from('avatars').uploadBinary(
              path,
              _pickedBytes!,
              fileOptions: const FileOptions(
                contentType: 'image/jpeg',
                upsert: true,
              ),
            );
        // The path is stable across uploads, so bust the image cache.
        final publicUrl = _client.storage.from('avatars').getPublicUrl(path);
        avatarUrl = '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
      } else if (_removePhoto && _currentAvatarUrl != null) {
        await _client.storage.from('avatars').remove([path]);
      }

      await _client.auth.updateUser(
        UserAttributes(data: {
          'full_name': _name.text.trim(),
          'avatar_url': avatarUrl,
        }),
      );

      if (!mounted) return;
      Haptics.success();
      showAppMessage(context, context.l10n.profileUpdated, replace: true);
      Navigator.of(context).pop(true);
    } on StorageException catch (e) {
      if (!mounted) return;
      showAppMessage(
        context,
        context.l10n.profilePhotoSaveFailed(e.message),
        replace: true,
      );
    } catch (e) {
      if (mounted) showAuthError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _avatar() {
    final c = context.brand;
    final name = _name.text.trim();
    final initial =
        name.isEmpty ? '?' : name.characters.first.toUpperCase();

    Widget inner;
    if (_pickedBytes != null) {
      inner = Image.memory(_pickedBytes!, fit: BoxFit.cover);
    } else if (!_removePhoto && _currentAvatarUrl != null) {
      inner = Image.network(
        _currentAvatarUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _initialAvatar(initial),
      );
    } else {
      inner = _initialAvatar(initial);
    }

    return Center(
      child: GestureDetector(
        onTap: _saving ? null : _showPhotoSheet,
        child: Stack(
          children: [
            Container(
              width: 112,
              height: 112,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: c.tint(Pillars.blue, 0.08),
                shape: BoxShape.circle,
                border: Border.all(color: c.border, width: 1.2),
              ),
              child: inner,
            ),
            Positioned(
              right: 0,
              bottom: 4,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.ink,
                  shape: BoxShape.circle,
                  // The page colour, so the badge looks cut out of it.
                  border: Border.all(color: c.background, width: 2.5),
                ),
                child: Icon(
                  Icons.photo_camera_rounded,
                  size: 16,
                  color: c.onInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _initialAvatar(String initial) {
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 38,
          fontWeight: FontWeight.w600,
          color: context.brand.blue,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final email = _client.auth.currentUser?.email;
    return Scaffold(
      appBar: AppBar(
        // iPhone, as a sheet: Cancel rather than a back arrow.
        leading: isEditorSheet(context) ? const BackChip() : null,
        leadingWidth: isEditorSheet(context) ? 96 : null,
        title: Text(l10n.profileEditTitle),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kReadableMaxWidth),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(28, 20, 28, 32),
                children: [
                  _avatar(),
                  const SizedBox(height: 10),
                  Center(
                    child: TextButton(
                      onPressed: _saving ? null : _showPhotoSheet,
                      child: Text(
                        _hasPhoto
                            ? l10n.profileChangePhoto
                            : l10n.profileAddPhoto,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  AuthTextField(
                    controller: _name,
                    label: l10n.profileYourName,
                    icon: Icons.person_outline_rounded,
                    textInputAction: TextInputAction.done,
                    validator: (value) =>
                        (value?.trim().isEmpty ?? true)
                            ? l10n.authNameRequired
                            : null,
                  ),
                  if (email != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 16),
                      decoration: BoxDecoration(
                        border: Border.all(color: c.border, width: 1.2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.mail_outline_rounded,
                              size: 21, color: c.textMuted),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: c.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        l10n.profileEmailFixed,
                        style:
                            TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  AuthSubmitButton(
                    label: l10n.profileSaveChanges,
                    loading: _saving,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the iPhone photo menu offers.
enum _PhotoChoice { library, camera, remove }
