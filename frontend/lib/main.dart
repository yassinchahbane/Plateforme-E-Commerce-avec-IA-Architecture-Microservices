import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'models.dart';

const _ink = Color(0xFF173B34);
const _accent = Color(0xFFD66A4B);
const _paper = Color(0xFFF7F5F0);
const _muted = Color(0xFF777970);
const _apiUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8080',
);

void main() {
  runApp(const EcommerceApp());
}

class EcommerceApp extends StatefulWidget {
  const EcommerceApp({super.key});

  @override
  State<EcommerceApp> createState() => _EcommerceAppState();
}

class _EcommerceAppState extends State<EcommerceApp> {
  late final StoreApi _api = StoreApi(_apiUrl);
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _searchController = TextEditingController();
  final Map<int, CartLine> _cart = {};

  List<Product> _products = [];
  List<CustomerOrder> _orders = [];
  Customer? _customer;
  String? _productsError;
  String? _ordersError;
  String _selectedCategory = 'Tout';
  int _selectedPage = 0;
  bool _loadingProducts = true;
  bool _loadingOrders = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _api.close();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    setState(() {
      _loadingProducts = true;
      _productsError = null;
    });
    try {
      final products = await _api.getProducts();
      if (!mounted) return;
      setState(() {
        _products = products;
        _loadingProducts = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _productsError = error.toString();
        _loadingProducts = false;
      });
    }
  }

  Future<void> _loadOrders() async {
    final customer = _customer;
    if (customer == null) return;
    setState(() {
      _loadingOrders = true;
      _ordersError = null;
    });
    try {
      final orders = await _api.getOrders(customer.id, customer.token);
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _loadingOrders = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _ordersError = error.toString();
        _loadingOrders = false;
      });
    }
  }

  Future<Customer?> _openAuthentication() async {
    final customer = await showDialog<Customer>(
      context: _navigatorKey.currentContext!,
      builder: (context) => _AuthenticationForm(api: _api),
    );
    if (customer != null && mounted) {
      setState(() {
        _customer = customer;
        _orders = [];
        _ordersError = null;
      });
      _loadOrders();
    }
    return customer;
  }

  void _onAuthenticated(Customer customer) {
    setState(() {
      _customer = customer;
      _orders = [];
      _ordersError = null;
    });
    _loadProducts();
    _loadOrders();
  }

  void _openAccount() {
    final customer = _customer;
    if (customer == null) {
      _openAuthentication();
      return;
    }
    showDialog<void>(
      context: _navigatorKey.currentContext!,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        icon: const CircleAvatar(
          radius: 28,
          backgroundColor: Color(0xFFE9EFEA),
          child: Icon(Icons.person_outline_rounded, color: _ink, size: 29),
        ),
        title: Text(
          customer.fullName.isEmpty ? customer.username : customer.fullName,
          textAlign: TextAlign.center,
        ),
        content: Text(customer.email, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          FilledButton.tonal(
            onPressed: () {
              Navigator.pop(context);
              setState(() {
                _customer = null;
                _orders = [];
                _ordersError = null;
                _selectedPage = 0;
              });
            },
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
  }

  void _addToCart(Product product) {
    if (product.id == null || product.stock <= 0) return;
    final existing = _cart[product.id];
    if (existing != null && existing.quantity >= product.stock) {
      _showMessage('Vous avez atteint le stock disponible.');
      return;
    }
    setState(() {
      _cart[product.id!] = CartLine(product, (existing?.quantity ?? 0) + 1);
    });
    _showMessage('${product.name} ajouté au panier');
  }

  void _changeQuantity(int productId, int delta) {
    final line = _cart[productId];
    if (line == null) return;
    final quantity = line.quantity + delta;
    setState(() {
      if (quantity <= 0) {
        _cart.remove(productId);
      } else {
        _cart[productId] = CartLine(line.product, quantity);
      }
    });
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) return;
    final customer = _customer ?? await _openAuthentication();
    if (customer == null || !mounted) return;

    final key = List<int>.generate(
      16,
      (_) => Random.secure().nextInt(256),
    ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    try {
      final order = await _api.createOrder(
        userId: customer.id,
        items: _cart.entries
            .map(
              (entry) => {
                'productId': entry.key,
                'quantity': entry.value.quantity,
              },
            )
            .toList(),
        idempotencyKey: key,
        token: customer.token,
      );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _selectedPage = 3;
        _orders = [order, ..._orders];
      });
      _loadOrders();
      _showMessage('Commande ${order.orderNumber} validée');
    } on Exception catch (error) {
      _showMessage(error.toString());
    }
  }

  void _showMessage(String message) {
    _messengerKey.currentState!
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  List<Product> get _filteredProducts {
    final normalizedQuery = _query.trim().toLowerCase();
    return _products.where((product) {
      final categoryMatches =
          _selectedCategory == 'Tout' || product.category == _selectedCategory;
      final queryMatches =
          normalizedQuery.isEmpty ||
          product.name.toLowerCase().contains(normalizedQuery) ||
          product.description.toLowerCase().contains(normalizedQuery) ||
          product.category.toLowerCase().contains(normalizedQuery);
      return categoryMatches && queryMatches;
    }).toList();
  }

  Set<String> get _categories =>
      _products.map((product) => product.category).toSet();

  int get _cartCount =>
      _cart.values.fold(0, (total, line) => total + line.quantity);

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _ink,
      brightness: Brightness.light,
    ).copyWith(primary: _ink, secondary: _accent, surface: Colors.white);

    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      title: 'Atelier — La boutique',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: _paper,
        appBarTheme: const AppBarTheme(
          backgroundColor: _paper,
          foregroundColor: _ink,
          surfaceTintColor: Colors.transparent,
        ),
        textTheme: Theme.of(context).textTheme
            .apply(bodyColor: _ink, displayColor: _ink),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 16,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0xFFEAE8E0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: _ink, width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _ink,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
        ),
      ),
      home: _customer == null ? _buildAuthenticationPage() : _buildShell(),
    );
  }

  Widget _buildAuthenticationPage() {
    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 490),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: _ink,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.spa_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 11),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'atelier',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                            ),
                          ),
                          Text(
                            'LA BOUTIQUE DU QUOTIDIEN',
                            style: TextStyle(
                              fontSize: 8,
                              letterSpacing: 1.1,
                              color: _muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 17),
                  const Text(
                    'Les essentiels bien choisis.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 14),
                  ),
                  const SizedBox(height: 18),
                  _AuthenticationForm(
                    api: _api,
                    embedded: true,
                    onAuthenticated: _onAuthenticated,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShell() {
    final pages = [
      _buildCatalog(showHero: true),
      _buildCatalog(showHero: false),
      _buildCart(),
      _buildOrders(),
    ];

    return Scaffold(
      appBar: _buildAppBar(),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 900) {
            return Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedPage,
                  onDestinationSelected: (index) =>
                      setState(() => _selectedPage = index),
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: _paper,
                  indicatorColor: const Color(0xFFE1E9E3),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: Text('Accueil'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: Text('Catalogue'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.shopping_bag_outlined),
                      selectedIcon: Icon(Icons.shopping_bag_rounded),
                      label: Text('Panier'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.receipt_long_outlined),
                      selectedIcon: Icon(Icons.receipt_long_rounded),
                      label: Text('Commandes'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1, color: Color(0xFFEAE8E0)),
                Expanded(
                  child: IndexedStack(index: _selectedPage, children: pages),
                ),
              ],
            );
          }
          return IndexedStack(index: _selectedPage, children: pages);
        },
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width < 900
          ? NavigationBar(
              selectedIndex: _selectedPage,
              onDestinationSelected: (index) =>
                  setState(() => _selectedPage = index),
              backgroundColor: Colors.white,
              indicatorColor: const Color(0xFFE1E9E3),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Accueil',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.grid_view_outlined),
                  selectedIcon: Icon(Icons.grid_view_rounded),
                  label: 'Catalogue',
                ),
                NavigationDestination(
                  icon: _BadgeIcon(
                    icon: Icons.shopping_bag_outlined,
                    count: _cartCount,
                  ),
                  selectedIcon: _BadgeIcon(
                    icon: Icons.shopping_bag_rounded,
                    count: _cartCount,
                  ),
                  label: 'Panier',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long_rounded),
                  label: 'Commandes',
                ),
              ],
            )
          : null,
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      toolbarHeight: 76,
      titleSpacing: 22,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _ink,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.spa_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 11),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'atelier',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  height: 1,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'LA BOUTIQUE DU QUOTIDIEN',
                style: TextStyle(
                  fontSize: 8,
                  letterSpacing: 1.1,
                  color: _muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        if (MediaQuery.sizeOf(context).width >= 680)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                'De beaux objets, pour longtemps.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: _muted),
              ),
            ),
          ),
        IconButton(
          tooltip: 'Mon compte',
          onPressed: _openAccount,
          icon: CircleAvatar(
            radius: 17,
            backgroundColor: const Color(0xFFE6ECE7),
            child: Icon(
              _customer == null
                  ? Icons.person_outline_rounded
                  : Icons.person_rounded,
              size: 19,
              color: _ink,
            ),
          ),
        ),
        const SizedBox(width: 14),
      ],
    );
  }

  Widget _buildCatalog({required bool showHero}) {
    final products = _filteredProducts;
    return SingleChildScrollView(
      key: PageStorageKey<String>(showHero ? 'home' : 'catalog'),
      padding: EdgeInsets.fromLTRB(
        24,
        18,
        24,
        MediaQuery.sizeOf(context).width < 600 ? 30 : 48,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showHero) ...[
                _buildHero(),
                const SizedBox(height: 32),
              ] else ...[
                const Text(
                  'La sélection',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.5,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'De belles trouvailles pour votre quotidien.',
                  style: TextStyle(color: _muted, fontSize: 15),
                ),
                const SizedBox(height: 24),
              ],
              _buildSearchField(),
              const SizedBox(height: 18),
              _buildCategoryFilters(),
              const SizedBox(height: 28),
              Row(
                children: [
                  Text(
                    showHero ? 'Nos coups de cœur' : 'Tous les produits',
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(width: 9),
                  if (!_loadingProducts)
                    Text(
                      '${products.length}',
                      style: const TextStyle(color: _muted, fontSize: 14),
                    ),
                  const Spacer(),
                  if (showHero)
                    TextButton.icon(
                      onPressed: () => setState(() => _selectedPage = 1),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                      label: const Text('Tout voir'),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _buildProductGrid(products),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 600 ? 24 : 44,
        vertical: MediaQuery.sizeOf(context).width < 600 ? 28 : 38,
      ),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(28),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 590;
          final message = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Text(
                  'SÉLECTIONNÉ AVEC SOIN',
                  style: TextStyle(
                    color: Color(0xFFD8E1D8),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                    fontSize: 9,
                  ),
                ),
              ),
              const SizedBox(height: 19),
              Text(
                'Les essentiels\nbien choisis.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 35 : 47,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.7,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 13),
              const Text(
                'Des objets qui rendent chaque jour\nun peu plus beau.',
                style: TextStyle(
                  color: Color(0xFFC9D2CA),
                  height: 1.5,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: () => setState(() => _selectedPage = 1),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE9EEE8),
                  foregroundColor: _ink,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 13,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Explorer la sélection'),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded, size: 17),
                  ],
                ),
              ),
            ],
          );
          final illustration = Container(
            width: compact ? 100 : 185,
            height: compact ? 100 : 185,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF34544A),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.1),
                width: 1,
              ),
            ),
            child: Icon(
              Icons.local_florist_rounded,
              size: compact ? 54 : 94,
              color: const Color(0xFFD8B878),
            ),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [message, const SizedBox(height: 20), illustration],
            );
          }
          return Row(
            children: [
              Expanded(child: message),
              const SizedBox(width: 22),
              illustration,
              const SizedBox(width: 18),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: (value) => setState(() => _query = value),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Chercher un produit, une envie…',
        prefixIcon: const Icon(Icons.search_rounded, color: _muted),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Effacer la recherche',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
                icon: const Icon(Icons.close_rounded),
              ),
      ),
    );
  }

  Widget _buildCategoryFilters() {
    final categories = ['Tout', ..._categories.toList()..sort()];
    return SizedBox(
      height: 39,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final selected = category == _selectedCategory;
          return ChoiceChip(
            label: Text(category),
            selected: selected,
            onSelected: (_) => setState(() => _selectedCategory = category),
            showCheckmark: false,
            backgroundColor: Colors.white,
            selectedColor: _ink,
            labelStyle: TextStyle(
              color: selected ? Colors.white : _ink,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
            side: BorderSide(color: selected ? _ink : const Color(0xFFEAE8E0)),
          );
        },
      ),
    );
  }

  Widget _buildProductGrid(List<Product> products) {
    if (_loadingProducts) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_productsError != null) {
      return _MessagePanel(
        icon: Icons.cloud_off_rounded,
        title: 'La boutique est momentanément indisponible',
        message: _productsError!,
        actionLabel: 'Réessayer',
        onAction: _loadProducts,
      );
    }
    if (products.isEmpty) {
      return const _MessagePanel(
        icon: Icons.search_off_rounded,
        title: 'Aucun produit trouvé',
        message: 'Essayez un autre mot-clé ou une autre catégorie.',
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1000
            ? 4
            : width >= 690
            ? 3
            : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: products.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 15,
            mainAxisSpacing: 15,
            childAspectRatio: width < 410 ? 0.64 : 0.72,
          ),
          itemBuilder: (context, index) => _ProductCard(
            product: products[index],
            onAdd: () => _addToCart(products[index]),
            onOpen: () => _showProduct(products[index]),
          ),
        );
      },
    );
  }

  void _showProduct(Product product) {
    showModalBottomSheet<void>(
      context: _navigatorKey.currentContext!,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ProductDetailsSheet(
        product: product,
        onAdd: () => _addToCart(product),
      ),
    );
  }

  Widget _buildCart() {
    final lines = _cart.values.toList();
    final total = lines.fold<double>(
      0,
      (sum, line) => sum + line.product.price * line.quantity,
    );

    return _PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageHeading(
            eyebrow: 'VOTRE SÉLECTION',
            title: 'Le panier',
            subtitle: 'Les belles choses que vous avez choisies.',
          ),
          const SizedBox(height: 26),
          if (lines.isEmpty)
            _MessagePanel(
              icon: Icons.shopping_bag_outlined,
              title: 'Votre panier attend sa première trouvaille',
              message: 'Explorez la sélection et ajoutez vos coups de cœur.',
              actionLabel: 'Découvrir les produits',
              onAction: () => setState(() => _selectedPage = 1),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final summary = _OrderSummary(
                  total: total,
                  count: _cartCount,
                  buttonLabel: 'Passer la commande',
                  onPressed: _checkout,
                );
                final items = Column(
                  children: [
                    for (final line in lines)
                      _CartItemTile(
                        line: line,
                        onMinus: () => _changeQuantity(line.product.id!, -1),
                        onPlus: () => _changeQuantity(line.product.id!, 1),
                        onRemove: () {
                          setState(() => _cart.remove(line.product.id));
                        },
                      ),
                  ],
                );
                if (constraints.maxWidth < 760) {
                  return Column(
                    children: [items, const SizedBox(height: 17), summary],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: items),
                    const SizedBox(width: 22),
                    SizedBox(width: 320, child: summary),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildOrders() {
    if (_customer == null) {
      return _PageFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PageHeading(
              eyebrow: 'VOTRE ESPACE',
              title: 'Mes commandes',
              subtitle: 'Retrouvez ici le suivi de vos achats.',
            ),
            const SizedBox(height: 26),
            _MessagePanel(
              icon: Icons.lock_outline_rounded,
              title: 'Connectez-vous pour retrouver vos commandes',
              message: 'Votre historique est lié à votre compte client.',
              actionLabel: 'Se connecter',
              onAction: _openAuthentication,
            ),
          ],
        ),
      );
    }

    return _PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeading(
            eyebrow: 'BONJOUR ${_customer!.firstName.toUpperCase()}',
            title: 'Mes commandes',
            subtitle: 'Le suivi de vos achats, au même endroit.',
          ),
          const SizedBox(height: 26),
          if (_loadingOrders)
            const Padding(
              padding: EdgeInsets.all(50),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_ordersError != null)
            _MessagePanel(
              icon: Icons.cloud_off_rounded,
              title: 'Impossible de charger vos commandes',
              message: _ordersError!,
              actionLabel: 'Réessayer',
              onAction: _loadOrders,
            )
          else if (_orders.isEmpty)
            _MessagePanel(
              icon: Icons.receipt_long_outlined,
              title: 'Pas encore de commande',
              message: 'Vos achats apparaîtront ici. Votre prochaine trouvaille vous attend.',
              actionLabel: 'Explorer la boutique',
              onAction: () => setState(() => _selectedPage = 1),
            )
          else
            ..._orders.map(
              (order) => Padding(
                padding: const EdgeInsets.only(bottom: 13),
                child: _OrderCard(order: order),
              ),
            ),
        ],
      ),
    );
  }
}

