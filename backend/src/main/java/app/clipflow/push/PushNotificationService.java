package app.clipflow.push;

public interface PushNotificationService {
    void sendPush(String accountId, String deviceId, String messageType);
}
