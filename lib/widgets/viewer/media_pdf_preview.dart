import 'dart:io';
import 'dart:typed_data';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import '../../models/nextcloud_item.dart';
import '../../providers/session_controller.dart';
import '../../theme/design_tokens.dart';
import '../noo/core/noo_button.dart';
import '../noo/overlays/noo_dialog.dart';
import '../noo/overlays/noo_text_field.dart';

/// Pinch-zoomable PDF page viewer for [FileViewerScreen]'s static (non-
/// swipeable) preview path, rendered by PDFium (`pdfrx`).
///
/// Password-protected PDFs ask for the password in a dialog (wrong ones ask
/// again). One that only has an owner password - restrictions on printing or
/// copying, but free to open - needs no prompt and just opens. Cancelling the
/// prompt leaves a "password protected" notice with a button to ask again.
class MediaPdfPreview extends StatefulWidget {
  final NextcloudItem item;
  final SessionController session;

  /// When set, read bytes from the local path it resolves to instead of
  /// fetching from the server - see
  /// `FileViewerScreen.localPathResolver`'s doc comment.
  final Future<String?> Function(NextcloudItem item)? localPathResolver;

  /// Height the overlaid top bar covers. Only a document taller than the
  /// screen uses it - as leading space that scrolls away with the first
  /// page - so the bar never leaves a fixed, unusable band once it's
  /// dismissed. A document that fits is centered in the full screen instead.
  final double topInset;

  const MediaPdfPreview({
    super.key,
    this.topInset = 0,
    required this.item,
    required this.session,
    this.localPathResolver,
  });

  @override
  State<MediaPdfPreview> createState() => _MediaPdfPreviewState();
}

class _MediaPdfPreviewState extends State<MediaPdfPreview> {
  Uint8List? _bytes;
  String? _error;

  /// Bumped to open the document afresh (after a cancelled password prompt):
  /// pdfrx keys its loaded document on `sourceName`, so a new name is what
  /// makes it ask again instead of replaying the cached failure.
  int _opens = 0;

  /// Password prompts shown for the current open - the second and later ones
  /// mean the previous guess was wrong.
  int _prompts = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Uint8List bytes;
      if (widget.localPathResolver != null) {
        final localPath = await widget.localPathResolver!(widget.item);
        if (localPath == null) {
          if (mounted) {
            setState(() => _error = 'No longer available offline');
          }
          return;
        }
        bytes = await File(localPath).readAsBytes();
      } else {
        bytes = Uint8List.fromList(
          await widget.session.service!.fetchBytes(widget.item.path),
        );
      }
      if (mounted) setState(() => _bytes = bytes);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// pdfrx calls this when the document needs a password, again after a wrong
  /// one, until it returns null (cancelled) or the password works.
  Future<String?> _askPassword() async {
    if (!mounted) return null;
    final wrong = _prompts++ > 0;
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PasswordDialog(wrongPassword: wrong),
    );
  }

  void _askAgain() => setState(() {
    _opens++;
    _prompts = 0;
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    if (_error != null) {
      return Center(
        child: Text(
          'Could not load PDF: $_error',
          style: TextStyle(color: colors.fg2),
        ),
      );
    }
    final bytes = _bytes;
    if (bytes == null) {
      return Center(child: CircularProgressIndicator(color: colors.accent));
    }

    // The page fills the whole screen (behind the overlaid bars) rather than
    // the area below the top bar, so it can be panned across the full screen
    // once zoomed. The overlaid top bar's height is added as leading space
    // *inside* the document instead (see [_InsetPagesLayout]), so it scrolls
    // away with the first page rather than leaving a fixed band.
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return PdfViewer.data(
      bytes,
      sourceName: '${widget.item.path}#$_opens',
      passwordProvider: _askPassword,
      params: PdfViewerParams(
        backgroundColor: colors.bg,
        pageDropShadow: null,
        layoutStrategy: _InsetPagesLayout(
          top: widget.topInset,
          bottom: bottomInset,
        ),
        loadingBannerBuilder: (context, downloaded, total) =>
            Center(child: CircularProgressIndicator(color: colors.accent)),
        errorBannerBuilder: (context, error, stackTrace, documentRef) {
          if (error is PdfPasswordException) {
            return _PasswordRequired(onEnter: _askAgain);
          }
          return Center(
            child: Text(
              'Could not load PDF: $error',
              style: TextStyle(color: colors.fg2),
            ),
          );
        },
      ),
    );
  }
}

/// Pages laid out as a vertical column that fills the screen width, with
/// [top] and [bottom] of empty space added inside the document. Keeping the
/// space in the document (not as padding around the viewer) means it scrolls
/// with the pages and the viewport stays full-screen. A document that still
/// fits on screen is centred by the viewer as usual.
@immutable
class _InsetPagesLayout extends PdfPageLayoutStrategy {
  const _InsetPagesLayout({required this.top, required this.bottom});

  final double top;
  final double bottom;

  static const _pages = SequentialPagesLayout(
    fitMode: PdfFitMode.fill,
    margin: 10,
    spacing: 10,
  );

  @override
  PdfPageLayout resolve(PdfPageLayoutContext context) {
    final layout = _pages.resolve(context);
    return PdfPageLayout(
      pageLayouts: [
        for (final r in layout.pageLayouts) r.shift(Offset(0, top)),
      ],
      documentSize: Size(
        layout.documentSize.width,
        layout.documentSize.height + top + bottom,
      ),
      margin: layout.margin,
      fitMode: layout.fitMode,
      primaryAxis: layout.primaryAxis,
      spreads: layout.spreads,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _InsetPagesLayout && other.top == top && other.bottom == bottom;

  @override
  int get hashCode => Object.hash(top, bottom);
}

/// Shown when the password prompt was cancelled: the PDF can't be shown, but
/// the reader can ask again.
class _PasswordRequired extends StatelessWidget {
  final VoidCallback onEnter;
  const _PasswordRequired({required this.onEnter});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(NooSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.lock, size: 40, color: colors.fg3),
            const SizedBox(height: NooSpace.md),
            Text(
              'This PDF is password protected',
              style: NooText.title.copyWith(color: colors.fg1),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: NooSpace.lg),
            NooButton(
              variant: NooButtonVariant.primary,
              onTap: onEnter,
              child: const Text('Enter password'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  final bool wrongPassword;
  const _PasswordDialog({required this.wrongPassword});

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _controller.text);

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return NooDialog(
      title: 'Password required',
      subtitle: 'This PDF is password protected.',
      onClose: () => Navigator.pop(context),
      children: [
        NooTextField(
          controller: _controller,
          placeholder: 'Password',
          autofocus: true,
          obscureText: true,
          onSurface: false,
          onSubmitted: (_) => _submit(),
        ),
        if (widget.wrongPassword)
          Text(
            'That password is incorrect. Try again.',
            style: TextStyle(color: colors.danger),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 10,
          children: [
            NooButton(
              variant: NooButtonVariant.secondary,
              onTap: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            NooButton(
              variant: NooButtonVariant.primary,
              onTap: _submit,
              child: const Text('Open'),
            ),
          ],
        ),
      ],
    );
  }
}
