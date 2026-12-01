import 'package:material_ui/material_ui.dart';

import 'session.dart';
import 'ui/home.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  runApp(FleetPulseDriver(session: session));
  session.start();
}

class FleetPulseDriver extends StatelessWidget {
  const FleetPulseDriver({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FleetPulse',
      debugShowCheckedModeBanner: false,
      theme: fleetPulseTheme(),
      home: HomePage(session: session),
    );
  }
}
