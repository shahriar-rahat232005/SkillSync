
import 'package:flutter_test/flutter_test.dart';
import 'package:skillsync/app/app.dart';

void main() {
  testWidgets('SkillSync app displays its home screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
  const SkillSyncApp(isLoggedIn: false),
);

    expect(find.text('Build something\namazing together.'), findsOneWidget);
    expect(find.text('Discover Projects'), findsOneWidget);
    expect(find.text('Find Collaborators'), findsOneWidget);
    expect(find.text('Create a project'), findsOneWidget);
  });
}
