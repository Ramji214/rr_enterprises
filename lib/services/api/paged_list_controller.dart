import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/constants/api_config.dart';
import 'api_exception.dart';
import 'documents_api.dart';

/// Loading, pull-to-refresh, debounced search, filters and infinite paging
/// for one `documents.get_list` doctype. Screens listen to it and render
/// [rows], [isLoading], [error] and [isEmpty].
class PagedListController extends ChangeNotifier {
  PagedListController({
    required this.doctype,
    this._filters,
    this.sortBy,
    this.sortOrder,
    this.pageLength = ApiConfig.defaultPageLength,
    DocumentsApi? api,
  }) : _api = api ?? DocumentsApi.instance;

  final String doctype;
  final String? sortBy;
  final String? sortOrder;
  final int pageLength;
  final DocumentsApi _api;

  Object? _filters;
  String _search = '';
  Timer? _debounce;
  int _generation = 0;
  bool _disposed = false;

  final List<Map<String, dynamic>> rows = [];
  List<dynamic> columns = const [];
  int? totalCount;
  bool hasMore = false;
  bool isLoading = false;
  bool isLoadingMore = false;
  ApiException? error;

  bool get isEmpty => !isLoading && error == null && rows.isEmpty;
  String get search => _search;
  Object? get filters => _filters;

  /// Loads the first page again (screen open and pull-to-refresh).
  Future<void> refresh() => _loadFirstPage();

  void setFilters(Object? filters) {
    _filters = filters;
    _loadFirstPage();
  }

  /// Debounced by about 400 ms, as in the mapping document.
  void setSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (text.trim() == _search) return;
      _search = text.trim();
      _loadFirstPage();
    });
  }

  /// Call when the list scrolls near its end.
  Future<void> loadMore() async {
    if (!hasMore || isLoading || isLoadingMore) return;
    final generation = _generation;
    isLoadingMore = true;
    _notify();
    try {
      final page = await _fetch(rows.length);
      if (generation != _generation) return;
      rows.addAll(page.rows);
      hasMore = page.hasMore;
      totalCount = page.totalCount ?? totalCount;
    } on ApiException catch (e) {
      if (generation != _generation) return;
      error = e;
    } finally {
      if (generation == _generation) {
        isLoadingMore = false;
        _notify();
      }
    }
  }

  Future<void> _loadFirstPage() async {
    final generation = ++_generation;
    isLoading = true;
    isLoadingMore = false;
    error = null;
    _notify();
    try {
      final page = await _fetch(0);
      if (generation != _generation) return;
      rows
        ..clear()
        ..addAll(page.rows);
      columns = page.columns;
      hasMore = page.hasMore;
      totalCount = page.totalCount;
    } on ApiException catch (e) {
      if (generation != _generation) return;
      rows.clear();
      error = e;
    } finally {
      if (generation == _generation) {
        isLoading = false;
        _notify();
      }
    }
  }

  Future<DocumentPage> _fetch(int start) => _api.getList(
        doctype,
        filters: _filters,
        search: _search,
        sortBy: sortBy,
        sortOrder: sortOrder,
        start: start,
        pageLength: pageLength,
      );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