class CartLine {
  const CartLine(this.product, this.quantity);

  final Product product;
  final int quantity;
}

class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 27, 24, 45),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1050),
        child: child,
      ),
    ),
  );
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        eyebrow,
        style: const TextStyle(
          color: _accent,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
        ),
      ),
      const SizedBox(height: 7),
      Text(
        title,
        style: const TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.5,
        ),
      ),
      const SizedBox(height: 5),
      Text(subtitle, style: const TextStyle(color: _muted)),
    ],
  );
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 38),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFFEAE8E0)),
    ),
    child: Column(
      children: [
        Icon(icon, size: 36, color: _ink),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        const SizedBox(height: 7),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _muted, height: 1.4),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 19),
          FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    ),
  );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onAdd,
    required this.onOpen,
  });

  final Product product;
  final VoidCallback onAdd;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final artwork = _artFor(product.category, product.name);
    final available = product.stock > 0;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFEAE8E0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _ProductPhoto(
                        product: product,
                        fallback: artwork,
                        iconSize: 56,
                        borderRadius: 16,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.93),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          product.category,
                          style: const TextStyle(
                            fontSize: 10,
                            color: _ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (!available)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Center(
                            child: Text(
                              'Épuisé',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 11),
              Text(
                product.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatPrice(product.price),
                style: const TextStyle(fontSize: 14, color: _muted),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: available && product.id != null ? onAdd : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    side: const BorderSide(color: Color(0xFFDDE3DC)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Ajouter au panier',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductDetailsSheet extends StatelessWidget {
  const _ProductDetailsSheet({required this.product, required this.onAdd});

  final Product product;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final artwork = _artFor(product.category, product.name);
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _paper,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            Container(
              height: 190,
              width: double.infinity,
              decoration: BoxDecoration(
                color: artwork.background,
                borderRadius: BorderRadius.circular(22),
              ),
              child: _ProductPhoto(
                product: product,
                fallback: artwork,
                iconSize: 76,
                borderRadius: 22,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              product.category.toUpperCase(),
              style: const TextStyle(
                color: _accent,
                letterSpacing: 1.3,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              product.name,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              product.description.isEmpty
                  ? 'Un bel essentiel sélectionné pour accompagner votre quotidien.'
                  : product.description,
              style: const TextStyle(color: _muted, height: 1.5),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Text(
                  formatPrice(product.price),
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  product.stock > 0
                      ? '${product.stock} en stock'
                      : 'Indisponible',
                  style: const TextStyle(color: _muted),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: product.stock > 0 && product.id != null
                    ? () {
                        onAdd();
                        Navigator.pop(context);
                      }
                    : null,
                icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                label: const Text('Ajouter au panier'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  const _CartItemTile({
    required this.line,
    required this.onMinus,
    required this.onPlus,
    required this.onRemove,
  });

  final CartLine line;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final artwork = _artFor(line.product.category, line.product.name);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEAE8E0)),
      ),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: artwork.background,
              borderRadius: BorderRadius.circular(15),
            ),
            child: _ProductPhoto(
              product: line.product,
              fallback: artwork,
              iconSize: 32,
              borderRadius: 15,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                Text(
                  formatPrice(line.product.price),
                  style: const TextStyle(color: _muted, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Retirer du panier',
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline_rounded, size: 19),
            color: _muted,
          ),
          _QuantityControl(
            quantity: line.quantity,
            onMinus: onMinus,
            onPlus: onPlus,
            canAdd: line.quantity < line.product.stock,
          ),
        ],
      ),
    );
  }
}

class _QuantityControl extends StatelessWidget {
  const _QuantityControl({
    required this.quantity,
    required this.onMinus,
    required this.onPlus,
    required this.canAdd,
  });

  final int quantity;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final bool canAdd;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: _paper,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _QuantityButton(icon: Icons.remove, onPressed: onMinus),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Text(
            '$quantity',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        _QuantityButton(icon: Icons.add, onPressed: canAdd ? onPlus : null),
      ],
    ),
  );
}

