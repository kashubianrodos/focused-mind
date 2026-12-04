import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focused_mind/headband/models.dart';
import 'package:focused_mind/ui/contact_view.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

const report = ContactReport({
  Electrode.o1: ContactQuality.poor,
  Electrode.o2: ContactQuality.good,
  Electrode.t3: ContactQuality.fair,
  Electrode.t4: ContactQuality.good,
});

void main() {
  testWidgets('a Muse 2 report uses the Muse electrode names', (t) async {
    await t.pumpWidget(
      host(const ContactView(report: report, family: HeadbandFamily.muse2)),
    );
    expect(find.text('AF7 (left forehead): poor'), findsOneWidget);
    expect(find.text('AF8 (right forehead): good'), findsOneWidget);
    expect(find.text('TP9 (left ear): fair'), findsOneWidget);
    expect(find.text('TP10 (right ear): good'), findsOneWidget);
    expect(
      find.textContaining('Adjust the band so AF7 (left forehead)'),
      findsOneWidget,
    );
    expect(find.textContaining('O1'), findsNothing);
  });

  testWidgets('a BrainBit report keeps O1, O2, T3, T4', (t) async {
    await t.pumpWidget(
      host(const ContactView(report: report, family: HeadbandFamily.brainBit)),
    );
    expect(find.text('O1 (back left): poor'), findsOneWidget);
    expect(find.text('T4 (right temple): good'), findsOneWidget);
    expect(
      find.textContaining('Adjust the band so O1 (back left)'),
      findsOneWidget,
    );
  });
}
