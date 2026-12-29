import 'dart:convert';

import 'package:ecommerce_frontend/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('StoreApi', () {
    test('loads products from the product-service gateway route', () async {
      Uri? requestedUri;
      final api = StoreApi(
        'http://localhost:8080',
        client: MockClient((request) async {
          requestedUri = request.url;
          return http.Response(
            jsonEncode([
              {
                'id': 7,
                'name': 'Lampe',
                'description': 'Verre soufflé',
                'price': 49.9,
                'stock': 3,
                'category': 'Maison',
                'imageUrl': 'https://example.test/lampe.jpg',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(api.close);

      final products = await api.getProducts();

      expect(requestedUri!.path, '/product-service/api/products');
      expect(products.single.name, 'Lampe');
      expect(products.single.price, 49.9);
      expect(products.single.stock, 3);
      expect(products.single.imageUrl, 'https://example.test/lampe.jpg');
    });

    test('sends the order payload, JWT and idempotency header', () async {
      http.Request? sentRequest;
      final api = StoreApi(
        'http://localhost:8080',
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            jsonEncode({
              'id': 14,
              'userId': 4,
              'orderNumber': 'ORD-14',
              'status': 'PENDING',
              'totalAmount': 99.8,
              'orderItems': [],
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(api.close);

      final order = await api.createOrder(
        userId: 4,
        items: [
          {'productId': 7, 'quantity': 2},
        ],
        idempotencyKey: 'one-request-only',
        token: 'jwt-token',
      );
      final payload = jsonDecode(sentRequest!.body) as Map<String, dynamic>;

      expect(sentRequest!.url.path, '/order-service/api/orders');
      expect(sentRequest!.headers['Idempotency-Key'], 'one-request-only');
      expect(sentRequest!.headers['Authorization'], 'Bearer jwt-token');
      expect(payload['userId'], 4);
      expect(order.orderNumber, 'ORD-14');
    });

    test('surfaces the API error message', () async {
      final api = StoreApi(
        'http://localhost:8080',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'message': 'Identifiants invalides'}),
            401,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      addTearDown(api.close);

      await expectLater(
        api.login('demo', 'bad-password'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'Identifiants invalides',
          ),
        ),
      );
    });
  });
}
