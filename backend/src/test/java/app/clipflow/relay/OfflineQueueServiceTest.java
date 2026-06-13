package app.clipflow.relay;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@SpringBootTest
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class OfflineQueueServiceTest {

    @Autowired OfflineQueueService queueService;
    @Autowired RelayMessageRepository relayMessageRepo;
    @Autowired AccountService accountService;
    @Autowired ObjectMapper mapper;

    private UUID accountId;

    @BeforeEach
    void setUp() {
        accountService.register(new RegisterRequest("queue@test.com", "secret123"));
        accountId = accountService.findByEmail("queue@test.com").getId();
    }

    @Test
    void enqueue_savesMessageToDb() {
        RelayFrame frame = new RelayFrame();
        frame.setType("clip");
        frame.setFrom("deviceA");
        frame.setTo(List.of("deviceB"));
        frame.setPayload("encrypted==");
        frame.setClipId("clip-1");
        frame.setTs(1000L);

        queueService.enqueue(accountId, "deviceB", frame, false);

        List<RelayMessage> messages = relayMessageRepo.findAll();
        assertThat(messages).hasSize(1);
        assertThat(messages.get(0).getToDeviceId()).isEqualTo("deviceB");
        assertThat(messages.get(0).getFrameJson()).contains("clip-1");
    }

    @Test
    void deliverPending_sendsAndDeletesMessages() throws IOException {
        RelayFrame frame = new RelayFrame();
        frame.setType("clip");
        frame.setFrom("deviceA");
        frame.setTo(List.of("deviceB"));
        frame.setPayload("ciphertext==");
        frame.setClipId("clip-deliver");
        frame.setTs(2000L);

        queueService.enqueue(accountId, "deviceB", frame, false);
        assertThat(relayMessageRepo.findAll()).hasSize(1);

        WebSocketSession mockSession = mock(WebSocketSession.class);
        when(mockSession.isOpen()).thenReturn(true);
        queueService.deliverPending("deviceB", mockSession);

        org.mockito.ArgumentCaptor<TextMessage> captor =
            org.mockito.ArgumentCaptor.forClass(TextMessage.class);
        verify(mockSession).sendMessage(captor.capture());
        assertThat(captor.getValue().getPayload()).contains("clip-deliver");
        assertThat(relayMessageRepo.findAll()).isEmpty();
    }

    @Test
    void enqueue_freeAccount_expires24h() {
        RelayFrame frame = new RelayFrame();
        frame.setType("clip");
        frame.setFrom("deviceA");
        frame.setPayload("x");

        queueService.enqueue(accountId, "deviceB", frame, false);

        RelayMessage msg = relayMessageRepo.findAll().get(0);
        assertThat(msg.getExpiresAt()).isAfter(java.time.OffsetDateTime.now().plusHours(23));
        assertThat(msg.getExpiresAt()).isBefore(java.time.OffsetDateTime.now().plusHours(25));
    }
}
