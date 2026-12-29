import 'package:ecommerce_frontend/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats displayed prices in dirhams', () {
    expect(formatPrice(89.9), '89,90 DH');
  });

  testWidgets('shows authentication before the storefront', (tester) async {
    await tester.pumpWidget(const EcommerceApp());

    expect(find.text('atelier'), findsOneWidget);
    expect(find.text('Ravi de vous revoir'), findsOneWidget);
    expect(find.text('Nom d’utilisateur'), findsOneWidget);
    expect(find.text('Les essentiels\nbien choisis.'), findsNothing);
  });

  testWidgets('offers registration from the first authentication screen', (
    tester,
  ) async {
    await tester.pumpWidget(const EcommerceApp());
    await tester.tap(find.text('Nouveau ici ? Créer un compte'));
    await tester.pumpAndSettle();

    expect(find.text('Créer un compte'), findsOneWidget);
    expect(find.text('Prénom'), findsOneWidget);
    expect(find.text('Adresse e-mail'), findsOneWidget);
  });
}
