
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../services/api/rr_api.dart';
import '../../services/delivery_service.dart';

class ExceptionsScreen extends StatefulWidget {
  const ExceptionsScreen({super.key});

  @override
  State<ExceptionsScreen> createState() => _ExceptionsScreenState();
}

class _ExceptionsScreenState extends State<ExceptionsScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _filter = 'All';

  /// Exceptions found in live ERP data: low or negative stock (Bin), orders
  /// past their delivery date, delivery issues or confirmations waiting more
  /// than two days, and Stock Entries left in Draft. "Reviewed" lasts for
  /// this app session.
  List<_ExceptionItem> _exceptions = [];
  static final Set<String> _reviewedIds = {};
  bool _loading = true;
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
      final results = await Future.wait<Object>([
        RrApi.all(Doctypes.bin, filters: [['actual_qty', '<=', 10]]),
        DeliveryService.load(includeDelivered: false),
        RrApi.all(Doctypes.stockEntry, filters: {'docstatus': 0}),
      ]);
      final bins = results[0] as List<Map<String, dynamic>>;
      final deliveries = results[1] as List<DeliveryRecord>;
      final drafts = results[2] as List<Map<String, dynamic>>;
      final now = DateTime.now();
      final list = <_ExceptionItem>[
        for (final b in bins)
          _ExceptionItem(
            id: 'LOW-${b['name']}',
            title: toNum(b['actual_qty']) < 0
                ? 'Negative Stock'
                : toNum(b['actual_qty']) == 0
                    ? 'Out of Stock'
                    : 'Low Stock Alert',
            category: toNum(b['actual_qty']) < 0 ? 'Stock Issue' : 'Low Stock',
            severity: toNum(b['actual_qty']) <= 0 ? 'High' : 'Medium',
            reference: str(b['item_code']),
            subject: str(b['item_name'], str(b['item_code'])),
            description:
                '${fmtQty(b['actual_qty'])} ${str(b['stock_uom'])} on hand in ${str(b['warehouse'])}.',
            recommendation: toNum(b['actual_qty']) < 0
                ? 'Stock went below zero. Check recent entries and record the missing receipt.'
                : 'Arrange replenishment (Purchase Order or Material Receipt).',
            createdAt: DateTime.tryParse(str(b['modified'])) ?? now,
          ),
        for (final d in deliveries)
          if (d.stage == DeliveryStage.issue)
            _ExceptionItem(
              id: 'ISSUE-${d.deliveryNote}',
              title: 'Delivery Issue Reported',
              category: 'Delivery',
              severity: 'High',
              reference: d.deliveryNote ?? d.id,
              subject: '${d.name} • ${d.id}',
              description: d.info.notes.isEmpty ? 'A delivery issue was reported.' : d.info.notes,
              recommendation: 'Contact the entrepreneur (${d.phone}) and resolve before re-dispatch.',
              createdAt: d.date,
            )
          else if (d.stage == DeliveryStage.awaiting && now.difference(d.date).inDays >= 2)
            _ExceptionItem(
              id: 'WAIT-${d.deliveryNote}',
              title: 'Delivery Confirmation Pending',
              category: 'Delivery',
              severity: 'Medium',
              reference: d.deliveryNote ?? d.id,
              subject: '${d.name} • ${d.id}',
              description: 'Dispatched and waiting for the recipient to confirm for ${now.difference(d.date).inDays} days.',
              recommendation: 'Follow up with the entrepreneur. Only the entrepreneur can confirm receipt in her app.',
              createdAt: d.date,
            )
          else if (d.stage == DeliveryStage.orderPlaced && now.difference(d.date).inDays >= 3)
            _ExceptionItem(
              id: 'LATE-${d.salesOrder}',
              title: 'Order Not Packed',
              category: 'Delivery',
              severity: now.difference(d.date).inDays >= 7 ? 'High' : 'Medium',
              reference: d.salesOrder,
              subject: '${d.name} • ${fmtMoney(d.amount)}',
              description: 'Confirmed ${now.difference(d.date).inDays} days ago and not packed yet.',
              recommendation: 'Pack the order from the Logistics dashboard.',
              createdAt: d.date,
            ),
        for (final s in drafts)
          _ExceptionItem(
            id: 'SE-${s['name']}',
            title: 'Stock Entry Not Submitted',
            category: 'Stock Issue',
            severity: 'Low',
            reference: str(s['name']),
            subject: str(s['stock_entry_type']),
            description: '${fmtQty(s['total_qty'])} units dated ${fmtDate(s['posting_date'])} are still in Draft, so stock has not moved.',
            recommendation: 'Open Stock Movement and submit or delete the entry.',
            createdAt: DateTime.tryParse(str(s['posting_date'])) ?? now,
          ),
      ];
      for (final e in list) {
        e.reviewed = _reviewedIds.contains(e.id);
      }
      if (!mounted) return;
      setState(() => _exceptions = list);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_ExceptionItem> get _filteredExceptions {
    final query = _searchController.text.trim().toLowerCase();

    return _exceptions.where((item) {
      final matchesSearch = query.isEmpty ||
          item.id.toLowerCase().contains(query) ||
          item.title.toLowerCase().contains(query) ||
          item.reference.toLowerCase().contains(query) ||
          item.subject.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query);

      final matchesFilter = switch (_filter) {
        'Open' => !item.reviewed,
        'Reviewed' => item.reviewed,
        'Low Stock' => item.category == 'Low Stock',
        'Delivery' => item.category == 'Delivery',
        'Stock Issues' => item.category == 'Stock Issue',
        _ => true,
      };

      return matchesSearch && matchesFilter;
    }).toList()
      ..sort((a, b) {
        if (a.reviewed != b.reviewed) {
          return a.reviewed ? 1 : -1;
        }
        return b.createdAt.compareTo(a.createdAt);
      });
  }

  int get _openCount => _exceptions.where((e) => !e.reviewed).length;

  int get _highPriorityCount => _exceptions
      .where((e) => !e.reviewed && e.severity == 'High')
      .length;

  int get _deliveryCount => _exceptions
      .where((e) => !e.reviewed && e.category == 'Delivery')
      .length;

  int get _stockIssueCount => _exceptions
      .where((e) =>
          !e.reviewed &&
          (e.category == 'Low Stock' || e.category == 'Stock Issue'))
      .length;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _markReviewed(_ExceptionItem item) {
    setState(() {
      item.reviewed = true;
      _reviewedIds.add(item.id);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${item.id} marked as reviewed.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showDetails(_ExceptionItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: const TextStyle(
                            color: AppTheme.darkBlue,
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _statusBadge(
                        item.reviewed ? 'Reviewed' : 'Open',
                        item.reviewed ? Colors.green : Colors.orange.shade800,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${item.id} • ${item.reference}',
                    style: const TextStyle(
                      color: AppTheme.mutedGray,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 18),
                  _detailRow('Category', item.category),
                  _detailRow('Priority', item.severity),
                  _detailRow('Related item', item.subject),
                  _detailRow('Created', _formatDate(item.createdAt)),
                  const SizedBox(height: 18),
                  const Text(
                    'Issue description',
                    style: TextStyle(
                      color: AppTheme.darkBlue,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    item.description,
                    style: const TextStyle(
                      color: AppTheme.mutedGray,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF4FF),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.lightbulb_outline_rounded,
                              color: AppTheme.primaryBlue,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Recommended action',
                              style: TextStyle(
                                color: AppTheme.darkBlue,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.recommendation,
                          style: const TextStyle(
                            color: AppTheme.darkBlue,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (!item.reviewed)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _markReviewed(item);
                        },
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Mark as Reviewed'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryBlue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 48),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.darkBlue,
                        minimumSize: const Size(double.infinity, 46),
                      ),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredExceptions;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.darkBlue,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'RR Enterprises',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Exceptions & Alerts',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.mutedGray,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildBanner(),
            _buildSummary(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search alerts, products or order IDs',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            _buildFilters(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Issues requiring attention',
                      style: TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '${items.length} items',
                    style: const TextStyle(
                      color: AppTheme.mutedGray,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading || _error != null
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: ApiStateView(
                        loading: _loading,
                        error: _error,
                        onRetry: _load,
                        child: const SizedBox.shrink(),
                      ),
                    )
                  : items.isEmpty
                  ? _buildEmptyState()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) =>
                          _buildExceptionCard(items[index]),
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFD6E8FA),
        selectedIndex: 3,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.go('/logistics');
              break;
            case 1:
              context.go('/logistics/inventory');
              break;
            case 2:
              context.go('/logistics/stock-movement');
              break;
            case 3:
              break;
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.warehouse_outlined),
            selectedIcon: Icon(Icons.warehouse_rounded),
            label: 'Inventory',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz_rounded),
            selectedIcon: Icon(Icons.swap_horiz_rounded),
            label: 'Stock Movement',
          ),
          NavigationDestination(
            icon: Icon(Icons.warning_amber_outlined),
            selectedIcon: Icon(Icons.warning_rounded),
            label: 'Exceptions',
          ),
        ],
      ),
    );
  }

  Widget _buildBanner() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryBlue, AppTheme.darkBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 29,
            backgroundColor: Color(0x33FFFFFF),
            child: Icon(
              Icons.notification_important_outlined,
              color: Colors.white,
              size: 31,
            ),
          ),
          SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exceptions Control Centre',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Identify stock issues and delivery updates that need attention.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    final metrics = [
      _ExceptionMetric(
        title: 'Open Issues',
        value: '$_openCount',
        icon: Icons.pending_actions_rounded,
        color: AppTheme.primaryBlue,
      ),
      _ExceptionMetric(
        title: 'High Priority',
        value: '$_highPriorityCount',
        icon: Icons.priority_high_rounded,
        color: Colors.red.shade700,
      ),
      _ExceptionMetric(
        title: 'Delivery',
        value: '$_deliveryCount',
        icon: Icons.local_shipping_outlined,
        color: Colors.orange.shade800,
      ),
      _ExceptionMetric(
        title: 'Stock Issues',
        value: '$_stockIssueCount',
        icon: Icons.inventory_2_outlined,
        color: Colors.teal.shade700,
      ),
    ];

    return SizedBox(
      height: 112,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        scrollDirection: Axis.horizontal,
        itemCount: metrics.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final metric = metrics[index];

          return Container(
            width: 145,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(metric.icon, color: metric.color, size: 21),
                    const Spacer(),
                    Text(
                      metric.value,
                      style: TextStyle(
                        color: metric.color,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  metric.title,
                  style: const TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilters() {
    const filters = [
      'All',
      'Open',
      'Reviewed',
      'Low Stock',
      'Delivery',
      'Stock Issues',
    ];

    return SizedBox(
      height: 45,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final selected = _filter == filter;

          return ChoiceChip(
            label: Text(filter),
            selected: selected,
            showCheckmark: false,
            selectedColor: AppTheme.primaryBlue,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: selected ? Colors.white : AppTheme.darkBlue,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            onSelected: (_) => setState(() => _filter = filter),
          );
        },
      ),
    );
  }

  Widget _buildExceptionCard(_ExceptionItem item) {
    final severityColor = _severityColor(item.severity);
    final reviewed = item.reviewed;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => _showDetails(item),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: reviewed
                  ? Colors.grey.shade200
                  : severityColor.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 47,
                    height: 47,
                    decoration: BoxDecoration(
                      color: severityColor.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      _categoryIcon(item.category),
                      color: severityColor,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: AppTheme.darkBlue,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${item.id} • ${item.reference}',
                          style: const TextStyle(
                            color: AppTheme.mutedGray,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _statusBadge(
                    reviewed ? 'Reviewed' : item.severity,
                    reviewed ? Colors.green : severityColor,
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                item.subject,
                style: const TextStyle(
                  color: AppTheme.darkBlue,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 13),
              Row(
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    color: AppTheme.mutedGray,
                    size: 15,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      _formatDate(item.createdAt),
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showDetails(item),
                    child: const Text('View Details'),
                  ),
                ],
              ),
              if (!reviewed)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _markReviewed(item),
                    icon: const Icon(
                      Icons.check_circle_outline,
                      size: 18,
                    ),
                    label: const Text('Mark as Reviewed'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.darkBlue,
                      minimumSize: const Size(0, 42),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.task_alt_rounded,
              size: 58,
              color: Colors.green.shade600,
            ),
            const SizedBox(height: 14),
            const Text(
              'No exceptions found',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'Try another filter or search term.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.mutedGray),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: AppTheme.darkBlue,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _severityColor(String severity) {
    switch (severity) {
      case 'High':
        return Colors.red.shade700;
      case 'Medium':
        return Colors.orange.shade800;
      default:
        return Colors.blue.shade700;
    }
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Low Stock':
        return Icons.inventory_2_outlined;
      case 'Delivery':
        return Icons.local_shipping_outlined;
      case 'Stock Issue':
        return Icons.warning_amber_rounded;
      default:
        return Icons.error_outline_rounded;
    }
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$day/$month/${date.year} • $hour:$minute $period';
  }
}

class _ExceptionItem {
  final String id;
  final String title;
  final String category;
  final String severity;
  final String reference;
  final String subject;
  final String description;
  final String recommendation;
  final DateTime createdAt;

  bool reviewed = false;

  _ExceptionItem({
    required this.id,
    required this.title,
    required this.category,
    required this.severity,
    required this.reference,
    required this.subject,
    required this.description,
    required this.recommendation,
    required this.createdAt,
  });
}

class _ExceptionMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _ExceptionMetric({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });
}
