package app.clipflow.relay;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;
import org.springframework.web.socket.WebSocketSession;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;

class RelaySessionRegistryTest {

    private RelaySessionRegistry registry;
    private WebSocketSession sessionA;
    private WebSocketSession sessionB;

    @BeforeEach
    void setUp() {
        registry = new RelaySessionRegistry();
        sessionA = Mockito.mock(WebSocketSession.class);
        sessionB = Mockito.mock(WebSocketSession.class);
    }

    @Test
    void register_thenGetSession_returnsSession() {
        registry.register("acc1", "devA", sessionA);
        Optional<WebSocketSession> result = registry.getSession("acc1", "devA");
        assertThat(result).contains(sessionA);
    }

    @Test
    void unregister_removesSession() {
        registry.register("acc1", "devA", sessionA);
        registry.unregister("acc1", "devA");
        assertThat(registry.getSession("acc1", "devA")).isEmpty();
    }

    @Test
    void getOtherSessions_excludesSelf() {
        registry.register("acc1", "devA", sessionA);
        registry.register("acc1", "devB", sessionB);
        List<WebSocketSession> others = registry.getOtherSessions("acc1", "devA");
        assertThat(others).containsExactly(sessionB);
        assertThat(others).doesNotContain(sessionA);
    }

    @Test
    void getOfflineDeviceIds_returnsOnlyOffline() {
        registry.register("acc1", "devA", sessionA);
        List<String> offline = registry.getOfflineDeviceIds("acc1", List.of("devA", "devB"));
        assertThat(offline).containsExactly("devB");
    }

    @Test
    void isOnline_returnsTrueWhenRegistered() {
        registry.register("acc1", "devA", sessionA);
        assertThat(registry.isOnline("acc1", "devA")).isTrue();
        assertThat(registry.isOnline("acc1", "devB")).isFalse();
    }
}
