import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../services/api/rr_api.dart';

/// Which document the form creates and how its header fields are named.
class TransactionSpec {
  const TransactionSpec({
    required this.doctype,
    required this.title,
    this.partyField,
    this.partyDoctype,
    this.partyLabel,
    required this.dateField,
    this.dateLabel = 'Date',
    this.warehouseField = 'set_warehouse',
    this.warehouseLabel = 'Warehouse',
    this.secondDateField,
    this.secondDateLabel,
    this.rateEditable = false,
    this.stockEntryTypes,
  });

  final String doctype;
  final String title;
  final String? partyField;
  final String? partyDoctype;
  final String? partyLabel;
  final String dateField;
  final String dateLabel;
  final String? warehouseField;
  final String warehouseLabel;
  final String? secondDateField;
  final String? secondDateLabel;

  /// Sales/Purchase Orders take the rate from the Item; others may edit it.
  final bool rateEditable;

  /// Stock Entry only: entry types; adds From/To warehouse fields.
  final List<String>? stockEntryTypes;

  static const salesOrder = TransactionSpec(
    doctype: Doctypes.salesOrder,
    title: 'Sales Order',
    partyField: 'customer',
    partyDoctype: Doctypes.customer,
    partyLabel: 'Customer',
    dateField: 'transaction_date',
    dateLabel: 'Order date',
    warehouseLabel: 'Source warehouse',
    secondDateField: 'delivery_date',
    secondDateLabel: 'Expected delivery',
  );

  static const purchaseOrder = TransactionSpec(
    doctype: Doctypes.purchaseOrder,
    title: 'Purchase Order',
    partyField: 'supplier',
    partyDoctype: Doctypes.supplier,
    partyLabel: 'Supplier',
    dateField: 'transaction_date',
    dateLabel: 'Order date',
    warehouseLabel: 'Target warehouse',
    secondDateField: 'schedule_date',
    secondDateLabel: 'Required by',
  );

  static const stockEntry = TransactionSpec(
    doctype: Doctypes.stockEntry,
    title: 'Stock Entry',
    dateField: 'posting_date',
    dateLabel: 'Posting date',
    warehouseField: null,
    stockEntryTypes: ['Material Receipt', 'Material Issue', 'Material Transfer'],
  );
}

/// Opens the create (or, with [existing], edit) form as a full-screen page.
/// Returns the saved document, or null when cancelled.
Future<Map<String, dynamic>?> showTransactionForm(
  BuildContext context, {
  required TransactionSpec spec,
  Map<String, dynamic>? existing,
  String? fixedParty,
  String? initialStockEntryType,
  String? remarks,
}) {
  return Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _TransactionFormPage(
        spec: spec,
        existing: existing,
        fixedParty: fixedParty,
        initialStockEntryType: initialStockEntryType,
        remarks: remarks,
      ),
    ),
  );
}

class _ItemLine {
  _ItemLine({this.rowName, this.itemCode, String qty = '1', String rate = ''})
      : qty = TextEditingController(text: qty),
        rate = TextEditingController(text: rate);

  final String? rowName;
  String? itemCode;
  final TextEditingController qty;
  final TextEditingController rate;

  void dispose() {
    qty.dispose();
    rate.dispose();
  }
}

class _TransactionFormPage extends StatefulWidget {
  const _TransactionFormPage({
    required this.spec,
    this.existing,
    this.fixedParty,
    this.initialStockEntryType,
    this.remarks,
  });

  final TransactionSpec spec;
  final Map<String, dynamic>? existing;
  final String? fixedParty;
  final String? initialStockEntryType;
  final String? remarks;

  @override
  State<_TransactionFormPage> createState() => _TransactionFormPageState();
}

