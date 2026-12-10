import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fotosygps_flutter/models/gps_metadata.dart';
import 'package:fotosygps_flutter/models/photo_effect.dart';
import 'package:fotosygps_flutter/services/location_service.dart';
import 'package:fotosygps_flutter/services/photo_processor_service.dart';
import 'package:fotosygps_flutter/widgets/effect_selector_bar.dart';
import 'package:fotosygps_flutter/widgets/gps_status_pill.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

Uint8List _createSampleJpeg({int width = 64, int height = 48}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, 220, 120, 60);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 98));
}

void main() {
  const processor = PhotoProcessorService();

  group('PhotoProcessorService EXIF GPS & Effects', () {
    test('embeds and reads back EXIF 2.3 GPS metadata (South/West + positive altitude)', () {
      final source = _createSampleJpeg();
      final gps = GpsMetadata(
        latitude: -0.180653,
        longitude: -78.467834,
        altitude: 2850.5,
        accuracy: 4.2,
        timestampUtc: DateTime.utc(2026, 12, 9, 18, 30, 45),
      );

      final output = processor.processAndEmbedMetadataSync(
        sourceBytes: source,
        effect: PhotoEffect.sepia,
        gps: gps,
        note: 'Parque La Carolina',
        capturedAt: DateTime(2026, 12, 9, 13, 30, 45),
      );

      final parsed = processor.readMetadataFromBytes(output);

      expect(parsed.hasGps, isTrue);
      expect(parsed.gps!.latitude, closeTo(-0.180653, 0.00001));
      expect(parsed.gps!.longitude, closeTo(-78.467834, 0.00001));
      expect(parsed.gps!.latitudeRef, 'S');
      expect(parsed.gps!.longitudeRef, 'W');
      expect(parsed.gps!.altitude, closeTo(2850.5, 0.05));
      expect(parsed.gps!.accuracy, closeTo(4.2, 0.05));
      expect(parsed.gps!.timestampUtc, DateTime.utc(2026, 12, 9, 18, 30, 45));
      expect(parsed.effectId, 'sepia');
      expect(parsed.effectLabel, 'Sepia');
      expect(parsed.note, 'Parque La Carolina');
      expect(parsed.software, PhotoProcessorService.appSoftwareName);
      expect(parsed.dateTimeOriginal, '2026:12:09 13:30:45');
      expect(parsed.width, 64);
      expect(parsed.height, 48);
    });

    test('embeds and reads back EXIF 2.3 GPS metadata (North/East + below sea level)', () {
      final source = _createSampleJpeg();
      final gps = GpsMetadata(
        latitude: 35.676192,
        longitude: 139.650311,
        altitude: -12.4,
        timestampUtc: DateTime.utc(2026, 5, 1, 9, 15, 20),
      );

      final output = processor.processAndEmbedMetadataSync(
        sourceBytes: source,
        effect: PhotoEffect.vivid,
        gps: gps,
      );

      final parsed = processor.readMetadataFromBytes(output);

      expect(parsed.hasGps, isTrue);
      expect(parsed.gps!.latitude, closeTo(35.676192, 0.00001));
      expect(parsed.gps!.longitude, closeTo(139.650311, 0.00001));
      expect(parsed.gps!.latitudeRef, 'N');
      expect(parsed.gps!.longitudeRef, 'E');
      expect(parsed.gps!.altitude, closeTo(-12.4, 0.05));
      expect(parsed.effectLabel, 'Vívido');
    });

    test('applies all PhotoEffect filters cleanly and transforms pixels as expected', () {
      final source = _createSampleJpeg();

      for (final effect in PhotoEffect.values) {
        final processed = processor.processAndEmbedMetadataSync(
          sourceBytes: source,
          effect: effect,
        );
        final decoded = img.decodeJpg(processed);
        expect(decoded, isNotNull, reason: 'Failed decoding ${effect.id}');
        expect(decoded!.width, 64);
        expect(decoded.height, 48);
      }

      // Black & White check: center pixel should have nearly equal RGB channels.
      final bwBytes = processor.processAndEmbedMetadataSync(
        sourceBytes: source,
        effect: PhotoEffect.bw,
      );
      final bwImg = img.decodeJpg(bwBytes)!;
      final bwCenter = bwImg.getPixel(32, 24);
      expect((bwCenter.r - bwCenter.g).abs(), lessThanOrEqualTo(3));
      expect((bwCenter.g - bwCenter.b).abs(), lessThanOrEqualTo(3));

      // Invert check: original (220, 120, 60) -> approx (35, 135, 195).
      final invBytes = processor.processAndEmbedMetadataSync(
        sourceBytes: source,
        effect: PhotoEffect.invert,
      );
      final invImg = img.decodeJpg(invBytes)!;
      final invCenter = invImg.getPixel(32, 24);
      expect(invCenter.r, lessThan(60));
      expect(invCenter.b, greaterThan(170));

      // Vignette check on retro: corner should be noticeably darker than center.
      final retroBytes = processor.processAndEmbedMetadataSync(
        sourceBytes: source,
        effect: PhotoEffect.retro,
      );
      final retroImg = img.decodeJpg(retroBytes)!;
      final centerLuma = retroImg.getPixel(32, 24).r;
      final cornerLuma = retroImg.getPixel(0, 0).r;
      expect(cornerLuma, lessThan(centerLuma - 20));
    });
  });

  group('UI Widgets', () {
    testWidgets('EffectSelectorBar allows switching photo effects', (tester) async {
      PhotoEffect selected = PhotoEffect.original;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return EffectSelectorBar(
                  selected: selected,
                  onSelected: (e) => setState(() => selected = e),
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('Original'), findsOneWidget);
      expect(find.text('Sepia'), findsOneWidget);

      await tester.tap(find.text('Sepia'));
      await tester.pumpAndSettle();

      expect(selected, PhotoEffect.sepia);
    });

    testWidgets('GpsStatusPill displays coordinates when GPS lock is active', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GpsStatusPill(
              gps: const GpsMetadata(
                latitude: -0.180653,
                longitude: -78.467834,
                accuracy: 5,
              ),
              isLoading: false,
              status: LocationAccessStatus.granted,
              onTap: () {},
            ),
          ),
        ),
      );

      expect(find.text('-0.1807, -78.4678 (±5m)'), findsOneWidget);
    });
  });
}
