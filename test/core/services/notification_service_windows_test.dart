import 'package:Kelivo/core/services/notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

class _WindowsNotifications extends FlutterLocalNotificationsWindows {
  static const tap = NotificationResponse(
    notificationResponseType: NotificationResponseType.selectedNotification,
    payload: 'chat-complete:previous',
  );

  bool available = false;
  int attempts = 0;
  String? shownPayload;

  @override
  Future<bool> initialize({
    required WindowsInitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  }) async {
    attempts++;
    if (!available) return false;
    // The Windows plugin also records this callback as its launch details.
    onDidReceiveNotificationResponse!(tap);
    return true;
  }

  @override
  Future<NotificationAppLaunchDetails>
  getNotificationAppLaunchDetails() async =>
      const NotificationAppLaunchDetails(true, notificationResponse: tap);

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    String? payload,
    WindowsNotificationDetails? notificationDetails,
  }) async {
    shownPayload = payload;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Windows retries denied registration only on request and handles a tap once',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final windows = _WindowsNotifications();
      FlutterLocalNotificationsPlatform.instance = windows;
      final opened = <String>[];
      final taps = NotificationService.conversationTaps.listen(opened.add);
      addTearDown(taps.cancel);

      await expectLater(
        NotificationService.ensureInitialized(),
        throwsStateError,
      );
      await NotificationService.showChatCompleted(conversationId: 'blocked');
      expect(windows.attempts, 1);
      expect(windows.shownPayload, isNull);
      expect(opened, isEmpty);

      windows.available = true;
      expect(
        await NotificationService.requestDesktopCompletionPermission(),
        isTrue,
      );
      await NotificationService.showChatCompleted(conversationId: 'next');
      await Future<void>.delayed(Duration.zero);
      expect(windows.attempts, 2);
      expect(opened, ['previous']);
      expect(windows.shownPayload, 'chat-complete:next');
    },
  );
}
