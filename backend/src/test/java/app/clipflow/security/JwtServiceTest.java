package app.clipflow.security;

import app.clipflow.common.config.JwtProperties;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

class JwtServiceTest {

    private JwtService jwtService() {
        JwtProperties props = new JwtProperties();
        props.setSecret("test-secret-must-be-at-least-32-characters-long");
        props.setExpirationMs(3600000L);
        return new JwtService(props);
    }

    @Test
    void generate_thenExtractAccountId_roundTrips() {
        UUID id = UUID.randomUUID();
        JwtService svc = jwtService();
        String token = svc.generate(id, false);
        assertThat(svc.extractAccountId(token)).isEqualTo(id);
    }

    @Test
    void isValid_withTamperedToken_returnsFalse() {
        JwtService svc = jwtService();
        String token = svc.generate(UUID.randomUUID(), false) + "x";
        assertThat(svc.isValid(token)).isFalse();
    }

    @Test
    void generate_proFlag_isEmbeddedInClaims() {
        JwtService svc = jwtService();
        String token = svc.generate(UUID.randomUUID(), true);
        assertThat(svc.parse(token).get("pro", Boolean.class)).isTrue();
    }
}
