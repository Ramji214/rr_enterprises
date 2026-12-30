import '../../core/constants/api_config.dart';
import 'api_client.dart';

/// One page of `documents.get_list`.
class DocumentPage {
  const DocumentPage({
    required this.rows,
    required this.columns,
    required this.hasMore,
    required this.totalCount,
    required this.start,
  });

  final List<Map<String, dynamic>> rows;
  final List<dynamic> columns;
  final bool hasMore;

  /// Total matching rows on the server, or null if not returned.
  final int? totalCount;
  final int start;

  factory DocumentPage.fromJson(Map<String, dynamic> json, {int start = 0}) {
    final rows = (json['rows'] as List? ?? const [])
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    return DocumentPage(
      rows: rows,
      columns: json['columns'] as List? ?? const [],
      hasMore: json['has_more'] == true,
      totalCount: (json['total_count'] as num?)?.toInt(),
      start: start,
    );
  }
}

/// Generic document endpoints of `rr_enterprise.mobile_api.documents`.
///
/// Field keys are the mobile field names from Mobile App Field Mapping
/// (copies of the Frappe field names unless renamed there).
class DocumentsApi {
  DocumentsApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  static DocumentsApi instance = DocumentsApi();

  final ApiClient _client;

  /// [filters] is a dict `{key: value | [operator, value]}` or a list
  /// `[[key, operator, value]]` (or `[table, key, operator, value]` for child
  /// tables). [search] matches the configured search fields.
  Future<DocumentPage> getList(
    String doctype, {
    Object? filters,
    String? search,
    String? sortBy,
    String? sortOrder,
    int start = 0,
    int pageLength = ApiConfig.defaultPageLength,
  }) async {
    final response = await _client.get(
      ApiClient.mobile('documents.get_list'),
      query: {
        'doctype': doctype,
        'filters': filters,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'sort_by': sortBy,
        'sort_order': sortOrder,
        'start': start,
        'page_length': pageLength.clamp(1, ApiConfig.maxPageLength),
      },
    );
    return DocumentPage.fromJson(response.dataMap, start: start);
  }

  /// Matching row count, read from `total_count` of a one-row page.
  Future<int> count(String doctype, {Object? filters}) async {
    final page = await getList(doctype, filters: filters, pageLength: 1);
    return page.totalCount ?? page.rows.length;
  }

  /// A document with its child rows and `permissions` for the current user.
  Future<Map<String, dynamic>> getDocument(String doctype, String name) async {
    final response = await _client.get(
      ApiClient.mobile('documents.get_document'),
      query: {'doctype': doctype, 'name': name},
    );
    return response.dataMap;
  }

  /// Returns the saved document (name, totals and status set by the server).
  Future<Map<String, dynamic>> createDocument(
    String doctype,
    Map<String, dynamic> data,
  ) async {
    final response = await _client.post(
      ApiClient.mobile('documents.create_document'),
      body: {'doctype': doctype, 'data': data},
    );
    return response.dataMap;
  }

  /// Only the fields sent change. Include `modified` to get a 409 when
  /// someone else saved in between. A child table sent replaces the table.
  Future<Map<String, dynamic>> updateDocument(
    String doctype,
    String name,
    Map<String, dynamic> data,
  ) async {
    final response = await _client.post(
      ApiClient.mobile('documents.update_document'),
      body: {'doctype': doctype, 'name': name, 'data': data},
    );
    return response.dataMap;
  }

  Future<Map<String, dynamic>> submitDocument(String doctype, String name) =>
      _action('documents.submit_document', doctype, name);

  Future<Map<String, dynamic>> cancelDocument(String doctype, String name) =>
      _action('documents.cancel_document', doctype, name);

  /// A submitted document cannot be deleted; cancel it first.
  Future<void> deleteDocument(String doctype, String name) =>
      _action('documents.delete_document', doctype, name);

  Future<Map<String, dynamic>> _action(
    String endpoint,
    String doctype,
    String name,
  ) async {
    final response = await _client.post(
      ApiClient.mobile(endpoint),
      body: {'doctype': doctype, 'name': name},
    );
    return response.dataMap;
  }
}

/// `rr_enterprise.mobile_api.metadata`: what the app needs to draw screens.
class MetadataApi {
  MetadataApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  static MetadataApi instance = MetadataApi();

  final ApiClient _client;

  /// DocTypes this user may use, grouped by module, with permissions.
  Future<dynamic> getDoctypes() async =>
      (await _client.get(ApiClient.mobile('metadata.get_doctypes'))).data;

  /// Form fields in order; send data using each field's `key`.
  Future<Map<String, dynamic>> getFormConfig(String doctype) async =>
      (await _client.get(
        ApiClient.mobile('metadata.get_form_config'),
        query: {'doctype': doctype},
      ))
          .dataMap;

  /// List columns, search fields, sort, page length and filterable fields.
  Future<Map<String, dynamic>> getListConfig(String doctype) async =>
      (await _client.get(
        ApiClient.mobile('metadata.get_list_config'),
        query: {'doctype': doctype},
      ))
          .dataMap;
}

/// `rr_enterprise.mobile_api.links`: autocomplete for Link fields.
class LinksApi {
  LinksApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  static LinksApi instance = LinksApi();

  final ApiClient _client;

  /// [doctype] owns [fieldname]; for a child-table field pass the child
  /// doctype and [parentDoctype]. For Dynamic Links pass [referenceDoctype].
  Future<dynamic> searchLink({
    required String doctype,
    required String fieldname,
    String txt = '',
    String? parentDoctype,
    String? referenceDoctype,
    Object? filters,
    int pageLength = ApiConfig.defaultPageLength,
  }) async {
    final response = await _client.get(
      ApiClient.mobile('links.search_link'),
      query: {
        'doctype': doctype,
        'fieldname': fieldname,
        'txt': txt,
        'parent_doctype': parentDoctype,
        'reference_doctype': referenceDoctype,
        'filters': filters,
        'page_length': pageLength,
      },
    );
    return response.data;
  }

  /// Details of the picked record plus `fetch_values` to fill on the form.
  Future<Map<String, dynamic>> getLinkDetails({
    required String doctype,
    required String fieldname,
    required String value,
    String? parentDoctype,
  }) async {
    final response = await _client.get(
      ApiClient.mobile('links.get_link_details'),
      query: {
        'doctype': doctype,
        'fieldname': fieldname,
        'value': value,
        'parent_doctype': parentDoctype,
      },
    );
    return response.dataMap;
  }
}
