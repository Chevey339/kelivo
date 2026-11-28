import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/features/home/widgets/mobile_sidebar_search.dart';

void main() {
  testWidgets('a screen reader can open search from the sidebar entry', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MobileSidebarSearch(
            hint: 'Search chats',
            onTap: () => opened++,
          ),
        ),
      ),
    );

    final entry = find.bySemanticsLabel('Search chats');
    expect(
      tester.getSemantics(entry),
      isSemantics(label: 'Search chats', isButton: true, hasTapAction: true),
    );
    tester.semantics.tap(find.semantics.byLabel('Search chats'));
    expect(opened, 1);
    handle.dispose();
  });
}
