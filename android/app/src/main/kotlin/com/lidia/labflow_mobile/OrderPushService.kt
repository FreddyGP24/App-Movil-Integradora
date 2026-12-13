package com.lidia.labflow_mobile

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

class OrderPushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        if (message.data["type"] != "new_order") return
        val scope = message.data["scope"] ?: return
        val event = message.data["event"] ?: return
        OrderNotifications.show(this, scope, event)
    }
}
