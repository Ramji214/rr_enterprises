import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/delivery_service.dart';
import 'package:rr_enterprises/services/entrepreneur_service.dart';

class EntrepreneurInventoryScreen extends StatefulWidget {
  const EntrepreneurInventoryScreen({super.key});

  @override
  State<EntrepreneurInventoryScreen> createState() =>
      _EntrepreneurInventoryScreenState();
}

/// Stock here is what RR has delivered to her (submitted Delivery Notes).
/// Her own sales to end customers are not recorded in the ERP yet, so
/// nothing is subtracted.
class _EntrepreneurInventoryScreenState
    extends State<EntrepreneurInventoryScreen> {
  static const int lowStockThreshold = 10;

  EntrepreneurData? _data;
  bool _loading = true;
  Object? _error;

  int get availableKits => (_data?.receivedTotal ?? 0).round();
  int get totalKitsSold => _data?.deliveries
          .where((d) => d.stage == DeliveryStage.delivered)
          .length ??
      0;

  List<Map<String, String>> get kitProducts {
    final data = _data;
    if (data == null) return const [];
    return [
      for (final e in data.received.entries)
        {
          'name': data.itemNames[e.key] ?? e.key,
          'description': 'Received: ${fmtQty(e.value)} • ${e.key}',
          'initial': (data.itemNames[e.key] ?? e.key).substring(0, 1).toUpperCase(),
        },
    ];
  }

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
      final data = await EntrepreneurService.load();
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLowStock = availableKits <= lowStockThreshold;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: AppTheme.white,
        elevation: 0,
        title: const Text(
          'My Inventory',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading || _error != null)
              ApiStateView(
                loading: _loading,
                error: _error,
                onRetry: _load,
                compact: true,
                child: const SizedBox.shrink(),
              ),
            const Text(
              'Inventory Overview',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'View your available starter kits and product details.',
              style: TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),

            Row(
              children: [
                Expanded(
                  child: _InventoryMetricCard(
                    title: 'Units Received',
                    value: '$availableKits',
                    subtitle: 'Delivered by RR',
                    icon: Icons.inventory_2_outlined,
                    accent: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _InventoryMetricCard(
                    title: 'Deliveries',
                    value: '$totalKitsSold',
                    subtitle: 'Received orders',
                    icon: Icons.shopping_bag_outlined,
                    accent: AppTheme.gold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            _stockStatusCard(isLowStock),
            const SizedBox(height: 22),

            const Text(
              'My Starter Kit',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'One complete kit contains all five product brands.',
              style: TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            _kitPriceCard(),
            const SizedBox(height: 20),

            const Text(
              'Products Received',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Items delivered to you by RR Enterprises.',
              style: TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            if (!_loading && kitProducts.isEmpty)
              const Text('No deliveries received yet.',
                  style: TextStyle(color: AppTheme.mutedGray, fontSize: 12)),
            ...kitProducts.map(
              (product) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: _ProductRow(product: product),
              ),
            ),
            const SizedBox(height: 12),
            _replenishmentInfo(context),
            const SizedBox(height: 20),
            const _DemoNotice(),
          ],
        ),
        ),
      ),
    );
  }

  Widget _stockStatusCard(bool isLowStock) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E7EF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Stock Availability',
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isLowStock
                      ? const Color(0xFFFFF3D6)
                      : const Color(0xFFE6F4EC),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isLowStock ? 'Low stock' : 'In stock',
                  style: TextStyle(
                    color: isLowStock
                        ? const Color(0xFF946200)
                        : const Color(0xFF23845B),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$availableKits',
                style: const TextStyle(
                  color: AppTheme.darkBlue,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 7),
              const Padding(
                padding: EdgeInsets.only(bottom: 5),
                child: Text(
                  'kits available',
                  style: TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: (availableKits / 20).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: const Color(0xFFE9EDF3),
              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.gold),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Stock level shown against a 20-kit reference capacity.',
            style: TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kitPriceCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Complete Entrepreneur Starter Kit',
            style: TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'All five product brands together form one complete kit.',
            style: TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text(
                'MRP',
                style: TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 12,
                ),
              ),
              const Spacer(),
              Text(
                '₹10,000',
                style: TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 13,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppTheme.gold.withValues(alpha: 0.55),
              ),
            ),
            child: const Row(
              children: [
                Expanded(
                  child: Text(
                    'Entrepreneur Price',
                    style: TextStyle(
                      color: AppTheme.darkBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '₹8,000 / Kit',
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _replenishmentInfo(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.local_shipping_outlined,
                color: AppTheme.primaryBlue,
                size: 21,
              ),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Need more stock?',
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            'Send a replenishment request to the RR Enterprises team when '
            'you need additional kits.',
            style: TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 13),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/entrepreneur/replenishment'),
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('REQUEST REPLENISHMENT'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.darkBlue,
                side: const BorderSide(color: AppTheme.gold),
                minimumSize: const Size.fromHeight(45),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryMetricCard extends StatelessWidget {
  const _InventoryMetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 137),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E7EF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 34,
            width: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: accent, size: 19),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product});

  final Map<String, String> product;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Row(
        children: [
          Container(
            height: 38,
            width: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              product['initial'] ?? '',
              style: const TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product['name'] ?? '',
                  style: const TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  product['description'] ?? '',
                  style: const TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF23845B),
            size: 19,
          ),
        ],
      ),
    );
  }
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.gold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.65)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: AppTheme.darkBlue, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Received stock comes from your submitted Delivery Notes. Sales to '
              'your own customers are not recorded yet, so they are not subtracted.',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
