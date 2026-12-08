import 'package:flutter/widgets.dart';

import '../data/shed_store.dart';

/// Hands the store down the widget tree and rebuilds what depends on it. One
/// [InheritedNotifier] instead of a state-management package: the app has one
/// piece of shared state.
class ShedScope extends InheritedNotifier<ShedStore> {
  const ShedScope({
    required ShedStore super.notifier,
    required super.child,
    super.key,
  });

  static ShedStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<ShedScope>()
        ?.notifier;
    assert(store != null, 'No ShedScope above this widget');
    return store!;
  }

  /// For callbacks that only act, not rebuild.
  static ShedStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ShedScope>();
    assert(scope?.notifier != null, 'No ShedScope above this widget');
    return scope!.notifier!;
  }
}
