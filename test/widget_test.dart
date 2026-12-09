import 'package:classmark/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('home screen shows Classes', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: ClassMarkApp()),
    );
    await tester.pump();

    expect(find.text('Classes'), findsWidgets);
  });
}
