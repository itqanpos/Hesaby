// نص الإشعار اللي بيتعرض محليًا لما الإشعار يوصل والتطبيق مفتوح.
//
// الشاشة بتعتمد على الدالة دي في إنها تطلّع نفس عنوان ونص اللي السيرفر بعته،
// وإنها تلاقي بديل لما الرسالة تبقى data-only.

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/push/push_service.dart';

void main() {
  test('العنوان والنص من حمولة الإشعار', () {
    final RemoteMessage message = RemoteMessage(
      notification: const RemoteNotification(
        title: 'طلب توريد جديد',
        body: 'مندوب القاهرة طلب 5 أصناف',
      ),
    );

    final ({String title, String body}) text = notificationText(message);

    expect(text.title, 'طلب توريد جديد');
    expect(text.body, 'مندوب القاهرة طلب 5 أصناف');
  });

  test('رسالة data-only: العنوان والنص من البيانات', () {
    final RemoteMessage message = RemoteMessage(
      data: <String, dynamic>{
        'title': 'إشعار تجريبي',
        'body': 'لو وصلك ده، إشعارات الموبايل شغالة',
        'route': 'notifications',
      },
    );

    final ({String title, String body}) text = notificationText(message);

    expect(text.title, 'إشعار تجريبي');
    expect(text.body, 'لو وصلك ده، إشعارات الموبايل شغالة');
  });

  test('مفيش عنوان: بنستخدم اسم التطبيق بدل عنوان فاضي', () {
    final RemoteMessage message = RemoteMessage(data: <String, dynamic>{});

    final ({String title, String body}) text = notificationText(message);

    expect(text.title, 'حسابي');
    expect(text.body, isEmpty);
  });
}
