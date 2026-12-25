import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noo/models/nextcloud_item.dart';
import 'package:noo/providers/session_controller.dart';
import 'package:noo/services/nextcloud_service.dart';
import 'package:noo/widgets/viewer/media_pdf_preview.dart';
import 'package:noo/widgets/noo/overlays/noo_text_field.dart';
import 'package:pdfrx/pdfrx.dart';

import '../noo/noo_test_utils.dart';

/// Serves one fixture file as the "server" copy of the PDF.
class _Service extends NextcloudService {
  _Service(this.file) : super(serverUrl: '', username: '', password: '');
  final String file;

  @override
  Future<List<int>> fetchBytes(String itemPath) async =>
      File('test/fixtures/$file').readAsBytesSync();
}

class _Session extends ChangeNotifier implements SessionController {
  _Session(this.service);
  @override
  final NextcloudService service;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// `locked.pdf` has the user password `secret`; `owner_only.pdf` has only an
/// owner password (opens freely); `plain.pdf` is unencrypted.
void main() {
  setUpNooTests();

  setUp(() {
    // pdfrx asks for the temp directory while it initializes.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => Directory.systemTemp.path,
        );
  });

  Future<void> mount(WidgetTester tester, String fixture) async {
    final session = _Session(_Service(fixture));
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: nooTheme(Brightness.light),
        home: Scaffold(
          body: MediaPdfPreview(
            topInset: 80,
            session: session,
            item: NextcloudItem(
              id: '1',
              name: fixture,
              path: '/$fixture',
              type: NextcloudItemType.document,
              size: 1,
              lastModified: DateTime(2026),
            ),
          ),
        ),
      ),
    );
  }

  /// PDFium runs off the UI isolate, so real time has to pass between pumps.
  Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'timed out waiting');
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }

  Finder passwordField() => find.byType(NooTextField);

  testWidgets('an ordinary PDF opens with no prompt', (tester) async {
    await mount(tester, 'plain.pdf');
    await pumpUntil(tester, () => tester.any(find.byType(PdfViewer)));
    expect(find.text('Password required'), findsNothing);
    expect(find.textContaining('Could not load PDF'), findsNothing);
    await finish(tester);
  });

  testWidgets('a PDF with only an owner password opens with no prompt', (
    tester,
  ) async {
    await mount(tester, 'owner_only.pdf');
    await pumpUntil(tester, () => tester.any(find.byType(PdfViewer)));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Password required'), findsNothing);
    expect(find.text('This PDF is password protected'), findsNothing);
    await finish(tester);
  });

  testWidgets('a locked PDF asks for the password, and opens with it', (
    tester,
  ) async {
    await mount(tester, 'locked.pdf');
    await pumpUntil(tester, () => tester.any(passwordField()));
    expect(find.text('Password required'), findsOneWidget);
    expect(find.text('That password is incorrect. Try again.'), findsNothing);

    await tester.enterText(passwordField(), 'secret');
    await tester.tap(find.text('Open'));
    await pumpUntil(tester, () => !tester.any(passwordField()));
    // Settled on the document, not a prompt or a "can't open" notice.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('This PDF is password protected'), findsNothing);
    expect(find.textContaining('Could not load PDF'), findsNothing);
    expect(find.byType(PdfViewer), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a wrong password asks again and says so', (tester) async {
    await mount(tester, 'locked.pdf');
    await pumpUntil(tester, () => tester.any(passwordField()));

    await tester.enterText(passwordField(), 'nope');
    await tester.tap(find.text('Open'));
    await pumpUntil(
      tester,
      () => tester.any(find.text('That password is incorrect. Try again.')),
    );
    expect(passwordField(), findsOneWidget);

    await tester.enterText(passwordField(), 'secret');
    await tester.tap(find.text('Open'));
    await pumpUntil(tester, () => !tester.any(passwordField()));
    expect(find.textContaining('Could not load PDF'), findsNothing);
    await finish(tester);
  });

  testWidgets('cancelling leaves a notice that can ask again', (tester) async {
    await mount(tester, 'locked.pdf');
    await pumpUntil(tester, () => tester.any(passwordField()));

    await tester.tap(find.text('Cancel'));
    await pumpUntil(
      tester,
      () => tester.any(find.text('This PDF is password protected')),
    );
    expect(find.text('Enter password'), findsOneWidget);

    await tester.tap(find.text('Enter password'));
    await pumpUntil(tester, () => tester.any(passwordField()));
    expect(find.text('Password required'), findsOneWidget);
    // A fresh attempt, so no "incorrect" message carried over.
    expect(find.text('That password is incorrect. Try again.'), findsNothing);

    await tester.enterText(passwordField(), 'secret');
    await tester.tap(find.text('Open'));
    await pumpUntil(tester, () => !tester.any(passwordField()));
    expect(find.text('This PDF is password protected'), findsNothing);
    await finish(tester);
  });
}
