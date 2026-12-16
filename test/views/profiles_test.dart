import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

void main() {
  testWidgets(
    'ProfileItem defers context menu creation to menuBuilder until opened',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      globalState.container = container;

      const profile = Profile(
        id: 1,
        label: 'Main',
        url: 'https://example.com/sub.yaml',
        autoUpdateDuration: Duration.zero,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            child: HostScaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  height: 100,
                  child: ProfileItem(
                    profile: profile,
                    groupValue: 1,
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final region = tester.widget<ContextMenuRegion>(
        find.byType(ContextMenuRegion),
      );
      expect(region.menuItems, isNull);
      expect(region.menuBuilder, isNotNull);

      final center = tester.getCenter(find.byType(ProfileItem));
      final gesture = await tester.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    },
  );
}