class _TransactionFormPageState extends State<_TransactionFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _remarks = TextEditingController();
  final List<_ItemLine> _lines = [];

  String? _party;
  String? _company;
  String? _warehouse;
  String? _fromWarehouse;
  String? _toWarehouse;
  String? _entryType;
  DateTime _date = DateTime.now();
  DateTime? _secondDate;
  bool _saving = false;

  List<Map<String, dynamic>> _items = const [];
  bool _itemsLoading = true;
  Object? _itemsError;

  TransactionSpec get spec => widget.spec;
  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final doc = widget.existing;
    if (doc != null) {
      _party = spec.partyField == null ? null : str(doc[spec.partyField]);
      _company = str(doc['company']);
      _warehouse = spec.warehouseField == null ? null : str(doc[spec.warehouseField]);
      _fromWarehouse = str(doc['from_warehouse']);
      _toWarehouse = str(doc['to_warehouse']);
      _entryType = str(doc['stock_entry_type']);
      _date = DateTime.tryParse(str(doc[spec.dateField])) ?? DateTime.now();
      if (spec.secondDateField != null) {
        _secondDate = DateTime.tryParse(str(doc[spec.secondDateField]));
      }
      _remarks.text = str(doc['remarks']);
      for (final row in (doc['items'] as List? ?? const []).whereType<Map>()) {
        _lines.add(_ItemLine(
          rowName: str(row['name']),
          itemCode: str(row['item_code']),
          qty: fmtQty(row['qty']).replaceAll(',', ''),
          rate: row['rate'] == null ? '' : toNum(row['rate']).toString(),
        ));
      }
    } else {
      _party = widget.fixedParty;
      _entryType = widget.initialStockEntryType ?? spec.stockEntryTypes?.first;
      _remarks.text = widget.remarks ?? '';
      RrApi.defaultCompany().then((c) {
        if (mounted && _company == null) setState(() => _company = c);
      }).catchError((_) {});
    }
    if (_lines.isEmpty) _lines.add(_ItemLine());
    _loadItems();
  }

  Future<void> _loadItems() async {
    setState(() {
      _itemsLoading = true;
      _itemsError = null;
    });
    try {
      final rows = await RrApi.all(Doctypes.item, sortBy: 'item_name', sortOrder: 'asc');
      if (mounted) setState(() => _items = rows);
    } catch (e) {
      if (mounted) setState(() => _itemsError = e);
    } finally {
      if (mounted) setState(() => _itemsLoading = false);
    }
  }

  @override
  void dispose() {
    _remarks.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? _item(String? code) {
    for (final i in _items) {
      if (i['name'] == code) return i;
    }
    return null;
  }

  num get _estimatedTotal {
    num total = 0;
    for (final l in _lines) {
      final qty = toNum(l.qty.text);
      final rate = l.rate.text.isNotEmpty
          ? toNum(l.rate.text)
          : toNum(_item(l.itemCode)?[spec.partyDoctype == Doctypes.supplier
              ? 'standard_buying_rate'
              : 'standard_selling_rate']);
      total += qty * rate;
    }
    return total;
  }

  Future<void> _pickDate({required bool second}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (second ? _secondDate : _date) ?? _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => second ? _secondDate = picked : _date = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final lines = _lines.where((l) => l.itemCode != null).toList();
    if (lines.isEmpty) {
      showMessage(context, 'Add at least one item.');
      return;
    }

    final data = <String, dynamic>{
      'company': ?_company,
      spec.dateField: apiDate(_date),
      if (spec.partyField != null) spec.partyField!: _party,
      if (spec.warehouseField != null && (_warehouse ?? '').isNotEmpty)
        spec.warehouseField!: _warehouse,
      if (spec.secondDateField != null && _secondDate != null)
        spec.secondDateField!: apiDate(_secondDate!),
      if (spec.stockEntryTypes != null) ...{
        'stock_entry_type': _entryType,
        if ((_fromWarehouse ?? '').isNotEmpty) 'from_warehouse': _fromWarehouse,
        if ((_toWarehouse ?? '').isNotEmpty) 'to_warehouse': _toWarehouse,
      },
      'remarks': _remarks.text.trim(),
      'items': [
        for (final l in lines)
          {
            if (l.rowName != null && l.rowName!.isNotEmpty) 'name': l.rowName,
            'item_code': l.itemCode,
            'qty': toNum(l.qty.text),
            if (spec.rateEditable && l.rate.text.trim().isNotEmpty)
              'rate': toNum(l.rate.text),
          },
      ],
    };
    if (_isEdit) data['modified'] = widget.existing!['modified'];

    setState(() => _saving = true);
    try {
      final saved = _isEdit
          ? await RrApi.docs.updateDocument(
              spec.doctype, widget.existing!['name'].toString(), data)
          : await RrApi.docs.createDocument(spec.doctype, data);
      if (!mounted) return;
      Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isStockEntry = spec.stockEntryTypes != null;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        title: Text(_isEdit
            ? 'Edit ${widget.existing!['name']}'
            : 'New ${spec.title}'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('SAVE',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (isStockEntry) ...[
              DropdownButtonFormField<String>(
                initialValue: _entryType,
                decoration: const InputDecoration(
                  labelText: 'Entry type',
                  border: OutlineInputBorder(),
                ),
                items: spec.stockEntryTypes!
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) => setState(() => _entryType = v),
              ),
              const SizedBox(height: 14),
            ],
            if (spec.partyField != null) ...[
              if (widget.fixedParty != null && !_isEdit)
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: spec.partyLabel,
                    border: const OutlineInputBorder(),
                  ),
                  child: Text(widget.fixedParty!),
                )
              else
                LinkDropdown(
                  doctype: spec.partyDoctype!,
                  label: spec.partyLabel!,
                  value: _party,
                  required: true,
                  onChanged: (v) => setState(() => _party = v),
                ),
              const SizedBox(height: 14),
            ],
            LinkDropdown(
              doctype: Doctypes.company,
              label: 'Company',
              value: _company,
              required: true,
              onChanged: (v) => setState(() => _company = v),
            ),
            const SizedBox(height: 14),
            if (spec.warehouseField != null) ...[
              LinkDropdown(
                doctype: Doctypes.warehouse,
                label: spec.warehouseLabel,
                value: _warehouse,
                onChanged: (v) => setState(() => _warehouse = v),
              ),
              const SizedBox(height: 14),
            ],
            if (isStockEntry) ...[
              if (_entryType != 'Material Receipt') ...[
                LinkDropdown(
                  doctype: Doctypes.warehouse,
                  label: 'From warehouse',
                  value: _fromWarehouse,
                  required: true,
                  onChanged: (v) => setState(() => _fromWarehouse = v),
                ),
                const SizedBox(height: 14),
              ],
              if (_entryType != 'Material Issue') ...[
                LinkDropdown(
                  doctype: Doctypes.warehouse,
                  label: 'To warehouse',
                  value: _toWarehouse,
                  required: true,
                  onChanged: (v) => setState(() => _toWarehouse = v),
                ),
                const SizedBox(height: 14),
              ],
            ],
            Row(
              children: [
                Expanded(
                  child: _DateField(
                    label: spec.dateLabel,
                    date: _date,
                    onTap: () => _pickDate(second: false),
                  ),
                ),
                if (spec.secondDateField != null) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: _DateField(
                      label: spec.secondDateLabel!,
                      date: _secondDate,
                      onTap: () => _pickDate(second: true),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text('Items',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _lines.add(_ItemLine())),
                  icon: const Icon(Icons.add),
                  label: const Text('Add item'),
                ),
              ],
            ),
            if (_itemsLoading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_itemsError != null)
              ApiErrorBox(error: _itemsError!, onRetry: _loadItems)
            else
              ..._lines.asMap().entries.map((e) => _buildLine(e.key, e.value)),
            const SizedBox(height: 12),
            if (!isStockEntry)
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Estimated total: ${fmtMoney(_estimatedTotal)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _remarks,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Remarks',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.darkBlue,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(_isEdit ? 'Save changes' : 'Create ${spec.title}'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLine(int index, _ItemLine line) {
    final codes = _items.map((i) => i['name'].toString()).toSet();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFE0E5ED)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: codes.contains(line.itemCode) ? line.itemCode : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Item ${index + 1}',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: _items
                        .map((i) => DropdownMenuItem(
                              value: i['name'].toString(),
                              child: Text(
                                '${str(i['item_name'], i['name'].toString())} (${i['name']})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    validator: (v) => v == null ? 'Select an item' : null,
                    onChanged: (v) => setState(() => line.itemCode = v),
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () => setState(() {
                      _lines.removeAt(index).dispose();
                    }),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: line.qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Qty${_item(line.itemCode) == null ? '' : ' (${str(_item(line.itemCode)!['stock_uom'])})'}',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (v) =>
                        toNum(v) <= 0 ? 'Enter a quantity above 0' : null,
                  ),
                ),
                if (spec.rateEditable) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: line.rate,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Rate (optional)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.date, required this.onTap});

  final String label;
  final DateTime? date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(date == null ? 'Select' : fmtDate(apiDate(date!))),
      ),
    );
  }
}

