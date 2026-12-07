import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:skillsync/app/app.dart';
import 'package:skillsync/app/routes.dart';
import 'package:skillsync/screens/login_screen.dart';
import 'package:skillsync/screens/home_screen.dart';

void main() {
  group('SkillSync application startup', () {
    testWidgets('Unauthenticated users are directed to the login screen', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const SkillSyncApp(isLoggedIn: false));

      await tester.pumpAndSettle();

      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Unauthenticated startup selects the login route', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const SkillSyncApp(isLoggedIn: false));

      await tester.pumpAndSettle();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

      expect(app.initialRoute, SkillSyncRoutes.login);

      expect(app.routes?.containsKey(SkillSyncRoutes.home), isTrue);

      expect(app.routes?.containsKey(SkillSyncRoutes.login), isTrue);
    });
  });
}
