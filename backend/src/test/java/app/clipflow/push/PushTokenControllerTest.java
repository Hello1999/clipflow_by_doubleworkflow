package app.clipflow.push;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import app.clipflow.device.Device;
import app.clipflow.device.DeviceRepository;
import app.clipflow.device.DeviceRequest;
import app.clipflow.device.DeviceService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class PushTokenControllerTest {

    @Autowired MockMvc mockMvc;
    @Autowired ObjectMapper mapper;
    @Autowired AccountService accountService;
    @Autowired DeviceService deviceService;
    @Autowired DeviceRepository deviceRepository;

    private String token;
    private UUID deviceId;

    @BeforeEach
    void setUp() {
        token = accountService.register(new RegisterRequest("push@test.com", "secret123")).token();
        UUID accountId = accountService.findByEmail("push@test.com").getId();
        Device device = deviceService.register(accountId, new DeviceRequest("My iPhone", "ios", null));
        deviceId = device.getId();
    }

    @Test
    void putPushToken_savesTokenOnDevice() throws Exception {
        var body = Map.of("token", "fcm-token-abc123", "platform", "fcm");
        mockMvc.perform(put("/api/v1/devices/" + deviceId + "/push-token")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isOk());

        Device updated = deviceRepository.findById(deviceId).orElseThrow();
        assertThat(updated.getPushToken()).isEqualTo("fcm-token-abc123");
        assertThat(updated.getPushPlatform()).isEqualTo("fcm");
    }

    @Test
    void putPushToken_withoutAuth_returns403() throws Exception {
        var body = Map.of("token", "tok", "platform", "apns");
        mockMvc.perform(put("/api/v1/devices/" + deviceId + "/push-token")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isForbidden());
    }

    @Test
    void putPushToken_wrongDevice_returns404() throws Exception {
        var body = Map.of("token", "tok", "platform", "apns");
        mockMvc.perform(put("/api/v1/devices/" + UUID.randomUUID() + "/push-token")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isNotFound());
    }
}
