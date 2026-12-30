
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';

class KitManagementScreen extends StatefulWidget {
  const KitManagementScreen({super.key});

  @override
  State<KitManagementScreen> createState() =>
      _KitManagementScreenState();
}

class _KitManagementScreenState extends State<KitManagementScreen> {
  final List<int> kitPrices = [1000, 2000, 5000, 10000];

  /// Each price slab is a Product Bundle whose parent item is `KIT-<price>`
  /// (created on first save in the Combo Packs group). Draft = disabled
  /// bundle, published = enabled bundle.
  static String kitItemCode(int price) => 'KIT-$price';

  /// Sellable items: name, code, unit, price.
  List<Map<String, dynamic>> products = [];

  final Map<int, Map<String, int>> kitContents = {
    1000: {},
    2000: {},
    5000: {},
    10000: {},
  };

  final Map<int, bool> published = {
    1000: false,
    2000: false,
    5000: false,
    10000: false,
  };

  /// Product Bundle name per slab, once it exists on the server.
  final Map<int, String> bundleNames = {};

  bool _loading = true;
  bool _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        RrApi.all(Doctypes.item, filters: {'disabled': 0}, sortBy: 'item_name', sortOrder: 'asc'),
        RrApi.all(Doctypes.productBundle),
      ]);
      final items = results[0];
      final bundles = results[1];
      final kitCodes = {for (final p in kitPrices) kitItemCode(p): p};
      final bundleCodes = bundles.map((b) => str(b['new_item_code'])).toSet();
      final mine = bundles.where((b) => kitCodes.containsKey(str(b['new_item_code'])));
      final docs = await RrApi.documents(Doctypes.productBundle, mine);
      final names = {
        for (final i in items) i['name'].toString(): str(i['item_name'], i['name'].toString()),
      };
      if (!mounted) return;
      setState(() {
        products = items
            .where((i) =>
                !kitCodes.containsKey(i['name']) && !bundleCodes.contains(i['name']))
            .map((i) => <String, dynamic>{
                  'name': names[i['name'].toString()],
                  'code': i['name'].toString(),
                  'unit': str(i['stock_uom']),
                  'price': toNum(i['standard_selling_rate']).round(),
                })
            .toList();
        for (final p in kitPrices) {
          kitContents[p] = {};
          published[p] = false;
        }
        bundleNames.clear();
        for (final d in docs) {
          final price = kitCodes[str(d['new_item_code'])]!;
          bundleNames[price] = d['name'].toString();
          published[price] = toInt(d['disabled']) == 0;
          kitContents[price] = {
            for (final row in (d['items'] as List? ?? const []).whereType<Map>())
              names[str(row['item_code'])] ?? str(row['item_code']): toNum(row['qty']).round(),
          };
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Creates the kit item if needed, then creates or updates its bundle.
  Future<void> _saveKit({required bool publish}) async {
    final price = selectedPrice;
    final code = kitItemCode(price);
    final codeByName = {for (final p in products) p['name']: p['code']};
    final items = [
      for (final e in kitContents[price]!.entries)
        {'item_code': codeByName[e.key], 'qty': e.value},
    ];
    setState(() => _saving = true);
    try {
      if (!bundleNames.containsKey(price)) {
        try {
          await RrApi.docs.getDocument(Doctypes.item, code);
        } on ApiException catch (e) {
          if (!e.isNotFound) rethrow;
          await RrApi.docs.createDocument(Doctypes.item, {
            'item_code': code,
            'item_name': 'Starter Kit ₹$price',
            'item_group': 'Combo Packs',
            'stock_uom': 'Nos',
            'standard_selling_rate': price,
            'description': 'Entrepreneur starter kit (₹$price)',
          });
        }
        final saved = await RrApi.docs.createDocument(Doctypes.productBundle, {
          'new_item_code': code,
          'description': 'Entrepreneur starter kit ₹$price',
          'disabled': publish ? 0 : 1,
          'items': items,
        });
        bundleNames[price] = saved['name'].toString();
      } else {
        await RrApi.docs.updateDocument(Doctypes.productBundle, bundleNames[price]!, {
          'disabled': publish ? 0 : 1,
          'items': items,
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(publish
              ? '₹$price kit published.'
              : '₹$price kit saved as draft.'),
          backgroundColor: AppTheme.darkBlue,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 90),
        ),
      );
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  int selectedPrice = 1000;

  int get componentTotal {
    int total = 0;
    final contents = kitContents[selectedPrice]!;

    for (final entry in contents.entries) {
      final product = products.firstWhere(
        (product) => product['name'] == entry.key,
      );
      total += (product['price'] as int) * entry.value;
    }

    return total;
  }

  void updateQuantity(String productName, int quantity) {
    setState(() {
      final contents = kitContents[selectedPrice]!;

      if (quantity <= 0) {
        contents.remove(productName);
      } else {
        contents[productName] = quantity;
      }

      published[selectedPrice] = false;
    });
  }

  void selectKit(int price) {
    setState(() {
      selectedPrice = price;
    });
  }

  void saveDraft() {
    if (kitContents[selectedPrice]!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one product before saving.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_saving) return;
    _saveKit(publish: false);
  }

  void publishKit() {
    if (kitContents[selectedPrice]!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one product before publishing.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (componentTotal > selectedPrice) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Component cost exceeds the kit price. Adjust the quantities first.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_saving) return;
    _saveKit(publish: true);
  }

  @override
  Widget build(BuildContext context) {
    final contents = kitContents[selectedPrice]!;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        title: const Text(
          'Kit Management',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        elevation: 0,
      ),

      // Fixed bottom navigation
      bottomNavigationBar: NavigationBar(
        selectedIndex: 2,
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.lightBlue.withValues(alpha: 0.25),
        elevation: 8,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.go('/admin');
              break;
            case 1:
              context.go('/admin/entrepreneurs');
              break;
            case 2:
              context.go('/admin/inventory');
              break;
            case 3:
              context.go('/admin/orders');
              break;
            case 4:
              context.go('/admin/profile');
              break;
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Entrepreneurs',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Inventory',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),

      body: SafeArea(
        bottom: false,
        child: _loading || _error != null
            ? ApiStateView(
                loading: _loading,
                error: _error,
                onRetry: _load,
                child: const SizedBox.shrink(),
              )
            : ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    AppTheme.darkBlue,
                    AppTheme.primaryBlue,
                  ],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    color: Colors.white,
                    size: 34,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Entrepreneur Starter Kits',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Choose a kit price and configure its products.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            const Text(
              'Select Kit Price',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.mutedGray,
              ),
            ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: kitPrices.map((price) {
                final selected = selectedPrice == price;

                return ChoiceChip(
                  label: Text('₹$price'),
                  selected: selected,
                  selectedColor: AppTheme.primaryBlue,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: selected
                        ? AppTheme.primaryBlue
                        : Colors.grey.shade300,
                  ),
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppTheme.darkBlue,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => selectKit(price),
                );
              }).toList(),
            ),

            const SizedBox(height: 20),

            // Kit configuration card
            Card(
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Kit Configuration',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.mutedGray,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: published[selectedPrice]!
                                ? Colors.green.shade100
                                : Colors.orange.shade100,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            published[selectedPrice]!
                                ? 'Published'
                                : 'Draft',
                            style: TextStyle(
                              color: published[selectedPrice]!
                                  ? Colors.green.shade800
                                  : Colors.orange.shade800,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    Text(
                      'Women Entrepreneur Price: ₹$selectedPrice',
                      style: const TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const Divider(height: 30),

                    const Text(
                      'Available Products',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.mutedGray,
                      ),
                    ),

                    const SizedBox(height: 8),

                    ...products.map((product) {
                      final name = product['name'] as String;
                      final quantity = contents[name] ?? 0;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: AppTheme.lightBlue.withValues(
                                  alpha: 0.22,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.inventory_2_outlined,
                                color: AppTheme.darkBlue,
                                size: 25,
                              ),
                            ),

                            const SizedBox(width: 12),

                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: AppTheme.mutedGray,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '₹${product['price']} / ${product['unit']}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.mutedGray,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: quantity > 0
                                  ? () => updateQuantity(name, quantity - 1)
                                  : null,
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                color: AppTheme.mutedGray,
                              ),
                            ),

                            SizedBox(
                              width: 24,
                              child: Text(
                                '$quantity',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),

                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  updateQuantity(name, quantity + 1),
                              icon: const Icon(
                                Icons.add_circle_outline,
                                color: AppTheme.primaryBlue,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    const Divider(height: 30),

                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Component Cost',
                            style: TextStyle(
                              color: AppTheme.mutedGray,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          '₹$componentTotal',
                          style: const TextStyle(
                            color: AppTheme.darkBlue,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),

                    Text(
                      componentTotal > selectedPrice
                          ? 'Component cost exceeds the kit price.'
                          : 'Kit selling price: ₹$selectedPrice',
                      style: TextStyle(
                        fontSize: 12,
                        color: componentTotal > selectedPrice
                            ? Colors.red
                            : AppTheme.mutedGray,
                      ),
                    ),

                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: saveDraft,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Save Draft'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          foregroundColor: AppTheme.darkBlue,
                          side: const BorderSide(
                            color: AppTheme.mutedGray,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: publishKit,
                        icon: const Icon(Icons.publish),
                        label: const Text('Publish Kit'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 50),
                          backgroundColor: AppTheme.darkBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            const Text(
              'Kits are saved as Product Bundles (KIT-<price>) in the ERP. Draft = disabled bundle, Published = enabled.',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.mutedGray,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
