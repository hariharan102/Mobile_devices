// Host side of the on-device tests in integration_test/. Run with:
//   flutter drive --driver test_driver/integration_test.dart \
//     --target integration_test/app_flow_test.dart -d <device id>
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
