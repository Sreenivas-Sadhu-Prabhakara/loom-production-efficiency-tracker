import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/shed_repository.dart';
import 'data/shed_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app storage, it still opens and still
  // adds up; it just cannot keep anything, and the home screen says so.
  ShedRepository repository;
  try {
    repository = ShedRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = ShedRepository.unavailable();
  }

  runApp(LoomTrackApp(store: ShedStore(repository)));
}

class LoomTrackApp extends StatefulWidget {
  const LoomTrackApp({required this.store, super.key});

  final ShedStore store;

  @override
  State<LoomTrackApp> createState() => _LoomTrackAppState();
}

class _LoomTrackAppState extends State<LoomTrackApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ShedScope(
      notifier: widget.store,
      child: MaterialApp(
        title: 'Loom efficiency',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
