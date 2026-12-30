import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/auth_service.dart';
import 'package:rr_enterprises/services/entrepreneur_service.dart';

class EntrepreneurDashboardScreen extends StatefulWidget {
  const EntrepreneurDashboardScreen({super.key});

  @override
  State<EntrepreneurDashboardScreen> createState() =>
      _EntrepreneurDashboardScreenState();
}

class _EntrepreneurDashboardScreenState
    extends State<EntrepreneurDashboardScreen> {
  EntrepreneurData? _data;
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
      final data = await EntrepreneurService.load();
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _stock => fmtQty(_data?.receivedTotal ?? 0);

  @override
  Widget build(
    BuildContext context,
  ) {
    final monthStart = DateTime(DateTime.now().year, DateTime.now().month);
    return Scaffold(
      backgroundColor: const Color(
        0xFFF5F7FB,
      ),
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: AppTheme.white,
        elevation: 0,
        title: const Text(
          'RR Enterprises',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () => _showMessage(
              context,
              'No new notifications.',
            ),
            icon: const Icon(
              Icons.notifications_outlined,
            ),
            tooltip: 'Notifications',
          ),
          IconButton(
            onPressed: () => _showLogoutDialog(
              context,
            ),
            icon: const Icon(
              Icons.logout_rounded,
            ),
            tooltip: 'Logout',
          ),
          const SizedBox(
            width: 4,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
          padding: const EdgeInsets.all(
            16,
          ),
          children: [
            Text(
              'Welcome, ${_data?.name ?? AuthService.instance.currentUser?.displayName ?? 'Entrepreneur'}!',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.darkBlue,
              ),
            ),
            const SizedBox(
              height: 5,
            ),
            const Text(
              'Here is your business overview.',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.mutedGray,
              ),
            ),
            const SizedBox(
              height: 20,
            ),
            if (_loading || _error != null)
              ApiStateView(
                loading: _loading,
                error: _error,
                onRetry: _load,
                child: const SizedBox.shrink(),
              ),

            // KPI cards
            Row(
              children: [
                Expanded(
                  child: _SummaryCard(
                    title: 'My Stock',
                    value: _stock,
                    subtitle: 'Units received',
                    icon: Icons.inventory_2_outlined,
                    accent: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(
                  width: 12,
                ),
                Expanded(
                  child: _SummaryCard(
                    title: 'Invoices',
                    value: '${_data?.invoices.length ?? 0}',
                    subtitle: 'Billed to you',
                    icon: Icons.shopping_bag_outlined,
                    accent: AppTheme.gold,
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 12,
            ),
            Row(
              children: [
                Expanded(
                  child: _SummaryCard(
                    title: 'This Month',
                    value: fmtMoneyCompact(_data?.invoicedSince(monthStart) ?? 0),
                    subtitle: 'Invoiced amount',
                    icon: Icons.currency_rupee_rounded,
                    accent: AppTheme.navyBlue,
                  ),
                ),
                const SizedBox(
                  width: 12,
                ),
                Expanded(
                  child: _SummaryCard(
                    title: 'Pending Orders',
                    value: '${_data?.pendingOrders ?? 0}',
                    subtitle: 'Needs attention',
                    icon: Icons.pending_actions_outlined,
                    accent: const Color(
                      0xFFB7791F,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 22,
            ),

            // Stock reminder
            Container(
              padding: const EdgeInsets.all(
                16,
              ),
              decoration: BoxDecoration(
                color: AppTheme.white,
                borderRadius: BorderRadius.circular(
                  12,
                ),
                border: Border.all(
                  color: const Color(
                    0xFFE2E7EF,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: 0.025,
                    ),
                    blurRadius: 8,
                    offset: const Offset(
                      0,
                      3,
                    ),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        height: 36,
                        width: 36,
                        decoration: BoxDecoration(
                          color: AppTheme.gold.withValues(
                            alpha: 0.16,
                          ),
                          borderRadius: BorderRadius.circular(
                            9,
                          ),
                        ),
                        child: const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(
                            0xFF9A6900,
                          ),
                          size: 21,
                        ),
                      ),
                      const SizedBox(
                        width: 10,
                      ),
                      const Expanded(
                        child: Text(
                          'Stock Reminder',
                          style: TextStyle(
                            color: AppTheme.darkBlue,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _smallStatus(
                        'Low stock',
                      ),
                    ],
                  ),
                  const SizedBox(
                    height: 12,
                  ),
                  Text(
                    'You have received $_stock units so far. Request replenishment when '
                    'you need additional stock.',
                    style: const TextStyle(
                      color: AppTheme.mutedGray,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(
                    height: 14,
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => context.push('/entrepreneur/replenishment'),
                      icon: const Icon(
                        Icons.add_box_outlined,
                        size: 18,
                      ),
                      label: const Text(
                        'REQUEST REPLENISHMENT',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.darkBlue,
                        foregroundColor: AppTheme.white,
                        minimumSize: const Size.fromHeight(
                          46,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            8,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(
              height: 22,
            ),

            _sectionHeading(
              'Quick Actions',
              'Access your business modules',
            ),
            const SizedBox(
              height: 12,
            ),
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.receipt_long_outlined,
                    title: 'My Orders',
                    subtitle: 'View order history',
                    onTap: () => context.push(
                      '/entrepreneur/orders',
                    ),
                  ),
                ),
                const SizedBox(
                  width: 12,
                ),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.inventory_2_outlined,
                    title: 'My Inventory',
                    subtitle: 'Check available kits',
                    onTap: () => context.push(
                      '/entrepreneur/inventory',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 12,
            ),
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.bar_chart_rounded,
                    title: 'Sales Report',
                    subtitle: 'Review your sales',
                    onTap: () => context.push('/entrepreneur/sales-report'),
                  ),
                ),
                const SizedBox(
                  width: 12,
                ),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.person_outline_rounded,
                    title: 'My Profile',
                    subtitle: 'View your details',
                    onTap: () => context.push('/entrepreneur/profile'),
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 22,
            ),

            _sectionHeading(
              'Starter Kit',
              'Your entrepreneur product package',
            ),
            const SizedBox(
              height: 12,
            ),
            Container(
              padding: const EdgeInsets.all(
                16,
              ),
              decoration: BoxDecoration(
                color: AppTheme.white,
                borderRadius: BorderRadius.circular(
                  12,
                ),
                border: Border.all(
                  color: const Color(
                    0xFFE2E7EF,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: 0.025,
                    ),
                    blurRadius: 8,
                    offset: const Offset(
                      0,
                      3,
                    ),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Complete Entrepreneur Starter Kit',
                    style: TextStyle(
                      color: AppTheme.darkBlue,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(
                    height: 7,
                  ),
                  const Text(
                    'Includes all five product brands in one complete kit.',
                    style: TextStyle(
                      color: AppTheme.mutedGray,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(
                    height: 14,
                  ),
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
                  const SizedBox(
                    height: 7,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.gold.withValues(
                        alpha: 0.13,
                      ),
                      borderRadius: BorderRadius.circular(
                        8,
                      ),
                      border: Border.all(
                        color: AppTheme.gold.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Entrepreneur Price',
                            style: TextStyle(
                              color: AppTheme.darkBlue,
                              fontSize: 13,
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
            ),
            const SizedBox(
              height: 20,
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _sectionHeading(
    String title,
    String subtitle,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppTheme.darkBlue,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(
          height: 3,
        ),
        Text(
          subtitle,
          style: const TextStyle(
            color: AppTheme.mutedGray,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _smallStatus(
    String text,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: AppTheme.gold.withValues(
          alpha: 0.16,
        ),
        borderRadius: BorderRadius.circular(
          6,
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(
            0xFF946200,
          ),
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  static void _showMessage(
    BuildContext context,
    String message,
  ) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(
      SnackBar(
        content: Text(
          message,
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showLogoutDialog(
    BuildContext context,
  ) {
    showDialog<
      void
    >(
      context: context,
      builder:
          (
            dialogContext,
          ) => AlertDialog(
            title: const Text(
              'Logout',
            ),
            content: const Text(
              'Do you want to log out?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(
                  dialogContext,
                ),
                child: const Text(
                  'Cancel',
                ),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(
                    dialogContext,
                  );
                  await AuthService.instance.logout();
                  if (context.mounted) {
                    context.go(
                      '/login',
                    );
                  }
                },
                child: const Text(
                  'Yes',
                ),
              ),
            ],
          ),
    );
  }
}

class _SummaryCard
    extends
        StatelessWidget {
  const _SummaryCard({required this.title, required this.value, required this.subtitle, required this.icon, required this.accent});

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      constraints: const BoxConstraints(
        minHeight: 142,
      ),
      padding: const EdgeInsets.all(
        14,
      ),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(
          12,
        ),
        border: Border.all(
          color: const Color(
            0xFFE2E7EF,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: 0.025,
            ),
            blurRadius: 8,
            offset: const Offset(
              0,
              3,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 34,
                width: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(
                    alpha: 0.10,
                  ),
                  borderRadius: BorderRadius.circular(
                    9,
                  ),
                ),
                child: Icon(
                  icon,
                  color: accent,
                  size: 19,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.more_horiz,
                color: Color(
                  0xFF9AA4B2,
                ),
                size: 19,
              ),
            ],
          ),
          const SizedBox(
            height: 13,
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(
            height: 3,
          ),
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(
            height: 2,
          ),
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

class _QuickAction
    extends
        StatelessWidget {
  const _QuickAction({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(
    BuildContext context,
  ) {
    return Material(
      color: AppTheme.white,
      borderRadius: BorderRadius.circular(
        11,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(
          11,
        ),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: 105,
          ),
          padding: const EdgeInsets.all(
            13,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              11,
            ),
            border: Border.all(
              color: const Color(
                0xFFE2E7EF,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withValues(
                    alpha: 0.09,
                  ),
                  borderRadius: BorderRadius.circular(
                    9,
                  ),
                ),
                child: Icon(
                  icon,
                  color: AppTheme.primaryBlue,
                  size: 21,
                ),
              ),
              const SizedBox(
                width: 9,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(
                      height: 4,
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 10,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.gold,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
