package app.clipflow.push;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

@Service
public class NoopPushNotificationService implements PushNotificationService {

    private static final Logger log = LoggerFactory.getLogger(NoopPushNotificationService.class);

    @Override
    public void sendPush(String accountId, String deviceId, String messageType) {
        log.info("[push-stub] account={} device={} type={}", accountId, deviceId, messageType);
    }
}
