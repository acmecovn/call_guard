// ignore_for_file: deprecated_member_use
import 'package:call_guard/call_guard_api.dart';
import 'package:call_guard/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _ruleMap({
  String id = '1',
  String label = '028 TP.HCM',
  bool enabled = true,
  String prefix = '028',
  int digits = 11,
  List<String> allowlist = const [],
  List<String> prefixAllowlist = const [],
}) {
  return <String, Object?>{
    'id': id,
    'label': label,
    'enabled': enabled,
    'prefix': prefix,
    'digits': digits,
    'allowlist': allowlist,
    'prefixAllowlist': prefixAllowlist,
  };
}

Map<String, Object?> _state({
  List<Map<String, Object?>> rules = const [],
  List<Map<String, Object?>> log = const [],
}) {
  if (rules.isEmpty) {
    rules = [_ruleMap()];
  }
  return <String, Object?>{
    'sdk': 34,
    'roleAvailable': true,
    'roleHeld': true,
    'callLogGranted': true,
    'rules': rules,
    'log': log,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var rules = <Map<String, Object?>>[_ruleMap()];
  var log = <Map<String, Object?>>[];

  setUp(() {
    rules = [
      _ruleMap(prefixAllowlist: const ['02873', '028228']),
      _ruleMap(id: '2', label: '027...', prefix: '027', digits: 11, enabled: false),
    ];
    log = [
      <String, Object?>{
        'number': '02812345678',
        'normalized': '02812345678',
        'time': DateTime(2026, 1, 2, 9, 30).millisecondsSinceEpoch,
        'rulePrefix': '028',
        'ruleLabel': '028 TP.HCM',
      },
    ];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(callGuardChannel, (call) async {
          switch (call.method) {
            case 'load':
              return _state(rules: rules, log: log);
            case 'saveRules':
              final args = call.arguments as List<Object?>;
              rules = args.whereType<Map<Object?, Object?>>().map((m) {
                return <String, Object?>{
                  'id': m['id'],
                  'label': m['label'],
                  'enabled': m['enabled'],
                  'prefix': m['prefix'],
                  'digits': m['digits'],
                  'allowlist': m['allowlist'],
                  'prefixAllowlist': m['prefixAllowlist'],
                };
              }).toList();
              return _state(rules: rules, log: log);
            case 'clearLog':
              log = <Map<String, Object?>>[];
              return true;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(callGuardChannel, null);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const CallGuardApp());
    await tester.pumpAndSettle();
    // Đợi _load() (gọi method channel) hoàn thành và rebuild giao diện.
    await tester.pumpAndSettle();
  }

  testWidgets('không lỗi MaterialLocalizations với locale vi_VN (máy thật)',
      (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('vi', 'VN');
    addTearDown(
      () => tester.platformDispatcher.clearLocaleTestValue(),
    );
    await pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.text('Đang bảo vệ'), findsOneWidget);
  });

  testWidgets('hiển thị trạng thái bảo vệ và nhật ký', (tester) async {
    await pumpApp(tester);

    expect(find.text('Đang bảo vệ'), findsOneWidget);
    expect(find.text('02812345678'), findsWidgets);
    expect(find.text('Đã chặn'), findsOneWidget);
    expect(find.text('028 TP.HCM'), findsWidgets);
  });

  testWidgets('hiển thị danh sách hai quy tắc', (tester) async {
    await pumpApp(tester);

    expect(find.text('028 TP.HCM'), findsWidgets);
    expect(find.text('02873…'), findsOneWidget);
    expect(find.text('028228…'), findsOneWidget);
    expect(find.text('027...'), findsOneWidget);
    expect(find.text('Tắt'), findsOneWidget);
  });

  testWidgets('thử số 028 đủ 11 chữ số báo sẽ chặn', (tester) async {
    await pumpApp(tester);

    await tester.enterText(find.byKey(const Key('callGuardTestField')), '028 1234 5678');
    await tester.pumpAndSettle();

    expect(find.text('SẼ BỊ CHẶN'), findsOneWidget);
  });

  testWidgets('thử số di động 10 chữ số báo không chặn', (tester) async {
    await pumpApp(tester);

    await tester.enterText(find.byKey(const Key('callGuardTestField')), '0912 345 678');
    await tester.pumpAndSettle();

    expect(find.text('KHÔNG CHẶN'), findsOneWidget);
  });

  testWidgets('thêm quy tắc qua dialog không crash khi đóng dialog',
      (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Thêm quy tắc'));
    await tester.pumpAndSettle();

    final dialogFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(dialogFields, findsNWidgets(3));
    await tester.enterText(dialogFields.at(0), '029 Test');
    await tester.enterText(dialogFields.at(1), '029');
    await tester.enterText(dialogFields.at(2), '11');

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Lưu'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('029 Test'), findsOneWidget);
  });

  testWidgets('thêm ngoại lệ qua dialog không crash khi đóng dialog',
      (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Thêm số ngoại lệ').first);
    await tester.pumpAndSettle();

    final dialogFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(dialogFields, findsOneWidget);
    await tester.enterText(dialogFields, '02899999999');

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Thêm'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('02899999999'), findsOneWidget);
  });

  testWidgets('thử số 02873 (FPT) báo không chặn vì whitelist đầu số',
      (tester) async {
    await pumpApp(tester);

    await tester.enterText(
      find.byKey(const Key('callGuardTestField')),
      '02873123456',
    );
    await tester.pumpAndSettle();

    expect(find.text('KHÔNG CHẶN'), findsOneWidget);
    expect(find.textContaining('02873'), findsWidgets);
  });

  testWidgets('thêm đầu số whitelist qua dialog không crash', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Thêm whitelist').first);
    await tester.pumpAndSettle();

    final dialogFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(dialogFields, findsOneWidget);
    await tester.enterText(dialogFields, '02877');

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Thêm'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('02877…'), findsOneWidget);
  });
}
