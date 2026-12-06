import 'package:call_guard/call_guard_api.dart';
import 'package:call_guard/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _state({
  bool roleHeld = true,
  bool enabled = true,
  List<Map<String, Object?>> log = const [],
}) {
  return <String, Object?>{
    'sdk': 34,
    'roleAvailable': true,
    'roleHeld': roleHeld,
    'callLogGranted': true,
    'rule': <String, Object?>{
      'enabled': enabled,
      'prefix': '028',
      'digits': 11,
      'allowlist': <String>[],
    },
    'log': log,
  };
}

Future<void> _pumpApp(WidgetTester tester) async {
  // Màn hình cao để toàn bộ các panel được build (ListView dựng lười).
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(const CallGuardApp());
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var log = <Map<String, Object?>>[];

  setUp(() {
    log = [
      <String, Object?>{
        'number': '02812345678',
        'normalized': '02812345678',
        'time': DateTime(2026, 1, 2, 9, 30).millisecondsSinceEpoch,
      },
    ];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(callGuardChannel, (call) async {
          switch (call.method) {
            case 'load':
              return _state(log: log);
            case 'saveRule':
              final args = call.arguments as Map<Object?, Object?>;
              return _state(
                enabled: args['enabled'] as bool? ?? true,
                log: log,
              );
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

  testWidgets('hiển thị trạng thái bảo vệ và nhật ký', (tester) async {
    await _pumpApp(tester);

    expect(find.text('Đang bảo vệ'), findsOneWidget);
    expect(find.text('02812345678'), findsWidgets);
    expect(find.text('Đã chặn'), findsOneWidget);
  });

  testWidgets('thử số 028 đủ 11 chữ số báo sẽ chặn', (tester) async {
    await _pumpApp(tester);

    await tester.enterText(find.byType(TextField).first, '028 1234 5678');
    await tester.pumpAndSettle();

    expect(find.text('SẼ BỊ CHẶN'), findsOneWidget);
  });

  testWidgets('thử số di động 10 chữ số báo không chặn', (tester) async {
    await _pumpApp(tester);

    await tester.enterText(find.byType(TextField).first, '0912 345 678');
    await tester.pumpAndSettle();

    expect(find.text('KHÔNG CHẶN'), findsOneWidget);
  });
}
