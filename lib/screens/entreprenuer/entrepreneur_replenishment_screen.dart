import 'package:flutter/material.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/entrepreneur_service.dart';

class EntrepreneurReplenishmentScreen extends StatefulWidget {
  const EntrepreneurReplenishmentScreen({super.key});

  @override
  State<EntrepreneurReplenishmentScreen> createState() =>
      _EntrepreneurReplenishmentScreenState();
}

class _EntrepreneurReplenishmentScreenState
    extends State<EntrepreneurReplenishmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController(text: '5');
  final _addressController = TextEditingController();
  final _remarksController = TextEditingController();
  DateTime? _deliveryDate;

  /// Published kits (enabled Product Bundles), else all active items.
  List<Map<String, dynamic>> _kits = [];
  String? _kit;
  EntrepreneurData? _data;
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
      final results = await Future.wait<Object>([
        EntrepreneurService.load(),
        RrApi.all(Doctypes.productBundle, filters: {'disabled': 0}),
        RrApi.all(Doctypes.item, filters: {'disabled': 0}, sortBy: 'item_name', sortOrder: 'asc'),
      ]);
      final bundles = results[1] as List<Map<String, dynamic>>;
      final items = results[2] as List<Map<String, dynamic>>;
      final bundleCodes = bundles.map((b) => str(b['new_item_code'])).toSet();
      final kits = items.where((i) => bundleCodes.contains(i['name'])).toList();
      if (!mounted) return;
      setState(() {
        _data = results[0] as EntrepreneurData;
        _kits = kits.isEmpty ? items : kits;
        _kit ??= _kits.isEmpty ? null : _kits.first['name'].toString();
        final e = _data!.doc;
        if (_addressController.text.isEmpty) {
          _addressController.text = [e['address_line_1'], e['address_line_2'], e['city'], e['state'], e['pincode']]
              .map(str)
              .where((x) => x.isNotEmpty)
              .join(', ');
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _addressController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _deliveryDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 180)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppTheme.darkBlue,
            onPrimary: AppTheme.white,
            surface: AppTheme.white,
            onSurface: AppTheme.darkBlue,
          ),
        ),
        child: child!,
      ),
    );

    if (selected != null) {
      setState(() => _deliveryDate = selected);
    }
  }

  /// Sends the request as a draft Sales Order for her customer; RR approves
  /// it from Admin > Replenishments.
  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) return;

    if (_deliveryDate == null) {
      showMessage(context, 'Please select a preferred delivery date.');
      return;
    }
    final customer = _data?.customer ?? '';
    if (customer.isEmpty) {
      showMessage(context, 'Your profile has no linked customer yet. Please contact RR Enterprises.');
      return;
    }
    if (_kit == null) {
      showMessage(context, 'Select a kit.');
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await RrApi.docs.createDocument(Doctypes.salesOrder, {
        'customer': customer,
        'company': await RrApi.defaultCompany(),
        'transaction_date': today(),
        'delivery_date': apiDate(_deliveryDate!),
        'remarks': [
          'Replenishment request from ${_data!.name} (${_data!.id})',
          'Deliver to: ${_addressController.text.trim()}',
          if (_remarksController.text.trim().isNotEmpty) _remarksController.text.trim(),
        ].join('\n'),
        'items': [
          {'item_code': _kit, 'qty': int.parse(_quantityController.text.trim())},
        ],
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Request sent'),
          content: Text(
            'Your request ${saved['name']} was sent to RR Enterprises. '
            'You can follow it in My Orders.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
          'Request Replenishment',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _stockSummary(),
              const SizedBox(height: 20),
              const Text(
                'Replenishment Details',
                style: TextStyle(
                  color: AppTheme.darkBlue,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Enter the quantity and delivery details for your request.',
                style: TextStyle(color: AppTheme.mutedGray, fontSize: 12),
              ),
              const SizedBox(height: 16),
              if (_loading || _error != null)
                ApiStateView(
                  loading: _loading,
                  error: _error,
                  onRetry: _load,
                  compact: true,
                  child: const SizedBox.shrink(),
                ),
              _fieldLabel('Kit'),
              DropdownButtonFormField<String>(
                initialValue: _kit,
                isExpanded: true,
                decoration: _inputDecoration(
                  hint: 'Select a kit',
                  prefixIcon: Icons.widgets_outlined,
                ),
                items: _kits
                    .map((k) => DropdownMenuItem(
                          value: k['name'].toString(),
                          child: Text(
                            '${str(k['item_name'], k['name'].toString())} • ${fmtMoney(k['standard_selling_rate'])}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                validator: (v) => v == null ? 'Select a kit' : null,
                onChanged: (v) => setState(() => _kit = v),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Number of kits'),
              TextFormField(
                controller: _quantityController,
                keyboardType: TextInputType.number,
                decoration: _inputDecoration(
                  hint: 'Enter kit quantity',
                  prefixIcon: Icons.inventory_2_outlined,
                ),
                validator: (value) {
                  final quantity = int.tryParse(value?.trim() ?? '');
                  if (quantity == null || quantity < 1) {
                    return 'Enter a valid quantity (minimum 1).';
                  }
                  if (quantity > 100) {
                    return 'Maximum 100 kits per request.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _fieldLabel('Preferred delivery date'),
              InkWell(
                onTap: _selectDate,
                borderRadius: BorderRadius.circular(9),
                child: InputDecorator(
                  decoration: _inputDecoration(
                    hint: 'Choose delivery date',
                    prefixIcon: Icons.calendar_month_outlined,
                  ),
                  child: Text(
                    _deliveryDate == null
                        ? 'Choose delivery date'
                        : '${_deliveryDate!.day.toString().padLeft(2, '0')}/'
                            '${_deliveryDate!.month.toString().padLeft(2, '0')}/'
                            '${_deliveryDate!.year}',
                    style: TextStyle(
                      color: _deliveryDate == null
                          ? AppTheme.mutedGray
                          : AppTheme.darkBlue,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Delivery address'),
              TextFormField(
                controller: _addressController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: _inputDecoration(
                  hint: 'Enter complete delivery address',
                  prefixIcon: Icons.location_on_outlined,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter the delivery address.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _fieldLabel('Remarks (optional)'),
              TextFormField(
                controller: _remarksController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: _inputDecoration(
                  hint: 'Add any additional instructions',
                  prefixIcon: Icons.notes_rounded,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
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
                        'Your request is sent to RR Enterprises for approval. '
                        'You can follow it in My Orders.',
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
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _saving || _loading ? null : _submitRequest,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(_saving ? 'SENDING...' : 'SUBMIT REQUEST'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.darkBlue,
                    foregroundColor: AppTheme.white,
                    minimumSize: const Size.fromHeight(49),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stockSummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Row(
        children: [
          Container(
            height: 44,
            width: 44,
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              color: Color(0xFF946200),
              size: 23,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Units received so far',
                  style: TextStyle(color: AppTheme.mutedGray, fontSize: 11),
                ),
                const SizedBox(height: 3),
                Text(
                  '${fmtQty(_data?.receivedTotal ?? 0)} units',
                  style: const TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${_data?.pendingOrders ?? 0} open',
              style: const TextStyle(
                color: Color(0xFF946200),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        label,
        style: const TextStyle(
          color: AppTheme.darkBlue,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData prefixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppTheme.mutedGray, fontSize: 12),
      prefixIcon: Icon(prefixIcon, color: AppTheme.primaryBlue, size: 19),
      filled: true,
      fillColor: AppTheme.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: Color(0xFFE2E7EF)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: Color(0xFFE2E7EF)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: AppTheme.primaryBlue, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }
}
