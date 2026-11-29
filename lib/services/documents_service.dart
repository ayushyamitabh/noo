import 'package:flutter/services.dart';
import '../models/nextcloud_item.dart';
import '../providers/session_controller.dart';
import 'native_channel.dart';

/// Dart side of `NooDocumentsProvider.kt`, the Android Storage Access
/// Framework provider that lets another app open a Nextcloud file *and save
/// it back* (see that class's doc comment for the round-trip, and server.md's
/// "Editing in other apps" for the design and its known gaps).
///
/// Android only. On any other platform the channel has no native side, so
/// every call here quietly does nothing / reports "not handled" and callers
/// fall back to their old behaviour.
class DocumentsService {
  static const _channel = MethodChannel('dev.ayushya.noo/documents');

  /// Gives the native provider the active account's credentials. It has to
  /// hold its own copy: another app can wake the provider with no Flutter
  /// engine running, so it can't ask Dart per request (the same reason
  /// sync/upload/download hand credentials across natively).
  ///
  /// Call after every verified login/account switch. Failure is swallowed -
  /// the only consequence is that the account isn't offered to other apps.
  static Future<void> register(SessionController session) async {
    final accountId = session.activeAccountId;
    if (accountId == null) return;
    try {
      await invokeIfAvailable(_channel, 'register', {
        'accountId': accountId,
        ...baseChannelArgs(session),
      });
    } catch (_) {
      // Not signed in yet / native refused: nothing to do.
    }
  }

  /// Stops offering [accountId] to other apps and drops its stored
  /// credentials (logout, account removal).
  static Future<void> unregister(String accountId) async {
    try {
      await invokeIfAvailable(_channel, 'unregister', {
        'accountId': accountId,
      });
    } catch (_) {}
  }

  /// Opens [item] in another app with read+write access, so the app can save
  /// edits straight back to Nextcloud. Returns false when that isn't
  /// possible (not Android, no account, no app handles the type) - the
  /// caller should then fall back to opening a read-only downloaded copy.
  static Future<bool> openForEditing(
    SessionController session,
    NextcloudItem item,
  ) async {
    final accountId = session.activeAccountId;
    if (accountId == null) return false;
    try {
      // Credentials first: the provider reads them from native storage, and
      // this makes sure they're there even if the login-time call raced.
      await register(session);
      final handled = await _channel.invokeMethod<Object?>('openForEditing', {
        'accountId': accountId,
        'path': item.path,
        'mimeType': item.mimeType ?? '*/*',
      });
      // A handled call returns null (void); only errors/missing plugin mean no.
      return handled == null;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
