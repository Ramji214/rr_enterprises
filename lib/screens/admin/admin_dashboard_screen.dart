
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/auth_service.dart';
import 'package:rr_enterprises/services/dashboard_api_service.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _selectedIndex = 0;

  bool _loading = true;
  Object? _error;
  int _totalWomen = 0;
  int _newWomen = 0;
  int _activeWomen = 0;
  int _pendingRequests = 0;
  Map<String, dynamic> _salesCard = const {};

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
      final monthStart = DateTime(DateTime.now().year, DateTime.now().month);
      final results = await Future.wait<Object>([
        RrApi.docs.count(Doctypes.entrepreneur),
        RrApi.docs.count(Doctypes.entrepreneur, filters: {'status': 'Active'}),
        RrApi.docs.count(Doctypes.entrepreneur, filters: [
          ['creation', '>=', apiDate(monthStart)],
        ]),
        RrApi.docs.count(Doctypes.salesOrder, filters: {'docstatus': 0}),
        DashboardApiService.instance.fetchSummary(),
      ]);
      final cards = (results[4] as Map<String, dynamic>)['cards'];
      if (!mounted) return;
      setState(() {
        _totalWomen = results[0] as int;
        _activeWomen = results[1] as int;
        _newWomen = results[2] as int;
        _pendingRequests = results[3] as int;
        _salesCard = cards is List
            ? Map<String, dynamic>.from(cards.whereType<Map>().firstWhere(
                (c) => c['key'] == 'total_sales',
                orElse: () => const {},
              ))
            : const {};
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const List<_AdminModule> _modules = [
    _AdminModule(
      title: 'Women Entrepreneurs',
      subtitle: 'Manage entrepreneur profiles',
      icon: Icons.groups_rounded,
      route: '/admin/entrepreneurs',
    ),
    _AdminModule(
      title: 'Orders',
      subtitle: 'Review and process orders',
      icon: Icons.receipt_long_rounded,
      route: '/admin/orders',
    ),
    _AdminModule(
      title: 'Replenishments',
      subtitle: 'Review stock requests',
      icon: Icons.autorenew_rounded,
      route: '/admin/replenishments',
    ),
    _AdminModule(
      title: 'Inventory',
      subtitle: 'Products and stock management',
      icon: Icons.inventory_2_rounded,
      route: '/admin/inventory',
    ),
    _AdminModule(
      title: 'Kit Management',
      subtitle: 'Configure the four price slabs',
      icon: Icons.widgets_rounded,
      route: '/admin/kits',
    ),
    _AdminModule(
      title: 'Logistics',
      subtitle: 'Manage dispatch and delivery',
      icon: Icons.local_shipping_rounded,
      route: '/admin/logistics',
    ),
    _AdminModule(
      title: 'Notifications',
      subtitle: 'Alerts and updates',
      icon: Icons.notifications_active_rounded,
      route: '/admin/notifications',
    ),
  ];

  void _openModule(_AdminModule module) {
    context.go(module.route);
  }

  void _onBottomNavigation(int index) {
    setState(() => _selectedIndex = index);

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
        context.go('/admin/replenishments');
        break;
    }
  }

  Widget _buildAdminDrawer() {
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF082E65), Color(0xFF229BF4)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.storefront_rounded, color: Colors.white, size: 34),
                  SizedBox(height: 12),
                  Text(
                    'SAMANAPERN SHAKTI',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'RR Enterprises • Admin',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'ADMIN MODULES',
                  style: TextStyle(
                    color: Color(0xFF707070),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: _modules.length,
                separatorBuilder: (_, _) => const SizedBox(height: 2),
                itemBuilder: (drawerContext, index) {
                  final module = _modules[index];
                  return ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: _ModuleIcon(icon: module.icon),
                    title: Text(
                      module.title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      module.subtitle,
                      style: const TextStyle(fontSize: 10),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                    onTap: () {
                      Navigator.pop(drawerContext);
                      _openModule(module);
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.settings_rounded, color: AppTheme.darkBlue),
                    title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/admin/settings');
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.account_circle_rounded, color: AppTheme.darkBlue),
                    title: const Text('My Profile', style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/admin/profile');
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      drawer: _buildAdminDrawer(),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _buildHeader()),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _buildGreetingCard(),
                  const SizedBox(height: 24),
                  _buildSectionHeading(
                    'Executive Overview',
                    'Live from ERP',
                    Icons.analytics_outlined,
                  ),
                  const SizedBox(height: 12),
                  ApiStateView(
                    loading: _loading,
                    error: _error,
                    onRetry: _load,
                    child: _buildKpiGrid(),
                  ),
                  const SizedBox(height: 18),
                  _buildPendingAlert(),
                  const SizedBox(height: 26),
                  _buildSectionHeading(
                    'Core Admin Modules',
                    'All 7 Modules',
                    Icons.apps_rounded,
                  ),
                  const SizedBox(height: 12),
                  _buildModuleGrid(),
                  const SizedBox(height: 18),
                  _buildFooterNote(),
                  const SizedBox(height: 24),
                ]),
              ),
            ),
          ],
        ),
        ),
      ),
      bottomNavigationBar: _buildBottomNavigation(),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      color: Colors.white,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppTheme.primaryBlue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.storefront_rounded,
              color: AppTheme.darkBlue,
              size: 28,
            ),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAMANAPERN SHAKTI',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF082E65),
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'RR Enterprises  •  Admin',
                  style: TextStyle(
                    color: Color(0xFF707070),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.go('/admin/notifications'),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          Builder(
            builder: (scaffoldContext) => IconButton(
              tooltip: 'Open admin navigation',
              onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
              icon: const Icon(Icons.menu_rounded),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGreetingCard() {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good Morning'
        : hour < 17
            ? 'Good Afternoon'
            : 'Good Evening';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6EAF0)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.darkBlue.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$greeting, ${AuthService.instance.currentUser?.displayName ?? 'Admin'}!',
            style: const TextStyle(
              color: Color(0xFF082E65),
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Ready to kick-start your day?',
            style: TextStyle(
              color: Color(0xFF707070),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeading(
    String title,
    String trailing,
    IconData icon,
  ) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.darkBlue, size: 21),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xFF17171A),
            ),
          ),
        ),
        Text(
          trailing,
          style: const TextStyle(
            fontSize: 10,
            color: Color(0xFF707070),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildKpiGrid() {
    final activeRate = _totalWomen == 0
        ? '0%'
        : '${(_activeWomen * 100 / _totalWomen).toStringAsFixed(1)}%';
    final delta = _salesCard['delta'];
    final kpis = [
      _KpiData(
        title: 'Total Women',
        value: groupDigits(_totalWomen),
        subtitle: '+$_newWomen this month',
        icon: Icons.groups_rounded,
        accent: const Color(0xFF229BF4),
        tag: '+$_newWomen',
      ),
      _KpiData(
        title: 'Active',
        value: groupDigits(_activeWomen),
        subtitle: '$activeRate active rate',
        icon: Icons.bolt_rounded,
        accent: const Color(0xFF219653),
        tag: activeRate,
      ),
      _KpiData(
        title: 'Total Sales',
        value: fmtMoneyCompact(_salesCard['value']),
        subtitle: str(_salesCard['caption'], 'This month'),
        icon: Icons.payments_rounded,
        accent: const Color(0xFFB7791F),
        tag: delta is num
            ? '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}%'
            : 'Monthly',
      ),
      _KpiData(
        title: 'Replenishments',
        value: groupDigits(_pendingRequests),
        subtitle: 'Draft orders pending review',
        icon: Icons.pending_actions_rounded,
        accent: const Color(0xFFDC9A16),
        tag: 'Action',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - 12) / 2;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: kpis
              .map(
                (kpi) => SizedBox(
                  width: cardWidth,
                  child: _KpiCard(data: kpi),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildPendingAlert() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5E8),
        border: Border.all(color: const Color(0xFFF5D7A4)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: Color(0xFFFFD36B),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.priority_high_rounded,
              color: Color(0xFF6B4700),
              size: 27,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_pendingRequests Replenishments Pending',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Stock requests requiring review',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF707070),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => context.go('/admin/replenishments'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.darkBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Review',
              style: TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModuleGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final cardWidth = (constraints.maxWidth - (spacing * 2)) / 3;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: _modules
              .map(
                (module) => SizedBox(
                  width: cardWidth,
                  child: _ModuleCard(
                    module: module,
                    onTap: () => _openModule(module),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildFooterNote() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6E9EF)),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: Color(0xFF707070),
            size: 19,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Figures are live from the RR Enterprises ERP. Pull down to refresh.',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF707070),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation() {
    return NavigationBar(
      selectedIndex: _selectedIndex,
      backgroundColor: Colors.white,
      indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.12),
      onDestinationSelected: _onBottomNavigation,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard_rounded),
          label: 'Dashboard',
        ),
        NavigationDestination(
          icon: Icon(Icons.groups_outlined),
          selectedIcon: Icon(Icons.groups_rounded),
          label: 'Women',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon: Icon(Icons.receipt_long_rounded),
          label: 'Orders',
        ),
        NavigationDestination(
          icon: Icon(Icons.autorenew_rounded),
          label: 'Requests',
        ),
      ],
    );
  }
}

class _KpiData {
  final String title;
  final String value;
  final String subtitle;
  final String tag;
  final IconData icon;
  final Color accent;

  const _KpiData({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.tag,
    required this.icon,
    required this.accent,
  });
}

class _KpiCard extends StatelessWidget {
  final _KpiData data;

  const _KpiCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 155),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE9ECF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: data.accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  data.icon,
                  color: data.accent,
                  size: 21,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: data.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    data.tag,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: data.accent,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              data.value,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                color: Color(0xFF17171A),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            data.title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            data.subtitle,
            style: const TextStyle(
              fontSize: 10,
              color: Color(0xFF707070),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminModule {
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;

  const _AdminModule({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
  });
}

class _ModuleIcon extends StatelessWidget {
  final IconData icon;

  const _ModuleIcon({required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppTheme.primaryBlue.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(
        icon,
        color: AppTheme.darkBlue,
        size: 18,
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  final _AdminModule module;
  final VoidCallback onTap;

  const _ModuleCard({
    required this.module,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 100),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE9ECF2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ModuleIcon(icon: module.icon),
                  const Spacer(),
                  const Icon(
                    Icons.arrow_outward_rounded,
                    color: Color(0xFF707070),
                    size: 14,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                module.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                module.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9,
                  color: Color(0xFF707070),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
