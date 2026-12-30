import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rr_enterprises/models/app_user.dart';
import 'package:rr_enterprises/services/api/api_client.dart';
import 'package:rr_enterprises/services/api/api_exception.dart';
import 'package:rr_enterprises/services/api/documents_api.dart';
import 'package:rr_enterprises/services/auth_service.dart';
import 'package:rr_enterprises/services/session_store.dart';

const _base = 'https://erp.test';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

// Login response as documented in the Screen, API & ERP Mapping document.
Map<String, dynamic> _loginBody(List<String> roles) => {
      'success': true,
      'message': 'Signed in',
      'data': {
        'user': 'user@rr.test',
        'full_name': 'RR User',
        'roles': roles,
        'modules': [],
        'doctypes': [
          {
            'doctype': 'Sales Order',
            'permissions': {'read': true, 'create': true},
          },
        ],
        'auth': {'type': 'session', 'sid': 'sid-123', 'expires_in': 864000},
      },
    };

void main() {
  late List<http.Request> requests;

  ApiClient clientWith(Future<http.Response> Function(http.Request) handler) {
    requests = [];
    return ApiClient(
      baseUrl: _base,
      siteName: 'rr.local',
      httpClient: MockClient((request) {
        requests.add(request);
        return handler(request);
      }),
    );
  }

  group('AuthService', () {
    test('login stores the sid and routes by Frappe role', () async {
      final store = MemorySessionStore();
      final client = clientWith((_) async => _json(_loginBody(['Stock User'])));
      final auth = AuthService(client: client, store: store);

      final user = await auth.login(username: ' user@rr.test ', password: 'pw');

      expect(user.appRole, UserRole.logistics);
      expect(AuthService.routeForRole(user.appRole!), '/logistics');
      expect(client.sessionId, 'sid-123');
      expect(store.session?.sid, 'sid-123');
      expect(store.session?.user.containsKey('pwd'), isFalse);

      final req = requests.single;
      expect(req.method, 'POST');
      expect(req.url.path,
          '/api/method/rr_enterprise.mobile_api.auth.login');
      expect(jsonDecode(req.body), {'usr': 'user@rr.test', 'pwd': 'pw'});
      expect(req.headers['X-Frappe-Site-Name'], 'rr.local');
      expect(req.headers.containsKey('Cookie'), isFalse);
    });

    test('admin role wins over logistics roles', () {
      final user = AppUser.fromJson({
        'user': 'a',
        'roles': ['Stock Manager', 'System Manager'],
      });
      expect(user.appRole, UserRole.admin);
      expect(
        AppUser.fromJson({'user': 'e', 'roles': ['Entrepreneur']}).appRole,
        UserRole.entrepreneur,
      );
    });

    test('wrong credentials surface as 401 ApiException', () async {
      final client = clientWith((_) async => _json(
            {'success': false, 'message': 'Invalid login credentials', 'data': null},
            401,
          ));
      final auth = AuthService(client: client, store: MemorySessionStore());

      expect(
        () => auth.login(username: 'x@rr.test', password: 'bad'),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'status', 401)
            .having((e) => e is SessionExpiredException, 'expired', isFalse)),
      );
    });

    test('a user without an app role is refused and signed out', () async {
      final client = clientWith((req) async => req.url.path.endsWith('logout')
          ? _json({'success': true, 'message': 'Signed out', 'data': null})
          : _json(_loginBody(['Accounts User'])));
      final store = MemorySessionStore();
      final auth = AuthService(client: client, store: store);

      await expectLater(
        auth.login(username: 'x@rr.test', password: 'pw'),
        throwsA(isA<ApiException>()),
      );
      expect(requests.last.url.path, endsWith('auth.logout'));
      expect(client.hasSession, isFalse);
      expect(store.session, isNull);
    });

    test('restoreSession validates the stored sid with get_logged_user',
        () async {
      final store = MemorySessionStore()
        ..session = const StoredSession(sid: 'sid-9', user: {
          'user': 'e@rr.test',
          'roles': ['Entrepreneur'],
        });
      final client = clientWith((_) async =>
          _json({'success': true, 'message': '', 'data': {'user': 'e@rr.test'}}));
      final auth = AuthService(client: client, store: store);

      final user = await auth.restoreSession();

      expect(user?.appRole, UserRole.entrepreneur);
      expect(auth.isSignedIn, isTrue);
      final req = requests.single;
      expect(req.method, 'GET');
      expect(req.url.path, endsWith('auth.get_logged_user'));
      expect(req.headers['Cookie'], 'sid=sid-9');
    });

    test('an expired stored session is cleared', () async {
      final store = MemorySessionStore()
        ..session = const StoredSession(sid: 'old', user: {
          'roles': ['System Manager'],
        });
      final client = clientWith((_) async =>
          _json({'success': false, 'message': 'Please sign in', 'data': null}, 401));
      final auth = AuthService(client: client, store: store);

      expect(await auth.restoreSession(), isNull);
      expect(store.session, isNull);
      expect(client.hasSession, isFalse);
    });

    test('401 on a later call signs the user out and notifies', () async {
      var calls = 0;
      final client = clientWith((req) async {
        calls++;
        if (req.url.path.endsWith('auth.login')) {
          return _json(_loginBody(['System Manager']));
        }
        return _json({'success': false, 'message': 'Please sign in'}, 401);
      });
      final auth = AuthService(client: client, store: MemorySessionStore());
      await auth.login(username: 'a@rr.test', password: 'pw');

      var notified = false;
      auth.addListener(() => notified = true);

      await expectLater(
        DocumentsApi(client).getList('Sales Order'),
        throwsA(isA<SessionExpiredException>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(calls, 2);
      expect(auth.isSignedIn, isFalse);
      expect(notified, isTrue);
    });

    test('logout clears local data even if the server call fails', () async {
      final store = MemorySessionStore();
      final client = clientWith((req) async => req.url.path.endsWith('logout')
          ? http.Response('Bad gateway', 502)
          : _json(_loginBody(['Entrepreneur'])));
      final auth = AuthService(client: client, store: store);
      await auth.login(username: 'e@rr.test', password: 'pw');

      await auth.logout();

      expect(requests.last.method, 'POST');
      expect(requests.last.headers['Cookie'], 'sid=sid-123');
      expect(store.session, isNull);
      expect(auth.isSignedIn, isFalse);
    });
  });

  group('ApiClient and DocumentsApi', () {
    test('get_list sends filters as JSON and parses the page', () async {
      final client = clientWith((_) async => _json({
            'success': true,
            'message': '',
            'data': {
              'rows': [
                {'name': 'SO-1'},
              ],
              'columns': [
                {'key': 'name'},
              ],
              'has_more': true,
              'total_count': 41,
            },
          }));
      client.setSession('s');

      final page = await DocumentsApi(client).getList(
        'Sales Invoice',
        filters: {
          'status': 'Unpaid',
          'grand_total': ['>', 1000],
        },
        search: 'mart',
        sortBy: 'grand_total',
        sortOrder: 'desc',
        start: 20,
        pageLength: 500,
      );

      final q = requests.single.url.queryParameters;
      expect(q['doctype'], 'Sales Invoice');
      expect(jsonDecode(q['filters']!), {
        'status': 'Unpaid',
        'grand_total': ['>', 1000],
      });
      expect(q['search'], 'mart');
      expect(q['start'], '20');
      expect(q['page_length'], '100'); // capped at the documented max
      expect(page.rows.single['name'], 'SO-1');
      expect(page.hasMore, isTrue);
      expect(page.totalCount, 41);
    });

    test('success:false on HTTP 200 is still an error', () async {
      final client = clientWith((_) async =>
          _json({'success': false, 'message': 'Not permitted', 'data': null}));
      client.setSession('s');

      expect(
        () => DocumentsApi(client).getDocument('Sales Order', 'X'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', 'Not permitted')),
      );
    });

    test('422 field errors are exposed', () async {
      final client = clientWith((_) async => _json({
            'success': false,
            'message': 'Please fix the highlighted fields',
            'data': null,
            'errors': {'items[0].qty': 'Must be a number'},
          }, 422));
      client.setSession('s');

      try {
        await DocumentsApi(client)
            .updateDocument('Sales Order', 'SO-1', {'items': []});
        fail('expected an ApiException');
      } on ApiException catch (e) {
        expect(e.isValidation, isTrue);
        expect(e.errors['items[0].qty'], 'Must be a number');
      }
      expect(jsonDecode(requests.single.body), {
        'doctype': 'Sales Order',
        'name': 'SO-1',
        'data': {'items': []},
      });
    });

    test('plain Frappe errors read _server_messages', () async {
      final client = clientWith((_) async => _json({
            'exc_type': 'PermissionError',
            '_server_messages': jsonEncode([
              jsonEncode({'message': '<p>Not permitted</p>'}),
            ]),
          }, 403));
      client.setSession('s');

      expect(
        () => client.post('frappe.core.doctype.user.user.update_password'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', 'Not permitted')
            .having((e) => e.isForbidden, 'forbidden', isTrue)),
      );
    });

    test('authenticated call without a session fails before sending', () {
      final client = clientWith((_) async => _json({}));
      expect(
        () => DocumentsApi(client).getList('Item'),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(requests, isEmpty);
    });

    test('network failure becomes a readable ApiException', () async {
      final client = clientWith((_) async => throw http.ClientException('x'));
      client.setSession('s');

      expect(
        () => DocumentsApi(client).getList('Item'),
        throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', isTrue)),
      );
    });
  });
}
