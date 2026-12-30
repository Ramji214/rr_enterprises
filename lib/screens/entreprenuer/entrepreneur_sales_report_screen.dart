import 'package:flutter/material.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/entrepreneur_service.dart';

class EntrepreneurSalesReportScreen extends StatefulWidget {
  const EntrepreneurSalesReportScreen({super.key});

  @override
  State<EntrepreneurSalesReportScreen> createState() =>
      _EntrepreneurSalesReportScreenState();
}

class _EntrepreneurSalesReportScreenState
    extends State<EntrepreneurSalesReportScreen> {
  String _selectedPeriod = 'This Month';

  /// Her submitted Sales Invoices from RR (what she bought and was billed).
  /// Her sales to end customers are not recorded in the ERP yet.
  EntrepreneurData? _data;
  List<Map<String, dynamic>> _invoiceDocs = [];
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
      final docs = await RrApi.documents(Doctypes.salesInvoice, data.invoices.take(50));
      if (!mounted) return;
      setState(() {
        _data = data;
        _invoiceDocs = docs;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  DateTime get _from {
    final now = DateTime.now();
    switch (_selectedPeriod) {
      case 'This Week':
        final d = now.subtract(Duration(days: now.weekday - 1));
        return DateTime(d.year, d.month, d.day);
      case 'This Year':
        return DateTime(now.year);
      default:
        return DateTime(now.year, now.month);
    }
  }

  List<Map<String, dynamic>> get _periodInvoices => _invoiceDocs
      .where((i) => !(DateTime.tryParse(str(i['posting_date'])) ?? DateTime(1970)).isBefore(_from))
      .toList();

  List<_SaleRecord> get _sales => _periodInvoices
      .map((i) => _SaleRecord(
            orderId: str(i['name']),
            customer: 'Billed to ${str(i['customer'])}',
            date: fmtDate(i['posting_date']),
            kits: toNum(i['total_qty']).round(),
            amount: toNum(i['grand_total']).round(),
            status: str(i['status'], 'Submitted') == 'Paid' ? 'Completed' : str(i['status'], 'Submitted'),
          ))
      .toList();

  num get _total => _periodInvoices.fold<num>(0, (s, i) => s + toNum(i['grand_total']));
  num get _units => _periodInvoices.fold<num>(0, (s, i) => s + toNum(i['total_qty']));
  int get _paid => _periodInvoices.where((i) => i['status'] == 'Paid').length;
  int get _unpaid => _periodInvoices.length - _paid;

  /// Invoiced amount for each of the last six months (oldest first).
  List<(String, num)> get _monthly {
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final now = DateTime.now();
    return [
      for (var k = 5; k >= 0; k--)
        () {
          final m = DateTime(now.year, now.month - k);
          final total = (_data?.invoices ?? const [])
              .where((i) {
                final d = DateTime.tryParse(str(i['posting_date']));
                return d != null && d.year == m.year && d.month == m.month;
              })
              .fold<num>(0, (s, i) => s + toNum(i['grand_total']));
          return (names[m.month - 1], total);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: AppTheme.white,
        elevation: 0,
        title: const Text(
          'Sales Report',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Your Purchases & Billing',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Invoices from RR Enterprises for your orders.',
              style: TextStyle(color: AppTheme.mutedGray, fontSize: 13),
            ),
            const SizedBox(height: 18),
            _periodSelector(),
            const SizedBox(height: 16),
            if (_loading || _error != null)
              ApiStateView(
                loading: _loading,
                error: _error,
                onRetry: _load,
                compact: true,
                child: const SizedBox.shrink(),
              ),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    title: 'Invoiced',
                    value: fmtMoneyCompact(_total),
                    subtitle: 'Billed amount',
                    icon: Icons.currency_rupee_rounded,
                    accent: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricCard(
                    title: 'Units',
                    value: fmtQty(_units),
                    subtitle: 'Units billed',
                    icon: Icons.shopping_bag_outlined,
                    accent: AppTheme.gold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    title: 'Paid',
                    value: '$_paid',
                    subtitle: 'Invoices paid',
                    icon: Icons.check_circle_outline,
                    accent: Color(0xFF23865A),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricCard(
                    title: 'Due',
                    value: '$_unpaid',
                    subtitle: '${fmtMoneyCompact(_data?.outstanding ?? 0)} outstanding',
                    icon: Icons.pending_actions_outlined,
                    accent: const Color(0xFFB7791F),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            _sectionTitle('Billing Overview', 'Invoiced amount, last six months'),
            const SizedBox(height: 12),
            _SalesChart(data: _monthly),
            const SizedBox(height: 22),
            _sectionTitle('Recent Invoices', 'In the selected period'),
            const SizedBox(height: 12),
            if (!_loading && _sales.isEmpty)
              const Text('No invoices in this period.',
                  style: TextStyle(color: AppTheme.mutedGray, fontSize: 12)),
            ..._sales.map((sale) => _SaleCard(sale: sale)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppTheme.gold.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.gold.withValues(alpha: 0.45),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Color(0xFF946200),
                    size: 19,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Live from the ERP: your submitted Sales Invoices. Sales to '
                      'your own customers are not recorded in the ERP yet.',
                      style: TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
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

  Widget _periodSelector() {
    const periods = ['This Week', 'This Month', 'This Year'];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Row(
        children: periods.map((period) {
          final selected = _selectedPeriod == period;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedPeriod = period),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? AppTheme.darkBlue : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  period,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected ? AppTheme.white : AppTheme.mutedGray,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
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
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(color: AppTheme.mutedGray, fontSize: 12),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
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
      padding: const EdgeInsets.all(14),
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
              color: accent.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: accent, size: 19),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 20,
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
            style: const TextStyle(color: AppTheme.mutedGray, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _SalesChart extends StatelessWidget {
  const _SalesChart({required this.data});

  /// (month label, amount), oldest first.
  final List<(String, num)> data;

  @override
  Widget build(BuildContext context) {
    final max = data.fold<num>(0, (m, e) => e.$2 > m ? e.$2 : m);
    final values = [for (final e in data) max == 0 ? 0.02 : (e.$2 / max).clamp(0.02, 1.0).toDouble()];
    final months = [for (final e in data) e.$1];
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 16, 15, 13),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sales growth',
            style: TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Peak month: ${fmtMoneyCompact(max)}',
            style: const TextStyle(color: AppTheme.mutedGray, fontSize: 11),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 145,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(values.length, (index) {
                final isLatest = index == values.length - 1;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: values[index],
                              child: Container(
                                width: 25,
                                decoration: BoxDecoration(
                                  color: isLatest
                                      ? AppTheme.gold
                                      : AppTheme.primaryBlue.withValues(
                                          alpha: 0.78,
                                        ),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          months[index],
                          style: TextStyle(
                            color: isLatest
                                ? AppTheme.darkBlue
                                : AppTheme.mutedGray,
                            fontSize: 10,
                            fontWeight:
                                isLatest ? FontWeight.w800 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _SaleRecord {
  const _SaleRecord({
    required this.orderId,
    required this.customer,
    required this.date,
    required this.kits,
    required this.amount,
    required this.status,
  });

  final String orderId;
  final String customer;
  final String date;
  final int kits;
  final int amount;
  final String status;
}

class _SaleCard extends StatelessWidget {
  const _SaleCard({required this.sale});

  final _SaleRecord sale;

  @override
  Widget build(BuildContext context) {
    final completed = sale.status == 'Completed';
    final statusColor =
        completed ? const Color(0xFF23865A) : const Color(0xFFB7791F);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sale.orderId,
                  style: const TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  sale.status,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              const Icon(
                Icons.person_outline_rounded,
                color: AppTheme.mutedGray,
                size: 17,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  sale.customer,
                  style: const TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '₹${sale.amount.toString()}',
                style: const TextStyle(
                  color: AppTheme.darkBlue,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                color: AppTheme.mutedGray,
                size: 13,
              ),
              const SizedBox(width: 6),
              Text(
                sale.date,
                style: const TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 10,
                ),
              ),
              const Spacer(),
              Text(
                '${sale.kits} kit${sale.kits == 1 ? '' : 's'}',
                style: const TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