/// Bottom sheet with a document's header and item rows, plus the actions the
/// current user may take (edit / submit / cancel / delete).
Future<bool?> showDocumentSheet(
  BuildContext context, {
  required String doctype,
  required String name,
  TransactionSpec? editSpec,
  List<String> headerFields = const [],
  String submitLabel = 'Submit',
  String cancelLabel = 'Cancel document',
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _DocumentSheet(
      doctype: doctype,
      name: name,
      editSpec: editSpec,
      headerFields: headerFields,
      submitLabel: submitLabel,
      cancelLabel: cancelLabel,
    ),
  );
}

class _DocumentSheet extends StatefulWidget {
  const _DocumentSheet({
    required this.doctype,
    required this.name,
    required this.editSpec,
    required this.headerFields,
    required this.submitLabel,
    required this.cancelLabel,
  });

  final String doctype;
  final String name;
  final TransactionSpec? editSpec;
  final List<String> headerFields;
  final String submitLabel;
  final String cancelLabel;

  @override
  State<_DocumentSheet> createState() => _DocumentSheetState();
}

class _DocumentSheetState extends State<_DocumentSheet> {
  Map<String, dynamic>? _doc;
  Object? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final doc = await RrApi.docs.getDocument(widget.doctype, widget.name);
      if (mounted) setState(() => _doc = doc);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String label, Future<void> Function() action,
      {bool close = false, bool destructive = false}) async {
    final ok = await confirmAction(
      context,
      title: label,
      message: '$label ${widget.name}?',
      confirm: label,
      destructive: destructive,
    );
    if (!ok || !mounted) return;
    final done = await runWithProgress(context, () async {
      await action();
      return true;
    }, success: '${widget.name}: $label done');
    if (done != true || !mounted) return;
    _changed = true;
    if (close) {
      Navigator.pop(context, true);
    } else {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    final perms = (doc?['permissions'] as Map?) ?? const {};
    final docstatus = toInt(doc?['docstatus']);
    final items = (doc?['items'] as List? ?? const []).whereType<Map>().toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.name,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context, _changed),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (_error != null)
              ApiErrorBox(error: _error!, onRetry: _load)
            else if (doc == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Text(
                '${widget.doctype} • ${str(doc['status'], docstatus == 0 ? 'Draft' : docstatus == 1 ? 'Submitted' : 'Cancelled')}',
                style: const TextStyle(color: AppTheme.primaryBlue, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              for (final f in widget.headerFields)
                if (doc[f] != null && str(doc[f]).isNotEmpty)
                  _row(_label(f), _value(f, doc[f])),
              if (items.isNotEmpty) ...[
                const Divider(height: 26),
                const Text('Items', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                for (final it in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(str(it['item_name'], str(it['item_code']))),
                    subtitle: Text(
                        '${str(it['item_code'])} • ${fmtQty(it['qty'])} ${str(it['uom'])}'),
                    trailing: it['amount'] != null
                        ? Text(fmtMoney(it['amount']),
                            style: const TextStyle(fontWeight: FontWeight.w700))
                        : null,
                  ),
              ],
              if (doc['grand_total'] != null) ...[
                const Divider(height: 26),
                _row('Grand total', fmtMoney(doc['grand_total']), bold: true),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (docstatus == 0 && perms['write'] == true && widget.editSpec != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                      onPressed: () async {
                        final saved = await showTransactionForm(context,
                            spec: widget.editSpec!, existing: doc);
                        if (saved != null) {
                          _changed = true;
                          _load();
                        }
                      },
                    ),
                  if (docstatus == 0 && perms['submit'] == true)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(widget.submitLabel),
                      onPressed: () => _act(widget.submitLabel,
                          () => RrApi.docs.submitDocument(widget.doctype, widget.name)),
                    ),
                  if (docstatus == 1 && perms['cancel'] == true)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                      icon: const Icon(Icons.block),
                      label: Text(widget.cancelLabel),
                      onPressed: () => _act(widget.cancelLabel,
                          () => RrApi.docs.cancelDocument(widget.doctype, widget.name),
                          destructive: true),
                    ),
                  if (docstatus != 1 && perms['delete'] == true)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete'),
                      onPressed: () => _act('Delete',
                          () => RrApi.docs.deleteDocument(widget.doctype, widget.name),
                          close: true,
                          destructive: true),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _label(String field) => field
      .split('_')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');

  static String _value(String field, dynamic v) {
    if (field.endsWith('date')) return fmtDate(v);
    if (field.contains('total') || field.contains('amount')) return fmtMoney(v);
    return str(v);
  }

  Widget _row(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(color: Color(0xFF707070), fontSize: 13)),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: bold ? 16 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
}
