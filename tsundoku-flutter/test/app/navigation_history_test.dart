import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/app/navigation_history.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';

void main() {
  test('removing a franchise omits it from both directions of history', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final history = container.read(navigationHistoryProvider.notifier);
    const group = AppNavigationState(
      view: AppViews.franchise,
      mediaId: 'group',
    );
    const child = AppNavigationState(view: AppViews.detail, mediaId: 'child');
    history.push(group);
    history.push(child);
    history.push(group);
    expect(history.removeFranchise('group'), same(child));
    expect(history.goBack()?.view, AppViews.home);
    expect(history.goForward(), same(child));
    expect(history.goForward(), isNull);
  });

  test(
    'keeps franchise and child destinations in back and forward history',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final history = container.read(navigationHistoryProvider.notifier);
      const group = AppNavigationState(
        view: AppViews.franchise,
        mediaId: '4bf5d8aa-fb56-40e6-9375-738e898f745c',
      );
      const child = AppNavigationState(
        view: AppViews.detail,
        mediaId: '9c03cb55-849a-496e-b515-5b5309fd405c',
      );
      history.push(group);
      history.push(child);
      expect(history.goBack(), same(group));
      expect(history.goBack()?.view, AppViews.home);
      expect(history.goForward(), same(group));
      expect(history.goForward(), same(child));
    },
  );

  test('NavigationHistoryNotifier tracks push, truncates forward tail, and deduplicates consecutive identical destinations', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(navigationHistoryProvider.notifier);

    expect(
      container.read(navigationHistoryProvider).current.view,
      AppViews.home,
    );
    expect(container.read(navigationHistoryProvider).canGoBack, isFalse);
    expect(container.read(navigationHistoryProvider).canGoForward, isFalse);

    notifier.push(const AppNavigationState(view: AppViews.stats));
    notifier.push(
      const AppNavigationState(view: AppViews.stats),
    ); // duplicate ignored
    notifier.push(
      const AppNavigationState(view: AppViews.settings, settingsTab: 'sources'),
    );
    notifier.push(
      const AppNavigationState(
        view: AppViews.settings,
        settingsTab: 'appearance',
      ),
    );

    expect(container.read(navigationHistoryProvider).history.length, 4);
    expect(container.read(navigationHistoryProvider).currentIndex, 3);

    // Back x2 -> stats
    expect(notifier.goBack()?.settingsTab, 'sources');
    expect(notifier.goBack()?.view, AppViews.stats);
    expect(container.read(navigationHistoryProvider).canGoForward, isTrue);

    // Forward -> settings/sources
    final fwd = notifier.goForward();
    expect(fwd?.view, AppViews.settings);
    expect(fwd?.settingsTab, 'sources');

    // Pushing new destination from middle truncates tail (appearance)
    notifier.push(
      const AppNavigationState(view: AppViews.detail, mediaId: 'm1'),
    );
    final state = container.read(navigationHistoryProvider);
    expect(state.history.length, 4);
    expect(state.canGoForward, isFalse);
    expect(state.current.mediaId, 'm1');
  });
}
