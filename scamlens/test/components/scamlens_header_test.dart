import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamlens/components/scamlens_header.dart';

void main() {
  testWidgets('shows the official square logo and Sprint 3 version', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ScamLensHeader(showProtectedBadge: false)),
      ),
    );

    final logo = tester.widget<Image>(find.byType(Image));
    final asset = logo.image as AssetImage;
    expect(asset.assetName, 'assets/icons/app_icon_trimmed.png');
    expect(logo.fit, BoxFit.contain);
    expect(tester.getSize(find.byType(Image)), const Size(44, 44));
    expect(find.text('ScamLens'), findsOneWidget);
    expect(find.text('v3.0.0 • Anti-phishing shield'), findsOneWidget);
    expect(find.text('PROTECTED'), findsNothing);

    final imageSize = await tester.runAsync(() async {
      final bytes = await rootBundle.load(asset.assetName);
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      final size = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      codec.dispose();
      return size;
    });
    expect(imageSize, isNotNull);
    expect(imageSize!.width, imageSize.height);
  });
}
