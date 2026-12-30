
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../services/api/rr_api.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'All';

  /// Alerts built from live ERP records (the ERP has no notification feed
  /// for the app yet). Read / cleared state lasts for this app session.
  List<_AppNotification> _notifications = [];
  static final Set<String> _readIds = {};
  static final Set<String> _clearedIds = {};
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _ago(dynamic value) {
    final t = DateTime.tryParse(str(value));
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} hour${d.inHours == 1 ? '' : 's'} ago';
    if (d.inDays == 1) return 'Yesterday';
    if (d.inDays < 30) return '${d.inDays} days ago';
    return fmtDate(value);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        RrApi.all(Doctypes.salesOrder,
            filters: {'docstatus': 0}, sortBy: 'modified', sortOrder: 'desc', limit: 20),
        RrApi.all(Doctypes.salesOrder,
            filters: {'status': 'Completed'}, sortBy: 'modified', sortOrder: 'desc', limit: 5),
        RrApi.all(Doctypes.bin, filters: [['actual_qty', '<=', 10]], limit: 30),
        RrApi.all(Doctypes.deliveryNote, sortBy: 'modified', sortOrder: 'desc', limit: 10),
        RrApi.all(Doctypes.entrepreneur, sortBy: 'modified', sortOrder: 'desc', limit: 20),
        RrApi.all(Doctypes.paymentEntry,
            filters: {'docstatus': 1, 'payment_type': 'Receive'},
            sortBy: 'modified', sortOrder: 'desc', limit: 5),
      ]);
      List<Map<String, dynamic>> rows(int i) => results[i] as List<Map<String, dynamic>>;
      final list = <_AppNotification>[
        for (final o in rows(0))
          _AppNotification(
            id: 'so-${o['name']}',
            title: 'New order ${o['name']}',
            message: '${str(o['customer'])} • ${fmtMoney(o['grand_total'])} is waiting for confirmation.',
            category: 'Orders',
            time: _ago(o['modified']),
            sortKey: str(o['modified']),
            icon: Icons.shopping_bag_outlined,
            color: AppTheme.primaryBlue,
          ),
        for (final o in rows(1))
          _AppNotification(
            id: 'done-${o['name']}',
            title: 'Order completed',
            message: '${o['name']} for ${str(o['customer'])} is delivered and billed.',
            category: 'Orders',
            time: _ago(o['modified']),
            sortKey: str(o['modified']),
            icon: Icons.check_circle_outline,
            color: Colors.green,
          ),
        for (final b in rows(2))
          _AppNotification(
            id: 'low-${b['name']}-${b['actual_qty']}',
            title: 'Low stock alert',
            message: '${str(b['item_name'], str(b['item_code']))} has ${fmtQty(b['actual_qty'])} ${str(b['stock_uom'])} left in ${str(b['warehouse'])}.',
            category: 'Inventory',
            time: _ago(b['modified']),
            sortKey: str(b['modified']),
            icon: Icons.inventory_2_outlined,
            color: Colors.orange,
          ),
        for (final d in rows(3))
          _AppNotification(
            id: 'dn-${d['name']}-${d['docstatus']}',
            title: toInt(d['docstatus']) == 1 ? 'Delivery completed' : 'Delivery in progress',
            message: '${d['name']} for ${str(d['customer'])} • ${str(d['status'])}',
            category: 'Delivery',
            time: _ago(d['modified']),
            sortKey: str(d['modified']),
            icon: Icons.local_shipping_outlined,
            color: Colors.teal,
          ),
        for (final e in rows(4).where((e) =>
            e['registration_status'] == 'Approval Pending' ||
            e['registration_status'] == 'Email Verification Pending'))
          _AppNotification(
            id: 'ent-${e['name']}',
            title: 'New entrepreneur registered',
            message: '${str(e['full_name'])} (${e['name']}) • ${str(e['registration_status'])}',
            category: 'General',
            time: _ago(e['modified']),
            sortKey: str(e['modified']),
            icon: Icons.person_add_alt_1_outlined,
            color: Colors.purple,
          ),
        for (final p in rows(5))
          _AppNotification(
            id: 'pay-${p['name']}',
            title: 'Payment received',
            message: '${fmtMoney(p['paid_amount'])} from ${str(p['party'])} (${str(p['reference_name'])})',
            category: 'General',
            time: _ago(p['modified']),
            sortKey: str(p['modified']),
            icon: Icons.payments_outlined,
            color: Colors.green,
          ),
      ]
        ..removeWhere((n) => _clearedIds.contains(n.id))
        ..sort((a, b) => b.sortKey.compareTo(a.sortKey));
      for (final n in list) {
        n.isRead = _readIds.contains(n.id);
      }
      if (!mounted) return;
      setState(() => _notifications = list);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _unreadCount =>
      _notifications.where((notification) => !notification.isRead).length;

  List<_AppNotification> get _filteredNotifications {
    if (_filter == 'Unread') {
      return _notifications
          .where((notification) => !notification.isRead)
          .toList();
    }

    if (_filter == 'Orders' ||
        _filter == 'Inventory' ||
        _filter == 'Delivery' ||
        _filter == 'General') {
      return _notifications
          .where((notification) => notification.category == _filter)
          .toList();
    }

    return _notifications;
  }

  void _markAsRead(_AppNotification notification) {
    setState(() {
      notification.isRead = true;
      _readIds.add(notification.id);
    });
  }

  void _markAllAsRead() {
    setState(() {
      for (final notification in _notifications) {
        notification.isRead = true;
        _readIds.add(notification.id);
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All notifications marked as read')),
    );
  }

  Future<void> _clearNotifications() async {
    if (_notifications.isEmpty) return;

    final shouldClear = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear notifications?'),
        content: const Text(
          'This hides the current alerts. New activity will still appear.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );

    if (shouldClear == true && mounted) {
      setState(() {
        _clearedIds.addAll(_notifications.map((n) => n.id));
        _notifications.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notifications cleared')),
      );
    }
  }

  void _openNotification(_AppNotification notification) {
    _markAsRead(notification);

    switch (notification.category) {
      case 'Orders':
        context.go('/admin/orders');
        break;
      case 'Inventory':
        context.go('/admin/inventory');
        break;
      case 'Delivery':
        context.go('/admin/logistics');
        break;
      default:
        if (notification.id.startsWith('ent-')) {
          context.go('/admin/entrepreneurs');
        } else if (notification.id.startsWith('pay-')) {
          context.go('/admin/reports');
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredNotifications;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: AppTheme.white,
        foregroundColor: AppTheme.black,
        elevation: 0,
        title: const Text(
          'Notifications',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_unreadCount > 0)
            IconButton(
              tooltip: 'Mark all as read',
              onPressed: _markAllAsRead,
              icon: const Icon(Icons.done_all),
            ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (value) {
              if (value == 'clear') {
                _clearNotifications();
              } else if (value == 'read') {
                _markAllAsRead();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'read',
                child: Row(
                  children: [
                    Icon(Icons.done_all, size: 20),
                    SizedBox(width: 10),
                    Text('Mark all as read'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, size: 20),
                    SizedBox(width: 10),
                    Text('Clear notifications'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSummary(),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Recent activity',
              style: TextStyle(
                color: AppTheme.black,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildFilters(),
          const SizedBox(height: 8),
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
                : filtered.isEmpty
                ? _buildEmptyState()
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      return _buildNotificationCard(filtered[index]);
                    },
                  ),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppTheme.white,
        selectedIndex: 4,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.go('/admin');
              break;
            case 1:
              context.go('/admin/entrepreneurs');
              break;
            case 2:
              context.go('/admin/orders');
              break;
            case 3:
              context.go('/admin/logistics');
              break;
            case 4:
              context.go('/admin/inventory');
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
            label: 'Women',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Logistics',
          ),
          NavigationDestination(
            icon: Icon(Icons.apps_outlined),
            selectedIcon: Icon(Icons.apps),
            label: 'Modules',
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            AppTheme.primaryBlue,
            AppTheme.darkBlue,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            height: 56,
            width: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.notifications_active_outlined,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Stay up to date',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _unreadCount == 0
                      ? 'You are all caught up!'
                      : 'You have $_unreadCount unread '
                          '${_unreadCount == 1 ? 'notification' : 'notifications'}.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  '$_unreadCount',
                  style: const TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Text(
                  'Unread',
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    const filters = [
      'All',
      'Unread',
      'Orders',
      'Inventory',
      'Delivery',
      'General',
    ];

    return SizedBox(
      height: 42,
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
            onSelected: (_) {
              setState(() {
                _filter = filter;
              });
            },
            selectedColor: AppTheme.primaryBlue,
            backgroundColor: AppTheme.white,
            labelStyle: TextStyle(
              color: selected ? Colors.white : AppTheme.mutedGray,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
            side: BorderSide(
              color: selected
                  ? AppTheme.primaryBlue
                  : Colors.grey.withValues(alpha: 0.2),
            ),
            showCheckmark: false,
          );
        },
      ),
    );
  }

  Widget _buildNotificationCard(_AppNotification notification) {
    return Material(
      color: notification.isRead
          ? AppTheme.white
          : AppTheme.primaryBlue.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _openNotification(notification),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: notification.isRead
                  ? Colors.grey.withValues(alpha: 0.15)
                  : AppTheme.primaryBlue.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 46,
                width: 46,
                decoration: BoxDecoration(
                  color: notification.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  notification.icon,
                  color: notification.color,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: TextStyle(
                              color: AppTheme.black,
                              fontSize: 14,
                              fontWeight: notification.isRead
                                  ? FontWeight.w500
                                  : FontWeight.bold,
                            ),
                          ),
                        ),
                        if (!notification.isRead) ...[
                          const SizedBox(width: 6),
                          Container(
                            height: 8,
                            width: 8,
                            margin: const EdgeInsets.only(top: 5),
                            decoration: const BoxDecoration(
                              color: AppTheme.primaryBlue,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      notification.message,
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: notification.color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            notification.category,
                            style: TextStyle(
                              color: notification.color,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          notification.time,
                          style: const TextStyle(
                            color: AppTheme.mutedGray,
                            fontSize: 10,
                          ),
                        ),
                        if (!notification.isRead) ...[
                          const SizedBox(width: 8),
                          PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 150,
                            ),
                            iconSize: 20,
                            tooltip: 'Notification options',
                            onSelected: (value) {
                              if (value == 'read') {
                                _markAsRead(notification);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'read',
                                child: Text('Mark as read'),
                              ),
                            ],
                            child: const Icon(
                              Icons.more_horiz,
                              size: 20,
                              color: AppTheme.mutedGray,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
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
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.notifications_none_rounded,
              size: 72,
              color: AppTheme.mutedGray.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              _filter == 'Unread'
                  ? 'No unread notifications'
                  : 'No notifications found',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.black,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'New order, inventory, and delivery updates will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.mutedGray,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            if (_filter != 'All')
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _filter = 'All';
                  });
                },
                child: const Text('View all notifications'),
              ),
          ],
        ),
      ),
    );
  }
}

class _AppNotification {
  final String id;
  final String sortKey;
  final String title;
  final String message;
  final String category;
  final String time;
  final IconData icon;
  final Color color;
  bool isRead = false;

  _AppNotification({
    required this.id,
    this.sortKey = '',
    required this.title,
    required this.message,
    required this.category,
    required this.time,
    required this.icon,
    required this.color,
  });
}
