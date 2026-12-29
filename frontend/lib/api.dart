import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class StoreApi {
  StoreApi(String baseUrl, {http.Client? client})
    : _baseUri = Uri.parse(baseUrl),
      _client = client ?? http.Client();

  final Uri _baseUri;
  final http.Client _client;

  Future<List<Product>> getProducts() async {
    final data = await _request('GET', '/product-service/api/products');
    if (data is! List) {
      throw const FormatException('La réponse du catalogue est invalide.');
    }
    return data
        .whereType<Map<String, dynamic>>()
        .map(Product.fromJson)
        .toList();
  }

  Future<Customer> login(String username, String password) async {
    final data = await _request(
      'POST',
      '/user-service/api/auth/login',
      body: {'username': username, 'password': password},
    );
    return Customer.fromJson(_asObject(data));
  }

  Future<Customer> register({
    required String username,
    required String password,
    required String email,
    required String firstName,
    required String lastName,
  }) async {
    final data = await _request(
      'POST',
      '/user-service/api/auth/register',
      body: {
        'username': username,
        'password': password,
        'email': email,
        'firstName': firstName,
        'lastName': lastName,
      },
    );
    return Customer.fromJson(_asObject(data));
  }

  Future<List<CustomerOrder>> getOrders(int userId, String token) async {
    final data = await _request(
      'GET',
      '/order-service/api/orders/user/$userId',
      token: token,
    );
    if (data is! List) {
      throw const FormatException('La réponse des commandes est invalide.');
    }
    return data
        .whereType<Map<String, dynamic>>()
        .map(CustomerOrder.fromJson)
        .toList();
  }

  Future<CustomerOrder> createOrder({
    required int userId,
    required List<Map<String, int>> items,
    required String idempotencyKey,
    required String token,
  }) async {
    final data = await _request(
      'POST',
      '/order-service/api/orders',
      token: token,
      headers: {'Idempotency-Key': idempotencyKey},
      body: {'userId': userId, 'orderItems': items},
    );
    return CustomerOrder.fromJson(_asObject(data));
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String> headers = const {},
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final requestHeaders = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      ...headers,
    };

    try {
      final uri = _baseUri.resolve(path);
      late final http.Response response;
      final encodedBody = body == null ? null : jsonEncode(body);
      switch (method) {
        case 'GET':
          response = await _client
              .get(uri, headers: requestHeaders)
              .timeout(const Duration(seconds: 20));
          break;
        case 'POST':
          response = await _client
              .post(uri, headers: requestHeaders, body: encodedBody)
              .timeout(const Duration(seconds: 20));
          break;
        default:
          throw ArgumentError.value(method, 'method', 'Méthode non gérée');
      }

      final data = response.body.isEmpty ? null : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(_errorMessage(data, response.statusCode));
      }
      return data;
    } on ApiException {
      rethrow;
    } on http.ClientException {
      throw ApiException(
        'La requête a échoué. Vérifiez l’adresse de la Gateway et sa configuration réseau.',
      );
    } on TimeoutException {
      throw const ApiException(
        'Le serveur met trop de temps à répondre. Réessayez dans quelques instants.',
      );
    } on FormatException {
      throw const ApiException('Le serveur a renvoyé une réponse illisible.');
    }
  }

  Map<String, dynamic> _asObject(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    throw const FormatException('La réponse du serveur est invalide.');
  }

  String _errorMessage(dynamic data, int statusCode) {
    if (data is Map<String, dynamic>) {
      final message = data['message'] ?? data['error'] ?? data['detail'];
      if (message != null && message.toString().isNotEmpty) {
        return message.toString();
      }
    }
    if (data is String && data.isNotEmpty) return data;
    return 'La requête a échoué (HTTP $statusCode).';
  }

  void close() => _client.close();
}
