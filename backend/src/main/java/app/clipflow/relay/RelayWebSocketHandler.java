package app.clipflow.relay;

import app.clipflow.push.PushNotificationService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.TextWebSocketHandler;

import java.io.IOException;
import java.util.List;
import java.util.UUID;

@Component
public class RelayWebSocketHandler extends TextWebSocketHandler {

    private static final Logger log = LoggerFactory.getLogger(RelayWebSocketHandler.class);

    private static final long FREE_MAX_PAYLOAD_BYTES = 5L * 1024 * 1024;
    private static final long PRO_MAX_PAYLOAD_BYTES  = 500L * 1024 * 1024;

    private final RelaySessionRegistry registry;
    private final OfflineQueueService offlineQueue;
    private final PushNotificationService pushService;
    private final ObjectMapper mapper;

    public RelayWebSocketHandler(RelaySessionRegistry registry,
                                  OfflineQueueService offlineQueue,
                                  PushNotificationService pushService,
                                  ObjectMapper mapper) {
        this.registry = registry;
        this.offlineQueue = offlineQueue;
        this.pushService = pushService;
        this.mapper = mapper;
    }

    @Override
    public void afterConnectionEstablished(WebSocketSession session) {
        String accountId = attr(session, "accountId");
        String deviceId  = attr(session, "deviceId");
        registry.register(accountId, deviceId, session);
        offlineQueue.deliverPending(deviceId, session);
        log.debug("WS connected: account={} device={}", accountId, deviceId);
    }

    @Override
    public void handleTextMessage(WebSocketSession session, TextMessage message) {
        String accountId = attr(session, "accountId");
        String deviceId  = attr(session, "deviceId");
        boolean isPro    = Boolean.TRUE.equals(session.getAttributes().get("isPro"));

        RelayFrame frame;
        try {
            frame = mapper.readValue(message.getPayload(), RelayFrame.class);
        } catch (Exception e) {
            log.warn("Invalid frame from device {}: {}", deviceId, e.getMessage());
            return;
        }

        frame.setFrom(deviceId);
        frame.setTs(System.currentTimeMillis() / 1000);

        if ("file_notify".equals(frame.getType()) && !isPro) {
            log.warn("Free account {} tried to send file_notify — rejected", accountId);
            return;
        }

        long maxBytes = isPro ? PRO_MAX_PAYLOAD_BYTES : FREE_MAX_PAYLOAD_BYTES;
        String payload = frame.getPayload() == null ? "" : frame.getPayload();
        if (payload.length() > maxBytes) {
            log.warn("Payload too large from device {} ({} bytes, limit {})", deviceId, payload.length(), maxBytes);
            return;
        }

        if (frame.isBroadcast()) {
            List<WebSocketSession> onlineSessions = registry.getOtherSessions(accountId, deviceId);
            sendToSessions(onlineSessions, frame);
            return;
        }

        for (String targetId : frame.getTo()) {
            registry.getSession(accountId, targetId).ifPresentOrElse(
                targetSession -> sendToSession(targetSession, frame),
                () -> {
                    offlineQueue.enqueue(UUID.fromString(accountId), targetId, frame, isPro);
                    pushService.sendPush(accountId, targetId, frame.getType());
                }
            );
        }
    }

    @Override
    public void afterConnectionClosed(WebSocketSession session, CloseStatus status) {
        String accountId = attr(session, "accountId");
        String deviceId  = attr(session, "deviceId");
        registry.unregister(accountId, deviceId);
        log.debug("WS disconnected: account={} device={}", accountId, deviceId);
    }

    private void sendToSessions(List<WebSocketSession> sessions, RelayFrame frame) {
        sessions.forEach(s -> sendToSession(s, frame));
    }

    private void sendToSession(WebSocketSession session, RelayFrame frame) {
        try {
            String json = mapper.writeValueAsString(frame);
            session.sendMessage(new TextMessage(json));
        } catch (IOException e) {
            log.warn("Failed to send to session {}: {}", session.getId(), e.getMessage());
        }
    }

    private String attr(WebSocketSession session, String key) {
        Object val = session.getAttributes().get(key);
        return val == null ? "" : val.toString();
    }
}
