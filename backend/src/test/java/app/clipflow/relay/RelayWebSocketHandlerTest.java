package app.clipflow.relay;

import app.clipflow.push.PushNotificationService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.net.URI;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

class RelayWebSocketHandlerTest {

    private RelayWebSocketHandler handler;
    private RelaySessionRegistry registry;
    private OfflineQueueService queueService;
    private PushNotificationService pushService;
    private ObjectMapper mapper;

    // 使用合法 UUID 字符串作为 accountId
    private static final String ACC1 = "00000000-0000-0000-0000-000000000001";

    private WebSocketSession mockSession(String accountId, String deviceId, boolean isPro) throws Exception {
        WebSocketSession session = mock(WebSocketSession.class);
        Map<String, Object> attrs = new HashMap<>();
        attrs.put("accountId", accountId);
        attrs.put("deviceId", deviceId);
        attrs.put("isPro", isPro);
        when(session.getAttributes()).thenReturn(attrs);
        when(session.isOpen()).thenReturn(true);
        when(session.getId()).thenReturn(deviceId);
        when(session.getUri()).thenReturn(new URI("/ws/relay?deviceId=" + deviceId));
        return session;
    }

    @BeforeEach
    void setUp() {
        mapper = new ObjectMapper();
        registry = new RelaySessionRegistry();
        queueService = mock(OfflineQueueService.class);
        pushService = mock(PushNotificationService.class);
        handler = new RelayWebSocketHandler(registry, queueService, pushService, mapper);
    }

    @Test
    void onConnect_registersSessionAndDeliversPending() throws Exception {
        WebSocketSession session = mockSession(ACC1, "devA", false);
        handler.afterConnectionEstablished(session);
        assertThat(registry.isOnline(ACC1, "devA")).isTrue();
        verify(queueService).deliverPending("devA", session);
    }

    @Test
    void onDisconnect_unregistersSession() throws Exception {
        WebSocketSession session = mockSession(ACC1, "devA", false);
        handler.afterConnectionEstablished(session);
        handler.afterConnectionClosed(session, null);
        assertThat(registry.isOnline(ACC1, "devA")).isFalse();
    }

    @Test
    void sendFrame_toOnlineDevice_routesDirectly() throws Exception {
        WebSocketSession sender = mockSession(ACC1, "devA", false);
        WebSocketSession receiver = mockSession(ACC1, "devB", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(receiver);

        String frameJson = "{\"type\":\"clip\",\"to\":[\"devB\"],\"payload\":\"hello==\",\"clipId\":\"c1\",\"ts\":0}";
        handler.handleTextMessage(sender, new TextMessage(frameJson));

        ArgumentCaptor<TextMessage> captor = ArgumentCaptor.forClass(TextMessage.class);
        verify(receiver).sendMessage(captor.capture());
        assertThat(captor.getValue().getPayload()).contains("hello==");
        assertThat(captor.getValue().getPayload()).contains("devA");
    }

    @Test
    void sendFrame_toOfflineDevice_enqueuesMessage() throws Exception {
        WebSocketSession sender = mockSession(ACC1, "devA", false);
        handler.afterConnectionEstablished(sender);

        String frameJson = "{\"type\":\"clip\",\"to\":[\"devB\"],\"payload\":\"hello==\",\"clipId\":\"c2\",\"ts\":0}";
        handler.handleTextMessage(sender, new TextMessage(frameJson));

        verify(queueService).enqueue(
            eq(UUID.fromString(ACC1)), eq("devB"), any(RelayFrame.class), eq(false));
        verify(pushService).sendPush(ACC1, "devB", "clip");
    }

    @Test
    void sendFrame_broadcast_toAllOtherDevices() throws Exception {
        WebSocketSession sender = mockSession(ACC1, "devA", false);
        WebSocketSession b = mockSession(ACC1, "devB", false);
        WebSocketSession c = mockSession(ACC1, "devC", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(b);
        handler.afterConnectionEstablished(c);

        String frameJson = "{\"type\":\"presence\",\"to\":[],\"payload\":\"\",\"ts\":0}";
        handler.handleTextMessage(sender, new TextMessage(frameJson));

        verify(b).sendMessage(any());
        verify(c).sendMessage(any());
        verify(sender, never()).sendMessage(any());
    }

    @Test
    void sendFrame_fileNotify_freeAccount_rejected() throws Exception {
        WebSocketSession sender = mockSession(ACC1, "devA", false);
        WebSocketSession receiver = mockSession(ACC1, "devB", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(receiver);

        String frameJson = "{\"type\":\"file_notify\",\"to\":[\"devB\"],\"payload\":\"metadata==\",\"ts\":0}";
        handler.handleTextMessage(sender, new TextMessage(frameJson));

        verify(receiver, never()).sendMessage(any());
        verify(queueService, never()).enqueue(any(), any(), any(), anyBoolean());
    }

    @Test
    void sendFrame_payloadTooLarge_freeAccount_rejected() throws Exception {
        WebSocketSession sender = mockSession(ACC1, "devA", false);
        WebSocketSession receiver = mockSession(ACC1, "devB", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(receiver);

        String bigPayload = "x".repeat(6 * 1024 * 1024);
        String frameJson = "{\"type\":\"clip\",\"to\":[\"devB\"],\"payload\":\"" + bigPayload + "\",\"ts\":0}";
        handler.handleTextMessage(sender, new TextMessage(frameJson));

        verify(receiver, never()).sendMessage(any());
    }
}
