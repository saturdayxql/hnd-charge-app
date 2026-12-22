import 'package:flutter_test/flutter_test.dart';
import 'package:hnd_charge_app/app_settings.dart';

void mockDefaultAreaSettings() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(
    () => messenger.setMockMethodCallHandler(
      AppSettings.channel,
      (_) async => null,
    ),
  );
  tearDown(() => messenger.setMockMethodCallHandler(AppSettings.channel, null));
}
