package app.clipflow.relay;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import app.clipflow.device.Device;
import app.clipflow.device.DeviceRequest;
import app.clipflow.device.DeviceService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.http.HttpHeaders;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketHttpHeaders;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.handler.TextWebSocketHandler;

import java.net.URI;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class RelayIntegrationTest {

    @LocalServerPort
    int port;

    @Autowired AccountService accountService;
    @Autowired DeviceService deviceService;

    private WebSocketSession connect(String token, UUID deviceId,
                                     TextWebSocketHandler handler) throws Exception {
        StandardWebSocketClient client = new StandardWebSocketClient();
        WebSocketHttpHeaders headers = new WebSocketHttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, "Bearer " + token);
        URI uri = URI.create("ws://localhost:" + port + "/ws/relay?deviceId=" + deviceId);
        return client.execute(handler, headers, uri).get(5, TimeUnit.SECONDS);
    }

    @Test
    void twoConnectedDevices_frameRoutedDirectly() throws Exception {
        String token = accountService.register(
                new RegisterRequest("relay-it@test.com", "secret123")).token();
        UUID accountId = accountService.findByEmail("relay-it@test.com").getId();

        Device devA = deviceService.register(accountId, new DeviceRequest("DevA", "macos", null));
        Device devB = deviceService.register(accountId, new DeviceRequest("DevB", "ios", null));

        AtomicReference<String> received = new AtomicReference<>();
        CompletableFuture<Void> future = new CompletableFuture<>();

        TextWebSocketHandler receiverHandler = new TextWebSocketHandler() {
            @Override
            protected void handleTextMessage(WebSocketSession s, TextMessage msg) {
                received.set(msg.getPayload());
                future.complete(null);
            }
        };

        WebSocketSession sessionB = connect(token, devB.getId(), receiverHandler);
        WebSocketSession sessionA = connect(token, devA.getId(), new TextWebSocketHandler() {});

        String frame = "{\"type\":\"clip\",\"to\":[\"" + devB.getId() + "\"],\"payload\":\"integration-test==\",\"clipId\":\"it-1\",\"ts\":0}";
        sessionA.sendMessage(new TextMessage(frame));

        future.get(5, TimeUnit.SECONDS);

        assertThat(received.get()).contains("integration-test==");
        assertThat(received.get()).contains(devA.getId().toString());

        sessionA.close();
        sessionB.close();
    }

    @Test
    void connectWithInvalidToken_rejected() {
        StandardWebSocketClient client = new StandardWebSocketClient();
        WebSocketHttpHeaders headers = new WebSocketHttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, "Bearer invalid-token");
        URI uri = URI.create("ws://localhost:" + port + "/ws/relay?deviceId=" + UUID.randomUUID());

        try {
            client.execute(new TextWebSocketHandler() {}, headers, uri).get(3, TimeUnit.SECONDS);
            assertThat(false).as("Should have been rejected").isTrue();
        } catch (Exception e) {
            assertThat(e.getMessage()).isNotNull();
        }
    }

    @Test
    void offlineDevice_messageQueued_deliveredOnConnect() throws Exception {
        String token = accountService.register(
                new RegisterRequest("relay-queue@test.com", "secret123")).token();
        UUID accountId = accountService.findByEmail("relay-queue@test.com").getId();

        Device devA = deviceService.register(accountId, new DeviceRequest("SenderA", "macos", null));
        Device devB = deviceService.register(accountId, new DeviceRequest("ReceiverB", "ios", null));

        // Only devA connects — devB is offline
        WebSocketSession sessionA = connect(token, devA.getId(), new TextWebSocketHandler() {});

        String frame = "{\"type\":\"clip\",\"to\":[\"" + devB.getId() + "\"],\"payload\":\"queued-payload==\",\"clipId\":\"q-1\",\"ts\":0}";
        sessionA.sendMessage(new TextMessage(frame));

        Thread.sleep(300);

        // devB connects — should receive the queued message
        AtomicReference<String> received = new AtomicReference<>();
        CompletableFuture<Void> future = new CompletableFuture<>();
        WebSocketSession sessionB = connect(token, devB.getId(), new TextWebSocketHandler() {
            @Override
            protected void handleTextMessage(WebSocketSession s, TextMessage msg) {
                received.set(msg.getPayload());
                future.complete(null);
            }
        });

        future.get(5, TimeUnit.SECONDS);

        assertThat(received.get()).contains("queued-payload==");

        sessionA.close();
        sessionB.close();
    }
}
