class Product {
  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.stock,
    required this.category,
    this.imageUrl,
  });

  final int? id;
  final String name;
  final String description;
  final double price;
  final int stock;
  final String category;
  final String? imageUrl;

  factory Product.fromJson(Map<String, dynamic> json) {
    final rawPrice = json['price'];
    return Product(
      id: _asInt(json['id']),
      name: json['name']?.toString() ?? 'Produit sans nom',
      description: json['description']?.toString() ?? '',
      price: rawPrice is num
          ? rawPrice.toDouble()
          : double.tryParse(rawPrice?.toString() ?? '') ?? 0,
      stock: _asInt(json['stock']) ?? 0,
      category: json['category']?.toString().trim().isNotEmpty == true
          ? json['category'].toString()
          : 'Autres',
      imageUrl: json['imageUrl']?.toString(),
    );
  }
}

class Customer {
  const Customer({
    required this.id,
    required this.username,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.token,
  });

  final int id;
  final String username;
  final String email;
  final String firstName;
  final String lastName;
  final String token;

  String get fullName => '$firstName $lastName'.trim();

  factory Customer.fromJson(Map<String, dynamic> json) {
    final id = _asInt(json['id']);
    if (id == null) {
      throw const FormatException(
        'La réponse de connexion ne contient pas d’identifiant.',
      );
    }

    return Customer(
      id: id,
      username: json['username']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      firstName: json['firstName']?.toString() ?? '',
      lastName: json['lastName']?.toString() ?? '',
      token: json['token']?.toString() ?? '',
    );
  }
}

class OrderItem {
  const OrderItem({
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
  });

  final String productName;
  final int quantity;
  final double unitPrice;
  final double totalPrice;

  factory OrderItem.fromJson(Map<String, dynamic> json) => OrderItem(
    productName: json['productName']?.toString() ?? 'Article',
    quantity: _asInt(json['quantity']) ?? 0,
    unitPrice: _asDouble(json['unitPrice']),
    totalPrice: _asDouble(json['totalPrice']),
  );
}

class CustomerOrder {
  const CustomerOrder({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.totalAmount,
    required this.createdAt,
    required this.items,
  });

  final int id;
  final String orderNumber;
  final String status;
  final double totalAmount;
  final DateTime? createdAt;
  final List<OrderItem> items;

  factory CustomerOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = json['orderItems'];
    return CustomerOrder(
      id: _asInt(json['id']) ?? 0,
      orderNumber: json['orderNumber']?.toString() ?? '',
      status: json['status']?.toString() ?? 'PENDING',
      totalAmount: _asDouble(json['totalAmount']),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(OrderItem.fromJson)
                .toList()
          : const [],
    );
  }
}

int? _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

double _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}
