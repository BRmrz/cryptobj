import 'package:cryptobj/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Cryptobj inicia', (tester) async {
    await tester.pumpWidget(const CryptobjApp());
    expect(find.text('Cryptobj'), findsOneWidget);
  });
}