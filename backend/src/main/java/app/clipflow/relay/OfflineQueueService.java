package app.clipflow.relay;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

@Service
public class OfflineQueueService {

    private static final Logger log = LoggerFactory.getLogger(OfflineQueueService.class);

    private static final long FREE_TTL_HOURS = 24;
    private static final long PRO_TTL_HOURS  = 7 * 24;

    private final RelayMessageRepository repo;
    private final ObjectMapper mapper;

    public OfflineQueueService(RelayMessageRepository repo, ObjectMapper mapper) {
        this.repo = repo;
        this.mapper = mapper;
    }

    public void enqueue(UUID accountId, String toDeviceId, RelayFrame frame, boolean isPro) {
        String json;
        try {
            json = mapper.writeValueAsString(frame);
        } catch (JsonProcessingException e) {
            log.error("Failed to serialize frame for offline queue", e);
            return;
        }
        OffsetDateTime expiresAt = OffsetDateTime.now()
                .plusHours(isPro ? PRO_TTL_HOURS : FREE_TTL_HOURS);

        RelayMessage msg = new RelayMessage();
        msg.setAccountId(accountId);
        msg.setToDeviceId(toDeviceId);
        msg.setFrameJson(json);
        msg.setExpiresAt(expiresAt);
        repo.save(msg);
    }

    public void deliverPending(String deviceId, WebSocketSession session) {
        List<RelayMessage> pending = repo.findByToDeviceIdAndExpiresAtAfterOrderByCreatedAtAsc(
                deviceId, OffsetDateTime.now());
        for (RelayMessage msg : pending) {
            try {
                session.sendMessage(new TextMessage(msg.getFrameJson()));
                repo.delete(msg);
            } catch (IOException e) {
                log.warn("Failed to deliver queued message {} to device {}", msg.getId(), deviceId);
                break;
            }
        }
    }
}