class _QuantityButton extends StatelessWidget {
  const _QuantityButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    constraints: const BoxConstraints.tightFor(width: 34, height: 36),
    padding: EdgeInsets.zero,
    visualDensity: VisualDensity.compact,
    onPressed: onPressed,
    icon: Icon(icon, size: 16),
  );
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary({
    required this.total,
    required this.count,
    required this.buttonLabel,
    required this.onPressed,
  });

  final double total;
  final int count;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(21),
      border: Border.all(color: const Color(0xFFEAE8E0)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Récapitulatif',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        const SizedBox(height: 17),
        Row(
          children: [
            Text(
              '$count article${count > 1 ? 's' : ''}',
              style: const TextStyle(color: _muted),
            ),
            const Spacer(),
            Text(formatPrice(total)),
          ],
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 15),
          child: Divider(height: 1),
        ),
        Row(
          children: [
            const Text(
              'Total',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const Spacer(),
            Text(
              formatPrice(total),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: onPressed, child: Text(buttonLabel)),
        ),
        const SizedBox(height: 10),
        const Text(
          'Le paiement sera confirmé avec votre commande.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 11),
        ),
      ],
    ),
  );
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final CustomerOrder order;

  @override
  Widget build(BuildContext context) {
    final date = order.createdAt == null
        ? 'Date non disponible'
        : '${order.createdAt!.day.toString().padLeft(2, '0')}/'
              '${order.createdAt!.month.toString().padLeft(2, '0')}/'
              '${order.createdAt!.year}';
    final status = _statusLabel(order.status);
    final count = order.items.fold<int>(
      0,
      (total, item) => total + item.quantity,
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEAE8E0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 10,
            spacing: 14,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order.orderNumber.isEmpty
                        ? 'Commande #${order.id}'
                        : 'Commande ${order.orderNumber}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    date,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
              _StatusPill(status: status),
            ],
          ),
          if (order.items.isNotEmpty) ...[
            const SizedBox(height: 13),
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item.quantity} × ${item.productName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    ),
                    Text(
                      formatPrice(item.totalPrice),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '$count article${count > 1 ? 's' : ''}',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
            ),
          const Divider(height: 24),
          Row(
            children: [
              const Text(
                'Total',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                formatPrice(order.totalAmount),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final (String, Color, Color) status;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: status.$2,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Text(
      status.$1,
      style: TextStyle(
        fontSize: 11,
        color: status.$3,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _AuthenticationForm extends StatefulWidget {
  const _AuthenticationForm({
    required this.api,
    this.embedded = false,
    this.onAuthenticated,
  });

  final StoreApi api;
  final bool embedded;
  final ValueChanged<Customer>? onAuthenticated;

  @override
  State<_AuthenticationForm> createState() => _AuthenticationFormState();
}

class _AuthenticationFormState extends State<_AuthenticationForm> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _email = TextEditingController();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  bool _isRegistering = false;
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _email.dispose();
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final customer = _isRegistering
          ? await widget.api.register(
              username: _username.text.trim(),
              password: _password.text,
              email: _email.text.trim(),
              firstName: _firstName.text.trim(),
              lastName: _lastName.text.trim(),
            )
          : await widget.api.login(_username.text.trim(), _password.text);
      if (!mounted) return;
      if (widget.onAuthenticated case final onAuthenticated?) {
        onAuthenticated(customer);
      } else {
        Navigator.pop(context, customer);
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 480;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 14 : 30),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 21 : 29),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.embedded)
                  Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                Text(
                  _isRegistering ? 'Créer un compte' : 'Ravi de vous revoir',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _isRegistering
                      ? 'Rejoignez la boutique en quelques instants.'
                      : 'Connectez-vous pour suivre vos commandes.',
                  style: const TextStyle(color: _muted),
                ),
                const SizedBox(height: 20),
                if (_isRegistering) ...[
                  _field(_firstName, 'Prénom', validator: _required),
                  const SizedBox(height: 10),
                  _field(_lastName, 'Nom', validator: _required),
                  const SizedBox(height: 10),
                ],
                _field(
                  _username,
                  'Nom d’utilisateur',
                  validator: (value) {
                    if (value == null || value.trim().length < 3) {
                      return 'Au moins 3 caractères.';
                    }
                    return null;
                  },
                ),
                if (_isRegistering) ...[
                  const SizedBox(height: 10),
                  _field(
                    _email,
                    'Adresse e-mail',
                    keyboardType: TextInputType.emailAddress,
                    validator: (value) {
                      if (value == null ||
                          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                              .hasMatch(value.trim())) {
                        return 'Saisissez une adresse e-mail valide.';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 10),
                _field(
                  _password,
                  'Mot de passe',
                  obscureText: _obscurePassword,
                  validator: (value) {
                    if (value == null || value.length < 6) {
                      return 'Au moins 6 caractères.';
                    }
                    return null;
                  },
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Afficher le mot de passe'
                        : 'Masquer le mot de passe',
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEFEB),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: Color(0xFF9A432D),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _loading ? null : _submit,
                    child: _loading
                        ? const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _isRegistering
                                ? 'Créer mon compte'
                                : 'Se connecter',
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: _loading
                        ? null
                        : () => setState(() {
                            _isRegistering = !_isRegistering;
                            _error = null;
                          }),
                    child: Text(
                      _isRegistering
                          ? 'Déjà un compte ? Se connecter'
                          : 'Nouveau ici ? Créer un compte',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffixIcon,
  }) => TextFormField(
    controller: controller,
    validator: validator,
    keyboardType: keyboardType,
    obscureText: obscureText,
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(labelText: label, suffixIcon: suffixIcon),
  );

  String? _required(String? value) => value == null || value.trim().isEmpty
      ? 'Ce champ est obligatoire.'
      : null;
}

class _BadgeIcon extends StatelessWidget {
  const _BadgeIcon({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Icon(icon),
      if (count > 0)
        Positioned(
          right: -9,
          top: -7,
          child: Container(
            constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: const BoxDecoration(
              color: _accent,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                count > 99 ? '99+' : '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _Artwork {
  const _Artwork(this.icon, this.background, this.foreground, [this.imageUrl]);

  final IconData icon;
  final Color background;
  final Color foreground;
  final String? imageUrl;
}

class _ProductPhoto extends StatelessWidget {
  const _ProductPhoto({
    required this.product,
    required this.fallback,
    required this.iconSize,
    required this.borderRadius,
  });

  final Product product;
  final _Artwork fallback;
  final double iconSize;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final imageUrl = product.imageUrl ?? fallback.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: fallback.background,
            child: Center(
              child: Icon(
                fallback.icon,
                size: iconSize,
                color: fallback.foreground,
              ),
            ),
          ),
          if (imageUrl != null)
            Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}

_Artwork _artFor(String category, String productName) {
  final text = '${category.toLowerCase()} ${productName.toLowerCase()}';
  if (text.contains('vase')) {
    return const _Artwork(
      Icons.local_florist_rounded,
      Color(0xFFF4E9D7),
      Color(0xFFC1833F),
      'https://images.unsplash.com/photo-1578749556568-bc2c40e68b61?auto=format&fit=crop&w=800&q=80',
    );
  }
  if (text.contains('lampe')) {
    return const _Artwork(
      Icons.light_rounded,
      Color(0xFFF4E9D7),
      Color(0xFFC1833F),
      'https://images.unsplash.com/photo-1507473885765-e6ed057f782c?auto=format&fit=crop&w=800&q=80',
    );
  }
  if (text.contains('tech') ||
      text.contains('électronique') ||
      text.contains('casque')) {
    return const _Artwork(
      Icons.headphones_rounded,
      Color(0xFFE5E8F0),
      Color(0xFF606A91),
      'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?auto=format&fit=crop&w=800&q=80',
    );
  }
  if (text.contains('cuisine') ||
      text.contains('café') ||
      text.contains('cafe') ||
      text.contains('tasse')) {
    return const _Artwork(
      Icons.coffee_rounded,
      Color(0xFFEFE5DB),
      Color(0xFF89644D),
      'https://images.unsplash.com/photo-1511920170033-f8396924c348?auto=format&fit=crop&w=800&q=80',
    );
  }
  if (text.contains('sac')) {
    return const _Artwork(
      Icons.shopping_bag_rounded,
      Color(0xFFF0E3E4),
      Color(0xFFA76972),
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?auto=format&fit=crop&w=800&q=80',
    );
  }
  if (text.contains('mode') ||
      text.contains('vêtement') ||
      text.contains('accessoire')) {
    return const _Artwork(
      Icons.checkroom_rounded,
      Color(0xFFF0E3E4),
      Color(0xFFA76972),
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?auto=format&fit=crop&w=800&q=80',
    );
  }
  if (text.contains('jardin') ||
      text.contains('plante') ||
      text.contains('fleur')) {
    return const _Artwork(
      Icons.local_florist_rounded,
      Color(0xFFE3EDE3),
      Color(0xFF63846D),
      'https://images.unsplash.com/photo-1485955900006-10f4d324d411?auto=format&fit=crop&w=800&q=80',
    );
  }
  if (text.contains('maison') ||
      text.contains('déco') ||
      text.contains('decoration')) {
    return const _Artwork(
      Icons.light_rounded,
      Color(0xFFF4E9D7),
      Color(0xFFC1833F),
      'https://images.unsplash.com/photo-1507473885765-e6ed057f782c?auto=format&fit=crop&w=800&q=80',
    );
  }
  return const _Artwork(
    Icons.auto_awesome_rounded,
    Color(0xFFE7EDE7),
    Color(0xFF718976),
  );
}

(String, Color, Color) _statusLabel(String status) => switch (status) {
  'PENDING' => ('En attente', Color(0xFFFFF1D7), Color(0xFF946415)),
  'CONFIRMED' => ('Confirmée', Color(0xFFE5EDF8), Color(0xFF395F91)),
  'SHIPPED' => ('Expédiée', Color(0xFFECE7F8), Color(0xFF685396)),
  'DELIVERED' => ('Livrée', Color(0xFFE5F1E8), Color(0xFF3B7651)),
  'CANCELLED' => ('Annulée', Color(0xFFF9E5E1), Color(0xFFA54D3D)),
  _ => (status, Color(0xFFEAE8E0), _ink),
};

String formatPrice(double price) =>
    '${price.toStringAsFixed(2).replaceAll('.', ',')} DH';
