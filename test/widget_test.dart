import 'package:flutter_test/flutter_test.dart';
import 'package:laplink/app.dart';

void main() {
  testWidgets('dashboard shows no fake statistics before a laptop is connected', (tester) async {
    await tester.pumpWidget(const LaplinkApp());
    expect(find.text('LAPLINK'), findsOneWidget);
    // Live values are placeholders until the agent delivers real data.
    expect(find.text('—'), findsWidgets);
    expect(find.textContaining('%'), findsNothing);
  });
}
