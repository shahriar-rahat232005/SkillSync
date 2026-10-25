
import 'package:flutter/material.dart';

import '../screens/home_screen.dart';

class SkillSyncRoutes {
  SkillSyncRoutes._();

  static const String home = '/';

  static Map<String, WidgetBuilder> get routes => {
        home: (context) => const HomeScreen(),
      };
}
